import SwiftUI
import SwiftData

/// 经营：V2 四层布局
///
/// 1 首屏经营总览：月份切换（去玻璃的一行）+ 一张收入 / 支出 / 结余总览卡（首屏唯一焦点）
/// 2 核心功能：收入趋势（近6月/近12月）、连续记账热力图（近16周）、AI 经营分析（看这 30 天的账）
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
/// AI 近 30 天分析与脱敏、收入趋势与热力图统计逻辑，一个字都没动。
struct BusinessView: View {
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
    /// 展开、收回的一次性动画期间不再接第二次（连点不排队）
    @State private var trendBusy = false
    @State private var trendToken = 0
    /// 卡片错峰入场：进页面一次拉开，之后不再重播
    @State private var appeared = false

    /// 能点开的小卡：点开后在它下面长出一张整行卡
    private enum OpenCard: Equatable {
        case profit
        case recurring
        case reconciliation
    }

    private let calendar = Calendar.current

    // MARK: 数据

    private var monthEntries: [LedgerEntry] {
        entries.filter { calendar.isDate($0.date, equalTo: monthAnchor, toGranularity: .month) }
    }

    private var summary: Business.Summary { Business.summary(of: monthEntries) }

    /// 毛利口径只在启用日之后起算；未启用时先按整月口径展示
    /// 用「启用日当天零点」做界，避免下午启用时把当天上午的账排除在外
    private var profitEntries: [LedgerEntry] {
        guard let sinceDate else { return monthEntries }
        let sinceDay = calendar.startOfDay(for: sinceDate)
        return monthEntries.filter { $0.date >= sinceDay }
    }

    private var profitSummary: Business.Summary { Business.summary(of: profitEntries) }

