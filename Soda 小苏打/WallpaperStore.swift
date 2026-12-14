import SwiftUI
import CoreImage
import UIKit

// MARK: - 壁纸仓库（含照片管理）
//
// 从 Wallpaper.swift 拆出来（第 34 轮）：选择的读写、照片的落盘 / 缩小 / 模糊 / 平均色 / 罩子。
// 一条逻辑都没改。

/// 浅色/深色各存一份选择（内置网格或照片），照片存在 Application Support，重启不丢。
/// 全部在本机：不上传、不联网、不写 iCloud。
@Observable
final class WallpaperStore {
    static let shared = WallpaperStore()

    private let defaults = UserDefaults.standard
    private static let lightKindKey = "wallpaper.kind.light"
    private static let darkKindKey = "wallpaper.kind.dark"
    private static let versionKey = "wallpaper.paletteVersion"
    private static let currentVersion = 7

    var lightKind: WallpaperKind
    var darkKind: WallpaperKind

    var lightPhoto: UIImage?
    var darkPhoto: UIImage?

    /// 照片的平均色（吸顶标题要拿它当不透明底、算罩子）
    var lightPhotoAverage: UIColor?
    var darkPhotoAverage: UIColor?

    private static let ciContext = CIContext(options: [.workingColorSpace: NSNull()])

    init() {
        lightKind = Self.loadKind(defaults: defaults, key: Self.lightKindKey, fallback: .dawn)
        darkKind = Self.loadKind(defaults: defaults, key: Self.darkKindKey, fallback: .glowInk)
        lightPhoto = UIImage(contentsOfFile: Self.fileURL(light: true).path)
        darkPhoto = UIImage(contentsOfFile: Self.fileURL(light: false).path)
        // 平均色不落盘：重启后从照片再算一次（1×1 抽色，几乎不花时间）
        lightPhotoAverage = lightPhoto.flatMap { Self.averageColor(of: $0) }
        darkPhotoAverage = darkPhoto.flatMap { Self.averageColor(of: $0) }

        // 色板换代（第 6 轮：5 张网格渐变）：旧版本存下的单选值已经不再对应新色板，
        // 回到各自的默认（浅色晨光 / 深色深藏青）；用户自己的照片保留。
        if defaults.integer(forKey: Self.versionKey) < 2 {
            lightKind = lightPhoto == nil ? .dawn : .photo
            darkKind = darkPhoto == nil ? .moss : .photo
            defaults.set(lightKind.rawValue, forKey: Self.lightKindKey)
            defaults.set(darkKind.rawValue, forKey: Self.darkKindKey)
        }
        // 第 8 轮：纯黑被设到了浅色上。黑壁纸在浅色下必须被压成一片灰（否则字看不见），
        // 既不是晨光也看不出网格；浅色退回晨光，深色的选择原封不动。
        if defaults.integer(forKey: Self.versionKey) < 3, lightKind == .black {
            lightKind = .dawn
            defaults.set(WallpaperKind.dawn.rawValue, forKey: Self.lightKindKey)
        }
        // 第 13 轮（深色主题定版）：深色默认壁纸从「深藏青」换成「墨绿光晕」。
        // 没自己选过照片的（包括一直用默认深藏青的）都换过来；自己设了照片的不动。
        if defaults.integer(forKey: Self.versionKey) < 4, darkPhoto == nil, darkKind != .photo {
            darkKind = .moss
            defaults.set(WallpaperKind.moss.rawValue, forKey: Self.darkKindKey)
        }
        // 第 41 轮：深色默认再换一次——从「墨绿光晕」网格换成新的「墨绿光」光晕壁纸（纯黑底 + 一团光）。
        // 只动还在用旧默认（墨绿光晕）的；自己选过别的、设了照片的都不动。
        if defaults.integer(forKey: Self.versionKey) < 5, darkPhoto == nil, darkKind == .moss {
            darkKind = .glowInk
            defaults.set(WallpaperKind.glowInk.rawValue, forKey: Self.darkKindKey)
        }
        // 同上一次迁移：之前测节日主题留下的圣诞 / 春节壁纸收回去，深色落到墨绿光。
        if defaults.integer(forKey: Self.versionKey) < 5 {
            if lightKind.isFestivalTheme {
                lightKind = .dawn
                defaults.set(WallpaperKind.dawn.rawValue, forKey: Self.lightKindKey)
            }
            if darkKind.isFestivalTheme, darkPhoto == nil {
                darkKind = .glowInk
                defaults.set(WallpaperKind.glowInk.rawValue, forKey: Self.darkKindKey)
            }
        }
        // 第 46 轮：元宵、中秋两套壁纸删了。旧的选择不默默回默认——
        // 元宵 → 春节（同为正月暖红）、中秋 → 冬日雪景（同为夜色蓝灰），同一套色相里最近的那张。
        // 第 50 轮中秋恢复了，但这条迁移不改：已经迁到冬景的人就留在冬景（不强制改回），
        // 想要中秋自己到壁纸页里选（那时 paletteVersion 已经是 7，不再走迁移）。
        // 上面 < 5 那次迁移已经把更早的节日壁纸收回默认了，这里只接 v5 存下的旧值。
        if defaults.integer(forKey: Self.versionKey) < 6 {
            var migrated: FestivalTheme?
            if let replaced = Self.replacedKind(for: defaults.string(forKey: Self.lightKindKey)) {
                lightKind = replaced
                defaults.set(replaced.rawValue, forKey: Self.lightKindKey)
                migrated = replaced.festivalTheme ?? migrated
            }
            if let replaced = Self.replacedKind(for: defaults.string(forKey: Self.darkKindKey)) {
                darkKind = replaced
                defaults.set(replaced.rawValue, forKey: Self.darkKindKey)
                migrated = replaced.festivalTheme ?? migrated
            }
            // 迁到春节时强调色也得跟上：不然启动对账（reconcile）发现壁纸是节日、强调色是绿，
            // 会把壁纸又打回晨光。
            if let migrated { ThemeAccent.shared.set(migrated) }
        }
        // 第 47 轮：做浅色四套截图时临时铺上的节日 / 冬景壁纸收回默认（晨光 / 墨绿光），
        // 强调色由启动的 syncAccent() 重算回品牌绿。用户自己选的照样只收这一次（改版本号后就没事了）。
        if defaults.integer(forKey: Self.versionKey) < 7 {
            if lightKind.isFestivalTheme || lightKind == .winter {
                lightKind = .dawn
                defaults.set(WallpaperKind.dawn.rawValue, forKey: Self.lightKindKey)
            }
            if darkKind.isFestivalTheme || darkKind == .winter, darkPhoto == nil {
                darkKind = .glowInk
                defaults.set(WallpaperKind.glowInk.rawValue, forKey: Self.darkKindKey)
            }
        }
        defaults.set(Self.currentVersion, forKey: Self.versionKey)
    }

