import SwiftUI
import SwiftData
import UIKit

/// 经营：V2 四层布局
///
/// 1 首屏经营总览：月份切换（去玻璃的一行）+ 一张收入 / 支出 / 结余总览卡（首屏唯一焦点）
/// 2 核心功能：收入趋势（近6月/近12月）、连续记账热力图（近16周）、AI 经营分析（按所选期间分析）
///   —— 三件各自独立入口，不合并、不删
/// 3 经营管理：毛利分析、月度预算、经营结果、现金流预测（+ 近 7 天洞察卡）
/// 4 账务管理：周期记账、收款对账、本月明细、客户簿
///
/// 第 34 轮只做了拆分（每张卡搬进自己的文件：`BusinessMonthCard` / `BusinessSummaryCard` /
/// `BusinessProfitCard` / `BusinessBudgetCard` / `BusinessRecurringCard` /
/// `BusinessReconciliationCard` / `BusinessDetailCard` / `BusinessInfoCards`），
/// 这里只留状态、数据口径、动作和编排。
///
/// V2 只重排「编排 + 表面」：数据查询、收支 / 毛利 / 净额口径、保存逻辑（SaveHelper / SwiftData）、
/// AI 分析使用所选期间，历史趋势与热力图保留独立周期。
struct BusinessView: View {
    @Environment(\.limber) private var limber
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 侧边栏停靠时把底栏收起来
    @Environment(AppShell.self) private var shell: AppShell?

    @Query(sort: [SortDescriptor(\LedgerEntry.date, order: .reverse)])
    private var entries: [LedgerEntry]
    @Query private var rules: [RecurringRule]

    @AppStorage("monthlyBudget") private var budget: Double = 0
    /// 毛利口径启用日（时间戳，0 表示还没启用）
    @AppStorage("businessSinceEpoch") private var sinceEpoch: Double = 0

    @State private var monthAnchor: Date = .now
    @State private var review: ShopReview?
    @State private var period: ReportPeriod = .month
    @State private var today = Date.now
    @State private var firstDay = Calendar.current.startOfDay(for: .now)
    @State private var lastDay = Calendar.current.startOfDay(for: .now)
    @State private var pickingDates = false
    @State private var browsingMonth = false
    @Environment(\.scenePhase) private var reportScene
    @State private var draft: EntryDraft?
    @State private var showingBudget = false
    @State private var showingRule = false
    @State private var showingVoice = false
    @State private var generatedCount = 0
    /// 便当格里正展开着的那张小卡
    @State private var openCard: OpenCard?
    /// 本月明细默认前 8 笔，点「还有 N 笔」展开全部
    @State private var showAllEntries = false
    /// 删掉的账 / 规则：4.5 秒内抽得回来（和今天页、待办页同一个回执）
    @State private var undo: UndoBanner?
    /// AI 经营分析的整页
    @State private var showingInsight = false

    /// 收入趋势入口卡 ⇄ 收入趋势整屏：同一张卡长出去 / 缩回来
    @Namespace private var trendNS
    @State private var trendOpen = false
    /// 卡片错峰入场：进页面一次拉开，之后不再重播
    @State private var appeared = false

    /// 能点开的小卡：点开后在它下面长出一张整行卡
    private enum OpenCard: Equatable {
        case profit
        case recurring
        case reconciliation
    }

    private var calendar: Calendar { .autoupdatingCurrent }

    // MARK: 数据

    private var monthEntries: [LedgerEntry] {
        let bounds = ReportPeriod.month.interval(anchor: monthAnchor, first: firstDay, last: lastDay, calendar: calendar)
        return entries.filter { bounds.contains($0.date) }
    }

    private var interval: Range<Date> {
        period.interval(anchor: period == .month ? monthAnchor : today,
                        first: firstDay, last: lastDay, calendar: calendar)
    }
    private var scopedEntries: [LedgerEntry] {
        let bounds = interval
        return entries.filter { bounds.contains($0.date) }
    }
    private var monthExpense: Double {
        Business.summary(of: monthEntries).expense
    }

    private func refreshPeriod() {
        let now = Date.now
        today = now
        if !browsingMonth { monthAnchor = now }
    }

    private func selectPeriod(_ next: ReportPeriod) {
        Haptics.tap()
        if next == .custom { pickingDates = true; return }
        browsingMonth = false
        refreshPeriod()
        period = next
    }

