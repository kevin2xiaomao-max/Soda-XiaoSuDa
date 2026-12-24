import SwiftUI

/// 全 App 统一的动效参数：spring response 0.35 / damping 0.95。
/// 开启「减弱动态效果」时一律退回无动画或淡入淡出，不做位移。
enum Motion {
    // 只驱动本地控件。不要把 spring 放在整页或数据事务上。
    static let selection = Animation.spring(response: 0.26, dampingFraction: 0.90)
    static let revealDetail = Animation.spring(response: 0.31, dampingFraction: 0.94)
    static func contact(_ down: Bool) -> Animation {
        down ? .easeOut(duration: 0.085) : .spring(response: 0.23, dampingFraction: 1)
    }

    /// 主滑动（底栏胶囊、周条选中块、列表增删、行移动到别的分组）
    static let spring = Animation.spring(response: 0.35, dampingFraction: 0.95)
    /// 按钮按压回弹：和主滑动同一套参数（response 0.35 / damping 0.95）
    static let pressAnimation = Animation.spring(response: 0.35, dampingFraction: 0.95)
    /// 勾选描绘：0.25 秒画完对勾
    static let check = Animation.easeOut(duration: 0.25)
    /// 状态胶囊成形：颜色、文字、宽度一起变（统一用 response 0.35 / damping 0.95）
    static let morph = Animation.spring(response: 0.35, dampingFraction: 0.95)
    /// 减弱动效时的替代：只淡入淡出
    static let fade = Animation.easeInOut(duration: 0.18)

    /// 第 18 轮借来的三处动效（Kites 展开、Sipwave 飞行、Add money 键盘）统一用这一档：
    /// response 0.4 / damping 0.94 —— 比主弹簧慢一点、回弹更明显，但不晃
    static let snappy = Animation.spring(response: 0.4, dampingFraction: 0.94)

    /// 同一档弹簧；减弱动效时退回 0.18s 淡变，位移一律不做
    static func snappy(_ reduce: Bool) -> Animation? { reduce ? fade : snappy }

    /// 第 24 轮客户卡形变（排配送原地变身）：response 0.45 / damping 0.94
    /// 卡片整体高度跟着变，回弹收着，才不会把卡里的文字炒成一团
    static let cardMorph = Animation.spring(response: 0.45, dampingFraction: 0.94)

    /// 同上；减弱动效时只淡入淡出
    static func cardMorph(_ reduce: Bool) -> Animation? { reduce ? fade : cardMorph }

    /// 滑动类动画：减弱动效时返回 nil——位移、尺寸一律不插值，avoid 让胶囊“慢慢滑过去”
    static func slide(_ reduce: Bool) -> Animation? { reduce ? nil : spring }

    /// 列表增删、换分组的动画（减弱动效时不插值，直接重排）
    static func rows(_ reduce: Bool) -> Animation? { reduce ? nil : spring }

    /// 只淡入淡出的场合（弹层、页面切换）：减弱动效时仍保留 0.18s 淡变，只有透明度在变
    static func present(_ reduce: Bool) -> Animation? { reduce ? fade : spring }

    /// 第二批 Muse 侧栏开合：0.35 / 0.86。弹得紧、回弹收着，整页缩成浮卡时跟手自然。
    /// UIKit 那边底栏的 `CASpringAnimation` 读同一组数值（`TabBarCardSync`），
    /// 两边同一条曲线，底栏才会和卡片同起同落。
    static let sidebarResponse: Double = 0.30
    static let sidebarDamping: Double = 0.86
    static let sidebar = Animation.timingCurve(0.22, 0.78, 0.24, 1, duration: sidebarResponse)
    static func sidebar(_ reduce: Bool) -> Animation? { reduce ? fade : sidebar }

    /// 纯缩放类动画：减弱动效时干脆不做
    static func scale(_ reduce: Bool) -> Animation? { reduce ? nil : pressAnimation }

    /// 状态胶囊形变：减弱动效时直接切换，不插值
    static func pill(_ reduce: Bool) -> Animation? { reduce ? nil : morph }

    /// 减弱动效时位移归零，只留淡入
    static func shift(_ reduce: Bool, _ value: CGFloat) -> CGFloat { reduce ? 0 : value }
}

