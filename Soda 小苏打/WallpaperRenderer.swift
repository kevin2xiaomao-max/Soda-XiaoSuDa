import SwiftUI
import UIKit

// MARK: - 颜色工具
//
// 从 Wallpaper.swift 拆出来（第 34 轮）：亮度补偿、光晕色、以及三块纯渲染的视图
// （网格、光晕层、真实预览）。算法和数字一个都没动。

enum WallpaperColor {
    static func components(_ rgb: UInt32) -> (CGFloat, CGFloat, CGFloat) {
        (
            CGFloat((rgb >> 16) & 0xFF) / 255,
            CGFloat((rgb >> 8) & 0xFF) / 255,
            CGFloat(rgb & 0xFF) / 255
        )
    }

    /// 相对亮度（sRGB → 线性）
    static func luminance(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGFloat {
        func lin(_ c: CGFloat) -> CGFloat {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    /// 把颜色调进「能压字」的亮度区间：浅色提亮、深色压暗。
    /// 浅色目标亮度可调（`WallpaperSpec.lightTarget`，默认 0.74）：次要墨 #4F4D48 在 0.66 的底上 5.0:1、
    /// 三级墨 #575650 4.8:1；深色 ≤ 0.07（次要墨 #C9C8C2 对比 ≥ 5.2:1、正文白字 ≥ 12:1）。
    static func toned(_ rgb: UInt32, light: Bool, wash: Double = 0.35, target: Double = 0.74) -> UIColor {
        let (r, g, b) = tonedComponents(rgb, light: light, wash: wash, target: target)
        return UIColor(red: r, green: g, blue: b, alpha: 1)
    }

    static func color(_ rgb: UInt32, light: Bool, wash: Double = 0.35, target: Double = 0.74) -> Color {
        Color(uiColor: toned(rgb, light: light, wash: wash, target: target))
    }

    /// 光晕用的颜色：浅色仍走纸面口径，深色**放宽到亮度 0.15**（网格点是 0.07）。
    /// 卡面下面垫了 24% 黑，0.15 的背景上白字仍有 6.5:1、次要墨
    /// #D4D3CD 也过 4.5:1，所以光晕可以真的亮起来，玻璃才有东西可折射。
    static func glowColor(_ rgb: UInt32, light: Bool, wash: Double = 0.35, target: Double = 0.74) -> Color {
        guard !light else { return color(rgb, light: true, wash: wash, target: target) }
        let (r, g, b) = components(rgb)
        var (rr, gg, bb) = (r, g, b)
        let limit: CGFloat = 0.15
        var steps = 0
        while steps < 48 {
            if luminance(rr, gg, bb) <= limit { break }
            rr *= 0.94
            gg *= 0.94
            bb *= 0.94
            steps += 1
        }
        return Color(red: Double(rr), green: Double(gg), blue: Double(bb))
    }

    /// 混合之后的三个分量（吸顶标题、缩略图用）
    static func tonedComponents(_ rgb: UInt32, light: Bool, wash: Double = 0.35, target: Double = 0.74) -> (CGFloat, CGFloat, CGFloat) {
        let (r, g, b) = components(rgb)
        return tonedComponents(r, g, b, light: light, wash: wash, target: target)
    }

    static func tonedComponents(_ startR: CGFloat, _ startG: CGFloat, _ startB: CGFloat, light: Bool, wash: Double = 0.35, target: Double = 0.74) -> (CGFloat, CGFloat, CGFloat) {
        if light {
            return softenToPaper(startR, startG, startB, target: target, wash: wash)
        }

        // 深色：乘着变暗，色相也不会动
        var (r, g, b) = (startR, startG, startB)
        let limit: CGFloat = 0.07
        var steps = 0
        while steps < 48 {
            if luminance(r, g, b) <= limit { break }
            r *= 0.94
            g *= 0.94
            b *= 0.94
            steps += 1
        }
        return (r, g, b)
    }

    /// 浅色口径（只给没手写浅色色板的壁纸用：晨光、旧数据）：先**限量**兑白（降饱和，
    /// 消掉荧光青 / 品红，但不动色相），不够亮再按色相乘提亮。两步都保色相。
    /// 五张网格壁纸都有手调的 `lightCells`，走不到这里。
    private static func softenToPaper(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, target: Double, wash: Double) -> (CGFloat, CGFloat, CGFloat) {
        // 目标亮度封在 0.58…0.86：再低字压不住，再高就回到「一片白」
        let t = CGFloat(min(max(target, 0.58), 0.86))
        if luminance(r, g, b) >= t { return (r, g, b) }

        // 1. 限量兑白：荧光青 / 品红就是这么消掉的
        let cap = CGFloat(min(max(wash, 0), 0.6))
        let k = min(cap, whiteMix(r, g, b, target: t))
        let base = (r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k)
        if luminance(base.0, base.1, base.2) >= t { return base }

        // 2. 按色相乘提亮（色相不动）：二分倍数，单通道封顶 1
        var low: CGFloat = 1
        var high: CGFloat = 8
        for _ in 0..<26 {
            let mid = (low + high) / 2
            let c = lifted(base, by: mid)
            if luminance(c.0, c.1, c.2) >= t {
                high = mid
            } else {
                low = mid
            }
        }
        let scaled = lifted(base, by: high)
        if luminance(scaled.0, scaled.1, scaled.2) >= t { return scaled }

        // 3. 蓝通道先顶到 255 还不够亮（深藏青、深海极光）：最后用一点点白补满
        let extra = whiteMix(scaled.0, scaled.1, scaled.2, target: t)
        return (
            scaled.0 + (1 - scaled.0) * extra,
            scaled.1 + (1 - scaled.1) * extra,
            scaled.2 + (1 - scaled.2) * extra
        )
    }

    /// 按倍数提亮，单个通道封顶 1（不做色相旋转，深蓝就是蓝）
    private static func lifted(_ c: (CGFloat, CGFloat, CGFloat), by scale: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
        (min(1, c.0 * scale), min(1, c.1 * scale), min(1, c.2 * scale))
    }

    /// 朝白里兑多少（0…1）才能到目标亮度；兑到 1 是纯白，所以一定有解
    private static func whiteMix(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, target: CGFloat) -> CGFloat {
        if luminance(r, g, b) >= target { return 0 }
        var low: CGFloat = 0
        var high: CGFloat = 1
        for _ in 0..<20 {
            let k = (low + high) / 2
            if luminance(r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k) >= target {
                high = k
            } else {
                low = k
            }
        }
        return high
    }
}

// MARK: - 网格视图

/// 一张网格渐变壁纸的渲染层。颜色按当前明暗补偿过，所以浅色下用深色壁纸也不会压掉字。
struct WallpaperMesh: View {
    let spec: WallpaperSpec
    var light: Bool

    var body: some View {
        if spec.halo && !light {
            // 光晕壁纸（深色）：底是**统一的那块墨绿**（spec.top → spec.bottom，
            // 也就是 #0A2A20 → #04160F），一整张的明暗再交给 `WallpaperGlowLayer` 那一团光。
            // 第 63 轮之前这里铺的是纯黑：深色下今天页整片发黑，和品牌墨绿是两套调子，
            // 也和壁纸来之前那块底色（`WallpaperPlate`）接不上。
            LinearGradient(
                colors: [Color(rgb: spec.top), Color(rgb: spec.bottom)],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            MeshGradient(
                width: 3,
                height: 3,
                points: spec.points,
                colors: spec.palette(light).map { spec.cellColor($0, light: light) },
                smoothsColors: true
            )
        }
    }
}

/// 一张壁纸的光晕层：几团径向光晕 + 顶部一道白雾。
/// 页面底和缩略图共用这一份，选之前看到的和铺上去的一样。
struct WallpaperGlowLayer: View {
    let spec: WallpaperSpec
    var light: Bool

    var body: some View {
        GeometryReader { geo in
            let height = max(geo.size.height, 1)
            ZStack {
                ForEach(Array(spec.glows.enumerated()), id: \.offset) { _, glow in
                    let color = spec.glowColor(glow.rgb, light: light)
                    RadialGradient(
                        colors: [color.opacity(glow.opacity), color.opacity(0)],
                        center: glow.center,
                        startRadius: 0,
                        endRadius: height * glow.radius
                    )
                }

                // 顶部白雾：玻璃上沿的高光靠它，强度按壁纸自己的 sheen。
                // 光晕壁纸（`spec.halo`）不画：那四张要的是纯黑底 + 一团光，
                // 白雾会在中央上方糊出一层灰膜，把「到边缘全黑」洗掉。
                if !spec.halo {
                    RadialGradient(
                        colors: [Color.white.opacity(spec.sheen), Color.clear],
                        center: .init(x: 0.5, y: -0.05),
                        startRadius: 0,
                        endRadius: height * 0.62
                    )
                    .blendMode(.plusLighter)
                }

                // 节日 / 场景装饰（松枝、窗花、竹叶、雪坡…）：Canvas 矢量、静态，不进 TimelineView
                if spec.decor != .none {
                    FestiveDecorLayer(decor: spec.decor, light: light)
                }

                // 雪：Canvas 粒子慢慢往下飘。减弱动效时是一层静止的雪点；
                // 省电模式降到 8 帧。缩略图、吸顶标题带（很矮）不跑动画，只画一帧静态雪。
                if spec.snow > 0 {
                    SnowFall(
                        amount: spec.snow,
                        light: light,
                        speed: spec.snowSpeed,
                        scale: spec.snowSize,
                        animated: geo.size.height > 420
                    )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .allowsHitTesting(false)
    }
}

/// 节日 / 场景装饰层：只用 Canvas 矢量，没有一张图片资源。
/// 描的是「认得出是过节」的量：很少的几笔、压在边角，中间一大块留给玻璃卡。
/// 完全不透明度按明暗分两档（深 ≤0.55、浅 ≤0.30），卡片正文区只允许 ≤0.12 的浅纹。
private struct FestiveDecorLayer: View {
    let decor: FestiveDecor
    let light: Bool

    private var cap: Double { light ? 0.30 : 0.55 }
    private var faint: Double { light ? 0.12 : 0.26 }

    var body: some View {
        Canvas { context, size in
            switch decor {
            case .none:
                break
            case .christmas:
                christmas(&context, size)
            case .springFestival:
                springFestival(&context, size)
            case .dragonBoat:
                dragonBoat(&context, size)
            case .midAutumn:
                midAutumn(&context, size)
            case .winter:
                winter(&context, size)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: 圣诞：两处松枝 + 3 颗球 + 4 点星（一棵树都不画）

    private func christmas(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let green = Color(rgb: light ? 0x3E7F5F : 0x5FC592)
        let wine = Color(rgb: light ? 0x9E2B33 : 0xB0454A)
        let cream = Color(rgb: 0xFDFAF2)

        // 左上：一枝松枝从角上斜下来（装饰球就挂在这枝上）
        pineBranch(
            &ctx,
            from: CGPoint(x: -w * 0.04, y: h * 0.09),
            to: CGPoint(x: w * 0.46, y: h * 0.30),
            needle: w * 0.030,
            color: green,
            alpha: cap
        )
        // 右下：短一枝，更淡
        pineBranch(
            &ctx,
            from: CGPoint(x: w * 1.03, y: h * 0.88),
            to: CGPoint(x: w * 0.68, y: h * 0.76),
            needle: w * 0.024,
            color: green,
            alpha: cap * 0.62
        )

        // 3 颗装饰球：一根短线挂下来，球身酒红 + 一点暖白高光
        let baubles: [(x: Double, y: Double, r: Double)] = [
            (0.10, 0.215, 0.108),
            (0.235, 0.275, 0.075),
            (0.345, 0.175, 0.090)
        ]
        for ball in baubles {
            let r = w * ball.r * 0.20
            let center = CGPoint(x: w * ball.x, y: h * ball.y)

            var thread = Path()
            thread.move(to: CGPoint(x: center.x, y: center.y - r * 2.6))
            thread.addLine(to: CGPoint(x: center.x, y: center.y - r * 0.9))
            ctx.stroke(thread, with: .color(cream.opacity(cap * 0.55)), lineWidth: 0.7)

            let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(wine.opacity(cap)))
            let gleam = max(r * 0.30, 0.8)
            ctx.fill(
                Path(ellipseIn: CGRect(
                    x: center.x - r * 0.45 - gleam / 2,
                    y: center.y - r * 0.45 - gleam / 2,
                    width: gleam,
                    height: gleam
                )),
                with: .color(cream.opacity(cap * 0.65))
            )
        }

        // 4 点四角星：只在天上点几下，不连成线
        let stars: [(x: Double, y: Double, r: Double)] = [
            (0.88, 0.115, 2.6),
            (0.055, 0.56, 1.9),
            (0.93, 0.47, 1.6),
            (0.50, 0.055, 1.7)
        ]
        for star in stars {
            fourPointStar(
                &ctx,
                center: CGPoint(x: w * star.x, y: h * star.y),
                radius: star.r,
                color: cream.opacity(cap * 0.85)
            )
        }
    }

    /// 一根松枝：一条弧线脊 + 两侧一排针叶
    private func pineBranch(
        _ ctx: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        needle: Double,
        color: Color,
        alpha: Double
    ) {
        let control = CGPoint(
            x: (start.x + end.x) / 2,
            y: (start.y + end.y) / 2 - needle * 2.2
        )

        func point(_ t: Double) -> CGPoint {
            let mt = 1 - t
            return CGPoint(
                x: mt * mt * start.x + 2 * mt * t * control.x + t * t * end.x,
                y: mt * mt * start.y + 2 * mt * t * control.y + t * t * end.y
            )
        }

        var spine = Path()
        spine.move(to: point(0))
        for step in 1...16 {
            spine.addLine(to: point(Double(step) / 16))
        }
        ctx.stroke(spine, with: .color(color.opacity(alpha * 0.75)), lineWidth: 1.1)

        // 针叶：每 1/14 一段，两侧各一根，越靠梢越短
        for step in 1...14 {
            let t = Double(step) / 15
            let base = point(t)
            let ahead = point(min(t + 0.04, 1))
            let angle = atan2(ahead.y - base.y, ahead.x - base.x)
            let length = needle * (1.25 - t * 0.55)
            for side in [-1.0, 1.0] {
                let tilt = angle + side * 1.02
                var tip = Path()
                tip.move(to: base)
                tip.addLine(to: CGPoint(
                    x: base.x + cos(tilt) * length,
                    y: base.y + sin(tilt) * length
                ))
                ctx.stroke(tip, with: .color(color.opacity(alpha)), lineWidth: 1.0)

                // 每根针叶再分一小叉，看着像松针而不是鱼骨
                var fork = Path()
                let midX = base.x + cos(tilt) * length * 0.55
                let midY = base.y + sin(tilt) * length * 0.55
                fork.move(to: CGPoint(x: midX, y: midY))
                fork.addLine(to: CGPoint(
                    x: midX + cos(tilt - side * 0.55) * length * 0.45,
                    y: midY + sin(tilt - side * 0.55) * length * 0.45
                ))
                ctx.stroke(fork, with: .color(color.opacity(alpha * 0.8)), lineWidth: 0.8)
            }
        }
    }

    /// 四角星（凹四边形）：用来点雪光 / 星点，不是五角星
    private func fourPointStar(
        _ ctx: inout GraphicsContext,
        center: CGPoint,
        radius: Double,
        color: Color
    ) {
        var star = Path()
        for index in 0..<4 {
            let angle = Double(index) * .pi / 2
            let outer = CGPoint(
                x: center.x + cos(angle) * radius,
                y: center.y + sin(angle) * radius
            )
            if index == 0 { star.move(to: outer) } else { star.addLine(to: outer) }
            let innerAngle = angle + .pi / 4
            star.addLine(to: CGPoint(
                x: center.x + cos(innerAngle) * radius * 0.26,
                y: center.y + sin(innerAngle) * radius * 0.26
            ))
        }
        star.closeSubpath()
        ctx.fill(star, with: .color(color))
    }

    // MARK: 春节：窗花 + 梅花枝 + 两只小灯笼 + 一朵祥云（全用朱砂线，不铺金）

    private func springFestival(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cinnabar = Color(rgb: light ? 0xB23A2E : 0xC2402F)
        let cream = Color(rgb: light ? 0xFDF3EA : 0xFBF3E8)

        // 窗花：右上角一朵八瓣剪纸，只画线，不填面
        windowFlower(
            &ctx,
            center: CGPoint(x: w * 0.87, y: h * 0.115),
            radius: w * 0.155,
            color: cinnabar,
            alpha: cap * 0.85
        )

        // 梅花枝：左下角两枝，枝头五朵五瓣花
        plumBranch(
            &ctx,
            origin: CGPoint(x: w * 0.01, y: h * 0.97),
            reach: w * 0.30,
            color: cinnabar,
            blossom: cream,
            alpha: cap * 0.55
        )

        // 两只小灯笼：从顶上垂下来（左边大、右边小）
        paperLantern(
            &ctx,
            center: CGPoint(x: w * 0.19, y: h * 0.105),
            width: w * 0.062,
            color: cinnabar,
            cord: cream,
            alpha: cap * 0.80
        )
        paperLantern(
            &ctx,
            center: CGPoint(x: w * 0.71, y: h * 0.065),
            width: w * 0.048,
            color: cinnabar,
            cord: cream,
            alpha: cap * 0.52
        )

        // 祥云：底部两道卷头，很淡，不抢正文
        cloudBand(
            &ctx,
            origin: CGPoint(x: w * 0.16, y: h * 0.93),
            width: w * 0.68,
            color: cinnabar,
            alpha: faint
        )
    }

    /// 八瓣窗花：八个水滴瓣 + 内圈 + 八个短榫
    private func windowFlower(
        _ ctx: inout GraphicsContext,
        center: CGPoint,
        radius: Double,
        color: Color,
        alpha: Double
    ) {
        var petals = Path()
        for index in 0..<8 {
            let angle = Double(index) * .pi / 4
            let tip = CGPoint(
                x: center.x + cos(angle) * radius,
                y: center.y + sin(angle) * radius
            )
            let left = CGPoint(
                x: center.x + cos(angle - 0.42) * radius * 0.52,
                y: center.y + sin(angle - 0.42) * radius * 0.52
            )
            let right = CGPoint(
                x: center.x + cos(angle + 0.42) * radius * 0.52,
                y: center.y + sin(angle + 0.42) * radius * 0.52
            )
            petals.move(to: center)
            petals.addQuadCurve(to: tip, control: left)
            petals.addQuadCurve(to: center, control: right)
        }
        ctx.stroke(petals, with: .color(color.opacity(alpha)), lineWidth: 1.0)

        let inner = radius * 0.26
        ctx.stroke(
            Path(ellipseIn: CGRect(
                x: center.x - inner,
                y: center.y - inner,
                width: inner * 2,
                height: inner * 2
            )),
            with: .color(color.opacity(alpha * 0.8)),
            lineWidth: 0.9
        )

        var ticks = Path()
        for index in 0..<8 {
            let angle = Double(index) * .pi / 4 + .pi / 8
            ticks.move(to: CGPoint(
                x: center.x + cos(angle) * radius * 0.30,
                y: center.y + sin(angle) * radius * 0.30
            ))
            ticks.addLine(to: CGPoint(
                x: center.x + cos(angle) * radius * 0.46,
                y: center.y + sin(angle) * radius * 0.46
            ))
        }
        ctx.stroke(ticks, with: .color(color.opacity(alpha * 0.7)), lineWidth: 0.8)
    }

    /// 梅花枝：两根弧线枝 + 枝头五朵五瓣花（花心暖白）
    private func plumBranch(
        _ ctx: inout GraphicsContext,
        origin: CGPoint,
        reach: Double,
        color: Color,
        blossom: Color,
        alpha: Double
    ) {
        let tips = [
            CGPoint(x: origin.x + reach * 0.80, y: origin.y - reach * 0.95),
            CGPoint(x: origin.x + reach * 1.25, y: origin.y - reach * 0.42)
        ]

        for (index, tip) in tips.enumerated() {
            let control = CGPoint(
                x: origin.x + reach * (index == 0 ? 0.20 : 0.85),
                y: origin.y - reach * (index == 0 ? 0.70 : 0.20)
            )
            var twig = Path()
            twig.move(to: origin)
            twig.addQuadCurve(to: tip, control: control)
            ctx.stroke(twig, with: .color(color.opacity(alpha)), lineWidth: 1.2)

            // 枝上三朵花：位置按参数取，不从弧形上解算，简单可控
            for step in 0..<3 {
                let t = Double(step + 1) / 3.4
                let mt = 1 - t
                let point = CGPoint(
                    x: mt * mt * origin.x + 2 * mt * t * control.x + t * t * tip.x,
                    y: mt * mt * origin.y + 2 * mt * t * control.y + t * t * tip.y
                )
                fivePetalFlower(
                    &ctx,
                    center: point,
                    radius: reach * (index == 0 ? 0.052 : 0.044),
                    petal: color.opacity(alpha * 1.1),
                    heart: blossom.opacity(alpha * 2.2)
                )
            }
        }
    }

    /// 五瓣梅花：五个小圆瓣 + 一点花心（暖白，不用金）
    private func fivePetalFlower(
        _ ctx: inout GraphicsContext,
        center: CGPoint,
        radius: Double,
        petal: Color,
        heart: Color
    ) {
        for index in 0..<5 {
            let angle = Double(index) * 2 * .pi / 5 - .pi / 2
            let petalCenter = CGPoint(
                x: center.x + cos(angle) * radius * 0.62,
                y: center.y + sin(angle) * radius * 0.62
            )
            let r = radius * 0.46
            ctx.fill(
                Path(ellipseIn: CGRect(
                    x: petalCenter.x - r,
                    y: petalCenter.y - r,
                    width: r * 2,
                    height: r * 2
                )),
                with: .color(petal)
            )
        }
        let core = max(radius * 0.22, 0.6)
        ctx.fill(
            Path(ellipseIn: CGRect(
                x: center.x - core,
                y: center.y - core,
                width: core * 2,
                height: core * 2
            )),
            with: .color(heart)
        )
    }

    /// 小灯笼：上下盖 + 灯笼身（三条竖肋）+ 一根穗
    private func paperLantern(
        _ ctx: inout GraphicsContext,
        center: CGPoint,
        width: Double,
        color: Color,
        cord: Color,
        alpha: Double
    ) {
        let bodyWidth = width
        let bodyHeight = width * 1.30
        let body = CGRect(
            x: center.x - bodyWidth / 2,
            y: center.y - bodyHeight / 2,
            width: bodyWidth,
            height: bodyHeight
        )

        ctx.fill(
            Path(roundedRect: body, cornerRadius: bodyWidth * 0.42),
            with: .color(color.opacity(alpha))
        )

        // 三条竖肋：只画比灯身亮一点点的线，不要描金
        var ribs = Path()
        for step in 1...2 {
            let x = body.minX + bodyWidth * Double(step) / 3
            ribs.move(to: CGPoint(x: x, y: body.minY + bodyHeight * 0.12))
            ribs.addLine(to: CGPoint(x: x, y: body.maxY - bodyHeight * 0.12))
        }
        ctx.stroke(ribs, with: .color(Color.white.opacity(alpha * 0.45)), lineWidth: 0.7)

        // 上下盖 + 吊绳 + 穗
        var caps = Path()
        caps.move(to: CGPoint(x: body.minX + bodyWidth * 0.22, y: body.minY))
        caps.addLine(to: CGPoint(x: body.maxX - bodyWidth * 0.22, y: body.minY))
        caps.move(to: CGPoint(x: body.minX + bodyWidth * 0.22, y: body.maxY))
        caps.addLine(to: CGPoint(x: body.maxX - bodyWidth * 0.22, y: body.maxY))
        caps.move(to: CGPoint(x: center.x, y: 0))
        caps.addLine(to: CGPoint(x: center.x, y: body.minY))
        caps.move(to: CGPoint(x: center.x, y: body.maxY))
        caps.addLine(to: CGPoint(x: center.x, y: body.maxY + bodyHeight * 0.28))
        ctx.stroke(caps, with: .color(cord.opacity(alpha * 0.9)), lineWidth: 0.8)
    }

    /// 祥云：两道卷头 + 一条长弧，很淡
    private func cloudBand(
        _ ctx: inout GraphicsContext,
        origin: CGPoint,
        width: Double,
        color: Color,
        alpha: Double
    ) {
        var path = Path()
        let height = width * 0.10

        path.move(to: CGPoint(x: origin.x, y: origin.y))
        path.addQuadCurve(
            to: CGPoint(x: origin.x + width * 0.22, y: origin.y - height * 0.9),
            control: CGPoint(x: origin.x + width * 0.08, y: origin.y - height * 1.1)
        )
        path.addQuadCurve(
            to: CGPoint(x: origin.x + width * 0.46, y: origin.y - height * 0.2),
            control: CGPoint(x: origin.x + width * 0.36, y: origin.y - height * 1.2)
        )
        path.addQuadCurve(
            to: CGPoint(x: origin.x + width * 0.72, y: origin.y - height * 0.7),
            control: CGPoint(x: origin.x + width * 0.60, y: origin.y - height * 1.1)
        )
        path.addQuadCurve(
            to: CGPoint(x: origin.x + width, y: origin.y),
            control: CGPoint(x: origin.x + width * 0.90, y: origin.y - height * 0.9)
        )

        // 两个卷头
        path.addEllipse(in: CGRect(
            x: origin.x + width * 0.14,
            y: origin.y - height * 0.55,
            width: height * 0.75,
            height: height * 0.75
        ))
        path.addEllipse(in: CGRect(
            x: origin.x + width * 0.62,
            y: origin.y - height * 0.50,
            width: height * 0.65,
            height: height * 0.65
        ))

        ctx.stroke(path, with: .color(color.opacity(alpha)), lineWidth: 0.9)
    }

    // MARK: 端午：竹叶 + 香囊 + 粽叶 + 水纹（全用竹青，不铺色块）

    private func dragonBoat(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let bamboo = Color(rgb: light ? 0x4B7A5C : 0x6FBF96)
        let mugwort = Color(rgb: light ? 0x6F9E7F : 0x9ED8B6)
        let cream = Color(rgb: light ? 0xFBF9F0 : 0xF2EFE3)

        // 竹叶：右上角一簇长叶，从一根斜向的枝上散开
        bambooLeaves(
            &ctx,
            origin: CGPoint(x: w * 1.01, y: h * 0.03),
            span: w * 0.36,
            color: bamboo,
            alpha: cap * 0.80
        )

        // 香囊：左上角挂着，小方袋 + 三根流苏
        sachet(
            &ctx,
            center: CGPoint(x: w * 0.12, y: h * 0.135),
            width: w * 0.070,
            color: mugwort,
            cord: cream,
            alpha: cap * 0.70
        )

        // 粽叶：右下角两片折角叶
        zongLeaf(
            &ctx,
            origin: CGPoint(x: w * 0.99, y: h * 0.90),
            span: w * 0.17,
            color: bamboo,
            alpha: cap * 0.55
        )

        // 水纹：底部三道弧，间距不均、长短不齐，当水波不当横线
        ripple(&ctx, origin: CGPoint(x: w * 0.10, y: h * 0.955), width: w * 0.52, color: bamboo, alpha: faint)
        ripple(&ctx, origin: CGPoint(x: w * 0.44, y: h * 0.985), width: w * 0.46, color: bamboo, alpha: faint * 0.8)
        ripple(&ctx, origin: CGPoint(x: w * 0.02, y: h * 0.90), width: w * 0.30, color: bamboo, alpha: faint * 0.6)
    }

    /// 竹叶：一根枝 + 七片细长叶（每片都是一个双曲边尖端形状）
    private func bambooLeaves(
        _ ctx: inout GraphicsContext,
        origin: CGPoint,
        span: Double,
        color: Color,
        alpha: Double
    ) {
        let end = CGPoint(x: origin.x - span * 0.82, y: origin.y + span * 0.58)
        var stem = Path()
        stem.move(to: origin)
        stem.addQuadCurve(
            to: end,
            control: CGPoint(x: origin.x - span * 0.30, y: origin.y + span * 0.14)
        )
        ctx.stroke(stem, with: .color(color.opacity(alpha * 0.7)), lineWidth: 1.0)

        // 七片叶：每片的落点、角度、长短都写清楚，不从弧线算，方便后面微调
        let leaves: [(t: Double, angle: Double, length: Double)] = [
            (0.12, 2.55, 0.62),
            (0.26, 2.20, 0.78),
            (0.40, 2.75, 0.58),
            (0.54, 2.35, 0.70),
            (0.68, 2.90, 0.50),
            (0.50, 3.55, 0.46),
            (0.78, 3.30, 0.42)
        ]
        for leaf in leaves {
            let t = leaf.t
            let mt = 1 - t
            let base = CGPoint(
                x: mt * mt * origin.x + 2 * mt * t * (origin.x - span * 0.30) + t * t * end.x,
                y: mt * mt * origin.y + 2 * mt * t * (origin.y + span * 0.14) + t * t * end.y
            )
            let length = span * leaf.length
            let angle = leaf.angle
            let tip = CGPoint(
                x: base.x + cos(angle) * length,
                y: base.y + sin(angle) * length
            )
            let bend = length * 0.22
            let normal = CGPoint(x: -sin(angle), y: cos(angle))

            var shape = Path()
            shape.move(to: base)
            shape.addQuadCurve(
                to: tip,
                control: CGPoint(
                    x: (base.x + tip.x) / 2 + normal.x * bend,
                    y: (base.y + tip.y) / 2 + normal.y * bend
                )
            )
            shape.addQuadCurve(
                to: base,
                control: CGPoint(
                    x: (base.x + tip.x) / 2 - normal.x * bend * 0.85,
                    y: (base.y + tip.y) / 2 - normal.y * bend * 0.85
                )
            )
            ctx.fill(shape, with: .color(color.opacity(alpha * 0.42)))
            ctx.stroke(shape, with: .color(color.opacity(alpha)), lineWidth: 0.7)
        }
    }

    /// 香囊：吊绳 + 小方袋（圆角）+ 三根流穗
    private func sachet(
        _ ctx: inout GraphicsContext,
        center: CGPoint,
        width: Double,
        color: Color,
        cord: Color,
        alpha: Double
    ) {
        let bodyHeight = width * 1.15
        let body = CGRect(
            x: center.x - width / 2,
            y: center.y - bodyHeight / 2,
            width: width,
            height: bodyHeight
        )

        ctx.fill(
            Path(roundedRect: body, cornerRadius: width * 0.28),
            with: .color(color.opacity(alpha * 0.55))
        )
        ctx.stroke(
            Path(roundedRect: body, cornerRadius: width * 0.28),
            with: .color(color.opacity(alpha)),
            lineWidth: 0.8
        )

        var lines = Path()
        // 吊绳
        lines.move(to: CGPoint(x: center.x, y: 0))
        lines.addLine(to: CGPoint(x: center.x, y: body.minY))
        // 袋口一道细线
        lines.move(to: CGPoint(x: body.minX + width * 0.14, y: body.minY + bodyHeight * 0.22))
        lines.addLine(to: CGPoint(x: body.maxX - width * 0.14, y: body.minY + bodyHeight * 0.22))
        // 三根流穗
        for offset in [-0.22, 0.0, 0.22] {
            lines.move(to: CGPoint(x: center.x + width * offset, y: body.maxY))
            lines.addLine(to: CGPoint(x: center.x + width * offset, y: body.maxY + bodyHeight * 0.34))
        }
        ctx.stroke(lines, with: .color(cord.opacity(alpha * 0.85)), lineWidth: 0.8)
    }

    /// 粽叶：两片折角三角形，一深一浅，错开叠在一起
    private func zongLeaf(
        _ ctx: inout GraphicsContext,
        origin: CGPoint,
        span: Double,
        color: Color,
        alpha: Double
    ) {
        func triangle(scale: Double, shift: CGPoint, factor: Double) {
            var path = Path()
            path.move(to: CGPoint(x: origin.x + shift.x, y: origin.y + shift.y))
            path.addLine(to: CGPoint(
                x: origin.x + shift.x - span * 1.05 * scale,
                y: origin.y + shift.y
            ))
            path.addLine(to: CGPoint(
                x: origin.x + shift.x - span * 0.30 * scale,
                y: origin.y + shift.y - span * 0.62 * scale
            ))
            path.closeSubpath()
            ctx.fill(path, with: .color(color.opacity(alpha * factor * 0.45)))
            ctx.stroke(path, with: .color(color.opacity(alpha * factor)), lineWidth: 0.8)

            // 中间的叶脉
            var vein = Path()
            vein.move(to: CGPoint(x: origin.x + shift.x - span * 0.30 * scale, y: origin.y + shift.y - span * 0.62 * scale))
            vein.addLine(to: CGPoint(x: origin.x + shift.x - span * 0.58 * scale, y: origin.y + shift.y - span * 0.10 * scale))
            ctx.stroke(vein, with: .color(color.opacity(alpha * factor * 0.7)), lineWidth: 0.6)
        }

        triangle(scale: 1.0, shift: CGPoint(x: 0, y: 0), factor: 0.9)
        triangle(scale: 0.72, shift: CGPoint(x: -span * 0.46, y: -span * 0.18), factor: 0.65)
    }

    // MARK: 中秋：右上角一轮月 + 左下角玉兔 + 右下角一枝桂花（全用蓝灰 / 月白，不描金）

    private func midAutumn(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let moon = Color(rgb: light ? 0xFDFEFF : 0xE6EFFB)
        let slate = Color(rgb: light ? 0x5C7590 : 0x9CB4D2)
        let pale = Color(rgb: light ? 0x8095AE : 0xC7D8EC)
        let petal = Color(rgb: light ? 0xFBFDFF : 0xEDF3FB)

        // 1. 月：右上角一轮月白，外面两圈很淡的月晕
        let moonCenter = CGPoint(x: w * 0.79, y: h * 0.135)
        let moonR = w * 0.105
        let rings: [(radius: Double, alpha: Double)] = [(2.05, 0.08), (1.45, 0.14)]
        for ring in rings {
            let r = moonR * ring.radius
            ctx.fill(
                Path(ellipseIn: CGRect(x: moonCenter.x - r, y: moonCenter.y - r, width: r * 2, height: r * 2)),
                with: .color(moon.opacity(cap * ring.alpha))
            )
        }
        ctx.fill(
            Path(ellipseIn: CGRect(
                x: moonCenter.x - moonR, y: moonCenter.y - moonR,
                width: moonR * 2, height: moonR * 2
            )),
            with: .color(moon.opacity(cap * 0.50))
        )

        // 月面上两处极淡的环山阴影：像月，不像白圆
        let craters: [(x: Double, y: Double, r: Double)] = [(-0.30, -0.22, 0.26), (0.24, 0.26, 0.17)]
        for crater in craters {
            let r = moonR * crater.r
            ctx.fill(
                Path(ellipseIn: CGRect(
                    x: moonCenter.x + moonR * crater.x - r,
                    y: moonCenter.y + moonR * crater.y - r,
                    width: r * 2, height: r * 2
                )),
                with: .color(slate.opacity(cap * 0.16))
            )
        }

        // 2. 玉兔：左下角坐着的剪影（身子 + 头 + 两只长耳朵 + 短尾巴）
        let base = CGPoint(x: w * 0.19, y: h * 0.845)
        let unit = w * 0.050
        var body = Path()
        body.addEllipse(in: CGRect(
            x: base.x - unit * 1.05, y: base.y - unit * 0.62,
            width: unit * 2.05, height: unit * 1.45
        ))
        body.addEllipse(in: CGRect(
            x: base.x - unit * 1.35, y: base.y - unit * 1.35,
            width: unit * 1.10, height: unit * 1.00
        ))
        ctx.fill(body, with: .color(slate.opacity(cap * (light ? 0.58 : 0.50))))

        // 耳朵：两根细长水滴，一根后掠、一根竖着
        let ears: [(x: Double, lean: Double)] = [(-0.98, -0.60), (-0.62, 0.12)]
        for ear in ears {
            let start = CGPoint(x: base.x + unit * ear.x, y: base.y - unit * 1.22)
            let tip = CGPoint(x: start.x + unit * ear.lean * 1.5, y: start.y - unit * 1.55)
            var shape = Path()
            shape.move(to: start)
            shape.addQuadCurve(
                to: tip,
                control: CGPoint(x: start.x - unit * 0.26 + unit * ear.lean, y: start.y - unit * 0.92)
            )
            shape.addQuadCurve(
                to: start,
                control: CGPoint(x: start.x + unit * 0.26 + unit * ear.lean, y: start.y - unit * 0.92)
            )
            shape.closeSubpath()
            ctx.fill(shape, with: .color(pale.opacity(cap * 0.52)))
        }

        // 尾巴：身后一颗小点
        let tail = max(unit * 0.30, 1.4)
        ctx.fill(
            Path(ellipseIn: CGRect(x: base.x + unit * 0.95, y: base.y - unit * 0.24, width: tail, height: tail)),
            with: .color(pale.opacity(cap * 0.58))
        )

        // 3. 桂花：右下角一枝，叶子蓝灰、花用月白
        let from = CGPoint(x: w * 1.02, y: h * 0.985)
        let to = CGPoint(x: w * 0.60, y: h * 0.790)
        let control = CGPoint(x: w * 0.85, y: h * 0.855)

        func point(_ t: Double) -> CGPoint {
            let mt = 1 - t
            return CGPoint(
                x: mt * mt * from.x + 2 * mt * t * control.x + t * t * to.x,
                y: mt * mt * from.y + 2 * mt * t * control.y + t * t * to.y
            )
        }

        var stem = Path()
        stem.move(to: from)
        stem.addQuadCurve(to: to, control: control)
        ctx.stroke(stem, with: .color(slate.opacity(cap * 0.50)), lineWidth: 1.0)

        // 三片叶：细长、斜着，衬着枝
        let leaves: [(t: Double, angle: Double, length: Double)] = [
            (0.22, 2.35, 0.115),
            (0.52, 2.75, 0.135),
            (0.78, 2.20, 0.100)
        ]
        for leaf in leaves {
            let root = point(leaf.t)
            let length = w * leaf.length
            let tip = CGPoint(
                x: root.x + cos(leaf.angle) * length,
                y: root.y + sin(leaf.angle) * length
            )
            let bend = length * 0.30
            let normal = CGPoint(x: -sin(leaf.angle), y: cos(leaf.angle))
            var shape = Path()
            shape.move(to: root)
            shape.addQuadCurve(to: tip, control: CGPoint(
                x: (root.x + tip.x) / 2 + normal.x * bend,
                y: (root.y + tip.y) / 2 + normal.y * bend
            ))
            shape.addQuadCurve(to: root, control: CGPoint(
                x: (root.x + tip.x) / 2 - normal.x * bend * 0.85,
                y: (root.y + tip.y) / 2 - normal.y * bend * 0.85
            ))
            shape.closeSubpath()
            ctx.fill(shape, with: .color(slate.opacity(cap * 0.24)))
            ctx.stroke(shape, with: .color(slate.opacity(cap * 0.58)), lineWidth: 0.7)
        }

        // 四簇小花：每簇四瓣 + 一点花心，都是月白（不用金）
        let clusters: [(x: Double, y: Double, r: Double)] = [
            (0.72, 0.842, 0.020),
            (0.80, 0.905, 0.016),
            (0.635, 0.792, 0.014),
            (0.90, 0.945, 0.012)
        ]
        for cluster in clusters {
            let center = CGPoint(x: w * cluster.x, y: h * cluster.y)
            let r = w * cluster.r
            for index in 0..<4 {
                let angle = Double(index) * .pi / 2 + .pi / 4
                let petalCenter = CGPoint(
                    x: center.x + cos(angle) * r * 0.72,
                    y: center.y + sin(angle) * r * 0.72
                )
                ctx.fill(
                    Path(ellipseIn: CGRect(
                        x: petalCenter.x - r * 0.52, y: petalCenter.y - r * 0.52,
                        width: r * 1.04, height: r * 1.04
                    )),
                    with: .color(petal.opacity(cap * 0.58))
                )
            }
            let core = max(r * 0.28, 0.5)
            ctx.fill(
                Path(ellipseIn: CGRect(
                    x: center.x - core, y: center.y - core, width: core * 2, height: core * 2
                )),
                with: .color(pale.opacity(cap * 0.68))
            )
        }
    }

    // MARK: 冬日：远山 + 近山（脊上一条雪线）+ 山脚一排暖白灯 + 左下角一小片雪坡
    // 不是节日，所以一笔节日的东西都没有：三道折线、七盏灯、一条雪坡。

    private func winter(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let far = Color(rgb: light ? 0x9DB2C8 : 0x1F3450)
        let near = Color(rgb: light ? 0x7E96B2 : 0x142639)
        let snowLine = Color(rgb: light ? 0xFBFDFF : 0xC8DAEC)
        let lamp = Color(rgb: light ? 0xD08F4C : 0xF2D6A6)

        // 远山：六个点连成一道折线，只填一层很淡的色（山尖最干净，雪就落在那儿）
        let farRidge = winterRidge(
            size: size,
            baseline: 0.885,
            peaks: [
                (x: -0.04, y: 0.800), (x: 0.22, y: 0.745), (x: 0.44, y: 0.815),
                (x: 0.66, y: 0.755), (x: 0.88, y: 0.800), (x: 1.04, y: 0.770)
            ]
        )
        ctx.fill(farRidge.fill, with: .color(far.opacity(cap * 0.34)))

        // 近山：再低一档、实一点，山脊上描一条雪线
        let nearRidge = winterRidge(
            size: size,
            baseline: 0.965,
            peaks: [
                (x: -0.04, y: 0.900), (x: 0.18, y: 0.865), (x: 0.38, y: 0.915),
                (x: 0.58, y: 0.870), (x: 0.80, y: 0.910), (x: 1.04, y: 0.875)
            ]
        )
        ctx.fill(nearRidge.fill, with: .color(near.opacity(cap * 0.55)))
        ctx.stroke(nearRidge.ridge, with: .color(snowLine.opacity(cap * 0.30)), lineWidth: 0.8)

        // 山脚一排暖白灯：七盏，疏密不匀（像村里零散的窗），每盏一圈很淡的光
        let lamps: [(x: Double, y: Double)] = [
            (0.08, 0.930), (0.15, 0.922), (0.23, 0.935), (0.34, 0.927),
            (0.52, 0.931), (0.61, 0.923), (0.72, 0.934)
        ]
        for item in lamps {
            let center = CGPoint(x: w * item.x, y: h * item.y)
            let halo = w * 0.030
            ctx.fill(
                Path(ellipseIn: CGRect(
                    x: center.x - halo, y: center.y - halo,
                    width: halo * 2, height: halo * 2
                )),
                with: .color(lamp.opacity(cap * 0.22))
            )
            let r = max(w * 0.0055, 0.9)
            ctx.fill(
                Path(ellipseIn: CGRect(
                    x: center.x - r, y: center.y - r,
                    width: r * 2, height: r * 2
                )),
                with: .color(lamp.opacity(cap * 0.95))
            )
        }

        // 左下角一小片压得住的雪坡：一条扁弧填到底，比山脊亮一点点
        var slope = Path()
        slope.move(to: CGPoint(x: -w * 0.02, y: h * 0.965))
        slope.addQuadCurve(
            to: CGPoint(x: w * 0.46, y: h * 1.02),
            control: CGPoint(x: w * 0.16, y: h * 0.925)
        )
        slope.addLine(to: CGPoint(x: -w * 0.02, y: h * 1.02))
        slope.closeSubpath()
        ctx.fill(slope, with: .color(snowLine.opacity(cap * 0.20)))
    }

    /// 一道山脊：返回要填的面（一直填到 baseline）和山脊那条线本身
    private func winterRidge(
        size: CGSize,
        baseline: Double,
        peaks: [(x: Double, y: Double)]
    ) -> (fill: Path, ridge: Path) {
        let w = Double(size.width)
        let h = Double(size.height)
        var ridge = Path()
        guard let first = peaks.first, let last = peaks.last else { return (Path(), ridge) }

        ridge.move(to: CGPoint(x: first.x * w, y: first.y * h))
        for peak in peaks.dropFirst() {
            ridge.addLine(to: CGPoint(x: peak.x * w, y: peak.y * h))
        }

        var fill = ridge
        fill.addLine(to: CGPoint(x: last.x * w, y: baseline * h))
        fill.addLine(to: CGPoint(x: first.x * w, y: baseline * h))
        fill.closeSubpath()
        return (fill, ridge)
    }

    /// 水纹：一道扁弧（两头翘、中间低），只描线
    private func ripple(
        _ ctx: inout GraphicsContext,
        origin: CGPoint,
        width: Double,
        color: Color,
        alpha: Double
    ) {
        var path = Path()
        path.move(to: origin)
        path.addQuadCurve(
            to: CGPoint(x: origin.x + width, y: origin.y),
            control: CGPoint(x: origin.x + width * 0.5, y: origin.y - width * 0.09)
        )
        ctx.stroke(path, with: .color(color.opacity(alpha)), lineWidth: 0.9)
    }
}

/// 圣诞和冬日雪景的雪：四十来颗小雪花按自己的速度慢慢往下飘（不是逐帧随机：同一套种子算出
/// 每颗雪花的横向位置、速度、大小，所以缩略图和铺上去的那张是同一场雪）。
/// 减弱动效时只画一帧静止的雪点；省电模式下把帧率降到 8 帧，别的壁纸一点不影响。
private struct SnowFall: View {
    let amount: Double
    let light: Bool
    var speed: Double = 1
    var scale: Double = 1
    var animated: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        Group {
            if reduceMotion || !animated {
                SnowField(amount: amount, light: light, time: 0, speed: speed, scale: scale)
            } else {
                TimelineView(.animation(minimumInterval: lowPower ? 1.0 / 8 : 1.0 / 30)) { timeline in
                    SnowField(
                        amount: amount,
                        light: light,
                        time: timeline.date.timeIntervalSinceReferenceDate,
                        speed: speed,
                        scale: scale
                    )
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 一帧雪。`time` 是秒：同一时刻画出来永远是同一张，所以静态和动画用的是同一套坐标。
private struct SnowField: View {
    let amount: Double
    let light: Bool
    let time: Double
    var speed: Double = 1
    var scale: Double = 1

    /// 按屏高归一化的掉落速度（每秒屏高的比例）：一片从顶到底大概 20～35 秒，很慢
    private static let rows: [(x: Double, speed: Double, phase: Double, radius: Double, alpha: Double, sway: Double)] = {
        var seed: UInt64 = 0x5EED_1234
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double((seed >> 33) & 0xFFFF) / Double(0xFFFF)
        }
        return (0..<40).map { _ in
            (
                x: next(),
                speed: 0.028 + next() * 0.022,
                phase: next(),
                radius: 0.8 + next() * 1.9,
                alpha: 0.20 + next() * 0.32,
                sway: (next() - 0.5) * 0.014
            )
        }
    }()

    var body: some View {
        Canvas { context, size in
            let count = min(max(Int(Double(Self.rows.count) * amount), 0), Self.rows.count)
            let height = Double(size.height)
            let width = Double(size.width)
            let dim = light ? 0.72 : 1.0

            for flake in Self.rows.prefix(count) {
                // 从 -10% 屏高开始落，落到 110% 再回到顶上：留出上下各一段空白，不会突然出现
                let travel = (flake.phase + time * flake.speed * speed).truncatingRemainder(dividingBy: 1.2)
                let y = travel * 1.2 * height - height * 0.10
                let x = flake.x * width + sin(time * 0.35 + flake.phase * 6.28) * flake.sway * width
                let r = flake.radius * scale
                let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                context.fill(
                    Path(ellipseIn: rect),
                    with: .color(.white.opacity(flake.alpha * dim))
                )
            }
        }
    }
}

/// 一张壁纸的真实预览：和页面底用的是同一套网格与同一道光晕（缩略图、预览卡共用）。
/// 不是几块色块拼出来的示意色，选之前看到的就是铺上去的样子。
struct WallpaperPreview: View {
    let kind: WallpaperKind
    var light: Bool
    var photo: UIImage? = nil
    /// 标题块那种横向渐变用不到，这里只画主体
    var showsGlow: Bool = true

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if kind == .photo, let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .overlay(Color(white: light ? 1 : 0).opacity(light ? 0.55 : 0.45))
                } else if let spec = kind.spec {
                    WallpaperMesh(spec: spec, light: light)
                } else {
                    Paper.card
                }

                if showsGlow, kind != .photo, let spec = kind.spec {
                    WallpaperGlowLayer(spec: spec, light: light)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }
}
