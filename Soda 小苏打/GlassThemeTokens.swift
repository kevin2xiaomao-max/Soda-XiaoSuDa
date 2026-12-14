import SwiftUI

// MARK: - 主题预设（Theme Center 一期只有两个）

/// 全局玻璃主题。`off` 是默认值：走原来的 `glassEffect` 路径，**逐像素不变**。
/// `atmos` 是 Atmospheric Glass：四级玻璃层级由 `GlassThemeResolver` 统一解析。
enum GlassTheme: String, CaseIterable, Identifiable, Hashable {
    case off
    case atmos

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: "关闭"
        case .atmos: "大气玻璃"
        }
    }

    var english: String {
        switch self {
        case .off: "Off"
        case .atmos: "Atmospheric Glass"
        }
    }

    var caption: String {
        switch self {
        case .off: "和现在完全一样：卡片是系统液态玻璃，一个像素都不变。"
        case .atmos: "四级玻璃层级：填充、描边、高光、内暗边、阴影统一由主题解析，颜色由壁纸折射提供。"
        }
    }

    var icon: String {
        switch self {
        case .off: "circle.slash"
        case .atmos: "square.stack.3d.up"
        }
    }
}

// MARK: - 四级玻璃

/// 四级是**视觉层级**，不是透明度阶梯：填充、描边、高光、内暗边、阴影、圆角与内边距
/// 六个维度同时分层（D1–D6）。关掉 Material 之后四级仍然要能一眼分开。
enum GlassTier: String, CaseIterable, Identifiable, Hashable {
    case subtle
    case standard
    case elevated
    case modal

    var id: String { rawValue }

    /// 层级顺序（0 = 最薄）
    var index: Int {
        switch self {
        case .subtle: 0
        case .standard: 1
        case .elevated: 2
        case .modal: 3
        }
    }

    var code: String {
        switch self {
        case .subtle: "T1"
        case .standard: "T2"
        case .elevated: "T3"
        case .modal: "T4"
        }
    }

    var title: String {
        switch self {
        case .subtle: "Subtle"
        case .standard: "Standard"
        case .elevated: "Elevated"
        case .modal: "Modal"
        }
    }

    /// 中文一句话：这一级干什么用
    var cue: String {
        switch self {
        case .subtle: "轻薄：控件底、标签、空状态底"
        case .standard: "标准：主要内容承载面（卡片、列表分组）"
        case .elevated: "悬浮：页眉带、菜单、Toast、重点大卡"
        case .modal: "弹层：Sheet、确认卡、金额键盘"
        }
    }
}

// MARK: - 一份解析好的材质规格

/// 一个 Tier 在「当前主题 + 当前明暗 + 当前档位 + 降低透明度」下解析出来的一份规格。
/// **只在渲染时当场算，绝不进 View 的 @State / onAppear 快照**（否则切换主题要重进页面）。
struct GlassSpec {
    var tier: GlassTier = .standard
    /// true = 大气玻璃；false = 关闭（Glass 渲染走旧的液态玻璃路径）
    var isAtmos: Bool = false
    /// 实色降级：降低透明度或省电档，一律 Paper.card
    var solid: Bool = false

    // D1 填充
    var fill: Color = Paper.card
    var fillOpacity: Double = 0
    /// 实时材质：只有 T3 / T4 给（精简档与降级时清空）
    var material: Material? = nil

    // D2 / D3 / D4 边缘、高光、内暗边
    var topHighlight: Double = 0
    var strokeWidth: CGFloat = 0.75
    var edgeLeading: Double = 0.38
    var edgeMiddle: Double = 0.17
    var edgeTrailing: Double = 0.12
    var innerEdge: Double = 0.035

    // D5 外阴影
    var shadowOpacity: Double = 0
    var shadowRadius: CGFloat = 0
    var shadowY: CGFloat = 0

    // D6 圆角与内边距
    var radius: CGFloat = Radius.card
    var padding: CGFloat = 16
}

extension GlassSpec {
    /// 关闭主题：不给任何新参数，渲染方自己走旧路径
    static func off(tier: GlassTier) -> GlassSpec {
        var spec = GlassSpec()
        spec.tier = tier
        spec.isAtmos = false
        return spec
    }

    /// 实色降级：降低透明度 / 省电档
    static func solid(tier: GlassTier) -> GlassSpec {
        var spec = GlassSpec()
        spec.tier = tier
        spec.solid = true
        spec.fill = Paper.card
        spec.fillOpacity = 1
        return spec
    }

