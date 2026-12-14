import SwiftUI
import SwiftData

/// 日历与日程：周条带 + 当天日程（与待办共用数据）
struct CalendarView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 侧边栏停靠时把底栏收起来（底栏本身是系统 TabView 那条，不自己画）
    @Environment(AppShell.self) private var shell: AppShell?

    @Query(sort: [SortDescriptor(\TodoItem.createdAt, order: .reverse)])
    private var todos: [TodoItem]

    @State private var selected: Date = Calendar.current.startOfDay(for: .now)
    @State private var showingAdd = false
    @State private var showingVoice = false
    @State private var editTarget: TodoItem?
    /// 删掉的日程：4.5 秒内抽得回来
    @State private var undo: UndoBanner?

    private let calendar = Calendar.current

    private var dayItems: [TodoItem] {
        todos
            .filter { todo in
                guard let due = todo.dueDate else { return false }
                return calendar.isDate(due, inSameDayAs: selected)
            }
            .sorted { lhs, rhs in
                if lhs.isDone != rhs.isDone { return !lhs.isDone }
                return (lhs.dueDate ?? .now) < (rhs.dueDate ?? .now)
            }
    }

    private var doneCount: Int { dayItems.filter(\.isDone).count }
    private var monthItems: [TodoItem] {
        todos.filter { todo in
            guard let due = todo.dueDate else { return false }
            return calendar.isDate(due, equalTo: selected, toGranularity: .month)
        }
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
                Section {
                    // 这页叫「日历」，就得有一张真正的月历：只看一条周条时，翻月只能一周一周点
                    MonthGrid(selected: $selected, isMarked: marked)
                        .padding(.vertical, 4)
                        .cardRow()
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))

                if todos.isEmpty {
                    emptySection
                } else {
                    daySection
                    if monthItems.isEmpty { monthEmptySection }
                }
            }
            .listStyle(.inset)
            .listSectionSpacing(Radius.gap)
            .paperBackground()
            .undoInset($undo)
            // 顶部：大标题和动作胶囊同一行，下面直接接周条
            .safeAreaInset(edge: .top, spacing: 0) {
                PageHeader(title: "日历") {
                    SidebarMenuButton()

                    Button {
                        showingVoice = true
                    } label: {
                        HeaderActionIcon(icon: "mic")
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("语音加日程")
                    .accessibilityHint("说一句话就排进这一天")
                }
            }
            // 底栏用系统原生的液态玻璃 Tab 条，只把导航栏收起来；「＋」浮在底栏上方
            .toolbar(.hidden, for: .navigationBar)
            // 第二批：侧边栏打开时不再收底栏（底栏原生、唯一、不参与缩放）
            .toolbar(.visible, for: .tabBar)
            .sheet(isPresented: $showingAdd) {
                TodoEditorView(defaultDate: selected)
            }
            .sheet(item: $editTarget) { todo in
                TodoEditorView(todo: todo)
            }
            .sheet(isPresented: $showingVoice) {
                VoiceSheet(
                    title: "语音加日程",
                    placeholder: "例：明天下午给老周送两箱矿泉水",
                    confirmTitle: "记上"
                ) { text in
                    add(text)
                }
            }
        }
    }

    // MARK: 内容分区

    /// 一件日程都没有：整页一张空状态卡（图标 + 一句话 + 一个动作），不留空白页。
    /// 页眉仍写着选中的那一天——「加一件」会直接排进那天，得让人看得见目标日
    @ViewBuilder
    private var emptySection: some View {
        Section {
            EmptyStateView(
                icon: "calendar",
                title: "日历还空着",
                message: "加一件要做的事，日子就有安排了；没空打字就说一句。"
            ) {
                Button("加一件") { showingAdd = true }
                    .buttonStyle(InkSolidButtonStyle())
            }
            .cardRow()

            Text("\(Business.monthTitle(selected))：这个月还没有别的日程。加进来的事会排在上面这一天。")
                .sectionNote()
        } header: {
            Text(selected.fullDayText + " · " + summaryText).pinnedHeader()
        }
    }

    @ViewBuilder
    private var daySection: some View {
        Section {
            if dayItems.isEmpty {
                EmptyStateView(
                    icon: "calendar",
                    title: "这天没有安排",
                    message: "加一件日程，会和待办一起出现在「今天」。"
                ) {
                    Button("加一件") { showingAdd = true }
                        .buttonStyle(InkSolidButtonStyle())
                }
                .cardRow()
            } else {
                ForEach(Array(dayItems.enumerated()), id: \.element.id) { index, todo in
                    row(todo)
                        .cardRow(top: index == 0, bottom: index == dayItems.count - 1)
                }
            }
        } header: {
            // 只留「哪天 + 几件」：和待办页同一份数据这件事不需要每屏解释一遍
            Text(selected.fullDayText + " · " + summaryText).pinnedHeader()
        }
    }

    private var monthEmptySection: some View {
        Section {
            Text("这个月还没有别的日程。")
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
                .cardRow()
        } header: {
            Text(Business.monthTitle(selected)).pinnedHeader()
        }
    }

    private var summaryText: String {
        if dayItems.isEmpty { return "空" }
        if doneCount == 0 { return "\(dayItems.count) 件" }
        return "\(dayItems.count) 件 · 已做 \(doneCount)"
    }

    /// 语音说一件：直接排进当前选中的这一天
    private func add(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        withAnimation(Motion.rows(reduceMotion)) {
            context.insert(TodoItem(title: trimmed, dueDate: selected))
        }
        SaveHelper.save(context, "这件日程")
    }

    private func row(_ todo: TodoItem) -> some View {
        ScheduleRow(todo: todo) {
            // 和待办页同一套动作：勾选、删除线、换组都是同一个 spring
            withAnimation(Motion.rows(reduceMotion)) {
                todo.isDone.toggle()
                todo.completedAt = todo.isDone ? .now : nil
            }
            if todo.isDone {
                Feedback.play(.checked)
                Reminders.cancel(for: todo)
            } else {
                Haptics.tap()
            }
            SaveHelper.save(context, "勾掉这件事")
        }
        .animation(Motion.slide(reduceMotion), value: todo.isDone)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button("删除", systemImage: "trash", role: .destructive) {
                delete(todo)
            }
        }
        .contextMenu {
            Button("编辑", systemImage: "pencil") { editTarget = todo }
            Button("删除", systemImage: "trash", role: .destructive) {
                delete(todo)
            }
        }
    }

    private func delete(_ todo: TodoItem) {
        Reminders.cancel(for: todo)
        Feedback.play(.deleted)
        let snapshot = todo.snapshot
        withAnimation(Motion.rows(reduceMotion)) {
            context.delete(todo)
        }
        SaveHelper.save(context, "删除日程")
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "已删除「\(snapshot.title)」") {
                snapshot.restore(in: context)
            }
        }
    }
}

