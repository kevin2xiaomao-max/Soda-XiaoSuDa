import SwiftUI
import UIKit

// MARK: - 第二批 Muse 侧栏：浮卡几何 + 系统底栏随卡片一起缩放右移

/// 浮卡的几何：按 `progress`（0 关 / 1 开）连续插值。
///
/// 页面内容（SwiftUI）和系统底栏（UIKit，`TabBarCardSync`）读的是同一份数值：
/// 同一个缩放、同一次右移，所以胶囊 + prominent「＋」圆座和页面是「一个整体」。
struct CardMetrics: Equatable {
    var scale: CGFloat = 1
    /// 向右位移（屏幕点）
    var offsetX: CGFloat = 0
    /// 向下位移（屏幕点）：浮卡终点上下留边与侧栏内容对齐后的垂直中心偏移
    var offsetY: CGFloat = 0
    /// 屏幕上看到的圆角（点）
    var radius: CGFloat = 0
    var shadowRadius: CGFloat = 0
    var shadowY: CGFloat = 0
    var shadowOpacity: Double = 0

    /// 关着的时候（恒等变换）：不裁剪、不投影、不位移
    var isIdentity: Bool {
        abs(scale - 1) < 0.0005 && abs(offsetX) < 0.05 && abs(offsetY) < 0.05
            && radius < 0.01 && shadowOpacity < 0.0005 && shadowRadius < 0.05
    }
}

// MARK: - 浮卡表面（唯一几何来源 + 唯一时间线）

/// 把一张页面内容做成浮层卡：连续圆角 → 柔和阴影 → 缩放 → 右移。
///
/// **这里就是全 App 唯一的几何来源**（整改 2-B）：
/// - 卡片变换（SwiftUI）用 `metrics`；
/// - 系统底栏（UIKit）由 `.background(TabCardHost(card: m))` 拿到**同一个** `metrics`。
///
/// 关键：`MuseCardSurface` 是 `Animatable`。开合动画时 SwiftUI 会**逐帧**插值
/// `animatableData`（= progress）并重新执行 `body`，于是每一帧卡片和底栏都从
/// **同一个插值进度**算出几何——不再有「SwiftUI 弹簧 + UIKit CASpringAnimation」
/// 两条各跑各的时间线（那是中段错位 / 重影的根源）。
///
/// 跟手拖动时（`shell.progress` 被直接写、没有动画），`animatableData` 无插值，
/// 每一帧仍是同一个 progress；松手后 `withAnimation(Motion.sidebar)` 让这一个
/// progress 从当前值弹簧吸附到 0 或 1，卡片与底栏继续逐帧同源。
struct MuseCardSurface<Content: View>: View, Animatable {
    /// 0…1 的开合进度（0 关 / 1 全开）
    var progress: CGFloat
    /// 整窗宽度 W（= shellSize.width）
    var width: CGFloat
    /// 整窗高度 H（= shellSize.height）
    var height: CGFloat
    /// TabView 交给这一页的布局区域尺寸（实测，≈ W × 695：上下被安全区/底栏让开）
    var pageSize: CGSize
    /// 页面布局区域在屏幕里的上边（实测 ≈ 61pt，浮卡要还原到整窗先从这量）
    var pageTop: CGFloat
    /// 侧栏面板宽度
    var sidebarWidth: CGFloat
    /// 打开到底时的卡片缩放（= (H − 上留边 − 下留边) / H，让浮卡上下边与侧栏内容对齐）
    var endScale: CGFloat
    /// 打开到底时浮卡相对屏幕中心的垂直偏移（= (上留边 − 下留边) / 2）
    var endOffsetY: CGFloat
    /// 卡片与侧栏的视觉重叠（≈ 8–12pt）
    var overlap: CGFloat
    let content: Content

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    /// 这一帧的完整几何。公式（整改 2-B）：
    /// `L = sidebarWidth - overlap`
    /// `offsetX = L - W * (1 - scale) / 2`（scale = 1 − (1 − endScale)·p，绕屏幕中心缩放）
    private var metrics: CardMetrics {
        let p = min(max(progress, 0), 1)
        guard p > 0.0001 else { return CardMetrics() }
        let w = width > 0 ? width : 393
        let scale = 1 - (1 - endScale) * p
        let left = sidebarWidth - overlap
        let endOffset = left - w * (1 - endScale) / 2
        return CardMetrics(
            scale: scale,
            offsetX: endOffset * p,
            offsetY: endOffsetY * p,
            // 屏幕上要长到 Radius.card（24）：裁剪发生在缩放之前，所以先除掉 scale
            radius: Radius.card * p / scale,
            shadowRadius: 22 * p,
            shadowY: 9 * p,
            shadowOpacity: 0.18 * Double(p)
        )
    }

