import SwiftUI
import SwiftData

/// 今天页：周条、收款大卡、待收、晨报、配送、明细。
///
/// 第 34 轮只做了拆分（版式和功能没动）：页眉在 `TodayHeader.swift`，
/// 上半截在 `TodaySummary.swift`，待办在 `TodayAgenda.swift`，待收在 `TodayReceivables.swift`，
/// 这里只留状态、数据口径、动作和编排。
struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    /// 侧边栏停靠时把底栏收起来
    @Environment(AppShell.self) private var shell: AppShell?

    @Query(sort: [SortDescriptor(\LedgerEntry.date, order: .reverse)])
    private var entries: [LedgerEntry]
    @Query private var todos: [TodoItem]
    @Query(sort: [SortDescriptor(\Customer.createdAt)])
    private var customers: [Customer]
    @Query(sort: [SortDescriptor(\Delivery.createdAt, order: .reverse)])
    private var deliveries: [Delivery]
    /// 临期货：到期前 3 天的摆今天页
    @Query(sort: [SortDescriptor(\ExpiryItem.expiresAt)])
    private var expiring: [ExpiryItem]

    @State private var selected: Date = Calendar.current.startOfDay(for: .now)
    /// 上次看到的「今天」：跨过零点回到前台时，停在这一天的页面要跟到新的一天
    @State private var knownToday: Date = Calendar.current.startOfDay(for: .now)
    @State private var phase: Phase = .loading
    @State private var draft: EntryDraft?
    @State private var showingVoice = false
    @State private var aiRequest: AIRequest?
    @State private var showingDeliveries = false
    @State private var newDelivery = false
    @State private var editingDelivery: Delivery?
    /// 刚点完「标记已收」的那几笔：先让胶囊变成灰色「已收」，一秒后行才离开待收
    @State private var justSettled: Set<PersistentIdentifier> = []
    /// 待收超过 4 笔时默认只摆前 4 笔，点「还有 N 笔」全部展开
    @State private var showAllReceivables = false
    /// 催款话术那一页（传一组要催的账进去）
    @State private var dunningRequest: DunningRequest?
    /// 今天要送超过 3 单时默认只摆前 3 单，点「还有 N 单」全部展开（同待收）
    @State private var showAllDeliveries = false
    /// 要做的事超过 5 件时默认只摆前 5 件，点「还有 N 件」全部展开（同待收）
    @State private var showAllAgenda = false
    /// 便当格里正展开着的那张小卡（一次只开一张，格子不会被撑得东一块西一块）
    @State private var openCard: OpenCard?
    /// 删掉的账 / 待办 / 配送单：4.5 秒内可以抽回来
    @State private var undo: UndoBanner?

    // MARK: 收款金额隐私（第 20 轮）

    /// 藏金额这一个开关：眼睛和卡角共用它，重启后还在（读的是全局那一份 @Observable 状态）
    private var amountHidden: Bool { Privacy.isHidden }

    // MARK: 冷启动发牌 + 小卡放大（第 18 轮）

    @State private var chromeShown = false
    /// 点小卡放大出来的详情（待办 / 明细）
    @State private var zoomCard: OpenCard?
    @Namespace private var zoomNamespace

    // MARK: 待收催款（Kites 的展开）

    @Namespace private var nudgeNamespace
    /// 横幅是不是已经摊成了卡片 sheet
    @State private var nudgeOpen = false
    @State private var nudgePhase: NudgePhase = .open
    /// 已经亮起小勾的那几行（按顺序错峰加进来）
    @State private var nudgedRows: Set<Int> = []
    /// 今天催完的那一下：今天页多一行记录，横幅文案也换成「已催款」
    @State private var nudgeLog: NudgeLog?
    /// 连点不排队：每次开催递增，旧的等待链看到号变了就退出
    @State private var nudgeToken = 0

    private enum Phase: Equatable {
        case loading
        case ready
        case failed(String)
    }

    /// 便当格里能点开的小卡：点开后在它下面长出一张整行的明细卡
    private enum OpenCard: Equatable {
        case receivables
        case agenda
        case entries
    }

    private let calendar = Calendar.current

    // MARK: 数据

    private var dayEntries: [LedgerEntry] {
        entries.filter { calendar.isDate($0.date, inSameDayAs: selected) }
    }

    /// 今日收款：只算已经收到的钱；没收回来的只进下面的「待收」
    private var dayIncome: Double {
        dayEntries.filter { !$0.isExpense && $0.isSettled }.reduce(0) { $0 + $1.amount }
    }

    private var dayExpense: Double {
        dayEntries.filter { $0.isExpense }.reduce(0) { $0 + $1.amount }
    }

    private var previousIncome: Double {
        guard let previous = calendar.date(byAdding: .day, value: -1, to: selected) else { return 0 }
        return entries
            .filter { calendar.isDate($0.date, inSameDayAs: previous) && !$0.isExpense && $0.isSettled }
            .reduce(0) { $0 + $1.amount }
    }

    private var delta: Double { dayIncome - previousIncome }

    private var deltaText: String {
        // 这天一分没收：只说这一件事，不拿 0 去和前一天比涨跌
        if dayIncome == 0 { return "这天没有收款" }
        if previousIncome == 0 { return "前一天没有收款，不比涨跌" }
        if delta == 0 { return "和前一天一样，都是 \(Privacy.money(dayIncome))" }
        return "比前一天\(delta > 0 ? "多" : "少") \(Privacy.money(abs(delta))) \(delta > 0 ? "↑" : "↓")"
    }

    private var receivables: [LedgerEntry] {
        entries
            .filter { !$0.isExpense && !$0.isSettled }
            .sorted { ($0.dueDate ?? $0.date) < ($1.dueDate ?? $1.date) }
    }

    /// 待收列表显示的那几笔：还没收的 + 刚点完「已收」、正在过渡的那几笔
    private var displayReceivables: [LedgerEntry] {
        entries
            .filter { !$0.isExpense && (!$0.isSettled || justSettled.contains($0.persistentModelID)) }
            .sorted { ($0.dueDate ?? $0.date) < ($1.dueDate ?? $1.date) }
    }

    private var overdueCount: Int {
        receivables.filter { $0.overdueDays != nil }.count
    }

    private var agenda: [TodoItem] {
        todos
            .filter { todo in
                guard !todo.isDone else { return false }
                guard let due = todo.dueDate else { return false }
                return calendar.isDate(due, inSameDayAs: selected) || calendar.startOfDay(for: due) < calendar.startOfDay(for: selected)
            }
            .sorted { ($0.dueDate ?? .now) < ($1.dueDate ?? .now) }
    }

    private var agendaOverdueCount: Int {
        agenda.filter { $0.overdueDays != nil }.count
    }

    private var hasAnything: Bool {
        !dayEntries.isEmpty || !agenda.isEmpty || !dayDeliveries.isEmpty
    }

    /// 空卡片说明：有待收就把话说到位，别和下面的待收卡打架
    private var emptyCardLine: String {
        if receivables.isEmpty {
            return isToday
                ? "来了买卖，记一笔就有数了；没空打字就说一句。"
                : "这天既没有账，也没有要做的事。"
        }
        let count = receivables.count
        return isToday
            ? "还没有新的记账和待办。另有 \(count) 笔钱还没收到，就在旁边。"
            : "这天没有记账和待办。另有 \(count) 笔钱还没收到，就在旁边。"
    }

    private var isToday: Bool { calendar.isDateInToday(selected) }

    /// 今天页只看「今天」这一天的临期货：别的日子翻到也不抢眼
    private var urgentExpiring: [ExpiryItem] {
        guard isToday else { return [] }
        return expiring.filter(\.isUrgent)
    }

    /// 收款大卡的那句副文（藏金额时只提示不看数）
    private var heroSubtitle: String {
        amountHidden ? "金额已隐藏，点金额旁边的眼睛看回来。" : (hasAnything ? deltaText : emptyCardLine)
    }

    /// 本月收款 vs 上月：大卡里那颗小胶囊（只比已经收到的钱，和收入口径一致）
    private var monthDeltaCaption: String {
        let now = Date.now
        guard let thisStart = calendar.dateInterval(of: .month, for: now)?.start,
              let lastStart = calendar.date(byAdding: .month, value: -1, to: thisStart) else {
            return "本月还没有数"
        }

        func settled(from: Date, to: Date) -> Double {
            entries
                .filter { !$0.isExpense && $0.isSettled && $0.date >= from && $0.date < to }
                .reduce(0) { $0 + $1.amount }
        }

        let thisMonth = settled(from: thisStart, to: now)
        let lastMonth = settled(from: lastStart, to: thisStart)

        guard lastMonth > 0 else {
            return thisMonth > 0 ? "本月刚开张" : "本月还没有收款"
        }
        let ratio = (thisMonth - lastMonth) / lastMonth
        let percent = Int((abs(ratio) * 100).rounded())
        if percent == 0 { return "本月与上月持平" }
        return "本月比上月 \(ratio > 0 ? "↑" : "↓") \(percent)%"
    }

    // MARK: 配送

    /// 还没送的单子（不分日期）
    private var pendingDeliveries: [Delivery] {
        deliveries.filter { !$0.isDone }
    }

    /// 落在「屏幕上这天」的待送单：说好今天送的，以及已经过了预约日还没送的
    private var dayDeliveries: [Delivery] {
        pendingDeliveries
            .filter { delivery in
                guard let expected = delivery.expectedAt else {
                    return calendar.isDate(delivery.orderedAt, inSameDayAs: selected)
                }
                return calendar.isDate(expected, inSameDayAs: selected)
                    || calendar.startOfDay(for: expected) < calendar.startOfDay(for: selected)
            }
            .sorted { ($0.expectedAt ?? $0.orderedAt) < ($1.expectedAt ?? $1.orderedAt) }
    }

    private var weekIndex: TodayWeekIndex {
        TodayWeekIndex(entries: entries, todos: todos, anchor: selected, calendar: calendar)
    }

    /// 晨报：只陈述今天的事实，再给一个动作（和卡片同一套口径）
    private var morningLine: String {
        MorningLine.make(
            entries: entries,
            todos: todos,
            pendingDeliveries: calendar.isDateInToday(selected) ? pendingDeliveries.count : 0,
            selected: selected,
            calendar: calendar
        )
    }

    // 播报晨报要读的那句已经搬到侧边栏那一行（`MorningSpeech.text`），这里不再算一遍。

    // MARK: 一次渲染的聚合快照（P1-03）

    /// body 入口算一次、向下传：以前 dayEntries/receivables/agenda 等计算属性
    /// 在一次渲染里被引用数十次，每次都全表 filter/sort。快照单遍扫 entries/todos/deliveries，
    /// 口径、排序与原计算属性逐项一致；动作路径（催款等）仍用原计算属性取最新值。
    struct TodaySnapshot {
        var dayEntries: [LedgerEntry] = []
        var dayIncome = 0.0
        var dayExpense = 0.0
        var previousIncome = 0.0
        var receivables: [LedgerEntry] = []
        var displayReceivables: [LedgerEntry] = []
        var overdueCount = 0
        var agenda: [TodoItem] = []
        var agendaOverdueCount = 0
        var pendingDeliveryCount = 0
        var dayDeliveries: [Delivery] = []
        var urgentExpiring: [ExpiryItem] = []
        var monthDeltaCaption = ""
        var morningLine = ""
        var weekIndex = TodayWeekIndex()
        var paperDueDone = 0
        var paperDueTotal = 0

        var hasAnything: Bool { !dayEntries.isEmpty || !agenda.isEmpty || !dayDeliveries.isEmpty }
    }

    private func makeSnapshot() -> TodaySnapshot {
        var snap = TodaySnapshot()
        let previous = calendar.date(byAdding: .day, value: -1, to: selected)
        let now = Date.now
        let thisStart = calendar.dateInterval(of: .month, for: now)?.start
        let lastStart = thisStart.flatMap { calendar.date(byAdding: .month, value: -1, to: $0) }
        var thisMonth = 0.0
        var lastMonth = 0.0
        var receivablesTotal = 0.0
        let weekRange = ReportPeriod.week.interval(anchor: selected, first: selected, last: selected, calendar: calendar)

        for entry in entries {
            if calendar.isDate(entry.date, inSameDayAs: selected) {
                snap.dayEntries.append(entry)
                if entry.isExpense { snap.dayExpense += entry.amount }
                else if entry.isSettled { snap.dayIncome += entry.amount }
            } else if let previous, calendar.isDate(entry.date, inSameDayAs: previous),
                      !entry.isExpense, entry.isSettled {
                snap.previousIncome += entry.amount
            }
            if !entry.isExpense {
                if !entry.isSettled {
                    snap.receivables.append(entry)
                    receivablesTotal += entry.amount
                    if entry.overdueDays != nil { snap.overdueCount += 1 }
                }
                if !entry.isSettled || justSettled.contains(entry.persistentModelID) {
                    snap.displayReceivables.append(entry)
                }
                if entry.isSettled, let thisStart, let lastStart {
                    if entry.date >= thisStart && entry.date < now { thisMonth += entry.amount }
                    else if entry.date >= lastStart && entry.date < thisStart { lastMonth += entry.amount }
                }
            }
            if weekRange.contains(entry.date) {
                let day = calendar.startOfDay(for: entry.date)
                snap.weekIndex.marked.insert(day)
                if !entry.isExpense && entry.isSettled {
                    snap.weekIndex.totals[day, default: 0] += entry.amount
                }
            }
        }
        let byDue: (LedgerEntry, LedgerEntry) -> Bool = { ($0.dueDate ?? $0.date) < ($1.dueDate ?? $1.date) }
        snap.receivables.sort(by: byDue)
        snap.displayReceivables.sort(by: byDue)

        var openTodos = 0
        for todo in todos {
            if !todo.isDone { openTodos += 1 }
            if let due = todo.dueDate {
                if weekRange.contains(due) {
                    snap.weekIndex.marked.insert(calendar.startOfDay(for: due))
                }
                if calendar.isDate(due, inSameDayAs: selected) {
                    snap.paperDueTotal += 1
                    if todo.isDone { snap.paperDueDone += 1 }
                }
                if !todo.isDone,
                   calendar.isDate(due, inSameDayAs: selected)
                    || calendar.startOfDay(for: due) < calendar.startOfDay(for: selected) {
                    snap.agenda.append(todo)
                    if todo.overdueDays != nil { snap.agendaOverdueCount += 1 }
                }
            }
        }
        snap.agenda.sort { ($0.dueDate ?? .now) < ($1.dueDate ?? .now) }

        for delivery in deliveries where !delivery.isDone {
            snap.pendingDeliveryCount += 1
            let inDay: Bool
            if let expected = delivery.expectedAt {
                inDay = calendar.isDate(expected, inSameDayAs: selected)
                    || calendar.startOfDay(for: expected) < calendar.startOfDay(for: selected)
            } else {
                inDay = calendar.isDate(delivery.orderedAt, inSameDayAs: selected)
            }
            if inDay { snap.dayDeliveries.append(delivery) }
        }
        snap.dayDeliveries.sort { ($0.expectedAt ?? $0.orderedAt) < ($1.expectedAt ?? $1.orderedAt) }

        if isToday {
            snap.urgentExpiring = expiring.filter(\.isUrgent)
        }

        if thisStart == nil || lastStart == nil {
            snap.monthDeltaCaption = "本月还没有数"
        } else if lastMonth <= 0 {
            snap.monthDeltaCaption = thisMonth > 0 ? "本月刚开张" : "本月还没有收款"
        } else {
            let ratio = (thisMonth - lastMonth) / lastMonth
            let percent = Int((abs(ratio) * 100).rounded())
            snap.monthDeltaCaption = percent == 0
                ? "本月与上月持平"
                : "本月比上月 \(ratio > 0 ? "↑" : "↓") \(percent)%"
        }

        // 晨报口径与 MorningLine.make 一致（待收/逾期/未做完/待送/今日进账）
        var parts: [String] = []
        if !snap.receivables.isEmpty {
            parts.append("待收 \(snap.receivables.count) 笔 \(Money.text(receivablesTotal))")
        }
        if snap.overdueCount > 0 { parts.append("其中 \(snap.overdueCount) 笔逾期") }
        if openTodos > 0 { parts.append("\(openTodos) 件没做完") }
        let pending = calendar.isDateInToday(selected) ? snap.pendingDeliveryCount : 0
        if pending > 0 { parts.append("\(pending) 单外卖没送") }
        if calendar.isDateInToday(selected) && snap.dayIncome == 0 {
            parts.append("今天还没有进账")
        }
        snap.morningLine = parts.isEmpty ? "今天没有待办，也没有欠款。" : parts.joined(separator: "，") + "。"
        return snap
    }

    private func heroSubtitle(_ snap: TodaySnapshot) -> String {
        if amountHidden { return "金额已隐藏，点金额旁边的眼睛看回来。" }
        if snap.hasAnything {
            if snap.dayIncome == 0 { return "这天没有收款" }
            if snap.previousIncome == 0 { return "前一天没有收款，不比涨跌" }
            let delta = snap.dayIncome - snap.previousIncome
            if delta == 0 { return "和前一天一样，都是 \(Privacy.money(snap.dayIncome))" }
            return "比前一天\(delta > 0 ? "多" : "少") \(Privacy.money(abs(delta))) \(delta > 0 ? "↑" : "↓")"
        }
        if snap.receivables.isEmpty {
            return isToday
                ? "来了买卖，记一笔就有数了；没空打字就说一句。"
                : "这天既没有账，也没有要做的事。"
        }
        return isToday
            ? "还没有新的记账和待办。另有 \(snap.receivables.count) 笔钱还没收到，就在旁边。"
            : "这天没有记账和待办。另有 \(snap.receivables.count) 笔钱还没收到，就在旁边。"
    }

    // MARK: 视图

    var body: some View {
        let snapshot = phase == .ready ? makeSnapshot() : TodaySnapshot()
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: SodaSpacing.module) {
                    content(snapshot)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            // 页底：T1 起全 App 统一为令牌 background（浅白 / 深中性近黑），
            // 铺满整屏（含安全区），不再铺壁纸；页眉直接浮在它上面（`band: .none`）。
            .pageBackground()
            .undoInset($undo)
            // 顶上是页眉浮在壁纸上：内容滚到标题后面时用系统那道柔和边缘化一下，
            // 不再铺一条不透明的带子（那样深色下会切成上下两块）
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectHidden(true, for: .bottom)
            .safeAreaInset(edge: .top, spacing: 0) {
                TodayHeaderBar(date: selected, onVoice: { showingVoice = true }, onAdd: { draft = EntryDraft(date: selected) })
            }
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .onChange(of: showTabBar, initial: true) { _, visible in
                if visible { shell?.hiddenTabBars.remove(.today) }
                else { shell?.hiddenTabBars.insert(.today) }
            }
            .onChange(of: shell?.showTodayFromWidget, initial: true) { _, value in
                guard value == true else { return }
                selected = calendar.startOfDay(for: .now)
                shell?.showTodayFromWidget = false
            }
            .onChange(of: zoomCard != nil || nudgeOpen, initial: true) { _, blocked in
                if blocked { shell?.blockedTabBars.insert(.today) }
                else { shell?.blockedTabBars.remove(.today) }
            }
            .overlay { zoomOverlay(snapshot) }
            // 催款卡片压在页面上（连页眉一起盖住，背景变暗）
            .overlay {
                TodayNudgeOverlay(
                    isOpen: nudgeOpen,
                    entries: snapshot.receivables,
                    overdueCount: snapshot.overdueCount,
                    phase: nudgePhase,
                    checked: nudgedRows,
                    namespace: nudgeNamespace,
                    reduceMotion: reduceMotion,
                    onClose: closeNudge,
                    onNudge: nudgeAll,
                    onDetail: openReceivablesPanel
                )
            }
            // T4：首屏挂上去了（布局完成、真的在屏上）
            // Batch 2：同一个位置开 HOME 高频窗口（50ms × 1.5s，到点自停），不改页面结构
            .onAppear {
                Perf.mark(.todayMounted); Perf.marker("M1", "body#1 已求值（loading 单卡态），玻璃卡树尚未建")
                Perf.homeWindowStart()
            }
            .task {
                if phase == .loading { await load() }
                await bootDeal()
                // T5：这一页启动时要干的活全做完了（查账 + 发牌）
                Perf.mark(.todayTasks)
            }
            .onChange(of: selected) { _, _ in
                draft = nil
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                refreshToday()
            }
            .sheet(item: $draft) { item in
                AddEntryView(draft: item)
            }
            .sheet(isPresented: $showingVoice) {
                VoiceRecordSheet { voiceDraft in
                    // 语音页收完再弹确认卡（两个 sheet 同时弹会丢）
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(460))
                        draft = voiceDraft
                    }
                }
            }
            .sheet(item: $aiRequest) { request in
                AIView(mode: request.seed == nil ? .assistant : .morning, seed: request.seed)
            }
            .sheet(isPresented: $showingDeliveries) {
                DeliveryListView()
            }
            .sheet(item: $dunningRequest) { request in
                DunningSheet(entries: request.entries)
            }
            .sheet(isPresented: $newDelivery) {
                DeliveryEditorView()
            }
            .sheet(item: $editingDelivery) { delivery in
                DeliveryEditorView(delivery: delivery)
            }
        }
        // NAV-02：本页所有局部 sheet 汇总上报，版本介绍不在它们头上抢着弹
        .presentationBlocker(
            "today",
            active: draft != nil || showingVoice || aiRequest != nil
                || showingDeliveries || dunningRequest != nil
                || newDelivery || editingDelivery != nil
                || showingDeliveries || newDelivery || dunningRequest != nil
                || editingDelivery != nil
        )
    }

    // MARK: 便当格

    @ViewBuilder
    private func content(_ snap: TodaySnapshot) -> some View {
        switch phase {
        case .loading:
            BentoPanel {
                CardLine(showsDivider: false) {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("正在核对这天的账…")
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                    }
                }
            }

        case .failed(let message):
            BentoPanel {
                CardLine(showsDivider: false) {
                    EmptyStateView(
                        icon: "exclamationmark.triangle",
                        title: "这页没读出来",
                        message: message
                    ) {
                        Button("再读一次") {
                            phase = .loading
                            Task { await load() }
                        }
                        .buttonStyle(InkSolidButtonStyle())
                    }
                }
            }

        case .ready:
            let index = snap.weekIndex
            VStack(spacing: TodayLayout.gap) {
                TodayHeroCard(
                    income: snap.dayIncome,
                    expense: snap.dayExpense,
                    isToday: isToday,
                    amountHidden: amountHidden,
                    subtitle: heroSubtitle(snap),
                    monthCaption: snap.monthDeltaCaption,
                    onSetHidden: { Privacy.setHidden($0) },
                    selected: $selected,
                    isMarked: { index.marked.contains(calendar.startOfDay(for: $0)) },
                    weeklyIncome: { index.totals[calendar.startOfDay(for: $0)] ?? 0 }
                )

            }
            let excluded = hiddenSections
            if isToday && !amountHidden {
                priorityLine(snap, hidden: excluded)
            }
            ForEach(HomeSection.order(layout).filter { !excluded.contains($0) }, id: \.self) { section in
                homeModule(section, snap)
                if section == .summary && excluded.contains(.money) && openCard == .receivables {
                    homeModule(.money, snap)
                }
            }
        }
    }

    @ViewBuilder private func priorityLine(_ snap: TodaySnapshot, hidden: Set<HomeSection>) -> some View {
        if !hidden.contains(.deliveries), snap.dayDeliveries.contains(where: { $0.lateMinutes != nil }) {
            priorityButton("有配送已超过约定时间", icon: "bicycle", warning: true) { showingDeliveries = true }
        } else if !hidden.contains(.tasks), snap.agendaOverdueCount > 0 {
            priorityButton("\(snap.agendaOverdueCount) 项待办已逾期", icon: "clock", warning: true) { openZoom(.agenda) }
        } else if !hidden.contains(.money), snap.overdueCount > 0 {
            priorityButton("\(snap.overdueCount) 笔款项已逾期", icon: "wallet.bifold", warning: true) { openNudge() }
        } else if !hidden.contains(.deliveries), !snap.dayDeliveries.isEmpty {
            priorityButton("今天还有 \(snap.dayDeliveries.count) 单待送", icon: "bicycle") { showingDeliveries = true }
        } else if !hidden.contains(.tasks), !snap.agenda.isEmpty {
            priorityButton("今天还有 \(snap.agenda.count) 项待办", icon: "checklist") { openZoom(.agenda) }
        }
    }

    private func priorityButton(_ title: String, icon: String, warning: Bool = false,
                                action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(warning ? Color.orange : Color.secondary)
                Text(title).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.pressScale)
    }

    @AppStorage("soda.home.order") private var layout = ""
    @AppStorage("soda.home.hidden") private var hiddenLayout = ""
    private var hiddenSections: Set<HomeSection> { HomeSection.decode(hiddenLayout) }

    @ViewBuilder private func homeModule(_ section: HomeSection, _ snap: TodaySnapshot) -> some View {
        switch section {
        case .summary:
            BentoRow {
                    paperTaskMini(snap)
                    BentoStatCard(label: "待收款", value: Privacy.money(snap.receivables.reduce(0) { $0 + $1.amount }), sentence: "\(snap.receivables.count) 笔待结算", icon: "wallet.bifold", tone: .ink) { openNudge() }
                }
        case .assistant:
            Button {
                    aiRequest = AIRequest(seed: nil)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "sparkles").font(.title2.weight(.semibold))
                            .foregroundStyle(Brand.color)
                            .frame(width: 46, height: 46)
                            .background(Brand.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("AI 中心").font(PaperType.headline).foregroundStyle(Color.primary)
                            Text("查账、试算增收或识别小票").font(.caption).foregroundStyle(Ink.secondary)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Ink.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard()
                }
                .buttonStyle(.pressScale)
        case .quick:
            TodayHeroActions(
                    onIncome: { draft = EntryDraft(date: selected) },
                    onExpense: {
                        draft = EntryDraft(
                            isExpense: true,
                            category: Categories.expense[0],
                            date: selected
                        )
                    }
                )
        case .tasks:
            TodayAgendaCard(
                agenda: snap.agenda,
                overdueCount: snap.agendaOverdueCount,
                title: isToday ? "今日待办" : "这天待办",
                emptyLine: isToday ? "今天没有要做的事。" : "这天没有要做的事。",
                zoomed: zoomCard == .agenda,
                namespace: zoomNamespace,
                onOpen: { openZoom(.agenda) },
                onToggle: { toggle($0) }
            )
        case .money:
            VStack(spacing: TodayLayout.gap) {
            if !hiddenSections.contains(.money) {
            TodayReceivableBanner(
                entries: snap.receivables,
                overdueCount: snap.overdueCount,
                log: nudgeLog,
                isOpen: nudgeOpen,
                namespace: nudgeNamespace,
                reduceMotion: reduceMotion,
                onOpen: openNudge
            )

            if let nudgeLog { nudgeActivity(nudgeLog) }
            }

            if openCard == .receivables {
                TodayReceivablesPanel(
                    entries: snap.displayReceivables,
                    outstanding: snap.receivables,
                    showAll: $showAllReceivables,
                    onSettle: { markSettled($0) },
                    onDunning: { dunningRequest = DunningRequest(entries: snap.receivables) }
                )
            }
            }
        case .brief:
            BentoRow {
                TodayMorningCard(isToday: isToday, line: Privacy.text(snap.morningLine)) {
                    aiRequest = AIRequest(seed: snap.morningLine)
                }

                detailCard(snap)
            }
        case .deliveries:
            deliveryBlock(snap)
        case .expiry:
            if !snap.urgentExpiring.isEmpty {
                ExpiryTodayCard(items: snap.urgentExpiring)
            }
        case .festival:
            FestivalTodayCard()

        }
    }

    private func paperTaskMini(_ snap: TodaySnapshot) -> some View {
        let done = snap.paperDueDone
        let total = snap.paperDueTotal
        return Button { openZoom(.agenda) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(isToday ? "今日待办" : "这天待办").font(.caption.weight(.semibold)).foregroundStyle(Ink.secondary)
                Text("\(done)/\(total)").font(PaperType.metric).monospacedDigit()
                    .foregroundStyle(Color.primary).minimumScaleFactor(0.65).lineLimit(1)
                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { index in
                        let fill = total > 0 && Double(index + 1) / 5 <= Double(done) / Double(total)
                        Capsule().fill(fill ? Brand.color : Color.secondary.opacity(0.18)).frame(height: 5)
                    }
                }.accessibilityHidden(true)
                Text("\(snap.agenda.count) 件待处理（含逾期）").font(.caption).foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .glassCard()
        }.buttonStyle(.pressScale)
            .accessibilityElement(children: .combine)
    }

    /// 催完多出来的一行：几点、几家、多少钱
    private func nudgeActivity(_ log: NudgeLog) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Brand.color)

            Text("\(log.at.clockText) 催了 \(log.count) 家 · \(Privacy.money(log.total))")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(Ink.secondary)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        .accessibilityElement(children: .combine)
    }

    // MARK: 催款动作

    private var nudgeSpring: Animation? { Motion.snappy(reduceMotion) }

    private func openNudge() {
        guard !nudgeOpen, !receivables.isEmpty else { return }
        if hiddenSections.contains(.money) {
            withAnimation(Motion.present(reduceMotion)) { openCard = openCard == .receivables ? nil : .receivables }
            return
        }
        Haptics.tap()
        nudgePhase = .open
        nudgedRows = []
        withAnimation(nudgeSpring) { nudgeOpen = true }
    }

    private func closeNudge() {
        guard nudgeOpen else { return }
        Haptics.tap()
        nudgeToken += 1
        let token = nudgeToken
        withAnimation(nudgeSpring) { nudgeOpen = false }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(420))
            guard token == nudgeToken, !nudgeOpen else { return }
            nudgePhase = .open
            nudgedRows = []
        }
    }

    /// 一次催完：按钮先压缩变绿，然后每行 60ms 错峰亮一颗小勾，全部亮完成功震动，
    /// 停一下就缩回横幅。连点不会排队——重复调用在第一句就被挡回去。
    private func nudgeAll() {
        guard nudgeOpen, nudgePhase == .open else { return }
        let items = receivables
        guard !items.isEmpty else { return }

        nudgeToken += 1
        let token = nudgeToken
        let total = items.reduce(0) { $0 + $1.amount }

        withAnimation(nudgeSpring) { nudgePhase = .nudging }

        Task { @MainActor in
            for index in items.indices {
                try? await Task.sleep(for: .milliseconds(60))
                guard token == nudgeToken else { return }
                withAnimation(nudgeSpring) { _ = nudgedRows.insert(index) }
            }

            guard token == nudgeToken else { return }
            Haptics.success()
            withAnimation(nudgeSpring) { nudgePhase = .done }

            try? await Task.sleep(for: .milliseconds(820))
            guard token == nudgeToken else { return }

            // 缩回横幅：文案换成「已催款」，今天页多一行记录
            withAnimation(nudgeSpring) {
                nudgeLog = NudgeLog(count: items.count, total: total, at: .now)
                nudgeOpen = false
            }

            try? await Task.sleep(for: .milliseconds(500))
            guard token == nudgeToken else { return }
            nudgedRows = []
            nudgePhase = .open
        }
    }

    /// 卡片里那条「逐笔标记已收」：收起卡片，展开原来那张可逐笔已收的明细
    private func openReceivablesPanel() {
        Haptics.tap()
        nudgeToken += 1
        withAnimation(nudgeSpring) { nudgeOpen = false }
        nudgePhase = .open
        nudgedRows = []
        withAnimation(Motion.present(reduceMotion)) { openCard = .receivables }
    }

    // MARK: 配送（跨整行）

    @ViewBuilder
    private func deliveryBlock(_ snap: TodaySnapshot) -> some View {
        let all = snap.dayDeliveries
        let items = showAllDeliveries ? all : Array(all.prefix(3))

        if !items.isEmpty {
            BentoPanel(
                title: "今天要送",
                note: "\(all.count) 单",
                footnote: snap.pendingDeliveryCount > all.count
                    ? "另有 \(snap.pendingDeliveryCount - all.count) 单排在别的日子，在配送列表里。"
                    : nil
            ) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, delivery in
                    CardLine(showsDivider: index < items.count - 1 || all.count > items.count) {
                        DeliveryRow(delivery: delivery) {
                            editingDelivery = delivery
                        }
                        .contextMenu {
                            if !delivery.isDone {
                                Button("标为已送达", systemImage: "checkmark.circle") {
                                    markDelivered(delivery)
                                }
                            }
                            Button("删除这一单", systemImage: "trash", role: .destructive) {
                                deleteDelivery(delivery)
                            }
                        }
                        .accessibilityAction(named: "标为已送达") {
                            markDelivered(delivery)
                        }
                    }
                }

                if all.count > items.count {
                    CardLine(showsDivider: false) {
                        Button {
                            Haptics.tap()
                            withAnimation(Motion.rows(reduceMotion)) { showAllDeliveries = true }
                        } label: {
                            HStack(spacing: 6) {
                                Text("还有 \(all.count - items.count) 单 · 全部展开")
                                Image(systemName: "chevron.down")
                                    .font(.caption2.weight(.semibold))
                                Spacer(minLength: 0)
                            }
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("还有 \(all.count - items.count) 单今天要送，全部展开")
                    }
                }

                CardLine(showsDivider: false) {
                    Button {
                        showingDeliveries = true
                    } label: {
                        HStack(spacing: 8) {
                            Label(
                                snap.pendingDeliveryCount > all.count
                                    ? "全部配送（待送 \(snap.pendingDeliveryCount) 单）"
                                    : "配送列表",
                                systemImage: "list.bullet"
                            )
                            .font(.subheadline)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Ink.tertiary)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 小卡：明细

    private func detailCard(_ snap: TodaySnapshot) -> some View {
        BentoStatCard(
            label: "当天明细",
            value: snap.dayEntries.isEmpty ? "没有" : "\(snap.dayEntries.count) 笔",
            sentence: detailSentence(snap),
            icon: "list.bullet.rectangle",
            expanded: zoomCard == .entries
        ) {
            openZoom(.entries)
        }
        .opacity(zoomCard == .entries ? 0 : 1)
        .modifier(ZoomGrow(id: ZoomID.entries, namespace: zoomNamespace, isSource: zoomCard != .entries, reduceMotion: reduceMotion))
    }

    private func detailSentence(_ snap: TodaySnapshot) -> String {
        if snap.dayEntries.isEmpty { return isToday ? "今天还没有记账。" : "这天还没有记账。" }
        return "收 \(Privacy.money(snap.dayIncome)) · 支 \(Privacy.money(snap.dayExpense))"
    }

    /// 一行明细：点开就改这一笔（和待收行区分开：那一行是去客户页）
    @ViewBuilder
    private func detailRow(_ entry: LedgerEntry) -> some View {
        let detail: String = {
            if let customer = entry.customer {
                return "\(customer.name) · \(entry.date.clockText) · \(entry.category)"
            }
            return "\(entry.date.clockText) · \(Categories.name(isExpense: entry.isExpense)) · \(entry.category)"
        }()

        Button {
            draft = EntryDraft(entry: entry)
        } label: {
            LedgerRowView(
                title: entry.displayTitle,
                detail: detail,
                status: StatusDescriptor.entry(entry),
                amount: entry.amount,
                isExpense: entry.isExpense
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint("点开可以改这一笔")
    }

    // MARK: 动作

    /// 底栏只在发牌结束后才露出来。
    /// Paper dock 只随页面入场隐藏；抽屉打开不影响底栏位置。
    private var showTabBar: Bool {
        chromeShown
    }

    // MARK: 冷启动发牌

    /// 开屏还在演时先等着（最多 2 秒），交班后才发牌；热启动直接全额到位
    ///
    /// 钉在 `@MainActor`：下面每个 `Task.sleep` 之后都要改 `@State`，
    /// 不显式回到主线程就会变成后台线程改 SwiftUI 状态。
    @MainActor
    private func bootDeal() async {
        var waited = 0
        while LaunchDeal.shared.splashUp, waited < 70 {
            try? await Task.sleep(for: .milliseconds(30))
            waited += 1
        }
        guard LaunchDeal.shared.claim() else {
            revealAll()
            return
        }
        // 原生风格：不做发牌动效，直接摆正到位
        revealAll()
    }

    /// 不演：直接摆正（热启动、减弱动效、已经播过）
    private func revealAll() {
        Perf.marker("M4b", "首页准备完成")
        chromeShown = true
        LaunchDeal.shared.settle()
    }

    // MARK: 小卡放大进详情

    /// 点小卡：卡片自己长成一张详情（matchedGeometry，唯一源是详情），背景变暗；返回反向播放。
    /// 详情是实色纸面板（不是玻璃）：整屏大玻璃会把底下的字透上来，读不清。
    @ViewBuilder
    private func zoomOverlay(_ snap: TodaySnapshot) -> some View {
        if let card = zoomCard {
            ZStack {
                Color.black
                    .opacity(0.42)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { closeZoom() }
                    .accessibilityLabel("收起详情")
                    .accessibilityAddTraits(.isButton)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(card == .agenda ? "要做的事" : "当天明细")
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .foregroundStyle(.primary)
                                .accessibilityAddTraits(.isHeader)

                            Text(zoomSubline(card, snap))
                                .font(.caption)
                                .foregroundStyle(Ink.secondary)
                        }

                        Spacer(minLength: 8)

                        Button { closeZoom() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.primary)
                                .frame(width: 30, height: 30)
                                .background(Color.primary.opacity(0.08), in: Circle())
                                .contentShape(Circle())
                        }
                        .buttonStyle(.pressScale)
                        .accessibilityLabel("收起详情")
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 12)

                    Rectangle()
                        .fill(Paper.hairline)
                        .frame(height: 0.5)

                    if needsZoomScroll(card, snap) {
                        ScrollView {
                            zoomRows(card, snap)
                        }
                        .scrollIndicators(.hidden)
                        .frame(maxHeight: 430)
                    } else {
                        zoomRows(card, snap)
                    }

                    Rectangle()
                        .fill(Paper.hairline)
                        .frame(height: 0.5)

                    Text(zoomFootnote(card))
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                }
                .padding(.bottom, 2)
                // 弹层统一走实色面板（不是玻璃）：整屏大玻璃会把底下的字透上来
                .solidPanel(radius: Radius.sheet)
                .padding(.horizontal, 16)
                .modifier(
                    ZoomGrow(
                        id: card == .agenda ? ZoomID.agenda : ZoomID.entries,
                        namespace: zoomNamespace,
                        isSource: true,
                        reduceMotion: reduceMotion
                    )
                )
            }
            .transition(.opacity)
        }
    }

    private func zoomSubline(_ card: OpenCard, _ snap: TodaySnapshot) -> String {
        if card == .agenda {
            return snap.agenda.isEmpty ? "今天没有要做的事" : "\(snap.agenda.count) 件未完成"
        }
        if snap.dayEntries.isEmpty { return isToday ? "今天还没有记账" : "这天还没有记账" }
        return "收 \(Privacy.money(snap.dayIncome)) · 支 \(Privacy.money(snap.dayExpense))"
    }

    /// 行数少时按内容高（不把面板拉成满屏），多时才给滚动
    private func needsZoomScroll(_ card: OpenCard, _ snap: TodaySnapshot) -> Bool {
        if card == .agenda { return snap.agenda.count > 5 }
        return snap.dayEntries.count > 5
    }

    private func zoomFootnote(_ card: OpenCard) -> String {
        card == .agenda ? "点圆圈完成，点标题编辑，长按可删除。" : "点一行就改这一笔；长按可以删除。"
    }

    @ViewBuilder
    private func zoomRows(_ card: OpenCard, _ snap: TodaySnapshot) -> some View {
        VStack(spacing: 0) {
            if card == .agenda {
                TodayAgendaZoomRows(
                    agenda: snap.agenda,
                    showAll: $showAllAgenda,
                    onToggle: { toggle($0) },
                    onDelete: { deleteTodo($0) }
                )
            } else {
                entriesZoomRows(snap)
            }
        }
    }

    @ViewBuilder
    private func entriesZoomRows(_ snap: TodaySnapshot) -> some View {
        if snap.dayEntries.isEmpty {
            TodayZoomRow(showsDivider: false) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(isToday ? "今天还没有记账。" : "这天还没有记账。")
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                    Button("记一笔") {
                        closeZoom()
                        draft = EntryDraft(date: selected)
                    }
                    .buttonStyle(InkSolidButtonStyle())
                }
            }
        } else {
            ForEach(Array(snap.dayEntries.enumerated()), id: \.element.id) { index, entry in
                TodayZoomRow(showsDivider: index < snap.dayEntries.count - 1) {
                    detailRow(entry)
                        .contextMenu {
                            Button("删除这笔", systemImage: "trash", role: .destructive) {
                                deleteEntry(entry)
                            }
                        }
                }
            }
        }
    }

    private func openZoom(_ card: OpenCard) {
        Haptics.tap()
        if card == .agenda { showAllAgenda = false }
        withAnimation(Motion.snappy(reduceMotion)) { zoomCard = card }
    }

    private func closeZoom() {
        Haptics.tap()
        showAllAgenda = false
        withAnimation(Motion.snappy(reduceMotion)) { zoomCard = nil }
    }

    @MainActor
    private func load() async {
        do {
            var probe = FetchDescriptor<LedgerEntry>()
            probe.fetchLimit = 1
            _ = try context.fetch(probe)
            Perf.marker("M2", "phase→.ready：body#2 自下一次求值起建卡（近似，非上屏）"); phase = .ready; DispatchQueue.main.async { Perf.marker("M5", "≈本轮主线程提交之后（近似：不代表 GPU 上屏完成）") }
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// 回到前台：本来就停在「今天」的话，跨过零点就自动跟到新的一天
    private func refreshToday() {
        let today = calendar.startOfDay(for: .now)
        guard !calendar.isDate(today, inSameDayAs: knownToday) else { return }
        if calendar.isDate(selected, inSameDayAs: knownToday) {
            selected = today
        }
        knownToday = today
    }

    private func markSettled(_ entry: LedgerEntry) {
        let id = entry.persistentModelID
        // 胶囊先变灰「已收」（弹簧过渡），一秒后这一行才从待收里离开
        justSettled.insert(id)
        withAnimation(Motion.pill(reduceMotion)) {
            entry.isSettled = true
        }
        // 写不进去就把这一下退回来，别让人以为已经收过了
        guard SaveHelper.save(context, "标记已收") else {
            withAnimation(Motion.pill(reduceMotion)) { entry.isSettled = false }
            justSettled.remove(id)
            return
        }

        Haptics.success()
        // 灵动岛提示条：已收多少钱、谁给的；点胶囊回到这一笔
        IslandToastCenter.shared.show(
            IslandToast(
                icon: "checkmark.circle.fill",
                title: "已收 " + Privacy.money(entry.amount),
                subtitle: entry.customer?.nameLine ?? entry.displayTitle,
                action: { IslandRouter.shared.open(entry) }
            )
        )

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1100))
            withAnimation(Motion.rows(reduceMotion)) {
                _ = justSettled.remove(id)
            }
        }
    }

    private func toggle(_ todo: TodoItem) {
        guard withAnimation(Motion.rows(reduceMotion), {
            SaveHelper.setDone(todo, to: !todo.isDone, in: context)
        }) else { return }
        if todo.isDone { Feedback.play(.checked) } else { Haptics.tap() }
    }

    private func markDelivered(_ delivery: Delivery) {
        let previous = delivery.deliveredAt
        delivery.deliveredAt = .now
        guard SaveHelper.save(context, "标为已送达") else {
            delivery.deliveredAt = previous
            return
        }
        Haptics.success()
    }

    // MARK: 删除（都能撤销）

    private func deleteTodo(_ todo: TodoItem) {
        let reminderID = Reminders.identifier(for: todo)
        let snapshot = todo.snapshot
        guard withAnimation(Motion.rows(reduceMotion), {
            SaveHelper.transaction(context, "删除待办") { context.delete(todo) }
        }) else { return }
        Feedback.play(.deleted)
        Reminders.cancel(identifier: reminderID)
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "已删除待办「\(snapshot.title)」") {
                snapshot.restore(in: context)
            }
        }
    }

    private func deleteEntry(_ entry: LedgerEntry) {
        let snapshot = entry.snapshot
        guard withAnimation(Motion.rows(reduceMotion), {
            SaveHelper.transaction(context, "删除这一笔") { context.delete(entry) }
        }) else { return }
        Feedback.play(.deleted)
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "已删除「\(snapshot.note.isEmpty ? snapshot.category : snapshot.note)」") {
                snapshot.restore(in: context)
            }
        }
    }

    private func deleteDelivery(_ delivery: Delivery) {
        let snapshot = delivery.snapshot
        guard withAnimation(Motion.rows(reduceMotion), {
            SaveHelper.transaction(context, "删除配送单") { context.delete(delivery) }
        }) else { return }
        Feedback.play(.deleted)
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "已删除「\(snapshot.guestName.isEmpty ? "这一单" : snapshot.guestName)」") {
                snapshot.restore(in: context)
            }
        }
    }
}

