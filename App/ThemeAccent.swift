import SwiftUI
import UIKit

// MARK: - 强调色
//
// T4：节日主题（圣诞 / 春节 / 端午 / 中秋）连壁纸带强调色整套退役，这里只剩两件事：
// 1. 黑白极简（浅 #000000 / 深 #FFFFFF）——默认、也是恢复后的那一档；
// 2. 颜色转换页手动设的一套自定义强调色（浅 / 深各一个十六进制），随时能恢复黑白极简。
//
// 用 `@Observable` 存：`Brand.color` 每次都读一眼 `hexes`，
// 所以改强调色时本来就在重画的地方会自己跟上，不需要把每个视图都接一遍。

@Observable
final class ThemeAccent {
    static let shared = ThemeAccent()

    /// 颜色转换页里自己设的强调色（浅 / 深各一个十六进制）
    private static let customLightKey = "accent.customLight"
    private static let customDarkKey = "accent.customDark"
    /// 退役的旧键：节日主题退役后启动时清一次（只清节日留下的，自定义色不碰）
    private static let legacyFestivalKey = "accent.festivalTheme"
    private static let legacyVersionKey = "accent.version"

    private let defaults = UserDefaults.standard

    /// 手动设的强调色：设过就先按它走，能随时恢复黑白极简。
    /// 存的是两位十六进制而不是 `Color`：要跨启动、要能改回默认。
    private(set) var custom: UInt32?

    /// 自定义色的深色版本（浅色那个存在 `custom` 里）
    private var customDark: UInt32?

    init() {
        // 节日主题退役：旧键删一次（之前自动跟节日可能把强调色留在酒红 / 朱砂 / 灰蓝上）
        if defaults.object(forKey: Self.legacyFestivalKey) != nil {
            defaults.removeObject(forKey: Self.legacyFestivalKey)
        }
        if defaults.object(forKey: Self.legacyVersionKey) != nil {
            defaults.removeObject(forKey: Self.legacyVersionKey)
        }

        if let light = defaults.object(forKey: Self.customLightKey) as? NSNumber {
            let dark = (defaults.object(forKey: Self.customDarkKey) as? NSNumber)?.uint32Value ?? light.uint32Value
            custom = light.uint32Value
            customDark = dark
        }
    }

    /// 手动设一套强调色：浅色 + 深色
    func setCustom(light: UInt32, dark: UInt32) {
        custom = light
        customDark = dark
        defaults.set(NSNumber(value: light), forKey: Self.customLightKey)
        defaults.set(NSNumber(value: dark), forKey: Self.customDarkKey)
    }

    /// 恢复黑白极简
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
        return (0x000000, 0xFFFFFF)
    }

    /// 跟随系统明暗的强调色
    var tint: Color {
        // 这一句真的读到 custom / customDark：视图正文里取强调色时，Observation 就把依赖记下了
        let pair = hexes
        return Color(uiColor: UIColor { trait in
            UIColor.hex(trait.userInterfaceStyle == .dark ? pair.dark : pair.light)
        })
    }
}
