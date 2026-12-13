import SwiftUI

// MARK: - 壁纸种类
//
// 从 Wallpaper.swift 拆出来（第 34 轮）：种类、色板数据、以及「按明暗取一格颜色」的口径。
// 数据一个字节没改。

/// 5 张内置「网格渐变」壁纸 + 相册照片。
///
/// 网格用 SwiftUI 的 `MeshGradient` 画（3×3 控制点，颜色就是定版色板）；
/// 渲染时按当前明暗把每个网格点朝白/黑推一档，保证正文（含次要墨）对比度 ≥4.5:1。
/// 壁纸只是玻璃卡的折射源：不上传、不联网、不写 iCloud。
enum WallpaperKind: String, CaseIterable, Identifiable, Hashable {
    case dawn, moss, navy, aurora, sage, black, photo
    // 节日主题包（第 40 轮；第 50 轮恢复中秋）：圣诞 / 春节 / 端午 / 中秋。都不要金色。
    case christmas, springFestival, dragonBoat, midAutumn
    // 场景壁纸（第 46 轮）：不是节日，不按日子自动上，也不改强调色。
    case winter
    // 光晕壁纸（第 41 轮）：纯黑底 + 中央偏上一大团柔和光晕。深色默认换成「墨绿光」。
    case glowInk, glowDeep, glowTeal, glowAmber

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dawn: "晨光网格"
        case .moss: "墨绿光晕"
        case .navy: "深藏青"
        case .aurora: "深海极光"
        case .sage: "鼠尾草绿"
        case .black: "纯黑"
        case .photo: "照片"
        case .christmas: "圣诞"
        case .springFestival: "春节"
        case .dragonBoat: "端午"
        case .midAutumn: "中秋"
        case .winter: "冬日雪景"
        case .glowInk: "墨绿光"
        case .glowDeep: "深海蓝"
        case .glowTeal: "青蓝"
        case .glowAmber: "暖橙棕"
        }
    }

    /// 内置网格的色板；照片没有
    var spec: WallpaperSpec? {
        switch self {
        case .dawn: .dawn
        case .moss: .moss
        case .navy: .navy
        case .aurora: .aurora
        case .sage: .sage
        case .black: .black
        case .photo: nil
        case .christmas: .christmas
        case .springFestival: .springFestival
        case .dragonBoat: .dragonBoat
        case .midAutumn: .midAutumn
        case .winter: .winter
        case .glowInk: .glowInk
        case .glowDeep: .glowDeep
        case .glowTeal: .glowTeal
        case .glowAmber: .glowAmber
        }
    }

    /// 内置网格（照片是单独一个入口）。四张光晕壁纸排在最前：深色的默认就是第一张。
    static let builtIns: [WallpaperKind] = [
        .glowInk, .glowDeep, .glowTeal, .glowAmber,
        .dawn, .moss, .navy, .aurora, .sage, .black
    ]

    /// 四张光晕壁纸：纯黑底 + 一大团柔和光晕，深色主题的门面
    static let haloPack: [WallpaperKind] = [.glowInk, .glowDeep, .glowTeal, .glowAmber]

    /// 节日主题包：壁纸页里单独一节（和「内置网格」分开），一换壁纸也跟着换强调色
    static let festivalPack: [WallpaperKind] = [.christmas, .springFestival, .dragonBoat, .midAutumn]

    /// 场景壁纸：只换壁纸、不换强调色（品牌绿照旧），也不跟日子自动切
    static let scenePack: [WallpaperKind] = [.winter]

    /// 这张壁纸属于哪个节日主题包；普通壁纸返回 nil
    var festivalTheme: FestivalTheme? {
        switch self {
        case .christmas: .christmas
        case .springFestival: .springFestival
        case .dragonBoat: .dragonBoat
        case .midAutumn: .midAutumn
        default: nil
        }
    }

    var isFestivalTheme: Bool { festivalTheme != nil }

    /// 旧调用点沿用「内置渐变」这个名字
    static let gradients: [WallpaperKind] = builtIns

    /// 吸顶标题按壁纸位置取色时用的上下两端（未做明暗补偿的原始色）
    var baseStops: (top: UInt32, bottom: UInt32)? {
        guard let spec else { return nil }
        return (spec.top, spec.bottom)
    }

    /// 浅色 / 深色各自的默认壁纸
    static func defaultKind(for scheme: ColorScheme) -> WallpaperKind {
        scheme == .dark ? .glowInk : .dawn
    }
}

