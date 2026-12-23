import SwiftUI
import UIKit

// MARK: - T0 主题令牌底座
//
// 本文件只做「底座」：
// 1. 统一令牌（浅 / 深各一份）——背景、卡片表面、描边、阴影、主文字、次文字、分隔线；
// 2. 固定语义色（品牌绿、警告橙、危险红、金额中性色）——不随材质变；
// 3. 外观三选（跟随系统 / 浅色 / 深色）与材质三档（液态 / 毛玻璃 / 纯白实色）；
// 4. 一处实现的材质表面修饰器（`.themeSurface`）。
//
// 护栏：旧令牌（Paper / Ink / Brand / Warning / Neutral / Radius）一个都没删、一个都没改数值；
// 页面在 T1 / T2 之前不引用这里的新令牌（本批只有「主题与外观」页的小样张引用）。

// MARK: - 浅 / 深两份令牌

/// 一套设计令牌，浅色、深色各一份。背景是纯白 / 中性近黑，品牌绿只做点缀。
struct ThemePalette: Equatable {
    /// 页面底：浅 #FFFFFF / 深 #0B0F0E（中性近黑，不带绿）
    let background: Color
    /// 卡片表面：浅 #FFFFFF / 深 #161B19
    let surface: Color
    /// 描边 / 边框
    let stroke: Color
    /// 卡片外阴影
    let shadow: Color
    /// 主文字
    let textPrimary: Color
    /// 次文字（说明、脚注）
    let textSecondary: Color
    /// 分隔线
    let separator: Color

    static let light = ThemePalette(
        background: Color(rgb: 0xE8E5DF),
        surface: Color(rgb: 0xF8F7F4),
        stroke: Color(rgb: 0xD7D3CC),
        shadow: Color.clear,
        textPrimary: Color(rgb: 0x18181C),
        textSecondary: Color(rgb: 0x66635E),
        separator: Color(rgb: 0xD7D3CC)
    )

    static let dark = ThemePalette(
        background: Color(rgb: 0x0E0E10),
        surface: Color(rgb: 0x28282D),
        stroke: Color(rgb: 0x414145),
        shadow: Color.clear,
        textPrimary: Color(rgb: 0xF3F1ED),
        textSecondary: Color(rgb: 0xB9B7B4),
        separator: Color(rgb: 0x414145)
    )

    /// 按指定外观取一份（预览样张、导出这种要写死明暗的地方用）
    static func of(_ scheme: ColorScheme) -> ThemePalette {
        scheme == .dark ? .dark : .light
    }

    /// 跟随系统明暗的当前令牌：直接用系统语义色
    static let current = ThemePalette(
        background: dynamic(0xE8E5DF, 0x0E0E10),
        surface: dynamic(0xF8F7F4, 0x28282D),
        stroke: dynamic(0xD7D3CC, 0x414145),
        shadow: Color.clear,
        textPrimary: dynamic(0x18181C, 0xF3F1ED),
        textSecondary: dynamic(0x66635E, 0xB9B7B4),
        separator: dynamic(0xD7D3CC, 0x414145)
    )

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark ? .hex(dark) : .hex(light)
        })
    }
}

// MARK: - 固定语义色（不随材质变）

/// 品牌绿 / 警告橙 / 危险红 / 金额中性色：只跟外观明暗走，不跟材质（液态 / 毛玻璃 / 实色）走。
enum ThemeSemantic {
    /// 品牌强调色：系统蓝
    static let brandLight = Color(rgb: 0x146B52)
    static let brandDark = Color(rgb: 0x2FBF71)
    static let brand = dynamic(0x146B52, 0x2FBF71)

    /// 警告：系统橙
    static let warningLight = Color(rgb: 0xC2410C)
    static let warningDark = Color(rgb: 0xFF9F0A)
    static let warning = dynamic(0xC2410C, 0xFF9F0A)

    /// 危险 / 破坏性动作：系统红
    static let dangerLight = Color(rgb: 0xFF3B30)
    static let dangerDark = Color(rgb: 0xFF453A)
    static let danger = dynamic(0xFF3B30, 0xFF453A)

    /// 金额：主文字色 + 等宽数字
    static let amountLight = Color(rgb: 0x0E0E10)
    static let amountDark = Color(rgb: 0xF8F7F4)
    static let amount = dynamic(0x0E0E10, 0xF8F7F4)

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark ? .hex(dark) : .hex(light)
        })
    }
}

