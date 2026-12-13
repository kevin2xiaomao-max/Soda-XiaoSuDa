import SwiftUI
import SwiftData

// MARK: - 底栏

/// 底部四格。「我的」不在底栏里，走左上角的侧边栏
enum AppTab: String, Hashable, CaseIterable, Identifiable {
    case today, todos, calendar, business
    /// 底栏右侧那颗「＋」：带 `.prominent` 角色的第五个 Tab，只做动作、不承载页面。
    /// 选中它时 ContentView 立刻把选中态还给上一个页面并弹「新建」。
    case newEntry

    var id: String { rawValue }

    /// 真正有页面的四格（`allCases` 也含 newEntry，循环时用这个）
    static let pages: [AppTab] = [.today, .todos, .calendar, .business]

    var title: String {
        switch self {
        case .today: "今天"
        case .todos: "待办"
        case .calendar: "日历"
        case .business: "经营"
        case .newEntry: "新建"
        }
    }

    var icon: String {
        switch self {
        case .today: "sun.max"
        case .todos: "checkmark.circle"
        case .calendar: "calendar"
        case .business: "chart.bar"
        case .newEntry: "plus"
        }
    }
}

// MARK: - 侧边栏能打开的东西

/// 侧边栏里只有原「我的」页的入口：没有今天/待办/日历/经营。
/// 另外两个：底部左侧设置按钮打开设置页，右侧铅笔打开「记一笔」
enum SidebarSheet: String, Identifiable, Hashable {
    case guide, memos, customers, deliveries, csv, json, entry, settings
    /// 工作台：一页便当格（经营大格 / 今日三件事 / 天气节日临期 / RSS / 快捷六格 / 番茄钟 / 车况）
    case workbench
    /// 小工具合集：一个入口、一页格子（计算器 / 找零 / 收款码 / 临期 / 天气 / 节日）
    case tools
    /// 阅读：RSS 订阅（今日 / 频道 / 文章 / 外观），只读不碰账本
    case reading
    /// 全局搜索：不在侧边栏的条目里，只从底部那颗搜索胶囊打开
    case search

    var id: String { rawValue }
}

// MARK: - 外壳状态

@Observable
final class AppShell {
    /// 最近打开的那一项的 UserDefaults 键（侧边栏初始化时也读它）
    static let lastOpenedKey = "sidebar.lastOpened"

    var tab: AppTab = .today
    /// 是否已经「停靠」在打开状态（工具栏、无障碍用）
    var sidebarOpen = false
    /// 0…1 的实时拖拽进度：侧边栏位移、内容区缩放、遮罩都用它
    var progress: CGFloat = 0
    /// 侧边栏里点开的那个弹窗（功能介绍/客户簿/外卖配送/导出/备份/设置/记一笔）
    var sheet: SidebarSheet?
    /// 侧边栏里点开、但应该是「一页」而不是弹窗的那几项（备忘、备份 JSON）：整屏盖上来，自带页眉和关闭
    var page: SidebarSheet?
    /// 当前选中的那一项：侧边栏滑出来时它带浅灰胶囊底
    var lastOpened: SidebarSheet?

    init() {
        lastOpened = UserDefaults.standard
            .string(forKey: Self.lastOpenedKey)
            .flatMap(SidebarSheet.init(rawValue:))
    }

    func openSidebar() {
        sidebarOpen = true
        progress = 1
    }

    func closeSidebar() {
        sidebarOpen = false
        progress = 0
    }

    func open(_ item: SidebarSheet) {
        sidebarOpen = false
        progress = 0
        lastOpened = item
        UserDefaults.standard.set(item.rawValue, forKey: Self.lastOpenedKey)
        // 备忘、备份 JSON、设置、客户簿、外卖配送、导出 CSV、功能介绍、搜索：都是「页」不是弹窗。
        // 系统弹窗的毛玻璃导航条会把壁纸糊成一条白雾、标题洗得发灰，分区标题带也接不上壁纸。
        // 只剩「记一笔」还是弹窗（一张短表单，不需要页眉）。
        if item == .entry {
            page = nil
            sheet = item
        } else {
            sheet = nil
            page = item
        }
    }

    /// 搜索不是侧边栏的一项：打开它不改「最近打开」那一行的胶囊位置
    func openSearch() {
        sidebarOpen = false
        progress = 0
        sheet = nil
        page = .search
    }
}

// MARK: - 右上角那颗开关

