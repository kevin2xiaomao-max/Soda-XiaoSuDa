import SwiftUI
import SwiftData

// MARK: - 工作台
//
// 侧边栏「常用」第一行。一页看完早上要用的东西：
// 日期 + 天气 + 晨报播报 → 经营大格（整页唯一一张深墨绿渐变卡）
// → 今日三件事（可勾）→ 天气 / 节日 / 临期 三小格 → RSS 精选 3 条
// → 快捷六格 → 番茄钟 → 车况（从小工具页搬过来）。
//
// 版式沿用全 App 的便当格：左右 16、间距 12、圆角 24（Radius.card）。
// 一页只有一张渐变主卡；其余全是液态玻璃，玻璃里不再叠玻璃（卡内按钮用实色胶囊）。
// 数据全部现取：账本、待办、临期、阅读缓存、天气缓存、车况缓存，都不另存一份。

struct WorkbenchView: View {
    /// 从侧边栏整屏打开时走页眉制（App 自己的大标题 + 关闭）
    var asPage: Bool = true

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 点了「经营明细」要切到经营页：侧边栏那一层把 AppShell 放进了环境
    @Environment(AppShell.self) private var shell: AppShell?

    @Query(sort: [SortDescriptor(\LedgerEntry.date, order: .reverse)])
    private var entries: [LedgerEntry]
    @Query private var todos: [TodoItem]
    @Query(sort: [SortDescriptor(\ExpiryItem.expiresAt)])
    private var expiring: [ExpiryItem]
    @Query(sort: [SortDescriptor(\Delivery.createdAt, order: .reverse)])
    private var deliveries: [Delivery]

    /// 经营页那张预算卡用的同一个键：这里只读，不改
    @AppStorage("monthlyBudget") private var budget: Double = 0

    @State private var reading = ReadingStore.shared
    @State private var car = CarStore.shared
    @State private var reader = VoiceReader.shared

    /// 天气读缓存（小工具 → 天气那份）；过期就按上次的城市/坐标刷一次
    @State private var weather: WeatherSnapshot?
    @State private var festivals: [Festival] = []
    @State private var appeared = false

    @State private var sheet: WorkbenchSheet?
    @State private var route: WorkbenchRoute?

    // 番茄钟：25 分钟一轮，只在这台手机上数，不排通知
    private static let pomodoroTotal = 25 * 60
    @State private var pomodoroLeft = WorkbenchView.pomodoroTotal
    @State private var pomodoroRunning = false
    @State private var pomodoroDone = false

    /// 和侧边栏「晨报播报」同一个 id：同一时刻只读一段，两边不会抢着念
    private static let briefID = "workbench-brief"

    private let calendar = Calendar.current

    // MARK: - 数据（全部复用现有口径）

    private var todayEntries: [LedgerEntry] {
        entries.filter { calendar.isDateInToday($0.date) }
    }

    /// 今日收款：只算已经收到的钱（和今天页、经营页、播报同一套口径）
    private var todayIncome: Double {
        todayEntries.filter { !$0.isExpense && $0.isSettled }.reduce(0) { $0 + $1.amount }
    }

    private var todayIncomeCount: Int {
        todayEntries.filter { !$0.isExpense && $0.isSettled }.count
    }

    private var todayExpense: Double {
        todayEntries.filter(\.isExpense).reduce(0) { $0 + $1.amount }
    }

    /// 待收：没收回来的钱（不分日子）
    private var receivables: [LedgerEntry] {
        entries.filter { !$0.isExpense && !$0.isSettled }
    }

    private var receivableTotal: Double {
        receivables.reduce(0) { $0 + $1.amount }
    }

    private var overdueCount: Int {
        receivables.filter { $0.overdueDays != nil }.count
    }

