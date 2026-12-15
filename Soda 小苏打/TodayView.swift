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

    /// 开屏交班后的那一下发牌：冷启动一次，热启动不播
    @State private var launch = LaunchDeal.shared
    @State private var deal: DealPhase = .waiting
    @State private var weekShown = false
    /// 底栏最后淡入：发牌时先藏着，摆正之后才让它回来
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

    private func marked(_ day: Date) -> Bool {
        entries.contains { calendar.isDate($0.date, inSameDayAs: day) } ||
        todos.contains { todo in
            guard let due = todo.dueDate else { return false }
            return calendar.isDate(due, inSameDayAs: day)
        }
    }

    private func income(on day: Date) -> Double {
        entries
            .filter { calendar.isDate($0.date, inSameDayAs: day) && !$0.isExpense && $0.isSettled }
            .reduce(0) { $0 + $1.amount }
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

    // MARK: 视图

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    TodayWeekCard(
                        selected: $selected,
                        isMarked: { marked($0) },
                        income: { income(on: $0) }
                    )
                    .opacity(weekShown ? 1 : 0)
                    .offset(y: weekShown ? 0 : -8)

                    TodayDayCaption(date: selected)
                        .opacity(weekShown ? 1 : 0)

                    content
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
                TodayHeaderBar { showingVoice = true }
            }
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(showTabBar ? .visible : .hidden, for: .tabBar)
            .overlay { zoomOverlay }
            // 催款卡片压在页面上（连页眉一起盖住，背景变暗）
            .overlay {
                TodayNudgeOverlay(
                    isOpen: nudgeOpen,
                    entries: receivables,
                    overdueCount: overdueCount,
                    phase: nudgePhase,
                    checked: nudgedRows,
                    namespace: nudgeNamespace,
                    reduceMotion: reduceMotion,
                    onClose: closeNudge,
                    onNudge: nudgeAll,
                    onDetail: openReceivablesPanel
                )
            }
            // 发牌那 1 秒里点哪里都是「跳过」
            .overlay { dealSkipper }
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
    private var content: some View {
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
            // 第一焦点：收款主卡（数据、折角、隐藏开关、记收入/记支出全部原样）
            VStack(spacing: TodayLayout.gap) {
                TodayHeroCard(
                    income: dayIncome,
                    expense: dayExpense,
                    isToday: isToday,
                    amountHidden: amountHidden,
                    subtitle: heroSubtitle,
                    monthCaption: monthDeltaCaption,
                    onSetHidden: { Privacy.setHidden($0) }
                )

                // 卡下双胶囊：记收入 / 记支出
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
            }
            .modifier(DealIn(phase: deal, index: 0, tilt: -6, drift: CGSize(width: 4, height: 0), piled: true, reduceMotion: reduceMotion))

            // 第二焦点：今日待办（整行一张普通卡片材质；直接勾掉 + 查看全部走原放大详情）
            TodayAgendaCard(
                agenda: agenda,
                overdueCount: agendaOverdueCount,
                title: isToday ? "今日待办" : "这天待办",
                emptyLine: isToday ? "今天没有要做的事。" : "这天没有要做的事。",
                zoomed: zoomCard == .agenda,
                namespace: zoomNamespace,
                onOpen: { openZoom(.agenda) },
                onToggle: { toggle($0) }
            )
            .modifier(DealIn(phase: deal, index: 1, tilt: 4, drift: CGSize(width: 22, height: -54), piled: true, reduceMotion: reduceMotion))

            // —— 首屏之后：其他经营内容（全部保留、入口不变） ——
            TodayReceivableBanner(
                entries: receivables,
                overdueCount: overdueCount,
                log: nudgeLog,
                isOpen: nudgeOpen,
                namespace: nudgeNamespace,
                reduceMotion: reduceMotion,
                onOpen: openNudge
            )
            .modifier(DealIn(phase: deal, index: 2, tilt: 5, drift: CGSize(width: 26, height: -110), piled: true, reduceMotion: reduceMotion))

            if let nudgeLog { nudgeActivity(nudgeLog) }

            if openCard == .receivables {
                TodayReceivablesPanel(
                    entries: displayReceivables,
                    outstanding: receivables,
                    showAll: $showAllReceivables,
                    onSettle: { markSettled($0) },
                    onDunning: { dunningRequest = DunningRequest(entries: receivables) }
                )
            }

            BentoRow {
                TodayMorningCard(isToday: isToday, line: Privacy.text(morningLine)) {
                    aiRequest = AIRequest(seed: morningLine)
                }

                detailCard
            }
            .modifier(DealIn(phase: deal, index: 3, tilt: -4, drift: CGSize(width: -18, height: -192), piled: true, reduceMotion: reduceMotion))

            deliveryBlock
                .modifier(DealIn(phase: deal, index: 4, tilt: 7, drift: CGSize(width: 22, height: -336), piled: true, reduceMotion: reduceMotion))

            if !urgentExpiring.isEmpty {
                ExpiryTodayCard(items: urgentExpiring)
                    .modifier(DealIn(phase: deal, index: 5, tilt: -5, drift: CGSize(width: -14, height: -420), piled: true, reduceMotion: reduceMotion))
            }

            FestivalTodayCard()
                .modifier(DealIn(phase: deal, index: 5, tilt: 4, drift: CGSize(width: 16, height: -470), piled: true, reduceMotion: reduceMotion))
        }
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
    private var deliveryBlock: some View {
        let all = dayDeliveries
        let items = showAllDeliveries ? all : Array(all.prefix(3))

        if !items.isEmpty {
            BentoPanel(
                title: "今天要送",
                note: "\(all.count) 单",
                footnote: pendingDeliveries.count > all.count
                    ? "另有 \(pendingDeliveries.count - all.count) 单排在别的日子，在配送列表里。"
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
                                pendingDeliveries.count > all.count
                                    ? "全部配送（待送 \(pendingDeliveries.count) 单）"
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

    private var detailCard: some View {
        BentoStatCard(
            label: "当天明细",
            value: dayEntries.isEmpty ? "没有" : "\(dayEntries.count) 笔",
            sentence: detailSentence,
            icon: "list.bullet.rectangle",
            expanded: zoomCard == .entries
        ) {
            openZoom(.entries)
        }
        .opacity(zoomCard == .entries ? 0 : 1)
        .modifier(ZoomGrow(id: ZoomID.entries, namespace: zoomNamespace, isSource: zoomCard != .entries, reduceMotion: reduceMotion))
    }

    private var detailSentence: String {
        if dayEntries.isEmpty { return isToday ? "今天还没有记账。" : "这天还没有记账。" }
        return "收 \(Privacy.money(dayIncome)) · 支 \(Privacy.money(dayExpense))"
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
    /// 第二批：侧边栏打开时不再收底栏——底栏保持原生位置、不参与缩放，和浮层卡片同时在场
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
        await runDeal()
    }

    /// 不演：直接摆正（热启动、减弱动效、已经播过）
    private func revealAll() {
        deal = .landed; Perf.marker("M4b", "发牌落定 deal=.landed（动画关键帧）")
        weekShown = true
        chromeShown = true
        LaunchDeal.shared.settle()
    }

    /// 发牌：小堆 → 错峰摆正 → 周条淡入 → 底栏最后回来（总时长约 1 秒）
    @MainActor
    private func runDeal() async {
        if reduceMotion {
            withAnimation(Motion.fade) { revealAll() }
            return
        }

        // 1. 一摞歪斜的小卡先淡入（角度、缩放、位移都在 DealIn 里）
        withAnimation(.easeOut(duration: 0.18)) { deal = .pile }
        Haptics.soft()

        // 2. 摆正飞回自己的位置：每张晚 60ms 出发
        try? await Task.sleep(for: .milliseconds(210))
        guard deal == .pile else { return }
        deal = .landed; Perf.marker("M4b", "发牌落定 deal=.landed（动画关键帧）")

        // 3. 周条淡入（最上面那条先落定）
        try? await Task.sleep(for: .milliseconds(270))
        guard deal == .landed else { return }
        withAnimation(.easeOut(duration: 0.22)) { weekShown = true }
        Haptics.tap()

        // 4. 底栏最后回来（系统自己带一段淡入）
        try? await Task.sleep(for: .milliseconds(170))
        guard deal == .landed else { return }
        withAnimation(.easeOut(duration: 0.2)) { chromeShown = true }
        // 入场全部摆定：首次介绍可以弹了
        LaunchDeal.shared.settle()
    }

    /// 点一下跳过：直接摆正，不拖泥带水
    private func skipDeal() {
        guard deal != .landed else { return }
        Haptics.tap()
        withAnimation(Motion.snappy(reduceMotion)) { revealAll() }
    }

    /// 发牌期间铺一层透明板：点哪里都算跳过
    @ViewBuilder
    private var dealSkipper: some View {
        if deal != .landed {
            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .onTapGesture(perform: skipDeal)
                .accessibilityLabel("跳过入场动效")
                .accessibilityAddTraits(.isButton)
        }
    }

    // MARK: 小卡放大进详情

    /// 点小卡：卡片自己长成一张详情（matchedGeometry，唯一源是详情），背景变暗；返回反向播放。
    /// 详情是实色纸面板（不是玻璃）：整屏大玻璃会把底下的字透上来，读不清。
    @ViewBuilder
    private var zoomOverlay: some View {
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
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.primary)
                                .accessibilityAddTraits(.isHeader)

                            Text(zoomSubline(card))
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

                    if needsZoomScroll(card) {
                        ScrollView {
                            zoomRows(card)
                        }
                        .scrollIndicators(.hidden)
                        .frame(maxHeight: 430)
                    } else {
                        zoomRows(card)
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

    private func zoomSubline(_ card: OpenCard) -> String {
        if card == .agenda {
            return agenda.isEmpty ? "今天没有要做的事" : "\(agenda.count) 件未完成"
        }
        if dayEntries.isEmpty { return isToday ? "今天还没有记账" : "这天还没有记账" }
        return "收 \(Privacy.money(dayIncome)) · 支 \(Privacy.money(dayExpense))"
    }

    /// 行数少时按内容高（不把面板拉成满屏），多时才给滚动
    private func needsZoomScroll(_ card: OpenCard) -> Bool {
        if card == .agenda { return agenda.count > 5 }
        return dayEntries.count > 5
    }

    private func zoomFootnote(_ card: OpenCard) -> String {
        card == .agenda ? "点一下勾掉；长按可以删除。" : "点一行就改这一笔；长按可以删除。"
    }

    @ViewBuilder
    private func zoomRows(_ card: OpenCard) -> some View {
        VStack(spacing: 0) {
            if card == .agenda {
                TodayAgendaZoomRows(
                    agenda: agenda,
                    showAll: $showAllAgenda,
                    onToggle: { toggle($0) },
                    onDelete: { deleteTodo($0) }
                )
            } else {
                entriesZoomRows
            }
        }
    }

    @ViewBuilder
    private var entriesZoomRows: some View {
        if dayEntries.isEmpty {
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
            ForEach(Array(dayEntries.enumerated()), id: \.element.id) { index, entry in
                TodayZoomRow(showsDivider: index < dayEntries.count - 1) {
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
            _ = try context.fetch(FetchDescriptor<LedgerEntry>())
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

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1100))
            withAnimation(Motion.rows(reduceMotion)) {
                _ = justSettled.remove(id)
            }
        }
    }

    private func toggle(_ todo: TodoItem) {
        // 勾选、文字变灰、行滑走：同一个 spring
        withAnimation(Motion.rows(reduceMotion)) {
            todo.isDone.toggle()
            todo.completedAt = todo.isDone ? .now : nil
        }
        // 今天页勾掉了也要把提醒撤掉；撤销后再把提醒挂回去
        if todo.isDone {
            Feedback.play(.checked)
            Reminders.cancel(for: todo)
        } else if todo.reminderDate != nil {
            Reminders.schedule(for: todo)
        }
        SaveHelper.save(context, "勾掉这件事")
    }

    private func markDelivered(_ delivery: Delivery) {
        Haptics.success()
        let previous = delivery.deliveredAt
        delivery.deliveredAt = .now
        if !SaveHelper.save(context, "标为已送达") {
            delivery.deliveredAt = previous
        }
    }

    // MARK: 删除（都能撤销）

    private func deleteTodo(_ todo: TodoItem) {
        Reminders.cancel(for: todo)
        Feedback.play(.deleted)
        let snapshot = todo.snapshot
        withAnimation(Motion.rows(reduceMotion)) {
            context.delete(todo)
        }
        SaveHelper.save(context, "删除待办")
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "已删除待办「\(snapshot.title)」") {
                snapshot.restore(in: context)
            }
        }
    }

    private func deleteEntry(_ entry: LedgerEntry) {
        Feedback.play(.deleted)
        let snapshot = entry.snapshot
        withAnimation(Motion.rows(reduceMotion)) {
            context.delete(entry)
        }
        SaveHelper.save(context, "删除这一笔")
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "已删除「\(snapshot.note.isEmpty ? snapshot.category : snapshot.note)」") {
                snapshot.restore(in: context)
            }
        }
    }

    private func deleteDelivery(_ delivery: Delivery) {
        Feedback.play(.deleted)
        let snapshot = delivery.snapshot
        withAnimation(Motion.rows(reduceMotion)) {
            context.delete(delivery)
        }
        SaveHelper.save(context, "删除配送单")
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "已删除「\(snapshot.guestName.isEmpty ? "这一单" : snapshot.guestName)」") {
                snapshot.restore(in: context)
            }
        }
    }
}
