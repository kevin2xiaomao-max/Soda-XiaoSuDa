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

/// 全 App 唯一的强调色（绿）：浅色 #146B52 / 深色 #2FBF71。
/// 只给这几处：图标、选中态（底栏/侧边栏胶囊/今天圆点）、主按钮、已完成对勾、标记已收、开屏中线。
/// 每屏绿只做点缀：不铺大面积底，不把金额和正文数字染绿。
enum Brand {
    /// 强调色：默认就是定版绿。节日主题包（圣诞 / 春节 / …）开着的时候跟着主题换一个色，
    /// 节过又回到绿。读的是 `ThemeAccent` 里的存储属性，所以一换主题，
    /// 用到强调色的地方会自己重画。
    static var color: Color { ThemeAccent.shared.tint }

    /// 导出图片固定用浅色版本（分享出去的图不跟主题跑）
    static let light = Color(rgb: 0x146B52)

    /// 状态胶囊里的「完成 / 已收」是语义绿，不跟主题换（否则红色会被读成警告）
    static func uiColor(dark: Bool) -> UIColor { dark ? .hex(0x2FBF71) : .hex(0x146B52) }
}

/// 全 App 唯一的警告色（朱砂红）：浅色 #B23A2E / 深色 #E8695C。
/// 只给逾期、待送晚了、预算超支、临期提醒——出现即代表要处理，不做装饰、不铺底。
/// 第 61 轮换了色相：原来是橙（深色 #FF9F0A），它 14%/26% 铺在深色玻璃上
/// 就是一层金棕——用户要求「全 App 不要金色」，所以换到朱砂这一线（和春节的朱砂同一个色相）。
enum Warning {
    static let color = Color(uiColor: UIColor { trait in
        Warning.uiColor(dark: trait.userInterfaceStyle == .dark)
    })

    /// 小字用：同一色相在浅色下压深一档（#8A2B1F）、深色下提亮一档（#FFB6AA），
    /// 才能在 14%/22% 的同色浅底胶囊上守住 4.5:1；色相不变，不算新增颜色。
    static let ink = Color(uiColor: UIColor { trait in
        Warning.inkUIColor(dark: trait.userInterfaceStyle == .dark)
    })

    static func uiColor(dark: Bool) -> UIColor { dark ? .hex(0xE8695C) : .hex(0xB23A2E) }

    static func inkUIColor(dark: Bool) -> UIColor { dark ? .hex(0xFFB6AA) : .hex(0x8A2B1F) }
}

/// 全 App 只有这三层颜色，所有页面都从这取，不各写一套（色值写死，不走系统分组色）：
/// 底 浅 #F7F7F1 暖白 / 深 #061A13 深墨绿；卡片 浅 #FCFDF8 / 深 #0C251C；
/// 分隔线 浅 #E3E7DD / 深 #1E3B2E。深色只有这一个色族，和壁纸、侧边栏、玻璃卡同源。
enum Paper {
    // 第 68 轮定版：全 App 只有一套色族——
    // 深色是**深墨绿**（和光晕壁纸同一族），浅色是**暖白 + 浅墨绿**。
    // 首页、侧边栏、底栏、卡片、设置、阅读、小工具、功能介绍全部从这三个色值出，不再各写一套黑白。

    /// 两档底的色值：**全 App 只在这里写一次**。
    /// 需要「按指定外观画底」的地方（开屏、功能介绍的光晕底、分享卡）用下面的 `night` / `day`，
    /// 不要在各自文件里再写一遍十六进制——那正是各屏底色差一点点的来源。
    static let darkBaseRGB: UInt32 = 0x061A13
    static let lightBaseRGB: UInt32 = 0xF7F7F1

    /// 写死外观的两档实色底（不随系统外观变）
    static let night = Color(rgb: darkBaseRGB)
    static let day = Color(rgb: lightBaseRGB)