    private var monthExpense: Double {
        entries
            .filter { $0.isExpense && calendar.isDate($0.date, equalTo: .now, toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
    }

    private var pendingDeliveries: Int {
        deliveries.filter { !$0.isDone }.count
    }

    private var urgentExpiring: [ExpiryItem] {
        expiring.filter { !$0.isHandled && $0.daysLeft <= 3 }
    }

    private var pendingExpiring: [ExpiryItem] {
        expiring.filter { !$0.isHandled }
    }

    /// 今日三件事：逾期 → 今天到期 → 没定日子 → 以后，各取前几件，凑三件
    private var todoPicks: [TodoItem] {
        let today = calendar.startOfDay(for: .now)
        let open = todos.filter { !$0.isDone }

        let overdue = open
            .filter { todo in
                guard let due = todo.dueDate else { return false }
                return calendar.startOfDay(for: due) < today
            }
            .sorted { ($0.dueDate ?? .now) < ($1.dueDate ?? .now) }

        let dueToday = open
            .filter { todo in
                guard let due = todo.dueDate else { return false }
                return calendar.isDate(due, inSameDayAs: today)
            }
            .sorted { ($0.dueDate ?? .now) < ($1.dueDate ?? .now) }

        let undated = open
            .filter { $0.dueDate == nil }
            .sorted { $0.createdAt < $1.createdAt }

        let future = open
            .filter { todo in
                guard let due = todo.dueDate else { return false }
                return calendar.startOfDay(for: due) > today
            }
            .sorted { ($0.dueDate ?? .now) < ($1.dueDate ?? .now) }

        return Array((overdue + dueToday + undated + future).prefix(3))
    }

    /// RSS 精选：先挑没读的，不够就拿最新那几条
    private var feedPicks: [ReadingArticle] {
        let unread = reading.articles.filter { !$0.isRead }
        return Array((unread.isEmpty ? reading.articles : unread).prefix(3))
    }

    private var festival: Festival? { festivals.first }

    private var greeting: String {
        switch calendar.component(.hour, from: .now) {
        case 5..<11: "早上好"
        case 11..<14: "中午好"
        case 14..<18: "下午好"
        default: "晚上好"
        }
    }

    private var morningLine: String {
        MorningLine.make(
            entries: entries,
            todos: todos,
            pendingDeliveries: pendingDeliveries,
            selected: .now,
            calendar: calendar
        )
    }

    // MARK: - 视图

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Radius.gap) {
                headerCard.stagedEntrance(0, appeared: appeared)
                businessHero.stagedEntrance(1, appeared: appeared)
                todosCard.stagedEntrance(2, appeared: appeared)
                trioRow.stagedEntrance(3, appeared: appeared)
                feedCard.stagedEntrance(4, appeared: appeared)
                quickGrid.stagedEntrance(5, appeared: appeared)
                pomodoroCard.stagedEntrance(6, appeared: appeared)
                carCell.stagedEntrance(7, appeared: appeared)

                Text("工作台上的数字都是现从账本、待办、临期、阅读和天气里取的，这一页自己不存东西；点哪一格就进哪一页。")
                    .formNote()
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .pageBackground()
        .scrollEdgeEffectStyle(.hard, for: .top)
        .pageChrome("工作台", enabled: asPage, closeLabel: "关闭工作台") { dismiss() }
        .onAppear {
            appeared = true
            weather = WeatherCache.snapshot
            if festivals.isEmpty { festivals = FestivalMath.upcoming() }
        }
        .task {
            await refreshWeatherIfStale()
            weather = WeatherCache.snapshot
            await reading.refreshIfNeeded()
            // 车况只在打开这一页时读一次（一分钟内不重复问）
            await car.refreshIfNeeded()
        }
        // 番茄钟：running 一变就换一条计时链，暂停 / 重置都不会留下旧的那条
        .task(id: pomodoroRunning) {
            guard pomodoroRunning else { return }
            while pomodoroRunning && pomodoroLeft > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                if pomodoroRunning { pomodoroLeft = max(pomodoroLeft - 1, 0) }
            }
            guard pomodoroLeft == 0 else { return }
            pomodoroRunning = false
            pomodoroDone = true
            Haptics.success()
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .entry:
                AddEntryView(draft: EntryDraft(date: .now))
            case .ask:
                AIView(mode: .assistant, seed: nil)
            case .todo:
                TodoEditorView(defaultDate: .now)
            }
        }
        .fullScreenCover(item: $route) { item in
            switch item {
            case .reading:
                ReadingView(asPage: true)
            case .customers:
                // 和侧栏的客户簿同一套：包一层导航栈，点客户行才能推入详情并返回
                NavigationStack {
                    CustomersView(asPage: true)
                }
            case .car:
                CarPage { route = nil }
            case .weather:
                WeatherTool { route = nil }
            case .festival:
                FestivalTool { route = nil }
            case .expiry:
                ExpiryTool { route = nil }
            case .calculator:
                CalculatorTool { route = nil }
            case .paycode:
                PayCodeTool { route = nil }
            }
        }
        // 关掉这一页就闭嘴：读一半跟到别的页面去比不读还恼人
        .onDisappear { VoiceReader.shared.stop() }
        // NAV-02：本页局部 sheet / 全屏路由汇总上报
        .presentationBlocker("workbench", active: sheet != nil || route != nil)
    }

    // MARK: 顶部：日期 + 天气 + 晨报播报

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Date.now.shortDay)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(.primary)
                        .accessibilityAddTraits(.isHeader)

                    Text("\(Date.now.weekdayShort) · \(greeting)")
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                }

                Spacer(minLength: 8)

                briefButton
            }

            Button {
                Haptics.tap()
                reader.stop()
                route = .weather
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: weatherSummary.icon)
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(weatherSummary.warns ? Warning.color : Brand.color)
                        .frame(width: 30)
                        .environment(\.locale, Locale(identifier: "en_US"))
                        .accessibilityHidden(true)

                    Text(weatherSummary.temp)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(weatherSummary.text)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text(weatherSummary.detail)
                            .font(.caption2)
                            .foregroundStyle(Ink.tertiary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Ink.tertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("天气，\(weatherSummary.text)，\(weatherSummary.temp)。\(weatherSummary.detail)")
            .accessibilityHint("打开小工具里的天气")

            Rectangle()
                .fill(Paper.hairline)
                .frame(height: 0.5)

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "sun.horizon")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Ink.tertiary)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                Text(Privacy.text(morningLine))
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("晨报：\(Privacy.text(morningLine))")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
    }

    /// 播报晨报：和侧边栏那一行读的是同一段话（MorningSpeech），再点一下停
    private var briefButton: some View {
        let speaking = reader.isSpeaking(id: Self.briefID)

        return Button {
            Haptics.tap()
            reader.toggle(
                MorningSpeech.text(
                    entries: entries,
                    todos: todos,
                    car: car.snapshot
                ),
                id: Self.briefID
            )
        } label: {
            HStack(spacing: 6) {
                Image(systemName: speaking ? "stop.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .accessibilityHidden(true)

                Text(speaking ? "停止" : "播报")
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
            }
        }
        .buttonStyle(.outlineCapsule(compact: true))
        .accessibilityLabel(speaking ? "停止播报晨报" : "播报晨报")
    }

    private struct WeatherSummary {
        var icon: String
        var temp: String
        var text: String
        var detail: String
        var warns: Bool
    }

    private var weatherSummary: WeatherSummary {
        guard let snapshot = weather else {
            return WeatherSummary(
                icon: "cloud.sun",
                temp: "—",
                text: "天气还没读过",
                detail: "点开查一次，只发城市坐标",
                warns: false
            )
        }

        let rain = WeatherCache.rainSentence
        var detail = snapshot.city + " · " + snapshot.updatedAt.clockText + " 更新"
        if !rain.isEmpty { detail += " · " + rain }

        return WeatherSummary(
            icon: WeatherCode.icon(snapshot.code),
            temp: "\(Int(snapshot.temp.rounded()))°",
            text: WeatherCode.text(snapshot.code),
            detail: detail,
            warns: WeatherCode.isWet(snapshot.code)
        )
    }

    // MARK: 经营大格（整页唯一一张深墨绿渐变卡）

    private var businessHero: some View {
        WorkbenchBusinessHero(
            todayIncome: todayIncome,
            todayIncomeCount: todayIncomeCount,
            todayExpense: todayExpense,
            receivableTotal: receivableTotal,
            receivableCount: receivables.count,
            overdueCount: overdueCount,
            budget: budget,
            monthExpense: monthExpense
        ) {
            Haptics.tap()
            reader.stop()
            shell?.tab = .business
            dismiss()
        }
    }

    // MARK: 今日三件事

    private var todosCard: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("今日三件事")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 8)

                Text(todoPicks.isEmpty ? "都清了" : "\(todoPicks.count) 件")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Ink.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if todoPicks.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("今天还没有排到的事。")
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)

                    Button {
                        Haptics.tap()
                        sheet = .todo
                    } label: {
                        Label("加一件待办", systemImage: "plus")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.outlineCapsule(compact: true))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
                .padding(.top, 2)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(todoPicks.enumerated()), id: \.element.id) { index, todo in
                        todoRow(todo)

                        if index < todoPicks.count - 1 {
                            Rectangle()
                                .fill(Paper.hairline.opacity(0.55))
                                .frame(height: 0.5)
                                .padding(.leading, 48)
                        }
                    }
                }
            }

            Rectangle()
                .fill(Paper.hairline)
                .frame(height: 0.5)

            Text("点一下就是做完了；勾掉的会自己退出这三件。")
                .font(.caption)
                .foregroundStyle(Ink.tertiary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
        .glassCard(.light)
    }

    private func todoRow(_ todo: TodoItem) -> some View {
        Button {
            complete(todo)
        } label: {
            HStack(spacing: 12) {
                CheckCircle(isDone: false, tone: todo.checkTone, size: 22)

                VStack(alignment: .leading, spacing: 3) {
                    Text(todo.title)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(dueLine(todo))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(todo.overdueDays != nil ? Warning.ink : Ink.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Ink.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(todo.title)，\(dueLine(todo))")
        .accessibilityHint("点一下标为做完")
    }

    private func dueLine(_ todo: TodoItem) -> String {
        guard let due = todo.dueDate else { return "没定日子" }
        if let days = todo.overdueDays { return "逾期 \(days) 天" }
        if calendar.isDateInToday(due) { return "今天" + due.timeSuffix }
        return due.dayTitle + due.timeSuffix
    }

    // MARK: 天气 / 节日 / 临期（三小格）

    private var trioRow: some View {
        HStack(alignment: .top, spacing: Radius.gap) {
            WorkbenchMiniCell(
                icon: weatherSummary.icon,
                value: weatherSummary.temp,
                title: "天气",
                warns: weatherSummary.warns,
                label: "天气，\(weatherSummary.text)，\(weatherSummary.temp)"
            ) {
                Haptics.tap()
                reader.stop()
                route = .weather
            }

            WorkbenchMiniCell(
                icon: festival?.icon ?? "party.popper",
                value: festival.map { $0.daysLeft == 0 ? "今天" : "\($0.daysLeft) 天" } ?? "—",
                title: festival?.name ?? "节日",
                warns: (festival?.daysLeft ?? 99) <= 7,
                label: festival.map { "节日倒计时，\($0.name)还有 \($0.daysLeft) 天" } ?? "节日倒计时"
            ) {
                Haptics.tap()
                reader.stop()
                route = .festival
            }

            WorkbenchMiniCell(
                icon: "calendar.badge.clock",
                value: urgentExpiring.isEmpty ? "\(pendingExpiring.count) 件" : "\(urgentExpiring.count) 件",
                title: "临期",
                warns: !urgentExpiring.isEmpty,
                label: urgentExpiring.isEmpty
                    ? "临期，\(pendingExpiring.count) 件还没处理"
                    : "临期，\(urgentExpiring.count) 件三天内到期"
            ) {
                Haptics.tap()
                reader.stop()
                route = .expiry
            }
        }
    }

    // MARK: RSS 精选 3 条

    private var feedCard: some View {
        BentoPanel(
            title: "RSS 精选",
            note: feedPicks.isEmpty ? nil : "\(feedPicks.count) 条",
            footnote: "来自订阅源，只读标题；点一条进阅读页看正文。"
        ) {
            if feedPicks.isEmpty {
                CardLine(showsDivider: false) {
                    HStack(spacing: 10) {
                        Text(reading.refreshing ? "正在拉取订阅…" : "还没有文章，去阅读页下拉刷新一次。")
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 8)

                        Button("打开阅读") {
                            Haptics.tap()
                            reader.stop()
                            route = .reading
                        }
                        .buttonStyle(.outlineCapsule(compact: true))
                    }
                }
            } else {
                ForEach(Array(feedPicks.enumerated()), id: \.element.id) { index, article in
                    CardLine(showsDivider: index < feedPicks.count - 1) {
                        Button {
                            Haptics.tap()
                            reader.stop()
                            route = .reading
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                SourceBadge(sourceName: article.sourceName, tint: nil, size: 30)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(article.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)

                                    Text("\(article.sourceName) · \(article.relativeText)")
                                        .font(.caption2)
                                        .monospacedDigit()
                                        .foregroundStyle(Ink.tertiary)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(article.sourceName)，\(article.title)，\(article.relativeText)")
                        .accessibilityHint("打开阅读页")
                    }
                }
            }
        }
    }

    // MARK: 快捷六格

    private var quickGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("快捷")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Ink.secondary)
                .padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: Radius.gap),
                    GridItem(.flexible(), spacing: Radius.gap),
                    GridItem(.flexible(), spacing: Radius.gap)
                ],
                spacing: Radius.gap
            ) {
                ForEach(QuickAction.allCases) { action in
                    Button {
                        run(action)
                    } label: {
                        VStack(spacing: 7) {
                            Image(systemName: action.icon)
                                .font(.system(size: 19, weight: .regular))
                                .foregroundStyle(Brand.color)
                                .frame(height: 22)
                                .environment(\.locale, Locale(identifier: "en_US"))
                                .accessibilityHidden(true)

                            Text(action.title)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 76)
                        .padding(.vertical, 8)
                        .glassCard(.light)
                        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel(action.title)
                    .accessibilityHint(action.hint)
                }
            }
        }
    }

    // MARK: 番茄钟

    private var pomodoroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label("番茄钟", systemImage: "timer")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 8)

                Text(pomodoroStateText)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(1)
            }

            HStack(alignment: .center, spacing: 12) {
                Text(pomodoroClock)
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(pomodoroDone ? Brand.color : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Spacer(minLength: 8)

                if pomodoroLeft < Self.pomodoroTotal || pomodoroDone {
                    Button("重置") {
                        Haptics.tap()
                        resetPomodoro()
                    }
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .frame(minHeight: 44)
                    .accessibilityLabel("番茄钟重置到 25 分钟")
                }

                Button {
                    togglePomodoro()
                } label: {
                    Label(
                        pomodoroRunning ? "暂停" : (pomodoroDone ? "再来一轮" : "开始"),
                        systemImage: pomodoroRunning ? "pause.fill" : "play.fill"
                    )
                    .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.outlineCapsule(compact: true))
                .accessibilityLabel(pomodoroRunning ? "暂停番茄钟" : "开始番茄钟")
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(0.08))

                    Capsule(style: .continuous)
                        .fill(pomodoroDone ? Brand.color : Brand.color.opacity(0.85))
                        .frame(width: max(geo.size.width * pomodoroProgress, pomodoroLeft < Self.pomodoroTotal ? 4 : 0))
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)

            Text("25 分钟专注，中间可以暂停；到点只震一下，不排通知、不打扰账本。")
                .font(.caption2)
                .foregroundStyle(Ink.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light)
        .accessibilityElement(children: .contain)
    }

    private var pomodoroClock: String {
        String(format: "%02d:%02d", pomodoroLeft / 60, pomodoroLeft % 60)
    }

    private var pomodoroStateText: String {
        if pomodoroDone { return "这一轮完成了" }
        if pomodoroRunning { return "专注中" }
        if pomodoroLeft < Self.pomodoroTotal { return "已暂停" }
        return "还没开始"
    }

    private var pomodoroProgress: Double {
        guard Self.pomodoroTotal > 0 else { return 0 }
        let used = Double(Self.pomodoroTotal - pomodoroLeft) / Double(Self.pomodoroTotal)
        return min(max(used, 0), 1)
    }

    private func togglePomodoro() {
        Haptics.tap()
        if pomodoroDone || pomodoroLeft == 0 {
            pomodoroLeft = Self.pomodoroTotal
            pomodoroDone = false
            pomodoroRunning = true
            return
        }
        pomodoroRunning.toggle()
    }

    private func resetPomodoro() {
        pomodoroRunning = false
        pomodoroDone = false
        pomodoroLeft = Self.pomodoroTotal
    }

    // MARK: 车况（从小工具页搬过来的那一格）

    private var carCell: some View {
        Button {
            Haptics.tap()
            reader.stop()
            route = .car
        } label: {
            CarTile()
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("车况，点开看电量、续航、锁和胎压")
    }

    // MARK: 动作

    private func complete(_ todo: TodoItem) {
        Haptics.success()
        Feedback.play(.checked)
        withAnimation(Motion.rows(reduceMotion)) {
            todo.isDone = true
            todo.completedAt = .now
        }
        // 勾掉了就把提醒撤掉：到点不该再为做完的事响
        Reminders.cancel(for: todo)
        SaveHelper.save(context, "勾掉这件事")
    }

    private func run(_ action: QuickAction) {
        Haptics.tap()
        reader.stop()
        switch action {
        case .entry:
            sheet = .entry
        case .search:
            sheet = .ask
        case .reading:
            route = .reading
        case .dunning:
            route = .customers
        case .calculator:
            route = .calculator
        case .paycode:
            route = .paycode
        }
    }

    /// 有缓存就先用缓存；过期（或从没读过但有城市/坐标）就按上次那个地方刷一次。
    /// 一次都没选过城市就不自己去要定位，留给天气页。
    private func refreshWeatherIfStale() async {
        if let snapshot = WeatherCache.snapshot,
           Date.now.timeIntervalSince(snapshot.updatedAt) < 30 * 60 {
            return
        }
        let hasPlace = WeatherCache.cityName != nil || WeatherCache.locatedCoordinate != nil
        guard hasPlace else { return }
        _ = await WeatherQuick.answer()
    }
}