    /// 2-C0 根因（实测）：TabView 交给页面的是**安全区内的区域**（375×812 的屏 → 页面只有
    /// 375×695，上让 61、下让 56）。以前直接对页面做 clip/scale，浮卡就是 695 高：
    /// scale 0.92 后上下留白变成 ~89 / ~84，下圆角被底栏吃掉。
    /// 现在：页面内容按原尺寸、原位置放进一张 **整窗（W×H）** 的卡里（页面布局不变），
    /// 圆角/阴影/缩放/右移都作用在整窗卡上，上下留白回到 (H − H·0.92)/2 = 32.5。
    var body: some View {
        let m = metrics
        // 页面内容仍按 TabView 给的尺寸/位置摆（padding 不建立新的容器边界，
        // 页面里的 PageBackgroundFill .ignoresSafeArea 仍能画到整张卡），
        // 外层整窗 frame 才是浮卡的圆角 / 阴影 / 缩放 / 右移的基准。
        let bottomPad = max(height - pageTop - pageSize.height, 0)
        content
            .padding(.top, pageTop)
            .padding(.bottom, bottomPad)
            .frame(width: width, height: height, alignment: .top)
            // 整窗卡底：T1 起和页面同一块令牌页底（浅 #FFFFFF / 深 #0B0F0E）。
            // 页面自己的底只在它 668 高的布局区里画（上下 61 / 83 不留白），
            // 没有这一层，卡顶/卡底的圆角与阴影就没内容可画（真机不可见）。
            .background { PageBackgroundFill() }
            .background(TabCardHost(card: m))
            .clipShape(RoundedRectangle(cornerRadius: m.radius, style: .continuous))
            .shadow(
                color: .black.opacity(m.shadowOpacity),
                radius: m.shadowRadius,
                x: 0,
                y: m.shadowY
            )
            .scaleEffect(m.scale, anchor: .center)
            // y: 整窗卡从屏幕 0 开始（卡片布局起点是页面区域顶部 pageTop），再按终点偏移下移；x: 右移
            .offset(x: m.offsetX, y: m.offsetY - pageTop)
    }
}

// MARK: - 系统底栏同步

/// 把**系统底栏**（液态玻璃胶囊 + prominent「＋」圆座，都装在 `tabBar.superview` 里）
/// 按 `CardMetrics` 做和页面完全相同的变换：绕屏幕中心缩放 s → 右移 offsetX。
///
/// 护栏内做法：TabView 仍然是唯一原生 TabView，底栏还是系统那一份；这里不复制、不自绘、
/// 不整页快照，只给承载底栏的那层 UIKit 视图写 `CALayer.transform`
/// （不碰 `UIView.transform`、不碰任何约束、不碰底栏内部结构与图标）。
/// 页面内容仍只由 `MuseCardSurface`（SwiftUI）变换，所以不会双重变换。
///
/// **为什么写 `CALayer.transform` 而不是 `UIView.transform`（整改 2-B D.5）**：
/// `UIView.transform` 会同时改视图的 frame 参与布局与命中测试，UIKit 会把它重新
/// 摆回 / 影响子视图，且可能触发递归布局；`CALayer.transform` 只作用于渲染，不参与
/// 命中测试。侧栏露出时浮卡（含底栏）整层 `allowsHitTesting(false)`，所以「底栏视觉
/// 位置变了、命中框还在原处」这一点在这里无害；关着时是恒等变换，视觉与命中框一致。
///
/// **时间线**：每次拿到的 `CardMetrics` 已经是这一帧的插值结果（跟手时是手指位移、
/// 松手后是 SwiftUI 弹簧的逐帧插值），所以这里**直接写、不叠任何独立动画**。
@MainActor
final class TabBarCardSync {
    static let shared = TabBarCardSync()