/// 主界面（四个 Tab 都一样）顶部胶囊里的一格：44×44，点开左侧滑出的侧边栏
struct SidebarMenuButton: View {
    @Environment(AppShell.self) private var shell: AppShell?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            // Batch 2：在读内存、起动画之前先记一次「打开前基准」，并开 SIDEBAR 高频窗口
            Perf.sidebarOpenStart()
            withAnimation(Motion.present(reduceMotion)) {
                shell?.openSidebar()
            }
        } label: {
            HeaderActionIcon(icon: "sidebar.left")
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("打开侧边栏")
        .accessibilityHint("阅读、功能介绍、备忘、客户簿、外卖配送、小工具、导出 CSV、备份 JSON")
    }
}

// MARK: - 侧边栏的配色

/// 侧边栏的面子：**平铺的一整块实色**，颜色跟主题走，和首页同一族。
/// 浅色：暖白面板 + 墨绿深字；深色：深墨绿面板 + 白字。
/// 不再用系统玻璃（`glassEffect` 取的是窗口外观，深色下会被洗成淡青），也不再投投影。
private enum SidebarPalette {
    /// 浅色面板：暖白（和首页的纸面同一个色）
    static let lightPanel = Color(rgb: 0xF7F7F1)
    /// 深色面板：深墨绿（和首页的墨绿底同一个色值）
    static let darkPanelTop = Color(rgb: 0x0A2A20)
    static let darkPanelBottom = Color(rgb: 0x04160F)

    /// 浅色字：深墨绿；深色字：纯白
    static func ink(_ dark: Bool) -> Color { dark ? .white : Color(rgb: 0x123A2C) }
    /// 次级字（分组标题、行尾值）：同一色相退一档
    static func secondaryInk(_ dark: Bool) -> Color {
        dark ? Color(white: 1, opacity: 0.72) : Color(rgb: 0x43685A)
    }

    /// 选中行胶囊：浅色是品牌绿 12%，深色是白 14%
    static func pill(_ dark: Bool) -> Color {
        dark ? Color(white: 1, opacity: 0.14) : Brand.light.opacity(0.14)
    }

    /// 分隔线
    static func line(_ dark: Bool) -> Color {
        dark ? Color(white: 1, opacity: 0.14) : Color(rgb: 0x123A2C).opacity(0.12)
    }

