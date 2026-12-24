import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage("soda.motion.simple") private var simpleMotion = false
    @Environment(\.limber) private var limber
    private var reduceMotion: Bool { systemReduceMotion || simpleMotion || !motionQuality.animates }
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

    @State private var inbox = SurfaceInbox.shared
    @State private var shell = AppShell()
    /// 记一笔存下之后的那段回执（模糊 + 胶囊 + 小卡飞进底栏「经营」）
    @State private var celebration = EntryCelebration.shared
    /// 灵动岛提示条点下来要去的地方（改那一笔 / 去待办页）
    @State private var islandRouter = IslandRouter.shared

    @State private var undo: UndoBanner?
    @State private var showingCreate = false
    @Namespace private var quickSource
    @Environment(\.visualQuality) private var motionQuality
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

    /// 关闭动画的触摸屏障。抽屉保持轻量挂载，晨报查询延迟到点播时执行。
    @State private var sidebarMounted = false
    /// 关闭动画完成前拦截底层误触（重新打开就取消）。
    @State private var sidebarUnmount: Task<Void, Never>?

    // Paper drawer: no page transforms; one progress controls overlay only.
    @State private var windowMetrics = WindowMetrics()
    @State private var shellSize: CGSize = .zero
    private func drawerWidth(_ width: CGFloat) -> CGFloat {
        min(max(width * 0.84, 1), 320)
    }
    private var sidebarWidth: CGFloat {
        drawerWidth(windowMetrics.width > 0 ? windowMetrics.width : max(shellSize.width, 1))
    }
    /// 只有从屏幕最左这一小条起手才算「边缘滑出」：
    /// 周条、趋势图这些横滑区域就算贴着左边，手也不是从边缘起手的，不会误触
    private let edgeBand = LimberDrag.edge
    @State private var axisRejected = false

    private var rootStack: some View {
        ZStack {
            // T1：最底下一层就是全 App 统一的令牌页底（浅 #FFFFFF / 深 #0B0F0E）。
            // 所有页面自己都会铺满整屏，这一层是给安全区外那几帧的兜底。
            PageBackgroundFill()
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .zIndex(-1)

            homeCard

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
                .accessibilityHidden(drawerBlocking)
                .zIndex(4)
        }
    }

    private var stage1: some View {
        rootStack

        .overlay { if sidebarWanted || sidebarMounted { drawerOverlay } }
        .undoInset($undo)
        .environment(shell)
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { shellSize = proxy.size }
                    .onChange(of: proxy.size) { _, size in shellSize = size }
            }
            .ignoresSafeArea(.container)
            .allowsHitTesting(false)
        }
        // 真实窗口安全区 / 窗口尺寸：启动就读好，侧栏打开第一帧就能正确让位
        .background {
            WindowSafeAreaProbe { metrics in windowMetrics = metrics }
                .allowsHitTesting(false)
        }
        // 侧边栏点开的东西都从根上弹：侧边栏收起也不打断
        .sheet(item: $shell.sheet) { item in
            SidebarSheetHost(item: item).environment(shell).paperPresentation(inherited: scheme)
        }
        // 侧栏二级页使用同一个导航状态。
        .fullScreenCover(item: $shell.page) { item in
            SidebarPageHost(item: item).environment(shell).paperPresentation(inherited: scheme)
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
        // Paper dock 的独立新建按钮打开现有新建菜单。
    }

    private var stage2: some View {
        AnyView(stage1)
        .sheet(isPresented: $showingCreate, onDismiss: runPendingCreate) {
            if reduceMotion || !motionQuality.animates {
                quickPanel
            } else {
                quickPanel.navigationTransition(.zoom(sourceID: "new-entry", in: quickSource))
            }
        }
        .sheet(item: $createDraft, onDismiss: finishQuickAction) { item in
            AddEntryView(draft: item, undo: $undo).paperPresentation(inherited: scheme)
        }
        .sheet(isPresented: $createTodo, onDismiss: finishQuickAction) {
            TodoEditorView(defaultDate: .now).paperPresentation(inherited: scheme)
        }
        .sheet(isPresented: $createDelivery, onDismiss: finishQuickAction) {
            DeliveryEditorView().paperPresentation(inherited: scheme)
        }
        .sheet(isPresented: $showingDeliveries, onDismiss: finishQuickAction) {
            DeliveryListView().paperPresentation(inherited: scheme)
        }
        .sheet(isPresented: $createAI, onDismiss: finishQuickAction) {
            AIView(mode: .assistant, seed: nil).paperPresentation(inherited: scheme)
        }
    }

    private var stage3: some View {
        AnyView(stage2)
        // 账本降级（磁盘库打不开、退回内存库）就在顶上说明一句。
        // 不走 AlertPresenter：启动期不弹系统 alert（见 SaveHelper）
        .overlay(alignment: .top) {
            // 降级说明由 `LaunchGate` 传进来（不在视图体里再去摸单例）
            if let note = storeNote, !storeNoticeDismissed, !drawerBlocking {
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
    }

    private var stage4: some View {
        AnyView(stage3)
        .onChange(of: scenePhase) { _, phase in
            // 播报不跟到后台去：来电、回到桌面一律停下（已读内容不影响账本）
            if phase != .active { VoiceReader.shared.stop(); closeSidebarForCover() }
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
            if !live {
                axisRejected = false
                if sidebarDragging { finishSidebarDrag(cancelled: true) }
            }
        }
        // 侧边栏开合：滑出一点就建菜单，关到底之后延后拆（开合动画里还得看得见）
        .onChange(of: reveal) { _, _ in updateSidebarMount() }
        .onChange(of: shell.sidebarOpen) { _, _ in updateSidebarMount() }
        .onChange(of: sidebarDragging) { _, _ in updateSidebarMount() }
        .onChange(of: drawerBlocking) { _, blocking in
            if !blocking { armIntroPresentation() }
        }
    }

    var body: some View {
        AnyView(stage4)
        // 整屏页 / 版本介绍页盖上来：先把侧边栏收干净再让它出场。
        // 侧边栏还开着（reveal 没归零）就拉全屏页，收起时两段动画会打架，
        // 看着就是「点一下黑一下」；进页面本来就该把菜单收起来。
        .onChange(of: shell.page) { _, page in
            if page != nil { closeSidebarForCover() }
        }
        .onChange(of: shell.sheet) { _, item in
            if item != nil { closeSidebarForCover() }
        }
        .task(id: inbox.pending) {
            if inbox.pending == nil { armIntroPresentation() }
            else {
                if shell.sidebarOpen && !sidebarDragging { closeSidebar() }
                await consumeRoute()
            }
        }
        .task(id: canRoute) { await consumeRoute() }
        .onChange(of: showIntro) { _, up in
            if up { closeSidebarForCover() }
        }
    }

    // MARK: 首页（平铺）

    /// 首页让开 / 侧边栏滑出的进度（0…1，减弱动效时也用它：只是不插值）
    private var reveal: CGFloat { shell.progress }

    private var homeCard: some View {
        pageStack
            .simultaneousGesture(openDrag)
            .allowsHitTesting(!drawerBlocking || sidebarDragKind == .open)
            .accessibilityHidden(drawerBlocking)
    }

    private var drawerBlocking: Bool { sidebarWanted || sidebarMounted }

    private var drawerOverlay: some View {
        GeometryReader { proxy in
            let width = drawerWidth(proxy.size.width)
            let progress = min(max(reveal, 0), 1)
            ZStack(alignment: .topLeading) {
                Button(action: closeSidebar) {
                    Color.black.opacity((scheme == .dark ? 0.48 : 0.32) * Double(progress))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .simultaneousGesture(closeDrag)
                .accessibilityLabel("关闭侧边栏")
                SidebarView(width: width, windowInsets: windowMetrics.insets, onClose: closeSidebar)
                    .frame(width: width, height: proxy.size.height, alignment: .topLeading)
                    .shadow(color: .black.opacity(0.12 * Double(progress)), radius: 16, x: 4)
                    .offset(x: reduceMotion ? 0 : -width * (1 - progress))
                    .opacity(reduceMotion ? Double(progress) : 1)
                    .simultaneousGesture(closeDrag)
                    .allowsHitTesting(shell.sidebarOpen)
                    .accessibilityHidden(!shell.sidebarOpen)
                    .accessibilityAction(.escape) { closeSidebar() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .ignoresSafeArea(.container)
        // Keep the opening gesture alive on the underlying page. The scrim blocks
        // taps until the closing animation has finished.
        .allowsHitTesting(drawerBlocking && sidebarDragKind != .open)
        .accessibilityHidden(!shell.sidebarOpen)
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
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 40 : 410))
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
        DragGesture(minimumDistance: LimberDrag.minimum)
            .updating($sidebarGestureLive) { _, live, _ in live = true }
            .onChanged { value in
                guard !shell.sidebarOpen, !showIntro, pendingCreate == nil, !shell.hiddenTabBars.contains(shell.tab), sidebarDragKind != .close,
                      !shell.blockedTabBars.contains(shell.tab),
                      !anotherSheetUp || sidebarDragKind == .open else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                if !sidebarDragging {
                    guard !axisRejected, sidebarWidth > 1, value.startLocation.x <= edgeBand else { return }
                    if LimberDrag.rejected(dx: dx, dy: dy, closing: false) { axisRejected = true; return }
                    guard dx > LimberDrag.start, dx > abs(dy) * 1.8 else { return }
                    sidebarMounted = true
                    sidebarDragging = true
                    sidebarDragKind = .open
                }
                sidebarDragX = dx
                sidebarProjection = value.predictedEndTranslation.width
                // 减弱动效：跟手位移省掉，松手才算「开 / 不开」
                guard !reduceMotion else { return }
                directProgress(dx / sidebarWidth)
            }
            .onEnded { value in
                axisRejected = false
                guard sidebarDragging else { return }
                sidebarDragX = value.translation.width
                sidebarProjection = value.predictedEndTranslation.width
                finishSidebarDrag(speed: value.velocity.width)
            }
    }

    /// 卡片露出区左滑关：只在**打开态**接管，且必须「向左 + 横向为主」；
    /// 纵滚、右滑都不算，避免和卡片/页面自身的滚动抢手势。
    /// 拖动中直接按位移写 `shell.progress`（1 + dx / sidebarWidth），跟手连续。
    private var closeDrag: some Gesture {
        DragGesture(minimumDistance: LimberDrag.minimum)
            .updating($sidebarGestureLive) { _, live, _ in live = true }
            .onChanged { value in
                guard shell.sidebarOpen, sidebarDragKind != .open else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                if !sidebarDragging {
                    guard !axisRejected, sidebarWidth > 1 else { return }
                    if LimberDrag.rejected(dx: dx, dy: dy, closing: true) { axisRejected = true; return }
                    guard dx < -LimberDrag.start, abs(dx) > abs(dy) * 1.8 else { return }
                    sidebarDragging = true
                    sidebarDragKind = .close
                }
                sidebarDragX = dx
                sidebarProjection = value.predictedEndTranslation.width
                // 减弱动效：跟手位移省掉，松手才算「关 / 不关」
                guard !reduceMotion else { return }
                directProgress(1 + dx / sidebarWidth)
            }
            .onEnded { value in
                axisRejected = false
                guard sidebarDragging else { return }
                sidebarDragX = value.translation.width
                sidebarProjection = value.predictedEndTranslation.width
                finishSidebarDrag(speed: value.velocity.width)
            }
    }

    /// 松手和「被打断」共用：过半或甩得够快就完成，否则弹回。
    /// 幂等：sidebarDragging 为 false 时什么都不做，避免 onEnded 和兜底各吸一次
    private func directProgress(_ value: CGFloat) {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) { shell.progress = min(max(value, 0), 1) }
    }

    private func finishSidebarDrag(speed: CGFloat = 0, cancelled: Bool = false) {
        guard sidebarDragging else { return }
        let closing = sidebarDragKind == .close
        let open = cancelled ? closing : LimberDrag.opens(
            closing: closing, dx: sidebarDragX,
            projection: reduceMotion ? sidebarDragX : sidebarProjection, width: sidebarWidth)
        sidebarDragging = false
        sidebarDragKind = nil
        sidebarDragX = 0
        sidebarProjection = 0
        if !cancelled && open != closing { Haptics.tap() }
        settleSidebar(open: open, speed: cancelled ? 0 : speed)
    }

    private func settleSidebar(open: Bool, speed: CGFloat = 0) {
        let target: CGFloat = open ? 1 : 0
        let remaining = (target - shell.progress) * sidebarWidth
        let animation = reduceMotion ? nil : limber.settle(speed: speed, remaining: remaining)
        if open {
            sidebarUnmount?.cancel()
            sidebarUnmount = nil
            sidebarMounted = true
        }
        shell.sidebarOpen = open
        withAnimation(animation) { shell.progress = target }
    }

    // MARK: 四个 Tab

    // Keep exactly one TabView and its lazy mounted pages. Hide native glass chrome;
    // an opaque Paper dock reserves layout space instead of covering scrolling text.
    private func tabPage<V: View>(_ page: V) -> some View {
        shifted(page)
    }

    private var pageStack: some View {
        TabView(selection: $shell.tab) {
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
        }
        .toolbar(.hidden, for: .tabBar)
        .tint(Brand.tint(for: scheme))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !shell.hiddenTabBars.contains(shell.tab) {
                PaperTabDock(selected: shell.tab, expanded: showingCreate, returnFocus: createReturn, quickSource: quickSource, onSelect: { tab in
                    guard !drawerBlocking, !showingCreate, tab != shell.tab else { return }
                    Haptics.tap()
                    mountedTabs.insert(tab)
                    shell.tab = tab
                }, onCreate: {
                    guard !drawerBlocking, !anotherSheetUp, !showIntro, pendingCreate == nil, inbox.pending == nil else { return }
                    Haptics.tap()
                    showingCreate = true
                }, onRecord: {
                    guard !drawerBlocking, !anotherSheetUp, !showIntro, pendingCreate == nil, inbox.pending == nil else { return }
                    Haptics.tap()
                    returnToPlus = true
                    createDraft = EntryDraft(date: .now)
                })
                .studioZone(.dock)
                .disabled(shell.blockedTabBars.contains(shell.tab))
                .accessibilityHidden(shell.blockedTabBars.contains(shell.tab))
                .overlay {
                    if shell.blockedTabBars.contains(shell.tab) {
                        Color.black.opacity(0.35)
                            .ignoresSafeArea(edges: .bottom)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .onChange(of: shell.tab) { _, tab in
            mountedTabs.insert(tab)
        }
    }

    @ViewBuilder
    private func pageGate(_ page: AppTab) -> some View {
        if mountedTabs.contains(page) {
            pageContent(page)
        } else {
            // 还没打开过的页：只画一块令牌页底，不建视图、不查账本。
            // 切过来时先看到的是同一块浅白 / 中性近黑，不会闪一下旧底色。
            PageBackgroundFill()
                .ignoresSafeArea()
                .toolbar(.hidden, for: .tabBar)
        }
    }

    @ViewBuilder
    private func pageContent(_ page: AppTab) -> some View {
        switch page {
        case .today:
            tabPage(TodayView())
        case .todos:
            tabPage(TodoListView())
        case .calendar:
            tabPage(CalendarView())
        case .business:
            tabPage(BusinessView())
        }
    }

    // MARK: 新建菜单

    /// 新建菜单关闭后，再去开对应的编辑页
    /// （同时弹两个 sheet 会丢，得等前一个收完）
    private var quickPanel: some View {
        CreateMenuSheet { action in
            guard showingCreate, pendingCreate == nil else { return }
            pendingCreate = action
            showingCreate = false
        }.paperPresentation(inherited: scheme)
    }

    private var canRoute: Bool {
        scenePhase == .active && !anotherSheetUp && !showIntro && pendingCreate == nil
            && !drawerBlocking && !shell.blockedTabBars.contains(shell.tab)
            && !shell.hiddenTabBars.contains(shell.tab)
    }
    @MainActor private func consumeRoute() async {
        guard canRoute, let route = inbox.pending else { return }
        do { try await Task.sleep(for: .milliseconds(610)) } catch { return }
        guard canRoute, inbox.pending == route, !Task.isCancelled else { return }
        inbox.pending = nil
        switch route {
        case .today:
            shell.showTodayFromWidget = true
            mountedTabs.insert(.today); shell.tab = .today
        case .todos:
            shell.showTasksFromWidget = true
            mountedTabs.insert(.todos); shell.tab = .todos
        case .deliveries: showingDeliveries = true
        case .entry: createDraft = EntryDraft(date: .now)
        }
    }

    @State private var createReturn = 0
    @State private var returnToPlus = false
    private func finishQuickAction() {
        guard returnToPlus else { return }
        returnToPlus = false
        if !showIntro && !drawerBlocking && !showingCreate { createReturn &+= 1 }
    }
    private func runPendingCreate() {
        guard let action = pendingCreate else {
            if !showIntro && !drawerBlocking { createReturn &+= 1 }
            return
        }
        pendingCreate = nil
        returnToPlus = true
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
        settleSidebar(open: false)
    }

    /// 弹整屏页 / 版本介绍之前把侧边栏**直接**收掉（不插值）。
    /// 整屏页自己有一段滑入动画，底下再跑一段 reveal 过渡就是两段动画叠在一起，
    /// 收起时还会和 cover 的退场撞，表现成「点任意项就闪一下 / 黑一下」。
    private func closeSidebarForCover() {
        guard shell.sidebarOpen || shell.progress > 0.001 || sidebarDragging || sidebarMounted else { return }
        sidebarDragging = false
        sidebarDragKind = nil
        shell.sidebarOpen = false
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { shell.progress = 0 }
        sidebarUnmount?.cancel()
        sidebarUnmount = nil
        sidebarMounted = false
    }

    /// 版本更新内容：**冷启动满 5 秒**再考虑弹；真正弹之前不写 `seenVersion`。
    ///
    /// 不再用「等入场落定」那一套：那是拿状态和帧数估的，慢机器上估不准。
    /// 保留首页挂载后的介绍等待窗口。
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
        guard !anotherSheetUp, inbox.pending == nil, pendingCreate == nil, !drawerBlocking else { return }
        showIntro = true
    }

    /// 根上是不是还压着别的弹层：根状态（侧边栏弹层 / 整屏页 / 新建菜单…）+ 子页统一登记。
    private var anotherSheetUp: Bool {
        shell.sheet != nil || shell.page != nil
            || showingCreate || createDraft != nil || createTodo
            || createDelivery || showingDeliveries || createAI
            || modalGate.isBusy || sidebarWanted
    }

    /// 弹介绍前的一步落定：只在「现在就能弹」时挂一次 700ms 的等待，再复核一次。
    /// 700ms 长于子页内 460 / 520ms 的「等上一个 sheet 收完再弹」，让子页自己的第二张 sheet 先落地；
    /// 等待期间再被挡住、离前台或已经弹过就取消。取代原来的 600ms × 300 轮询重试。
    private func armIntroPresentation() {
        guard whatsNewArmed, !showIntro, scenePhase == .active, seenVersion != Soda.version else { return }
        guard !anotherSheetUp, inbox.pending == nil, pendingCreate == nil, !drawerBlocking else { return }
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
        HStack(alignment: .top, spacing: 12) {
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
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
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
enum CreateAction: String, CaseIterable, Hashable {
    case entry, todo, delivery, deliveries, ai

    var title: String {
        switch self {
        case .entry: "记一笔"
        case .todo: "添加待办"
        case .delivery: "新增配送"
        case .deliveries: "配送列表"
        case .ai: "AI 中心"
        }
    }

    var symbol: String {
        switch self {
        case .entry: "square.and.pencil"
        case .todo: "checklist"
        case .delivery: "bicycle"
        case .deliveries: "list.bullet.rectangle"
        case .ai: "sparkles"
        }
    }

    var detail: String {
        switch self {
        case .entry: "记录收入或支出"
        case .todo: "安排一件要做的事"
        case .delivery: "填写客户、地址和配送时间"
        case .deliveries: "查看待送和已送达的订单"
        case .ai: "识别小票、查账或分析经营"
        }
    }
}

struct CreateMenuSheet: View {
    let onPick: (CreateAction) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var size
    @AppStorage(PaperPreferences.firstAction) private var preferred = CreateAction.entry.rawValue
    @State private var picked = false
    private var primary: CreateAction { CreateAction(rawValue: preferred) ?? .entry }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("快捷操作").font(PaperType.pageTitle).accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    guard !picked else { return }
                    picked = true
                    dismiss()
                } label: {
                    Image(systemName: "xmark").font(.headline)
                        .frame(width: 44, height: 44)
                        .paperFloat(Circle(), solid: Paper.card, button: true)
                        .contentShape(Circle())
                }.buttonStyle(.pressScale).accessibilityLabel("关闭快捷操作")
            }
            ScrollView {
                VStack(spacing: 12) {
                    actionButton(primary, featured: true)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 240 : 132), spacing: 12)], spacing: 12) {
                        ForEach(CreateAction.allCases.filter { $0 != primary }, id: \.self) { item in
                            actionButton(item, featured: false)
                        }
                    }
                }
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.horizontal, 20).padding(.top, 20)
        .background { PageBackgroundFill().ignoresSafeArea() }
        .presentationDetents(size.isAccessibilitySize ? [.large] : [.height(414), .large])
        .presentationDragIndicator(.visible)
    }

    private func actionButton(_ item: CreateAction, featured: Bool) -> some View {
        Button {
            guard !picked else { return }
            picked = true
            Haptics.tap()
            onPick(item)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: item.symbol).font(.title3.weight(.semibold))
                    .frame(width: 26).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.title).font(featured ? PaperType.pageTitle : PaperType.action)
                    if featured {
                        Text(item.detail).font(.subheadline).foregroundStyle(Paper.onInkSoft)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if featured {
                    Image(systemName: "arrow.up.right").font(.headline)
                        .frame(width: 38, height: 38)
                        .foregroundStyle(Brand.foreground(for: scheme))
                        .background(Brand.tint(for: scheme), in: Circle())
                        .accessibilityHidden(true)
                }
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(featured ? Paper.onInk : Color.primary)
            .padding(.horizontal, SodaSpacing.cardPadding).padding(.vertical, SodaSpacing.actions)
            .frame(maxWidth: .infinity, minHeight: featured ? 96 : 76, alignment: .leading)
            .background(featured ? Paper.ink(for: scheme) : Paper.card, in: RoundedRectangle(cornerRadius: Radius.card))
            .contentShape(RoundedRectangle(cornerRadius: Radius.card))
        }.buttonStyle(.pressScale)
    }
}

