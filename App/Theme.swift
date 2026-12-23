import SwiftUI

extension UIColor {
    /// 颜色字面量（一位不差地按定版色值写）
    static func hex(_ rgb: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// 全 App 唯一的强调色：系统蓝（浅 #007AFF / 深 #0A84FF），可在颜色转换页自定义。
/// 只给这几处：图标、选中态（底栏/侧边栏胶囊/今天圆点）、主按钮、开屏中线。
enum Brand {
    /// 强调色：默认系统蓝；颜色转换页手动设过自定义强调色时按它走，随时能恢复默认。
    static var color: Color { ThemeAccent.shared.tint }
    static func tint(for scheme: ColorScheme) -> Color {
        let pair = ThemeAccent.shared.hexes
        return Color(rgb: scheme == .dark ? pair.dark : pair.light)
    }

    static func foreground(for scheme: ColorScheme) -> Color {
        let pair = ThemeAccent.shared.hexes
        let rgb = scheme == .dark ? pair.dark : pair.light
        func linear(_ shift: UInt32) -> Double {
            let c = Double((rgb >> shift) & 255) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0) > 0.179 ? .black : .white
    }

    static var onColor: Color {
        let pair = ThemeAccent.shared.hexes
        return Color(uiColor: UIColor { trait in
            let rgb = trait.userInterfaceStyle == .dark ? pair.dark : pair.light
            func linear(_ shift: UInt32) -> Double {
                let c = Double((rgb >> shift) & 255) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            let luminance = 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
            return luminance > 0.179 ? .black : .white
        })
    }

    /// 导出图片固定用浅色版本（分享出去的图不跟主题跑）
    static let light = Color(rgb: 0x146B52)

    static func uiColor(dark: Bool) -> UIColor { dark ? .hex(0x2FBF71) : .hex(0x146B52) }
}

/// 警告色：系统橙（逾期、待送晚了、预算超支、临期提醒）。
enum Warning {
    static let color = Color(uiColor: UIColor { trait in
        Warning.uiColor(dark: trait.userInterfaceStyle == .dark)
    })

    /// 小字用：同色相压深 / 提亮一档，在浅底胶囊上守住对比度。
    static let ink = Color(uiColor: UIColor { trait in
        Warning.inkUIColor(dark: trait.userInterfaceStyle == .dark)
    })

    static func uiColor(dark: Bool) -> UIColor { dark ? .hex(0xFF9F0A) : .hex(0xC2410C) }

    static func inkUIColor(dark: Bool) -> UIColor { dark ? .hex(0xFFB340) : .hex(0xA35200) }
}

/// 成功 / 已收：系统绿，不跟品牌强调色走。
enum Success {
    static let color = Color(uiColor: UIColor { trait in
        Success.uiColor(dark: trait.userInterfaceStyle == .dark)
    })

    static let ink = Color(uiColor: UIColor { trait in
        Success.inkUIColor(dark: trait.userInterfaceStyle == .dark)
    })

    static func uiColor(dark: Bool) -> UIColor { dark ? .hex(0x30D158) : .hex(0x34C759) }

    static func inkUIColor(dark: Bool) -> UIColor { dark ? .hex(0x6EE7A0) : .hex(0x1B7A3D) }
}

/// 全 App 的三层系统语义色：分组页底 / 分组卡片 / 分隔线。
/// 直接走系统分组色，深浅与对比度由系统负责。
enum Paper {
    /// 两档底的色值（导出 / 固定外观用）
    static let darkBaseRGB: UInt32 = 0x0E0E10
    static let lightBaseRGB: UInt32 = 0xE8E5DF

    /// 写死外观的两档实色底（不随系统外观变）
    static let night = Color(rgb: darkBaseRGB)
    static let day = Color(rgb: lightBaseRGB)

    static let backgroundUIColor = UIColor { $0.userInterfaceStyle == .dark ? .hex(0x0E0E10) : .hex(0xE8E5DF) }
    static let cardUIColor = UIColor { $0.userInterfaceStyle == .dark ? .hex(0x28282D) : .hex(0xF8F7F4) }
    static let hairlineUIColor = UIColor { $0.userInterfaceStyle == .dark ? .hex(0x414145) : .hex(0xD7D3CC) }

    static let background = Color(uiColor: backgroundUIColor)
    static let card = Color(uiColor: cardUIColor)
    static let hairline = Color(uiColor: hairlineUIColor)

    static let pageGradient = LinearGradient(
        colors: [Color(uiColor: backgroundUIColor), Color(uiColor: backgroundUIColor)],
        startPoint: .top,
        endPoint: .bottom
    )

    static let pageWarmBottomUIColor = backgroundUIColor

    // Paper R3: two neutral card tones, shared with the drawer.
    static func ink(for scheme: ColorScheme) -> Color {
        Color(rgb: scheme == .dark ? 0x1C1C20 : 0x18181C)
    }
    static let onInk = Color(rgb: 0xF6F4EF)
    static let onInkSoft = Color(rgb: 0xAAA8A5)
    static let inkLine = Color.white.opacity(0.10)

    static func band(_ t: Double) -> Color { background }
}

// Reference memo typography: native Dynamic Type, rounded SF for digits/Latin,
// system Chinese fallback. Keep long-form text in the standard body style.
enum PaperType {
    static let pageTitle = Font.system(.title2, design: .rounded, weight: .heavy)
    static let headline = Font.system(.headline, design: .rounded, weight: .heavy)
    static let action = Font.system(.subheadline, design: .rounded, weight: .bold)
    static let number = Font.system(.largeTitle, design: .rounded, weight: .heavy)
    static let metric = Font.system(.title, design: .rounded, weight: .heavy)
    static let cardLabel = Font.system(.caption, design: .rounded, weight: .semibold)
    static let section = Font.system(.caption2, design: .rounded, weight: .heavy)

}

extension View {
    /// 列表/表单用中性实色底，行仍走系统分组样式。
    /// 滚动边缘不用系统自动的柔和渐变模糊（那样内容会像蒙一层白雾）：
    /// 顶部改成明确的硬边界，底部干脆交给底栏自己的液态玻璃，只留自然折射。
    func paperBackground() -> some View {
        scrollContentBackground(.hidden)
            // 页面底：系统分组背景；分组列表走系统 insetGrouped，行底由系统分组卡提供。
            .background { PageBackgroundFill().ignoresSafeArea() }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Radius.gap)
    }

    /// 分区脚注（**List + cardRow** 的页面用这个，Form 请用 `formNote()`）。
    /// **不要**再用 `Section(footer:)`：这套配置下分区页脚的高度算不准，多行文字会被挤到
    /// 上一行/下一行上叠成一团（TodoListView 的「清除已完成」也只能从页脚搬到行里）。
    /// 所以脚注一律做成同一分区的最后一行：这里的行底本来就是清掉的，卡片由上面的
    /// `cardRow(bottom: true)` 封口，所以它落在卡外、贴在卡下方。
    func sectionNote() -> some View {
        self
            .font(.footnote)
            .foregroundStyle(Ink.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .padding(.top, 2)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }

    /// 分区脚注（**Form** 的页面用这个）。
    /// Form 的分组卡是系统按**行底**画的：行底一清、内距归零，卡片的圆角下缘就没了，
    /// 上一行收成方角、脚注浮在壁纸上，整段像被拦腰切断。所以这里只改文字样式，
    /// 行底与内距全部保持系统默认：脚注留在卡里、和上面的文字左对齐、卡下缘照常圆角。
    func formNote() -> some View {
        modifier(FormSectionNoteModifier())
    }

    /// 分区标题：整行铺一层和页面同色的不透明底（行底也给一层，滚动时正文不会从标题后面透出重影）
    func pinnedHeader() -> some View {
        self
            .font(.footnote)
            .textCase(nil)
            .foregroundStyle(Ink.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 6)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

/// List + cardRow 的分区脚注：字号 13pt，左右和卡片内容同一个 32，行底清掉、
/// 行高按内容算。它落在卡片外（卡片由上面的 cardRow(bottom:) 封口）。
private struct ListSectionNoteModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.footnote)
            .foregroundStyle(Ink.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 32)
            .padding(.top, 2)
            .padding(.bottom, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

/// Form 的分区脚注：**不动行底、不动内距**，只把文字降一档。
/// 保留系统默认行底，分组卡的下缘才画得出圆角；左右内距也跟上面几行一致。
private struct FormSectionNoteModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.footnote)
            .foregroundStyle(Ink.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 吸顶标题块的不透明底：就是**背后那张壁纸本身**，按带子在屏幕上的纵坐标裁下来一截。
/// 以前是按自己的 y 位置重算一遍网格平均色 + 光晕（`bandMeshColors`），
/// 一重算就总差一点：浅色壁纸上一眼就能看到三条不贴壁纸的灰带。
/// 现在是同一张网格、同一道光晕、同一张照片的同一截像素，颜色/亮度/渐变逐像素对齐。
/// 仍然完全不透明：滚过去的正文一点也透不出来。
struct PageBandBackground: View {
    var body: some View {
        // T1：页面底是令牌实色，标题带用同一块色就严丝合缝，不再裁壁纸。
        PageBackgroundFill()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension Color {
    init(rgb: UInt32) {
        self.init(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255,
            opacity: 1
        )
    }
}

/// 中性灰：角标、选中行这种「不抢戏但要看得清」的位置用它，不用红也不用绿
enum Neutral {
    /// 角标底：系统灰，上面永远白字
    static let badgeFill = Color(uiColor: .systemGray)

    /// 中性填充（选中行、次要控件底）
    static let rowFill = Color(uiColor: .tertiarySystemFill)
}

/// 文字层次：名字粗黑；金额、说明这类「退一步但还得看清」的字用这里的次要墨。
/// 系统的 .secondary 浅色下只有 ~3.2:1，小字发飘；这一档是加深过的中性灰：
/// 浅 #5B5953（白底 7.0:1、纸底 6.7:1），深 #B3B2AC（卡底 8.6:1、底 9.3:1）。
/// 全 App 的次级文字都从这里取，不再直接用 .secondary。
enum Ink {
    /// 次级文字：系统 secondaryLabel
    static let secondary = ThemePalette.current.textSecondary

    /// 第三级文字（脚注、占位说明）
    static let tertiary = Color(uiColor: .tertiaryLabel)

    /// 链接 / 可点信息：系统链接蓝
    static let link = Color(uiColor: .link)
}

/// 未完成数角标：中性灰底白字（红色只留给真正的错误）
struct CountBadge: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Neutral.badgeFill, in: Capsule())
            .accessibilityLabel("\(count) 件未完成")
    }
}

/// 全 App 统一圆角（十条规范·同心圆角）：外24/内边距8→内16；弹层28→内20。不许另写数值
enum Radius {
    /// 控件圆角（按钮、输入框）
    static let base: CGFloat = 16
    /// 分组卡 / 大卡：系统分组卡圆角
    static let card: CGFloat = SodaRadius.cardOuter
    /// 弹层（确认卡、放大的小卡）
    static let sheet: CGFloat = SodaRadius.sheetOuter
    /// 圆形小控件的直径（加号、设置这类圆钮）
    static let control: CGFloat = 44
    /// 分组之间的间距（系统 grouped 列表节奏）
    static let gap: CGFloat = 12
}

// MARK: - 状态胶囊

/// 状态胶囊的语气：中性 / 提醒（橙）/ 完成（绿）。
/// 橙只给「逾期、迟到」，绿只给「已完成、已收」，其余一律中性。
/// 底色 = 同色 22%（深色 30%），字 = 同色深一号，描边 = 同一色再深一档的一圈。
enum StatusTone {
    case neutral
    case warning
    case success

    /// 浅底胶囊的浓度。深色下玻璃卡本身就带一点亮度，底再浓一档字就压不住了，
    /// 所以橙/绿在深色只取 14% / 18%，配合更亮的同色字守住 4.5:1。
    var fill: Color {
        Color(uiColor: UIColor { trait in
            let dark = trait.userInterfaceStyle == .dark
            let alpha: CGFloat = dark ? 0.26 : 0.14
            return StatusTone.hue(self, dark: dark).withAlphaComponent(alpha)
        })
    }

    /// 同色深字：浅色压暗、深色提亮，始终在同一色调里
    var ink: Color {
        Color(uiColor: UIColor { trait in
            StatusTone.textColor(self, dark: trait.userInterfaceStyle == .dark)
        })
    }

    var stroke: Color {
        Color(uiColor: UIColor { trait in
            let dark = trait.userInterfaceStyle == .dark
            return StatusTone.textColor(self, dark: dark).withAlphaComponent(dark ? 0.35 : 0.22)
        })
    }

    private static func hue(_ tone: StatusTone, dark: Bool) -> UIColor {
        switch tone {
        case .neutral: return .systemGray
        case .warning: return Warning.uiColor(dark: dark)
        case .success: return Success.uiColor(dark: dark)
        }
    }

    private static func textColor(_ tone: StatusTone, dark: Bool) -> UIColor {
        switch tone {
        case .neutral:
            return dark
                ? UIColor(white: 0.92, alpha: 1)
                : UIColor(white: 0.25, alpha: 1)
        case .warning:
            return Warning.inkUIColor(dark: dark)
        case .success:
            return Success.inkUIColor(dark: dark)
        }
    }
}

/// 全 App 唯一的状态胶囊：13pt、横 10 纵 4、胶囊形、语义浅底 + 同色深字 + 同色描边。
/// 状态一变（颜色、文字长短）就走同一个弹簧；减弱动效时直接切换。
struct StatusPill: View {
    let text: String
    var tone: StatusTone = .neutral
    var icon: String? = nil
    /// 分组标题右侧的计数胶囊：比正文胶囊小一号，不抢正文
    var small: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pillFont: Font {
        small ? .caption2.weight(.semibold) : .footnote.weight(.medium)
    }

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: small ? 10 : 11, weight: .bold))
            }

            Text(text)
                .font(pillFont)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .foregroundStyle(tone.ink)
        .padding(.horizontal, small ? 7 : 10)
        .padding(.vertical, small ? 2 : 4)
        .background(tone.fill, in: Capsule())
        .overlay(Capsule().strokeBorder(tone.stroke, lineWidth: small ? 0.5 : 0.75))
        .animation(Motion.pill(reduceMotion), value: text)
        .animation(Motion.pill(reduceMotion), value: tone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

extension StatusTone: Equatable {}

/// 一个状态的唯一定义：文字 + 语气 + 是否带图标。
/// 全 App 只在这几处产生状态（配送、账款、待办逾期），产生状态的地方一律走下面的工厂，
/// 好让今天页、配送列表、经营明细、全局搜索里的同一个状态长得完全一样。
struct StatusDescriptor: Equatable {
    var text: String
    var tone: StatusTone
    var icon: String? = nil

    /// VoiceOver 读法：把「·」这类分隔符读成停顿，不要念出符号
    var spoken: String {
        text.replacingOccurrences(of: " · ", with: "，")
    }
}

extension StatusDescriptor {
    /// 配送：待送（中性）/ 待送 · 晚了 X（橙）/ 已送达 时间（绿）
    static func delivery(_ delivery: Delivery) -> StatusDescriptor {
        StatusDescriptor(text: delivery.pillText, tone: delivery.statusTone)
    }

    /// 账款：只有「没收回来」的钱才需要挂状态——待收（中性）或 逾期 N 天（橙）。
    /// 已收、支出都不挂，绿只留给真正完成的那一下。
    static func entry(_ entry: LedgerEntry) -> StatusDescriptor? {
        guard !entry.isExpense, !entry.isSettled else { return nil }
        if let days = entry.overdueDays { return .overdue(days: days) }
        return StatusDescriptor(text: "待收", tone: .neutral)
    }

    /// 逾期：待办、账款、客户都用这一句
    static func overdue(days: Int) -> StatusDescriptor {
        StatusDescriptor(text: "逾期 \(days) 天", tone: .warning)
    }
}

extension StatusPill {
    /// 从状态定义直接画一颗，规格和别处完全一样
    init(_ status: StatusDescriptor, small: Bool = false) {
        self.init(text: status.text, tone: status.tone, icon: status.icon, small: small)
    }
}

/// 行内可点的一处信息（地址、电话）：墨色 + 下划线 + 前置小图标，命中区固定 44 高。
/// 不用系统蓝：这是同一行里的次要动作，不是网页链接；下划线和图标一起说明「能点」。
struct InlineActionLabel: View {
    let icon: String
    let text: String
    /// 已送达这类整行安静下去的行：可点字也降一级，但下划线保留（还能点）
    var muted: Bool = false
    var lineLimit: Int? = 2
    /// 和地址排在同一条 44 高的行里时：地址占满剩余宽度，电话只占内容宽
    var flexible: Bool = true

    private var tint: Color { muted ? Ink.secondary : Ink.link }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: icon)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)

            Text(text)
                .font(.caption)
                .foregroundStyle(tint)
                .lineLimit(lineLimit)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: flexible ? .infinity : nil, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// 待收行尾的「标记已收」。
/// 它坐在**玻璃卡里**，按「禁玻璃叠玻璃」的约束，这里用实色胶囊；
/// 按颜色分工，绿只做点缀：底是品牌绿的 22%/30% 浅底，字是同色相深绿，不铺一块绿底。
/// 点完换成中性灰胶囊、不再可点。状态标签（待送 / 已送达 / 逾期）仍是实色浅底 StatusPill。
struct SettleActionCapsule: View {
    let text: String
    var settled: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private var inkColor: Color {
        settled ? Ink.secondary : StatusTone.success.ink
    }

    private var fillStyle: AnyShapeStyle {
        settled ? AnyShapeStyle(Neutral.rowFill) : AnyShapeStyle(StatusTone.success.fill)
    }

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(inkColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(minHeight: 44)
            .background(fillStyle, in: Capsule(style: .continuous))
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(
                        settled ? AnyShapeStyle(Paper.hairline) : AnyShapeStyle(StatusTone.success.stroke),
                        lineWidth: 0.5
                    )
            }
            .animation(Motion.pill(reduceMotion), value: settled)
            .animation(Motion.pill(reduceMotion), value: text)
    }
}

/// 全 App 统一的加号：44 直径的圆钮，液态玻璃 + 中性墨色图标。
/// 工具栏（备忘、客户、配送）和侧边栏底排都是同一个形状，不再出现圆角方块
struct RoundIconLabel: View {
    let icon: String
    var iconSize: CGFloat = 17

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: iconSize, weight: .regular))
            // 锁死中性墨色：绿只留给选中行、完成勾这类强调
            .foregroundStyle(Color(uiColor: .label))
            .frame(width: Radius.control, height: Radius.control)
            // 无色玻璃底；降低透明度时自动降级成实色圆
            .paperFloat(Circle(), solid: Paper.card, button: true)
            .contentShape(Circle())
    }
}