// MARK: - 网格色板

/// 壁纸里的一团光晕：玻璃改 .clear 之后，卡面很透，壁纸必须有东西可折射。
/// 深色下光晕比网格点亮一档（`WallpaperColor.glowColor`，亮度上限 0.15 而不是 0.07）：
/// 卡面下面还垫着 24% 黑，白字仍有 6:1 以上，光晕才真的能从玻璃里透出颜色。
/// 浅色下光晕走 `glowColor` 的纸面口径（兑白量由壁纸自己的 `lightWash` / `lightTarget` 定）。
struct WallpaperGlow {
    let rgb: UInt32
    let center: UnitPoint
    /// 半径，按屏高的倍数算
    let radius: Double
    let opacity: Double
}

/// 节日 / 场景装饰层：Canvas 矢量画的松枝、窗花、竹叶、雪坡这一类。
/// 一条硬约束：装饰**永不写文字**（所以小字 ≥10pt 这条对它天然成立）、不响应点击、
/// 整体不透明度 ≤0.55（深）/ ≤0.30（浅），卡片正文区只允许 ≤0.12 的浅纹。
enum FestiveDecor: String {
    case none, christmas, springFestival, dragonBoat, midAutumn, winter
}

/// 一张网格渐变壁纸：上下两端基色 + 行优先的 3×3 网格点色（0…8）+ 几团光晕。
struct WallpaperSpec {
    let top: UInt32
    let bottom: UInt32
    let cells: [UInt32]
    /// 光晕团：画在网格之上，给玻璃卡当折射源
    var glows: [WallpaperGlow] = []
    /// 顶部白雾强度（晨光第 10 轮翻倍到 0.12）
    var sheen: Double = 0.06
    /// 雪点密度（0…1）：圣诞和冬日雪景用，画在装饰之上
    var snow: Double = 0
    /// 雪点飘落速度倍数（1 = 圣诞那张；冬日雪景更慢）
    var snowSpeed: Double = 1
    /// 雪点大小倍数
    var snowSize: Double = 1
    /// 节日 / 场景装饰（松枝、窗花、竹叶、雪坡…）：Canvas 矢量、静态
    var decor: FestiveDecor = .none
    /// 浅色专用色板（9 个网格点，行优先）：给了就**原样**用，不再做亮度补偿。
    /// 五张壁纸的浅色版都是这么手调出来的 —— 各自一套色相（暖白 / 薄荷 / 雾蓝 / 淡青 / 灰绿 / 中性灰），
    /// 亮度都 ≥ 0.63：一级墨黑字 ≥12:1、次要墨 #4F4D48 ≥5.4:1、三级墨 #575650 ≥4.7:1，彼此一眼分得开。
    /// 没给（晨光、照片）就走 `WallpaperColor.softenToPaper` 的老算法。
    var lightCells: [UInt32]? = nil
    /// 浅色下光晕兑白多少（0…0.6）：兑得越少，光晕颜色越浓
    var lightWash: Double = 0.35
    /// 浅色下光晕的目标亮度（0.60…0.86）
    var lightTarget: Double = 0.74
    /// 光晕壁纸：网格整张纯黑，只画一大团光晕；不画顶部白雾
    var halo: Bool = false

    /// 3×3 控制点（0…1）。正规矩形网格，中间一格留 0.5，
    /// 吸顶标题按行平均取色时才对得上。
    var points: [SIMD2<Float>] {
        [
            [0, 0], [0.5, 0], [1, 0],
            [0, 0.5], [0.5, 0.5], [1, 0.5],
            [0, 1], [0.5, 1], [1, 1]
        ]
    }

