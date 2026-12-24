import SwiftUI
import SwiftData

/// 日历与日程（V4）：**月历是首屏第一焦点**，选中那一天的事项沉在月历下面（与待办共用一份数据）
struct CalendarView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 侧边栏停靠时把底栏收起来（底栏本身是系统 TabView 那条，不自己画）
    @Environment(AppShell.self) private var shell: AppShell?

    @Query(sort: [SortDescriptor(\TodoItem.createdAt, order: .reverse)])
    private var todos: [TodoItem]

    @State private var selected: Date = Calendar.current.startOfDay(for: .now)
    @AppStorage("soda.calendar.compactWeek") private var compactWeek = false
    @Environment(\.limber) private var limber
    @State private var showingAdd = false
    @State private var showingVoice = false
    @State private var editTarget: TodoItem?
    /// 删掉的日程：4.5 秒内抽得回来
    @State private var undo: UndoBanner?

    private let calendar = Calendar.current

    private func schedule() -> (Set<Date>, [TodoItem]) {
        var marks = Set<Date>()
        var events: [TodoItem] = []
        let target = calendar.startOfDay(for: selected)
        for todo in todos {
            guard let due = todo.dueDate else { continue }
            let day = calendar.startOfDay(for: due)
            marks.insert(day)
            if day == target { events.append(todo) }
        }
        events.sort { AgendaOrder.earlier($0.dueDate, $1.dueDate) }
        return (marks, events)
    }

    var body: some View {
        let (marks, events) = schedule()
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 4) {
                        if compactWeek {
                            WeekStrip(selected: $selected, isMarked: { marks.contains(calendar.startOfDay(for: $0)) })
                        } else {
                            MonthGrid(selected: $selected, isMarked: { marks.contains(calendar.startOfDay(for: $0)) })
                        }
                        Button {
                            Haptics.tap()
                            withAnimation(reduceMotion ? nil : limber.panel) { compactWeek.toggle() }
                        } label: {
                            Label(compactWeek ? "展开月历" : "收起为周历", systemImage: compactWeek ? "chevron.down" : "chevron.up")
                                .labelStyle(.iconOnly).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }.padding(.horizontal, 12).padding(.top, 8).agendaCell()
                    daySection(events)
                }
            }
            .listStyle(.insetGrouped)
            .agendaCanvas()
            .shopViewport {
                PageHeader(title: "日历", band: .none, showsSidebar: true) {

                    Button {
                        showingVoice = true
                    } label: {
                        HeaderActionIcon(icon: "mic")
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("语音加日程")
                    .accessibilityHint("说一句话就排进这一天")

                    // NAV-05：选中日已有安排时也能直接加一件（复用已有 `showingAdd` → TodoEditorView(defaultDate: selected)）
                    Button {
                        Haptics.tap()
                        showingAdd = true
                    } label: {
                        HeaderActionIcon(icon: "plus").studioZone(.plus)
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("新增日程")
                    .accessibilityHint("排进选中的这一天")
                }
            }
            .undoInset($undo)
            // 隐藏系统栏；底部由 ContentView 的 Paper dock 占位。
            .toolbar(.hidden, for: .navigationBar)
            // 抽屉打开时底栏保持原位，不缩放、不平移。
            .toolbar(.hidden, for: .tabBar)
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
        // NAV-02：本页局部 sheet 汇总上报，版本介绍不在它们头上抢着弹
        .presentationBlocker("calendar", active: showingAdd || editTarget != nil || showingVoice)
    }

    // MARK: 内容分区

    @Environment(\.dynamicTypeSize) private var agendaSize

    private func daySection(_ events: [TodoItem]) -> some View {
        let layout = agendaSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        let completed = events.filter(\.isDone).count
        return Group {
            layout {
                Text(selected.fullDayText + " · " + selectedLunarText).fixedSize(horizontal: false, vertical: true)
                if !agendaSize.isAccessibilitySize { Spacer() }
                if !events.isEmpty { Text("已完成 \(completed)/\(events.count)").monospacedDigit().fixedSize(horizontal: true, vertical: false) }
            }.font(.subheadline.weight(.medium))
                .padding(.horizontal, 16).accessibilityAddTraits(.isHeader).agendaCell()
            if events.isEmpty {
                AgendaEmpty(title: "这天还没有安排") { showingAdd = true }
            } else {
                ForEach(Array(events.enumerated()), id: \.element.id) { index, todo in
                    AgendaLine(item: todo, first: index == 0, last: index + 1 == events.count) {
                        row(todo)
                    }.agendaCell()
                }
            }
        }
    }

    /// 选中日的农历：节气（冬至这类）跟在农历后面，和月历格子里的小字同一套算法
    private var selectedLunarText: String {
        let info = Almanac.lunarInfo(of: selected)
        if let term = info.term { return info.shortText + "·" + term }
        return info.shortText
    }

    /// 语音说一件：直接排进当前选中的这一天
    private func add(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let todo = TodoItem(title: trimmed, dueDate: selected)
        withAnimation(Motion.rows(reduceMotion)) { context.insert(todo) }
        if !SaveHelper.save(context, "这件日程") { context.delete(todo) }
    }

    private func row(_ todo: TodoItem) -> some View {
        ScheduleRow(todo: todo, showDate: false, onEdit: { editTarget = todo }) {
            guard withAnimation(Motion.rows(reduceMotion), {
                SaveHelper.setDone(todo, to: !todo.isDone, in: context)
            }) else { return }
            if todo.isDone { Feedback.play(.checked) } else { Haptics.tap() }
        }
        .animation(Motion.slide(reduceMotion), value: todo.isDone)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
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
        let reminderID = Reminders.identifier(for: todo)
        let snapshot = todo.snapshot
        guard withAnimation(Motion.rows(reduceMotion), {
            SaveHelper.transaction(context, "删除日程") { context.delete(todo) }
        }) else { return }
        Feedback.play(.deleted)
        Reminders.cancel(identifier: reminderID)
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "已删除「\(snapshot.title)」") {
                snapshot.restore(in: context)
            }
        }
    }
}