    private var periodLabel: String {
        let first = interval.lowerBound
        let last = interval.upperBound.addingTimeInterval(-1)
        let title = first.formatted(date: .abbreviated, time: .omitted)
        return calendar.isDate(first, inSameDayAs: last) ? title : title + " – " + last.formatted(date: .abbreviated, time: .omitted)
    }

    /// 毛利口径只在启用日之后起算；未启用时先按整月口径展示
    /// 用「启用日当天零点」做界，避免下午启用时把当天上午的账排除在外
    private var profitEntries: [LedgerEntry] {
        guard let sinceDate else { return scopedEntries }
        let sinceDay = calendar.startOfDay(for: sinceDate)
        return scopedEntries.filter { $0.date >= sinceDay }
    }

    private var profitSummary: Business.Summary { Business.summary(of: profitEntries) }

    // MARK: 一次渲染的聚合快照（P1-03）

    /// body 入口单遍扫 entries 分出 month/scoped/profit/unreconciled 并算好汇总，
    /// 向下传给各区块；以前每个计算属性在一次渲染里被引用多次、每次全表 filter。
    /// 口径与原 monthEntries/scopedEntries/profitEntries/unreconciled 逐项一致。
    struct BusinessSnapshot {
        var monthEntries: [LedgerEntry] = []
        var scopedEntries: [LedgerEntry] = []
        var profitSummary = Business.summary(of: [])
        var scopedSummary = Business.summary(of: [])
        var monthExpense = 0.0
        var unreconciled: [LedgerEntry] = []
        var unreconciledTotal = 0.0
    }

    private func makeSnapshot() -> BusinessSnapshot {
        var snap = BusinessSnapshot()
        let monthBounds = ReportPeriod.month.interval(anchor: monthAnchor, first: firstDay, last: lastDay, calendar: calendar)
        let scopedBounds = interval
        let sinceDay = sinceDate.map { calendar.startOfDay(for: $0) }
        var profitEntries: [LedgerEntry] = []
        for entry in entries {
            if monthBounds.contains(entry.date) {
                snap.monthEntries.append(entry)
                if !entry.isExpense && entry.isSettled && !entry.isReconciled {
                    snap.unreconciled.append(entry)
                    snap.unreconciledTotal += entry.amount
                }
            }
            if scopedBounds.contains(entry.date) {
                snap.scopedEntries.append(entry)
                if let sinceDay {
                    if entry.date >= sinceDay { profitEntries.append(entry) }
                } else {
                    profitEntries.append(entry)
                }
            }
        }
        snap.unreconciled.sort { $0.date > $1.date }
        snap.monthExpense = Business.summary(of: snap.monthEntries).expense
        snap.scopedSummary = Business.summary(of: snap.scopedEntries)
        snap.profitSummary = Business.summary(of: profitEntries)
        return snap
    }

    private var profitScopeTitle: String {
        sinceDate == nil ? "毛利（所选期间）" : "毛利（启用日起算）"
    }

    private var daysElapsed: Int {
        if calendar.isDate(monthAnchor, equalTo: .now, toGranularity: .month) {
            return Business.dayOfMonth(.now)
        }
        return Business.daysInMonth(monthAnchor)
    }

    private var daysTotal: Int { Business.daysInMonth(monthAnchor) }

    private var sinceDate: Date? {
        sinceEpoch > 0 ? Date(timeIntervalSince1970: sinceEpoch) : nil
    }

    private var runningDays: Int {
        guard let sinceDate else { return 0 }
        let days = Calendar.current.dateComponents(
            [.day],
            from: Calendar.current.startOfDay(for: sinceDate),
            to: Calendar.current.startOfDay(for: .now)
        ).day ?? 0
        return max(days + 1, 1)
    }

    private var paceExpected: Double {
        guard budget > 0 else { return 0 }
        return budget * Double(daysElapsed) / Double(max(daysTotal, 1))
    }

    private var unreconciled: [LedgerEntry] {
        monthEntries
            .filter { !$0.isExpense && $0.isSettled && !$0.isReconciled }
            .sorted { $0.date > $1.date }
    }

    private var unreconciledTotal: Double {
        unreconciled.reduce(0) { $0 + $1.amount }
    }

    /// 账本里一笔账都没有、也没设周期规则和预算：整页先给一张空状态卡
    private var isBlank: Bool {
        entries.isEmpty && rules.isEmpty && budget <= 0
    }