    /// 删掉的两套壁纸的旧存值 → 现在留在页面上的那张
    private static func replacedKind(for raw: String?) -> WallpaperKind? {
        switch raw {
        case "yuanxiao", "lantern", "lanternFestival":
            return .springFestival
        case "midAutumn", "midautumn", "moonFestival":
            return .winter
        default:
            return nil
        }
    }

    // MARK: 读

    func kind(for scheme: ColorScheme) -> WallpaperKind {
        scheme == .dark ? darkKind : lightKind
    }

    func photo(for scheme: ColorScheme) -> UIImage? {
        scheme == .dark ? darkPhoto : lightPhoto
    }

    /// 是否两边都是默认（恢复默认按钮的禁用态）
    var isDefault: Bool {
        lightKind == .dawn && darkKind == .glowInk && lightPhoto == nil && darkPhoto == nil
    }

    // MARK: 写

    func setKind(_ kind: WallpaperKind, for scheme: ColorScheme) {
        guard kind.spec != nil else { return }
        if scheme == .dark {
            darkKind = kind
            defaults.set(kind.rawValue, forKey: Self.darkKindKey)
        } else {
            lightKind = kind
            defaults.set(kind.rawValue, forKey: Self.lightKindKey)
        }
    }

    /// 把一个槽位恢复到某个选择（**含照片**）。
    /// `setKind` 对 `.photo` 不生效（照片没有色板），而节日主题结束后要把用户原来的照片还原，
    /// 所以单独走这一条：照片文件一直在磁盘上，重新读一次就行。
    /// （A1 审计的最小修复用：节日不再吞掉用户自己选的壁纸。）
    @discardableResult
    func restoreKind(_ kind: WallpaperKind, for scheme: ColorScheme) -> Bool {
        let light = scheme != .dark
        if kind == .photo {
            guard let image = UIImage(contentsOfFile: Self.fileURL(light: light).path) else { return false }
            if light {
                lightKind = .photo
                lightPhoto = image
                lightPhotoAverage = Self.averageColor(of: image)
                defaults.set(WallpaperKind.photo.rawValue, forKey: Self.lightKindKey)
            } else {
                darkKind = .photo
                darkPhoto = image
                darkPhotoAverage = Self.averageColor(of: image)
                defaults.set(WallpaperKind.photo.rawValue, forKey: Self.darkKindKey)
            }
            return true
        }
        guard kind.spec != nil else { return false }
        setKind(kind, for: scheme)
        return true
    }

    /// 存一张相册照片（会先缩到 1000pt 以内做高斯模糊，免得滚动时反复算模糊）
    @discardableResult
    func setPhoto(_ data: Data, for scheme: ColorScheme) -> Bool {
        guard let prepared = Self.prepare(data) else { return false }
        let url = Self.fileURL(light: scheme != .dark)
        do {
            try prepared.jpeg.write(to: url, options: .atomic)
        } catch {
            return false
        }

        if scheme == .dark {
            darkKind = .photo
            darkPhoto = prepared.image
            darkPhotoAverage = prepared.average
            defaults.set(WallpaperKind.photo.rawValue, forKey: Self.darkKindKey)
        } else {
            lightKind = .photo
            lightPhoto = prepared.image
            lightPhotoAverage = prepared.average
            defaults.set(WallpaperKind.photo.rawValue, forKey: Self.lightKindKey)
        }
        return true
    }