    // 1. 晨光网格（浅色默认）：底 #F5F7FA + 淡橙 / 淡绿 / 淡蓝三团光晕。
    // 第 8 轮：以前颜色被向白推得太狠（亮度门槛 0.84），整张近纯白、看不出网格；
    // 现在光晕按定版色实打实画（亮度仍 ≥ 0.72，次要墨对比 ≥ 4.5:1），一眼能看到网格
    // 第 10 轮：顶部白雾翻倍（0.06 → 0.12），另加三团光晕（暖橙 / 淡蓝 / 淡绿），
    // 玻璃卡改 .clear 之后才有色差可折射；光晕色都过 toned，亮度仍 ≥0.72
    static let dawn = WallpaperSpec(
        top: 0xF5F7FA,
        bottom: 0xF5F7FA,
        cells: [
            0xF5F7FA, 0xFAEEE2, 0xFFD9B8,
            0xEFF5F4, 0xF5F7FA, 0xD6E4F5,
            0xC8E6D5, 0xDCEEDC, 0xE3EDF7
        ],
        glows: [
            WallpaperGlow(rgb: 0xFFC184, center: .init(x: 0.72, y: 0.10), radius: 0.55, opacity: 0.55),
            WallpaperGlow(rgb: 0x9FC6F2, center: .init(x: 0.98, y: 0.44), radius: 0.50, opacity: 0.50),
            WallpaperGlow(rgb: 0x86CDA8, center: .init(x: 0.10, y: 0.88), radius: 0.55, opacity: 0.45)
        ],
        sheen: 0.12
    )

    // 2. 墨绿光晕（深色默认）：底 #0B0F0D，左上淡绿 #1E4D3A、右下深青 #12303A。
    // 网格本身就是一层很轻的方向感（三个格子都不超过亮度 0.07，白字直接压在壁纸上也过 4.5:1），
    // 真正让玻璃「折射出颜色」的是上面的三团光晕：左上亮绿、右下深青、中间一团很淡的绿散光。
    // 光晕走 `glowColor`，亮度上限 0.15，比网格点亮一档。
    static let moss = WallpaperSpec(
        top: 0x0B0F0D,
        bottom: 0x0B0F0D,
        cells: [
            0x1E4D3A, 0x18412F, 0x10251C,
            0x17392C, 0x0F1A15, 0x0E211B,
            0x0B0F0D, 0x0E1E19, 0x12303A
        ],
        glows: [
            WallpaperGlow(rgb: 0x3FD08A, center: .init(x: 0.16, y: 0.10), radius: 0.66, opacity: 0.50),
            WallpaperGlow(rgb: 0x1B7F86, center: .init(x: 0.90, y: 0.92), radius: 0.62, opacity: 0.55),
            WallpaperGlow(rgb: 0x2C8F63, center: .init(x: 0.52, y: 0.44), radius: 0.54, opacity: 0.20)
        ],
        // 浅色：手调一套薄荷绿（lightCells），不再靠兑白推出来——
        // 第 13 轮之前五张都被兑到同一个亮度，糊成一片白，换了看不出区别
        sheen: 0.035,
        lightCells: [
            0xC6E7D4, 0xD4EEDD, 0xE2F3E8,
            0xCBE8D7, 0xE9F5EC, 0xDDF0E4,
            0xD8F0E0, 0xE1F3E7, 0xC9E6D3
        ]
    )

    // 3. 深藏青：底 #141B2A + 左上淡蓝 #24365E、右下淡紫 #2A2440
    // 都是「极淡」：和底色的差控制在 4% 以内，只在角上透一点方向感，不把整屏染蓝染紫
    // 第 10 轮：深藏青从「几乎看不出方向」改成两团明显的光晕：
    // 左上淡蓝 #4A79C8、右下淡紫 #8A6BD0，格子亮度仍压在 0.07 以下（=次要墨 6:1）
    static let navy = WallpaperSpec(
        top: 0x141B2A,
        bottom: 0x141B2A,
        cells: [
            0x21406E, 0x1C3050, 0x161E30,
            0x1B2B45, 0x18202F, 0x171C2B,
            0x151B29, 0x221C3A, 0x3A2C5E
        ],
        glows: [
            WallpaperGlow(rgb: 0x4A79C8, center: .init(x: 0.14, y: 0.08), radius: 0.62, opacity: 0.55),
            WallpaperGlow(rgb: 0x8A6BD0, center: .init(x: 0.90, y: 0.90), radius: 0.58, opacity: 0.50)
        ],
        // 浅色：雾蓝（lightCells），右上角偏紫——和极光的青、墨绿的绿分得开
        sheen: 0.04,
        lightCells: [
            0xC9D8F6, 0xD6E2F9, 0xE4EBFB,
            0xD3DEF7, 0xE9EEFB, 0xDFE8FA,
            0xE0E8FB, 0xDED9F3, 0xD7CEF1
        ]
    )