struct TodayWeekIndex {
    var marked = Set<Date>()
    var totals = [Date: Double]()
    init() {}
    init(entries: [LedgerEntry], todos: [TodoItem], anchor: Date, calendar: Calendar) {
        let range = ReportPeriod.week.interval(anchor: anchor, first: anchor, last: anchor, calendar: calendar)
        for entry in entries where range.contains(entry.date) {
            let day = calendar.startOfDay(for: entry.date)
            marked.insert(day)
            if !entry.isExpense && entry.isSettled { totals[day, default: 0] += entry.amount }
        }
        for task in todos {
            if let due = task.dueDate, range.contains(due) { marked.insert(calendar.startOfDay(for: due)) }
        }
    }
}

enum HomeSection: String, CaseIterable {
    case summary, assistant, quick, tasks, money, brief, deliveries, expiry, festival
    var title: String {
        switch self {
        case .summary: "待办与待收概览"
        case .assistant: "AI 中心"
        case .quick: "快速收支"
        case .tasks: "待办清单"
        case .money: "待收款提醒"
        case .brief: "晨报与明细"
        case .deliveries: "配送"
        case .expiry: "临期提醒"
        case .festival: "节日提醒"
        }
    }
    static func decode(_ value: String) -> Set<Self> {
        Set(value.split(separator: ",").compactMap { Self(rawValue: String($0)) })
    }
    static func order(_ value: String) -> [Self] {
        var seen = Set<Self>()
        let saved = value.split(separator: ",").compactMap { Self(rawValue: String($0)) }
        return (saved + allCases).filter { seen.insert($0).inserted }
    }
}
struct HomeLayoutSettings: View {
    @ViewBuilder private func priorityLine(_ snap: TodaySnapshot, hidden: Set<HomeSection>) -> some View {
        if !hidden.contains(.deliveries), snap.dayDeliveries.contains(where: { $0.lateMinutes != nil }) {
            priorityButton("有配送已超过约定时间", icon: "bicycle", warning: true) { showingDeliveries = true }
        } else if !hidden.contains(.tasks), snap.agendaOverdueCount > 0 {
            priorityButton("\(snap.agendaOverdueCount) 项待办已逾期", icon: "clock", warning: true) { openZoom(.agenda) }
        } else if !hidden.contains(.money), snap.overdueCount > 0 {
            priorityButton("\(snap.overdueCount) 笔款项已逾期", icon: "wallet.bifold", warning: true) { openNudge() }
        } else if !hidden.contains(.deliveries), !snap.dayDeliveries.isEmpty {
            priorityButton("今天还有 \(snap.dayDeliveries.count) 单待送", icon: "bicycle") { showingDeliveries = true }
        } else if !hidden.contains(.tasks), !snap.agenda.isEmpty {
            priorityButton("今天还有 \(snap.agenda.count) 项待办", icon: "checklist") { openZoom(.agenda) }
        }
    }

