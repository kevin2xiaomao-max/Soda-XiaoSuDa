import SwiftUI

// MARK: - 视觉效果三档（设置 → 视觉效果）

/// 全 App 的视觉「档位」。默认完整；省电档把玻璃卡换成实色 Paper.card，并停掉一切动效。
///
/// - `full`：玻璃卡 + 收款大卡的静态高光 + 水面微波 + 数字滚动
/// - `lite`：玻璃卡和动画照旧，只关掉卡面静态高光（旧设备、看着晃眼的场合）
/// - `economy`：实色卡、水面静止、数字不滚（省电、发热）
///
/// 系统级的「减弱动态效果」始终优先：开了它，位移/循环动画一律让路，和档位无关。
enum VisualQuality: String, CaseIterable, Identifiable {
    case full
    case lite
    case economy

    var id: String { rawValue }

    /// UserDefaults / @AppStorage 的键
    static let key = "visualQuality"

    var title: String {
        switch self {
        case .full: "完整"
        case .lite: "精简"
        case .economy: "省电"
        }
    }

    var caption: String {
        switch self {
        case .full: "玻璃卡、收款大卡的静态高光、水面微波，全开。"
        case .lite: "玻璃卡和动画照旧，只关掉收款大卡的静态高光。"
        case .economy: "卡片换成实色，水面和数字都不动，最省电。"
        }
    }

    /// 玻璃卡（省电档换成 Paper.card 实色卡）
    var usesGlass: Bool { self != .economy }
    /// 收款大卡的静态高光（只有完整档给）。
    /// 旧键 `visualQuality` 的只读映射不动：名字沿用 `usesTilt`，2-C1 起它控制的是
    /// 固定角度的静态高光（C 方案），不再读陀螺仪。
    var usesTilt: Bool { self == .full }
    /// 水面、数字滚动这类持续/位移动画
    var animates: Bool { self != .economy }
}

private struct VisualQualityKey: EnvironmentKey {
    static let defaultValue: VisualQuality = .full
}

extension EnvironmentValues {
    /// 由 App 根节点注入；玻璃卡、收款大卡的静态高光、卡内水位都认它
    var visualQuality: VisualQuality {
        get { self[VisualQualityKey.self] }
        set { self[VisualQualityKey.self] = newValue }
    }
}

extension Motion {
    /// 新加的效果统一走这里：省电档一律不插值
    static func fx(_ animation: Animation?, _ quality: VisualQuality) -> Animation? {
        quality.animates ? animation : nil
    }
}

extension View {
    /// 新加的效果共用的「能不能动」判断：省电档或减弱动效都算静止
    func effectsStill(reduceMotion: Bool, quality: VisualQuality) -> Bool {
        reduceMotion || !quality.animates
    }
}

// MARK: - 收款大卡的静态高光（2-C1 用户裁决：C 方案）

/// 收款大卡上的一抹静态高光：固定角度、低强度、永远不动。
///
/// 原来那道跟着陀螺仪滑动的斜向亮带（连同 `DeviceTilt` 的 `CMMotionManager` 传感器监听）
/// 已整段删除；这里只剩一层固定柔光：
/// - 方向固定（左上 → 右下），不读任何传感器、不引用 CoreMotion、不做任何动画；
/// - 浅色峰值 0.34 的白：从左上角起、到卡面对角线 46% 之前就收干净。白叠白在纯白实色卡上
///   几乎看不见，不破坏白底；另在底缘压 0.022 的近白白灰，让纯白卡也有一点点体积；
/// - 深色峰值 0.10（旧动态亮带是 0.16）：只给卡面一点层次，压在文字与金额下面，不抢字；
/// - 不形成横穿卡面的亮带（无对称明暗条），也不改材质本身。
struct HeroSpecular: View {
    var dark: Bool

    /// 左上柔光峰值：深 0.10 / 浅 0.34
    private var peak: Double { dark ? 0.10 : 0.34 }
    /// 浅色卡底缘那一层几乎不可见的冷灰（深色不需要）
    private var shade: Double { dark ? 0 : 0.022 }

    var body: some View {
        ZStack {
            // 固定角度（左上 → 右下）：只占左上那一段，不是一条横穿卡面的亮带
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(peak), location: 0),
                    .init(color: .white.opacity(peak * 0.42), location: 0.16),
                    .init(color: .white.opacity(0), location: 0.46),
                    .init(color: .white.opacity(0), location: 1)
                ],
                startPoint: .init(x: 0.14, y: 0),
                endPoint: .init(x: 0.72, y: 0.92)
            )

            if !dark {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0), location: 0.60),
                        .init(color: .black.opacity(shade), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }
}

/// 静态高光层：不读传感器、不启监听、不做动画。
/// 档位照旧：只有完整档才画；精简 / 省电档与「减弱动态效果」下整层不画。
private struct HeroSpecularLayer: View {
    var radius: CGFloat

