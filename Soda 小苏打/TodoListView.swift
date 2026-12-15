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
    @Environment(\.scenePhase) private var scenePhase
    /// 侧边栏停靠时把底栏收起来
    @Environment(AppShell.self) private var shell: AppShell?

    @Query(sort: [SortDescriptor(\TodoItem.createdAt, order: .reverse)])
    private var todos: [TodoItem]

    @Query private var memos: [Memo]

    @State private var selected: Date = Calendar.current.startOfDay(for: .now)
    /// 「今天」的零点（V3）：跨午夜 / 切回前台时刷新。分组一律按日历日差算，不拿字符串比日期
    @State private var todayStart: Date = Calendar.current.startOfDay(for: .now)
    @State private var quickTitle = ""
    @State private var showingAdd = false
    @State private var editTarget: TodoItem?
    @State private var showingVoice = false
    @State private var showingMemos = false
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
        items.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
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

    /// 周条小环：这一天约了几件事、做完了几件
    private func dayProgress(_ day: Date) -> DayProgress? {
        let items = todos.filter { todo in
            guard let due = todo.dueDate else { return false }
            return calendar.isDate(due, inSameDayAs: day)
        }
        guard !items.isEmpty else { return nil }
        return DayProgress(done: items.filter(\.isDone).count, total: items.count)
    }

    private var selectedIsToday: Bool { calendar.isDate(selected, inSameDayAs: todayStart) }

    /// 完成度卡数的是哪一摊：选中这天有安排就数这天，这天空着就数全部（口径原样保留）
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
                        // V3：完成度卡保留，但降为紧凑辅助，首屏第一眼留给「今天」
                        TodoProgressCard(
                            done: progressScope.done,
                            total: progressScope.total,
                            scope: progressScope.title,
                            compact: true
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
                    // 什么都没记：就这一张卡，不再让别的卡跟在后面叠着
                    Section {
                        emptyCard
                    } header: {
                        Text("待办").pinnedHeader()
                    }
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

                otherSection
            }
            .listStyle(.inset)
            .listSectionSpacing(Radius.gap)
            .paperBackground()
            // 导航栏收起来（底栏是系统原生的，别再隐藏 tabBar）
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(.visible, for: .tabBar)
            .undoInset($undo)
            // 跨午夜 / 跨月 / 跨年：停在待办页过了零点，分组自己翻到新的一天
            .task { await watchMidnight() }
            .onAppear { refreshToday() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refreshToday() }
            }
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
        // NAV-02：本页局部 sheet / 备忘 cover 汇总上报，版本介绍不在它们头上抢着弹
        .presentationBlocker(
            "todos",
            active: showingAdd || editTarget != nil || showingVoice
                || showingMemos || sharePayload != nil
                || showingMemos || sharePayload != nil || confirmingClearDone
        )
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
    }

    /// 一个普通分组：未完成的那些行 + 带件数的标题；空着的组不摆出来
    @ViewBuilder
    private func itemSection(
        title: String,
        items: [TodoItem],
        tone: StatusTone = .neutral
    ) -> some View {
        Section {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, todo in
                row(todo)
                    .cardRow(top: index == 0, bottom: index == items.count - 1)
            }
        } header: {
            groupHeader(title, count: items.count, tone: tone)
        }
    }

    /// 今天：首屏第一焦点。这一档永远摆出来（空着就给一句「今天没有安排」），件数照实写
    @ViewBuilder
    private var todaySection: some View {
        Section {
            if todayItems.isEmpty {
                Text("今天没有安排。上面写一件就会加进来。")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .cardRow()
            } else {
                ForEach(Array(todayItems.enumerated()), id: \.element.id) { index, todo in
                    row(todo)
                        .cardRow(top: index == 0, bottom: index == todayItems.count - 1)
                }
            }
        } header: {
            groupHeader("今天", count: todayItems.count, emphasized: true)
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
        if !overdueItems.isEmpty { parts.append("逾期 \(overdueItems.count) 件") }
        if let earliest = overdueItems.first?.dueDate {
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