    private var lastCard = CardMetrics()
    /// 底栏原始可交互状态（2-C0）：只在打开态临时关掉，关闭回到恒等变换后恢复
    private var savedBarInteraction: Bool?

    /// SwiftUI 每帧重算 `MuseCardSurface` 都会进来一次：把这一帧的几何直接写到底栏层。
    func sync(card: CardMetrics, window: UIWindow, tbc: UITabBarController?) {
        lastCard = card
        guard let host = chromeHost(tbc) else { return }
        apply(to: host, card: card, window: window)
    }

    /// 布局刷新（UIKit 重摆底栏、安全区变化）时再算一遍；模型值不变就什么都不做，不打断动画
    func reapply(window: UIWindow, tbc: UITabBarController?) {
        guard let host = chromeHost(tbc) else { return }
        apply(to: host, card: lastCard, window: window)
    }

    /// 承载底栏胶囊和「＋」圆座的那一层：`tabBar.superview`（且不能是整个 TabView 的根，
    /// 否则会把页面内容也一起变换一次）。找不到就退回 tabBar 本体。
    private func chromeHost(_ tbc: UITabBarController?) -> UIView? {
        guard let tbc else { return nil }
        if let host = tbc.tabBar.superview, host !== tbc.view { return host }
        return tbc.tabBar
    }

    private func apply(to view: UIView, card: CardMetrics, window: UIWindow) {
        guard let superview = view.superview else { return }
        // 卡片在 SwiftUI 里是「以屏幕中心为锚 scaleEffect，再 offset(x:)」
        let c = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        let cSuper = superview.convert(c, from: nil)
        let aSuper = superview.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), from: view)
        let s = card.scale
        var t = CATransform3DIdentity
        t.m11 = s
        t.m22 = s
        // 真机实测（iOS 27）：底栏承载层把线性缩放只算一次，但 `m41/m42` 的位移会在缩放后的坐标系里再乘一次 s
        // （实测有效位置 = s·原点 + s·写入位移）。把期望位移先除掉 s 再写，
        // 底栏才能和卡片落在同一个屏幕坐标：终点左缘 = 浮卡左缘（sidebarWidth − overlap）。
        let unscale = s > 0.01 ? 1 / s : 1
        t.m41 = ((1 - s) * (cSuper.x - aSuper.x) + card.offsetX) * unscale
        t.m42 = ((1 - s) * (cSuper.y - aSuper.y) + card.offsetY) * unscale
        write(t, to: view.layer)
        // 2-C0：打开态（非恒等变换）时临时关掉**底栏本体**（胶囊 + ＋圆座都装在 UITabBar 里）
        // 的交互。`CALayer.transform` 只作用于渲染、不参与命中测试，底栏旧命中框仍在原处；
        // 侧栏沉底后那里正好是菜单区域，双重保障它不会抢菜单的点击。
        // 关闭回到恒等变换（isIdentity）后恢复原值，命中准确。
        // 只动 UITabBar，不碰承载层（`_UITouchPassthroughView` 本来就是 passthrough）。
        let bar: UIView = (view as? UITabBar) ?? view.subviews.first(where: { $0 is UITabBar }) ?? view
        if savedBarInteraction == nil { savedBarInteraction = bar.isUserInteractionEnabled }
        let target = card.isIdentity ? (savedBarInteraction ?? true) : false
        if bar.isUserInteractionEnabled != target {
            bar.isUserInteractionEnabled = target
        }
    }

    private func write(_ target: CATransform3D, to layer: CALayer) {
        // 已是目标值就不写，避免无谓重绘；其余情况在无隐式动画的事务里直接写模型值
        if CATransform3DEqualToTransform(layer.transform, target) { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = target
        CATransaction.commit()
    }
}

