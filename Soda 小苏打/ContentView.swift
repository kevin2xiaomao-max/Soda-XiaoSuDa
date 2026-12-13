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
    /// 到点时根上还有别的弹层，弹不进去：这一条在后面盯着，等它们收完再弹
    @State private var introRetry: Task<Void, Never>?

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

    private let sidebarWidth: CGFloat = 300
    /// 只有从屏幕最左这一小条起手才算「边缘滑出」：
    /// 周条、趋势图这些横滑区域就算贴着左边，手也不是从边缘起手的，不会误触
    private let edgeBand: CGFloat = 26

    var body: some View {
        ZStack {
            // 最底下只垫一块**便宜**的底（一条渐变，不是整张壁纸）：
            // 所有页面自己都会铺满整屏，这一层是给安全区外那几帧的兜底，颜色永远和首页同一族。
            WallpaperPlateView(light: scheme != .dark)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            // 首页：**平铺**。不缩放、不位移、不裁切、不投影——
            // 侧边栏不是「把卡推开露出来」，而是直接盖在页面上的一层（`sidebarStage`）。
            homeCard

            // 侧边栏：平铺盖在页面上（左 300 一列 + 右边一片压暗），逐项可点
            sidebarStage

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
        // 版本更新内容：这一版第一次开启弹一次墨绿介绍页。冷启动满 3 秒之后才弹，
        // 而且弹之前就先把版本号落下来：这一下真崩了，下次也不会再弹同一张。
        .sheet(isPresented: $showIntro, onDismiss: { seenVersion = Soda.version }) {
            IntroView {
                seenVersion = Soda.version
                showIntro = false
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
            presentWhatsNewIfReady()
            // 晨报 / 漏月 / 节日这几件跟着 `BriefSyncView` 自己走（它自己也听着 scenePhase）
        }
        // 手势被系统收回（滚动视图抢走触摸等）时 onEnded 不会来：
        // sidebarGestureLive 自动回到 false，在这里补一次吸附
        // 切 Tab 就是换页面：正在读的那段不跟过去
        .onChange(of: shell.tab) { _, _ in
            VoiceReader.shared.stop()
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

    /// 首页：就是那四页本身，**没有任何变换**。
    /// 以前它整体缩放 + 右移 + 切角 + 投影，像一张浮在侧边栏上的卡：
    /// 那一层变换让系统把底栏在变换层里画两遍（屏上叠字），命中区也老算歪，
    /// 侧边栏的每一行都点不到。现在侧边栏直接盖在上面，卡不再动。
    private var homeCard: some View {
        pageStack
            // 落账的一瞬整页轻模糊一下：注意力交给那张小卡
            .blur(radius: celebration.stage == .counting ? 2.5 : 0)
            .animation(.easeOut(duration: 0.22), value: celebration.stage == .counting)
            .simultaneousGesture(openDrag)
            // 侧边栏开着时页面不再接手势：右边那片压暗层管「点一下收」
            .allowsHitTesting(reveal < 0.999)
    }

    /// 侧边栏这一层：**平铺覆盖**在页面上，不缩放、不裁切、不投影。
    ///
    /// 左边一列是菜单（宽 300，跟着进度从左侧滑进来），右边一片压暗、点一下收。
    /// 菜单画在压暗层**之上**，所以每一行都点得到（以前首页卡在最上面，命中区被它抢走）。
    /// 颜色跟主题走：浅色暖白面板 + 墨绿深字，深色深墨绿面板 + 白字（`SidebarView` 里取）。
    ///
    /// **关着时不建菜单**：`SidebarView` 有两条 @Query、每行一个 GeometryReader。
    /// 冷启动第一帧把它建出来就白多一次全表查询 + 一整套测量。
    private var sidebarStage: some View {
        ZStack(alignment: .leading) {
            if sidebarMounted {
                // 右边那一片：压暗 + 点一下收（左边整列让给菜单）
                Color.black.opacity((scheme == .dark ? 0.36 : 0.20) * Double(reveal))
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture(perform: closeSidebar)
                    .accessibilityLabel("收起侧边栏")
                    .accessibilityAddTraits(.isButton)
                    .opacity(reveal > 0.001 ? 1 : 0)

                SidebarView(onClose: closeSidebar)
                    .frame(width: sidebarWidth)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .offset(x: -sidebarWidth * (1 - reveal))
            }
        }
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

    /// 松手和「被打断」共用：过半或甩得够快就完成，否则弹回。
    /// 幂等：sidebarDragging 为 false 时什么都不做，避免 onEnded 和兜底各吸一次
    private func finishSidebarDrag() {
        guard sidebarDragging else { return }
        sidebarDragging = false
        let dragged = sidebarDragX
        defer {
            sidebarDragX = 0
            sidebarProjection = 0
        }

        // 减弱动效：拖动时没有跟手位移，用拖了多远来判过不过半
        if reduceMotion {
            let open = shell.sidebarOpen
                ? dragged > -sidebarWidth / 2
                : dragged > sidebarWidth / 2
            settleSidebar(open: open)
            return
        }

        let fling = sidebarProjection / sidebarWidth
        let open: Bool = shell.sidebarOpen
            ? (shell.progress > 0.5 && fling > -0.6)
            : (shell.progress > 0.5 || fling > 0.6)
        settleSidebar(open: open)
    }

    private func settleSidebar(open: Bool) {
        if open {
            shell.sidebarOpen = true
            withAnimation(Motion.present(reduceMotion)) { shell.progress = 1 }
        } else {
            withAnimation(Motion.present(reduceMotion)) { shell.progress = 0 }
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
    /// 内存峰值白白翻倍。（第 63 轮：今天页的底改回 `WallpaperBackground()`——
    /// 先铺墨绿/纸面，壁纸放行之后再淡入，两层不同时画。）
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
        .tint(Brand.color)
        .onChange(of: shell.tab) { _, tab in
            mountedTabs.insert(tab)
        }
        .overlay(alignment: .bottomTrailing) { createButton }
    }

    @ViewBuilder
    private func pageGate(_ page: AppTab) -> some View {
        if mountedTabs.contains(page) {
            pageContent(page)
                // 给右下角那颗「＋」让出一条：内容到底就停，不会钻到圆钮、也不会被它盖住一个箭头
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Color.clear
                        .frame(height: 62)
                        .allowsHitTesting(false)
                }
                // 底栏是系统的液态玻璃，本来就透字。垫一层**和主题同色**的渐变，
                // 正文滚到它后面时是渐隐，而不是硬邦邦地从胶囊里穿过去（也不改底栏材质）。
                .overlay(alignment: .bottom) { tabBarScrim }
        } else {
            // 还没打开过的页：只画一块主题底，不建视图、不查账本。
            // 切过来时先看到的是同一块墨绿 / 暖白，不会闪一下系统白底。
            WallpaperPlateView(light: scheme != .dark)
                .ignoresSafeArea()
        }
    }

    /// 底栏底下那层同色渐变：深色深墨绿、浅色暖白，往上渐隐到透明。
    /// 放在每页内容的**前景**（底栏之下）：透字仍然透，但字到胶囊那一段已经落进底色里。
    private var tabBarScrim: some View {
        LinearGradient(
            stops: [
                .init(color: Paper.background.opacity(0), location: 0),
                .init(color: Paper.background.opacity(0.55), location: 0.55),
                .init(color: Paper.background.opacity(0.88), location: 1)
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

    private var createButton: some View {
        Button {
            Haptics.tap()
            showingCreate = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(scheme == .dark ? Color(rgb: 0x06251A) : .white)
                .frame(width: 52, height: 52)
                .background {
                    ZStack {
                        Circle().fill(Brand.color)
                        Circle().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75)
                    }
                }
                .contentShape(Circle())
                .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("新建")
        // 底栏是系统的悬浮胶囊（高约 54、再让出小白条）：抬到它上面 10pt，不遮四个 Tab
        .padding(.trailing, 18)
        .padding(.bottom, 69)
        .opacity(reveal > 0.001 ? 0 : 1)
        .allowsHitTesting(reveal < 0.001)
    }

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
        withAnimation(Motion.present(reduceMotion)) {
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

    /// 版本更新内容：**冷启动满 5 秒**再考虑弹，而且**先把版本号记下来再弹**。
    ///
    /// 不再用「等入场落定」那一套：那是拿状态和帧数估的，慢机器上估不准。
    /// 5 秒 > 开屏 1.5s + 发牌 1s + 壁纸淡入 + 晨报重排，时间上一定在全部落定之后；
    /// 而且不看 `LaunchDeal` 任何状态，开屏被点跳过 / 被系统拖慢都不影响。
    /// 先写 seenVersion 再拉 sheet：这一下真崩了，下次启动也不会再弹同一张（不会死循环）。
    private func scheduleWhatsNew() {
        guard seenVersion != Soda.version, introTask == nil else { return }
        introTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            whatsNewArmed = true
            presentWhatsNewIfReady()
        }
    }

    /// 只在前台、开屏退完、已满启动 5 秒之后才弹；**确实要弹了才落版本号**。
    private func presentWhatsNewIfReady() {
        guard whatsNewArmed, !showIntro, scenePhase == .active else { return }
        guard seenVersion != Soda.version else { return }
        // 根上还有别的弹层开着（刚刚点了＋→记一笔、或者备忘整屏页）：
        // 这上面再拉一张 sheet 弹不出来，会被系统静默丢掉——那时要是已经把版本号写掉，
        // 这一版的介绍就永远看不到了。所以先不写，等它收完再弹。
        guard !anotherSheetUp else {
            armIntroRetry()
            return
        }
        // 先记下「这一版看过了」再弹：立即崩也不会下次再弹
        seenVersion = Soda.version
        showIntro = true
    }

    /// 根上是不是还压着别的弹层（侧边栏那几张、新建菜单、备忘整屏页…）：
    /// 有的话版本更新页就不能拉，否则被丢。
    private var anotherSheetUp: Bool {
        shell.sheet != nil || shell.page != nil
            || showingCreate || createDraft != nil || createTodo
            || createDelivery || showingDeliveries || createAI
    }

    /// 被别的弹层挡住的版本更新：每 0.6 秒看一次，等它们收掉、人还在前台就弹。
    /// 最多盯 3 分钟；没等到就算了，**不写版本号**，下次启动还会再试。
    private func armIntroRetry() {
        guard introRetry == nil else { return }
        introRetry = Task { @MainActor in
            for _ in 0..<300 {
                try? await Task.sleep(for: .milliseconds(600))
                if Task.isCancelled { break }
                if showIntro || seenVersion == Soda.version { break }
                guard whatsNewArmed, scenePhase == .active, !anotherSheetUp else { continue }
                seenVersion = Soda.version
                showIntro = true
                break
            }
            introRetry = nil
        }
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