    // 4. 深海极光：底 #0B1120。整体强度只有原来那版的 40%，
    // 主体是深藏青（左上极淡的蓝），紫色只留在右下角一小团光晕里，不再有品红
    static let aurora = WallpaperSpec(
        top: 0x0B1120,
        bottom: 0x0B1120,
        cells: [
            0x13406B, 0x14476F, 0x162239,
            0x123F5E, 0x10304B, 0x121C2E,
            0x0B1120, 0x1B1B38, 0x4A3A78
        ],
        glows: [
            WallpaperGlow(rgb: 0x3F8FD8, center: .init(x: 0.18, y: 0.16), radius: 0.60, opacity: 0.45),
            WallpaperGlow(rgb: 0x8A63C8, center: .init(x: 0.92, y: 0.92), radius: 0.52, opacity: 0.50)
        ],
        // 浅色：淡青（lightCells），左上角是明确的青绿——五张里唯一一张冷青，不会和雾蓝混
        sheen: 0.035,
        lightCells: [
            0xA9DCEB, 0xBFE7F1, 0xDDF0F5,
            0xB4DFEC, 0xE4F2F6, 0xD8EDF3,
            0xDCF1F5, 0xCFE3F2, 0xD9D2EE
        ]
    )

    // 5. 鼠尾草绿：#F2F5EF → #E4EBDD
    static let sage = WallpaperSpec(
        top: 0xF2F5EF,
        bottom: 0xE4EBDD,
        cells: [
            0xF2F5EF, 0xEFF3EB, 0xEDF2E7,
            0xEBF0E6, 0xF0F4EC, 0xE7EEE0,
            0xE4EBDD, 0xE6EDE0, 0xE2E9DA
        ],
        glows: [
            WallpaperGlow(rgb: 0x9CCB94, center: .init(x: 0.16, y: 0.84), radius: 0.58, opacity: 0.40)
        ],
        // 浅色：灰绿（lightCells）。鼠尾草的格子本来就够亮、兑白兑不进去，
        // 所以浅色版直接手写一套偏深的灰绿（亮度约 0.63-0.70），不会和晨光那张白纸长得一样
        sheen: 0.09,
        lightCells: [
            0xD5E0CF, 0xDCE5D6, 0xE0E8DB,
            0xD2DDCB, 0xDEE7D8, 0xD8E2D2,
            0xCBD8C3, 0xD3DECB, 0xC8D5C0
        ]
    )

    // 6. 纯黑：#000000 → #0A0A0A
    // 纯黑保持纯黑：不放光晕，只在顶上留一点雾，免得黑得死板
    static let black = WallpaperSpec(
        top: 0x000000,
        bottom: 0x0A0A0A,
        cells: [
            0x000000, 0x030303, 0x050505,
            0x020202, 0x050505, 0x080808,
            0x050505, 0x080808, 0x0A0A0A
        ],
        // 浅色：兑多少都是中性灰，那就给它一套最深的中性灰（lightCells，亮度 0.63-0.67），
        // 和其他四张一眼分开
        sheen: 0.05,
        lightCells: [
            0xD6D6D4, 0xD4D4D2, 0xD8D8D6,
            0xD2D2D0, 0xD9D9D7, 0xD5D5D3,
            0xD0D0CE, 0xCFCFCD, 0xCDCDCB
        ]
    )

    // MARK: 节日主题包（第 40 轮，第 46 轮缩到三套）
    // 三张节日壁纸共用一套口径：深色是「节日的夜色」，浅色是手调的暖白 / 米白，
    // 亮度都压在可以压字的区间里；金色一律不用，也不用高饱和大红。

    // 7. 圣诞（重修）：深森林绿 + 暖白 + 酒红，装饰只留两处松枝、3 颗球、4 点星，
    // 雪从 0.85 降到 0.55。原来右下那棵整树删掉——树 + 树上一排灯 + 顶上星 + 满屏雪的
    // 那版挤在一角，看着像卡通海报，不是这个 App 的调子。
    static let christmas = WallpaperSpec(
        top: 0x0A1C15,
        bottom: 0x08150F,
        cells: [
            0x14402D, 0x0F3021, 0x08150F,
            0x123A28, 0x0B1F17, 0x0E2419,
            0x08150F, 0x1E1012, 0x2A1414
        ],
        glows: [
            // 右上一点酒红（不往金上跑）、左下松林绿、中间一层很淡的绿散光
            WallpaperGlow(rgb: 0x8E2B33, center: .init(x: 0.86, y: 0.06), radius: 0.48, opacity: 0.34),
            WallpaperGlow(rgb: 0x3FD08A, center: .init(x: 0.12, y: 0.84), radius: 0.58, opacity: 0.34),
            WallpaperGlow(rgb: 0x2F8F63, center: .init(x: 0.46, y: 0.42), radius: 0.50, opacity: 0.14)
        ],
        sheen: 0.05,
        snow: 0.55,
        snowSpeed: 0.9,
        decor: .christmas,
        lightCells: [
            0xFAF3E8, 0xF7EBE4, 0xF5E9E4,
            0xEDF3E8, 0xFAF3E8, 0xF3E6E2,
            0xE9F1E4, 0xF2EFE6, 0xF2E4E1
        ]
    )