// MARK: - 外观三选

/// 默认跟随系统；选浅色 / 深色时在 App 根节点覆盖外观。
enum ThemeAppearance: String, CaseIterable, Identifiable, Hashable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }

    var caption: String {
        switch self {
        case .system: "随手机的外观设置自动切换。"
        case .light: "暖灰画布与纸白卡片。"
        case .dark: "近黑画布与石墨卡片。"
        }
    }

    var icon: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    /// 给根节点 `.preferredColorScheme` 用：nil = 不覆盖，跟随系统
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

// MARK: - 材质三档

/// liquid（液态）/ frosted（毛玻璃，默认）/ solid（纯白实色，深色为中性近黑卡）。
enum ThemeMaterial: String, CaseIterable, Identifiable, Hashable {
    case liquid
    case frosted
    case solid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .liquid: "液态"
        case .frosted: "毛玻璃"
        case .solid: "纯白实色"
        }
    }

    var caption: String {
        switch self {
        case .liquid: "重点卡片与浮动控件用液态玻璃，普通卡片降为毛玻璃，列表行实色。"
        case .frosted: "卡片与浮动控件用毛玻璃材质，列表行实色。"
        case .solid: "卡片与列表随外观切换，始终使用实色。"
        }
    }

    var icon: String {
        switch self {
        case .liquid: "drop.fill"
        case .frosted: "square.stack.3d.up.fill"
        case .solid: "square.fill"
        }
    }
}

// MARK: - 材质解析（可查询原因）

/// 材质用在哪一层：液态只给重点卡片 / 浮动胶囊，列表行永远不套玻璃。
enum ThemeSurfaceRole: String, Hashable {
    /// 重点卡片（大数字卡、主要承载面）
    case keyCard
    /// 普通卡片（工作台格子、工具卡、阅读卡……）：T2 新增的第四档。
    /// 只有它会把液态降成毛玻璃——液态玻璃只留给重点卡片与浮动胶囊。
    case normalCard
    /// 浮动胶囊 / 页眉 / 圆钮这类游离在页面底上的控件
    case floatingCapsule
    /// 列表行：不套玻璃，一律实色
    case listRow
}

/// 为什么最后落到了这一档材质。
enum ThemeSurfaceReason: String, Equatable {
    /// 按所选材质原样生效
    case chosen
    /// 系统「降低透明度」开启：自动落 solid
    case reduceTransparency
    /// 列表行不套玻璃：自动落 solid
    case listRow
    /// 普通卡片不吸液态玻璃：液态选择下降到毛玻璃
    case normalCard

    var note: String {
        switch self {
        case .chosen: "按所选材质"
        case .reduceTransparency: "已开启降低透明度，自动改用实色"
        case .listRow: "列表行不套玻璃，用实色"
        case .normalCard: "普通卡片不吸液态玻璃，用毛玻璃"
        }
    }
}

/// 一次材质解析的结果：请求的是什么、实际用的是什么、为什么。
struct ThemeSurfaceResolution: Equatable {
    let requested: ThemeMaterial
    let effective: ThemeMaterial
    let reason: ThemeSurfaceReason

    /// 是否被降级（请求的和最终的不是同一档）
    var isDegraded: Bool { requested != effective }
}

extension ThemeMaterial {
    /// 唯一解析入口：所选材质 × 使用角色 × 降低透明度 → 实际材质 + 原因。
    ///
    /// 完整矩阵（T2 定版）：
    ///
    /// | 用户选择 | 重点卡片 | 普通卡片 | 浮动胶囊 | 列表行 |
    /// | liquid   | liquid   | frosted  | liquid   | solid  |
    /// | frosted  | frosted  | frosted  | frosted  | solid  |
    /// | solid    | solid    | solid    | solid    | solid  |
    /// | 降低透明度（任意选择） | solid | solid | solid | solid |
    ///
    /// 已有三档（keyCard / floatingCapsule / listRow）的结果一格未变。
    func resolved(role: ThemeSurfaceRole = .keyCard, reduceTransparency: Bool) -> ThemeSurfaceResolution {
        if reduceTransparency {
            return ThemeSurfaceResolution(requested: self, effective: .solid, reason: .reduceTransparency)
        }
        if role == .listRow {
            return ThemeSurfaceResolution(requested: self, effective: .solid, reason: .listRow)
        }
        // 液态只给重点卡片与浮动胶囊：普通卡片这一档自动降到毛玻璃
        if self == .liquid, role == .normalCard {
            return ThemeSurfaceResolution(requested: self, effective: .frosted, reason: .normalCard)
        }
        return ThemeSurfaceResolution(requested: self, effective: self, reason: .chosen)
    }
}