    /// 面板底：深色从上到下深一档，浅色是一色暖白
    static func panel(_ dark: Bool) -> LinearGradient {
        dark
            ? LinearGradient(colors: [darkPanelTop, darkPanelBottom], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [lightPanel, lightPanel], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - 侧边栏的条目

enum SidebarGroup: String, CaseIterable, Identifiable {
    case common = "常用"
    case data = "导出与备份"

    var id: String { rawValue }
}

/// 侧边栏能点开的几项。原来的「外观 / 强调色 / 字号」三行点了没反应，已经删掉：
/// 只留真的能打开的东西。
enum SidebarEntry: String, CaseIterable, Identifiable {
    /// 「常用」第一行：工作台（一页便当格）
    case workbench
    /// 阅读
    case reading
    case guide, memos, customers, deliveries, tools
    /// 不是一页：点一下把今天晨报读出来（再点一下停）。放在小工具下面，行高和其他行一致
    case brief
    case csv, json

    var id: String { rawValue }

    var title: String {
        switch self {
        case .workbench: "工作台"
        case .reading: "阅读"
        case .guide: "功能介绍"
        case .memos: "备忘"
        case .customers: "客户簿"
        case .deliveries: "外卖配送"
        case .tools: "小工具"
        case .brief: "晨报播报"
        case .csv: "导出 CSV"
        case .json: "备份 JSON"
        }
    }

    var icon: String {
        switch self {
        case .workbench: "rectangle.3.group"
        case .reading: "book"
        case .guide: "book.closed"
        case .memos: "note.text"
        case .customers: "person.2"
        case .deliveries: "bicycle"
        case .tools: "square.grid.2x2"
        case .brief: "speaker.wave.2.fill"
        case .csv: "tablecells"
        case .json: "externaldrive"
        }
    }

    /// 晨报播报没有对应的页：它的动作在 SidebarView 里（读还是停），所以这里是 nil
    var sheet: SidebarSheet? {
        switch self {
        case .workbench: .workbench
        case .reading: .reading
        case .guide: .guide
        case .memos: .memos
        case .customers: .customers
        case .deliveries: .deliveries
        case .tools: .tools
        case .brief: nil
        case .csv: .csv
        case .json: .json
        }
    }

    var group: SidebarGroup {
        switch self {
        case .workbench, .reading, .guide, .memos, .customers, .deliveries, .tools, .brief: .common
        case .csv, .json: .data
        }
    }
}

// MARK: - 选中胶囊的几何

/// 侧边栏行所在坐标系
private enum SidebarLayout {
    static let rows = "sidebar.rows"
}

/// 把每一行的位置报上来：手指拖动时靠它算落在哪一行
private struct RowFramePreference: PreferenceKey {
    static var defaultValue: [SidebarEntry: CGRect] { [:] }

    static func reduce(value: inout [SidebarEntry: CGRect], nextValue: () -> [SidebarEntry: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

// MARK: - 侧边栏

/// 宽 300，浅色纯白 / 深色 #0B0B0D，无卡片容器，只有右侧一道轻微投影。
/// 行高 52、图标 24、文字 17、左距 20；选中行是左右各让 12 的浅灰胶囊；
/// 分组标题 13 灰字，组间 0.5pt 浅灰分隔线，左右距 20
struct SidebarView: View {
    let onClose: () -> Void

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
        // 一滑出来胶囊就在上次打开的那行（不用等 onAppear）
        let saved = UserDefaults.standard
            .string(forKey: AppShell.lastOpenedKey)
            .flatMap(SidebarSheet.init(rawValue:))
        _activeEntry = State(initialValue: saved.flatMap { sheet in
            SidebarEntry.allCases.first { $0.sheet == sheet }
        })
    }

    @Environment(AppShell.self) private var shell: AppShell?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 晨报播报要读的数：今日收款、待收笔数、待办数（和今天页晨报卡同一套口径）
    @Query(sort: [SortDescriptor(\LedgerEntry.date, order: .reverse)])
    private var entries: [LedgerEntry]
    @Query private var todos: [TodoItem]

    /// 播报状态只看这个单例（同一时刻只读一段）
    @State private var reader = VoiceReader.shared

    /// 晨报播报那一段的 id：和以前今天页那颗钮用同一个，切页面停的逻辑不用改
    private static let briefID = "morning-brief"

    /// 胶囊当前停在那一行：点选、拖动都只改这一个值
    @State private var activeEntry: SidebarEntry?
    @State private var rowFrames: [SidebarEntry: CGRect] = [:]
    @State private var listHeight: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0

    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 52
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 24
    @ScaledMetric(relativeTo: .body) private var textSize: CGFloat = 17
    @ScaledMetric(relativeTo: .title2) private var headerSize: CGFloat = 22
    @ScaledMetric(relativeTo: .footnote) private var groupTitleSize: CGFloat = 13

    private let width: CGFloat = 300

    /// 面板上的字色：浅色墨绿、深色白（跟主题走，和首页同一族）
    private var ink: Color { SidebarPalette.ink(scheme == .dark) }
    private var inkSecondary: Color { SidebarPalette.secondaryInk(scheme == .dark) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(visibleGroups.enumerated()), id: \.element.0) { index, pair in
                        if index > 0 {
                            Rectangle()
                                .fill(SidebarPalette.line(scheme == .dark))
                                .frame(height: 0.5)
                                .padding(.horizontal, 20)
                        }
                        groupBlock(pair.0, pair.1)
                    }

                }
                .padding(.top, 2)
                .padding(.bottom, 16)
                .coordinateSpace(name: SidebarLayout.rows)
                .animation(pillAnimation, value: activeEntry)
                .background(
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { listHeight = proxy.size.height }
                            .onChange(of: proxy.size.height) { _, height in listHeight = height }
                    }
                )
                .onPreferenceChange(RowFramePreference.self) { frames in
                    rowFrames = frames
                }
                // 胶囊画在行的**背后**：文字压在上面，不会被那层浅底洗得发虚
                .background(alignment: .topLeading) { pillLayer }
                .simultaneousGesture(selectionDrag)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { viewportHeight = proxy.size.height }
                        .onChange(of: proxy.size.height) { _, height in viewportHeight = height }
                }
            )

            bottomBar
        }
        .frame(width: width, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        // 平铺的一块实色：不玻璃、不投影。
        // 背景钻到安全区里（状态栏、小白条也是同一块），面板才是一整片，不是中间一段
        .background { panelBackground }
        // 开合手势统一在 ContentView 层处理（要跟手，就得跟内容区一起算进度），
        // 这里不再自己吞横向拖动
        // 留住里面的每一行、每个按钮给 VoiceOver，只声明成模态层
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel("侧边栏菜单")
        .onAppear {
            // T8：侧边栏第一次被建出来（它带两条 @Query，只在开合时挂）
            Perf.mark(.sidebar)
            // Batch 2：侧边栏内容第一次真的出现在屏上
            Perf.sidebarContentShown()
            syncActiveEntry()
        }
        .onChange(of: shell?.sheet) { _, _ in syncActiveEntry() }
    }