// MARK: - 月历

/// 一格一天的真月历：上一月 / 下一月、回到今天、有安排的日子带小点、今天一个绿点。
/// 点一天就看那天的安排（下面那一段）。以前这页只有一条周条，翻月份只能一周一周点。
struct MonthGrid: View {
    @Binding var selected: Date
    var isMarked: (Date) -> Bool = { _ in false }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var anchor: Date = Calendar.current.startOfDay(for: .now)

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
    private let letters = ["一", "二", "三", "四", "五", "六", "日"]

    private var anchorIsCurrentMonth: Bool {
        calendar.isDate(anchor, equalTo: .now, toGranularity: .month)
    }

    private var isTodaySelected: Bool { calendar.isDateInToday(selected) }

    /// 整月格子（周一起始，首尾补齐空格，月历不会歪）
    private var cells: [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: anchor) else { return [] }
        let count = calendar.range(of: .day, in: .month, for: anchor)?.count ?? 30
        let leading = (calendar.component(.weekday, from: interval.start) + 5) % 7
        var result: [Date?] = Array(repeating: nil, count: leading)
        for offset in 0..<count {
            result.append(calendar.date(byAdding: .day, value: offset, to: interval.start))
        }
        while result.count % 7 != 0 { result.append(nil) }
        return result
    }

    var body: some View {
        VStack(spacing: 8) {
            header

            HStack(spacing: 2) {
                ForEach(letters, id: \.self) { letter in
                    Text(letter)
                        .font(.caption2)
                        .foregroundStyle(Ink.tertiary)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day)
                    } else {
                        Color.clear.frame(height: 38)
                    }
                }
            }
        }
        .onAppear { anchor = monthStart(selected) }
        .onChange(of: selected) { _, day in
            let target = monthStart(day)
            if !calendar.isDate(target, equalTo: anchor, toGranularity: .month) {
                anchor = target
            }
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Button {
                shift(-1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.footnote.weight(.semibold))
                    .frame(width: 36, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressScale)
            .foregroundStyle(Ink.secondary)
            .accessibilityLabel("上个月")

            Text(Business.monthTitle(anchor))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Button {
                shift(1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .frame(width: 36, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressScale)
            .foregroundStyle(Ink.secondary)
            .accessibilityLabel("下个月")

            Spacer(minLength: 0)

            if !isTodaySelected || !anchorIsCurrentMonth {
                Button {
                    Haptics.tap()
                    withAnimation(Motion.slide(reduceMotion)) {
                        selected = calendar.startOfDay(for: .now)
                        anchor = monthStart(.now)
                    }
                } label: {
                    Text("今天")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 9)
                        .frame(height: 28)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.pressScale)
                .foregroundStyle(Ink.secondary)
                .accessibilityLabel("回到今天")
            }
        }
    }

    private func dayCell(_ day: Date) -> some View {
        let isSelected = calendar.isDate(day, inSameDayAs: selected)
        let isToday = calendar.isDateInToday(day)
        let marked = isMarked(day)

        let dot: Color? = {
            if isToday { return isSelected ? Color(.systemBackground) : Brand.color }
            if marked { return isSelected ? Color(.systemBackground) : Ink.tertiary }
            return nil
        }()

        return Button {
            selected = calendar.startOfDay(for: day)
        } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.caption.monospacedDigit())
                    .fontWeight(isToday ? .semibold : .regular)
                    .foregroundStyle(
                        isSelected ? Color(.systemBackground) : (isToday ? Color.primary : Ink.secondary)
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Circle()
                    .fill(dot ?? .clear)
                    .frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(label(day, isSelected: isSelected, isToday: isToday, marked: marked))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func label(_ day: Date, isSelected: Bool, isToday: Bool, marked: Bool) -> String {
        var parts = [day.shortDay, "周" + WeekMath.weekdayLetter(day)]
        if isToday { parts.append("今天") }
        if marked { parts.append("有安排") }
        if isSelected { parts.append("已选中") }
        return parts.joined(separator: "，")
    }

    private func shift(_ delta: Int) {
        guard let next = calendar.date(byAdding: .month, value: delta, to: anchor) else { return }
        withAnimation(Motion.slide(reduceMotion)) {
            anchor = next
            // 选中日跟到新月份的第一天，下面的安排不会还停在上个月
            selected = monthStart(next)
        }
    }

    private func monthStart(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
    }
}
