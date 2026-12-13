import SwiftUI

// MARK: - 壁纸背景组件
//
// 从 Wallpaper.swift 拆出来（第 34 轮）：整页背景、真正铺底的那一层、以及壁纸页「试铺」用的草稿。
// 页面底和吸顶标题带仍然是同一份 `WallpaperFill`，坐标裁切、罩子、光晕都没改。
// 第 68 轮：壁纸**首帧就铺**——不再有 420ms 的等待，也没有 0.55s 的淡入。
// 底（墨绿 / 暖白）和真壁纸同一帧上屏，冷启动不会先闪一块空色再等光上来。

// MARK: 壁纸就绪闸门（已撤掉）

/// 第 68 轮已删除：以前这里要等首页摆定、再等 420ms 才放行壁纸，然后 0.55s 淡入。
/// 用户要求壁纸首帧直接显示，所以 `WallpaperFill` 现在无条件画真壁纸。
/// 保留这个类型只是为了让旧调用点（已经一并清掉）不会忽然编不过。
@MainActor
final class WallpaperReady {
    static let shared = WallpaperReady()
    /// 永远是 true：壁纸从一开始就在。
    let armed = true
}

// MARK: 底色（壁纸来之前 / 壁纸底下那一块）

/// 深色下**全 App 统一的那块墨绿**：`#0A2A20 → #04160F`，就是光晕壁纸自己的上下两端色值。
/// 壁纸还没铺上来时是它，光晕壁纸的底也是它——深色下今天页不再是一整片纯黑。
/// 浅色下退回纸面渐变（`Paper.pageGradient`）。
enum WallpaperPlate {
    static let deepTop = Color(rgb: 0x0A2A20)
    static let deepBottom = Color(rgb: 0x04160F)

    static var deep: LinearGradient {
        LinearGradient(colors: [deepTop, deepBottom], startPoint: .top, endPoint: .bottom)
    }

    /// 一色到底的同一块底（页眉带用）：页眉带只有一两百点高，
    /// 再拉一条渐变就是另一张图（带子里已经变暗、页底还亮着）——所以带子取顶部那一档实色。
    static func solid(_ light: Bool) -> Color {
        light ? Color(rgb: 0xFAF9F6) : deepTop
    }
}

/// 一块底：深色墨绿 / 浅色纸面。不信任何环境里的「外观」，由调用方给 `light`。
struct WallpaperPlateView: View {
    var light: Bool

    var body: some View {
        if light {
            Paper.pageGradient
        } else {
            WallpaperPlate.deep
        }
    }
}

// MARK: - 页面底

/// 页面底：网格渐变或照片 + 顶部一道极淡光晕（给上面的玻璃卡当折射源）。
/// 照片已经存过模糊版，这里再压一层按平均色算出来的白/黑罩子，把对比度拉到 ≥4.5:1。
struct WallpaperBackground: View {
    @Environment(\.displayScale) private var displayScale
    /// 预览用：临时按某一张 / 某套明暗画（壁纸页的「试铺实时预览」）
    var lightOverride: Bool? = nil
    /// 诊断用（Batch 3B）：只有首页那一处传 true，配合 `-perf-ab=wallpaper` 才会退到 PlateView
    var abIsolate: Bool = false

    var body: some View {
        GeometryReader { geo in
            WallpaperFill(size: geo.size, lightOverride: lightOverride, abIsolate: abIsolate).onAppear { Perf.noteWallpaperSize(geo.size, scale: displayScale) }.onChange(of: geo.size) { _, s in Perf.noteWallpaperSize(s, scale: displayScale) }
        }
        .ignoresSafeArea()
    }
}

/// 壁纸页正在「试铺」的那一张（还没按确认）：整页背景和页眉标题带都跟着它走。
/// 一确认或离开壁纸页就清掉——选的时候看到的就是铺上去后的样子。
@Observable
final class WallpaperDraft {
    static let shared = WallpaperDraft()
    var kind: WallpaperKind?
}

/// 壁纸本体（网格 + 光晕，或照片 + 罩子），按给定尺寸画满，不碰安全区。
/// 页面底和吸顶标题带共用这一份：带子就是把**同一张壁纸**按坐标裁下来的一截，
/// 颜色、光晕、照片都对得严丝合缝（以前自己重算平均色 + 平均光晕，
/// 浅色壁纸下总能看到三条不贴壁纸的灰带）。
///
/// 第 68 轮：底和真壁纸同一帧上屏（先铺底再画网格，避免网格边缘透出透明）。
struct WallpaperFill: View {
    var size: CGSize
    /// 试铺用：临时铺某一张（壁纸页「点哪张、整页立刻预览」），nil 就看试铺值，再没有就用已存的那张
    var kindOverride: WallpaperKind? = nil
    /// 试铺时按哪一套明暗渲染（和壁纸页的分段控件一致）
    var lightOverride: Bool? = nil
    /// 诊断用（Batch 3B）：仅首页调用点传 true；配合 `-perf-ab=wallpaper` 才真的少画真壁纸
    var abIsolate: Bool = false

    @Environment(\.colorScheme) private var scheme

    private var light: Bool { lightOverride ?? (scheme != .dark) }

    /// 实验组：ZStack / frame / clipped / 安全区全部照旧，只少了 `WallpaperSurface` 这一层
    private var dropsSurface: Bool { abIsolate && PerfExperiment.plateOnlyWallpaper }