    /// 面板底：**一整块实色**，颜色跟主题走。
    ///
    /// 浅色暖白 + 墨绿深字，深色深墨绿 + 白字：和首页是同一族颜色，
    /// 不再用系统玻璃（它取的是窗口外观，深色下会把面板洗成一层淡青，白字压不住）。
    private var panelBackground: some View {
        SidebarPalette.panel(scheme == .dark)
            .ignoresSafeArea()
    }

    // MARK: 选中胶囊

    /// 拖动选行中：胶囊直接跳到目标行，不插值
    /// （插值会让它从上一个分组标题上方滑过去，看着像盖住了标题）
    @State private var draggingRows = false

    private var pillAnimation: Animation? {
        (reduceMotion || draggingRows) ? nil : Motion.spring
    }

    /// 内容装得下才允许拖动选行；装不下时（大字号）滚动优先，不抢手势
    private var allowsDragSelect: Bool {
        viewportHeight > 0 && listHeight <= viewportHeight + 1
    }

    private var visibleEntries: [SidebarEntry] {
        visibleGroups.flatMap { $0.1 }
    }

    /// 最近打开过的那一项跟着 App 状态走，侧边栏一滑出来胶囊就在对的路上
    private func syncActiveEntry() {
        guard
            let sheet = shell?.sheet ?? shell?.lastOpened,
            let entry = SidebarEntry.allCases.first(where: { $0.sheet == sheet })
        else { return }
        activeEntry = entry
    }

    private func select(_ entry: SidebarEntry, animated: Bool = true) {
        guard activeEntry != entry else { return }
        if animated {
            withAnimation(Motion.slide(reduceMotion)) {
                activeEntry = entry
            }
        } else {
            activeEntry = entry
        }
    }

    /// 点一行：有页就开页（恢复成以前的左右滑动条），没页就是「晨报播报」那一行
    private func activate(_ entry: SidebarEntry) {
        if let sheet = entry.sheet {
            // 切页面就停播（和切 tab、来电一个待遇），别让上一页的声音跟过去
            reader.stop()
            // 减弱动效时 progress 直接归零，不让面板横向滑回去
            withAnimation(Motion.present(reduceMotion)) {
                shell?.open(sheet)
            }
        } else {
            toggleBrief()
        }
    }

    /// 晨报播报：点一下读，再点就是停（大豆包失败会自己回退系统语音，错误在设置里）
    private func toggleBrief() {
        Haptics.tap()
        reader.toggle(
            MorningSpeech.text(
                entries: entries,
                todos: todos,
                car: CarStore.shared.snapshot
            ),
            id: Self.briefID
        )
    }

    /// 手指落在哪一行：取竖直方向最近的一行
    private func entry(at y: CGFloat) -> SidebarEntry? {
        visibleEntries
            .compactMap { entry in rowFrames[entry].map { (entry, abs($0.midY - y)) } }
            .min { $0.1 < $1.1 }?
            .0
    }

