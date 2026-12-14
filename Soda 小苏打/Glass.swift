import SwiftUI

// MARK: - 玻璃强度

/// 卡片的玻璃两档：重点信息用强玻璃（更亮的左上边缘高光、更重的内侧阴影），
/// 普通内容用轻玻璃。两档都是**无色 tint** 的系统原生 Liquid Glass，
/// 不是自己用半透明白 + 模糊糊出来的「假玻璃」。
enum GlassStrength {
    case strong
    case light
}

// MARK: - 玻璃底板

/// 一张玻璃卡的底：真正的 `.glassEffect`（折射 + 系统自带镜面）+ 我们补的三样：
/// 上沿高光（光擦过）、内侧阴影（卡片才不飘）、一圈边缘高光描边。
/// 三层都画在内容**背后**，内容本身永远是实色文字/图标，玻璃不叠玻璃。
struct GlassBackdrop<S: InsettableShape>: View {
    let shape: S
    var strength: GlassStrength = .light
    /// 指定层级（Theme Center 的四级样本用）：不给就按 `strength` 做兼容映射
    var tier: GlassTier? = nil
    /// 同一张卡里的中间行：不画上/下沿的描边，相邻行拼起来才像一张连续的玻璃
    var showsTopEdge: Bool = true
    var showsBottomEdge: Bool = true
    /// 一叠行拼成一张卡时只在最后一行投一次阴影（同屏阴影面 ≤3）
    var showsShadow: Bool = true

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme
    /// 视觉效果档位：省电档把玻璃换成实色 Paper.card（和降低透明度同一个降级口径）
    @Environment(\.visualQuality) private var quality
    /// 全局玻璃主题（Theme Center）：off = 旧路径逐像素不变，atmos = 按 Token 渲染
    @Environment(\.glassTheme) private var theme

    private var dark: Bool { scheme == .dark }

    /// 走实色：系统降低透明度，或设置里选了「省电」
    private var solid: Bool { reduceTransparency || !quality.usesGlass || PerfExperiment.solidGlass }

    /// 每次渲染**当场解析**，不缓存：主题 / 明暗 / 档位 / 降低透明度一变，当帧就换材质。
    /// 这一句就是「切换主题不需要重进页面」的实现基础。
    private var spec: GlassSpec {
        GlassThemeResolver.spec(
            tier: tier ?? strength.tier,
            theme: theme,
            scheme: scheme,
            quality: quality,
            reduceTransparency: reduceTransparency || PerfExperiment.solidGlass
        )
    }

    /// 定版（第 10 轮）：`.clear` 档。`.regular` 自带一层磨砂灰，玻璃看着像灰卡；
    /// `.clear` 更透，壁纸的光晕能真透上来，高光和棱才立得住。
    private var glass: Glass { .clear }

    /// `.clear` 很透，按 Apple 的建议在玻璃**下面**垫一层收光层：
    /// 浅色下提亮、深色下压暗，卡里文字始终落在 ≥4.5:1 的底上（照片壁纸也适用）。
    /// 深色压得比浅色重：白字在淡卡面上掉得最快。
    private var scrim: Color {
        // 第 68 轮：卡面也归到同一套主题——深色垫一层深墨绿、浅色垫一层暖白，
        // 不再用纯黑 / 纯白。玻璃仍然是同一种 .clear 材质，调子只由这两层决定。
        dark ? Color(rgb: 0x041A12).opacity(0.28) : Color(rgb: 0xF3F8F1).opacity(0.22)
    }

    var body: some View {
        if spec.solid {
            solidLayer
        } else if spec.isAtmos {
            atmosLayer
        } else {
            legacyLayer
        }
    }

    // MARK: 实色降级（与改动前逐像素一致）

    private var solidLayer: some View {
        ZStack {
            // 降低透明度 / 省电档：玻璃整体降级成实色卡，文字对比度回到正常纸面水平
            shape.fill(Paper.card)

            shape.fill(
                LinearGradient(
                    colors: [.clear, Color.black.opacity(dark ? 0.20 : 0.045)],
                    startPoint: .center,
                    endPoint: .bottom
                )
            )
            .allowsHitTesting(false)

            shape.strokeBorder(Paper.hairline, lineWidth: 0.75)
        }
    }