    var body: some View {
        ZStack {
            // 底：深色墨绿 / 浅色暖白。壁纸自己带一点透明边时也不会漏出别的东西。
            WallpaperPlateView(light: light)

            if !dropsSurface {
                WallpaperSurface(size: size, kindOverride: kindOverride, lightOverride: lightOverride)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .allowsHitTesting(false)
    }
}

/// 真正的那张壁纸：网格 / 照片 + 光晕 + 深色补绿。首帧就画，不等任何闸门。
private struct WallpaperSurface: View {
    var size: CGSize
    var kindOverride: WallpaperKind? = nil
    var lightOverride: Bool? = nil

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.displayScale) private var displayScale
    @State private var store = WallpaperStore.shared
    @State private var draft = WallpaperDraft.shared

    private var light: Bool { lightOverride ?? (scheme != .dark) }
    /// 优先级：显式覆盖 → 壁纸页正在试铺的 → 已存的那张
    private var kind: WallpaperKind { kindOverride ?? draft.kind ?? store.kind(for: scheme) }
    /// 光晕壁纸（深色那四张）：底已经是墨绿，不再补绿
    private var halo: Bool { kind.spec?.halo == true }

    // MARK: 隔离的必要性（Batch 3D，逐条对上源码）

    /// 这棵子树里**是否真的存在加法混合**（= `compositingGroup()` 存在的唯一理由）：
    /// ① 外挂的深色补绿（下面的 overlay）：只在「深色 + 非降低透明度 + 非照片 + 非光晕」时挂；
    /// ② 光晕层里的顶部白雾 `plusLighter`（`WallpaperGlowLayer`）：有 spec 且不是光晕壁纸时才画。
    /// 两条都不成立时，这一层里一个 `blendMode` 都没有 —— group 属于纯空转的整屏离屏。
    private var hasBlend: Bool {
        let greenLift = !light && !reduceTransparency && kind != .photo && !halo
        let sheen = kind.spec != nil && !halo
        return greenLift || sheen
    }

    /// Batch 3D 实验开关：**只**在「已确认无混合」的分支上不加 group。
    /// 有 blend 的分支（深色补绿 / 顶部白雾）一律照旧保留，不做全局删除。
    private var isolationActive: Bool {
        if PerfExperiment.wallNoGroup, !hasBlend { return false }
        return true
    }

    var body: some View {
        ZStack {
            if reduceTransparency {
                // 降低透明度：壁纸整体退回纸面色，玻璃卡也降级成实色
                Paper.background
            } else {
                base
                glow
            }
        }
        .modifier(WallpaperIsolation(active: isolationActive))
        // 深色：把底子提成深墨绿。网格壁纸在深色下的底子接近纯黑（暗 45% 的罩子
        // 压在深底色上），而 App 的品牌色是墨绿——一整页纯黑看着像另一个 App。
        // 用 plusLighter 把这层绿光叠上去：黑底会被提成墨绿，原本的绿光晕只是稍亮一点；
        // 照片壁纸不加（不能把人自己的照片洗成绿的）；降低透明度时也不加（那时是纸面）。
        // 光晕壁纸也不加：它的底本来就是同一块墨绿（`WallpaperPlate`），再提就发亮。
        .overlay {
            if !light, !reduceTransparency, kind != .photo, !halo {
                LinearGradient(
                    colors: [Color(rgb: 0x0B2C22), Color(rgb: 0x071F18), Color(rgb: 0x0A2A20)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .blendMode(.plusLighter)
                .opacity(0.78)
                .allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        // T7：真壁纸第一次画上屏（网格 / 照片 + 光晕，首帧就铺）
        .onAppear {
            Perf.mark(.wallpaper)
            Perf.noteWallpaperContext(
                "scheme=\(scheme == .dark ? "dark" : "light") light=\(light)"
                + " kind=\(kind.rawValue) halo=\(halo) photo=\(kind == .photo)"
                + " reduceTransparency=\(reduceTransparency) blend=\(hasBlend)"
                + " group=\(isolationActive)"
                + " px=\(Int(size.width * displayScale))x\(Int(size.height * displayScale))"
            )
        }
    }

    @ViewBuilder
    private var base: some View {
        if kind == .photo, let photo = store.photo(for: scheme) {
            let veil = store.photoVeil(for: scheme)
            Image(uiImage: photo)
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
                .overlay(Color.white.opacity(light ? veil : 0))
                .overlay(Color.black.opacity(light ? 0 : veil))
        } else if let spec = kind.spec {
            WallpaperMesh(spec: spec, light: light)
                .frame(width: size.width, height: size.height)
                .clipped()
        } else {
            Paper.background
        }
    }

    /// 光晕层：网格上方几团色光 + 顶部白雾（照片壁纸不加，平均色 + 罩子已经够了）
    @ViewBuilder
    private var glow: some View {
        if let spec = kind.spec {
            WallpaperGlowLayer(spec: spec, light: light)
                .frame(width: size.width, height: size.height)
        }
    }
}

/// `compositingGroup()` 的条件版本（Batch 3D）：
/// 需要隔离时才加，不需要时原样返回 —— 不改变布局、尺寸、裁切、安全区和绘制顺序，
/// 只决定「这一层要不要先合成到一张整屏缓冲」。
private struct WallpaperIsolation: ViewModifier {
    let active: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            content.compositingGroup()
        } else {
            content
        }
    }
}