// MARK: - 一处实现的材质表面修饰器

private struct ThemeSurfaceModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let role: ThemeSurfaceRole
    /// 显式指定材质（样张要同时画三档）；nil = 读环境里的当前材质
    let materialOverride: ThemeMaterial?
    /// 浮动控件的染色（品牌绿胶囊这类）；卡片不传
    var tint: Color? = nil
    /// 浮动控件是否带交互高光（只有液态玻璃用得上）
    var interactive: Bool = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.themeMaterial) private var environmentMaterial

    func body(content: Content) -> some View {
        let palette = ThemePalette.of(scheme)
        let resolution = (materialOverride ?? environmentMaterial)
            .resolved(role: role, reduceTransparency: reduceTransparency)

        content.background {
            surface(palette: palette, effective: resolution.effective)
        }
    }

    @ViewBuilder
    private func surface(palette: ThemePalette, effective: ThemeMaterial) -> some View {
        // 三档真生效（P1-05 恢复入口时一并接通，原解析矩阵不变）：
        // solid = 系统分组卡实色面（与恢复前画面一致）；frosted = 毛玻璃材质 + 实色薄罩保可读；
        // liquid = 原生液态玻璃（解析已保证只落重点卡片/浮动胶囊，列表行与降低透明度落 solid）。
        Group {
            switch effective {
            case .solid:
                shape.fill(palette.surface)
            case .frosted:
                shape.fill(.ultraThinMaterial)
                    .overlay { shape.fill(palette.surface.opacity(0.55)) }
            case .liquid:
                Color.clear.glassEffect(liquidGlass, in: shape)
            }
        }
        .overlay {
            if let tint { shape.fill(tint) }
        }
        // 十条规范·克制边框：背景色差/描边/阴影三选一，此处只用背景色差，不再叠描边
    }

    /// 液态玻璃的样式：默认就是原来的 `Glass.regular`；
    /// 只有浮动控件才附加 tint / interactive，卡片一律不带。
    private var liquidGlass: Glass {
        var style: Glass = .regular
        if let tint { style = style.tint(tint) }
        if interactive { style = style.interactive() }
        return style
    }
}

extension View {
    /// 材质表面修饰器（唯一实现）。
    /// - Parameters:
    ///   - shape: 卡面 / 胶囊形状
    ///   - role: 重点卡片 / 普通卡片 / 浮动胶囊 / 列表行；列表行永不套玻璃
    ///   - material: 显式材质（样张用）；不传就读环境的 `themeMaterial`
    ///   - tint: 浮动控件的染色；卡片不传
    ///   - interactive: 浮动控件是否带交互高光；卡片不传（默认关）
    func themeSurface<S: InsettableShape>(
        _ shape: S,
        role: ThemeSurfaceRole = .keyCard,
        material: ThemeMaterial? = nil,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(
            ThemeSurfaceModifier(
                shape: shape,
                role: role,
                materialOverride: material,
                tint: tint,
                interactive: interactive
            )
        )
    }
}

// MARK: - 材质环境值

private struct ThemeMaterialKey: EnvironmentKey {
    static let defaultValue: ThemeMaterial = .frosted
}

extension EnvironmentValues {
    /// 由 App 根节点注入；`themeSurface` 不传显式材质时读它
    var themeMaterial: ThemeMaterial {
        get { self[ThemeMaterialKey.self] }
        set { self[ThemeMaterialKey.self] = newValue }
    }
}

// MARK: - 持久化（新键 + 旧键只读映射）

/// 外观 / 材质的取值与持久化。
///
/// 新键：
/// - `soda.theme.appearance`（String，默认 system）
/// - `soda.theme.material`（String，缺省时按旧键映射）
/// - `soda.theme.schemaVersion`（Int，当前 1）
///
/// 旧键 `visualQuality`（`VisualQuality.key`）**只读不写**：
/// - `economy`（省电）→ solid
/// - `full` / `lite` / 缺失 → frosted
@Observable
final class ThemeSettingsStore {
    static let shared = ThemeSettingsStore()