// MARK: - 三小格

/// 天气 / 节日 / 临期共用的一小格：图标、一个数、一句标签。
/// 三个并一排，所以字号收着用；值一行放不下就等比缩，不截成省略号。
private struct WorkbenchMiniCell: View {
    let icon: String
    let value: String
    let title: String
    var warns: Bool = false
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(warns ? Warning.color : Brand.color)
                    .frame(height: 20, alignment: .center)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                Text(value)
                    .font(.headline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(warns ? Warning.ink : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                Text(title)
                    .font(.caption2)
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
            .padding(12)
            .glassCard(.light)
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(label)
    }
}

// MARK: - 经营大格

/// 整页唯一一张深墨绿渐变卡（和经营页的洞察卡、待办页的完成度卡同一套渐变、同一套白字分层）。
/// 今日收款 / 待收 / 本月预算进度三件事摆在一张卡里，点右上角「明细」进经营页。
private struct WorkbenchBusinessHero: View {
    let todayIncome: Double
    let todayIncomeCount: Int
    let todayExpense: Double
    let receivableTotal: Double
    let receivableCount: Int
    let overdueCount: Int
    let budget: Double
    let monthExpense: Double
    let onOpen: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    private var ratio: Double {
        guard budget > 0 else { return 0 }
        return min(max(monthExpense / budget, 0), 1)
    }