    // 8. 春节（重修）：中国红底、朱砂点缀、暖白花。不用高饱和大红大金：
    // 红一律走朱砂 #A02A22 / #B23A2E，装饰线也用这个色，不铺金。
    static let springFestival = WallpaperSpec(
        top: 0x260B09,
        bottom: 0x1B0807,
        cells: [
            0x3A1310, 0x33120F, 0x1B0807,
            0x391412, 0x260B09, 0x210A07,
            0x1B0807, 0x2C0F0C, 0x37100E
        ],
        glows: [
            WallpaperGlow(rgb: 0xC2402F, center: .init(x: 0.82, y: 0.10), radius: 0.60, opacity: 0.30),
            WallpaperGlow(rgb: 0xA02A22, center: .init(x: 0.16, y: 0.90), radius: 0.55, opacity: 0.26)
        ],
        sheen: 0.05,
        decor: .springFestival,
        lightCells: [
            0xFDF3EA, 0xFAE9E0, 0xF8DFD4,
            0xFBEEE7, 0xFDF5EF, 0xFAE4DA,
            0xF7E0D6, 0xF9ECE4, 0xF6DCD0
        ]
    )

    // 9. 元宵已删（第 46 轮）：和春节同为正月暖红，两套只差一个橙色，
    // 留一套春节更干净。旧值在 WallpaperStore 里迁到春节。

    // 10. 中秋（第 50 轮恢复）：月色蓝灰底 + 月白的一轮月、玉兔、桂花。
    // 不用金：花也用月白；装饰只有三件事（月、兔、一枝桂），中间那块留给玻璃卡。
    // 和冬日雪景分得开的理由：冬景是蓝黑底 + 山脊 + 雪坡，没有月亮也没有桂花，
    // 中秋这张偏青蓝灰（#1F2B46 一带）、月亮在右上角占一块。
    static let midAutumn = WallpaperSpec(
        top: 0x0A1020,
        bottom: 0x070C16,
        cells: [
            0x1F2B46, 0x18223A, 0x0A1020,
            0x1A2540, 0x121A2E, 0x0D1424,
            0x070C16, 0x151E36, 0x232E4E
        ],
        glows: [
            // 右上：月白的一团月晕（不往金上跑）。左下：一点灰蓝夜色
            WallpaperGlow(rgb: 0xAFC8E8, center: .init(x: 0.74, y: 0.13), radius: 0.52, opacity: 0.30),
            WallpaperGlow(rgb: 0x3E5C93, center: .init(x: 0.12, y: 0.88), radius: 0.60, opacity: 0.26)
        ],
        sheen: 0.06,
        decor: .midAutumn,
        lightCells: [
            0xE9EEF6, 0xEFF3F9, 0xF4F7FB,
            0xE5EBF4, 0xEDF1F8, 0xE9EFF7,
            0xE2E9F2, 0xE7EEF6, 0xDFE7F1
        ]
    )

    // 11. 端午：艾草绿 + 竹青 + 米白。竹叶、香囊、粽叶、水纹都是竹青一线，不铺色块。
    static let dragonBoat = WallpaperSpec(
        top: 0x081D18,
        bottom: 0x06140F,
        cells: [
            0x134033, 0x0F3628, 0x06140F,
            0x103A2E, 0x0B241C, 0x081D18,
            0x06140F, 0x0E2A22, 0x0C2F29
        ],
        glows: [
            WallpaperGlow(rgb: 0x2E8F72, center: .init(x: 0.18, y: 0.12), radius: 0.60, opacity: 0.28),
            WallpaperGlow(rgb: 0x2A8F86, center: .init(x: 0.88, y: 0.88), radius: 0.55, opacity: 0.22)
        ],
        sheen: 0.06,
        decor: .dragonBoat,
        lightCells: [
            0xF2F3E6, 0xE9EEDB, 0xE3EAD6,
            0xEDF1E0, 0xF6F5EC, 0xE6ECD9,
            0xE1E8D4, 0xE8EEDA, 0xDFE7D2
        ]
    )