    // MARK: 主题关闭（改动前的液态玻璃路径，逐像素保留）

    private var legacyLayer: some View {
        ZStack {
            shape.fill(scrim)
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .glassEffect(glass, in: shape)

            // 内侧阴影：底部压一层极淡的暗，卡片才有厚度
            shape.fill(
                LinearGradient(
                    colors: [.clear, Color.black.opacity(dark ? 0.20 : 0.045)],
                    startPoint: .center,
                    endPoint: .bottom
                )
            )
            .allowsHitTesting(false)

            // 上沿高光：只擦过左上角一层。
            // 深色下故意收得很淡（白字压在淡卡面上掉得最快）：亮度都交给边缘描边。
            shape.fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(specularTop),
                        Color.white.opacity(0.004)
                    ],
                    startPoint: .topLeading,
                    endPoint: .center
                )
            )
            .allowsHitTesting(false)

            // 边缘高光：左上强、右下弱的一圈，玻璃的「棱」
            shape.strokeBorder(
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(edgeTopLeading), location: 0),
                        .init(color: .white.opacity(edgeMiddle), location: 0.5),
                        .init(color: .white.opacity(edgeBottomTrailing), location: 1)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: strength == .strong ? 1.4 : 1
            )
            .mask {
                // 卡片中间的行不画上下沿，避免一行一道白线
                Rectangle()
                    .fill(.white)
                    .padding(.top, showsTopEdge ? 0 : 1.4)
                    .padding(.bottom, showsBottomEdge ? 0 : 1.4)
            }
            .allowsHitTesting(false)
        }
    }

    // MARK: 大气玻璃（Theme Center · atmos）

    /// 只用「填充 + 描边 + 高光 + 内暗边 + 阴影」把层级做出来：
    /// 颜色来自壁纸（低 alpha 填充让壁纸透上来），不铺大面积白 / 彩实底；
    /// Material 只有 T3 / T4 才挂，T1 / T2 一层都不挂。
    private var atmosLayer: some View {
        let values = spec

        let core = ZStack {
            // Material 只有 T3 / T4 有；T1 / T2 就是干净的半透明面
            if let material = values.material {
                shape.fill(material)
            }

            // D1 填充：同族低饱和色，绝不用纯白
            shape.fill(values.fill.opacity(values.fillOpacity))

            // D4 内暗边：底部压一层极淡的暗，面才有厚度（不是投影）
            shape.fill(
                LinearGradient(
                    colors: [.clear, Color.black.opacity(values.innerEdge)],
                    startPoint: .center,
                    endPoint: .bottom
                )
            )
            .allowsHitTesting(false)

            // D3 顶部高光带：光从左上擦过，四级高度/亮度不同
            shape.fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(values.topHighlight),
                        Color.white.opacity(0.004)
                    ],
                    startPoint: .topLeading,
                    endPoint: .center
                )
            )
            .allowsHitTesting(false)

            // D4 内侧 0.5pt 暗线：玻璃的凹槽感（不算投影，不叠阴影）
            shape.strokeBorder(Color.black.opacity(values.innerEdge * 0.6), lineWidth: 0.5)
                .padding(values.strokeWidth / 2)
                .allowsHitTesting(false)

            // D2 边缘高光：恒 0.5–0.75pt，白 alpha ≤0.5，绝不粗白描边
            shape.strokeBorder(
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(values.edgeLeading), location: 0),
                        .init(color: .white.opacity(values.edgeMiddle), location: 0.5),
                        .init(color: .white.opacity(values.edgeTrailing), location: 1)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: values.strokeWidth
            )
            .mask {
                Rectangle()
                    .fill(.white)
                    .padding(.top, showsTopEdge ? 0 : max(1, values.strokeWidth))
                    .padding(.bottom, showsBottomEdge ? 0 : max(1, values.strokeWidth))
            }
            .allowsHitTesting(false)
        }
        .compositingGroup()

        return Group {
            if showsShadow && values.shadowOpacity > 0 {
                // D5 每面最多一条外阴影（合成后再投，只一趟）
                core.shadow(
                    color: .black.opacity(values.shadowOpacity),
                    radius: values.shadowRadius,
                    x: 0,
                    y: values.shadowY
                )
            } else {
                core
            }
        }
    }

    /// 卡面高光：浅色下可以敞开（深字不怕白），深色下淡一点（白字压不住淡卡面）
    private var specularTop: Double {
        if dark { return strength == .strong ? 0.14 : 0.09 }
        return strength == .strong ? 0.34 : 0.24
    }

    /// 内沿高光：左上白 50%、右下白 12%（第 13 轮定版）。
    /// 深浅两套用同一对数值：亮度不再按明暗各写一套，方向感只由这一圈描边交待，
    /// 强玻璃只把线宽加一档（1.4 vs 1），不靠抬高亮度分层。
    private var edgeTopLeading: Double { 0.50 }

    private var edgeMiddle: Double { dark ? 0.14 : 0.17 }

    private var edgeBottomTrailing: Double { 0.12 }
}

