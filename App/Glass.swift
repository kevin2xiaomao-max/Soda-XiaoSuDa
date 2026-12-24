import SwiftUI
import Combine

// MARK: - 玻璃强度

/// 卡片的玻璃两档：重点信息用强玻璃（更亮的左上边缘高光、更重的内侧阴影），
/// 普通内容用轻玻璃。两档都是**无色 tint** 的系统原生 Liquid Glass，
/// 不是自己用半透明白 + 模糊糊出来的「假玻璃」。
enum GlassStrength {
    case strong
    case light
}

extension GlassStrength {
    /// T2：旧「强 / 轻玻璃」对应到新的材质角色。
    /// `.strong`（重点卡片）→ `keyCard`；`.light`（普通卡片）→ `normalCard`。
    /// 这样旧调用点的语义不变，三材质矩阵却只由 `.themeSurface` 一处解析。
    var surfaceRole: ThemeSurfaceRole {
        self == .strong ? .keyCard : .normalCard
    }
}

// MARK: - 给任意视图套一层玻璃卡

struct GlassCardModifier: ViewModifier {
    var strength: GlassStrength
    var radius: CGFloat

    /// T2：旧 `.glassCard` 不再是第二套材质：它是统一入口 `.themeSurface` 的兼容外壳。
    /// 真实页面里的调用点全部经由这里走到 `.themeSurface(shape, role:)`，
    /// 由材质解析矩阵决定液态 / 毛玻璃 / 实色（含降低透明度降级）。
    func body(content: Content) -> some View {
        content
            .onAppear { Perf.noteGlassCard() }
            .themeSurface(
                RoundedRectangle(cornerRadius: radius, style: .continuous),
                role: strength.surfaceRole
            )
    }
}

extension View {
    /// 卡片表面（兼容入口）：圆角 20、材质由 `.themeSurface` 统一解析（液态 / 毛玻璃 / 实色）。
    /// 玻璃卡里请放实色按钮或纯文字（禁玻璃叠玻璃）。
    func glassCard(_ strength: GlassStrength = .light, radius: CGFloat = Radius.card) -> some View {
        modifier(GlassCardModifier(strength: strength, radius: radius))
    }
}

// MARK: - 弹层的实色面板

/// 浮在页面**之上**的弹层（待收账目卡、新建菜单、恢复备份确认、放大的小卡、落账小卡）
/// 一律用这一档：**实色**，不做玻璃。
/// 理由：玻璃面板会把底下页面的字透上来，和面板里的字叠成一片
/// （「待收账目」弹层原来就是这么透字重叠的）。压暗的背景上一块不透明的纸面，
/// 里面的字才有干净的底，边界也清楚。
struct SolidPanelModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var radius: CGFloat = Radius.sheet
    var elevated: Bool = true

    /// 阴影深度：固定值（elevated 时 opacity 0.18 / radius 26 / y 12），
    /// 与新材质体系无关，弹层的实色面与可读性不受材质选择影响。
    private var depth: (opacity: Double, radius: CGFloat, y: CGFloat) {
        elevated ? (0.12, 20, 8) : (0, 0, 0)
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let depth = self.depth
        return content
            .background { shape.fill(ThemePalette.of(scheme).surface) }
            .compositingGroup()
            .shadow(
                color: depth.opacity > 0 ? .black.opacity(depth.opacity) : .clear,
                radius: depth.radius,
                y: depth.y
            )
    }
}

extension View {
    /// 弹层的实色面板（玻璃卡请用 `glassCard`，两者不混用）
    func solidPanel(radius: CGFloat = Radius.sheet, elevated: Bool = true) -> some View {
        modifier(SolidPanelModifier(radius: radius, elevated: elevated))
    }
}

/// 内容 + 内让的一次性玻璃卡
struct GlassCard<Content: View>: View {
    var strength: GlassStrength = .light
    var padding: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(strength)
    }
}

// MARK: - 卡内的按钮（实色，不玻璃）

/// 玻璃卡里的实心胶囊按钮：**墨色实底**（浅色黑底白字 / 深色白底黑字），按下缩放。
/// 主按钮用墨色，绿只做点缀；卡内的操作一律用它或纯文字，绝不再套一层 `.glassEffect`。
struct SolidCapsuleButtonStyle: ButtonStyle {
    var compact: Bool = false

    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Brand.onColor)
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 7 : 9)
            .frame(minHeight: 44)
            .background(
                Brand.color.opacity(configuration.isPressed ? 0.75 : 1),
                in: Capsule(style: .continuous)
            )
            .contentShape(Capsule(style: .continuous))
            .opacity(enabled ? 1 : 0.42)
    }
}

extension ButtonStyle where Self == SolidCapsuleButtonStyle {
    static var solidCapsule: SolidCapsuleButtonStyle { SolidCapsuleButtonStyle() }
    static func solidCapsule(compact: Bool) -> SolidCapsuleButtonStyle {
        SolidCapsuleButtonStyle(compact: compact)
    }
}