    /// 用不用 Material：只有大气玻璃的 T3 / T4 用
    var usesMaterial: Bool { material != nil }
}

// MARK: - 解析器（纯函数，无状态）

/// 唯一取值入口：主题 × 明暗 × Tier × 视觉效果档位 × 降低透明度 → 一份 `GlassSpec`。
/// 纯函数、无缓存，所以明暗 / 档位 / 主题一变，正在显示的页面当帧就换新材料。
enum GlassThemeResolver {
    static func spec(
        tier: GlassTier,
        theme: GlassTheme,
        scheme: ColorScheme,
        quality: VisualQuality,
        reduceTransparency: Bool
    ) -> GlassSpec {
        // 1. 降级优先：降低透明度、省电档 → 实色 Paper.card
        if reduceTransparency || !quality.usesGlass {
            return .solid(tier: tier)
        }

        // 2. 主题关闭 → 旧路径（渲染方走原 glassEffect 分支）
        guard theme == .atmos else { return .off(tier: tier) }

        // 3. 大气玻璃：浅 / 深两张表
        var spec = scheme == .dark ? dark(tier) : light(tier)

        // 4. 精简档：关掉 T3 / T4 的 Material，填充 / 描边 / 阴影全保留
        if quality == .lite { spec.material = nil }
        return spec
    }

    // MARK: 浅色表（GLASS-DESIGN §4.3）

    static func light(_ tier: GlassTier) -> GlassSpec {
        var spec = GlassSpec()
        spec.tier = tier
        spec.isAtmos = true
        spec.edgeMiddle = 0
        spec.edgeTrailing = 0

        switch tier {
        case .subtle:
            spec.fill = Color(rgb: 0xF8FBF6)
            spec.fillOpacity = 0.30
            spec.material = nil
            spec.topHighlight = 0.10
            spec.strokeWidth = 0.5
            spec.edgeLeading = 0.30
            spec.innerEdge = 0.020
            spec.shadowOpacity = 0
            spec.shadowRadius = 0
            spec.shadowY = 0
            spec.radius = Radius.base
            spec.padding = 12

        case .standard:
            spec.fill = Color(rgb: 0xF7FAF4)
            spec.fillOpacity = 0.42
            spec.material = nil
            spec.topHighlight = 0.14
            spec.strokeWidth = 0.75
            spec.edgeLeading = 0.38
            spec.innerEdge = 0.035
            spec.shadowOpacity = 0.05
            spec.shadowRadius = 12
            spec.shadowY = 2
            spec.radius = Radius.card
            spec.padding = 16

        case .elevated:
            spec.fill = Color(rgb: 0xF6F9F3)
            spec.fillOpacity = 0.55
            spec.material = .ultraThinMaterial
            spec.topHighlight = 0.18
            spec.strokeWidth = 0.75
            spec.edgeLeading = 0.45
            spec.innerEdge = 0.045
            spec.shadowOpacity = 0.09
            spec.shadowRadius = 22
            spec.shadowY = 6
            spec.radius = Radius.card
            spec.padding = 18

        case .modal:
            spec.fill = Color(rgb: 0xF5F8F2)
            spec.fillOpacity = 0.72
            spec.material = .regularMaterial
            spec.topHighlight = 0.20
            spec.strokeWidth = 0.75
            spec.edgeLeading = 0.50
            spec.innerEdge = 0.055
            spec.shadowOpacity = 0.16
            spec.shadowRadius = 30
            spec.shadowY = 10
            spec.radius = Radius.sheet
            spec.padding = 20
        }

        // 三段描边：左上最亮，沿边缘单调收淡（绝不粗白描边）
        spec.edgeMiddle = spec.edgeLeading * 0.45
        spec.edgeTrailing = spec.edgeLeading * 0.30
        return spec
    }

    // MARK: 深色表（GLASS-DESIGN §4.4）