// MARK: - 列表卡片圆角

/// iOS 26 的分组卡片圆角很大（>12），而且是系统自己裁的，改不动。
/// 所以列表走 `.inset`，每段行自己画一块**玻璃**卡底：第一行圆上角、最后一行圆下角，
/// 拼回一张圆角 20 的卡，行之间自己画一道细线。
private struct CardRowModifier: ViewModifier {
    let top: Bool
    let bottom: Bool
    /// T2：列表行走固定实色（role `.listRow`），旧 `strong` 只为保持调用签名
    var strong: Bool = false

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: top ? Radius.card : 0,
            bottomLeadingRadius: bottom ? Radius.card : 0,
            bottomTrailingRadius: bottom ? Radius.card : 0,
            topTrailingRadius: top ? Radius.card : 0,
            style: .continuous
        )
    }

    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 16))
            .listRowBackground(ThemePalette.of(scheme).surface)
            .listRowSeparatorTint(ThemePalette.of(scheme).separator.opacity(0.65))
    }
}

extension View {
    /// 分组列表里的一行卡片底；单行时 top 与 bottom 都给 true
    func cardRow(top: Bool = false, bottom: Bool = false, strong: Bool = false) -> some View {
        modifier(CardRowModifier(top: top, bottom: bottom, strong: strong))
    }