    static let backgroundUIColor = UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor.hex(darkBaseRGB)
            : UIColor.hex(lightBaseRGB)
    }

    static let cardUIColor = UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? .hex(0x0C251C)
            : .hex(0xFCFDF8)
    }

    static let hairlineUIColor = UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? .hex(0x1E3B2E)
            : .hex(0xE3E7DD)
    }

    static let background = Color(uiColor: backgroundUIColor)
    static let card = Color(uiColor: cardUIColor)
    static let hairline = Color(uiColor: hairlineUIColor)

    /// 页面底：上浅下暖的极淡渐变。只为给上面的玻璃卡一点可折射的层次，
    /// 色差控制在 4% 以内（浅 #FAF9F6→#F0EDE4，深 #0B0B0D→#141A16）
    static let pageGradient = LinearGradient(
        colors: [Color(uiColor: backgroundUIColor), Color(uiColor: pageWarmBottomUIColor)],
        startPoint: .top,
        endPoint: .bottom
    )

    static let pageWarmBottomUIColor = UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? .hex(0x0B2119)
            : .hex(0xEFF2E9)
    }

    /// 渐变走到总高度 t（0…1）那一档的颜色。吸顶标题块用它对齐自己那一段的底色，
    /// 不然渐变页上会出现一条发白/发灰的硬边。
    static func band(_ t: Double) -> Color {
        Color(uiColor: UIColor { trait in
            let dark = trait.userInterfaceStyle == .dark
            let top: (Double, Double, Double) = dark ? (0x06, 0x1A, 0x13) : (0xF7, 0xF7, 0xF1)
            let bottom: (Double, Double, Double) = dark ? (0x0B, 0x21, 0x19) : (0xEF, 0xF2, 0xE9)
            let k = min(1, max(0, t))
            return UIColor(
                red: (top.0 + (bottom.0 - top.0) * k) / 255,
                green: (top.1 + (bottom.1 - top.1) * k) / 255,
                blue: (top.2 + (bottom.2 - top.2) * k) / 255,
                alpha: 1
            )
        })
    }
}

extension View {
    /// 列表/表单用中性实色底，行仍走系统分组样式。
    /// 滚动边缘不用系统自动的柔和渐变模糊（那样内容会像蒙一层白雾）：
    /// 顶部改成明确的硬边界，底部干脆交给底栏自己的液态玻璃，只留自然折射。
    func paperBackground() -> some View {
        scrollContentBackground(.hidden)
            // 全局壁纸（默认晨光网格 / 深藏青，可换成照片），玻璃卡就靠它当折射源。
            // 背景要自己 ignore 安全区：不然状态栏下面和底栏后面会露出 TabView 的黑底，
            // 看着就是两条实色黑带（也正是底栏透不出壁纸的原因）。
            .background { WallpaperBackground().ignoresSafeArea() }
            // 上下两道滚动边缘都关掉：系统默认那层会把壁纸糊成一片白雾。
            // 顶部由 PageHeader 的不透明标题带负责，底部交给底栏自己的液态玻璃。
            .scrollEdgeEffectHidden(true, for: .top)
            .scrollEdgeEffectHidden(true, for: .bottom)
    }

