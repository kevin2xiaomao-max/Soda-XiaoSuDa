import SwiftUI
import UIKit

// MARK: - 节日主题包

/// 四套节日主题：圣诞 / 春节 / 端午 / 中秋 + 一张场景壁纸（冬日雪景），一共五套。
/// 每个主题 = 一张壁纸（`WallpaperKind` 里的节日色板）+ 一个强调色（全 App 的绿临时让位）。
/// 一个都不用金色：圣诞走深松绿 + 酒红 + 暖白，春节走朱砂红 + 暖白，端午走艾草绿 + 竹青 + 米白，
/// 中秋走月色蓝灰 + 月白，玉兔和桂花都是蓝灰 / 月白的矢量，不描金。
/// （第 46 轮把中秋并进过冬景；第 50 轮按用户要求恢复：蓝灰和冬景的雪坡分得开了，月、兔、桂是它自己的东西。）
/// 冬日雪景是场景壁纸，不在这里：不跟日子、不改强调色，纯手选。
enum FestivalTheme: String, CaseIterable, Identifiable, Hashable {
    case christmas, springFestival, dragonBoat, midAutumn

    var id: String { rawValue }

    var title: String {
        switch self {
        case .christmas: "圣诞"
        case .springFestival: "春节"
        case .dragonBoat: "端午"
        case .midAutumn: "中秋"
        }
    }

    /// 壁纸页那一行小字：说清这张是什么颜色
    var note: String {
        switch self {
        case .christmas: "深松绿 · 红 · 暖白，带雪点"
        case .springFestival: "中国红 · 朱砂 · 暖白"
        case .dragonBoat: "艾草绿 · 竹青 · 米白"
        case .midAutumn: "月色蓝灰 · 月白，带玉兔与桂花"
        }
    }

    var icon: String {
        switch self {
        case .christmas: "snowflake"
        case .springFestival: "house.fill"
        case .dragonBoat: "leaf.fill"
        case .midAutumn: "moon.stars"
        }
    }

    /// 对应的壁纸色板
    var kind: WallpaperKind {
        switch self {
        case .christmas: .christmas
        case .springFestival: .springFestival
        case .dragonBoat: .dragonBoat
        case .midAutumn: .midAutumn
        }
    }

    /// 强调色：浅色压深一档、深色提亮一档，压在纸面和深底上都还看得清字。
    /// 中秋是灰蓝（不是金、也不是绿）：浅 #35577A（纸面 7.1:1）/ 深 #9CC0E4（卡底 9:1）。
    var accentLight: UInt32 {
        switch self {
        case .christmas: 0xA3232F
        case .springFestival: 0xA82C24
        case .dragonBoat: 0x1B6B5E
        case .midAutumn: 0x35577A
        }
    }

    var accentDark: UInt32 {
        switch self {
        case .christmas: 0xF0736F
        case .springFestival: 0xF2837A
        case .dragonBoat: 0x58D6BC
        case .midAutumn: 0x9CC0E4
        }
    }

    // MARK: 日子

    /// 这一天是不是这个节的正日子（春节 / 端午 / 中秋按农历，圣诞按公历 12 月 25）
    func happens(on day: Date) -> Bool {
        let gregorian = Calendar.current

        switch self {
        case .christmas:
            let comps = gregorian.dateComponents([.month, .day], from: day)
            return comps.month == 12 && comps.day == 25
        case .springFestival:
            return Self.lunarMatch(day, month: 1, day: 1)
        case .dragonBoat:
            return Self.lunarMatch(day, month: 5, day: 5)
        case .midAutumn:
            return Self.lunarMatch(day, month: 8, day: 15)
        }
    }

    /// 农历比对：闰月不算（闰腊月、闰五月都不是正日子）
    private static func lunarMatch(_ day: Date, month: Int, day dayOfMonth: Int) -> Bool {
        var lunar = Calendar(identifier: .chinese)
        lunar.timeZone = .current
        let comps = lunar.dateComponents([.month, .day], from: day)
        return comps.isLeapMonth != true && comps.month == month && comps.day == dayOfMonth
    }