    private var profitScopeTitle: String {
        sinceDate == nil ? "毛利（整月口径）" : "毛利（启用日起算）"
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

    private var overPace: Bool {
        budget > 0 && summary.expense > paceExpected
    }

    /// 已花超过整个月预算：橙胶囊写明，不只靠一根线
    private var overBudget: Bool {
        budget > 0 && summary.expense > budget
    }

    /// 预算用了多少（0…1 之外不截，用来判断超支）
    private var budgetRatio: Double {
        guard budget > 0 else { return 0 }
        return summary.expense / budget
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
        guard let first = rules.first else { return "还没设规则，房租水电可以自动记。" }
        return "\(first.title) · 每月 \(first.dayOfMonth) 日"
    }

    private var scopeShortLine: String {
        if sinceDate == nil {
            return "还没启用，上面先按整月口径算。启用后从当天起算，不倒推历史。"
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
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: BusinessLayout.gap) {
                    if isBlank {
                        // 一笔账、一条规则、一份预算都没有：首屏先给一张空状态卡，不摆一排 0.00。
                        // 预算和周期规则全 App 只有这两处入口，空状态下也得留着。
                        blankContent
                    } else {
                        // 卡片入场：每张比上一张晚 50ms 从下面 14pt 滑上来。
                        // 减弱动效时整页一次淡入，不错峰、不位移。
                        overviewBlock
                        coreBlock
                        manageBlock
                        ledgerBlock
                    }
                }
                .padding(.horizontal, BusinessLayout.paddingH)
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .pageBackground()
            .undoInset($undo)
            // 顶部给硬边界（不铺渐变模糊），底部干脆交给底栏的液态玻璃
            .scrollEdgeEffectStyle(.hard, for: .top)
            .scrollEdgeEffectHidden(true, for: .bottom)
            .safeAreaInset(edge: .top, spacing: 0) {
                PageHeader(title: "经营") {
                    SidebarMenuButton()

                    Button {
                        showingVoice = true
                    } label: {
                        HeaderActionIcon(icon: "mic")
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("语音记一笔")
                    .accessibilityHint("说一句就记到这个月的账里")
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            // 第二批：侧边栏打开时不再收底栏；只有收入趋势展开时才收（那时详情是一整页）
            .toolbar(
                trendOpen ? .hidden : .visible,
                for: .tabBar
            )
            .task {
                generatedCount = RecurringRunner.run(context: context, rules: rules).created
            }
            .onAppear(perform: startEntrance)
            .sheet(item: $draft) { item in
                AddEntryView(draft: item)
            }
            .sheet(isPresented: $showingBudget) {
                BudgetSheet(budget: $budget)
            }
            .sheet(isPresented: $showingRule) {
                AddRecurringView()
            }
            .sheet(isPresented: $showingInsight) {
                BusinessInsightSheet(entries: entries)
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
            active: draft != nil || showingBudget || showingRule || showingInsight || showingVoice
        )
    }

    // MARK: 第一层：首屏经营总览

    /// 月份切换 + 一张收入 / 支出 / 结余总览卡：首屏只在这里放数字。
    @ViewBuilder
    private var overviewBlock: some View {
        monthBlock.stagedEntrance(0, appeared: appeared)

        BusinessSummaryCard(
            income: summary.income,
            expense: summary.expense,
            net: summary.net,
            count: monthEntries.count
        )
        .stagedEntrance(1, appeared: appeared)
    }

    // MARK: 第二层：核心功能（三件各自独立入口）

    @ViewBuilder
    private var coreBlock: some View {
        BusinessSectionHeader(title: "核心功能", note: "趋势 · 热力图 · AI 分析")
            .stagedEntrance(2, appeared: appeared)

        trendSlot

        // 连续记账热力图：16 周 × 7 天，统计与画法原样（HabitCard 未改）
        HabitCard(marks: HabitMarks.build(entries: entries))
            .stagedEntrance(4, appeared: appeared)

        // AI 经营分析：看这 30 天的账（入口卡与整页未改）
        insightBlock.stagedEntrance(5, appeared: appeared)
    }

    // MARK: 第三层：经营管理（毛利 / 预算 / 结果 / 现金流）

    @ViewBuilder
    private var manageBlock: some View {
        BusinessSectionHeader(title: "经营管理", note: "毛利 · 预算 · 结果 · 现金")
            .stagedEntrance(6, appeared: appeared)

        BentoRow {
            profitCard
            budgetCard
        }
        .stagedEntrance(7, appeared: appeared)

        if openCard == .profit {
            scopePanel.stagedEntrance(8, appeared: appeared)
        }

        resultBlock.stagedEntrance(9, appeared: appeared)
        forecastBlock.stagedEntrance(10, appeared: appeared)
        // 近 7 天洞察卡（整卡深墨绿）：原先在首屏，V2 下沉到本层，内容与口径未动
        heroBlock.stagedEntrance(11, appeared: appeared)
    }

    // MARK: 第四层：账务管理（周期 / 对账 / 明细 / 客户簿）

    @ViewBuilder
    private var ledgerBlock: some View {
        BusinessSectionHeader(title: "账务管理", note: "周期 · 对账 · 明细 · 客户")
            .stagedEntrance(12, appeared: appeared)

        BentoRow {
            recurringCard
            reconciliationCard
        }
        .stagedEntrance(13, appeared: appeared)

        if openCard == .recurring {
            recurringPanel.stagedEntrance(14, appeared: appeared)
        }
        if openCard == .reconciliation {
            reconciliationPanel.stagedEntrance(14, appeared: appeared)
        }

        detailBlock.stagedEntrance(15, appeared: appeared)
        customerBlock.stagedEntrance(16, appeared: appeared)
    }

    // MARK: 空状态

    @ViewBuilder
    private var blankContent: some View {
        // 月份切换照给（第一层）；总览卡换成空状态卡；预算 / 周期规则 / 客户簿一个都不少
        monthBlock.stagedEntrance(0, appeared: appeared)
        blankBlock.stagedEntrance(1, appeared: appeared)

        BentoRow {
            budgetCard
            recurringCard
        }
        .stagedEntrance(2, appeared: appeared)

        if openCard == .recurring {
            recurringPanel.stagedEntrance(3, appeared: appeared)
        }

        customerBlock.stagedEntrance(4, appeared: appeared)
    }

    private var blankBlock: some View {
        BusinessBlankCard { draft = EntryDraft(date: .now) }
    }

    // MARK: 各张卡

    private var monthBlock: some View {
        BusinessMonthCard(
            title: Business.monthTitle(monthAnchor),
            isCurrentMonth: calendar.isDate(monthAnchor, equalTo: .now, toGranularity: .month),
            footnote: generatedCount > 0 ? "这个月按周期规则补记了 \(generatedCount) 笔。" : nil,
            onShift: { shiftMonth($0) },
            onBackToNow: {
                Haptics.tap()
                withAnimation(Motion.spring) { monthAnchor = .now }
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

    private var profitCard: some View {
        BusinessProfitCard(
            grossProfit: profitSummary.grossProfit,
            income: profitSummary.income,
            cost: profitSummary.cost,
            expanded: openCard == .profit,
            onToggle: { toggleCard(.profit) }
        )
    }

    private var budgetCard: some View {
        BusinessBudgetCard(
            budget: budget,
            expense: summary.expense,
            ratio: budgetRatio,
            overPace: overPace,
            overBudget: overBudget,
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

    private var resultBlock: some View {
        BusinessResultCard(net: profitSummary.net, operating: profitSummary.operating)
    }

    /// 现金流预测：本地算 30/60/90 天，AI 附一句
    private var forecastBlock: some View {
        BusinessForecastCard(entries: entries, rules: rules)
    }

    /// 近 7 天洞察卡（整卡深墨绿）
    private var heroBlock: some View {
        BusinessInsightHero(
            entries: entries,
            monthAnchor: monthAnchor,
            budget: budget,
            monthExpense: summary.expense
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

    private var reconciliationCard: some View {
        BusinessReconciliationCard(
            pendingCount: unreconciled.count,
            pendingTotal: unreconciledTotal,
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

    private var reconciliationPanel: some View {
        BusinessReconciliationPanel(
            monthEntries: monthEntries,
            pending: unreconciled,
            onMark: { markReconciled($0) }
        )
    }

    private var customerBlock: some View {
        BusinessCustomerCard()
    }

    private var insightBlock: some View {
        BusinessInsightCard {
            Haptics.tap()
            showingInsight = true
        }
    }

    private var detailBlock: some View {
        BusinessDetailCard(
            entries: monthEntries,
            showAll: $showAllEntries,
            onEdit: { draft = EntryDraft(entry: $0) },
            onDelete: { delete($0) },
            onAdd: { draft = EntryDraft(date: .now) }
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
        entry.isReconciled = true
        Haptics.success()
        if !SaveHelper.save(context, "标记已对账") {
            entry.isReconciled = false
        }
    }

    // MARK: 入场 / 收入趋势

    /// 卡片错峰入场只拉一次：之后滚到哪张、切回这一页都不重播
    private func startEntrance() {
        guard !appeared else { return }
        appeared = true
    }

    /// 展开收入趋势：0.45 秒内连点只认第一次（不排队）
    private func openTrend() {
        guard !trendOpen else { return }
        guard !trendBusy else { return }

        trendBusy = true
        trendToken += 1
        let mine = trendToken
        Haptics.tap()

        withAnimation(reduceMotion ? Motion.fade : Motion.snappy) {
            trendOpen = true
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(480))
            guard mine == trendToken else { return }
            trendBusy = false
        }
    }

    /// 收回：下滑手势和关闭钮都走这里
    private func closeTrend() {
        guard trendOpen else { return }

        trendBusy = true
        trendToken += 1
        let mine = trendToken

        withAnimation(reduceMotion ? Motion.fade : Motion.snappy) {
            trendOpen = false
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(420))
            guard mine == trendToken else { return }
            trendBusy = false
        }
    }

    // MARK: 删除（带撤销）

    /// 删一笔账：按快照重建，关系（客户）也一并留在原位
    private func delete(_ entry: LedgerEntry) {
        Haptics.soft()
        let snapshot = entry.snapshot
        let title = entry.displayTitle
        withAnimation(Motion.rows(false)) { context.delete(entry) }
        SaveHelper.save(context, "删除这一笔")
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
        withAnimation(Motion.rows(false)) { context.delete(rule) }
        SaveHelper.save(context, "删除周期规则")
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
                SaveHelper.save(context, "恢复周期规则")
            }
        }
    }

    private func shiftMonth(_ delta: Int) {
        if let next = calendar.date(byAdding: .month, value: delta, to: monthAnchor) {
            monthAnchor = next
        }
    }

    /// 语音记的账要落在「正在看的那个月」里：翻到上个月按麦克风，记完得能看见，
    /// 否则按 .now 记进去会跑到当月，用户以为丢了
    private var voiceEntryDate: Date {
        let now = Date.now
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
        let entryDate = voiceEntryDate

        guard let parsed = VoiceEntryParser.parse(text) else {
            let pending = EntryDraft(note: text, date: entryDate)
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
            note: parsed.note,
            isSettled: parsed.isSettled,
            dueDate: parsed.isSettled
                ? nil
                : calendar.date(byAdding: .day, value: 7, to: entryDate),
            date: entryDate
        )
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(520))
            draft = pending
        }
    }
}