    // MARK: 场景壁纸（第 46 轮）

    // 12. 冬日雪景：深蓝灰夜空 + 落雪 + 山脊 + 底下一排暖白灯光。
    // 不是节日：不跟日子自动上、不改强调色，雪比圣诞慢、也小一号。
    static let winter = WallpaperSpec(
        top: 0x0C1622,
        bottom: 0x08101A,
        cells: [
            0x1B2A3A, 0x16232F, 0x0A121C,
            0x1A2836, 0x101A24, 0x0C1622,
            0x08101A, 0x121E2A, 0x16283A
        ],
        glows: [
            WallpaperGlow(rgb: 0x1E3C5C, center: .init(x: 0.66, y: 0.10), radius: 0.55, opacity: 0.34),
            WallpaperGlow(rgb: 0xF0E6D2, center: .init(x: 0.50, y: 0.86), radius: 0.45, opacity: 0.16)
        ],
        sheen: 0.06,
        snow: 0.50,
        snowSpeed: 0.75,
        snowSize: 0.9,
        decor: .winter,
        lightCells: [
            0xEDF2F7, 0xF2F6FA, 0xF6F9FC,
            0xE9EFF6, 0xF1F5FA, 0xEDF3F8,
            0xE4EBF3, 0xEBF0F7, 0xE7EDF5
        ]
    )

    // MARK: 光晕壁纸（第 41 轮）
    // 四张共用一套口径：**纯黑底**（网格 9 个点全是黑，不画白雾），
    // 中央偏上一大团柔和光晕，四层半径从 0.30 叠到 1.35，越往外越淡，到边缘收成全黑。
    // 光晕色就是定版的四个：#0E5A2E / #0A3D62 / #0E4A56 / #6B3A12，一个金色都没有。
    // 浅色下不自个儿铺黑：手写一套同色相的淡色板 + 光晕走纸面口径，字照样压得住。

    // 12. 墨绿光（深色默认）
    static let glowInk = WallpaperSpec(
        top: 0x0A2A20,
        bottom: 0x04160F,
        cells: [UInt32](repeating: 0x0A2A20, count: 9),
        glows: [
            WallpaperGlow(rgb: 0x0E5A2E, center: .init(x: 0.50, y: 0.32), radius: 0.30, opacity: 0.80),
            WallpaperGlow(rgb: 0x0E5A2E, center: .init(x: 0.50, y: 0.32), radius: 0.58, opacity: 0.45),
            WallpaperGlow(rgb: 0x0E5A2E, center: .init(x: 0.50, y: 0.32), radius: 0.95, opacity: 0.24),
            WallpaperGlow(rgb: 0x0E5A2E, center: .init(x: 0.50, y: 0.32), radius: 1.35, opacity: 0.12)
        ],
        sheen: 0,
        lightCells: [
            0xD9EEE2, 0xE2F2E9, 0xEAF5EE,
            0xD4EBDE, 0xE6F3EB, 0xDEEFE6,
            0xCFE7D9, 0xDCEFE3, 0xD2E9DC
        ],
        halo: true
    )

    // 13. 深海蓝
    static let glowDeep = WallpaperSpec(
        top: 0x0A2A20,
        bottom: 0x04160F,
        cells: [UInt32](repeating: 0x0A2A20, count: 9),
        glows: [
            WallpaperGlow(rgb: 0x0A3D62, center: .init(x: 0.50, y: 0.32), radius: 0.30, opacity: 0.80),
            WallpaperGlow(rgb: 0x0A3D62, center: .init(x: 0.50, y: 0.32), radius: 0.58, opacity: 0.45),
            WallpaperGlow(rgb: 0x0A3D62, center: .init(x: 0.50, y: 0.32), radius: 0.95, opacity: 0.24),
            WallpaperGlow(rgb: 0x0A3D62, center: .init(x: 0.50, y: 0.32), radius: 1.35, opacity: 0.12)
        ],
        sheen: 0,
        lightCells: [
            0xD7E5F3, 0xE1ECF6, 0xE9F1F8,
            0xD2E1F0, 0xE5EEF7, 0xDCE8F4,
            0xCCDCEE, 0xD9E5F2, 0xD0DFF0
        ],
        halo: true
    )