/// 玻璃卡里的次要按钮：中性实底（墨色 8%）+ 墨字 + 细描边。
/// 不用系统的 `.bordered` / `.borderedProminent`：它们在玻璃卡上会把自己的字刷成白色，
/// 贴在浅底上就是白字白底（客户详情页的「语音」按钮就这么看不见了）。
struct OutlineCapsuleButtonStyle: ButtonStyle {
    var compact: Bool = false

    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Brand.color)
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 7 : 9)
            .frame(minHeight: 44)
            .background(
                Brand.color.opacity(configuration.isPressed ? 0.22 : 0.12),
                in: Capsule(style: .continuous)
            )
            .contentShape(Capsule(style: .continuous))
            .opacity(enabled ? 1 : 0.42)
    }
}

extension ButtonStyle where Self == OutlineCapsuleButtonStyle {
    static var outlineCapsule: OutlineCapsuleButtonStyle { OutlineCapsuleButtonStyle() }
    static func outlineCapsule(compact: Bool) -> OutlineCapsuleButtonStyle {
        OutlineCapsuleButtonStyle(compact: compact)
    }
}

/// 页面底（壁纸）上的玻璃胶囊按钮：透明无色玻璃 + 墨字，不用亮绿实心大按钮。
/// 只能在**不在玻璃卡里**的地方用（禁玻璃叠玻璃）。
struct GlassCapsuleButtonStyle: ButtonStyle {
    @Environment(\.limber) private var limber
    @Environment(\.visualQuality) private var quality
    /// 给了 tint 就是品牌绿胶囊（标记已收这类正向动作）；默认无色玻璃 + 墨字
    var tint: Color? = nil
    var fullWidth: Bool = true

    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    /// 染色玻璃的字：浅色下玻璃是深绿，用白字；深色下玻璃是亮绿，用墨绿字。
    /// （以前两边都用深绿字：浅色下绿字压深绿底几乎看不见）
    private var tintInk: Color {
        scheme == .dark ? Color(rgb: 0x06251A) : .white
    }

    func makeBody(configuration: Configuration) -> some View {
        let solid = tint != nil
        let solidFill = tint ?? ThemePalette.of(scheme).surface
        return configuration.label
            .font(PaperType.action)
            .foregroundStyle(solid ? Brand.foreground(for: scheme) : ThemePalette.of(scheme).textPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(minHeight: 44)
            .background(
                solidFill
                    .opacity(configuration.isPressed ? 0.75 : 1),
                in: Capsule(style: .continuous)
            )
            .contentShape(Capsule(style: .continuous))
            .opacity(enabled ? 1 : 0.42)
            .scaleEffect(configuration.isPressed && !reduceMotion && quality.animates ? 0.98 : 1)
            .animation(reduceMotion || !quality.animates ? nil : limber.press(configuration.isPressed), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == GlassCapsuleButtonStyle {
    static var glassCapsule: GlassCapsuleButtonStyle { GlassCapsuleButtonStyle() }
    static func glassCapsule(tint: Color? = nil, fullWidth: Bool = false) -> GlassCapsuleButtonStyle {
        GlassCapsuleButtonStyle(tint: tint, fullWidth: fullWidth)
    }
}

// MARK: - 页面底上的玻璃控件

/// 浮在页面底上的玻璃控件：页眉胶囊、侧边栏底排、工具栏圆钮。
/// T2：它也不再是第二套材质：内部直接走 `.themeSurface(role: .floatingCapsule)`，
/// 由统一入口解析液态 / 毛玻璃 / 实色，降透明度时自动落实色。
struct GlassControlBackground<S: InsettableShape>: View {
    let shape: S
    var tint: Color? = nil
    var interactive: Bool = true

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .themeSurface(shape, role: .floatingCapsule, tint: tint, interactive: interactive)
    }
}

extension View {
    /// 给页眉胶囊、圆钮、搜索胶囊加一层材质底（走统一入口，降透明度时自动降级实色）
    func glassControl<S: InsettableShape>(_ shape: S, tint: Color? = nil, interactive: Bool = true) -> some View {
        background { GlassControlBackground(shape: shape, tint: tint, interactive: interactive) }
    }
}

/// 页面底上的玻璃胶囊按钮（不在任何卡里）——例如工具栏、弹层里的操作。
/// 卡内禁用；这里只是把「玻璃按钮」的规格收在一处。
struct GlassCapsuleLabel: View {
    let title: String
    var icon: String? = nil
    var tinted: Bool = false

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.footnote.weight(.semibold))
            }
            Text(title)
                .font(.footnote.weight(.semibold))
        }
        .foregroundStyle(tinted ? Brand.onColor : Brand.color)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .contentShape(Capsule(style: .continuous))
        .background(
            tinted ? Brand.color : Brand.color.opacity(0.12),
            in: Capsule(style: .continuous)
        )
    }
}