    @Environment(\.visualQuality) private var quality
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private var active: Bool { quality.usesTilt && !reduceMotion }

    var body: some View {
        ZStack {
            if active {
                HeroSpecular(dark: scheme == .dark)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// 重点卡（收款大卡）：主题材质 + 一层固定角度的静态高光（方案 C，已不读陀螺仪）。
    /// 高光画在材质**之上**、内容**之下**——字和数字永远压在干净的那一层上。
    func heroCard(radius: CGFloat = Radius.card) -> some View {
        background { PaperHeroSurface(radius: radius) }
    }
}

private struct PaperHeroSurface: View {
    var radius: CGFloat
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Paper.ink(for: scheme))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Paper.inkLine, lineWidth: 1)
            }
    }
}

// MARK: - 卡内水位（预算卡）

/// 液面：从卡片底部涨上来，顶边是一条正弦波。
/// `level` 就是已花比例（超 1 按满格算），`phase` 让波峰向右走。
struct WaterWaveShape: Shape {
    var level: Double
    var phase: CGFloat
    var amplitude: CGFloat = 2.2

    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(level, phase) }
        set {
            level = newValue.first
            phase = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let clamped = min(max(level, 0), 1)
        let surface = rect.maxY - rect.height * clamped
        let steps = 24

        path.move(to: CGPoint(x: rect.minX, y: surface))
        for step in 0...steps {
            let t = CGFloat(step) / CGFloat(steps)
            let y = surface + sin(t * .pi * 2 + phase) * amplitude
            path.addLine(to: CGPoint(x: rect.minX + rect.width * t, y: y))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// 只画水面那一条线（不描边、不封口），压在液面上当波峰
struct WaterCrestShape: Shape {
    var level: Double
    var phase: CGFloat
    var amplitude: CGFloat = 2.2

    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(level, phase) }
        set {
            level = newValue.first
            phase = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let clamped = min(max(level, 0), 1)
        let surface = rect.maxY - rect.height * clamped
        let steps = 24

        path.move(to: CGPoint(x: rect.minX, y: surface + sin(phase) * amplitude))
        for step in 1...steps {
            let t = CGFloat(step) / CGFloat(steps)
            let y = surface + sin(t * .pi * 2 + phase) * amplitude
            path.addLine(to: CGPoint(x: rect.minX + rect.width * t, y: y))
        }
        return path
    }
}

/// 卡内水位层：液面高度 = `level`（已花比例）。
/// 盖在玻璃上、文字下，浓度压得很低——正文黑字、次要墨、三级墨都仍各自 ≥4.5:1。
/// 波浪用 `TimelineView` 自己算相位：省电档 / 减弱动效直接暂停，一帧都不重画。
/// **超支不把液面染成警示色**：深色下那是一片金棕，整张卡跟着变色。
struct CardLiquidLevel: View {
    var level: Double
    var warn: Bool
    var radius: CGFloat = Radius.card

    @Environment(\.visualQuality) private var quality
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private var still: Bool { reduceMotion || !quality.animates }

    /// 液面颜色：正常是品牌绿；**超支不再铺一层彩色**。
    /// 深色下把警示色 26% 铺满黑玻璃，整张卡就是一块金棕色（用户点名的那张预算卡），
    /// 所以超支时液面走中性灰——只保留「水位到顶」的体积感，
    /// 告警交给顶上那条细线和状态胶囊，不铺大面积色块。
    private var tint: Color { warn ? Color(uiColor: .secondaryLabel) : Brand.color }
    private var crestColor: Color { warn ? Warning.color : Brand.color }
    private var fillOpacity: Double {
        if warn { return scheme == .dark ? 0.16 : 0.10 }
        return scheme == .dark ? 0.26 : 0.16
    }
    private var crestOpacity: Double { scheme == .dark ? 0.55 : 0.36 }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: true)) { _ in
            let phase: CGFloat = 0

            ZStack {
                WaterWaveShape(level: level, phase: phase, amplitude: 2.2)
                    .fill(tint.opacity(fillOpacity))

                WaterCrestShape(level: level, phase: phase + .pi * 0.85, amplitude: 2.2)
                    .stroke(crestColor.opacity(crestOpacity), lineWidth: 1)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// 带水位的卡（预算卡）：玻璃底下垫一层液面；超支只给细线告警，不铺色
    func liquidCard(
        level: Double,
        warn: Bool,
        strength: GlassStrength = .light,
        radius: CGFloat = Radius.card
    ) -> some View {
        background {
            ZStack {
                // T2：走统一材质入口，角色由旧强度映射（strong → keyCard，light → normalCard）
                Color.clear
                    .themeSurface(
                        RoundedRectangle(cornerRadius: radius, style: .continuous),
                        role: strength.surfaceRole
                    )
                CardLiquidLevel(level: level, warn: warn, radius: radius)
            }
        }
    }
}