    static let appearanceKey = "soda.theme.appearance"
    static let materialKey = "soda.theme.material"
    static let schemaVersionKey = "soda.theme.schemaVersion"
    static let currentSchema = 2
    /// 旧键：只读映射，不写回
    static let legacyQualityKey = VisualQuality.key

    private let defaults = UserDefaults.standard

    /// 外观三选，默认跟随系统
    var appearance: ThemeAppearance
    /// 材质三档，默认毛玻璃（或按旧键映射）
    var material: ThemeMaterial

    init() {
        let ud = UserDefaults.standard

        appearance = ud.string(forKey: Self.appearanceKey)
            .flatMap(ThemeAppearance.init(rawValue:)) ?? .system

        if let raw = ud.string(forKey: Self.materialKey),
           let stored = ThemeMaterial(rawValue: raw) {
            material = stored
        } else {
            // 旧键只读映射：省电 → solid，其余（含 lite / full / 没存过）→ frosted
            let legacyRaw = ud.string(forKey: Self.legacyQualityKey)
            material = Self.legacyMaterial(from: legacyRaw)
        }

        if ud.integer(forKey: Self.schemaVersionKey) < Self.currentSchema {
            // T4：壁纸库与节日主题整体退役——旧键和用户存过的壁纸照片删一次（只删一次）
            Self.retireLegacyWallpaper(ud)
            ud.set(Self.currentSchema, forKey: Self.schemaVersionKey)
        }
    }

    /// T4 退役清理：壁纸库 / 节日主题删掉之后，把还留在本机的旧键和壁纸照片文件清一次。
    /// 只动壁纸 / 节日 / 节日强调色这几组键；`visualQuality`（旧视觉效果键）保留只读映射，
    /// 自定义强调色（`accent.customLight` / `accent.customDark`）也不碰。
    private static func retireLegacyWallpaper(_ defaults: UserDefaults) {
        let legacyKeys = [
            "wallpaper.kind.light",
            "wallpaper.kind.dark",
            "wallpaper.paletteVersion",
            "festival.follow",
            "festival.applied",
            "festival.snapshot",
            "accent.festivalTheme",
            "accent.version"
        ]
        legacyKeys.forEach { defaults.removeObject(forKey: $0) }

        if let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            for name in ["wallpaper-light.jpg", "wallpaper-dark.jpg"] {
                try? FileManager.default.removeItem(at: base.appendingPathComponent(name))
            }
        }
    }

    /// 旧键 → 新材质（只读映射表，供验收与测试查询）
    static func legacyMaterial(from raw: String?) -> ThemeMaterial {
        raw == VisualQuality.economy.rawValue ? .solid : .frosted
    }

    /// 选外观：立刻写新键，重启保持
    func setAppearance(_ value: ThemeAppearance) {
        guard value != appearance else { return }
        appearance = value
        defaults.set(value.rawValue, forKey: Self.appearanceKey)
    }

    /// 选材质：立刻写新键，重启保持（旧键一个字节都不碰）
    func setMaterial(_ value: ThemeMaterial) {
        guard value != material else { return }
        material = value
        defaults.set(value.rawValue, forKey: Self.materialKey)
    }
}

// MARK: - T1 页面背景（唯一入口）