    private var recurringSentence: String {
        guard let first = rules.first else { return "" }
        return "\(first.title) · 每月 \(first.dayOfMonth) 日"
    }

    private var scopeShortLine: String {
        if sinceDate == nil {
            return "还没启用，按所选日期计算。启用后从当天起算，不倒推历史。"
        }
        if runningDays < 8 {
            return "启用第 \(runningDays) 天，满 8 天才好下结论。"
        }
        return "已按启用日起算 \(runningDays) 天，启用前的账不计入。"
    }

    private var profitFooter: String {
        var lines: [String] = []
        lines.append("毛利只减成本类支出（\(Business.costCategories.sorted().joined(separator: "、"))），经营净额再减其余费用。")
        lines.append("口径按期间进货成本估算，不是逐单成本。")
        return lines.joined(separator: " ")
    }

    // MARK: 视图

    var body: some View {
        let snapshot = makeSnapshot()
        NavigationStack {
            ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: BusinessLayout.gap) {
                    if isBlank {
                        // 一笔账、一条规则、一份预算都没有：首屏先给一张空状态卡，不摆一排 0.00。
                        // 预算和周期规则全 App 只有这两处入口，空状态下也得留着。
                        blankContent(snapshot)
                    } else {
                        // 首屏轻量错峰，减弱动效时直接显示。
                        overviewBlock(snapshot)
                        coreBlock(snapshot)
                        manageBlock(snapshot)
                        ledgerBlock(snapshot)
                    }
                }
                .padding(.horizontal, BusinessLayout.paddingH)
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .onChange(of: draft?.editingEntry?.persistentModelID) { previous, current in
                guard current == nil, let previous,
                      let index = snapshot.scopedEntries.firstIndex(where: { $0.persistentModelID == previous }),
                      showAllEntries || index < 8 else { return }
                reader.scrollTo(previous)
            }
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectHidden(true, for: .bottom)
            .shopViewport {
                PageHeader(title: "经营", band: .none, showsSidebar: true) {

                    Button {
                        showingVoice = true
                    } label: {
                        HeaderActionIcon(icon: "mic")
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("语音记一笔")
                    .accessibilityHint("语音识别后核对金额和日期")
                }
            }
            .undoInset($undo)
            .toolbar(.hidden, for: .navigationBar)
            // 抽屉打开不收底栏；只有收入趋势详情打开时隐藏 Paper dock。
            .toolbar(.hidden, for: .tabBar)
            .onChange(of: trendOpen, initial: true) { _, opened in
                if opened { shell?.hiddenTabBars.insert(.business) }
                else { shell?.hiddenTabBars.remove(.business) }
            }
            .task {
                generatedCount = RecurringRunner.run(context: context, rules: rules).created
            }
            .onAppear { refreshPeriod(); startEntrance() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refreshPeriod() }
            .onChange(of: reportScene) { _, value in if value == .active { refreshPeriod() } }
            .onChange(of: interval) { _, _ in showAllEntries = false }
            .sheet(item: $review) { snapshot in ShopReviewPage(snapshot: snapshot) }
            .sheet(isPresented: $pickingDates) {
                ReportDatePicker(first: firstDay, last: lastDay) { start, end in
                    firstDay = start
                    lastDay = end
                    browsingMonth = false
                    refreshPeriod()
                    period = .custom
                }
            }
            .sheet(item: $draft) { item in
                AddEntryView(draft: item, undo: $undo)
            }
            .sheet(isPresented: $showingBudget) {
                BudgetSheet(budget: $budget)
            }
            .sheet(isPresented: $showingRule) {
                AddRecurringView()
            }
            .sheet(isPresented: $showingInsight) {
                BusinessInsightSheet(entries: entries, interval: interval, since: sinceDate)
            }
            .sheet(isPresented: $showingVoice) {
                VoiceSheet(
                    title: "语音记一笔",
                    placeholder: "例：今天进货花了三百二",
                    confirmTitle: "记下来"
                ) { text in
                    handleVoice(text)
                }
            }
        }
        .overlay {
            if trendOpen {
                IncomeTrendDetail(entries: entries, namespace: trendNS) {
                    closeTrend()
                }
                .transition(.opacity)
                .zIndex(2)
            }
        }
        // NAV-02：本页所有局部 sheet 汇总上报，版本介绍不在它们头上抢着弹
        .presentationBlocker(
            "business",
            active: review != nil || pickingDates || draft != nil || showingBudget || showingRule || showingInsight || showingVoice
        )
    }