// MARK: - 给任意视图套一层玻璃卡

struct GlassCardModifier: ViewModifier {
    var strength: GlassStrength
    var radius: CGFloat

    func body(content: Content) -> some View {
        content.onAppear { Perf.noteGlassCard() }.background {
            GlassBackdrop(
                shape: RoundedRectangle(cornerRadius: radius, style: .continuous),
                strength: strength
            )
        }
    }
}

extension View {
    /// 玻璃卡：圆角 20、半透明折射、边缘高光、内侧阴影。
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
    var radius: CGFloat = Radius.sheet
    var elevated: Bool = true

    @Environment(\.colorScheme) private var scheme
    @Environment(\.visualQuality) private var quality
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    /// Theme Center：弹层的**面**始终是实色纸面（字不能透过底下页面的字），
    /// 但阴影 / 圆角 / 层级深度走 T4 Token
    @Environment(\.glassTheme) private var theme

    /// T4 的深度参数（atmos 时生效；off 时用原来的 0.18 / 26 / 12）
    private var depth: (opacity: Double, radius: CGFloat, y: CGFloat) {
        guard elevated else { return (0, 0, 0) }
        let spec = GlassThemeResolver.spec(
            tier: .modal,
            theme: theme,
            scheme: scheme,
            quality: quality,
            reduceTransparency: reduceTransparency
        )
        guard spec.isAtmos else { return (0.18, 26, 12) }
        return (spec.shadowOpacity, spec.shadowRadius, spec.shadowY)
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let depth = self.depth
        return content
            .background { shape.fill(Paper.card) }
            .overlay { shape.strokeBorder(Paper.hairline, lineWidth: 0.75) }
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color(uiColor: .systemBackground))
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 7 : 9)
            .frame(minHeight: 44)
            .background(
                Color.primary.opacity(configuration.isPressed ? 0.78 : 1),
                in: Capsule(style: .continuous)
            )
            .contentShape(Capsule(style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(Motion.scale(reduceMotion), value: configuration.isPressed)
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.primary)
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 7 : 9)
            .frame(minHeight: 44)
            .background(
                Color.primary.opacity(configuration.isPressed ? 0.16 : 0.08),
                in: Capsule(style: .continuous)
            )
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.75)
            }
            .contentShape(Capsule(style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(Motion.scale(reduceMotion), value: configuration.isPressed)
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
    /// 给了 tint 就是品牌绿胶囊（标记已收这类正向动作）；默认无色玻璃 + 墨字
    var tint: Color? = nil
    var fullWidth: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    /// 染色玻璃的字：浅色下玻璃是深绿，用白字；深色下玻璃是亮绿，用墨绿字。
    /// （以前两边都用深绿字：浅色下绿字压深绿底几乎看不见）
    private var tintInk: Color {
        scheme == .dark ? Color(rgb: 0x06251A) : .white
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(tint == nil ? Color.primary : tintInk)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(minHeight: 44)
            .contentShape(Capsule(style: .continuous))
            .glassControl(Capsule(style: .continuous), tint: tint)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(Motion.scale(reduceMotion), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == GlassCapsuleButtonStyle {
    static var glassCapsule: GlassCapsuleButtonStyle { GlassCapsuleButtonStyle() }
    static func glassCapsule(tint: Color? = nil, fullWidth: Bool = false) -> GlassCapsuleButtonStyle {
        GlassCapsuleButtonStyle(tint: tint, fullWidth: fullWidth)
    }
}

// MARK: - 页面底上的玻璃控件

/// 浮在页面底（壁纸）上的玻璃控件：页眉胶囊、侧边栏底排、工具栏圆钮。
/// 降低透明度时降级成实色 Paper.card + 一圈细描边，和玻璃卡同一个降级口径。
struct GlassControlBackground<S: Shape>: View {
    let shape: S
    var tint: Color? = nil
    var interactive: Bool = true

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.visualQuality) private var quality
    @Environment(\.colorScheme) private var scheme
    /// Theme Center：off 走系统液态玻璃（不变），atmos 走 T1 描边 / 高光
    @Environment(\.glassTheme) private var theme

    /// 控件永远是 T1 Subtle：它只“勾出区域”，不承载内容
    private var spec: GlassSpec {
        GlassThemeResolver.spec(
            tier: .subtle,
            theme: theme,
            scheme: scheme,
            quality: quality,
            reduceTransparency: reduceTransparency
        )
    }

    var body: some View {
        // 降低透明度 / 省电档：页眉胶囊、圆钮一律退回实色
        if spec.solid {
            solid
        } else if spec.isAtmos {
            atmosSurface
        } else {
            glassSurface
        }
    }

    /// 大气玻璃的控件面（T1）：薄雾填充 + 极窄高光 + 一道细边。
    /// 染了品牌的胶囊（标记已收、正向动作）仍走系统 tinted 玻璃：
    /// 那里的白字对比度是现成验过的，不为了统一而把它换成一层淡色（不偷换字色）。
    private var atmosSurface: some View {
        let values = spec

        return ZStack {
            if let tint {
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .glassEffect((interactive ? Glass.regular.interactive() : .regular).tint(tint), in: shape)
            } else {
                shape.fill(values.fill.opacity(values.fillOpacity))

                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(values.topHighlight), Color.white.opacity(0.004)],
                        startPoint: .topLeading,
                        endPoint: .center
                    )
                )
                .allowsHitTesting(false)
            }

            // D2：一圈 0.5pt 边缘高光，控件才有“棱”
            shape.stroke(Color.white.opacity(values.edgeLeading), lineWidth: values.strokeWidth)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var solid: some View {
        let fill = tint ?? Paper.card
        shape.fill(fill)
            .overlay {
                shape.stroke(Paper.hairline, lineWidth: 0.75)
            }
    }

    private var glassSurface: some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassEffect(glassStyle, in: shape)
    }

    private var glassStyle: Glass {
        var style: Glass = .regular
        if let tint {
            style = style.tint(tint)
        }
        if interactive {
            style = style.interactive()
        }
        return style
    }
}

extension View {
    /// 给页眉胶囊、圆钮、搜索胶囊加一层玻璃底（降低透明度时自动降级实色）
    func glassControl<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = true) -> some View {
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
        .foregroundStyle(tinted ? StatusTone.success.ink : Color.primary)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .contentShape(Capsule(style: .continuous))
        .glassControl(
            Capsule(style: .continuous),
            tint: tinted ? Brand.color.opacity(scheme == .dark ? 0.30 : 0.45) : nil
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
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Brand.color)
                    .frame(width: 40, height: 40)
                    .background(Brand.color.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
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
        .padding(18)
        .glassCard(.strong)
        .accessibilityElement(children: .contain)
    }
}