// MARK: - Paper bottom navigation

private struct PaperTabDock: View {
    @AccessibilityFocusState private var createFocused: Bool
    @Environment(\.limber) private var limber
    let selected: AppTab
    let expanded: Bool
    let returnFocus: Int
    let quickSource: Namespace.ID
    @Namespace private var dockPill
    let onSelect: (AppTab) -> Void
    let onCreate: () -> Void
    let onRecord: () -> Void
    @Environment(\.colorScheme) private var scheme

    private var palette: ThemePalette { .of(scheme) }
    private var accent: Color { Brand.tint(for: scheme) }

    @Environment(\.paperGlass) private var glass
    @Environment(\.accessibilityReduceMotion) private var dockReduced
    @Environment(\.visualQuality) private var dockQuality
    @ViewBuilder var body: some View {
        if #available(iOS 26.0, *), glass {
            GlassEffectContainer(spacing: 4) { dock }
        } else { dock }
    }
    private var dock: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(AppTab.pages) { tab in
                    Button {
                        onSelect(tab)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 19, weight: selected == tab ? .semibold : .regular))
                                .foregroundStyle(selected == tab ? Brand.foreground(for: scheme) : palette.textSecondary)
                                .background {
                                    if tab == .business {
                                        GeometryReader { proxy in
                                            let frame = proxy.frame(in: .global)
                                            Color.clear
                                                .onAppear { recordTarget(frame) }
                                                .onChange(of: frame) { _, next in recordTarget(next) }
                                        }
                                    }
                                }
                            Text(tab.title)
                                .font(.caption2.weight(selected == tab ? .semibold : .regular))
                                .foregroundStyle(selected == tab ? Brand.foreground(for: scheme) : palette.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .padding(.vertical, 2)
                        .background {
                            if selected == tab {
                                RoundedRectangle(cornerRadius: SodaRadius.inner(outer: Radius.card, padding: SodaSpacing.iconText), style: .continuous)
                                    .fill(accent)
                                    .matchedGeometryEffect(id: "active-tab", in: dockPill)
                                    .allowsHitTesting(false)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel(tab.title)
                    .accessibilityAddTraits(selected == tab ? [.isSelected] : [])
                }
            }
            .animation(dockReduced || !dockQuality.animates ? nil : limber.selection, value: selected)
            .padding(SodaSpacing.iconText)
            .paperFloat(RoundedRectangle(cornerRadius: Radius.card, style: .continuous), solid: palette.surface)

            Image(systemName: "plus")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Brand.foreground(for: scheme))
                    .rotationEffect(.degrees(expanded ? 45 : 0))
                    .animation(dockReduced || !dockQuality.animates ? nil : limber.panel, value: expanded)
                    .frame(width: 54, height: 54)
                    .paperFloat(Circle(), solid: accent, tint: accent, button: true)
                    .studioZone(.plus)
                    .contentShape(Circle())
            .gesture(
                LongPressGesture(minimumDuration: 0.45, maximumDistance: 12)
                    .exclusively(before: TapGesture())
                    .onEnded { result in
                        switch result {
                        case .first(true): onRecord()
                        case .first(false): break
                        case .second: onCreate()
                        }
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onCreate() }
            .accessibilityAction(named: "直接记账") { onRecord() }
            .matchedTransitionSource(id: "new-entry", in: quickSource)
            .accessibilityFocused($createFocused)
            .onChange(of: expanded) { _, up in
                if up { createFocused = false }
            }
            .onChange(of: returnFocus) { _, _ in createFocused = true }
            .accessibilityLabel(expanded ? "收起快捷操作" : "新建")
            .accessibilityHint(expanded ? "返回当前页面" : "打开快捷操作，选择记账、待办、配送或 AI 中心")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("底部导航")
    }

    private func recordTarget(_ frame: CGRect) {
        guard frame.width > 0, frame.height > 0 else { return }
        EntryCelebration.updateTabBarTarget(CGPoint(x: frame.midX, y: frame.midY))
    }
}
