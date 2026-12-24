import SwiftUI
import SwiftData

// MARK: - 一行待办

struct TodoRowView: View {
    @Environment(\.limber) private var limber
    let todo: TodoItem
    var showDate = true
    var onEdit: (() -> Void)? = nil
    let onToggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 通知权限被拒：不再写着「已设提醒」䁷人，那一声不会响
    @AppStorage(Reminders.deniedKey) private var reminderDenied = false

    var body: some View {
        HStack(alignment: .top, spacing: SodaSpacing.group) {
            Button(action: onToggle) {
                CheckCircle(isDone: todo.isDone, tone: todo.checkTone)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text((todo.isDone ? "标为未完成，" : "完成，") + todo.title))
            Button { onEdit?() } label: {
                HStack {
                VStack(alignment: .leading, spacing: SodaSpacing.iconText) {
                    Text(todo.title)
                        .font(.body)
                        .foregroundStyle(todo.isDone ? Ink.secondary : Color.primary)
                        .strikethrough(todo.isDone, color: Ink.secondary)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)

                    if !todo.detail.isEmpty {
                        Text(todo.detail)
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                            .lineLimit(2)
                    }

                    if let due = todo.dueDate, !todo.isDone, showDate || todo.overdueDays != nil {
                        HStack(alignment: .center, spacing: 8) {
                            if showDate {
                                Text(due.dayTitle + due.timeSuffix)
                                    .font(.caption).monospacedDigit().foregroundStyle(Ink.secondary)
                            }

                            if let days = todo.overdueDays {
                                Text("逾期 \(days) 天").font(.caption).foregroundStyle(Warning.ink)
                            }
                        }
                    }

                    if todo.reminderDate != nil, !todo.isDone {
                        if reminderDenied {
                            Label("通知未开启", systemImage: "bell.slash").font(.caption).foregroundStyle(Warning.ink)
                        } else {
                            Image(systemName: "bell").font(.caption).foregroundStyle(Ink.secondary)
                                .accessibilityLabel("已设提醒")
                        }
                    }
                }

                Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .multilineTextAlignment(.leading)
                .contentShape(Rectangle())
                .opacity(todo.isDone ? 0.6 : 1)
            }
            .buttonStyle(.plain)
            .disabled(onEdit == nil)
        }
        .animation(reduceMotion ? nil : limber.selection, value: todo.isDone)
    }
}

// MARK: - 待办页

struct TodoListView: View {
    @Environment(\.limber) private var limber
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// 侧边栏停靠时把底栏收起来
    @Environment(AppShell.self) private var shell: AppShell?

    @Query(sort: [SortDescriptor(\TodoItem.createdAt, order: .reverse)])
    private var todos: [TodoItem]


    @State private var selected: Date = Calendar.current.startOfDay(for: .now)
    /// 「今天」的零点（V3）：跨午夜 / 切回前台时刷新。分组一律按日历日差算，不拿字符串比日期
    @State private var todayStart: Date = Calendar.current.startOfDay(for: .now)
    @State private var quickTitle = ""
    @State private var showingAdd = false
    @State private var editTarget: TodoItem?
    @State private var showingVoice = false
    @State private var showingMemos = false
    @State private var dayOnly = false
    @State private var showProgress = false
    @State private var createMemo = false
    @State private var memoSource: TodoItem?
    @State private var memoQuery = ""
    @State private var searchedMemo: Memo?
    @State private var sharePayload: SharePayload?
    @State private var confirmingClearDone = false
    @State private var undo: UndoBanner?
    /// V3：已完成默认折叠，点分组标题展开 / 收起
    @State private var doneExpanded = false
    /// 刚勾完、还留在原处画勾的那几行：勾先画完、行淡到 50%，260ms 后才沉到「已完成」
    @State private var sinking: Set<PersistentIdentifier> = []
    /// 每一行最后一次沉底的号：旧等待链看到号变了就退出（连点不排队）
    @State private var sinkTokens: [PersistentIdentifier: Int] = [:]
    @State private var sinkCounter = 0
    @FocusState private var quickFocused: Bool

    private let calendar = Calendar.current

    private var open: [TodoItem] { todos.filter { !$0.isDone } }
    /// 已完成的：正在沉的那一行还没到「已完成」，否则同一条会在两处各画一遍
    private var done: [TodoItem] {
        todos.filter { $0.isDone && !sinking.contains($0.persistentModelID) }
    }

