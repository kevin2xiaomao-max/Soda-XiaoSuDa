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
/// 另外两个：底部左侧设置按钮打开设置页，右侧铅笔打开「记一笔」。
/// 导出 CSV / 备份 JSON 两个入口本批已从侧边栏摸除，统一归到「设置 → 数据管理」。
enum SidebarSheet: String, Identifiable, Hashable {
    case guide, memos, customers, deliveries, entry, settings
    /// 工作台：一页便当格（经营大格 / 今日三件事 / 天气节日临期 / RSS / 快捷六格 / 番茄钟 / 车况）
    case workbench
    /// 小工具合集：一个入口、一页格子（计算器 / 找零 / 收款码 / 临期 / 天气 / 节日）
    case tools
    /// 阅读：RSS 订阅（今日 / 频道 / 文章 / 外观），只读不碰账本
    case reading
    /// 全局搜索：不在侧边栏的条目里，只从底部那颗搜索胶囊打开
    case search
    /// AI 助手（A-1）：从侧边栏「AI 助手」行打开的 AI 中心页。
    /// 和底栏「＋」→「问 Soda 小苏打」是同一个目标页（`AIView(mode: .assistant, seed: nil)`），
    /// 只是从侧边栏进来时按侧边栏的页（整屏盖上来）呈现。
    case ai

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
    /// 侧边栏里点开、但应该是「一页」而不是弹窗的那几项（备忘、设置）：整屏盖上来，自带页眉和关闭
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
        // 备忘、设置、客户簿、外卖配送、功能介绍、搜索：都是「页」不是弹窗。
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

    /// P3-3：切到底栏四页时清掉侧栏高亮（含工作台→经营明细这类改 tab 的跳转）。
    /// 只复用 `lastOpened` 这一个状态源与它的持久化键，不新增第二个高亮状态。
    func clearRecentSidebarEntry() {
        guard lastOpened != nil else { return }
        lastOpened = nil
        UserDefaults.standard.removeObject(forKey: Self.lastOpenedKey)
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
            withAnimation(Motion.sidebar(reduceMotion)) {
                shell?.openSidebar()
            }
        } label: {
            HeaderActionIcon(icon: "sidebar.left")
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("打开侧边栏")
        .accessibilityHint("阅读、功能介绍、备忘、客户簿、外卖配送、小工具")
    }
}

// MARK: - 侧边栏的配色（2-C1 最终皮肤）

/// 侧边栏面子全部走 T0/T1 主题令牌：
/// - 页底由 `PageBackgroundFill` 铺（浅 #FFFFFF / 深 #0B0F0E）；
/// - 文字、次级文字、分隔线、选中行描边全部取 `ThemePalette`；
/// - 品牌绿只留在选中行与「记一笔」主操作这类点缀上，不再写旧墨绿 / 暖灰十六进制。
private enum SidebarPalette {
    static func palette(_ scheme: ColorScheme) -> ThemePalette { .of(scheme) }

    /// 主文字：浅 #0F1412 / 深 #F3F6F4
    static func ink(_ scheme: ColorScheme) -> Color { palette(scheme).textPrimary }

    /// 次级文字（分组标题、行尾值、搜索胶囊）：浅 #59615C / 深 #A7B0AB
    static func secondaryInk(_ scheme: ColorScheme) -> Color { palette(scheme).textSecondary }

    /// 分隔线
    static func line(_ scheme: ColorScheme) -> Color { palette(scheme).separator }
}

// MARK: - 侧边栏的条目

/// 导出 CSV / 备份 JSON 摸掉之后只剩「常用」一组（导出与备份统一在设置里）。
enum SidebarGroup: String, CaseIterable, Identifiable {
    case common = "常用"

    var id: String { rawValue }
}

