import SwiftUI
import SwiftData

// MARK: - 底栏

/// 底部四格。「我的」不在底栏里，走左上角的侧边栏
enum AppTab: String, Hashable, CaseIterable, Identifiable {
    case today, todos, calendar, business
    var id: String { rawValue }

    /// 四个持久页面；新建是独立按钮而不是第五个 Tab。
    static let pages: [AppTab] = [.today, .todos, .calendar, .business]

    var title: String {
        switch self {
        case .today: "今天"
        case .todos: "待办"
        case .calendar: "日历"
        case .business: "经营"
        }
    }

    var icon: String {
        switch self {
        case .today: "sun.max"
        case .todos: "checkmark.circle"
        case .calendar: "calendar"
        case .business: "chart.bar"
        }
    }
}

// MARK: - 侧边栏能打开的东西

/// 侧边栏里只有原「我的」页的入口：没有今天/待办/日历/经营。
/// 另外两个：底部左侧设置按钮打开设置页，右侧铅笔打开「记一笔」。
/// 导出 CSV / 备份 JSON 两个入口本批已从侧边栏摸除，统一归到「设置 → 数据管理」。
enum SidebarSheet: String, Identifiable, Hashable {
    case customers, deliveries, entry, settings
    /// 工作台：一页便当格（经营大格 / 今日三件事 / 天气节日临期 / RSS / 快捷六格 / 番茄钟 / 车况）
    case workbench
    /// 小工具合集：一个入口、一页格子（计算器 / 找零 / 收款码 / 临期 / 天气 / 节日）
    case tools
    /// 阅读：RSS 订阅（今日 / 频道 / 文章 / 外观），只读不碰账本
    case reading
    /// 全局搜索：不在侧边栏的条目里，只从底部那颗搜索胶囊打开
    case search
    /// AI 中心（A-1）：从侧边栏「AI 中心」行打开的 AI 中心页。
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
    var memoFromSearch: Memo?
    // Consumed by the lazily mounted destination, even on a cold launch.
    var showTodayFromWidget = false
    var showTasksFromWidget = false
    // Only full-page content states (launch/trend detail) can hide the Paper dock.
    // The drawer never changes this value or the main page geometry.
    var hiddenTabBars: Set<AppTab> = [.today]
    var blockedTabBars: Set<AppTab> = []
    /// 是否已经「停靠」在打开状态（工具栏、无障碍用）
    var sidebarOpen = false
    /// 0…1 的实时拖拽进度：仅抽屉位移及遮罩使用。
    var progress: CGFloat = 0
    /// 侧边栏里点开的那个弹窗（客户簿/外卖配送/导出/备份/设置/记一笔）
    var sheet: SidebarSheet?
    /// 侧边栏里点开、但应该是「一页」而不是弹窗的那几项（设置）：整屏盖上来，自带页眉和关闭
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
        // 设置、客户簿、外卖配送、搜索：都是「页」不是弹窗。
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

// MARK: - 侧边栏的条目

/// 侧边栏能点开的几项。原来的「外观 / 强调色 / 字号」三行点了没反应，已经删掉：
/// 只留真的能打开的东西。
enum SidebarEntry: String, CaseIterable, Identifiable {
    /// 「常用」第一行：AI 中心（A-1，AI 中心页，与加号菜单「问 Soda 小苏打」同一目标页）
    case ai
    /// 工作台（一页便当格）
    case workbench
    /// 阅读
    case reading
    case customers, deliveries, tools
    /// 不是一页：点一下把今天晨报读出来（再点一下停）。放在小工具下面，行高和其他行一致
    case brief

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ai: "AI 中心"
        case .workbench: "工作台"
        case .reading: "RSS 新闻"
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
        case .reading: "newspaper"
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
        case .customers: .customers
        case .deliveries: .deliveries
        case .tools: .tools
        case .brief: nil
        }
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

// MARK: - Paper R3 overlay drawer (always ink, independent of page appearance)
struct SidebarView: View {
    var width: CGFloat
    var windowInsets: EdgeInsets
    var onClose: () -> Void

    init(width: CGFloat, windowInsets: EdgeInsets, onClose: @escaping () -> Void) {
        self.width = width
        self.windowInsets = windowInsets
        self.onClose = onClose
    }

    @Environment(AppShell.self) private var shell: AppShell?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.modelContext) private var context
    @State private var reader = VoiceReader.shared
    @State private var activeEntry: SidebarEntry?
    @State private var measuredInsets = SidebarSafeInsets.zero
    private static let briefID = "morning-brief"