extension ThemePalette {
    /// 按「已存外观选择 + 当前系统外观」解析出这一帧该用哪套令牌。
    /// 选浅色 / 深色时直接给对应令牌，不依赖 trait 是否已经跟上；跟随系统时看系统外观。
    static func resolved(appearance: ThemeAppearance, system: ColorScheme) -> ThemePalette {
        switch appearance {
        case .system: return .of(system)
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// 同上：这一帧是不是深色（开屏图标、介绍页等要按明暗选前景色的地方用）
    static func isDark(appearance: ThemeAppearance, system: ColorScheme) -> Bool {
        switch appearance {
        case .system: return system == .dark
        case .light: return false
        case .dark: return true
        }
    }
}

/// 页面最底层的那一块令牌底色（T1）。
/// 只负责颜色本身：铺满的地方由调用方 `.ignoresSafeArea()`，卡片内 / 标题带只填自己的 bounds。
/// 读 `ThemeSettingsStore.shared.appearance`：外观三选在侧边栏、Sheet、全屏弹窗里也同一口径。
struct PageBackgroundFill: View {
    @Environment(\.colorScheme) private var scheme
    @State private var theme = ThemeSettingsStore.shared

    var body: some View {
        ThemePalette.resolved(appearance: theme.appearance, system: scheme).background
    }
}

extension View {
    /// 全 App 页面最底层背景（T1）：统一铺令牌 `background`，钻到上下安全区，不再铺壁纸。
    func pageBackground() -> some View {
        background { PageBackgroundFill().ignoresSafeArea() }
    }
}

// MARK: - Paper presentation and resolved colors

extension ThemeAppearance {
    func resolved(in inherited: ColorScheme) -> ColorScheme {
        colorScheme ?? inherited
    }
}

/// A sheet/cover has its own hosting traits. Pass the presenting page's scheme,
/// then observe the live preference rather than reading UIScreen.main inside a child.
/// Explicit SwiftUI colors and the presentation trait now receive the same scheme.
private struct PaperPresentationModifier: ViewModifier {
    let inherited: ColorScheme
    @State private var theme = ThemeSettingsStore.shared

    func body(content: Content) -> some View {
        let scheme = theme.appearance.resolved(in: inherited)
        content
            .environment(\.colorScheme, scheme)
            .preferredColorScheme(theme.appearance.colorScheme)
            .tint(Brand.tint(for: scheme))
    }
}

extension View {
    func paperPresentation(inherited: ColorScheme) -> some View {
        modifier(PaperPresentationModifier(inherited: inherited))
    }
}

/// Used by list/card rows to avoid trait-dependent UIColor snapshots cached by List.
private struct PaperRowFillModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.listRowBackground(ThemePalette.of(scheme).surface)
    }
}

extension View {
    func paperRowFill() -> some View { modifier(PaperRowFillModifier()) }
}

// MARK: - 外观选择的窗口级同步（覆盖 Sheet / 全屏弹窗）

/// 根节点的 `.preferredColorScheme` 只管到它自己的展示；全屏盖上来 / 弹出来的那一层
/// 不会自动继承 trait。这里把外观三选直接写到窗口的 `overrideUserInterfaceStyle`：
/// 同一个窗口里的 Sheet、fullScreenCover、侧边栏、导航栈全部同步转深 / 转浅。
struct WindowAppearanceSync: UIViewRepresentable {
    var appearance: ThemeAppearance

    typealias UIViewType = ProbeView

    func makeUIView(context: Context) -> ProbeView { ProbeView() }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.apply(appearance)
    }

    final class ProbeView: UIView {
        private var pending: ThemeAppearance = .system

        override func didMoveToWindow() {
            super.didMoveToWindow()
            applyPending()
        }

        func apply(_ appearance: ThemeAppearance) {
            pending = appearance
            applyPending()
        }

        private func applyPending() {
            let style: UIUserInterfaceStyle
            switch pending {
            case .system: style = .unspecified
            case .light: style = .light
            case .dark: style = .dark
            }

            if let window, window.overrideUserInterfaceStyle != style {
                window.overrideUserInterfaceStyle = style
            }
            // Only update the hosting window; leave other Appwright/scene windows alone.
            // Presentations explicitly inherit the app appearance at their SwiftUI boundary.
        }
    }
}

// MARK: - Soda 全局设计系统（十条规范，2026-12-23，方向 B）

/// 间距体系（pt）：亲密性 + 留白纪律。相关内容紧凑，模块拉开。
enum SodaSpacing {
    static let iconText: CGFloat = 4
    static let titleSubtitle: CGFloat = 8
    static let group: CGFloat = 8
    static let actions: CGFloat = 12
    static let cardPadding: CGFloat = 16
    static let pageMargin: CGFloat = 20
    static let keyCardPadding: CGFloat = 24
    static let section: CGFloat = 28
}

/// 同心圆角：内圆角 = 外圆角 − 内边距，最低 0。
enum SodaRadius {
    static func inner(outer: CGFloat, padding: CGFloat) -> CGFloat { max(0, outer - padding) }
    static let cardOuter: CGFloat = 24
    static let cardInner: CGFloat = 16
    static let sheetOuter: CGFloat = 28
    static let sheetInner: CGFloat = 20
}