/// 侧边栏能点开的几项。原来的「外观 / 强调色 / 字号」三行点了没反应，已经删掉：
/// 只留真的能打开的东西。
enum SidebarEntry: String, CaseIterable, Identifiable {
    /// 「常用」第一行：AI 助手（A-1，AI 中心页，与加号菜单「问 Soda 小苏打」同一目标页）
    case ai
    /// 工作台（一页便当格）
    case workbench
    /// 阅读
    case reading
    case guide, memos, customers, deliveries, tools
    /// 不是一页：点一下把今天晨报读出来（再点一下停）。放在小工具下面，行高和其他行一致
    case brief

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ai: "AI 助手"
        case .workbench: "工作台"
        case .reading: "阅读"
        case .guide: "功能介绍"
        case .memos: "备忘"
        case .customers: "客户簿"
        case .deliveries: "外卖配送"
        case .tools: "小工具"
        case .brief: "晨报播报"
        }
    }

    var icon: String {
        switch self {
        case .ai: "sparkles"
        case .workbench: "rectangle.3.group"
        case .reading: "book"
        case .guide: "book.closed"
        case .memos: "note.text"
        case .customers: "person.2"
        case .deliveries: "bicycle"
        case .tools: "square.grid.2x2"
        case .brief: "speaker.wave.2.fill"
        }
    }

    /// 晨报播报没有对应的页：它的动作在 SidebarView 里（读还是停），所以这里是 nil
    var sheet: SidebarSheet? {
        switch self {
        case .ai: .ai
        case .workbench: .workbench
        case .reading: .reading
        case .guide: .guide
        case .memos: .memos
        case .customers: .customers
        case .deliveries: .deliveries
        case .tools: .tools
        case .brief: nil
        }
    }

    var group: SidebarGroup {
        switch self {
        case .ai, .workbench, .reading, .guide, .memos, .customers, .deliveries, .tools, .brief: .common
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

// MARK: - 安全区探针（灵动岛 / 状态栏 / 底部小白条）

/// 面板量到的真实安全区（上 / 下）。
struct SidebarSafeInsets: Equatable {
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    static let zero = SidebarSafeInsets()
}

/// 量出面板自己的 UIKit `safeAreaInsets`（上 / 下），专给侧栏标题和底排让位用。
///
/// **根因（本轮对齐修复）**：根层 ZStack 里有 `ignoresSafeArea` 的背景（页底、浮卡），
/// 整层被撑成整窗高，再被系统在安全区里垂直居中——面板顶边不在屏幕顶也不在安全区下
/// （实测 375×812：面板顶 15.33pt，窗口顶 0、顶部安全区 61pt、底部 30.33pt）。
/// 于是标题靠旧探针补了顶，但底排仍按「站在安全区里」加 18pt，整排落到屏幕下缘外被裁掉，
/// 上下也不对称。
/// 现在由 ContentView 把整个侧栏层整窗对齐（0…W × 0…H，和浮卡同一套整窗坐标），
/// 面板四边就是窗口四边；UIKit 按面板在窗口里的真实位置给 `safeAreaInsets`：
/// 面板压进状态栏 / 小白条多少就报多少（本机 top 61 / bottom 30.33）。
/// 标题让位 6 + top、底排让位 18 + bottom：机型、灵动岛、竖屏横屏分屏全部由系统给，不写死。
private struct SidebarSafeAreaProbe: UIViewRepresentable {
    var onChange: (SidebarSafeInsets) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.onChange = onChange
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.onChange = onChange
        uiView.report()
    }

    final class ProbeView: UIView {
        var onChange: ((SidebarSafeInsets) -> Void)?
        private var last: SidebarSafeInsets?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            report()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            report()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        /// 面板自己的安全区（整窗对齐后 = 窗口安全区）
        func report() {
            let insets = SidebarSafeInsets(
                top: max(safeAreaInsets.top, 0),
                bottom: max(safeAreaInsets.bottom, 0)
            )
            guard last != insets else { return }
            last = insets
            let callback = onChange
            DispatchQueue.main.async { callback?(insets) }
        }
    }
}

// MARK: - 侧边栏

/// 2-C1 最终皮肤：页底走令牌（浅 #FFFFFF / 深 #0B0F0E），无卡片容器。
/// 行高 52、图标 24×24、正文 `.body`（动态字体）；分组标题 `.footnote` 次级色。
/// 选中行是左右各让 12 的**实色标签**（`.listRow` 永远实色，不套玻璃）+ 品牌绿点缀；
/// 玻璃只给底部设置/搜索/记一笔胶囊与顶栏关闭圆钮（浮动胶囊，同屏 4 个）。
struct SidebarView: View {
    let onClose: () -> Void
    /// 面板宽度：默认还是原来的 300；第二批浮层侧边栏按屏幕宽度传进来（窄屏 228）
    var width: CGFloat = 300
    /// 整窗真实安全区（ContentView 启动时从窗口量好传进来；首帧就让位，不会先画到状态栏里再跳）
    var windowInsets = EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)

    init(
        width: CGFloat = 300,
        windowInsets: EdgeInsets = EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0),
        onClose: @escaping () -> Void
    ) {
        self.width = width
        self.windowInsets = windowInsets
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
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 20
    /// 面板自己实测的安全区（`SidebarSafeAreaProbe`，只作兑底）
    @State private var measuredInsets = SidebarSafeInsets.zero
    /// 真实安全区以窗口量好的 `windowInsets` 为准（和浮卡上下留边同一个数，两者才能对齐）；
    /// 没拿到之前先用面板自己实测的值
    private var safeTop: CGFloat { windowInsets.top > 0 ? windowInsets.top : measuredInsets.top }
    private var safeBottom: CGFloat { windowInsets.bottom > 0 ? windowInsets.bottom : measuredInsets.bottom }

    /// 面板上的字色：全部取主题令牌（浅色深墨字 / 深色白字），不再写旧墨绿
    private var ink: Color { SidebarPalette.ink(scheme) }
    private var inkSecondary: Color { SidebarPalette.secondaryInk(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(visibleGroups.enumerated()), id: \.element.0) { index, pair in
                        if index > 0 {
                            Rectangle()
                                .fill(SidebarPalette.line(scheme))
                                .frame(height: 0.5)
                                .padding(.horizontal, 24)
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
        // 安全区探针：量面板自己的上 / 下安全区（整窗对齐后 = 窗口安全区），不给任何控件。
        .background { SidebarSafeAreaProbe { measuredInsets = $0 } }
        // 开合手势统一在 ContentView 层处理（要跟手，就得跟内容区一起算进度），
        // 这里不再自己吞横向拖动
        // 留住里面的每一行、每个按钮给 VoiceOver，只声明成模态层
        .accessibilityElement(children: .contain)
        // 2-C0：不再声明 `.isModal`——侧栏沉到浮卡下面后，关闭层（点浮卡收起）是同级元素，
        // isModal 会把 VoiceOver 挡在侧栏里、读不到那颗关闭钮；浮卡打开态已 accessibilityHidden。
        .accessibilityLabel("侧边栏菜单")
        .onAppear {
            // T8：侧边栏第一次被建出来（它带两条 @Query，只在开合时挂）
            Perf.mark(.sidebar)
            // Batch 2：侧边栏内容第一次真的出现在屏上
            Perf.sidebarContentShown()
            syncActiveEntry()
        }
        // P3-3：高亮只跟 `lastOpened` 这一个来源同步；设置 / 记一笔（不对应菜单行）
        // 映射结果为空时清空胶囊，不再把上一行留在内存里造成「假高亮」。
        .onChange(of: shell?.lastOpened) { _, _ in syncActiveEntry() }
    }

    /// 面板底：T1 唯一的令牌页底（浅 #FFFFFF / 深 #0B0F0E），深浅跟随。
    /// 2-C1：面板本身不套玻璃（列表去玻璃原则），材质只给浮动胶囊 / 重点表面；
    /// 浮卡浮在上面靠柔和阴影分层。
    /// 面板现在整窗对齐（自己就是 0…W × 0…H），背景只填自己的 bounds 就盖满状态栏 / 小白条；
    /// 不再 `.ignoresSafeArea()`（那会把侧栏的尺寸向上多报一段安全区，反过来把根层撑高）。
    private var panelBackground: some View {
        PageBackgroundFill()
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

    /// 最近打开过的那一项跟着 App 状态走，侧边栏一滑出来胶囊就在对的路上。
    /// 找不到对应行（设置 / 记一笔）时明确置空，保持「当前侧栏最近项」的真实含义。
    private func syncActiveEntry() {
        let sheet = shell?.sheet ?? shell?.lastOpened
        activeEntry = sheet.flatMap { sheet in
            SidebarEntry.allCases.first { $0.sheet == sheet }
        }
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
            withAnimation(Motion.sidebar(reduceMotion)) {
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

    /// 在行上上下拖：胶囊跟着手指逐行移动（只高亮）。松手**不激活**——
    /// 只有点按（行 Button）才激活，避免拖动选行时误触跳页。
    private var selectionDrag: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .named(SidebarLayout.rows))
            .onChanged { value in
                guard allowsDragSelect, let target = entry(at: value.location.y) else { return }
                draggingRows = true
                select(target, animated: false)
            }
            .onEnded { _ in
                draggingRows = false
            }
    }

    private var activeFrame: CGRect? {
        guard let activeEntry else { return nil }
        return rowFrames[activeEntry]
    }

    /// 全侧边栏只有这一颗选中标签：位置、宽度跟着选中行走，**高度固定为行高**。
    /// 菜单行不套玻璃——这里用 `.listRow` 角色强制实色（液态/毛玻璃/降低透明度下都落 solid），
    /// 再叠一层很淡的品牌绿同色 tint + 左侧品牌绿短竖条做点缀。
    /// 拖动中不插值，所以它不会拉长、不会变形、也不会从分组标题上滑过去
    @ViewBuilder
    private var pillLayer: some View {
        if let frame = activeFrame {
            ZStack(alignment: .leading) {
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .themeSurface(
                        Capsule(style: .continuous),
                        role: .listRow,
                        tint: Brand.color.opacity(scheme == .dark ? 0.14 : 0.07)
                    )

                Capsule(style: .continuous)
                    .fill(Brand.color)
                    .frame(width: 3, height: max(14, rowHeight * 0.36))
                    .padding(.leading, 5)
            }
            // 行自己左右让 12，标签也跟着让 12；高度锁死 52（大字号时按行高缩放）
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
                .font(.title2.weight(.bold))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            // 关了也不会迷路：右上角一颗浮动圆钮（走统一材质入口，随三材质 / 降透明度切换）
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(ink)
                    .frame(width: Radius.control, height: Radius.control)
                    .themeSurface(Circle(), role: .floatingCapsule)
                    .contentShape(Circle())
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("收起侧边栏")
        }
        .padding(.leading, 24)
        // 右缘让到 30：面板宽 78%，浮卡左缘在 width − 10（282.5），
        // 关钮右缘 262.5 与浮卡左缘留出 20pt 空隙（连阴影），不再压到主卡上
        .padding(.trailing, 30)
        // 6 + 真实顶部安全区：标题行和关闭钮都落在状态栏 / 灵动岛之下；
        // 浮卡上边用同一个数（`cardTopInset`），两者对齐
        .padding(.top, 6 + safeTop)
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
                .font(.footnote.weight(.semibold))
                .tracking(0.4)
                .foregroundStyle(inkSecondary)
                // 和行内图标左缘对齐（行内 capsule 12 + 内让 12 = 24）
                .padding(.leading, 24)
                .padding(.bottom, 6)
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

    // MARK: 底部固定一排（浮动胶囊：玻璃只给这一排 + 顶栏关闭圆钮）

    private var bottomBar: some View {
        // 2-C1：菜单行保持实色，玻璃只给底部这三颗浮动胶囊。
        // 三颗都走 `.themeSurface(role: .floatingCapsule)`：液态→液态、毛玻璃→磨砂、
        // 纯白实色→实色，Reduce Transparency 自动落实色。
        HStack(spacing: 10) {
            circleButton("gearshape", label: "设置") {
                withAnimation(Motion.sidebar(reduceMotion)) { shell?.open(.settings) }
            }

            searchPill

            circleButton("square.and.pencil", label: "记一笔", primary: true) {
                withAnimation(Motion.sidebar(reduceMotion)) { shell?.open(.entry) }
            }
        }
        .padding(.leading, 16)
        // 右缘同样让到 30：三颗胶囊右缘 262.5 与标题行关钮对齐，距浮卡左缘 20pt，完整露在侧栏里
        .padding(.trailing, 30)
        .padding(.top, 10)
        // 离底部安全区 18pt；浮卡下边用同一个数（`cardBottomInset`），底排底与浮卡底对齐
        .padding(.bottom, 18 + safeBottom)
    }

    /// 44 直径的圆钮（设置、记一笔）：和中间的搜索胶囊同一高度、同一基线。
    /// 只有「记一笔」是主操作：品牌绿图标 + 很淡的品牌绿玻璃染色；设置保持中性墨色。
    private func circleButton(
        _ icon: String,
        label: String,
        primary: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.weight(.medium))
                .foregroundStyle(primary ? Brand.color : ink)
                .frame(width: 44, height: 44)
                .themeSurface(
                    Circle(),
                    role: .floatingCapsule,
                    tint: primary ? Brand.color.opacity(scheme == .dark ? 0.22 : 0.12) : nil,
                    interactive: true
                )
                .contentShape(Circle())
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(label)
    }

    /// 底部搜索胶囊：点一下打开全局搜索页（一处搜账目、客户、待办、备忘、配送）。
    /// 侧边栏自己不再过滤条目——搜索只有一个入口、一份结果。
    private var searchPill: some View {
        Button {
            withAnimation(Motion.sidebar(reduceMotion)) {
                shell?.openSearch()
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(inkSecondary)

                Text("搜索")
                    .font(.subheadline)
                    .lineLimit(1)
                    .foregroundStyle(inkSecondary)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            // 和左右两颗圆钮同高（44）、同一基线，全圆角
            .frame(height: 44)
            .themeSurface(
                Capsule(style: .continuous),
                role: .floatingCapsule,
                interactive: true
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("全局搜索")
        .accessibilityHint("一处搜账目、客户、待办、备忘、配送")
    }
}

// MARK: - 侧边栏的一行

/// 高 52、图标 24×24、正文 `.body`（动态字体）；选中行是左右各让 12 的实色标签（全圆角）。
/// 图标选中时用品牌绿点缀，未选中退到次级墨色；文字始终主文字色。
struct SidebarRowView: View {
    let title: String
    let icon: String
    var value: String? = nil
    var dot: Color? = nil
    var height: CGFloat = 52
    var iconSize: CGFloat = 20
    var selected: Bool = false
    /// 行文字颜色：侧边栏自己给（主题令牌），不跟系统 `.primary`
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
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: selected ? .semibold : .regular))
                // 品牌绿只给选中行点缀；未选中图标退到次级墨色
                .foregroundStyle(selected ? Brand.color : secondaryInk)
                .frame(width: iconSize + 4, height: iconSize + 4)
                // SF Symbols 会把 textformat.size 本地化成一串汉字，钉成拉丁字形才是那个符号图标
                .environment(\.locale, Locale(identifier: "en_US"))

            Text(title)
                .font(.body.weight(selected ? .semibold : .regular))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .layoutPriority(0)

            Spacer(minLength: 8)

            if let dot {
                Circle()
                    .fill(dot)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
            }

            if let value, !value.isEmpty {
                // 行尾值优先拿足宽度：宁可标题收缩，也不把「跟随系统」截成省略号
                Text(value)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .layoutPriority(2)
            }
        }
        // 胶囊让 12，里面再让 12：行内图标左缘与分组标题都落在左距 24 上
        .padding(.leading, 12)
        .padding(.trailing, 12)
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
        case .ai:
            // 与底栏「＋」→「问 Soda 小苏打」同一个目标页、同一个参数；不改 AIView 内部
            AIView(mode: .assistant, seed: nil)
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
        case .ai:
            // A-1：侧边栏「AI 助手」→ AI 中心（与加号菜单「问 Soda 小苏打」同一页：AIView 日常助手）
            AIView(mode: .assistant, seed: nil)
        default:
            SidebarSheetHost(item: item)
        }
    }
}

/// 导出 CSV：文本预览，可以复制，也能存成真文件（和备份 JSON 一样，不再只能抸一段文字）
struct ExportSheet: View {
    /// 从设置 → 数据管理整屏打开时走页眉制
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