// MARK: - 探针（挂在每页内容的背景里）

/// 挂在每个 Tab 页面背景里的探针。做三件事：
///
/// 1. **清底色**：页面 hosting 视图和承载 Tab 的容器都铺着 `systemBackground`，
///    清成透明，卡片圆角外（左边缝隙、上下边、四角）才露得出下面的主题 Paper 底色。
/// 2. **找底栏**：找到承载本页的 `UITabBarController`，交给 `TabBarCardSync` 让底栏跟着卡片走。
/// 3. **报几何**：把 `MuseCardSurface` 这一帧的 `CardMetrics` 转交给 `TabBarCardSync`。
///
/// 卡片本身的缩放 / 右移 / 连续圆角 / 阴影只在 `MuseCardSurface` 做一份。
struct TabCardHost: UIViewRepresentable {
    var card: CardMetrics

    func makeUIView(context: Context) -> UIView { ProbeView() }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let probe = uiView as? ProbeView else { return }
        probe.update(card: card)
    }

    final class ProbeView: UIView {
        private var card = CardMetrics()
        private var cachedTBC: UITabBarController?
        private var backgroundsCleared = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            cachedTBC = nil
            backgroundsCleared = false
            refresh()
            DispatchQueue.main.async { [weak self] in self?.refresh() }
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            guard superview != nil else { return }
            cachedTBC = nil
            backgroundsCleared = false
            refresh()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let window else { return }
            ensureBackgroundsCleared()
            TabBarCardSync.shared.reapply(window: window, tbc: tabBarController())
        }

        /// 每帧（跟手 / 弹簧插值）都进来一次：只写这一帧的几何，不重复找层级 / 清底色
        func update(card: CardMetrics) {
            self.card = card
            guard let window else { return }
            ensureBackgroundsCleared()
            TabBarCardSync.shared.sync(card: card, window: window, tbc: tabBarController())
        }

        private func refresh() {
            guard let window else { return }
            ensureBackgroundsCleared()
            TabBarCardSync.shared.sync(card: card, window: window, tbc: tabBarController())
        }

        /// 只在挂载 / 层级变化时找一次，动画期间每帧都复用，避免逐帧遍历祖先
        private func tabBarController() -> UITabBarController? {
            if let cached = cachedTBC { return cached }
            let found = findTabBarController()
            cachedTBC = found
            return found
        }

        /// 清底色也只在挂载后清一次；`didMoveToWindow` / `didMoveToSuperview` 会重置标记
        private func ensureBackgroundsCleared() {
            guard !backgroundsCleared else { return }
            clearHostBackgrounds()
            backgroundsCleared = true
        }

        /// 清掉「页面 hosting 视图」和「Tab 容器」这两块的系统底色（再往上不碰）
        private func clearHostBackgrounds() {
            var cur: UIView? = superview
            var depth = 0
            while let view = cur, depth < 12 {
                let name = String(describing: type(of: view))
                if name.hasPrefix("_UIHostingView") || name == "UILayoutContainerView" {
                    if let bg = view.backgroundColor, bg != .clear {
                        view.backgroundColor = .clear
                        view.isOpaque = false
                    }
                }
                cur = view.superview
                depth += 1
            }
        }

        /// 沿祖先找 `UITabBarController`（`UILayoutContainerView` 的 next 就是它）；
        /// 找不到再从窗口 root 的控制器树里找一次
        private func findTabBarController() -> UITabBarController? {
            var cur: UIView? = superview
            var depth = 0
            while let view = cur, depth < 12 {
                if let tbc = view.next as? UITabBarController { return tbc }
                cur = view.superview
                depth += 1
            }
            guard let root = window?.rootViewController else { return nil }
            return Self.findTabBarController(in: root)
        }

        private static func findTabBarController(in controller: UIViewController?) -> UITabBarController? {
            guard let controller else { return nil }
            if let tbc = controller as? UITabBarController { return tbc }
            for child in controller.children {
                if let found = findTabBarController(in: child) { return found }
            }
            return findTabBarController(in: controller.presentedViewController)
        }
    }
}