    /// 单独一行自成一张卡
    func cardRow(strong: Bool = false) -> some View {
        modifier(CardRowModifier(top: true, bottom: true, strong: strong))
    }
}

// MARK: - ScrollView 里的卡片（不用 List，就没有分区页眉/页脚的错位和滚动边缘模糊）

/// 一个分区：可选标题 + 一张圆角 8 的卡片 + 可选脚注。
/// 标题就是普通文字，不吸顶、不会和正文重叠；滚动时卡片不做透明度/位移动画。
struct CardBlock<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    /// 卡底玻璃：重点数字用 .strong，说明/清单类用 .light（便当格要有大有小）
    var strength: GlassStrength = .strong
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Ink.secondary)
                    .padding(.horizontal, 16)
                    .accessibilityAddTraits(.isHeader)
            }

            VStack(spacing: 0) { content() }
                .glassCard(strength)

            if let footer {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 卡片里的一行：左右内让 16、上下 12，行尾一道细线
struct CardLine<Content: View>: View {
    var showsDivider: Bool = true
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            content()
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)

            if showsDivider {
                Rectangle()
                    .fill(Paper.hairline)
                    .frame(height: 0.5)
                    .padding(.leading, 16)
            }
        }
    }
}

/// 墨色实心按钮：浅色黑底白字、深色白底黑字。主操作用它，不用绿
struct InkSolidButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Brand.onColor)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                    .fill(Brand.color.opacity(configuration.isPressed ? 0.75 : 1))
            )
            .contentShape(RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
    }
}

