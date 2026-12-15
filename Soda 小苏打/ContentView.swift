import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    /// 账本降级时那条提示（`LaunchGate` 把 `StoreBootstrap.note` 传进来）
    let storeNote: String?

    /// 看过的版本号。规则：新增功能就把 `Soda.version` 递增，这一版**第一次开启**时弹一次
    /// 「版本更新内容」（就是墨绿那一整屏介绍页），看完 / 关掉都记下这个版本号，之后不再弹。
    /// 平时冷启动只有开屏的图标 + 名字 + slogan，不弹任何 sheet。
    @AppStorage("seenVersion") private var seenVersion = ""
    @State private var showIntro = false
    /// 冷启动满 3 秒之后才允许弹「版本更新」（`scheduleWhatsNew` 里点亮）
    @State private var whatsNewArmed = false
    /// 账本降级那条提示关掉没有（`StoreBootstrap.note` 有值时首页顶上有一条）
    @State private var storeNoticeDismissed = false
    /// 整屏的侧边栏页（阅读 / 小工具 / 客户簿…）盖上来时**不拆首页**：
    /// 早期版本为了省内存把整个 TabView 拆掉，结果四页一起重建——
    /// 收回来时选中日期、滚动位置、入场动画全变了个样，看着像「回到了另一个首页」。
    /// 现在首页一直在树上（整屏页自己会挡住它），只把侧边栏收干净再让它出场。

    /// 版本更新那一条异步等待（可取消：看过了、或视图被收掉就停）
    @State private var introTask: Task<Void, Never>?
    /// 子页局部弹层的统一登记（NAV-02）：任何子页 sheet / cover 开着都算「根上有弹层」
    @State private var modalGate = PresentationGate.shared
    /// 弹层收干净后的一次性落定等待（不是轮询：再被挡 / 离前台就取消）
    @State private var introSettle: Task<Void, Never>?

    /// 晚到的那一块（晨报 / 漏月 / 节日）建没建：冷启动 3 秒之后才建。
    /// 建之前这里**一笔账都不查**——首帧只有今天页自己那几条查询。
    @State private var briefArmed = false

    @State private var shell = AppShell()
    /// 记一笔存下之后的那段回执（模糊 + 胶囊 + 小卡飞进底栏「经营」）
    @State private var celebration = EntryCelebration.shared
    /// 灵动岛提示条点下来要去的地方（改那一笔 / 去待办页）
    @State private var islandRouter = IslandRouter.shared

    @State private var showingCreate = false
    @State private var mountedTabs: Set<AppTab> = [.today]
    @State private var pendingCreate: CreateAction?
    @State private var createDraft: EntryDraft?
    @State private var createTodo = false
    @State private var createDelivery = false
    @State private var showingDeliveries = false
    @State private var createAI = false

    /// 跟手拖动：横向为主时才接管，保证不和列表纵滚、待办左滑删除抢
    @State private var sidebarDragging = false
    /// 这次拖动是「开」还是「关」：左缘右滑开、卡片左滑关，结算方向不同
    private enum SidebarDragKind { case open, close }
    @State private var sidebarDragKind: SidebarDragKind?
    /// 这次拖动已经走了多少（减弱动效时不插值，松手要按它决定吸附方向）
    @State private var sidebarDragX: CGFloat = 0
    /// 上一次 onChanged 算出的落点（甩动速度）：松手和「手势被打断」都拿它吸附
    @State private var sidebarProjection: CGFloat = 0
    /// 手势还活着吗：被滚动视图/来电打断时它会自动回到 false，用来补吸附
    @GestureState private var sidebarGestureLive = false

    /// 侧边栏菜单建没建：**关着的时候不建**。SidebarView 里有两条 @Query（全部账 + 全部待办）、
    /// 一整块玻璃和一堆几何测量，冷启动第一帧把它一起建出来就是白占一份内存。
    /// 只在 reveal > 0 或正在拖的时候建；关到底之后再留 0.4 秒才拆（卡滑回去那一段还得看得见菜单）。
    @State private var sidebarMounted = false
    /// 拆菜单的等待链（重新打开就取消）
    @State private var sidebarUnmount: Task<Void, Never>?

    /// 底栏「＋」的字号：跟正文一起随 Dynamic Type / 粗体放大（默认 21 ≈ 其余四格符号的视觉大小）。
    /// 以前写死 18pt 的 SymbolConfiguration，既不跟字号、看着也比旁边四格小一圈。
    /// 封顶 26pt：无障碍大字号下 `@ScaledMetric` 会把 21 涨到 ~40pt，比旁边的系统四格（它们自己不放大）
    /// 大一圈，撑满了 62pt 圆座。26 是圆座里还能看清留白的上限。
    @ScaledMetric(relativeTo: .body) private var plusGlyph: CGFloat = 21
    private var plusPointSize: CGFloat { min(plusGlyph, 26) }

    /// 整屏尺寸（含安全区）。第二批的浮层卡片：缩放、右移、菜单露出的宽度都按它算
    @State private var shellSize: CGSize = .zero

    /// 真实窗口安全区与窗口尺寸（由 UIKit 读取）：侧栏面板按整窗大小摆放、标题 / 底排按安全区让位。
    @State private var windowMetrics = WindowMetrics()
    /// 根层 ZStack 在窗口里的原点：它被安全区居中（本机 y 15.33），侧栏层按它反向校准。
    @State private var rootOrigin: CGPoint = .zero

    /// 第二批 Muse 几何常量（全 App 唯一数值来源，`MuseCardSurface` 也读这几项）：
    /// 侧栏占屏宽 78%、矩形重叠 10pt。
    /// 卡片终点缩放不再写死 0.92：由真实窗口高度和侧栏上下让位算出来（`cardEndScale`），
    /// 这样浮卡上 / 下边恰好和侧栏标题行顶 / 底排底对齐。
    private static let sidebarWidthRatio: CGFloat = 0.78
    private static let sidebarOverlap: CGFloat = 10
    /// 侧栏内容上让位：标题行距顶部安全区 6pt（`SidebarView.header` 同一个数）
    private static let sidebarHeaderGap: CGFloat = 6
    /// 标题字形顶相对标题行框顶的下沉量（真机截图实测，375×812 @3x）：
    /// 标题在 44pt 行高里垂直居中，行框顶在 67pt、可见字形顶在 80.67pt，差 13.67pt。
    /// 浮卡上边要和**看得见的标题顶**齐平，必须把这段算进上留边；
    /// 只对齐行框顶会让浮卡比标题高出一截（P5-1 真机反馈）。
    private static let sidebarTitleGlyphOffset: CGFloat = 13.67
    /// 侧栏内容下让位：底排距底部安全区 18pt（`SidebarView.bottomBar` 同一个数）
    private static let sidebarFooterGap: CGFloat = 18

    /// 真实窗口宽 / 高（UIKit 读的 `UIWindow.bounds`；未读到前用容器值 / 375×812 兑底）
    private var windowWidth: CGFloat {
        if windowMetrics.width > 0 { return windowMetrics.width }
        return shellSize.width > 0 ? shellSize.width : 375
    }
    private var windowHeight: CGFloat {
        if windowMetrics.height > 0 { return windowMetrics.height }
        return shellSize.height > 0 ? shellSize.height : 812
    }
    /// 浮卡终点上留边 = 侧栏标题字形顶（6 + 顶部安全区 + 字形下沉量）
    private var cardTopInset: CGFloat {
        Self.sidebarHeaderGap + Self.sidebarTitleGlyphOffset
            + (windowMetrics.top > 0 ? windowMetrics.top : 61)
    }
    /// 浮卡终点下留边 = 侧栏底排底（18 + 底部安全区）
    private var cardBottomInset: CGFloat {
        Self.sidebarFooterGap + (windowMetrics.bottom > 0 ? windowMetrics.bottom : 30)
    }
    /// 浮卡终点高度 / 窗口高：让上下边和侧栏对齐（375×812：80.67 / 48.33 → 0.841）
    private var cardEndScale: CGFloat {
        let h = windowHeight
        let usable = h - cardTopInset - cardBottomInset
        return min(max(usable / h, 0.5), 1)
    }
    /// 浮卡终点的垂直中心相对屏幕中心的偏移（把「缩放后的中心」搬到上下留边的中点）
    private var cardEndOffsetY: CGFloat {
        (cardTopInset + (windowHeight - cardBottomInset)) / 2 - windowHeight / 2
    }

    /// 侧边栏面板宽度：按真实窗口宽度取 78%（375 → 292.5）。
    private var sidebarWidth: CGFloat {
        windowWidth * Self.sidebarWidthRatio
    }
    /// 只有从屏幕最左这一小条起手才算「边缘滑出」：
    /// 周条、趋势图这些横滑区域就算贴着左边，手也不是从边缘起手的，不会误触
    private let edgeBand: CGFloat = 26

    var body: some View {
        ZStack {
            // T1：最底下一层就是全 App 统一的令牌页底（浅 #FFFFFF / 深 #0B0F0E）。
            // 所有页面自己都会铺满整屏，这一层是给安全区外那几帧的兜底。
            PageBackgroundFill()
                .ignoresSafeArea()
                .allowsHitTesting(false)

            // 第二批 Muse：侧栏打开时露出来的那块底 = 同一条令牌页底，
            // 深浅跟随；不是玻璃、不加模糊、不铺大渐变。浮卡、侧栏都浮在它上面，靠阴影分层。
            PageBackgroundFill()
                .ignoresSafeArea()
                .opacity(Double(min(max(reveal, 0), 1)))
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            // 2-C0 层级翻转：侧边栏沉底、固定位置（不再 offset 滑入）
            sidebarStage

            // 首页：系统 TabView（整页跟 reveal 缩成浮卡，底栏与卡片同缩同移）
            homeCard

            // 关闭层：只盖浮卡右侧露出的条带（x ≥ 卡片左缘 L），不盖菜单
            cardDismissStrip

            if celebration.stage != .idle {
                EntryCelebrationOverlay(celebration: celebration)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .zIndex(3)
                    .transition(.opacity)
            }

            // 晚到的那一块：晨报重排、漏月补齐、节日对账（自带两条 @Query）
            if briefArmed {
                BriefSyncView()
            }

            // 灵动岛提示条：拉在页眉之上、盖住侧边栏和回执，但不拦下面的手势（胶囊自己才可点）
            IslandToastOverlay()
                .zIndex(4)
        }
        .environment(shell)
        // 整屏尺寸（含安全区）：浮层卡片的缩放/位移、菜单露出的宽度都看它
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { shellSize = proxy.size }
                    .onChange(of: proxy.size) { _, size in shellSize = size }
            }
            .ignoresSafeArea()
        }
        // 根层实际原点（整窗高在安全区里居中后的偏移）：侧栏层按它校准到窗口 0…H
        .background {
            GeometryReader { proxy in
                let origin = proxy.frame(in: .global).origin
                Color.clear
                    .onAppear { if rootOrigin != origin { rootOrigin = origin } }
                    .onChange(of: origin) { _, new in if rootOrigin != new { rootOrigin = new } }
            }
            .allowsHitTesting(false)
        }
        // 真实窗口安全区 / 窗口尺寸：启动就读好，侧栏打开第一帧就能正确让位
        .background {
            WindowSafeAreaProbe { metrics in windowMetrics = metrics }
                .allowsHitTesting(false)
        }
        // 侧边栏点开的东西都从根上弹：侧边栏收起也不打断
        .sheet(item: $shell.sheet) { item in
            SidebarSheetHost(item: item)
        }
        // 备忘是独立一页（整屏、自带关闭），不套在弹窗里
        .fullScreenCover(item: $shell.page) { item in
            SidebarPageHost(item: item)
        }
        .onChange(of: islandRouter.entry?.persistentModelID) { _, _ in
            guard let entry = islandRouter.entry else { return }
            islandRouter.entry = nil
            Task { @MainActor in
                // 等提示条收缩、上一个弹层（如果有）收完，再弹编辑页
                try? await Task.sleep(for: .milliseconds(300))
                createDraft = EntryDraft(entry: entry)
            }
        }
        .onChange(of: islandRouter.todosAt) { _, _ in
            Haptics.tap()
            shell.tab = .todos
        }
        // 底栏那颗带 prominent 角色的「＋」弹的就是这一套（小号列表、墨色文字）
        .sheet(isPresented: $showingCreate, onDismiss: runPendingCreate) {
            CreateMenuSheet { action in
                pendingCreate = action
                showingCreate = false
            }
        }
        .sheet(item: $createDraft) { item in
            AddEntryView(draft: item)
        }
        .sheet(isPresented: $createTodo) {
            TodoEditorView(defaultDate: .now)
        }
        .sheet(isPresented: $createDelivery) {
            DeliveryEditorView()
        }
        .sheet(isPresented: $showingDeliveries) {
            DeliveryListView()
        }
        .sheet(isPresented: $createAI) {
            AIView(mode: .assistant, seed: nil)
        }
        // 账本降级（磁盘库打不开、退回内存库）就在顶上说明一句。
        // 不走 AlertPresenter：启动期不弹系统 alert（见 SaveHelper）
        .overlay(alignment: .top) {
            // 降级说明由 `LaunchGate` 传进来（不在视图体里再去摸单例）
            if let note = storeNote, !storeNoticeDismissed {
                storeNotice(note)
            }
        }
        // 版本更新内容：这一版第一次开启弹一次墨绿介绍页。冷启动满 5 秒、根上没有任何弹层
        //（含子页局部 sheet / cover）才弹；**介绍真正收起**（完成按钮 / 下拉 / onDismiss）才记
        // `seenVersion`，弹之前不落盘——被系统丢掉时会等下一次机会，而不是永久不再弹。
        .sheet(isPresented: $showIntro, onDismiss: { finishIntro() }) {
            IntroView {
                finishIntro()
            }
        }
        .task {
            // 开屏已经退干净、首页也建好了（见 `LaunchGate`）：现在才轮到字标接力、
            // 安排版本更新。
            LaunchDeal.shared.fire()
            scheduleWhatsNew()
            // 壁纸**首帧就铺**（第 68 轮）：不再等入场摆定、不再 420ms 延迟 + 0.55s 淡入。
            // 那几件重活（每日通知重排、周期记账补月、节日主题对账）全都要把账本读一遍：
            // 连它们那两条 @Query 一起交给 `BriefSyncView`，**冷启动 3 秒之后才建**。
            // 首帧因此只剩今天页自己的查询，不再先整表取一遍账和待办。
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            briefArmed = true
        }
        .onChange(of: scenePhase) { _, phase in
            // 播报不跟到后台去：来电、回到桌面一律停下（已读内容不影响账本）
            if phase != .active { VoiceReader.shared.stop() }
            guard phase == .active else { return }
            // 冷启动时开屏还在演、App 就被切去后台了：回到前台再把版本更新补上
            armIntroPresentation()
            // 晨报 / 漏月 / 节日这几件跟着 `BriefSyncView` 自己走（它自己也听着 scenePhase）
        }
        // 根弹层 / 子页弹层任一开合：被挡住就取消落定等待，收干净再重新判断（不轮询、不重复弹）
        .onChange(of: anotherSheetUp) { _, up in
            if up {
                cancelIntroSettle()
            } else {
                armIntroPresentation()
            }
        }
        // 手势被系统收回（滚动视图抢走触摸等）时 onEnded 不会来：
        // sidebarGestureLive 自动回到 false，在这里补一次吸附
        // 切 Tab 就是换页面：正在读的那段不跟过去
        .onChange(of: shell.tab) { _, _ in
            VoiceReader.shared.stop()
            // P3-3：切 Tab 后侧栏不再挂着上一个侧栏行的高亮（工作台→经营明细同样走这里）
            shell.clearRecentSidebarEntry()
        }
        .onChange(of: sidebarGestureLive) { _, live in
            if !live { finishSidebarDrag() }
        }
        // 侧边栏开合：滑出一点就建菜单，关到底之后延后拆（开合动画里还得看得见）
        .onChange(of: reveal) { _, _ in updateSidebarMount() }
        .onChange(of: sidebarDragging) { _, _ in updateSidebarMount() }
        // 整屏页 / 版本介绍页盖上来：先把侧边栏收干净再让它出场。
        // 侧边栏还开着（reveal 没归零）就拉全屏页，收起时两段动画会打架，
        // 看着就是「点一下黑一下」；进页面本来就该把菜单收起来。
        .onChange(of: shell.page) { _, page in
            if page != nil { closeSidebarForCover() }
        }
        .onChange(of: showIntro) { _, up in
            if up { closeSidebarForCover() }
        }
    }

    // MARK: 首页（平铺）

    /// 首页让开 / 侧边栏滑出的进度（0…1，减弱动效时也用它：只是不插值）
    private var reveal: CGFloat { shell.progress }

    // MARK: 浮层卡片（第二批）

    /// 把一张页面内容做成浮层卡：连续圆角 → 柔和阴影 → 缩放 → 右移。
    ///
    /// 几何只在 `MuseCardSurface` 里做一份：它用 `Animatable` 让 SwiftUI 在开合动画中
    /// **逐帧**给出插值后的 progress，body 每帧拿这同一个 progress 同时驱动卡片变换
    /// （SwiftUI）和系统底栏变换（UIKit，`TabCardHost` / `TabBarCardSync` 直接写 `CALayer.transform`）。
    /// 两条时间线并成一条：不再有「SwiftUI 弹簧 + UIKit CASpringAnimation」各跑各的。
    private func cardSurface<V: View>(_ page: V, pageSize: CGSize, pageTop: CGFloat) -> some View {
        MuseCardSurface(
            progress: min(max(reveal, 0), 1),
            width: windowWidth,
            height: windowHeight,
            pageSize: pageSize,
            pageTop: pageTop,
            sidebarWidth: sidebarWidth,
            endScale: cardEndScale,
            endOffsetY: cardEndOffsetY,
            overlap: Self.sidebarOverlap,
            content: page
        )
    }

    /// 首页：系统 TabView（底栏原生、唯一一份）。
    /// 侧栏露出（打开 / 开合动画中）时整层不接触摸：底层页面按钮、滚动都不能点，
    /// 卡片露出区域由 `cardDismissLayer`（面板右侧那一截）单独收点击 / 左滑。
    /// 开合过程中缩放/右移/圆角/阴影由 `MuseCardSurface` 跟 `shell.progress` 走，
    /// 系统底栏（胶囊 +「＋」圆座）由 `TabBarCardSync` 用同一份几何跟着走。
    private var homeCard: some View {
        pageStack
            // 落账的一瞬整页轻模糊一下：注意力交给那张小卡
            .blur(radius: celebration.stage == .counting ? 2.5 : 0)
            .animation(.easeOut(duration: 0.22), value: celebration.stage == .counting)
            .simultaneousGesture(openDrag)
            // 拖动途中必须保持可命中，否则中途改 hit-testing 会把正在进行的拖动取消掉
            .allowsHitTesting(homeCardInteractive)
            // 2-C0：侧栏打开时浮卡不可交互，也不再进入无障碍树（侧栏沉底后 VoiceOver 只读侧栏 + 关闭层）
            .accessibilityHidden(!homeCardInteractive)
            .zIndex(1)
    }

    /// 浮卡何时能收底层交互：只有「完全关着」或「正在拖」时。
    /// 关合动画里（sidebarOpen 已翻回 false、reveal 还没到 0）不能命中，避免点击穿透。
    private var homeCardInteractive: Bool {
        (!shell.sidebarOpen && reveal <= 0.001) || sidebarDragging
    }

    /// （2-C0：原 2-B 的「一整块 sidebarStage + 面板右侧 cardDismissLayer」说明已过时；
    /// 现在菜单在底层固定、关闭层 `cardDismissStrip` 单独在上层只盖露出条带。）
    ///
    /// **关着时不建菜单**：`SidebarView` 有两条 @Query、每行一个 GeometryReader。
    /// 冷启动第一帧把它建出来就白多一次全表查询 + 一整套测量。
    /// 卡片左缘在屏幕上的 x（= sidebarWidth − overlap）：露出的浮卡条带从这里起到屏幕右边
    private var cardLeftX: CGFloat {
        max(sidebarWidth - Self.sidebarOverlap, 0)
    }

    /// 侧边栏这一层（2-C0 起在**底层**、压在浮卡下面）：一列固定不动的菜单面板。
    /// 不再 `.offset(x: -sidebarWidth * (1 - reveal))` 滑入——菜单固定不动，开合只动浮卡。
    /// 关着时不建菜单（`SidebarView` 有两条 @Query）；滑出一点就建，关到底延后拆。
    ///
    /// **整窗对齐（本轮修复）**：面板必须和浮卡（`MuseCardSurface` 的整窗 W×H 卡）同一套坐标。
    /// 根层 ZStack 被安全区居中，原点在窗口里有偏移（由 `rootOrigin` 实测）；
    /// 这里反向 offset，并把面板高度锁成真实窗口高度（不跟着根层被撑大），
    /// 面板刚好落在窗口 0…W × 0…H：上边不进状态栏、下边不出屏，开合上下与浮卡对齐。
    private var sidebarStage: some View {
        let panelHeight = windowHeight
        return ZStack(alignment: .topLeading) {
            if sidebarMounted {
                SidebarView(
                    width: sidebarWidth,
                    windowInsets: windowMetrics.insets
                )
                .frame(width: sidebarWidth, height: panelHeight, alignment: .topLeading)
            }
        }
        // 铺满整屏、top-leading 对齐：这一层不按内容宽度被外层 ZStack 居中（否则右偏 41pt）
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // 抵消根层被安全区居中的位移，面板落回窗口 0…H
        .offset(x: -rootOrigin.x, y: -rootOrigin.y)
        // 只在完全打开时接触摸；浮卡打开态 `allowsHitTesting(false)`，点按落到这里的菜单行
        .allowsHitTesting(reveal > 0.999)
        .accessibilityHidden(reveal < 0.999)
        // 2-C0：底层（homeCard 在它上面）
        .zIndex(0)
    }

    /// 关闭层（2-C0）：**只盖浮卡右侧露出的那一条**（x 从卡片左缘 L 到屏宽），在浮卡之上。
    /// 菜单面板（0..sidebarWidth）不被它盖住；点这条带 = 收起（`closeSidebar`），
    /// 左滑 = 跟手关闭（`closeDrag`）。用真 Button（无色）保证是可点元素。
    private var cardDismissStrip: some View {
        // 只盖「浮卡露出的那一块」：x 从浮卡左缘到屏右，y 从浮卡顶（= 侧栏标题行顶）到浮卡底（= 侧栏底排底）
        let left = cardLeftX
        let top = cardTopInset
        let stripWidth = max(windowWidth - left, 0)
        let stripHeight = max(windowHeight - cardTopInset - cardBottomInset, 1)
        return ZStack(alignment: .topLeading) {
            if sidebarMounted {
                Button(action: closeSidebar) {
                    Color.clear
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .simultaneousGesture(closeDrag)
                .accessibilityLabel("点浮卡收起侧边栏")
                .accessibilityHint("点一下或向左滑收起侧边栏")
                .frame(width: stripWidth, height: stripHeight, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // 把整层搬到窗口坐标 (left, top)：和侧栏层同一个 rootOrigin 校准
        .offset(x: left - rootOrigin.x, y: top - rootOrigin.y)
        .allowsHitTesting(reveal > 0.001)
        .accessibilityHidden(reveal < 0.999)
        .zIndex(2)
    }

    /// 菜单该不该在树上：滑出了一点、正在拖、或者已经停靠。
    /// 关到底之后不马上拆——卡滑回去那 0.35 秒里菜单还得看得见，所以延后拆（见下）。
    private var sidebarWanted: Bool { reveal > 0.001 || sidebarDragging || shell.sidebarOpen }

    /// 建 / 拆菜单。只在两个地方叫：reveal 变了、开始或结束拖拽。
    @MainActor
    private func updateSidebarMount() {
        if sidebarWanted {
            sidebarUnmount?.cancel()
            sidebarUnmount = nil
            if !sidebarMounted { sidebarMounted = true }
            return
        }
        guard sidebarMounted, sidebarUnmount == nil else { return }
        sidebarUnmount = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(420))
            guard !Task.isCancelled else { return }
            if !sidebarWanted { sidebarMounted = false }
            sidebarUnmount = nil
        }
    }

    /// 只包每一页的内容（**不包 TabView**：系统底栏落在一个变换层里会被画两遍）。
    /// 现在它就是一个直通：早期那层淡入/缩放过渡会让切 Tab 时新旧两页同时在树上画一遍，
    /// 底栏、标题叠成重影（第 61 轮用户点名的那条）。系统的 TabView 自己就有过渡。
    private func shifted<V: View>(_ page: V) -> some View {
        page
    }

    // MARK: 跟手拖拽

    /// 左边缘右滑开：必须「从边缘起手 + 横向为主 + 向右」三样都对才接管，
    /// 所以列表纵滚、待办左滑删除、周条和趋势图的横滑都不会把侧边栏带出来
    private var openDrag: some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($sidebarGestureLive) { _, live, _ in live = true }
            .onChanged { value in
                guard !shell.sidebarOpen else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                if !sidebarDragging {
                    guard value.startLocation.x <= edgeBand, dx > 10, dx > abs(dy) * 1.5 else { return }
                    sidebarDragging = true
                    sidebarDragKind = .open
                }
                sidebarDragX = dx
                sidebarProjection = value.predictedEndTranslation.width
                // 减弱动效：跟手位移省掉，松手才算「开 / 不开」
                guard !reduceMotion else { return }
                shell.progress = min(max(dx / sidebarWidth, 0), 1)
            }
            .onEnded { value in
                sidebarDragX = value.translation.width
                sidebarProjection = value.predictedEndTranslation.width
                finishSidebarDrag()
            }
    }

    /// 卡片露出区左滑关：只在**打开态**接管，且必须「向左 + 横向为主」；
    /// 纵滚、右滑都不算，避免和卡片/页面自身的滚动抢手势。
    /// 拖动中直接按位移写 `shell.progress`（1 + dx / sidebarWidth），跟手连续。
    private var closeDrag: some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($sidebarGestureLive) { _, live, _ in live = true }
            .onChanged { value in
                guard shell.sidebarOpen else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                if !sidebarDragging {
                    guard dx < -10, abs(dx) > abs(dy) * 1.5 else { return }
                    sidebarDragging = true
                    sidebarDragKind = .close
                }
                sidebarDragX = dx
                sidebarProjection = value.predictedEndTranslation.width
                // 减弱动效：跟手位移省掉，松手才算「关 / 不关」
                guard !reduceMotion else { return }
                shell.progress = min(max(1 + dx / sidebarWidth, 0), 1)
            }
            .onEnded { value in
                sidebarDragX = value.translation.width
                sidebarProjection = value.predictedEndTranslation.width
                finishSidebarDrag()
            }
    }

    /// 松手和「被打断」共用：过半或甩得够快就完成，否则弹回。
    /// 幂等：sidebarDragging 为 false 时什么都不做，避免 onEnded 和兜底各吸一次
    private func finishSidebarDrag() {
        guard sidebarDragging else { return }
        sidebarDragging = false
        let kind = sidebarDragKind
        sidebarDragKind = nil
        let dragged = sidebarDragX
        defer {
            sidebarDragX = 0
            sidebarProjection = 0
        }

        // 减弱动效：拖动时没有跟手位移，用拖了多远来判过不过半
        if reduceMotion {
            let open: Bool
            if kind == .close {
                open = dragged > -sidebarWidth / 2
            } else {
                open = dragged > sidebarWidth / 2
            }
            settleSidebar(open: open)
            return
        }

        let fling = sidebarProjection / sidebarWidth
        let open: Bool
        if kind == .close {
            // 关：拖过一半、或往左甩得够快 → 关；否则回到打开
            open = shell.progress >= 0.5 && fling >= -0.6
        } else {
            open = shell.progress > 0.5 || fling > 0.6
        }
        settleSidebar(open: open)
    }

    private func settleSidebar(open: Bool) {
        if open {
            shell.sidebarOpen = true
            withAnimation(Motion.sidebar(reduceMotion)) { shell.progress = 1 }
        } else {
            withAnimation(Motion.sidebar(reduceMotion)) { shell.progress = 0 }
            shell.sidebarOpen = false
        }
    }

    // MARK: 四个 Tab

    /// 系统 TabView：底栏是 iOS 26/27 原生的液态玻璃悬浮胶囊，选中态用品牌绿。
    /// 四页由 TabView 自己保活，切 Tab 不重建：选中日期、滚动位置、页内导航栈都保留。
    /// 侧边栏画在 TabView 外面（ZStack 同级、在后面），所以滑出时盖住底栏。
    ///
    /// **这里不再垫壁纸**：整屏那一张由 ContentView 顶层负责（铺满、连带安全区）。
    /// 每页再垫一张，冷启动时同一张网格渐变要画两遍以上（TabView 会把几页一起建出来），
    /// 内存峰值白白翻倍。（T1 起页面底统一走令牌 `PageBackgroundFill`，不再铺壁纸。）
    private func tabPage<V: View>(_ page: V) -> some View {
        shifted(page)
    }

    /// 页面容器：**系统原生 TabView**（第 67 轮回退到桌面原版）。
    ///
    /// 底栏因此是 iOS 27 自己的液态玻璃悬浮胶囊：选中项自带玻璃胶囊，滚动时跟着收放，
    /// 我们只给一层品牌绿 tint，不再自绘任何一条底栏（`SodaTabBar` 已删）。
    ///
    /// **懒建仍然在这层做**：四个 `Tab` 里各包一个闸门（`pageGate`），`mountedTabs` 里没有
    /// 这一页就画空白——首帧仍然只有今天页那几条查询；其余三页第一次点进去才建，建了就一直
    /// 留在树上，选中日期、滚动位置、页内导航栈都保留。
    private var pageStack: some View {
        TabView(selection: tabSelection) {
            Tab(AppTab.today.title, systemImage: AppTab.today.icon, value: AppTab.today) {
                pageGate(.today)
            }
            Tab(AppTab.todos.title, systemImage: AppTab.todos.icon, value: AppTab.todos) {
                pageGate(.todos)
            }
            Tab(AppTab.calendar.title, systemImage: AppTab.calendar.icon, value: AppTab.calendar) {
                pageGate(.calendar)
            }
            Tab(AppTab.business.title, systemImage: AppTab.business.icon, value: AppTab.business) {
                pageGate(.business)
            }
            // 「＋」回到原生底栏：iOS 27 的 `.prominent` 角色，天然与四个 Tab 同一条中心线，
            // 不覆盖「经营」、不靠固定 bottom 偏移猜位置、不同安全区由系统自己算。
            // 它只做动作：选中它时 `tabSelection` 把选中态还给原来那一页并弹新建菜单。
            Tab(value: AppTab.newEntry, role: .prominent) {
                EmptyView()
            } label: {
                Label {
                    Text(AppTab.newEntry.title)
                } icon: {
                    // 系统底栏忽略 label 的 tint（纯符号会被画成墨黑）：用原始渲染模式的符号图
                    // 把品牌绿带进去。字号走 @ScaledMetric（封顶 26，见 `plusPointSize`）。
                    Image(uiImage: Self.plusImage(pointSize: plusPointSize, dark: scheme == .dark))
                }
            }
        }
        .tint(Brand.color)
        .onChange(of: shell.tab) { _, tab in
            mountedTabs.insert(tab)
        }
    }

    /// 「＋」图标（品牌绿、原始渲染模式）。按「当前明暗实际落到的那个色值 + 字号」缓存：
    /// body 每次求值不再重建、重栅格化；强调色或字号变了才重建。
    ///
    /// 缓存键**不能**拿 `UIColor(Brand.color)` 去相等比较：`Brand.color` 是动态 `UIColor`，
    /// 它的闭包读的是 `ThemeAccent.shared.hexes`——同一会话里换过强调色之后，
    /// 旧缓存里那个对象和新造的这个对象都会解析成**新**颜色，一比比相等 → 一直命中旧图，
    /// 底栏「＋」要等冷启动才跟着换色。所以把当场解析出来的十六进制写进键里
    /// （浅 / 深各一份，和 `ThemeAccent.tint` 同一个口径）。
    /// 符号取不到时退回裸 `plus`，**绝不给空图**（空图会让这一格变成认不出的白按钮）。
    private static var plusCache: (key: String, image: UIImage)?

    private static func plusImage(pointSize: CGFloat, dark: Bool) -> UIImage {
        let pair = ThemeAccent.shared.hexes
        let hex = dark ? pair.dark : pair.light
        let key = "\(hex)-\(pointSize)"
        if let cached = plusCache, cached.key == key {
            return cached.image
        }
        let tint = UIColor.hex(hex)
        let fallback = UIImage(systemName: "plus") ?? UIImage(systemName: "plus.circle")!
        let symbol = UIImage(
            systemName: "plus",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
        ) ?? fallback
        let image = symbol.withTintColor(tint, renderingMode: .alwaysOriginal)
        plusCache = (key, image)
        return image
    }

    /// TabView 的选中态：「＋」那一格永远不真的被选中——
    /// 点它就把选中态原样还回去，同时弹新建菜单（四页的保活、滚动位置都不受影响）。
    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { shell.tab },
            set: { next in
                guard next == .newEntry else {
                    shell.tab = next
                    return
                }
                Haptics.tap()
                showingCreate = true
            }
        )
    }

    @ViewBuilder
    private func pageGate(_ page: AppTab) -> some View {
        if mountedTabs.contains(page) {
            // 2-C0 根因定位：TabView 交给每页的是「安全区内的区域」（实测 375×695，上让 61、下让 56），
            // shellSize 却是整窗 375×812——以前直接对页面做 clip/scale，浮卡只有 695 高。
            // 这里量出页面在屏幕里的真实位置，原样交给 MuseCardSurface；由它把页面放进一张
            // 整窗（375×812）的卡里，圆角/阴影/缩放/右移都作用在整窗卡上，页面内容布局不变。
            GeometryReader { proxy in
                let frame = proxy.frame(in: .global)
                // 第二批 Muse：SwiftUI 这层只变换页面内容；底栏由 TabCardHost / TabBarCardSync 用同一份几何跟着走
                cardSurface(
                    pageContent(page)
                        // 给右下角那颗「＋」让出一条：内容到底就停，不会钻到圆钮、也不会被它盖住一个箭头
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            Color.clear
                                .frame(height: 62)
                                .allowsHitTesting(false)
                        }
                        // 底栏是系统的液态玻璃，本来就透字。垫一层**和主题同色**的渐变，
                        // 正文滚到它后面时是渐隐，而不是硬邦邦地从胶囊里穿过去（也不改底栏材质）。
                        .overlay(alignment: .bottom) { tabBarScrim },
                    pageSize: proxy.size,
                    pageTop: max(frame.minY, 0)
                )
            }
        } else {
            // 还没打开过的页：只画一块令牌页底，不建视图、不查账本。
            // 切过来时先看到的是同一块浅白 / 中性近黑，不会闪一下旧底色。
            PageBackgroundFill()
                .ignoresSafeArea()
        }
    }

    /// 底栏底下那层同色渐变：深色深墨绿、浅色暖白，往上渐隐到透明。
    /// 放在每页内容的**前景**（底栏之下）：透字仍然透，但字到胶囊那一段已经落进底色里。
    private var tabBarScrim: some View {
        LinearGradient(
            stops: [
                .init(color: ThemePalette.current.background.opacity(0), location: 0),
                .init(color: ThemePalette.current.background.opacity(0.55), location: 0.55),
                .init(color: ThemePalette.current.background.opacity(0.88), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: 118)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // 「＋」现在是原生底栏里的 `.prominent` 那一格（见 `pageStack`），悬浮圆钮已删。

    @ViewBuilder
    private func pageContent(_ page: AppTab) -> some View {
        switch page {
        case .today:
            // 工具栏图标一律中性墨色，绿只留给选中行、完成勾这类强调
            tabPage(TodayView().tint(.primary))
        case .todos:
            tabPage(TodoListView().tint(.primary))
        case .calendar:
            tabPage(CalendarView().tint(.primary))
        case .business:
            tabPage(BusinessView().tint(.primary))
        case .newEntry:
            EmptyView()
        }
    }

    // MARK: 新建菜单

    /// 底栏「＋」弹的小号列表关闭后，再去开对应的编辑页
    /// （同时弹两个 sheet 会丢，得等前一个收完）
    private func runPendingCreate() {
        guard let action = pendingCreate else { return }
        pendingCreate = nil
        switch action {
        case .entry: createDraft = EntryDraft(date: .now)
        case .todo: createTodo = true
        case .delivery: createDelivery = true
        case .deliveries: showingDeliveries = true
        case .ai: createAI = true
        }
    }

    // MARK: 开合

    /// 减弱动效时不插值（Motion.present 返回 fade）：面板和内容直接到位，不横向滑
    private func closeSidebar() {
        // 已完全关闭（或根本没开）时不做：关闭动画中重复点露出区不会反复触发
        guard shell.sidebarOpen || reveal > 0.001 else { return }
        withAnimation(Motion.sidebar(reduceMotion)) {
            shell.progress = 0
        }
        shell.sidebarOpen = false
    }

    /// 弹整屏页 / 版本介绍之前把侧边栏**直接**收掉（不插值）。
    /// 整屏页自己有一段滑入动画，底下再跑一段 reveal 过渡就是两段动画叠在一起，
    /// 收起时还会和 cover 的退场撞，表现成「点任意项就闪一下 / 黑一下」。
    private func closeSidebarForCover() {
        guard shell.sidebarOpen || shell.progress > 0.001 || sidebarDragging else { return }
        sidebarDragging = false
        shell.sidebarOpen = false
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { shell.progress = 0 }
    }

    /// 版本更新内容：**冷启动满 5 秒**再考虑弹；真正弹之前不写 `seenVersion`。
    ///
    /// 不再用「等入场落定」那一套：那是拿状态和帧数估的，慢机器上估不准。
    /// 5 秒 > 开屏 1.5s + 发牌 1s + 壁纸淡入 + 晨报重排，时间上一定在全部落定之后；
    /// 而且不看 `LaunchDeal` 任何状态，开屏被点跳过 / 被系统拖慢都不影响。
    /// 5 秒到点后走 `armIntroPresentation`：根上与子页都没有弹层时才弹。
    private func scheduleWhatsNew() {
        guard seenVersion != Soda.version, introTask == nil else { return }
        introTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            whatsNewArmed = true
            armIntroPresentation()
        }
    }

    /// 只在前台、开屏退完、已满启动 5 秒、根上没有任何弹层（含子页）时才弹。
    /// **不提前写 seenVersion**：完成按钮 / 下拉 / onDismiss 真正收起时才经 `finishIntro` 落盘。
    private func presentWhatsNewIfReady() {
        guard whatsNewArmed, !showIntro, scenePhase == .active else { return }
        guard seenVersion != Soda.version else { return }
        guard !anotherSheetUp else { return }
        showIntro = true
    }

    /// 根上是不是还压着别的弹层：根状态（侧边栏弹层 / 整屏页 / 新建菜单…）+ 子页统一登记。
    private var anotherSheetUp: Bool {
        shell.sheet != nil || shell.page != nil
            || showingCreate || createDraft != nil || createTodo
            || createDelivery || showingDeliveries || createAI
            || modalGate.isBusy
    }

    /// 弹介绍前的一步落定：只在「现在就能弹」时挂一次 700ms 的等待，再复核一次。
    /// 700ms 长于子页内 460 / 520ms 的「等上一个 sheet 收完再弹」，让子页自己的第二张 sheet 先落地；
    /// 等待期间再被挡住、离前台或已经弹过就取消。取代原来的 600ms × 300 轮询重试。
    private func armIntroPresentation() {
        guard whatsNewArmed, !showIntro, scenePhase == .active, seenVersion != Soda.version else { return }
        guard !anotherSheetUp else { return }
        guard introSettle == nil else { return }
        introSettle = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            introSettle = nil
            presentWhatsNewIfReady()
        }
    }

    private func cancelIntroSettle() {
        introSettle?.cancel()
        introSettle = nil
    }

    /// 介绍真的收起才记「这一版看过了」（完成 / 下拉 / onDismiss 共用）。
    /// 幂等；已记过的版本不会重弹，也不会被改写成别的状态。
    private func finishIntro() {
        if seenVersion != Soda.version { seenVersion = Soda.version }
        if showIntro { showIntro = false }
    }

    // MARK: 账本降级提示

    /// 账本退回内存库时顶上那条：说清楚「现在能用、但不会留下」，可以手动收起。
    private func storeNotice(_ note: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(Warning.color)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("这次用的是临时账本")
                    .font(.footnote.weight(.semibold))

                Text(note)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button {
                withAnimation(Motion.fade) { storeNoticeDismissed = true }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.primary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("收起这条提示")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .solidPanel(radius: Radius.base)
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

/// 真实窗口的安全区与尺寸（由 UIKit 直接读，不受根层偏移影响）。
struct WindowMetrics: Equatable {
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    var leading: CGFloat = 0
    var trailing: CGFloat = 0
    var width: CGFloat = 0
    var height: CGFloat = 0

    var insets: EdgeInsets {
        EdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing)
    }
}

/// 真实窗口安全区 / 尺寸探针：直接读 `UIWindow.safeAreaInsets` 与 `UIWindow.bounds`。
/// 侧栏面板按整窗尺寸摆放，标题让位 6 + top、底排让位 18 + bottom 都按它算。
private struct WindowSafeAreaProbe: UIViewRepresentable {
    var onChange: (WindowMetrics) -> Void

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
        var onChange: ((WindowMetrics) -> Void)?
        private var last: WindowMetrics?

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

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            report()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        func report() {
            guard let window else { return }
            let raw = window.safeAreaInsets
            let metrics = WindowMetrics(
                top: max(raw.top, 0),
                bottom: max(raw.bottom, 0),
                leading: max(raw.left, 0),
                trailing: max(raw.right, 0),
                width: window.bounds.width,
                height: window.bounds.height
            )
            guard last != metrics else { return }
            last = metrics
            let callback = onChange
            DispatchQueue.main.async { callback?(metrics) }
        }
    }
}

/// 底栏「＋」能做的事
enum CreateAction: Hashable {
    case entry, todo, delivery, deliveries, ai
}

/// 底栏「＋」弹的小号列表：行高 48、墨色文字、灰色图标，卡片圆角跟着 Radius.base
/// 不用 confirmationDialog 的大胶囊绿字（绿色只给强调），也不自己画底栏。
struct CreateMenuSheet: View {
    let onPick: (CreateAction) -> Void

    private let rows: [(CreateAction, String, String)] = [
        (.entry, "square.and.pencil", "记一笔"),
        (.todo, "checklist", "加待办"),
        (.delivery, "bicycle", "新增配送"),
        (.deliveries, "list.bullet.rectangle", "配送列表"),
        (.ai, "sparkles", "问 \(Soda.name)")
    ]

    /// 行高跟着字号走：调大文字时每行会变高，弹窗高度也跟着长，不会把最后一项裁掉
    @ScaledMetric(relativeTo: .body) private var rowUnit: CGFloat = 48

    /// 只包住五项：行高 × 5 + 上下内让 36 + 拖拽条那一小段
    private var menuHeight: CGFloat { CGFloat(rows.count) * rowUnit + 36 + 20 }

    var body: some View {
        // 文字调大后行会变高，外层可滚动、也能拉高，免得被 320 的固定高度裁掉
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.0) { index, row in
                    Button {
                        onPick(row.0)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: row.1)
                                .font(.system(size: 16, weight: .regular))
                                .foregroundStyle(Ink.secondary)
                                .frame(width: 22)

                            Text(row.2)
                                .font(.body)
                                .foregroundStyle(.primary)

                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .frame(minHeight: rowUnit)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressScale)

                    if index < rows.count - 1 {
                        Rectangle()
                            .fill(Paper.hairline.opacity(0.55))
                            .frame(height: 0.5)
                            .padding(.leading, 52)
                    }
                }
            }
            // 弹窗菜单：一行行纯文字摆在**实色**面板上
            // （不再用玻璃卡：透明窗底 + 玻璃卡会把下面的今天页透成一堆重叠的字）
            .solidPanel()
            .padding(.horizontal, 16)
            .padding(.vertical, 18)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .scrollBounceBehavior(.basedOnSize)
        .tint(.primary)
        // 高度只到菜单底部（约 300），不占大半屏；下滑或点遮罩关闭
        .presentationDetents([.height(menuHeight)])
        .presentationDragIndicator(.visible)
        // 弹窗自己的底透明，玻璃卡才透得出来 -> 能看到下面的页面
        .presentationBackground(.clear)
        // 不封顶字号：行高走 @ScaledMetric，弹窗高度跟着长，超出部分由外层 ScrollView 滚
    }
}