    /// 分区脚注（**List + cardRow** 的页面用这个，Form 请用 `formNote()`）。
    /// **不要**再用 `Section(footer:)`：这套配置下分区页脚的高度算不准，多行文字会被挤到
    /// 上一行/下一行上叠成一团（TodoListView 的「清除已完成」也只能从页脚搬到行里）。
    /// 所以脚注一律做成同一分区的最后一行：这里的行底本来就是清掉的，卡片由上面的
    /// `cardRow(bottom: true)` 封口，所以它落在卡外、贴在卡下方。
    func sectionNote() -> some View {
        modifier(ListSectionNoteModifier())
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
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.top, 6)
            .padding(.bottom, 6)
            // 壁纸可能是照片，标题块取壁纸同一档的颜色（照片取平均色，再混一层罩子）
            .background { PageBandBackground() }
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
        GeometryReader { geo in
            let screen = UIScreen.main.bounds.size
            let frame = geo.frame(in: .global)
            WallpaperFill(size: screen)
                // 整张壁纸同尺寸、同原点：往上/往左推掉带子自己在窗口里的偏移，
                // 带子里留下的就正好是它那一截
                .offset(x: -frame.minX, y: -frame.minY)
        }
        .clipped()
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
    /// 角标底：浅色深灰、深色中灰，上面永远白字
    static let badgeFill = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0x4A / 255, green: 0x4A / 255, blue: 0x4D / 255, alpha: 1)
            : UIColor(red: 0x55 / 255, green: 0x55 / 255, blue: 0x58 / 255, alpha: 1)
    })

    /// 侧边栏选中行的底：中性半透明，浅深两色都只是「压暗/提亮」一层
    static let rowFill = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(white: 1, alpha: 0.11)
            : UIColor(white: 0, alpha: 0.06)
    })
}

/// 文字层次：名字粗黑；金额、说明这类「退一步但还得看清」的字用这里的次要墨。
/// 系统的 .secondary 浅色下只有 ~3.2:1，小字发飘；这一档是加深过的中性灰：
/// 浅 #5B5953（白底 7.0:1、纸底 6.7:1），深 #B3B2AC（卡底 8.6:1、底 9.3:1）。
/// 全 App 的次级文字都从这里取，不再直接用 .secondary。
enum Ink {
    static let secondary = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0xCF / 255, green: 0xE0 / 255, blue: 0xD6 / 255, alpha: 1)
            : UIColor(red: 0x4B / 255, green: 0x55 / 255, blue: 0x4D / 255, alpha: 1)
    })

    /// 再轻一档：脚注、提示、占位说明这类「可读但不是正文」的字。
    /// 第 10 轮加深：玻璃换 `.clear` 后卡面不再自带一层白，照片壁纸（亮度只保到 0.55）
    /// 上旧的 #6E6C66 只有 3.8:1。现在浅 #575650（壁纸 5.4:1、照片 4.7:1）/ 深 #C6C5BF（壁纸 5.1:1）。
    static let tertiary = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0xB4 / 255, green: 0xC9 / 255, blue: 0xBD / 255, alpha: 1)
            : UIColor(red: 0x59 / 255, green: 0x63 / 255, blue: 0x5B / 255, alpha: 1)
    })

    /// 行内可点的信息（地址、电话）：墨色 + 下划线，不用蓝色链接色
    static let link = Color(uiColor: .label)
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