/// 两行的一行：名字一行截断，第二行灰色小字（地址或日期），金额贴右侧
struct NameLineRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let title: String
    var subtitle: String? = nil
    var amount: Double? = nil
    var isExpense: Bool = false
    var trailingText: String? = nil
    /// 状态胶囊：挂在名字下面、说明上面，和配送行同一个位置
    var status: StatusDescriptor? = nil

    /// 辅助字号下名字和金额挤一行会把名字压成「…」，改为上下堆叠（同 LedgerRowView）
    private var stacks: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        Group {
            if stacks {
                VStack(alignment: .leading, spacing: 6) {
                    titleText
                    subtitleBlock
                    trailingBlock
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        titleText

                        Spacer(minLength: 8)

                        trailingBlock
                    }

                    subtitleBlock
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var titleText: some View {
        Text(title)
            .font(.body.weight(.semibold))
            .foregroundStyle(.primary)
            // 堆叠布局下让长名字完整换行，不再截成「…」
            .lineLimit(stacks ? nil : 1)
            .truncationMode(.tail)
            .layoutPriority(stacks ? 0 : 1)
    }

    @ViewBuilder
    private var subtitleBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let status {
                StatusPill(status)
            }

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(stacks ? nil : 1)
                    .truncationMode(.tail)
            }
        }
    }

    @ViewBuilder
    private var trailingBlock: some View {
        if let amount {
            // 金额退一步：中黑、中性灰（金额中性，不拿颜色说话）
            AmountText(value: amount, isExpense: isExpense, font: .subheadline, weight: .medium, muted: true)
                // 单行布局下金额永远不被名字挤到换行或截断
                .fixedSize(horizontal: stacks ? false : true, vertical: false)
                .layoutPriority(stacks ? 0 : 2)
        } else if let trailingText {
            Text(trailingText)
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: stacks ? false : true, vertical: false)
                .layoutPriority(stacks ? 0 : 2)
        }
    }
}