    private var safeTop: CGFloat { windowInsets.top > 0 ? windowInsets.top : measuredInsets.top }
    private var safeBottom: CGFloat { windowInsets.bottom > 0 ? windowInsets.bottom : measuredInsets.bottom }
    private var accent: Color { Brand.tint(for: .dark) }
    private var onAccent: Color { Brand.foreground(for: .dark) }
    private var panelShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0,
                               bottomTrailingRadius: 30, topTrailingRadius: 30,
                               style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !typeSize.isAccessibilitySize { header }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if typeSize.isAccessibilitySize { header }
                    searchField
                    group("常用", [.ai, .workbench])
                    group("店务", [.customers, .deliveries])
                    group("更多", [.reading, .tools, .brief])
                    if typeSize.isAccessibilitySize { footer }
                }
                .padding(.bottom, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            if !typeSize.isAccessibilitySize { footer }
        }
        .padding(.top, safeTop + 8)
        .padding(.leading, 18 + windowInsets.leading)
        .padding(.trailing, 20)
        .padding(.bottom, safeBottom + 8)
        .frame(width: width, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
         .background {
            Color.clear
                .paperFloat(panelShape, solid: Paper.ink(for: scheme), tint: Color.black.opacity(0.68))
                .studioZone(.sidebar)
                .background { StudioBackdrop() }
                .overlay { panelShape.fill(Color.black.opacity(0.24)) }
        }
        .clipShape(panelShape)
        .background { SidebarSafeAreaProbe { measuredInsets = $0 } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("侧边栏菜单")
        .onAppear {
            syncActiveEntry()
            if shell?.sidebarOpen == true { Perf.mark(.sidebar); Perf.sidebarContentShown() }
        }
        .onChange(of: shell?.lastOpened) { _, _ in syncActiveEntry() }
        .onChange(of: shell?.sidebarOpen) { _, open in
            if open == true { Perf.mark(.sidebar); Perf.sidebarContentShown(); syncActiveEntry() }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(onAccent)
                .frame(width: 40, height: 40)
                .background(accent, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(Soda.name)
                    .font(PaperType.headline)
                    .foregroundStyle(Paper.onInk)
                    .accessibilityAddTraits(.isHeader)
                Text("小店经营助手")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Paper.onInkSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Paper.onInk)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.10), in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭侧边栏")
        }
    }

    private var searchField: some View {
        menuRow("搜索", icon: "magnifyingglass", selected: false) {
            reader.stop()
            shell?.openSearch()
        }
        .accessibilityHint("搜索账目、客户、待办、备忘、配送")
    }

    private func group(_ title: String, _ entries: [SidebarEntry]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(PaperType.section)
                .tracking(0.6)
                .foregroundStyle(Paper.onInkSoft)
                .padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(entries) { entry in
                let speaking = entry == .brief && reader.isSpeaking(id: Self.briefID)
                menuRow(speaking ? "停止播报" : entry.title,
                        icon: speaking ? "stop.circle.fill" : entry.icon,
                        selected: activeEntry == entry || speaking) {
                    activate(entry)
                }
            }
        }
    }

    private func menuRow(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 22)
                    .accessibilityHidden(true)
                Text(title)
                    .font(PaperType.action)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? onAccent : Paper.onInk.opacity(0.90))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 48)
            .background(selected ? accent : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.pressScale)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var footer: some View {
        VStack(spacing: 12) {
            menuRow("设置", icon: "gearshape", selected: shell?.lastOpened == .settings) {
                reader.stop()
                shell?.open(.settings)
            }
            Button {
                Haptics.tap()
                reader.stop()
                shell?.open(.entry)
            } label: {
                Label("记一笔", systemImage: "square.and.pencil")
                    .font(PaperType.action)
                    .foregroundStyle(onAccent)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(accent, in: RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: Radius.base))
            }
            .buttonStyle(.pressScale)

            Label("数据保存在这台手机", systemImage: "lock.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Paper.onInkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func syncActiveEntry() {
        let sheet = shell?.sheet ?? shell?.lastOpened
        activeEntry = sheet.flatMap { sheet in
            SidebarEntry.allCases.first { $0.sheet == sheet }
        }
    }

    /// 点一行：有页就开页（恢复成以前的左右滑动条），没页就是「晨报播报」那一行
    private func activate(_ entry: SidebarEntry) {
        if let sheet = entry.sheet {
            // 切页面就停播（和切 tab、来电一个待遇），别让上一页的声音跟过去
            reader.stop()
            // 减弱动效时 progress 直接归零，不让面板横向滑回去
            shell?.open(sheet)
        } else {
            toggleBrief()
        }
    }

    /// 晨报播报：点一下读，再点就是停（大豆包失败会自己回退系统语音，错误在设置里）
    private func toggleBrief() {
        Haptics.tap()
        if reader.isSpeaking(id: Self.briefID) {
            reader.stop()
            return
        }
        do {
            let entries = try context.fetch(FetchDescriptor<LedgerEntry>(sortBy: [SortDescriptor(\LedgerEntry.date, order: .reverse)]))
            let todos = try context.fetch(FetchDescriptor<TodoItem>())
            reader.toggle(MorningSpeech.text(entries: entries, todos: todos, car: CarStore.shared.snapshot), id: Self.briefID)
        } catch {
            AlertPresenter.present(title: "暂时无法播报", message: "读取晨报失败，请稍后重试。\n\(error.localizedDescription)")
        }
    }

}

// MARK: - 侧边栏点开的弹窗

struct SidebarSheetHost: View {
    let item: SidebarSheet

    var body: some View {
        switch item {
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
            // A-1：侧边栏「AI 中心」→ AI 中心（与加号菜单「问 Soda 小苏打」同一页：AIView 日常助手）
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