/// 全 App 统一的圆角：卡片、选中行底、搜索框、新建菜单一律 12，不许再另写数值
enum Radius {
    static let base: CGFloat = 12
    /// 分组卡 / 大卡：玻璃卡统一 24（第 41 轮从 20 提到 24）
    static let card: CGFloat = 24
    /// 弹层（实色 `solidPanel`、确认卡、放大的小卡）：统一 32
    static let sheet: CGFloat = 32
    /// 圆形小控件的直径（加号、设置这类圆钮）
    static let control: CGFloat = 44
    /// 卡片与卡片之间的间距：全 App 统一 12（List 的 listSectionSpacing、卡片栈都用它）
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
            let alpha: CGFloat
            if dark {
                switch self {
                case .neutral: alpha = 0.30
                case .warning: alpha = 0.14
                case .success: alpha = 0.18
                }
            } else {
                alpha = 0.22
            }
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
            return StatusTone.textColor(self, dark: dark).withAlphaComponent(dark ? 0.45 : 0.30)
        })
    }

    private static func hue(_ tone: StatusTone, dark: Bool) -> UIColor {
        switch tone {
        case .neutral:
            return dark
                ? UIColor(red: 0.62, green: 0.62, blue: 0.66, alpha: 1)
                : UIColor(red: 0.36, green: 0.36, blue: 0.39, alpha: 1)
        case .warning:
            // 定版橙：只出现在逾期 / 待送晚了 / 预算超支
            return Warning.uiColor(dark: dark)
        case .success:
            // 和 Brand 同一个绿，胶囊底就是它的 22% / 30%
            return Brand.uiColor(dark: dark)
        }
    }

    private static func textColor(_ tone: StatusTone, dark: Bool) -> UIColor {
        switch tone {
        case .neutral:
            return dark
                ? UIColor(red: 0.90, green: 0.90, blue: 0.93, alpha: 1)
                : UIColor(red: 0.23, green: 0.23, blue: 0.25, alpha: 1)
        case .warning:
            return Warning.inkUIColor(dark: dark)
        case .success:
            // 深色提到 #8CF2C2：绿底的亮度已经把浅绿字吃掉了，字得比底亮一档
            return dark
                ? UIColor(red: 0.549, green: 0.949, blue: 0.761, alpha: 1)
                : UIColor(red: 0.04, green: 0.29, blue: 0.22, alpha: 1)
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

    /// 深色下「绿字压绿底」对比只有 3.8:1：底改用定版深绿 #146B52，字改白（6.4:1）；
    /// 浅色保持绿 22% 浅底 + 深绿字（8:1）不动。
    private var inkColor: Color {
        if settled { return Ink.secondary }
        return scheme == .dark ? .white : StatusTone.success.ink
    }

    private var fillStyle: AnyShapeStyle {
        if settled { return AnyShapeStyle(Neutral.rowFill) }
        if scheme == .dark { return AnyShapeStyle(Brand.light) }
        return AnyShapeStyle(StatusTone.success.fill)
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
                        settled
                            ? AnyShapeStyle(Paper.hairline)
                            : (scheme == .dark ? AnyShapeStyle(Color.white.opacity(0.22)) : AnyShapeStyle(StatusTone.success.stroke)),
                        lineWidth: 0.75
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
            .glassControl(Circle())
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
    var strength: GlassStrength = .light

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: top ? Radius.card : 0,
            bottomLeadingRadius: bottom ? Radius.card : 0,
            bottomTrailingRadius: bottom ? Radius.card : 0,
            topTrailingRadius: top ? Radius.card : 0,
            style: .continuous
        )
    }

    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets(top: 10, leading: 32, bottom: 10, trailing: 32))
            .listRowSeparator(.hidden)
            .listRowBackground(
                // 一层液态玻璃替掉实色白块：折射、边缘高光、内侧阴影都在 GlassBackdrop 里
                GlassBackdrop(
                    shape: shape,
                    strength: strength,
                    showsTopEdge: top,
                    showsBottomEdge: bottom,
                    // 一霍行拼成一张卡：阴影只在最后一行投一次（同屏阴影面 ≤3）
                    showsShadow: bottom
                )
                    .overlay(alignment: .bottom) {
                        if !bottom {
                            Rectangle()
                                .fill(Paper.hairline.opacity(0.45))
                                .frame(height: 0.5)
                                .padding(.horizontal, 16)
                        }
                    }
                    .padding(.horizontal, 16)
            )
    }
}

extension View {
    /// 分组列表里的一行卡片底；单行时 top 与 bottom 都给 true
    func cardRow(top: Bool = false, bottom: Bool = false, strong: Bool = false) -> some View {
        modifier(CardRowModifier(top: top, bottom: bottom, strength: strong ? .strong : .light))
    }

    /// 单独一行自成一张卡
    func cardRow(strong: Bool = false) -> some View {
        modifier(CardRowModifier(top: true, bottom: true, strength: strong ? .strong : .light))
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
            .foregroundStyle(Color(uiColor: .systemBackground))
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.7 : 1))
            )
            .contentShape(RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
            // 按下缩到 0.97，松开回弹（减弱动效时不缩）
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(Motion.scale(reduceMotion), value: configuration.isPressed)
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
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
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
        Text((isExpense ? "−" : "") + Money.text(value))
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