// MARK: - 展示卡（设置页的视觉标志）

/// 设置页顶部那张「高级玻璃卡」：图标、标题、说明、关键数字、状态标记、底部按钮。
/// 卡里的按钮是实色胶囊（卡内不叠玻璃）。
struct ShowcaseGlassCard: View {
    var title: String = "今日流水"
    var subtitle: String = "强玻璃卡承载重点数字"
    var icon: String = "chart.line.uptrend.xyaxis"
    var amount: String = "¥8,400.00"
    var caption: String = "已收 3 笔 · 微信 2 笔"
    var status: String = "已结清"
    var actionTitle: String = "查看明细"
    var action: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Brand.color)
                    .frame(width: 40, height: 40)
                    .background(Brand.color.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(PaperType.headline)
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                }

                Spacer(minLength: 8)

                // 状态标记：实色浅底胶囊（玻璃卡里不玻璃）
                StatusPill(text: status, tone: .success, icon: "checkmark")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(amount)
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .accessibilityLabel("今日流水 \(amount)")

                Text(caption)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
            }

            Button(actionTitle, action: action)
                .buttonStyle(.solidCapsule)
        }
        .padding(20)
        .glassCard(.strong)
        .accessibilityElement(children: .contain)
    }
}

// R3.3.1 — 仅由浮动工具栏、输入栏和独立按钮显式使用。
private struct PaperGlassKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var paperGlass: Bool {
        get { self[PaperGlassKey.self] }
        set { self[PaperGlassKey.self] = newValue }
    }
}

enum FloatPolicy {
    static func active(_ enabled: Bool, opaque: Bool, saving: Bool, adapt: Bool) -> Bool {
        enabled && !opaque && !(saving && adapt)
    }
}
struct PaperEffects: ViewModifier {
    @AppStorage(LimberStyle.key) private var choice = LimberStyle.natural.rawValue
    @AppStorage("soda.paper.glassSaver") private var adapt = true
    @AppStorage("soda.motion.simple") private var simple = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.themeMaterial) private var requested
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.visualQuality) private var quality
    @Environment(\.scenePhase) private var phase
    @State private var saving = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var effective: ThemeMaterial {
        guard FloatPolicy.active(true, opaque: reduceTransparency, saving: saving, adapt: adapt) else { return .solid }
        if #available(iOS 26.0, *) { return requested }
        return requested == .liquid ? .solid : requested
    }

    func body(content: Content) -> some View {
        content
            .environment(\.limber, LimberStyle.resolve(choice, simple: simple, reduced: reduced, saving: saving || !quality.animates))
            .environment(\.paperGlass, effective == .liquid)
            .environment(\.themeMaterial, effective)
            .environment(\.studioLocked, reduceTransparency || (adapt && saving))
            .environment(\.studioBase, effective)
            .environment(\.visualQuality, saving || simple || reduced ? .economy : quality)
            .transaction { tx in
                if simple || reduced || saving || !quality.animates { tx.animation = nil; tx.disablesAnimations = true }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
                saving = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
            .onChange(of: phase) { _, value in
                if value == .active { saving = ProcessInfo.processInfo.isLowPowerModeEnabled }
            }
    }
}

private struct PaperFloat<S: InsettableShape>: ViewModifier {
    let shape: S
    let solid: Color
    let tint: Color?
    let button: Bool
    @Environment(\.themeMaterial) private var material
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualQuality) private var controlQuality
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.0, *), material == .liquid && !opaque {
            if button && !reduced && controlQuality.animates {
                content.glassEffect(.regular.tint(tint).interactive(), in: shape)
            } else {
                content.glassEffect(.regular.tint(tint), in: shape)
            }
        } else if material == .frosted && !opaque {
            content.background {
                shape.fill(.ultraThinMaterial)
                    .overlay { shape.fill((tint ?? solid).opacity(tint == nil ? 0.55 : 0.92)) }
            }
        } else {
            content.background(solid, in: shape)
        }
    }
}
extension View {
    func paperFloat<S: InsettableShape>(_ shape: S, solid: Color, tint: Color? = nil, button: Bool = false) -> some View {
        modifier(PaperFloat(shape: shape, solid: solid, tint: tint, button: button))
    }
}

/// 仅浮动栏上缘的材质混合。渐变控制覆盖率，不改变前景文字或图标。
struct FloatingEdgeFade: View {
    @Environment(\.themeMaterial) private var material
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.visualQuality) private var quality
    var body: some View {
        if material != .solid && !opaque && quality == .full {
            Rectangle()
                .fill(.ultraThinMaterial)
                .frame(height: 32)
                .mask(LinearGradient(colors: [.clear, .black.opacity(0.14), .black.opacity(0.48), .black.opacity(0.64), .clear],
                                     startPoint: .top, endPoint: .bottom))
                .offset(y: -16)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