    /// 节前 3 天到节后 2 天都算「过节」：提前换上有心气，过了两天再收起来
    func windowDay(around date: Date) -> Date? {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: date)
        for offset in -3...2 {
            guard let candidate = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            if happens(on: candidate) { return candidate }
        }
        return nil
    }

    /// 今天在哪个节日的窗口里
    static func active(on date: Date = .now) -> FestivalTheme? {
        allCases.first { $0.windowDay(around: date) != nil }
    }

    /// 往后最近的一个节（自动开关关着时，页面上也要说清「最近的是哪个」）
    static func upcoming(after date: Date = .now) -> (theme: FestivalTheme, day: Date)? {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: date)
        for offset in 0...400 {
            guard let candidate = calendar.date(byAdding: .day, value: offset, to: today) else { break }
            if let theme = allCases.first(where: { $0.happens(on: candidate) }) {
                return (theme, candidate)
            }
        }
        return nil
    }
}

// MARK: - 强调色

/// 全 App 的强调色。默认就是那个绿（`#146B52` / `#2FBF71`）；
/// 节日主题开着的时候跟着主题换（酒红 / 朱砂红 / 青绿 / 灰蓝），节过切回绿。
///
/// 用 `@Observable` 存：`Brand.color` 每次都读一眼 `theme`，
/// 所以换主题时本来就在重画的地方会自己跟上，不需要把每个视图都接一遍。
@Observable
final class ThemeAccent {
    static let shared = ThemeAccent()

    private static let key = "accent.festivalTheme"
    private static let versionKey = "accent.version"
    /// 颜色转换页里自己设的强调色（浅 / 深各一个十六进制）
    private static let customLightKey = "accent.customLight"
    private static let customDarkKey = "accent.customDark"
    private let defaults = UserDefaults.standard

    /// nil = 定版绿
    var theme: FestivalTheme?

    /// 手动设的强调色：设过就先按它走（不吃节日主题那一套），能随时恢复品牌绿。
    /// 存的是两位十六进制而不是 `Color`：要跨启动、要能改回默认。
    private(set) var custom: UInt32?

    init() {
        theme = defaults.string(forKey: Self.key).flatMap(FestivalTheme.init(rawValue:))
        // 第 41 轮：之前测节日主题留下的强调色（红 / 橙 / 蓝灰）收回成品牌绿，
        // 否则新装的界面一进来就是满屏红调，不像 \(Soda.name)。
        if defaults.integer(forKey: Self.versionKey) < 1 {
            theme = nil
            custom = nil
            defaults.set("", forKey: Self.key)
            defaults.removeObject(forKey: Self.customLightKey)
            defaults.removeObject(forKey: Self.customDarkKey)
            defaults.set(1, forKey: Self.versionKey)
        }
        if let light = defaults.object(forKey: Self.customLightKey) as? NSNumber {
            let dark = (defaults.object(forKey: Self.customDarkKey) as? NSNumber)?.uint32Value ?? light.uint32Value
            custom = light.uint32Value
            customDark = dark
        }
    }

    /// 自定义色的深色版本（浅色那个存在 `custom` 里）
    private var customDark: UInt32?

    func set(_ theme: FestivalTheme?) {
        self.theme = theme
        defaults.set(theme?.rawValue ?? "", forKey: Self.key)
    }

    /// 手动设一套强调色：浅色 + 深色，并把节日主题让开（不然两边一直抢）
    func setCustom(light: UInt32, dark: UInt32) {
        custom = light
        customDark = dark
        defaults.set(NSNumber(value: light), forKey: Self.customLightKey)
        defaults.set(NSNumber(value: dark), forKey: Self.customDarkKey)
        theme = nil
        defaults.set("", forKey: Self.key)
    }

    /// 恢复品牌绿（节日色也一起让开）
    func clearCustom() {
        custom = nil
        customDark = nil
        defaults.removeObject(forKey: Self.customLightKey)
        defaults.removeObject(forKey: Self.customDarkKey)
    }