/// 金额：中性色 + 等宽数字；收支靠符号和文字区分，不用红绿
struct AmountText: View {
    let value: Double
    var isExpense: Bool = false
    var font: Font = .body
    var weight: Font.Weight? = nil
    /// 已完成、已结清的单据：金额降到次要色，但仍中性等宽
    var muted: Bool = false

    var body: some View {
        // P1：全 App 的金额文字都从这一处走，跟着全局那一个开关一起藏（藏起来时只画 ••••）
        Text(Privacy.money(value, isExpense: isExpense))
            .font(weight.map { font.weight($0) } ?? font)
            .monospacedDigit()
            // 退一步的金额用次要墨（≥6.6:1），但仍中性色、仍等宽
            .foregroundStyle(muted ? Ink.secondary : Color.primary)
    }
}

/// 列表里的一行账：标题、次级说明、逾期天数、右侧金额
struct LedgerRowView: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let title: String
    var detail: String? = nil
    /// 待收 / 逾期 N 天：和今天页、配送列表同一颗胶囊
    var status: StatusDescriptor? = nil
    var amount: Double? = nil
    var isExpense: Bool = false
    var trailingText: String? = nil

    /// 超大字号时标题和金额挤在同一行会让两者都断成碎片，改为上下堆叠
    private var stacks: Bool { typeSize >= .xxLarge }

    var body: some View {
        Group {
            if stacks {
                VStack(alignment: .leading, spacing: 6) {
                    titleBlock
                    trailingBlock
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    titleBlock
                    Spacer(minLength: 8)
                    trailingBlock
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                // 堆叠布局下让长名字完整换行，不再截成“…”
                .lineLimit(stacks ? nil : 3)
                .multilineTextAlignment(.leading)

            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    // 大字号下明细可能含完整客户名，截断会丢掉时间与分类
                    .lineLimit(stacks ? nil : 2)
            }

            if let status {
                StatusPill(status)
            }
        }
    }

    @ViewBuilder
    private var trailingBlock: some View {
        if let amount {
            AmountText(value: amount, isExpense: isExpense, font: .subheadline, weight: .medium, muted: true)
        } else if let trailingText {
            Text(trailingText)
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
        }
    }
}