    private var percent: Int { Int((ratio * 100).rounded()) }

    private var budgetLine: String {
        guard budget > 0 else { return "还没设预算" }
        return monthExpense > budget ? "已超 \(Privacy.money(monthExpense - budget))" : "还剩 \(Privacy.money(budget - monthExpense))"
    }

    private var receivableLine: String {
        if receivableCount == 0 { return "没有待收的钱" }
        if overdueCount > 0 { return "\(receivableCount) 笔 · 逾期 \(overdueCount)" }
        return "\(receivableCount) 笔"
    }

    /// 辅助字号下两栏并排会把金额压碎，改成上下叠
    private var stacked: Bool { typeSize.isAccessibilitySize }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("经营")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.78))

                    Spacer(minLength: 8)

                    HStack(spacing: 4) {
                        Text(budget > 0 ? "本月已用 \(percent)%" : "去设预算")
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()

                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.16), in: Capsule(style: .continuous))
                    .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("今日收款")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))

                    Text(Privacy.money(todayIncome))
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)

                    Text("收 \(todayIncomeCount) 笔 · 支出 \(Privacy.money(todayExpense))")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Rectangle()
                    .fill(Color.white.opacity(0.14))
                    .frame(height: 0.75)

                Group {
                    if stacked {
                        VStack(alignment: .leading, spacing: 12) {
                            receivableBlock
                            budgetBlock
                        }
                    } else {
                        HStack(alignment: .top, spacing: 16) {
                            receivableBlock
                            budgetBlock
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape
                    .fill(
                        LinearGradient(
                            colors: [Color(rgb: 0x0F5F3A), Color(rgb: 0x08301F)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay {
                        shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                    }
                    .shadow(color: .black.opacity(0.20), radius: 14, y: 8)
            }
            .overlay(alignment: .topLeading) {
                // 一圈很淡的高光：深墨绿上才有玻璃那种「光擦过」的感觉
                shape
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.10), .clear],
                            startPoint: .topLeading,
                            endPoint: .center
                        )
                    )
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .contentShape(shape)
        }
        .buttonStyle(.pressScale)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("打开经营页")
    }

    private var receivableBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("待收")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.72))

            Text(Privacy.money(receivableTotal))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(receivableLine)
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.62))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var budgetBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("本月预算")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.72))

            Text(budgetLine)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.18))

                    if budget > 0 {
                        Capsule(style: .continuous)
                            .fill(Color.white)
                            .frame(width: max(geo.size.width * ratio, 3))
                    }
                }
            }
            .frame(height: 7)
            .accessibilityHidden(true)

            Text(budget > 0 ? "已用 \(Privacy.money(monthExpense)) / \(Privacy.money(budget))" : "去经营页设一个数")
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.62))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accessibilityText: String {
        var parts = ["经营，今日收款 \(VoiceText.money(todayIncome))，\(todayIncomeCount) 笔，支出 \(VoiceText.money(todayExpense))"]
        if receivableCount == 0 {
            parts.append("没有待收的钱")
        } else {
            var line = "待收 \(VoiceText.money(receivableTotal))，\(receivableCount) 笔"
            if overdueCount > 0 { line += "，其中 \(overdueCount) 笔逾期" }
            parts.append(line)
        }
        if budget > 0 {
            parts.append("本月预算 \(VoiceText.money(budget))，\(budgetLine)，已用 \(percent)%")
        } else {
            parts.append("还没设预算")
        }
        return parts.joined(separator: "，")
    }
}

