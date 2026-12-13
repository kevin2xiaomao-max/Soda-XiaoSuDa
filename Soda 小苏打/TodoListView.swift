import SwiftUI
import SwiftData

// MARK: - 一行待办

struct TodoRowView: View {
    let todo: TodoItem
    let onToggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 通知权限被拒：不再写着「已设提醒」䁷人，那一声不会响
    @AppStorage(Reminders.deniedKey) private var reminderDenied = false

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: 12) {
                // 画对勾而不是换 SF Symbol：点一下从 0 描到 1，撤销反向收回
                // 圆圈颜色只看日子：逾期橙、今天墨、以后灰（描边 2pt）
                CheckCircle(isDone: todo.isDone, tone: todo.checkTone)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 3) {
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

                    if let due = todo.dueDate, !todo.isDone {
                        HStack(alignment: .center, spacing: 8) {
                            Text(due.dayTitle + due.timeSuffix)
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(Ink.secondary)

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
            .contentShape(Rectangle())
            // 写完的行淡到 50%，整个分组重排都跟同一个弹簧走
            .opacity(todo.isDone ? 0.5 : 1)
            .animation(Motion.snappy(reduceMotion), value: todo.isDone)
        }
        .buttonStyle(.pressScale)
        .accessibilityElement(children: .combine)
        .accessibilityValue(todo.isDone ? "已完成" : "未完成")
        .accessibilityHint("双击切换完成状态")
    }
}

// MARK: - 待办页