    // Completion animations keep their row until the transition ends.
    private var chronologicalTasks: [TodoItem] {
        var scheduled: [TodoItem] = []
        var undatedItems: [TodoItem] = []
        for item in todos where !item.isDone || sinking.contains(item.persistentModelID) {
            if item.dueDate == nil { undatedItems.append(item) }
            else { scheduled.append(item) }
        }
        return dueSorted(scheduled) + undatedItems
    }

    private func dueSorted(_ items: [TodoItem]) -> [TodoItem] {
        items.sorted { AgendaOrder.earlier($0.dueDate, $1.dueDate) }
    }

    private var selectedIsToday: Bool { calendar.isDate(selected, inSameDayAs: todayStart) }

    private var selectedTasks: [TodoItem] {
        dueSorted(todos.filter { item in
            guard let due = item.dueDate else { return false }
            return calendar.isDate(due, inSameDayAs: selected)
        })
    }

    private var weekPanel: some View {
        let counts = Dictionary(grouping: todos.compactMap { item -> (Date, Bool)? in
            guard let date = item.dueDate else { return nil }
            return (calendar.startOfDay(for: date), item.isDone)
        }, by: { $0.0 }).mapValues { rows in
            DayProgress(done: rows.filter { $0.1 }.count, total: rows.count)
        }
        let selection = Binding<Date>(get: { selected }, set: { value in
            selected = value
            dayOnly = true
        })
        return VStack(spacing: 8) {
            WeekStrip(selected: selection, isMarked: { counts[calendar.startOfDay(for: $0)] != nil },
                      progress: { counts[calendar.startOfDay(for: $0)] }, allowReselect: !dayOnly)
            HStack {
                if todos.isEmpty {
                    Text(dayOnly ? selected.shortDay : "全部待办").font(.subheadline)
                } else {
                    Button { showProgress.toggle() } label: {
                        Label(dayOnly ? selected.shortDay + " · 进度" : "全部进度", systemImage: showProgress ? "chevron.up" : "chevron.down")
                            .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                    }.buttonStyle(.borderless)
                }
                Spacer()
                Button(dayOnly ? "查看全部" : "只看当天") {
                    Haptics.tap()
                    if dayOnly { selected = todayStart }
                    dayOnly.toggle()
                }.buttonStyle(.borderless).font(.subheadline).frame(minHeight: 44)
            }
        }.padding(.horizontal, 12).agendaCell()
    }

    @ViewBuilder private var dayTimeline: some View {
        let tasks = selectedTasks
        if tasks.isEmpty {
            Text("当天暂无待办").font(.subheadline).foregroundStyle(.secondary)
                .padding(16).agendaCell()
        } else {
            timelineRows(tasks, showDay: false)
        }
    }