    /// 浅色 / 深色各自一套取值
    var hexes: (light: UInt32, dark: UInt32) {
        if let custom {
            return (custom, customDark ?? custom)
        }
        guard let theme else { return (0x146B52, 0x2FBF71) }
        return (theme.accentLight, theme.accentDark)
    }

    /// 跟随系统明暗的强调色
    var tint: Color {
        // 这一句真的读到 theme：视图正文里取强调色时，Observation 就把依赖记下了
        let pair = hexes
        return Color(uiColor: UIColor { trait in
            UIColor.hex(trait.userInterfaceStyle == .dark ? pair.dark : pair.light)
        })
    }
}

// MARK: - 自动跟节日

/// 「自动跟节日」的开关和已经套上的那个节。
/// 启动、回前台各跑一遍 `refreshAuto()`：到了换主题，过了切回默认，
/// 用户自己又改过壁纸的（手动选别的）就不再顶回去，直到下一个节。
@Observable
final class FestivalThemeStore {
    static let shared = FestivalThemeStore()

    private static let followKey = "festival.follow"
    private static let appliedKey = "festival.applied"
    private let defaults = UserDefaults.standard

    /// 自动跟节日
    var follow: Bool
    /// 自动套上的那个节（nil = 没套）
    var applied: FestivalTheme?

    init() {
        follow = defaults.bool(forKey: Self.followKey)
        applied = defaults.string(forKey: Self.appliedKey).flatMap(FestivalTheme.init(rawValue:))
    }

    func setFollow(_ value: Bool) {
        follow = value
        defaults.set(value, forKey: Self.followKey)
        if value { refreshAuto() }
    }

    /// 启动 / 回前台走一遍：该换的换，该收的收
    func refreshAuto(on date: Date = .now) {
        guard follow else { return }
        let active = FestivalTheme.active(on: date)
        guard active?.rawValue != applied?.rawValue else { return }
        apply(active)
    }

    /// 把一个节（或 nil = 恢复默认）套到浅色和深色两张壁纸上，强调色跟着换
    func apply(_ theme: FestivalTheme?) {
        let store = WallpaperStore.shared
        if let theme {
            store.setKind(theme.kind, for: .light)
            store.setKind(theme.kind, for: .dark)
        } else if store.lightKind.isFestivalTheme || store.darkKind.isFestivalTheme {
            store.setKind(.dawn, for: .light)
            store.setKind(.glowInk, for: .dark)
        }
        ThemeAccent.shared.set(theme)
        applied = theme
        defaults.set(theme?.rawValue ?? "", forKey: Self.appliedKey)
    }

    /// 启动对账：壁纸和强调色必须出自同一套。
    /// 第 41 轮的迁移把强调色收回成品牌绿（测试留下的红 / 橙），
    /// 但壁纸可能还停在节日那张、`applied` 也还记着那个节 —— 那样 `refreshAuto()`
    /// 看见 active == applied 就直接返回，壁纸停在节日、强调色却是绿的，一直对不上。
    /// 这里先把两边对齐，再让调用方去跑 `refreshAuto()` / `syncAccent()`。
    func reconcile() {
        let store = WallpaperStore.shared
        guard let theme = store.lightKind.festivalTheme ?? store.darkKind.festivalTheme else {
            // 壁纸是平时的：强调色交给 syncAccent() 重算
            return
        }
        if ThemeAccent.shared.theme == nil {
            // 强调色已被迁移收回品牌绿：壁纸也一起回默认（迁移的本意就是不再满屏红）
            store.setKind(.dawn, for: .light)
            store.setKind(.glowInk, for: .dark)
            applied = nil
            defaults.set("", forKey: Self.appliedKey)
        } else {
            // 两边都在节日上：强调色和 `applied` 都对齐到壁纸那个节
            ThemeAccent.shared.set(theme)
            applied = theme
            defaults.set(theme.rawValue, forKey: Self.appliedKey)
        }
    }

    /// 壁纸页手动改过壁纸：强调色按「现在两张里有没有节日主题」重算
    func syncAccent() {
        ThemeAccent.shared.set(WallpaperStore.shared.lightKind.festivalTheme
            ?? WallpaperStore.shared.darkKind.festivalTheme)
    }
}