// MARK: - 月历（V4）

/// 一格下部的小字：农历日（初七）/ 农历初一写月名（冬月）/ 节气（冬至）/ 节日（春节、中秋、国庆）。
/// `accent` 为真表示节气或节日，用品牌绿和普通农历日区分开。
private struct DayLabel: Equatable {
    var text: String
    var accent: Bool
}

/// 一格一天的真月历（V4 首屏第一焦点）：
/// - 每格两行：公历日号 + 农历小字（节气 / 节日用品牌绿），下面一颗小点＝这天有安排；
/// - **今天**＝品牌绿描边圈 + 品牌绿粗体日号；**选中**＝墨色实底白字块；
///   今天正好也被选中时，绿圈挪到墨块外面一圈——两个标记同时成立，一眼分得清；
/// - 上一月 / 下一月、回到今天、点一天看那天的事项，都和以前一样。
struct MonthGrid: View {
    @Binding var selected: Date
    var isMarked: (Date) -> Bool = { _ in false }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var anchor: Date = Calendar.current.startOfDay(for: .now)
    /// 这个月每一格的小字：按月算一次存下来，不在每次重绘时重算 42 天的农历 / 节气
    @State private var labels: [Date: DayLabel] = [:]

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
    private let letters = ["一", "二", "三", "四", "五", "六", "日"]
    /// 一格的高度：两行字 + 一颗小点，44pt 正好是能点准的最小高度
    private let cellHeight: CGFloat = 44

    private var anchorIsCurrentMonth: Bool {
        calendar.isDate(anchor, equalTo: .now, toGranularity: .month)
    }

    private var isTodaySelected: Bool { calendar.isDateInToday(selected) }