struct TodoListView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 侧边栏停靠时把底栏收起来
    @Environment(AppShell.self) private var shell: AppShell?

    @Query(sort: [SortDescriptor(\TodoItem.createdAt, order: .reverse)])
    private var todos: [TodoItem]

    @Query private var memos: [Memo]

    @State private var selected: Date = Calendar.current.startOfDay(for: .now)
    @State private var quickTitle = ""
    @State private var showingAdd = false
    @State private var editTarget: TodoItem?
    @State private var showingVoice = false
    @State private var showingMemos = false
    @State private var sharePayload: SharePayload?
    @State private var confirmingClearDone = false
    @State private var undo: UndoBanner?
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

    private var todayStart: Date { calendar.startOfDay(for: .now) }

    private enum DueGroup {
        case overdue, selected, later, undated
    }

    /// 事落在哪一区只看日子（不看勾没勾），否则勾完的一瞬就算不出它原来在哪一组
    private func dueGroup(_ todo: TodoItem) -> DueGroup {
        guard let due = todo.dueDate else { return .undated }
        if calendar.startOfDay(for: due) < todayStart { return .overdue }
        if calendar.isDate(due, inSameDayAs: selected) { return .selected }
        return .later
    }

    /// 这一行现在该不该出现在这个分组：正在沉的完成项留在原分组里，等弹簧把它送下去
    private func visible(_ todo: TodoItem, as group: DueGroup) -> Bool {
        let isSinking = sinking.contains(todo.persistentModelID)

        switch group {
        case .overdue:
            if todo.isDone { return isSinking && dueGroup(todo) == .overdue }
            return todo.overdueDays != nil
        case .selected:
            guard let due = todo.dueDate else { return false }
            let same = calendar.isDate(due, inSameDayAs: selected)
            if todo.isDone { return isSinking && same && dueGroup(todo) == .selected }
            return same
        case .later:
            guard let due = todo.dueDate else { return false }
            let isLater = calendar.startOfDay(for: due) > todayStart
                && !calendar.isDate(due, inSameDayAs: selected)
            if todo.isDone { return isSinking && isLater }
            return isLater
        case .undated:
            if todo.isDone { return isSinking && todo.dueDate == nil }
            return todo.dueDate == nil
        }
    }

    private var overdue: [TodoItem] {
        todos.filter { visible($0, as: .overdue) }
            .sorted { ($0.dueDate ?? .now) < ($1.dueDate ?? .now) }
    }

    private var selectedDayItems: [TodoItem] {
        todos.filter { visible($0, as: .selected) }
            .sorted { ($0.dueDate ?? .now) < ($1.dueDate ?? .now) }
    }

    /// 以后：只看定了将来日子的。没日子的归 undatedItems，
    /// 两条分支不能都收，否则一件没定日子的待办会在「以后」里出现两遍。
    private var laterItems: [TodoItem] {
        todos.filter { visible($0, as: .later) }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private var undatedItems: [TodoItem] {
        todos.filter { visible($0, as: .undated) }
    }

    /// 周条小环：这一天约了几件事、做完了几件
    private func dayProgress(_ day: Date) -> DayProgress? {
        let items = todos.filter { todo in
            guard let due = todo.dueDate else { return false }
            return calendar.isDate(due, inSameDayAs: day)
        }
        guard !items.isEmpty else { return nil }
        return DayProgress(done: items.filter(\.isDone).count, total: items.count)
    }

    private var selectedIsToday: Bool { calendar.isDateInToday(selected) }

    /// 完成度卡数的是哪一摊：选中这天有安排就数这天，这天空着就数全部
    private var progressScope: (done: Int, total: Int, title: String) {
        let dayItems = todos.filter { todo in
            guard let due = todo.dueDate else { return false }
            return calendar.isDate(due, inSameDayAs: selected)
        }
        if !dayItems.isEmpty {
            return (
                dayItems.filter(\.isDone).count,
                dayItems.count,
                selectedIsToday ? "今天" : selected.shortDay
            )
        }
        return (todos.filter(\.isDone).count, todos.count, "全部")
    }

    private func marked(_ day: Date) -> Bool {
        todos.contains { todo in
            guard let due = todo.dueDate else { return false }
            return calendar.isDate(due, inSameDayAs: day)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if !todos.isEmpty {
                    Section {
                        TodoProgressCard(
                            done: progressScope.done,
                            total: progressScope.total,
                            scope: progressScope.title
                        )
                        .cardRow()
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 32, bottom: 4, trailing: 32))
                }

                Section {
                    WeekStrip(selected: $selected, isMarked: marked, progress: dayProgress)
                        .cardRow()
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 32, bottom: 4, trailing: 32))

                if todos.isEmpty {
                    // 什么都没记：就这一张卡，不再让「这天没有安排」那张卡跟在后面叠着
                    Section {
                        emptyCard
                    } header: {
                        Text("待办").pinnedHeader()
                    }
                } else if open.isEmpty && sinking.isEmpty {
                    // 全部做完了：一张卡说完，不再显示下面的分组
                    Section {
                        doneCard
                    } header: {
                        Text("待办").pinnedHeader()
                    }
                    doneSection
                } else {
                    Section {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.pencil")
                                .foregroundStyle(Ink.secondary)
                            TextField(
                                selectedIsToday ? "加一件，默认今天" : "加到 \(selected.shortDay)",
                                text: $quickTitle
                            )
                            .focused($quickFocused)
                            .submitLabel(.done)
                            .onSubmit(addQuick)

                            if !quickTitle.isEmpty {
                                Button("记上", action: addQuick)
                                    .font(.subheadline.weight(.semibold))
                                    .frame(minHeight: 44)
                            }
                        }
                        .cardRow()
                    } header: {
                        Text(overviewText).pinnedHeader()
                    }

                    if !overdue.isEmpty {
                        Section {
                            ForEach(Array(overdue.enumerated()), id: \.element.id) { index, todo in
                                row(todo)
                                    .cardRow(top: index == 0, bottom: index == overdue.count - 1)
                            }
                        } header: {
                            Text("逾期").pinnedHeader()
                        }
                    }

                    // 选中今天、今天又空着时不摆这一块：正在清清单的人已经在「逾期 / 以后」里看东西了，
                    // 一句「这天没有安排」只是噪音；选了别的日子才需要它确认目标日
                    if !(selectedDayItems.isEmpty && selectedIsToday) {
                        Section {
                            if selectedDayItems.isEmpty {
                                Text("这天没有安排。上面写一件就会加进来。")
                                    .font(.subheadline)
                                    .foregroundStyle(Ink.secondary)
                                    .cardRow()
                            } else {
                                ForEach(Array(selectedDayItems.enumerated()), id: \.element.id) { index, todo in
                                    row(todo)
                                        .cardRow(
                                            top: index == 0,
                                            bottom: index == selectedDayItems.count - 1
                                        )
                                }
                            }
                        } header: {
                            Text(selectedIsToday ? "今天" : selected.dayTitle).pinnedHeader()
                        }
                    }

                    if !undatedItems.isEmpty || !laterItems.isEmpty {
                        let future = undatedItems + laterItems

                        Section {
                            ForEach(Array(future.enumerated()), id: \.element.id) { index, todo in
                                row(todo)
                                    .cardRow(top: index == 0, bottom: index == future.count - 1)
                            }
                        } header: {
                            Text("以后").pinnedHeader()
                        }
                    }

                    doneSection
                }

                otherSection
            }
            .listStyle(.inset)
            .listSectionSpacing(Radius.gap)
            .paperBackground()
            // 导航栏收起来（底栏是系统原生的，别再隐藏 tabBar）
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(shell?.sidebarOpen == true ? .hidden : .visible, for: .tabBar)
            .undoInset($undo)
            // 「＋」归底栏那颗 prominent Tab，页面里不再浮按钮
            // 顶部：大标题和动作胶囊同一行，下面直接接周条
            .safeAreaInset(edge: .top, spacing: 0) {
                PageHeader(title: "待办") {
                    SidebarMenuButton()

                    Button {
                        showingVoice = true
                    } label: {
                        HeaderActionIcon(icon: "mic")
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("语音待办")
                    .accessibilityHint("说一句话就记成待办")
                }
            }
            .confirmationDialog(
                "清除已完成的 \(done.count) 件？",
                isPresented: $confirmingClearDone,
                titleVisibility: .visible
            ) {
                Button("清除", role: .destructive) {
                    Feedback.play(.deleted)
                    withAnimation(Motion.rows(reduceMotion)) {
                        done.forEach(context.delete)
                    }
                    SaveHelper.save(context, "清除已完成")
                }
                Button("算了", role: .cancel) {}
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
            // 备忘页和侧边栏那一条是同一个页面（整屏、自带关闭），不再套一层弹窗
            .fullScreenCover(isPresented: $showingMemos) {
                MemoPageView()
            }
            .sheet(item: $sharePayload) { payload in
                ActivityShareSheet(items: [payload.image])
                    .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: 空状态（放进卡片里，不再覆盖在列表上）

    /// 一条都没记：图标、标题、说明、按钮在同一张卡里竖排
    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "checklist")
                .font(.title2)
                .foregroundStyle(Ink.secondary)
                .breathing()
                .accessibilityHidden(true)

            Text("这一页还空着")
                .font(.headline)

            Text("记上第一件，做完还能整页分享给别人。")
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button("加第一件") { showingAdd = true }
                .buttonStyle(InkSolidButtonStyle())
        }
        .padding(.vertical, 8)
        .cardRow()
    }

    /// 全部做完了
    private var doneCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "checkmark.circle")
                .font(.title2)
                .foregroundStyle(Ink.secondary)
                .breathing()
                .accessibilityHidden(true)

            Text("都做完了")
                .font(.headline)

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
                ForEach(Array(done.enumerated()), id: \.element.id) { index, todo in
                    row(todo)
                        .cardRow(top: index == 0, bottom: index == done.count - 1)
                }
            } header: {
                Text("已完成").pinnedHeader()
            }

            // 清除已完成：单独一张卡、单独一行。
            // 原来放在分区页脚里，红字会被页脚的高度挤到卡片上，和最后一行叠在一起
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

    /// 备忘和分享：从右上角的省略号菜单挤出来了，改成页尾一张小卡
    private var otherSection: some View {
        Section {
            Button {
                showingMemos = true
            } label: {
                HStack(spacing: 10) {
                    Label(memoMenuTitle, systemImage: "note.text")
                        .foregroundStyle(.primary)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(Ink.tertiary)
                }
            }
            .buttonStyle(.plain)
            .cardRow(top: true)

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
                HStack(spacing: 10) {
                    Label("整页分享", systemImage: "square.and.arrow.up")
                        .foregroundStyle(.primary)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption)
                        .foregroundStyle(Ink.tertiary)
                }
            }
            .cardRow(bottom: true)
        } header: {
            Text("更多").pinnedHeader()
        }
    }

    private var memoMenuTitle: String {
        memos.isEmpty ? "备忘" : "备忘（\(memos.count) 条）"
    }

    private var overviewText: String {
        var parts = ["未完成 \(open.count) 件"]
        if !overdue.isEmpty { parts.append("逾期 \(overdue.count) 件") }
        if let earliest = overdue.first?.dueDate {
            parts.append("最早 \(earliest.shortDay)")
        }
        return parts.joined(separator: " · ")
    }

    private func row(_ todo: TodoItem) -> some View {
        TodoRowView(todo: todo) {
            toggle(todo)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button("删除", systemImage: "trash", role: .destructive) {
                delete(todo)
            }
        }
        .contextMenu {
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

        // 取消完成：马上回原来的分组，反向滑回去
        if todo.isDone {
            sinkTokens[id] = nil
            withAnimation(Motion.snappy(reduceMotion)) {
                sinking.remove(id)
                todo.isDone = false
                todo.completedAt = nil
            }
            Haptics.tap()
            if todo.reminderDate != nil { Reminders.schedule(for: todo) }
            SaveHelper.save(context, "取消完成")
            return
        }

        // 已经在沉的那一行：再点不排队，直接忽略
        guard !sinking.contains(id) else { return }

        Feedback.play(.checked)
        // 先勾上：圆圈补满、对勾描绘、整行淡到 50%，都发生在原地
        withAnimation(Motion.snappy(reduceMotion)) {
            todo.isDone = true
            todo.completedAt = .now
        }

        sinkCounter += 1
        let token = sinkCounter
        sinkTokens[id] = token
        withAnimation(Motion.snappy(reduceMotion)) {
            sinking.insert(id)
        }

        // 停 260ms 让勾画完，再把这一行从原分组抽走：列表弹簧把它送到「已完成」，
        // 后面的行上移补位。等待链只认最后一次点击（连点不排队）。
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            guard sinkTokens[id] == token else { return }
            withAnimation(Motion.snappy(reduceMotion)) {
                sinking.remove(id)
                sinkTokens[id] = nil
            }
        }

        Reminders.cancel(for: todo)
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "「\(todo.title)」已完成") {
                undoCompletion(todo)
            }
        }
        SaveHelper.save(context, "勾掉这件待办")
    }

    private func delete(_ todo: TodoItem) {
        Reminders.cancel(for: todo)
        Feedback.play(.deleted)
        // 先抄一份：SwiftData 删了就回不来，撤销只能按字段重建
        let snapshot = todo.snapshot
        // 删除：左滑后行高收拢、上方的行补位
        withAnimation(Motion.rows(reduceMotion)) {
            context.delete(todo)
        }
        SaveHelper.save(context, "删除待办")
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "已删除「\(snapshot.title)」") {
                snapshot.restore(in: context)
            }
        }
    }

    private func undoCompletion(_ todo: TodoItem) {
        let id = todo.persistentModelID
        sinkTokens[id] = nil
        withAnimation(Motion.snappy(reduceMotion)) {
            sinking.remove(id)
            todo.isDone = false
            todo.completedAt = nil
        }
        // 勾掉时提醒被取消了，撤销后挂回去
        if todo.reminderDate != nil { Reminders.schedule(for: todo) }
        SaveHelper.save(context, "撤销完成")
    }

    private func addQuick() {
        let trimmed = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let todo = TodoItem(title: trimmed, dueDate: selected)
        withAnimation(Motion.rows(reduceMotion)) {
            context.insert(todo)
        }
        // 写不进去就把输入框里的字留着，不白白清掉
        guard SaveHelper.save(context, "这件待办") else { return }
        quickTitle = ""
        quickFocused = true
    }

    private func add(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        withAnimation(Motion.rows(reduceMotion)) {
            context.insert(TodoItem(title: trimmed, dueDate: selected))
        }
        SaveHelper.save(context, "语音记的待办")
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
