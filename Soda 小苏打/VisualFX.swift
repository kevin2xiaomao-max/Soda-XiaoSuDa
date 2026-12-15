import SwiftUI
import CoreMotion

// MARK: - 视觉效果三档（设置 → 视觉效果）

/// 全 App 的视觉「档位」。默认完整；省电档把玻璃卡换成实色 Paper.card，并停掉一切动效。
///
/// - `full`：玻璃卡 + 随倾斜流动的高光 + 水面微波 + 数字滚动
/// - `lite`：玻璃卡和动画照旧，只关掉陀螺仪高光（旧设备、看着晃眼的场合）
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
        case .full: "玻璃卡、随倾斜流动的高光、水面微波，全开。"
        case .lite: "玻璃卡和动画照旧，只关掉陀螺仪高光。"
        case .economy: "卡片换成实色，水面和数字都不动，最省电。"
        }
    }

    /// 玻璃卡（省电档换成 Paper.card 实色卡）
    var usesGlass: Bool { self != .economy }
    /// 随倾斜流动的高光（只有完整档给）
    var usesTilt: Bool { self == .full }
    /// 水面、数字滚动这类持续/位移动画
    var animates: Bool { self != .economy }
}

private struct VisualQualityKey: EnvironmentKey {
    static let defaultValue: VisualQuality = .full
}

extension EnvironmentValues {
    /// 由 App 根节点注入；玻璃卡、陀螺仪高光、卡内水位都认它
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

// MARK: - 陀螺仪倾斜

/// 读重力方向，归一成 -1…1 的倾斜量，只给「收款大卡」那道斜向高光用。
///
/// 没有陀螺仪（模拟器、部分设备）时 `start()` 直接返回，`point` 一直是 0，
/// 高光就静静落在卡面中间——不报错、不占 CPU。
@Observable
final class DeviceTilt {
    static let shared = DeviceTilt()

    /// x 左右倾、y 前后倾，都在 -1…1
    private(set) var point: CGPoint = .zero

    private let manager = CMMotionManager()
    private var running = false
    private var lastStart = Date.distantPast

    func start() {
        guard !running, manager.isDeviceMotionAvailable else { return }
        // 高频开关（切档、进出页面）时不要反复起停传感器
        if Date.now.timeIntervalSince(lastStart) < 0.4 { return }
        lastStart = .now
        running = true
        manager.deviceMotionUpdateInterval = 1.0 / 20
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            // 重力分量就是屏幕平面里的倾角：左右倾改 x，前后倾改 y。
            // 0.55 是让人手倾斜一点点就能走完全程的灵敏度；+0.55 把舒服的持机角度挪到 0。
            let x = Self.clamp(Double(motion.gravity.x) / 0.55)
            let y = Self.clamp((Double(motion.gravity.y) + 0.55) / 0.55)
            self.point = CGPoint(x: x, y: y)
        }
    }

    func stop() {
        guard running else { return }
        running = false
        manager.stopDeviceMotionUpdates()
        point = .zero
    }

    private static func clamp(_ value: Double) -> Double {
        min(max(value, -1), 1)
    }
}

/// 卡面上的一道斜向高光带：随倾斜慢慢滑过卡面。
/// 幅度克制——倾斜到底也只移动卡宽的 16%、卡高的 12%，不会像甩灯牌。
struct TiltSpecular: View {
    var tilt: CGPoint
    var dark: Bool

    private var peak: Double { dark ? 0.16 : 0.55 }
    /// 暗侧翼：浅色卡本身已经很白，纯白高光看不出来；两侧各压一道极淡的暗，
    /// 才读得出「一道光扫过去」。深色卡不需要，亮就够了。
    private var shade: Double { dark ? 0 : 0.05 }

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            let h = max(geo.size.height, 1)

            ZStack {
                Rectangle()
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0), location: 0),
                                .init(color: .black.opacity(shade * 0.7), location: 0.26),
                                .init(color: .white.opacity(peak * 0.35), location: 0.40),
                                .init(color: .white.opacity(peak), location: 0.50),
                                .init(color: .white.opacity(peak * 0.35), location: 0.60),
                                .init(color: .black.opacity(shade * 0.55), location: 0.74),
                                .init(color: .white.opacity(0), location: 1)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: w * 1.9, height: h * 1.5)
                    .rotationEffect(.degrees(-24))
                    .offset(x: tilt.x * w * 0.16, y: tilt.y * h * 0.12)
                    .animation(.easeOut(duration: 0.18), value: tilt)
            }
            .frame(width: w, height: h)
        }
    }
}

/// 陀螺仪高光层：只有完整档 + 没开减弱动效时才启动传感器
private struct TiltSpecularLayer: View {
    var radius: CGFloat

    @Environment(\.visualQuality) private var quality
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var tilt = DeviceTilt.shared

    private var active: Bool { quality.usesTilt && !reduceMotion }

    var body: some View {
        ZStack {
            if active {
                TiltSpecular(tilt: tilt.point, dark: scheme == .dark)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .onAppear { if active { tilt.start() } }
        .onDisappear { tilt.stop() }
        .onChange(of: active) { _, on in
            if on { tilt.start() } else { tilt.stop() }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// 重点卡（收款大卡）：强玻璃 + 陀螺仪高光。
    /// 高光画在玻璃**之上**、内容**之下**——字和数字永远压在干净的那一层上。
    func heroCard(radius: CGFloat = Radius.card) -> some View {
        background {
            ZStack {
                // T2：重点卡片走统一材质入口（液态 / 毛玻璃 / 实色由材质矩阵决定）
                Color.clear
                    .themeSurface(
                        RoundedRectangle(cornerRadius: radius, style: .continuous),
                        role: .keyCard
                    )
                TiltSpecularLayer(radius: radius)
            }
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
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { context in
            let phase = still ? 0 : CGFloat(context.date.timeIntervalSinceReferenceDate * 1.7)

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