    /// 整月格子（周一起始，首尾补齐空格，月历不会歪）
    private func monthDays(for month: Date) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        let leading = (calendar.component(.weekday, from: interval.start) + 5) % 7
        var result: [Date?] = Array(repeating: nil, count: leading)
        for offset in 0..<count {
            result.append(calendar.date(byAdding: .day, value: offset, to: interval.start))
        }
        while result.count % 7 != 0 { result.append(nil) }
        return result
    }

    private var cells: [Date?] { monthDays(for: anchor) }

    var body: some View {
        VStack(spacing: 8) {
            header

            HStack(spacing: 2) {
                ForEach(letters, id: \.self) { letter in
                    Text(letter)
                        .font(.caption2)
                        .foregroundStyle(Ink.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)

            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day)
                    } else {
                        Color.clear.frame(height: cellHeight)
                    }
                }
            }
        }
        .onAppear {
            anchor = monthStart(selected)
            refreshLabels(for: anchor)
        }
        .onChange(of: anchor) { _, month in
            refreshLabels(for: month)
        }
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
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressScale)
            .foregroundStyle(Ink.secondary)
            .accessibilityLabel("上个月")

            Text(Business.monthTitle(anchor))
                .font(PaperType.action)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Button {
                shift(1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .frame(width: 44, height: 44)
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
                        .padding(.horizontal, 8)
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
        let tiny = labels[calendar.startOfDay(for: day)]

        // 今天：品牌绿粗体日号；选中：墨块反白字。两者同时成立时字仍反白，绿圈挪到块外
        let numberInk: Color = isSelected
            ? Color(.systemBackground)
            : (isToday ? Brand.color : Color.primary)
        let subInk: Color = isSelected
            ? Color(.systemBackground).opacity(0.85)
            : ((tiny?.accent ?? false) ? Color.primary : Ink.secondary)
        let dotInk: Color = isSelected ? Color(.systemBackground) : Ink.secondary

        return Button {
            if !isSelected { Haptics.snap() }
            selected = calendar.startOfDay(for: day)
        } label: {
            VStack(spacing: 1) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.system(size: 15, weight: isToday ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(numberInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(tiny?.text ?? " ")
                    .font(.system(size: 10, weight: (tiny?.accent ?? false) ? .semibold : .regular))
                    .foregroundStyle(subInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .frame(height: 11)

                Circle()
                    .fill(marked ? dotInk : .clear)
                    .frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: cellHeight)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                        .fill(Color.primary)
                }
            }
            .overlay {
                // 仅在今天未选中时保留细圈，
                // 这样「今天」和「选中」同时成立时分得清是哪两个标记
                if isToday && !isSelected {
                    RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.6), lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(accessibilityText(day, isSelected: isSelected, isToday: isToday, marked: marked))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func accessibilityText(_ day: Date, isSelected: Bool, isToday: Bool, marked: Bool) -> String {
        var parts = [day.shortDay, "周" + WeekMath.weekdayLetter(day)]
        if let lunar = labels[calendar.startOfDay(for: day)], !lunar.text.isEmpty {
            // 节气 / 节日直接念名字，普通农历日念「农历初七」
            parts.append(lunar.accent ? lunar.text : "农历" + lunar.text)
        }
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

    // MARK: 每格的小字（农历 / 节气 / 节日）——算法全在 LunarCalendar.swift，这里只取现成的

    private func refreshLabels(for month: Date) {
        var result: [Date: DayLabel] = [:]
        for case let day? in monthDays(for: month) {
            result[calendar.startOfDay(for: day)] = lunarLabel(for: day)
        }
        labels = result
    }

    /// 一格的小字：节气 > 节日 > 农历初一写月名 > 农历日名
    private func lunarLabel(for day: Date) -> DayLabel {
        if let term = Almanac.termName(on: day) { return DayLabel(text: term, accent: true) }
        if let festival = festivalName(on: day) { return DayLabel(text: festival, accent: true) }
        let info = Almanac.lunarInfo(of: day)
        if info.dayText == "初一" { return DayLabel(text: info.monthText, accent: false) }
        return DayLabel(text: info.dayText, accent: false)
    }

    /// 节日和「节日倒计时」同一套口径：春节（正月初一）、中秋（八月十五）按农历，国庆按公历 10 月 1 日。
    /// 取值全部来自 Almanac 算好的农历月日，不在这里另算历法。
    private func festivalName(on day: Date) -> String? {
        let comps = calendar.dateComponents([.month, .day], from: day)
        if comps.month == 10, comps.day == 1 { return "国庆" }
        let info = Almanac.lunarInfo(of: day)
        if info.monthText == "正月", info.dayText == "初一" { return "春节" }
        if info.monthText == "八月", info.dayText == "十五" { return "中秋" }
        return nil
    }
}