    // MARK: 第一层：首屏经营总览

    /// 月份切换 + 一张收入 / 支出 / 结余总览卡：首屏只在这里放数字。
    @ViewBuilder
    private func overviewBlock(_ snap: BusinessSnapshot) -> some View {
        monthBlock.stagedEntrance(0, appeared: appeared)

        let rows = snap.scopedEntries
        let totals = snap.scopedSummary
        let start = sinceDate.map { calendar.startOfDay(for: $0) } ?? interval.lowerBound
        BusinessSummaryCard(income: totals.income, expense: totals.expense, net: totals.net, count: rows.count,
                            gross: rows.contains(where: { $0.date >= start }) ? snap.profitSummary.grossProfit : nil,
                            profitCaption: start > interval.lowerBound ? "估算毛利（启用日起）" : "估算毛利")
        .stagedEntrance(1, appeared: appeared)
    }

    // MARK: 第二层：核心功能（三件各自独立入口）

    @ViewBuilder
    private func coreBlock(_ snap: BusinessSnapshot) -> some View {
        BusinessSectionHeader(title: "核心功能", note: "趋势 · 热力图 · AI 分析")
            .stagedEntrance(2, appeared: appeared)

        HStack(spacing: 12) {
            Button {
                review = ShopReview(entries, interval, month: period == .month, since: sinceDate, calendar: calendar, weekly: false)
            } label: {
                Label("经营报告", systemImage: "doc.text").frame(maxWidth: .infinity, minHeight: 48)
            }.buttonStyle(.bordered)
            Button {
                let week = ReportPeriod.week.interval(anchor: today, first: today, last: today, calendar: calendar)
                review = ShopReview(entries, week, month: false, since: sinceDate, calendar: calendar, weekly: true)
            } label: {
                Label("本周复核", systemImage: "checklist").frame(maxWidth: .infinity, minHeight: 48)
            }.buttonStyle(.bordered)
        }
        ReportIncomeBars(rows: snap.scopedEntries, range: interval, calendar: calendar)
        insightBlock.stagedEntrance(3, appeared: appeared)
        trendSlot

        // 连续记账热力图：16 周 × 7 天，统计与画法原样（HabitCard 未改）
        HabitCard(marks: HabitMarks.build(entries: entries))
            .stagedEntrance(4, appeared: appeared)


    }

    // MARK: 第三层：经营管理（毛利 / 预算 / 结果 / 现金流）

    @ViewBuilder
    private func manageBlock(_ snap: BusinessSnapshot) -> some View {
        BusinessSectionHeader(title: "经营管理", note: "毛利按所选日期 · 预算按月")
            .stagedEntrance(6, appeared: appeared)

        BentoRow {
            profitCard(snap)
            budgetCard(snap)
        }
        .stagedEntrance(7, appeared: appeared)

        if openCard == .profit {
            scopePanel.stagedEntrance(8, appeared: appeared)
        }

        if let sinceDate {
            Text(interval.upperBound <= calendar.startOfDay(for: sinceDate)
                ? "所选日期早于启用日，毛利与经营净额暂无可计入的记录。"
                : "毛利与经营净额仅统计所选期间内自 " + sinceDate.formatted(date: .abbreviated, time: .omitted) + " 起的记录。")
                .font(.footnote).foregroundStyle(.secondary)
        }
        resultBlock(snap).stagedEntrance(9, appeared: appeared)
        forecastBlock.stagedEntrance(10, appeared: appeared)
        // 近 7 天洞察卡（整卡深墨绿）：原先在首屏，V2 下沉到本层，内容与口径未动
        heroBlock(snap).stagedEntrance(11, appeared: appeared)
    }

    // MARK: 第四层：账务管理（周期 / 对账 / 明细 / 客户簿）

    @ViewBuilder
    private func ledgerBlock(_ snap: BusinessSnapshot) -> some View {
        HStack {
            Text("账务管理").font(.headline)
            Spacer()
            NavigationLink { LedgerReview() } label: {
                Label("查账", systemImage: "magnifyingglass").frame(minHeight: 44)
            }.buttonStyle(.plain)
        }.stagedEntrance(12, appeared: appeared)

        BentoRow {
            recurringCard
            reconciliationCard(snap)
        }
        .stagedEntrance(13, appeared: appeared)

        if openCard == .recurring {
            recurringPanel.stagedEntrance(14, appeared: appeared)
        }
        if openCard == .reconciliation {
            reconciliationPanel(snap).stagedEntrance(14, appeared: appeared)
        }

        detailBlock(snap).stagedEntrance(15, appeared: appeared)
        customerBlock.stagedEntrance(16, appeared: appeared)
    }