    static func dark(_ tier: GlassTier) -> GlassSpec {
        var spec = GlassSpec()
        spec.tier = tier
        spec.isAtmos = true

        switch tier {
        case .subtle:
            spec.fill = Color(rgb: 0x041A12)
            spec.fillOpacity = 0.26
            spec.material = nil
            spec.topHighlight = 0.06
            spec.strokeWidth = 0.5
            spec.edgeLeading = 0.14
            spec.innerEdge = 0.10
            spec.shadowOpacity = 0
            spec.shadowRadius = 0
            spec.shadowY = 0
            spec.radius = Radius.base
            spec.padding = 12

        case .standard:
            spec.fill = Color(rgb: 0x061A13)
            spec.fillOpacity = 0.38
            spec.material = nil
            spec.topHighlight = 0.10
            spec.strokeWidth = 0.75
            spec.edgeLeading = 0.18
            spec.innerEdge = 0.14
            spec.shadowOpacity = 0.18
            spec.shadowRadius = 10
            spec.shadowY = 2
            spec.radius = Radius.card
            spec.padding = 16

        case .elevated:
            spec.fill = Color(rgb: 0x04150F)
            spec.fillOpacity = 0.52
            spec.material = .thinMaterial
            spec.topHighlight = 0.12
            spec.strokeWidth = 0.75
            spec.edgeLeading = 0.22
            spec.innerEdge = 0.16
            spec.shadowOpacity = 0.22
            spec.shadowRadius = 20
            spec.shadowY = 6
            spec.radius = Radius.card
            spec.padding = 18

        case .modal:
            spec.fill = Color(rgb: 0x061A13)
            spec.fillOpacity = 0.70
            spec.material = .regularMaterial
            spec.topHighlight = 0.14
            spec.strokeWidth = 0.75
            spec.edgeLeading = 0.26
            spec.innerEdge = 0.18
            spec.shadowOpacity = 0.28
            spec.shadowRadius = 28
            spec.shadowY = 10
            spec.radius = Radius.sheet
            spec.padding = 20
        }

        // 深色 alpha 上限 0.72：再高玻璃就退化成灰黑实心块
        spec.fillOpacity = min(spec.fillOpacity, 0.72)
        spec.edgeMiddle = spec.edgeLeading * 0.45
        spec.edgeTrailing = spec.edgeLeading * 0.30
        return spec
    }
}

// MARK: - 两档兼容映射

extension GlassStrength {
    /// 保留 `GlassStrength` 的既有语义，只多一个到 Tier 的映射：
    /// strong（更“重”的玻璃）→ elevated，light → standard。
    var tier: GlassTier {
        self == .strong ? .elevated : .standard
    }
}

// MARK: - 主题存储（持久化）

/// Theme Center 的取值与持久化。三个键都是新增的，既有 7 个键一个都没动：
/// `glassTheme`（String，默认 off）、`glassTheme.schemaVersion`（Int，默认 1）、
/// `glassTheme.enabled`（Bool，默认 false）。
@Observable
final class GlassThemeStore {
    static let shared = GlassThemeStore()

    static let themeKey = "glassTheme"
    static let schemaVersionKey = "glassTheme.schemaVersion"
    static let enabledKey = "glassTheme.enabled"
    static let currentSchema = 1

    private let defaults = UserDefaults.standard

    /// 选过的那个预设（关了也记着，方便再打开）
    private var preset: GlassTheme
    /// 开关：与预设解耦
    private var enabled: Bool

    /// 当前真正生效的主题
    var theme: GlassTheme { enabled && preset == .atmos ? .atmos : .off }

    /// 记着的那一项（UI 里「上次选的」）
    var remembered: GlassTheme { preset }

    init() {
        // 旧版本没有这个键：读出默认 off，不做任何破坏性迁移
        preset = defaults.string(forKey: Self.themeKey).flatMap(GlassTheme.init(rawValue:)) ?? .off
        enabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? false
        if defaults.integer(forKey: Self.schemaVersionKey) < Self.currentSchema {
            defaults.set(Self.currentSchema, forKey: Self.schemaVersionKey)
        }
    }

    /// 选一个预设：选中 atmos 就同时打开开关；选 off 只关开关、仍记着 atmos
    func select(_ value: GlassTheme) {
        switch value {
        case .atmos:
            preset = .atmos
            enabled = true
        case .off:
            enabled = false
        }
        persist()
    }

    /// 把当前状态写回（写入即持久：不依赖退到后台或退出）
    private func persist() {
        defaults.set(preset.rawValue, forKey: Self.themeKey)
        defaults.set(enabled, forKey: Self.enabledKey)
        defaults.set(Self.currentSchema, forKey: Self.schemaVersionKey)
    }
}

// MARK: - 注入

private struct GlassThemeKey: EnvironmentKey {
    static let defaultValue: GlassTheme = .off
}

extension EnvironmentValues {
    /// 由 App 根节点注入；玻璃渲染器认它。默认 off = 既有表现。
    var glassTheme: GlassTheme {
        get { self[GlassThemeKey.self] }
        set { self[GlassThemeKey.self] = newValue }
    }
}