// MARK: - 六格里的动作

private enum QuickAction: String, CaseIterable, Identifiable {
    case entry
    case search
    case reading
    case dunning
    case calculator
    case paycode

    var id: String { rawValue }

    var title: String {
        switch self {
        case .entry: "记一笔"
        case .search: "查一下"
        case .reading: "阅读"
        case .dunning: "催款"
        case .calculator: "计算器"
        case .paycode: "收款码"
        }
    }

    var icon: String {
        switch self {
        case .entry: "square.and.pencil"
        case .search: "sparkle.magnifyingglass"
        case .reading: "book"
        case .dunning: "bell.badge"
        case .calculator: "plus.forwardslash.minus"
        case .paycode: "qrcode"
        }
    }

    var hint: String {
        switch self {
        case .entry: "新记一笔账"
        case .search: "问 \(Soda.name)，联网查一件事"
        case .reading: "打开阅读的今日"
        case .dunning: "打开客户簿，按欠款上门催"
        case .calculator: "用完可以一键记一笔"
        case .paycode: "全屏亮屏收款"
        }
    }
}

// MARK: - 这一页弹的两种东西

private enum WorkbenchSheet: String, Identifiable {
    case entry
    case ask
    case todo

    var id: String { rawValue }
}

private enum WorkbenchRoute: String, Identifiable {
    case reading
    case customers
    case car
    case weather
    case festival
    case expiry
    case calculator
    case paycode

    var id: String { rawValue }
}