    private func priorityButton(_ title: String, icon: String, warning: Bool = false,
                                action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(warning ? Color.orange : Color.secondary)
                Text(title).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.pressScale)
    }

    @AppStorage("soda.home.order") private var layout = ""
    @AppStorage("soda.home.hidden") private var hidden = ""
    var body: some View {
        List {
            Section {
                ForEach(HomeSection.order(layout), id: \.self) { section in
                    Toggle(section.title, isOn: Binding(get: {
                        !HomeSection.decode(hidden).contains(section)
                    }, set: { show in
                        var set = HomeSection.decode(hidden)
                        if show { set.remove(section) } else { set.insert(section) }
                        hidden = set.map(\.rawValue).sorted().joined(separator: ",")
                    })).settingsRow()
                }.onMove { source, target in
                    var values = HomeSection.order(layout)
                    values.move(fromOffsets: source, toOffset: target)
                    layout = values.map(\.rawValue).joined(separator: ",")
                }
            } header: { Text("拖动排序，关闭开关可隐藏") }
            footer: { Text("日期和营业总览固定在顶部。临期等提醒仅在有内容时出现，隐藏模块会保留原数据。") }
            Button("恢复默认布局") { layout = ""; hidden = "" }.settingsRow()
        }.environment(\.editMode, .constant(.active)).settingsListChrome()
    }
}