    // MARK: 空状态

    @ViewBuilder
    private func blankContent(_ snap: BusinessSnapshot) -> some View {
        // 月份切换照给（第一层）；总览卡换成空状态卡；预算 / 周期规则 / 客户簿一个都不少
        monthBlock.stagedEntrance(0, appeared: appeared)
        blankBlock.stagedEntrance(1, appeared: appeared)

        BentoRow {
            budgetCard(snap)
            recurringCard
        }
        .stagedEntrance(2, appeared: appeared)

        if openCard == .recurring {
            recurringPanel.stagedEntrance(3, appeared: appeared)
        }

        customerBlock.stagedEntrance(4, appeared: appeared)
    }

    private var blankBlock: some View {
        BusinessBlankCard { draft = EntryDraft(date: voiceEntryDate) }
    }

    // MARK: 各张卡

    @ViewBuilder private var monthBlock: some View {
        ReportRail(selected: period, historical: browsingMonth, pick: selectPeriod)
        if period == .month {
            monthSelector
        } else {
            Text(periodLabel).font(PaperType.action).foregroundStyle(.secondary)
        }
    }

    private var monthSelector: some View {
        BusinessMonthCard(
            title: Business.monthTitle(monthAnchor),
            isCurrentMonth: calendar.isDate(monthAnchor, equalTo: .now, toGranularity: .month),
            footnote: generatedCount > 0 && !browsingMonth ? "这个月按周期规则补记了 \(generatedCount) 笔。" : nil,
            onShift: { shiftMonth($0) },
            onBackToNow: {
                Haptics.tap()
                browsingMonth = false
                refreshPeriod()
            }
        )
    }

    /// 收入趋势入口（整行卡）：点一下展开整屏「收入趋势」。
    /// 展开时这张卡就从页面里拿掉（否则同一 id 会有两个源，几何动画会抽在半路），
    /// 整张详情接管它——从卡片那一个 frame 长成整屏，收回时缩回卡片。
    @ViewBuilder
    private var trendSlot: some View {
        if !trendOpen {
            BusinessTrendEntryCard {
                openTrend()
            }
            .stagedEntrance(3, appeared: appeared)
            .matchedGeometryEffect(id: TrendMath.morphID, in: trendNS)
        }
    }

    private func profitCard(_ snap: BusinessSnapshot) -> some View {
        let totals = snap.profitSummary
        return BusinessProfitCard(
            grossProfit: totals.grossProfit,
            income: totals.income,
            cost: totals.cost,
            expanded: openCard == .profit,
            onToggle: { toggleCard(.profit) }
        )
    }

    private func budgetCard(_ snap: BusinessSnapshot) -> some View {
        let expense = snap.monthExpense
        return BusinessBudgetCard(
            budget: budget,
            expense: expense,
            ratio: budget > 0 ? expense / budget : 0,
            overPace: budget > 0 && expense > paceExpected,
            overBudget: budget > 0 && expense > budget,
            onOpen: { showingBudget = true }
        )
    }

    private var scopePanel: some View {
        BusinessScopePanel(
            sinceDate: sinceDate,
            scopeTitle: profitScopeTitle,
            shortLine: scopeShortLine,
            footer: profitFooter,
            onEnable: {
                Haptics.success()
                withAnimation(Motion.spring) {
                    sinceEpoch = Date.now.timeIntervalSince1970
                }
            },
            onDisable: {
                Haptics.tap()
                withAnimation(Motion.spring) { sinceEpoch = 0 }
            }
        )
    }

    private func resultBlock(_ snap: BusinessSnapshot) -> some View {
        let totals = snap.profitSummary
        return BusinessResultCard(net: totals.net, operating: totals.operating)
    }

    /// 现金流预测：本地算 30/60/90 天，AI 附一句
    private var forecastBlock: some View {
        BusinessForecastCard(entries: entries, rules: rules)
    }

    /// 近 7 天洞察卡（整卡深墨绿）
    private func heroBlock(_ snap: BusinessSnapshot) -> some View {
        BusinessInsightHero(
            entries: entries,
            monthAnchor: monthAnchor,
            budget: budget,
            monthExpense: snap.monthExpense
        )
    }