/// 普通按钮轻微按压、快速无弹跳恢复；减弱动效时不缩放。
/// 替代 `.plain`：不带系统高亮，只有这一点缩放
struct PressScaleStyle: ButtonStyle {
    @Environment(\.limber) private var limber
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.visualQuality) private var pressQuality
    var scale: CGFloat = 0.98

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion && pressQuality.animates ? scale : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(reduceMotion || !pressQuality.animates ? nil : limber.press(configuration.isPressed), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressScaleStyle {
    static var pressScale: PressScaleStyle { PressScaleStyle() }
}

/// 强调按钮沿用更深的按压幅度，回位与普通按钮一致。
struct SnappyPressStyle: ButtonStyle {
    @Environment(\.limber) private var limber
    @Environment(\.visualQuality) private var pressQuality
    var scale: CGFloat = 0.965

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion && pressQuality.animates ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(reduceMotion || !pressQuality.animates ? nil : limber.press(configuration.isPressed), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == SnappyPressStyle {
    static var snappyPress: SnappyPressStyle { SnappyPressStyle() }
}

// MARK: - 勾选框

/// 对勾的路径，配合 trim 做 0 → 1 的描绘
struct CheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        path.move(to: CGPoint(x: width * 0.27, y: height * 0.53))
        path.addLine(to: CGPoint(x: width * 0.44, y: height * 0.69))
        path.addLine(to: CGPoint(x: width * 0.74, y: height * 0.33))
        return path
    }
}

/// 待办圆圈的语气：逾期橙、今天墨、以后灰，完成是绿底白勾
enum CheckTone {
    case done
    case overdue
    case today
    case later
}

/// 圆圈颜色只看日子：过期了才发橙，今天用墨色（最确定的那一天），以后全灰
extension TodoItem {
    var checkTone: CheckTone {
        if isDone { return .done }
        if overdueDays != nil { return .overdue }
        if let dueDate, Calendar.current.isDateInToday(dueDate) { return .today }
        return .later
    }
}

/// Real completion state drives a single local transition. No particles, delays or extra haptics.
struct CheckCircle: View {
    let isDone: Bool
    var tone: CheckTone = .later
    var size: CGFloat = 23
    @Environment(\.limber) private var limber
    @Environment(\.colorScheme) private var scheme

    private var ringColor: Color {
        switch tone {
        case .done: Success.ink
        case .overdue: Warning.color
        case .today: Color.primary
        case .later: Ink.tertiary
        }
    }

    var body: some View {
        ZStack {
            Circle().strokeBorder(ringColor, lineWidth: 2.25)
            Circle()
                .fill(Success.ink)
                .opacity(isDone ? 1 : 0)
            CheckmarkShape()
                .trim(from: 0, to: isDone ? 1 : 0)
                .stroke(scheme == .dark ? Color.black : Color.white, style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round))
                .opacity(isDone ? 1 : 0)
        }
        .frame(width: size, height: size)
        .animation(limber.feedback, value: isDone)
        .animation(limber.feedback, value: tone)
        .accessibilityHidden(true)
    }
}

// MARK: - 空状态

/// 空状态图标静止，避免持续动画占用资源。
/// 用自己画的版本而不是 ContentUnavailableView：系统的图标碰不到，呼吸不了
struct EmptyStateView<Actions: View>: View {
    let icon: String
    let title: String
    var message: String? = nil
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(Ink.secondary)
                .accessibilityHidden(true)
                .padding(.bottom, 2)

            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)

            if let message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            actions()
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 24)
    }
}

extension EmptyStateView where Actions == EmptyView {
    init(icon: String, title: String, message: String? = nil) {
        self.init(icon: icon, title: title, message: message) { EmptyView() }
    }
}


extension View {
    func numericRoll(_ value: Double, reduceMotion: Bool) -> some View {
        modifier(NumericRollModifier(value: value, reduceMotion: reduceMotion))
    }
}

private struct NumericRollModifier: ViewModifier {
    let value: Double
    let reduceMotion: Bool

    @Environment(\.visualQuality) private var quality
    @Environment(\.limber) private var limber

    private var still: Bool { reduceMotion || !quality.animates }

    func body(content: Content) -> some View {
        content
            .contentTransition(still ? .identity : .numericText(value: value))
            .animation(still ? nil : limber.numeric, value: value)
    }
}

// MARK: - 页面进场

/// Tab 切换的淡入 + 上移 8pt 在 ContentView 里做；这里给「列表行里放不下 transition」的地方用：
/// 自己把内容从下方 22pt 处滑上来 + 淡入（Form/List 的 row transition 只会交叉淡变，不动位置）
struct CardSlideIn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : Motion.shift(reduceMotion, 22))
            .onAppear {
                withAnimation(Motion.present(reduceMotion)) { shown = true }
            }
    }
}

extension View {
    /// 卡片从底部滑入 + 淡入；减弱动效时只淡入
    func cardSlideIn() -> some View { modifier(CardSlideIn()) }
}

// MARK: - 卡片错峰入场（Habit tracker 的牌子感）

extension Motion {
    /// 卡片入场错峰最多四档。
    static let staggerStep: Double = 0.035
}

/// 卡片淡入并上移 8pt，最多等待 140ms。
/// 由页面上**一个** `appeared` 驱动（不是每张卡自己 onAppear）：
/// 滚到下面的卡时动画早跑完了，不会在滚动中一卡一卡地补播——连点切页也不排队。
/// 减弱动效 / 省电档直接呈现。
struct StaggeredEntrance: ViewModifier {
    let index: Int
    let appeared: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    private var still: Bool { reduceMotion || !quality.animates }

    func body(content: Content) -> some View {
        content
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || still ? 0 : 8)
            .animation(
                still ? nil : Animation.easeOut(duration: 0.22)
                    .delay(Double(min(index, 4)) * Motion.staggerStep),
                value: appeared
            )
    }
}

extension View {
    /// 按 index 错峰上滑入场（35ms 一档）
    func stagedEntrance(_ index: Int, appeared: Bool) -> some View {
        modifier(StaggeredEntrance(index: index, appeared: appeared))
    }
}
