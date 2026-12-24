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

                            // 逾期和今天页、经营页、搜索结果同一颗橙胶囊
                            if let days = todo.overdueDays {
                                StatusPill(.overdue(days: days))
                            }
                        }
                    }

                    if todo.reminderDate != nil, !todo.isDone {
                        Label(
                            reminderDenied ? "提醒没打开 · 去设置开通知" : "已设提醒",
                            systemImage: reminderDenied ? "bell.slash" : "bell"
                        )
                        .font(.caption2)
                        .foregroundStyle(Ink.secondary)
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

    // MARK: V3 分组：逾期 → 今天 → 明天 → 以后 → 未安排

    /// 一件待办只属于一档：按「到期那天离今天零点差几个日历日」判。
    /// 不用字符串比日期：跨月（12-31 → 1-1）、跨年、闰年、夏令时都由 Calendar 的 day 差算准。
    private enum DueBucket: Hashable {
        case overdue, today, tomorrow, later, undated
    }

    /// 事落在哪一档只看日子（不看勾没勾），否则勾完的一瞬就算不出它原来在哪一组
    private func bucket(_ todo: TodoItem) -> DueBucket {
        guard let due = todo.dueDate else { return .undated }
        let dueDay = calendar.startOfDay(for: due)
        guard let delta = calendar.dateComponents([.day], from: todayStart, to: dueDay).day else {
            // 兜底：直接按零点比大小，同样不碰字符串
            if dueDay < todayStart { return .overdue }
            if dueDay > todayStart { return .later }
            return .today
        }
        if delta < 0 { return .overdue }
        if delta == 0 { return .today }
        if delta == 1 { return .tomorrow }
        return .later
    }

    /// 这一行现在该不该出现在这个分组：
    /// 正在沉的完成项留在原分组里，等弹簧把它送下去；完成且不在沉的只出现在「已完成」。
    /// `bucket` 只会给出一档，所以同一条待办不会在两个分组里各画一遍。
    private func visible(_ todo: TodoItem, as group: DueBucket) -> Bool {
        guard bucket(todo) == group else { return false }
        if todo.isDone { return sinking.contains(todo.persistentModelID) }
        return true
    }

    /// 组内排序：按到期时刻从早到晚（同一时刻保持 Query 的创建时间倒序，稳定）
    private func dueSorted(_ items: [TodoItem]) -> [TodoItem] {
        items.sorted { AgendaOrder.earlier($0.dueDate, $1.dueDate) }
    }

    private var overdueItems: [TodoItem] {
        dueSorted(todos.filter { visible($0, as: .overdue) })
    }

    private var todayItems: [TodoItem] {
        dueSorted(todos.filter { visible($0, as: .today) })
    }

    private var tomorrowItems: [TodoItem] {
        dueSorted(todos.filter { visible($0, as: .tomorrow) })
    }

    private var laterItems: [TodoItem] {
        dueSorted(todos.filter { visible($0, as: .later) })
    }

    /// 未安排：没有日期的。不补日期，也不会混进「以后」
    private var undatedItems: [TodoItem] {
        todos.filter { visible($0, as: .undated) }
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
        }.agendaPanel()
    }

    @ViewBuilder private var dayTimeline: some View {
        let tasks = selectedTasks
        if tasks.isEmpty {
            Section { AgendaEmpty(title: selected.shortDay + " 暂无待办") { showingAdd = true } }
        } else {
            Section {
                timelineRows(tasks, showDay: false)
            } header: {
                Text("已完成 \(tasks.filter(\.isDone).count)/\(tasks.count)").pinnedHeader()
            }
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
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .undoInset($undo)
            .task { await watchMidnight() }
            .onAppear { refreshToday() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refreshToday() }
            }
            .safeAreaInset(edge: .top, spacing: 0) { organizerHeader }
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
                ModuleSearchField(prompt: "搜索待办或标签", query: $memoQuery, label: "搜索待办")
                    .listRowInsets(EdgeInsets())
                let term = memoQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                if !term.isEmpty {
                    let results = todos.filter { $0.title.localizedCaseInsensitiveContains(term) || $0.detail.localizedCaseInsensitiveContains(term) }
                    Section("待办 · \(results.count)") {
                        ForEach(results) { todo in row(todo).cardRow() }
                        if results.isEmpty { Text("没有找到，切换到备忘试试。").settingsRow() }
                    }
                } else {
                    Section { weekPanel }
                    if showProgress && !todos.isEmpty {
                        let scope = dayOnly ? selectedTasks : todos
                        Section {
                            TodoProgressCard(done: scope.filter(\.isDone).count, total: scope.count,
                                             scope: dayOnly ? selected.shortDay : "全部", compact: true)
                                .listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                        }
                    }
                    if dayOnly {
                        quickAddSection
                        dayTimeline
                    } else if todos.isEmpty {
                        Section { AgendaEmpty(title: "还没有待办") { showingAdd = true } }
                    } else if open.isEmpty && sinking.isEmpty {
                        // 全部做完了：一张卡说完，下面只留折叠的已完成
                        Section {
                            doneCard
                        } header: {
                            Text("待办").pinnedHeader()
                        }
                        doneSection
                    } else {
                        quickAddSection

                        // V3 分组顺序：逾期 → 今天 → 明天 → 以后 → 未安排 → 已完成（默认折叠）
                        if !overdueItems.isEmpty {
                            itemSection(title: "逾期", items: overdueItems, tone: .warning)
                        }

                        todaySection

                        if !tomorrowItems.isEmpty {
                            itemSection(title: "明天", items: tomorrowItems)
                        }

                        if !laterItems.isEmpty {
                            itemSection(title: "以后", items: laterItems)
                        }

                        if !undatedItems.isEmpty {
                            itemSection(title: "未安排", items: undatedItems)
                        }

                        doneSection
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

    // MARK: V3 分组小件（标题 + 件数 / 快速添加 / 今天 / 已完成折叠）

    /// 分组标题：标题 + 件数胶囊（逾期用克制的橙色提醒；「今天」那一档字重加重一档，首屏先看到它）
    private func groupHeader(
        _ title: String,
        count: Int,
        tone: StatusTone = .neutral,
        emphasized: Bool = false
    ) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.footnote.weight(emphasized ? .semibold : .medium))
                .foregroundStyle(emphasized ? Color.primary : Ink.secondary)

            StatusPill(text: "\(count) 件", tone: tone, small: true)

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .pinnedHeader()
    }

    /// 快速添加：写完默认落在选中的那天（默认今天），保存行为原样
    private var quickAddSection: some View {
        Section {
            HStack(spacing: 8) {
                Image(systemName: "square.and.pencil")
                    .foregroundStyle(Ink.secondary)
                TextField(
                    selectedIsToday ? "添加今天的待办" : "加到 \(selected.shortDay)",
                    text: $quickTitle
                )
                .focused($quickFocused)
                .submitLabel(.done)
                .onSubmit(addQuick)

                if !quickTitle.isEmpty {
                    Button("记上", action: addQuick)
                        .font(PaperType.action)
                        .frame(minHeight: 44)
                }
            }
            .cardRow()
        } header: {
            Text(dayOnly ? selected.fullDayText : overviewText).pinnedHeader()
        }
    }

    /// 一个普通分组：未完成的那些行 + 带件数的标题；空着的组不摆出来
    @ViewBuilder
    private func itemSection(
        title: String,
        items: [TodoItem],
        tone: StatusTone = .neutral
    ) -> some View {
        Section {
            timelineRows(items, showDay: true)
        } header: {
            groupHeader(title, count: items.count, tone: tone)
        }
    }

    /// 今天：首屏第一焦点。这一档永远摆出来（空着就给一句「今天没有安排」），件数照实写
    @ViewBuilder
    private var todaySection: some View {
        let items = todayItems
        Section {
            if items.isEmpty {
                Text("今天没有安排").font(.subheadline).foregroundStyle(Ink.secondary).agendaPanel()
            } else {
                timelineRows(items, showDay: false)
            }
        } header: {
            groupHeader("今天", count: items.count, emphasized: true)
        }
    }

    /// 已完成：默认折叠。标题本身就是开关（点一下展开 / 收起），件数在胶囊里照实写
    private var doneHeader: some View {
        Button {
            toggleDoneExpanded()
        } label: {
            HStack(spacing: 6) {
                Text("已完成")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Ink.secondary)

                StatusPill(text: "\(done.count) 件", tone: .neutral, small: true)

                Spacer(minLength: 8)

                HStack(spacing: 3) {
                    Text(doneExpanded ? "收起" : "展开")
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(doneExpanded ? 180 : 0))
                }
                .font(.caption)
                .foregroundStyle(Ink.secondary)
            }
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("已完成 \(done.count) 件")
        .accessibilityValue(doneExpanded ? "已展开" : "已折叠")
        .accessibilityHint(doneExpanded ? "双击收起" : "双击展开")
        .accessibilityAddTraits(.isButton)
        .pinnedHeader()
    }

    private func toggleDoneExpanded() {
        Haptics.tap()
        withAnimation(Motion.rows(reduceMotion)) { doneExpanded.toggle() }
    }

    // MARK: 空状态（放进卡片里，不再覆盖在列表上）

    /// 已全部完成
    private var doneCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "checkmark.circle")
                .font(.title2)
                .foregroundStyle(Ink.secondary)
                .breathing()
                .accessibilityHidden(true)

            Text("都做完了")
                .font(PaperType.headline)

            Text("手上没有未完成的事，已完成 \(done.count) 件躺在下面。")
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button("再加一件") { showingAdd = true }
                .buttonStyle(InkSolidButtonStyle())

            // 清除已完成：自己一行，不再和主按钮挤在同一个 HStack 里
            Button {
                confirmingClearDone = true
            } label: {
                Text("清除已完成的 \(done.count) 件")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 8)
        .cardRow()
    }

    @ViewBuilder
    private var doneSection: some View {
        if !done.isEmpty {
            Section {
                if doneExpanded {
                    ForEach(Array(done.enumerated()), id: \.element.id) { index, todo in
                        row(todo)
                            .cardRow(top: index == 0, bottom: index == done.count - 1)
                    }
                }
            } header: {
                doneHeader
            }

            if doneExpanded {
                // 清除已完成：单独一张卡、单独一行；展开后才露出来，折叠时不会误触到
                Section {
                    Button(role: .destructive) {
                        confirmingClearDone = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "trash")
                                .font(.footnote.weight(.semibold))
                            Text("清除已完成的 \(done.count) 件")
                                .font(.subheadline)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(Color(uiColor: .systemRed))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .cardRow()
                }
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

    private var overviewText: String {
        var parts = ["未完成 \(open.count) 件"]
        if !overdueItems.isEmpty { parts.append("逾期 \(overdueItems.count) 件") }
        if let earliest = overdueItems.first?.dueDate {
            parts.append("最早 \(earliest.shortDay)")
        }
        return parts.joined(separator: " · ")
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