    private var recurringCard: some View {
        BusinessRecurringCard(
            count: rules.count,
            sentence: recurringSentence,
            expanded: openCard == .recurring,
            onToggle: { toggleCard(.recurring) }
        )
    }

    private func reconciliationCard(_ snap: BusinessSnapshot) -> some View {
        BusinessReconciliationCard(
            pendingCount: snap.unreconciled.count,
            pendingTotal: snap.unreconciledTotal,
            expanded: openCard == .reconciliation,
            onToggle: { toggleCard(.reconciliation) }
        )
    }

    private var recurringPanel: some View {
        BusinessRecurringPanel(
            rules: rules,
            onAdd: { showingRule = true },
            onDelete: { delete($0) }
        )
    }

    private func reconciliationPanel(_ snap: BusinessSnapshot) -> some View {
        BusinessReconciliationPanel(
            monthEntries: snap.monthEntries,
            pending: snap.unreconciled,
            onMark: { markReconciled($0) }
        )
    }

    private var customerBlock: some View {
        BusinessCustomerCard()
    }

    private var insightBlock: some View {
        BusinessInsightCard(period: periodLabel) {
            Haptics.tap()
            showingInsight = true
        }
    }

    private func detailBlock(_ snap: BusinessSnapshot) -> some View {
        BusinessDetailCard(
            entries: snap.scopedEntries,
            showAll: $showAllEntries,
            onEdit: { draft = EntryDraft(entry: $0) },
            onRepeat: { draft = $0 },
            onDelete: { delete($0) },
            onAdd: { draft = EntryDraft(date: voiceEntryDate) }
        )
    }

    // MARK: 动作

    private func toggleCard(_ card: OpenCard) {
        Haptics.tap()
        withAnimation(Motion.present(reduceMotion)) {
            openCard = openCard == card ? nil : card
        }
    }

    /// 点一行未核的账：标成已核，写不进去就退回来
    private func markReconciled(_ entry: LedgerEntry) {
        guard !entry.isReconciled else { return }
        guard SaveHelper.transaction(context, "标记已对账", change: {
            entry.isReconciled = true
        }) else { return }
        Haptics.success()
    }

    // MARK: 入场 / 收入趋势

    /// 卡片错峰入场只拉一次：之后滚到哪张、切回这一页都不重播
    private func startEntrance() {
        guard !appeared else { return }
        appeared = true
    }

    // 不用定时器锁定入口，重复请求同一目标无副作用。
    private func openTrend() {
        guard !trendOpen else { return }
        Haptics.tap()
        withAnimation(reduceMotion ? nil : limber.panel) { trendOpen = true }
    }

    private func closeTrend() {
        guard trendOpen else { return }
        withAnimation(reduceMotion ? nil : limber.panel) { trendOpen = false }
    }

    // MARK: 删除（带撤销）

    /// 删一笔账：按快照重建，关系（客户）也一并留在原位
    private func delete(_ entry: LedgerEntry) {
        Haptics.soft()
        let snapshot = entry.snapshot
        let title = entry.displayTitle
        guard withAnimation(Motion.rows(false), {
            SaveHelper.transaction(context, "删除这一笔") { context.delete(entry) }
        }) else { return }
        withAnimation(Motion.slide(false)) {
            undo = UndoBanner(message: "已删除「\(title)」") {
                snapshot.restore(in: context)
            }
        }
    }

    /// 删一条周期规则：重建时把「上次生成到哪个月」一起带回来，不会因为撤销重复入账
    private func delete(_ rule: RecurringRule) {
        Haptics.soft()
        let title = rule.title
        let amount = rule.amount
        let isExpense = rule.isExpense
        let category = rule.category
        let day = rule.dayOfMonth
        let lastRunKey = rule.lastRunKey
        let createdAt = rule.createdAt
        let uid = rule.uid
        guard withAnimation(Motion.rows(false), {
            SaveHelper.transaction(context, "删除周期规则") { context.delete(rule) }
        }) else { return }
        withAnimation(Motion.slide(false)) {
            undo = UndoBanner(message: "已删除周期规则「\(title)」") {
                let restored = RecurringRule(
                    title: title,
                    amount: amount,
                    isExpense: isExpense,
                    category: category,
                    dayOfMonth: day,
                    lastRunKey: lastRunKey,
                    createdAt: createdAt,
                    uid: uid
                )
                context.insert(restored)
                guard SaveHelper.save(context, "恢复周期规则") else { context.delete(restored); return false }
                return true
            }
        }
    }