    private func timelineRows(_ items: [TodoItem], showDay: Bool) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, todo in
            AgendaLine(item: todo, first: index == 0, last: index + 1 == items.count, includeDay: showDay) {
                row(todo, timeline: true)
            }.agendaCell()
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if showingMemos {
                    MemoListView(showingCreate: $createMemo, query: $memoQuery, undo: $undo)
                } else {
                    taskList
                }
            }
            .shopViewport { organizerHeader }
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .undoInset($undo)
            .task { await watchMidnight() }
            .onAppear { refreshToday() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refreshToday() }
            }

            .navigationDestination(item: $searchedMemo) { memo in MemoEditorView(memo: memo) }
            .onChange(of: shell?.showTasksFromWidget, initial: true) { _, value in
                guard value == true else { return }
                showingMemos = false
                memoQuery = ""
                selected = Calendar.current.startOfDay(for: .now)
                dayOnly = true
                shell?.showTasksFromWidget = false
            }
            .onChange(of: shell?.memoFromSearch?.persistentModelID, initial: true) { _, _ in
                guard let memo = shell?.memoFromSearch else { return }
                showingMemos = true
                memoQuery = ""
                shell?.memoFromSearch = nil
                searchedMemo = memo
            }
            .confirmationDialog(
                "清除已完成的 \(done.count) 件？",
                isPresented: $confirmingClearDone,
                titleVisibility: .visible
            ) {
                Button("清除", role: .destructive) {
                    guard withAnimation(Motion.rows(reduceMotion), {
                        SaveHelper.transaction(context, "清除已完成") { done.forEach { context.delete($0) } }
                    }) else { return }
                    Feedback.play(.deleted)
                }
                Button("算了", role: .cancel) {}
            }
            .sheet(item: $memoSource) { source in
                AddMemoView(seedTitle: source.title, seedContent: source.detail)
            }
            .sheet(isPresented: $showingAdd) {
                TodoEditorView(defaultDate: selected)
            }
            .sheet(item: $editTarget) { todo in
                TodoEditorView(todo: todo)
            }
            .sheet(isPresented: $showingVoice) {
                VoiceSheet(
                    title: "语音待办",
                    placeholder: "例：明天下午给老周送两箱矿泉水",
                    confirmTitle: "记上"
                ) { text in
                    add(text)
                }
            }
            .sheet(item: $sharePayload) { payload in
                PaperSharePreview(image: payload.image)
            }
        }
        .presentationBlocker("todos", active: memoSource != nil || showingAdd || editTarget != nil || showingVoice
            || searchedMemo != nil || createMemo || sharePayload != nil || confirmingClearDone)
    }

    private var organizerHeader: some View {
        VStack(spacing: 4) {
            PageHeader(title: showingMemos ? "备忘" : "待办", band: .none, showsSidebar: true) {
                if showingMemos {
                    Button { createMemo = true } label: { HeaderActionIcon(icon: "plus") }
                        .buttonStyle(.pressScale).accessibilityLabel("新建备忘")
                } else {
                    shareMenu
                    Button { showingVoice = true } label: { HeaderActionIcon(icon: "mic") }
                        .buttonStyle(.pressScale).accessibilityLabel("语音待办")
                }
            }
            Picker("事项类型", selection: $showingMemos) {
                Label("待办", systemImage: "checklist").tag(false)
                Label("备忘", systemImage: "note.text").tag(true)
            }
            .pickerStyle(.segmented).padding(.horizontal, 16).padding(.bottom, 8)
            .onChange(of: showingMemos) { _, _ in
                quickFocused = false
                Haptics.tap()
            }
        }
    }

    private var taskList: some View {
        ScrollViewReader { reader in
            List {
                Section {
                    ModuleSearchField(prompt: "搜索待办", query: $memoQuery, label: "搜索待办", inline: true)
                    let term = memoQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                    if term.isEmpty {
                        weekPanel
                        if showProgress && !todos.isEmpty {
                            let scope = dayOnly ? selectedTasks : todos
                            TodoProgressCard(done: scope.filter(\.isDone).count, total: scope.count,
                                             scope: dayOnly ? selected.shortDay : "全部", compact: true)
                                .agendaCell()
                        }
                        quickAddSection
                        if dayOnly {
                            dayTimeline
                        } else {
                            allTasks
                        }
                    } else {
                        let results = todos.filter {
                            $0.title.localizedCaseInsensitiveContains(term) || $0.detail.localizedCaseInsensitiveContains(term)
                        }
                        if results.isEmpty {
                            Text("没有匹配的待办").foregroundStyle(.secondary).padding(16).agendaCell()
                        } else {
                            ForEach(results) { todo in row(todo).padding(12).agendaCell() }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .agendaCanvas()
            .onChange(of: editTarget?.persistentModelID) { old, current in
                guard current == nil, let old,
                      let target = todos.first(where: { $0.persistentModelID == old }) else { return }
                if dayOnly && memoQuery.isEmpty && !selectedTasks.contains(where: { $0.persistentModelID == old }) { return }
                if !dayOnly && memoQuery.isEmpty && target.isDone && !doneExpanded { return }
                reader.scrollTo(old)
            }
        }
    }

    // Keep every date on one continuous rail, including rows finishing their completion animation.
    @ViewBuilder private var allTasks: some View {
        let items = chronologicalTasks
        if !items.isEmpty {
            timelineRows(items, showDay: true)
        }
        doneSection
    }

    private var quickAddSection: some View {
        HStack(spacing: 8) {
            Button { showingAdd = true } label: {
                Image(systemName: "square.and.pencil").foregroundStyle(Ink.secondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("新建待办详情")
            TextField(
                selectedIsToday ? "添加今天的待办" : "加到 \(selected.shortDay)",
                text: $quickTitle
            )
            .focused($quickFocused)
            .submitLabel(.done)
            .onSubmit(addQuick)

            if !quickTitle.isEmpty {
                Button("记上", action: addQuick)
                    .font(PaperType.action).buttonStyle(.borderless)
                    .frame(minHeight: 44)
            }
        }
        .padding(.leading, 4).padding(.trailing, 16).frame(minHeight: 48).agendaCell()
    }

    private var doneHeader: some View {
        Button {
            toggleDoneExpanded()
        } label: {
            HStack(spacing: 6) {
                Text("已完成")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Ink.secondary)

                Text("\(done.count)").font(.footnote).foregroundStyle(.secondary)

                Spacer(minLength: 8)

                HStack(spacing: 3) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(doneExpanded ? 180 : 0))
                }
                .font(.caption)
                .foregroundStyle(Ink.secondary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("已完成 \(done.count) 件")
        .accessibilityValue(doneExpanded ? "已展开" : "已折叠")
        .accessibilityHint(doneExpanded ? "双击收起" : "双击展开")
        .accessibilityAddTraits(.isButton)
        .padding(.horizontal, 16).agendaCell()
    }

    private func toggleDoneExpanded() {
        Haptics.tap()
        withAnimation(Motion.rows(reduceMotion)) { doneExpanded.toggle() }
    }

    @ViewBuilder private var doneSection: some View {
        let finished = done
        if !finished.isEmpty {
            doneHeader
            if doneExpanded {
                ForEach(finished) { todo in row(todo).padding(12).agendaCell() }
                Button(role: .destructive) {
                    confirmingClearDone = true
                } label: {
                    Label("清除已完成的 \(finished.count) 件", systemImage: "trash")
                        .font(.subheadline).frame(minHeight: 44)
                }.buttonStyle(.borderless).padding(.horizontal, 16).agendaCell()
            }
        }
    }

    private var shareMenu: some View {
            Menu {
                Button("分享未完成（\(open.count)）", systemImage: "square.and.arrow.up") {
                    share(.open)
                }
                .disabled(open.isEmpty)
                Button("分享全部（\(todos.count)）", systemImage: "list.bullet") {
                    share(.all)
                }
                .disabled(todos.isEmpty)
                Button("分享已完成（\(done.count)）", systemImage: "checkmark") {
                    share(.done)
                }
                .disabled(done.isEmpty)
            } label: {
                HeaderActionIcon(icon: "square.and.arrow.up")
            }
            .disabled(todos.isEmpty)
            .accessibilityLabel("分享待办")
    }

    private func row(_ todo: TodoItem, timeline: Bool = false) -> some View {
        TodoRowView(todo: todo, showDate: !timeline, onEdit: { editTarget = todo }) {
            toggle(todo)
        }
        .id(todo.persistentModelID)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("删除", systemImage: "trash", role: .destructive) {
                delete(todo)
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button("转备忘", systemImage: "note.text") { memoSource = todo }
                .tint(Brand.color).accessibilityHint("打开备忘草稿，保留原待办")
        }
        .contextMenu {
            Button("复制为备忘", systemImage: "note.text") { memoSource = todo }
            Button("编辑", systemImage: "pencil") { editTarget = todo }
            Button(todo.reminderDate == nil ? "加提醒" : "改提醒", systemImage: "bell") {
                editTarget = todo
            }
            Button("删除", systemImage: "trash", role: .destructive) {
                delete(todo)
            }
        }
    }

    private func toggle(_ todo: TodoItem) {
        let id = todo.persistentModelID

        if todo.isDone {
            guard withAnimation(reduceMotion ? nil : limber.selection, {
                SaveHelper.setDone(todo, to: false, in: context)
            }) else { return }
            sinkTokens[id] = nil
            withAnimation(reduceMotion ? nil : limber.selection) { sinking.remove(id) }
            Haptics.tap()
            return
        }
        guard !sinking.contains(id) else { return }
        // 先加入暂留集合，保存成功才开始完成动画。
        sinking.insert(id)
        guard withAnimation(reduceMotion ? nil : limber.selection, {
            SaveHelper.setDone(todo, to: true, in: context)
        }) else { sinking.remove(id); return }
        Feedback.play(.checked)

        sinkCounter += 1
        let token = sinkCounter
        sinkTokens[id] = token
        withAnimation(reduceMotion ? nil : limber.selection) {
            sinking.insert(id)
        }

        // 停 260ms 让勾画完，再把这一行从原分组抽走：列表弹簧把它送到「已完成」，
        // 后面的行上移补位。等待链只认最后一次点击（连点不排队）。
        let hold = !reduceMotion && limber != .simple
        Task { @MainActor in
            if hold { try? await Task.sleep(for: .milliseconds(260)) }
            guard sinkTokens[id] == token else { return }
            withAnimation(reduceMotion ? nil : limber.selection) {
                sinking.remove(id)
                sinkTokens[id] = nil
            }
        }

        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "「\(todo.title)」已完成") {
                undoCompletion(todo)
            }
        }
    }

    private func delete(_ todo: TodoItem) {
        let reminderID = Reminders.identifier(for: todo)
        // 先抄一份：SwiftData 删了就回不来，撤销只能按字段重建
        let snapshot = todo.snapshot
        // 删除：左滑后行高收拢、上方的行补位
        guard withAnimation(Motion.rows(reduceMotion), {
            SaveHelper.transaction(context, "删除待办") { context.delete(todo) }
        }) else { return }
        Feedback.play(.deleted)
        Reminders.cancel(identifier: reminderID)
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "已删除「\(snapshot.title)」") {
                snapshot.restore(in: context)
            }
        }
    }

    private func undoCompletion(_ todo: TodoItem) -> Bool {
        guard withAnimation(reduceMotion ? nil : limber.selection, {
            SaveHelper.setDone(todo, to: false, in: context)
        }) else { return false }
        let id = todo.persistentModelID
        sinkTokens[id] = nil
        withAnimation(reduceMotion ? nil : limber.selection) { sinking.remove(id) }
        return true
    }

    private func addQuick() {
        let trimmed = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let todo = TodoItem(title: trimmed, dueDate: selected)
        withAnimation(Motion.rows(reduceMotion)) {
            context.insert(todo)
        }
        // 写不进去就把输入框里的字留着，不白白清掉
        guard SaveHelper.save(context, "这件待办") else { context.delete(todo); return }
        quickTitle = ""
        quickFocused = true
    }

    private func add(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let todo = TodoItem(title: trimmed, dueDate: selected)
        withAnimation(Motion.rows(reduceMotion)) { context.insert(todo) }
        if !SaveHelper.save(context, "语音记的待办") { context.delete(todo) }
    }

    private func share(_ filter: ShareFilter) {
        let source: [TodoItem]
        switch filter {
        case .open: source = open
        case .done: source = done
        case .all: source = todos
        }

        let items = source.map {
            TodoShareItem(title: $0.title, isDone: $0.isDone, overdueDays: $0.overdueDays)
        }
        guard !items.isEmpty else { return }

        let card = TodoShareCard(
            heading: filter.heading,
            subtitle: filter.subtitle,
            items: items,
            date: .now
        )
        if let image = ImageExport.render(card) {
            sharePayload = SharePayload(image: image)
        } else {
            AlertPresenter.present(title: "未能生成分享图片", message: "请稍后重试，或选择较少的待办。")
        }
    }

    // MARK: 跨午夜 / 跨月 / 跨年

    /// 过了零点、或者从后台回到前台：把「今天」推到新的零点。
    /// 原来选中的正好是「今天」，就跟着翻到新的一天（不然快速添加会加到昨天）；
    /// 特意翻到别的日子看东西的，保持不动。
    private func refreshToday() {
        let newStart = calendar.startOfDay(for: .now)
        guard newStart != todayStart else { return }
        let followedToday = calendar.isDate(selected, inSameDayAs: todayStart)
        todayStart = newStart
        if followedToday { selected = newStart }
    }

    /// 下一个零点：交给 Calendar 找（不自己加 86400——夏令时那天不是整天 24 小时）
    private func nextMidnight(after date: Date) -> Date {
        calendar.nextDate(
            after: date,
            matching: DateComponents(hour: 0, minute: 0, second: 0),
            matchingPolicy: .nextTime
        ) ?? calendar.startOfDay(for: date.addingTimeInterval(24 * 60 * 60 + 60))
    }

    /// 停在待办页跨过零点：到点刷新一次，分组自己换成新的一天
    private func watchMidnight() async {
        while !Task.isCancelled {
            let now = Date.now
            let wait = nextMidnight(after: now).timeIntervalSince(now) + 0.5
            if wait > 0 {
                try? await Task.sleep(for: .seconds(wait))
            }
            guard !Task.isCancelled else { return }
            refreshToday()
        }
    }
}

/// 完成后 3 秒内的回执已经搬到 Undo.swift（和删除撤销共用一条胶囊）

enum ShareFilter {
    case open, done, all

    var heading: String {
        switch self {
        case .open: return "要做的事"
        case .done: return "已经做完的"
        case .all: return "全部事项"
        }
    }

    var subtitle: String {
        switch self {
        case .open: return "还没做完"
        case .done: return "都搞定了"
        case .all: return "一本清账"
        }
    }
}