    func reset(_ scheme: ColorScheme) {
        if scheme == .dark {
            darkKind = .glowInk
            darkPhoto = nil
            darkPhotoAverage = nil
            defaults.set(WallpaperKind.glowInk.rawValue, forKey: Self.darkKindKey)
            try? FileManager.default.removeItem(at: Self.fileURL(light: false))
        } else {
            lightKind = .dawn
            lightPhoto = nil
            lightPhotoAverage = nil
            defaults.set(WallpaperKind.dawn.rawValue, forKey: Self.lightKindKey)
            try? FileManager.default.removeItem(at: Self.fileURL(light: true))
        }
    }

    func resetAll() {
        reset(.light)
        reset(.dark)
    }

    // MARK: 照片的罩子（文字对比度）

    /// 照片已经模糊过，但亮度不可控：按平均色算一个够用的白/黑罩子。
    /// 浅色要白到背景亮度 ≥0.55（次要墨 ≥4.8:1），深色要黑到 ≤0.08（次要墨 ≥5.0:1）。
    func photoVeil(for scheme: ColorScheme) -> Double {
        let light = scheme != .dark
        let average = light ? lightPhotoAverage : darkPhotoAverage
        guard let average else { return light ? 0.80 : 0.72 }

        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 1)
        average.getRed(&r, green: &g, blue: &b, alpha: &a)

        var veil: CGFloat = light ? 0.55 : 0.50
        while veil < 0.90 {
            let nr = light ? r + (1 - r) * veil : r * (1 - veil)
            let ng = light ? g + (1 - g) * veil : g * (1 - veil)
            let nb = light ? b + (1 - b) * veil : b * (1 - veil)
            let l = WallpaperColor.luminance(nr, ng, nb)
            if light ? l >= 0.55 : l <= 0.08 { break }
            veil += 0.03
        }
        // 模糊后的照片仍可能有亮块：再多压一档
        return Double(min(veil + 0.06, 0.92))
    }

    // MARK: 存储

    private static func loadKind(defaults: UserDefaults, key: String, fallback: WallpaperKind) -> WallpaperKind {
        guard
            let raw = defaults.string(forKey: key),
            let kind = WallpaperKind(rawValue: raw),
            kind.spec != nil
        else { return fallback }
        return kind
    }

    private static func directory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        if !FileManager.default.fileExists(atPath: base.path) {
            try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        }
        return base
    }

    private static func fileURL(light: Bool) -> URL {
        directory().appendingPathComponent(light ? "wallpaper-light.jpg" : "wallpaper-dark.jpg")
    }

    // MARK: 照片处理：缩小 + 高斯模糊 + 平均色

    private static func prepare(_ data: Data) -> (image: UIImage, jpeg: Data, average: UIColor)? {
        guard let original = UIImage(data: data) else { return nil }

        let maxEdge: CGFloat = 1000
        let longest = max(original.size.width, original.size.height)
        let scale = longest > maxEdge ? maxEdge / longest : 1
        let size = CGSize(width: max(1, original.size.width * scale), height: max(1, original.size.height * scale))

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let downsized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            original.draw(in: CGRect(origin: .zero, size: size))
        }

        guard let ci = CIImage(image: downsized) else { return nil }
        let average = averageColor(ciImage: ci) ?? UIColor.systemGray

        // 模糊一次就存下来：壁纸是静态层，滚动时不再重算
        let blurred = ci
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 26])
            .cropped(to: ci.extent)

        guard
            let cg = ciContext.createCGImage(blurred, from: ci.extent),
            let jpeg = UIImage(cgImage: cg).jpegData(compressionQuality: 0.9)
        else { return nil }

        return (UIImage(cgImage: cg), jpeg, average)
    }

    private static func averageColor(of image: UIImage) -> UIColor? {
        guard let ci = CIImage(image: image) else { return nil }
        return averageColor(ciImage: ci)
    }

    private static func averageColor(ciImage: CIImage) -> UIColor? {
        guard let filter = CIFilter(name: "CIAreaAverage") else { return nil }
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: ciImage.extent), forKey: kCIInputExtentKey)
        guard let output = filter.outputImage else { return nil }

        var bitmap = [UInt8](repeating: 0, count: 4)
        ciContext.render(
            output,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        return UIColor(
            red: CGFloat(bitmap[0]) / 255,
            green: CGFloat(bitmap[1]) / 255,
            blue: CGFloat(bitmap[2]) / 255,
            alpha: 1
        )
    }
}