    private func shiftMonth(_ delta: Int) {
        if let next = calendar.date(byAdding: .month, value: delta, to: monthAnchor) {
            browsingMonth = !calendar.isDate(next, equalTo: .now, toGranularity: .month)
            monthAnchor = next
        }
    }

    /// 语音记的账要落在「正在看的那个月」里：翻到上个月按麦克风，记完得能看见，
    /// 否则按 .now 记进去会跑到当月，用户以为丢了
    private var voiceEntryDate: Date {
        let now = Date.now
        if period == .custom && !interval.contains(now) { return lastDay }
        guard !calendar.isDate(monthAnchor, equalTo: now, toGranularity: .month) else {
            return now
        }
        // 非当月：取这个月的「今天这个日号」，月份不够长就退到月末
        let monthStart = calendar.dateInterval(of: .month, for: monthAnchor)?.start ?? monthAnchor
        let dayCount = calendar.range(of: .day, in: .month, for: monthAnchor)?.count ?? 28
        let day = min(calendar.component(.day, from: now), dayCount)
        return calendar.date(byAdding: .day, value: day - 1, to: monthStart) ?? monthStart
    }

    /// 语音：解出金额和分类就带出编辑页（和今天页同一套口径）。
    /// 语音页还在屏幕上，第二个 sheet 同时弹会被吞掉，所以等它收完（520ms）再给 draft
    private func handleVoice(_ text: String) {
        let hints = LedgerHints(text)
        let entryDate = hints.dated ? hints.date : voiceEntryDate
        let owners = LedgerMatch.owners(text, (try? context.fetch(FetchDescriptor<Customer>())) ?? [])
        let owner = owners.count == 1 ? owners.first : nil

        guard let parsed = VoiceEntryParser.parse(text) else {
            let pending = EntryDraft(note: text, customer: owner, date: entryDate, channel: hints.channel ?? "微信")
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(520))
                draft = pending
            }
            return
        }

        let pending = EntryDraft(
            amountText: parsed.amount.plainAmount,
            isExpense: parsed.isExpense,
            category: parsed.category,
            note: parsed.note, customer: owner,
            isSettled: parsed.isSettled,
            dueDate: parsed.isSettled
                ? nil
                : calendar.date(byAdding: .day, value: 7, to: entryDate),
            date: entryDate, channel: hints.channel ?? "微信",
            paidText: parsed.paid?.plainAmount ?? ""
        )
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(520))
            draft = pending
        }
    }
}

// 仅在打开时扫描，报告和导出共用一份只读快照。不保存客户、电话或流水备注。
struct ShopReview: Identifiable {
    let id = UUID()
    let title: String
    let dates: String
    let priorDates: String
    let current: Business.Summary
    let previous: Business.Summary
    let priorCount: Int
    let count: Int
    let gross: Double?
    let costNote: String
    let pending: Int
    let unchecked: Int
    let channels: [String: Double]
    let expenses: [String: Double]
    let pendingTotal: Double
    let incomplete: Bool

    static func prior(_ range: Range<Date>, month: Bool, calendar: Calendar) -> Range<Date> {
        let start = range.lowerBound
        let days = calendar.dateComponents([.day], from: start, to: range.upperBound).day ?? 1
        let date = calendar.date(byAdding: month ? .month : .day, value: month ? -1 : -days, to: start) ?? start
        return date..<start
    }