    // 14. 青蓝
    static let glowTeal = WallpaperSpec(
        top: 0x0A2A20,
        bottom: 0x04160F,
        cells: [UInt32](repeating: 0x0A2A20, count: 9),
        glows: [
            WallpaperGlow(rgb: 0x0E4A56, center: .init(x: 0.50, y: 0.32), radius: 0.30, opacity: 0.80),
            WallpaperGlow(rgb: 0x0E4A56, center: .init(x: 0.50, y: 0.32), radius: 0.58, opacity: 0.45),
            WallpaperGlow(rgb: 0x0E4A56, center: .init(x: 0.50, y: 0.32), radius: 0.95, opacity: 0.24),
            WallpaperGlow(rgb: 0x0E4A56, center: .init(x: 0.50, y: 0.32), radius: 1.35, opacity: 0.12)
        ],
        sheen: 0,
        lightCells: [
            0xD3ECEE, 0xDEF2F3, 0xE7F6F6,
            0xCEE8EB, 0xE2F3F4, 0xD9EFF0,
            0xC8E3E6, 0xD6EBED, 0xCCE7E9
        ],
        halo: true
    )

    // 15. 暖橙棕
    static let glowAmber = WallpaperSpec(
        top: 0x0A2A20,
        bottom: 0x04160F,
        cells: [UInt32](repeating: 0x0A2A20, count: 9),
        glows: [
            WallpaperGlow(rgb: 0x6B3A12, center: .init(x: 0.50, y: 0.32), radius: 0.30, opacity: 0.80),
            WallpaperGlow(rgb: 0x6B3A12, center: .init(x: 0.50, y: 0.32), radius: 0.58, opacity: 0.45),
            WallpaperGlow(rgb: 0x6B3A12, center: .init(x: 0.50, y: 0.32), radius: 0.95, opacity: 0.24),
            WallpaperGlow(rgb: 0x6B3A12, center: .init(x: 0.50, y: 0.32), radius: 1.35, opacity: 0.12)
        ],
        sheen: 0,
        lightCells: [
            0xF7E8D8, 0xFAF0E4, 0xFCF5EC,
            0xF4E3D1, 0xF9EDDF, 0xFAF2E7,
            0xF0DDC9, 0xF6E8DA, 0xF3E2D2
        ],
        halo: true
    )
}

extension WallpaperSpec {
    /// 当前明暗下的 9 个网格点：浅色有专用色板就用它
    func palette(_ light: Bool) -> [UInt32] {
        light ? (lightCells ?? cells) : cells
    }

    /// 一个网格点的颜色：浅色专用色板已经手调过亮度，原样画；其余走亮度补偿。
    /// 页面底、缩略图、吸顶标题、光晕全部走这里，选之前看到的和铺上去的一模一样。
    func cellColor(_ rgb: UInt32, light: Bool) -> Color {
        if light, lightCells != nil { return Color(rgb: rgb) }
        return WallpaperColor.color(rgb, light: light, wash: lightWash, target: lightTarget)
    }

    /// 吸顶标题渐变上的一个插值点（分量版，和网格同一套口径）
    func gradedComponents(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, light: Bool) -> (CGFloat, CGFloat, CGFloat) {
        if light, lightCells != nil { return (r, g, b) }
        return WallpaperColor.tonedComponents(r, g, b, light: light, wash: lightWash, target: lightTarget)
    }

    /// 吸顶标题块一行的平均色（和壁纸同色相、同亮度）
    func bandComponents(_ cells: [UInt32], light: Bool) -> (CGFloat, CGFloat, CGFloat) {
        guard !cells.isEmpty else { return light ? (1, 1, 1) : (0, 0, 0) }
        var (r, g, b): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        for rgb in cells {
            let c = WallpaperColor.components(rgb)
            r += c.0
            g += c.1
            b += c.2
        }
        let count = CGFloat(cells.count)
        return gradedComponents(r / count, g / count, b / count, light: light)
    }

    func glowColor(_ rgb: UInt32, light: Bool) -> Color {
        WallpaperColor.glowColor(rgb, light: light, wash: lightWash, target: lightTarget)
    }
}