    /// 在行上上下拖：胶囊跟着手指逐行移动，松手吸附到最近一行并触发这一行
    private var selectionDrag: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .named(SidebarLayout.rows))
            .onChanged { value in
                guard allowsDragSelect, let target = entry(at: value.location.y) else { return }
                draggingRows = true
                select(target, animated: false)
            }
            .onEnded { value in
                draggingRows = false
                guard allowsDragSelect, let target = entry(at: value.location.y) else { return }
                select(target, animated: false)
                activate(target)
            }
    }

    private var activeFrame: CGRect? {
        guard let activeEntry else { return nil }
        return rowFrames[activeEntry]
    }

    /// 全侧边栏只有这一颗胶囊：位置、宽度跟着选中行走，**高度固定为行高**。
    /// 拖动中不插值，所以它不会拉长、不会变形、也不会从分组标题上滑过去
    @ViewBuilder
    private var pillLayer: some View {
        if let frame = activeFrame {
            Capsule(style: .continuous)
                .fill(SidebarPalette.pill(scheme == .dark))
                // 行自己左右让 12，胶囊也跟着让 12；高度锁死 52（大字号时按行高缩放）
                .frame(width: max(frame.width - 24, 0), height: rowHeight)
                .offset(
                    x: frame.minX + 12,
                    // 行高可能比 frame 略高：垂直居中后不会碰到上下的分组标题
                    y: frame.minY + max((frame.height - rowHeight) / 2, 0)
                )
                .animation(pillAnimation, value: activeEntry)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // MARK: 顶部

    private var header: some View {
        HStack(spacing: 6) {
            Text(Soda.name)
                .font(.system(size: headerSize, weight: .bold))
                .foregroundStyle(ink)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            // 关了也不会迷路：右上角一颗圆钮
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(ink)
                    .frame(width: Radius.control, height: Radius.control)
                    .background(ink.opacity(0.08), in: Circle())
                    .overlay(Circle().strokeBorder(ink.opacity(0.14), lineWidth: 0.75))
                    .contentShape(Circle())
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("收起侧边栏")
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    // MARK: 分组

    private var visibleGroups: [(SidebarGroup, [SidebarEntry])] {
        SidebarGroup.allCases.compactMap { group in
            let items = SidebarEntry.allCases.filter { $0.group == group }
            return items.isEmpty ? nil : (group, items)
        }
    }

    private func groupBlock(_ group: SidebarGroup, _ items: [SidebarEntry]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(group.rawValue)
                .font(.system(size: groupTitleSize))
                .foregroundStyle(inkSecondary)
                .padding(.leading, 20)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)

            ForEach(items) { entry in
                row(entry)
            }
        }
    }

    private func row(_ entry: SidebarEntry) -> some View {
        let speaking = entry == .brief && reader.isSpeaking(id: Self.briefID)

        return SidebarRowView(
            title: speaking ? "停止播报" : entry.title,
            icon: speaking ? "stop.circle.fill" : entry.icon,
            value: speaking ? "正在读" : nil,
            height: rowHeight,
            iconSize: iconSize,
            textSize: textSize,
            selected: activeEntry == entry,
            ink: ink,
            secondaryInk: inkSecondary
        ) {
            select(entry)
            activate(entry)
        }
        // 把这一行的位置报给拖动选行用
        .background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: RowFramePreference.self,
                    value: [entry: proxy.frame(in: .named(SidebarLayout.rows))]
                )
            }
        )
    }

    // MARK: 底部固定一排（液态玻璃）

    private var bottomBar: some View {
        // 侧边栏本身就是一整块系统玻璃：里面的按钮一律**实色中性底**，不再套第二层玻璃
        // （禁玻璃叠玻璃，底部这两处以前是 glassControl）
        HStack(spacing: 10) {
            circleButton("gearshape", label: "设置") {
                shell?.open(.settings)
            }

            searchPill

            circleButton("square.and.pencil", label: "记一笔") {
                shell?.open(.entry)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        // 离底部安全区 12
        .padding(.bottom, 12)
    }

    /// 侧边栏里的圆形实色底：墨色 7%–12% + 一圈细描边
    private var solidControlFill: Color {
        ink.opacity(scheme == .dark ? 0.12 : 0.07)
    }

    private var solidControlStroke: Color {
        ink.opacity(scheme == .dark ? 0.20 : 0.14)
    }

    /// 44 直径的圆钮（设置、记一笔）：和中间的搜索胶囊同一高度、同一基线
    private func circleButton(
        _ icon: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(Brand.color)
                .frame(width: 44, height: 44)
                .background(solidControlFill, in: Circle())
                .overlay(Circle().strokeBorder(solidControlStroke, lineWidth: 0.75))
                .contentShape(Circle())
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(label)
    }

    /// 底部搜索胶囊：点一下打开全局搜索页（一处搜账目、客户、待办、备忘、配送）。
    /// 侧边栏自己不再过滤条目——搜索只有一个入口、一份结果。
    private var searchPill: some View {
        Button {
            withAnimation(Motion.present(reduceMotion)) {
                shell?.openSearch()
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(inkSecondary)

                Text("搜索")
                    .font(.subheadline)
                    .foregroundStyle(inkSecondary)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            // 和左右两颗圆钮同高（44）、同一基线，全圆角
            .frame(height: 44)
            .background(solidControlFill, in: Capsule(style: .continuous))
            .overlay(Capsule(style: .continuous).strokeBorder(solidControlStroke, lineWidth: 0.75))
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("全局搜索")
        .accessibilityHint("一处搜账目、客户、待办、备忘、配送")
    }
}

// MARK: - 侧边栏的一行

/// 高 52、图标 24、文字 17、左距 20；选中行是左右各让 12 的浅灰胶囊（全圆角）
struct SidebarRowView: View {
    let title: String
    let icon: String
    var value: String? = nil
    var dot: Color? = nil
    var height: CGFloat = 52
    var iconSize: CGFloat = 24
    var textSize: CGFloat = 17
    var selected: Bool = false
    /// 行文字颜色：侧边栏自己给（浅色墨绿 / 深色白），不跟系统 `.primary`
    var ink: Color = .primary
    var secondaryInk: Color = Ink.secondary
    var action: (() -> Void)? = nil

    private var accessibilityText: String {
        guard let value, !value.isEmpty else { return title }
        return "\(title)，\(value)"
    }

    var body: some View {
        if let action {
            Button(action: action) {
                content
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel(accessibilityText)
            .accessibilityAddTraits(selected ? [.isSelected] : [])
        } else {
            content
                .accessibilityElement(children: .combine)
                .accessibilityLabel(accessibilityText)
        }
    }

    private var content: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .regular))
                // 侧边栏图标统一品牌绿（浅 #146B52 / 深 #2FBF71）：图标是点缀色，文字仍用墨色
                .foregroundStyle(Brand.color)
                .frame(width: iconSize, height: iconSize)
                // SF Symbols 会把 textformat.size 本地化成一串汉字，钉成拉丁字形才是那个符号图标
                .environment(\.locale, Locale(identifier: "en_US"))

            Text(title)
                .font(.system(size: textSize))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(0)

            Spacer(minLength: 8)

            if let dot {
                Circle()
                    .fill(dot)
                    .frame(width: 12, height: 12)
                    .accessibilityHidden(true)
            }

            if let value, !value.isEmpty {
                // 行尾值优先拿足宽度：宁可标题收缩，也不把「跟随系统」截成省略号
                Text(value)
                    .font(.system(size: textSize - 2))
                    .foregroundStyle(secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .layoutPriority(2)
            }
        }
        // 胶囊让 12，里面再让 8：文字和分组标题都落在左距 20 上
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .frame(minHeight: height)
        .contentShape(Capsule(style: .continuous))
        .padding(.horizontal, 12)
    }
}

// MARK: - 侧边栏点开的弹窗

struct SidebarSheetHost: View {
    let item: SidebarSheet

    var body: some View {
        switch item {
        case .guide:
            GuideView()
        case .memos:
            NavigationStack {
                MemoListView()
            }
        case .customers:
            NavigationStack {
                CustomersView()
            }
        case .deliveries:
            DeliveryListView()
        case .csv:
            ExportSheet()
        case .json:
            BackupPageView()
        case .entry:
            AddEntryView(draft: EntryDraft())
        case .settings:
            ProfileView()
        case .workbench:
            WorkbenchView(asPage: true)
        case .tools:
            ToolsHubView()
        case .reading:
            ReadingView()
        case .search:
            GlobalSearchView()
        }
    }
}

/// 侧边栏里「页」的那几项：整屏盖上来，自带页眉（App 自己的大标题 + 关闭），不套在弹窗里
struct SidebarPageHost: View {
    let item: SidebarSheet

    var body: some View {
        switch item {
        case .guide:
            GuideView(asPage: true)
        case .memos:
            MemoPageView()
        case .customers:
            NavigationStack {
                CustomersView(asPage: true)
            }
        case .deliveries:
            DeliveryListView(isSheet: false, asPage: true)
        case .csv:
            ExportSheet(asPage: true)
        case .json:
            BackupPageView()
        case .settings:
            ProfileView(asPage: true)
        case .workbench:
            WorkbenchView(asPage: true)
        case .tools:
            ToolsHubView(asPage: true)
        case .reading:
            ReadingView(asPage: true)
        case .search:
            GlobalSearchView(asPage: true)
        default:
            SidebarSheetHost(item: item)
        }
    }
}

/// 导出 CSV：文本预览，可以复制，也能存成真文件（和备份 JSON 一样，不再只能抸一段文字）
struct ExportSheet: View {
    /// 从侧边栏整屏打开时走页眉制
    var asPage: Bool = false

    @Query private var entries: [LedgerEntry]

    var body: some View {
        ExportPreviewView(
            asPage: asPage,
            title: "CSV 预览",
            text: Backup.csv(entries: entries),
            fileName: "\(Soda.filePrefix)-账目-\(Date.now.fileStamp).csv"
        )
    }
}