    init(_ entries: [LedgerEntry], _ range: Range<Date>, month: Bool, since: Date?, calendar: Calendar, weekly: Bool) {
        let prior = Self.prior(range, month: month, calendar: calendar)
        func label(_ r: Range<Date>) -> String {
            let first = r.lowerBound.formatted(date: .numeric, time: .omitted)
            return first + " – " + r.upperBound.addingTimeInterval(-1).formatted(date: .numeric, time: .omitted)
        }
        title = weekly ? "本周复核" : "经营报告"
        dates = label(range)
        priorDates = label(prior)
        incomplete = range.upperBound > Date.now
        var rows = [LedgerEntry](), before = [LedgerEntry]()
        var sales = [String: Double](), costs = [String: Double]()
        var due = 0, missing = 0
        var openAmount = 0.0
        for entry in entries {
            if prior.contains(entry.date) { before.append(entry); continue }
            guard range.contains(entry.date) else { continue }
            rows.append(entry)
            if entry.isExpense {
                costs[entry.category, default: 0] += entry.amount
            } else if entry.isSettled {
                sales[entry.channel, default: 0] += entry.amount
                if !entry.isReconciled { missing += 1 }
            } else {
                due += 1
                openAmount += entry.amount
            }
        }
        current = Business.summary(of: rows)
        previous = Business.summary(of: before)
        priorCount = before.count
        count = rows.count
        pending = due
        pendingTotal = openAmount
        unchecked = missing
        channels = sales
        expenses = costs
        let begin = max(range.lowerBound, since.map { calendar.startOfDay(for: $0) } ?? range.lowerBound)
        gross = begin < range.upperBound ? Business.summary(of: rows.filter { $0.date >= begin }).grossProfit : nil
        costNote = begin >= range.upperBound ? "该期间尚未启用毛利统计" :
            "毛利从 " + begin.formatted(date: .numeric, time: .omitted) + " 起按已收减成本类支出估算。"
    }
}

private struct ShopReviewPage: View {
    let snapshot: ShopReview
    @State private var preview: SharePayload?
    @State private var failed = false
    var body: some View {
        NavigationStack {
            SettingsDetailShell(title: snapshot.title) {
                ScrollView {
                    VStack(spacing: 20) {
                        report
                        breakdown("收款渠道", snapshot.channels)
                        breakdown("支出分类", snapshot.expenses)
                        Text("报告为打开时的快照。分享图片仅含汇总，不含渠道、分类、客户及备注。")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("预览分享图片") {
                            let sheet = report.padding(24).frame(width: 380)
                                .background(Color.white).foregroundStyle(Color.black)
                                .environment(\.colorScheme, .light)
                            if let image = ImageExport.render(sheet) { preview = SharePayload(image: image) }
                            else { failed = true }
                        }.buttonStyle(.solidCapsule)
                    }.padding(20)
                }.paperBackground()
            }
        }
        .sheet(item: $preview) { value in
            PaperSharePreview(image: value.image, hint: "请确认日期和金额显示范围，图片只包含汇总。")
        }
        .onChange(of: Privacy.isHidden) { _, _ in preview = nil }
        .alert("未能生成报告图片", isPresented: $failed) { Button("好", role: .cancel) {} }
    }
    private var report: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Soda · " + snapshot.title).font(.title2.bold())
            Text(snapshot.dates).font(.subheadline)
            Text("共 \(snapshot.count) 笔").font(.caption).foregroundStyle(.secondary)
            money("已收收入", snapshot.current.income)
            money("支出", snapshot.current.expense)
            money("结余", snapshot.current.net)
            if let gross = snapshot.gross { money("估算毛利", gross) }
            Text(snapshot.costNote).font(.footnote).foregroundStyle(.secondary)
            Divider()
            Text("与上期比较").font(.headline)
            Text(snapshot.priorDates).font(.footnote)
            if snapshot.incomplete { Text("本期尚未结束，以下对照上期全段，不能据此判断涨跌。").font(.footnote) }
            if snapshot.priorCount > 0 && snapshot.count > 0 {
                money("收入差额", snapshot.current.income - snapshot.previous.income)
                money("支出差额", snapshot.current.expense - snapshot.previous.expense)
                money("结余差额", snapshot.current.net - snapshot.previous.net)
            } else { Text("有一期没有记录，暂不比较。") }
            Divider()
            Text("复核清单").font(.headline)
            money("待收 \(snapshot.pending) 笔", snapshot.pendingTotal)
            Text("已收未对账 \(snapshot.unchecked) 笔")
            if snapshot.current.expense > snapshot.current.income && !Privacy.isHidden {
                Text("支出超过已收，建议核对成本和待收款。").font(.subheadline)
            }
            Text("待收不计入收入。本页仅供核对，不改变结算或对账状态。").font(.footnote).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func money(_ name: String, _ value: Double) -> some View {
        LabeledContent(name) { Text(Privacy.money(value)).monospacedDigit().fontWeight(.semibold) }
    }
    private func breakdown(_ title: String, _ data: [String: Double]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            if data.isEmpty { Text("暂无记录").foregroundStyle(.secondary) }
            ForEach(data.keys.sorted(), id: \.self) { key in
                money(key.isEmpty ? "未分类" : key, data[key] ?? 0)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16).glassCard()
    }
}
