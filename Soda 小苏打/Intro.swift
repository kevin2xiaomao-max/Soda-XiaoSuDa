import SwiftUI

// MARK: - 配色

/// 介绍页是**唯一的例外**：全屏深墨绿一次用满（Kites 简报的调子）。
/// 里面的字、线、按钮都从这一族绿里取，不混别的色相。
enum IntroPalette {
    /// 最深的一档：直接取 `Paper.night`（全 App 的深墨绿底，色值只在 Theme.swift 写一次），
    /// 开屏和介绍页的底才和首页 / 侧边栏是同一个绿黑。
    static let night = Paper.night
    static let deep = Color(rgb: 0x071F18)
    static let forest = Color(rgb: 0x0B2E23)
    /// 正文白
    static let bone = Color(rgb: 0xF2FAF5)
    /// 说明字：墨绿底上 9:1 以上
    static let mist = Color(rgb: 0xC6E7D7)
    /// 再轻一档：脚注（仍守住 7:1）
    static let faint = Color(rgb: 0x8FBBA8)
    /// 落雪的线条：薄荷，压得很淡
    static let line = Color(rgb: 0x9FE3C6)
    /// 按钮实底
    static let pill = Color(rgb: 0xE9F6EE)
    /// 按钮上的字
    static let pillInk = Color(rgb: 0x052018)
}

// MARK: - 应用图标（开屏与介绍页共用）

/// 墨绿底上的一枚玻璃方标，里面嵌一片叶：开屏和介绍页的标题都用它，
/// 两处长得完全一样，从开屏走到介绍页不会换一个「图标」。
struct SodaGlassMark: View {
    var side: CGFloat = 96
    /// 开屏用：不铺 `ultraThinMaterial`。材质在冷启动头几帧要现建一层背景模糊，
    /// 92pt 的小方块上肉眼分不出，却是一份白占的缓冲。换成一层半透明白，其余一样。
    var flat: Bool = false
    /// T1 开屏跟随外观：落在浅色令牌底上时，高光/描边/叶子改深色，不然白压白看不见
    var lightSurface: Bool = false

    private var surface: AnyShapeStyle {
        if flat {
            return AnyShapeStyle(lightSurface ? Color.black.opacity(0.06) : Color.white.opacity(0.12))
        }
        return AnyShapeStyle(Material.ultraThinMaterial)
    }

    private var edgeColors: [Gradient.Stop] {
        if lightSurface {
            return [
                .init(color: .black.opacity(0.32), location: 0),
                .init(color: .black.opacity(0.06), location: 0.55),
                .init(color: .black.opacity(0.16), location: 1)
            ]
        }
        return [
            .init(color: .white.opacity(0.90), location: 0),
            .init(color: .white.opacity(0.10), location: 0.55),
            .init(color: .white.opacity(0.42), location: 1)
        ]
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: side * 0.30, style: .continuous)

        return shape
            .fill(surface)
            .frame(width: side, height: side)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        stops: edgeColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
            // 玻璃后面透出一点品牌绿：不是一块灰方块
            .overlay {
                shape.fill(Brand.color.opacity(lightSurface ? 0.10 : 0.16))
            }
            .overlay {
                Image(systemName: "leaf.fill")
                    .font(.system(size: side * 0.34, weight: .semibold))
                    .foregroundStyle(lightSurface ? Brand.color : IntroPalette.bone)
                    .shadow(color: lightSurface ? .clear : IntroPalette.night.opacity(0.35), radius: 3, y: 1)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - 功能介绍（深墨绿简报）

/// 功能介绍：老版墨绿一整屏。**按原样恢复**（第 57 轮），只把标题换成 Soda 小苏打 + 图标 + 品牌 slogan。
/// 现在两处入口：开屏之后「版本更新内容」弹一次（看过不再弹）、设置 → 介绍 →「重新介绍」。
///
/// 一屏深墨绿渐变；小账本的线条图形（小票、铜钱、本子、账柱、¥、包裹）
/// 从边缘飘进来，然后像落雪一样缓慢往下浮；标题缩放入场，四条能力逐行淡入上浮。
/// 往下拖这张 sheet：图形朝四周散开、正文淡出，露出下面的主页；松手过半就收起。
/// 图形全部用 Canvas + TimelineView 画；减弱动效 / 省电档是静止背景，只保留淡入淡出。
struct IntroView: View {
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    /// 标题缩放到位
    @State private var titleIn = false
    /// 四条能力开始进场（错峰由 `stagedEntrance` 负责）
    @State private var rowsIn = false
    /// 打开完整说明
    @State private var showingGuide = false
    /// 下拖的距离（跟手，不插值）
    @State private var dragY: CGFloat = 0
    /// 这次按下是不是已经认成「下拉」
    @State private var dragging = false

    private var still: Bool { reduceMotion || !quality.animates }
    /// 0…1：下拖程度 → 图形散开、正文淡出
    private var scatter: CGFloat { min(1, max(0, dragY / 260)) }

    private let abilities: [(title: String, detail: String)] = [
        ("收款与欠款", "当天收了多少、谁还欠着，逾期单独拎出来；不方便打字就说一句。"),
        ("待办与日历", "要办的事丢进去，默认就是今天；房租水电设成周期，到日子自己出现。"),
        ("外卖配送", "电话、地址、说好几点的都记着；晚了会写迟多少分钟，送完留一句反馈。"),
        ("经营与客户簿", "按月看收入、支出和毛利；按户头记结算约定，谁该结账一清二楚。")
    ]

    var body: some View {
        ZStack(alignment: .top) {
            // 底：墨绿渐变 + 落雪（下拖时跟着走、渐渐散开）
            IntroField(scatter: scatter, still: still)
                .offset(y: dragY * 0.5)

            // 内容：比底走得慢一点，才像纸从玻璃下面抽出来
            content
                .offset(y: dragY * 0.34)
                .opacity(1 - Double(scatter) * 0.85)
        }
        .background(Color.clear)
        .contentShape(Rectangle())
        .simultaneousGesture(pull)
        .onAppear {
            guard !titleIn else { return }
            withAnimation(still ? Motion.fade : Motion.snappy.delay(0.05)) {
                titleIn = true
            }
            rowsIn = true
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityAction(.escape) { finish() }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(Radius.sheet)
        // 底透明：下拖时露出下面这一页（主页）
        .presentationBackground(.clear)
        // 收起由自己的手势决定：过半或甩得够快，才关
        .interactiveDismissDisabled()
        .sheet(isPresented: $showingGuide) {
            GuideView()
        }
    }

    // MARK: 内容

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar

            Spacer(minLength: 14)

            titleBlock

            Spacer(minLength: 18)

            abilityList

            Spacer(minLength: 16)

            footer
        }
        .padding(.horizontal, 26)
        .padding(.top, 10)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// 顶上：一根下拉条 + 关闭圆钮（下拉和按钮都能收）
    private var topBar: some View {
        HStack {
            Capsule(style: .continuous)
                .fill(IntroPalette.bone.opacity(0.28))
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.leading, 36) // 和右边的圆钮配平，胶囊才真在中间
                .accessibilityHidden(true)

            Button {
                finish()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(IntroPalette.bone)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(IntroPalette.bone.opacity(0.12)))
                    .overlay(Circle().strokeBorder(IntroPalette.bone.opacity(0.18), lineWidth: 0.75))
                    .contentShape(Circle())
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("收起功能介绍")
            .accessibilityHint("也可以把这一页往下拖")
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 图标 + 眉标
            HStack(spacing: 10) {
                SodaGlassMark(side: 34)

                Text("功能介绍")
                    .font(.caption.weight(.semibold))
                    .tracking(3)
                    .foregroundStyle(IntroPalette.faint)
            }

            Text(Soda.name)
                .font(.system(size: 42, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(IntroPalette.bone)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            // 品牌 slogan
            Text(Soda.tagline)
                .font(.caption.weight(.semibold))
                .tracking(4)
                .foregroundStyle(IntroPalette.faint)
                .padding(.bottom, 2)

            Text("一个人的账本：收款、欠款、待办、外卖配送，放在一处。给守着一个小店、一个档口、一辆车跑单的人用。")
                .font(.subheadline)
                .foregroundStyle(IntroPalette.mist)
                .fixedSize(horizontal: false, vertical: true)
        }
        // 标题缩放入场：0.9 → 1，往左对齐
        .scaleEffect(titleIn || still ? 1 : 0.9, anchor: .leading)
        .opacity(titleIn ? 1 : 0)
        .animation(still ? Motion.fade : Motion.snappy.delay(0.04), value: titleIn)
        .accessibilityElement(children: .combine)
    }

    private var abilityList: some View {
        VStack(spacing: 0) {
            ForEach(Array(abilities.enumerated()), id: \.offset) { index, item in
                abilityRow(index: index, item: item)
                    .stagedEntrance(index, appeared: rowsIn)

                if index < abilities.count - 1 {
                    Rectangle()
                        .fill(IntroPalette.bone.opacity(0.12))
                        .frame(height: 0.5)
                        .stagedEntrance(index, appeared: rowsIn)
                }
            }
        }
    }

    private func abilityRow(index: Int, item: (title: String, detail: String)) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text(String(format: "%02d", index + 1))
                .font(.system(.caption2, design: .monospaced).weight(.semibold))
                .foregroundStyle(IntroPalette.faint)
                .frame(width: 20, alignment: .leading)
                .padding(.top, 4)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(IntroPalette.bone)

                Text(item.detail)
                    .font(.footnote)
                    .foregroundStyle(IntroPalette.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Button {
                finish()
            } label: {
                Text("开始记账")
            }
            .buttonStyle(IntroSolidButtonStyle())
            .accessibilityHint("收起介绍，回到今天")

            Button {
                Haptics.tap()
                showingGuide = true
            } label: {
                HStack(spacing: 5) {
                    Text("看完整功能介绍")
                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(IntroPalette.mist)
                .frame(maxWidth: .infinity, minHeight: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Text("介绍随时能在侧边栏的「功能介绍」里再打开")
                .font(.caption2)
                .foregroundStyle(IntroPalette.faint)
                .frame(maxWidth: .infinity)
        }
    }

    // MARK: 下拉收起

    private var pull: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                // 只认往下的竖拖：横拖、上推都不接管
                guard value.translation.height > 0,
                      abs(value.translation.height) > abs(value.translation.width) else { return }
                dragging = true
                dragY = min(560, value.translation.height)
            }
            .onEnded { value in
                guard dragging else { return }
                dragging = false
                let distance = value.translation.height
                let fling = value.predictedEndTranslation.height
                if distance > 120 || fling > 340 {
                    finish()
                } else {
                    withAnimation(still ? Motion.fade : Motion.snappy) { dragY = 0 }
                }
            }
    }

    /// 收起：往下滑出画面，再交还给上层（首次介绍会把「看过」记下来）
    private func finish() {
        guard dragY < 500 else { return }
        Haptics.soft()
        guard !still else {
            onDone()
            return
        }
        withAnimation(.easeOut(duration: 0.22)) { dragY = 560 }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(170))
            onDone()
        }
    }
}

// MARK: - 墨绿底 + 落雪

/// 背景：深墨绿渐变 + 几团品牌绿的柔光 + 一层 Canvas 落雪。
/// 减弱动效 / 省电档：时间钉在 0，图形静止（只是散落在屏上，不是空的）。
/// 开屏也用这一块（`radius: 0`），两处的绿、光、雪完全一样。
struct IntroField: View {
    /// 0…1：下拖后图形朝四周散开
    var scatter: CGFloat
    var still: Bool
    /// 圆角：介绍页跟着 sheet 的 32，开屏是 0（整屏铺满）
    var radius: CGFloat = Radius.sheet

    /// 从这一页出现开始计时：第一秒里图形正从边缘飘进来
    @State private var startedAt = Date()

    /// 一片雪只生成一次：开屏和介绍页共用一个静态值，不每次建视图都重新算一遍
    private static let flakes = IntroFlake.snow()

    var body: some View {
        ZStack {
            backdrop

            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { context in
                let t = still ? 0 : max(0, context.date.timeIntervalSince(startedAt))
                Canvas { graphics, size in
                    for flake in Self.flakes {
                        draw(flake, &graphics, size, t)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var backdrop: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: IntroPalette.night, location: 0),
                    .init(color: IntroPalette.deep, location: 0.42),
                    .init(color: IntroPalette.forest, location: 0.78),
                    .init(color: IntroPalette.night, location: 1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // 右上角一团品牌绿的柔光，玻璃感和「活着」的感觉都靠它
            RadialGradient(
                colors: [Color(rgb: 0x2FBF71).opacity(0.30), .clear],
                center: UnitPoint(x: 0.84, y: 0.10),
                startRadius: 4,
                endRadius: 330
            )

            // 左下角压一档更深的墨绿，标题那一块才亮得起来
            RadialGradient(
                colors: [Color(rgb: 0x0E6B52).opacity(0.45), .clear],
                center: UnitPoint(x: 0.08, y: 0.92),
                startRadius: 8,
                endRadius: 420
            )

            LinearGradient(
                colors: [Color.white.opacity(0.05), .clear],
                startPoint: .top,
                endPoint: .center
            )
        }
    }

    /// 一颗落雪：位置按「下落 + 轻微摆动」算，旋转很慢
    private func draw(_ flake: IntroFlake, _ graphics: inout GraphicsContext, _ size: CGSize, _ t: TimeInterval) {
        let span = size.height + 180
        let raw = -90 - flake.drop * span + CGFloat(t) * flake.speed
        var y = raw.truncatingRemainder(dividingBy: span)
        if y < 0 { y += span }
        y -= 90

        let sway = sin(t * flake.swayFreq * 2 * .pi + flake.phase) * flake.sway
        var x = flake.x * size.width + CGFloat(sway)

        // 往下拖：从中间朝四周散开，同时变小、飞出去
        if scatter > 0 {
            let outward = flake.x - 0.5
            x += outward * scatter * 420
            y -= scatter * 210 * (0.5 + flake.alpha * 2)
        }

        let side = flake.size * (1 + scatter * 0.3)
        let alpha = flake.alpha * (1 - Double(scatter) * 0.7)
        guard alpha > 0.004 else { return }

        var layer = graphics
        layer.opacity = alpha
        layer.translateBy(x: x, y: y)
        layer.rotate(by: .degrees(Double(t) * flake.spin + flake.phase * 11 + Double(scatter) * 40))
        // 图形本身只算了一次（见 `path`）：每帧只做缩放，不再重走一遍 Path
        let grow = side / max(flake.size, 0.001)
        layer.scaleBy(x: grow, y: grow)

        let width = max(0.8, side * 0.045) / grow
        layer.stroke(
            flake.path,
            with: .color(IntroPalette.line),
            style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        )
    }
}

// MARK: - 一颗落雪（小账本的线条图形）

/// 六种小账本线条：小票、铜钱、本子、账柱、¥、包裹。
/// 每颗落雪有自己的尺寸、速度、摆动、旋转和透明度；参数用固定种子生成，
/// 每次打开都是同一片雪（不会一页一个样）。
private struct IntroFlake {
    var motif: Int
    /// 横向位置 0…1
    var x: CGFloat
    /// 起始在屏外的距离 0…1（越大越晚飘进来）
    var drop: CGFloat
    var size: CGFloat
    /// 每秒往下多少 pt（落雪：5…16）
    var speed: CGFloat
    var sway: CGFloat
    var swayFreq: Double
    var phase: Double
    /// 每秒转多少度（±5）
    var spin: Double
    var alpha: Double
    /// 图形路径：按自己的尺寸只算一次，每帧只做变换（30fps × 26 颗不重建 Path）
    var path: Path

    static func snow(count: Int = 26) -> [IntroFlake] {
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double((seed >> 33) & 0xFF_FFFF) / Double(0xFF_FFFF)
        }

        return (0..<count).map { index in
            let motif = index % 6
            let size = CGFloat(12 + next() * 24)
            return IntroFlake(
                motif: motif,
                x: CGFloat(0.03 + next() * 0.94),
                drop: CGFloat(next()),
                size: size,
                speed: CGFloat(5 + next() * 11),
                sway: CGFloat(4 + next() * 14),
                swayFreq: 0.10 + next() * 0.30,
                phase: next() * 6.283,
                spin: (next() - 0.5) * 10,
                alpha: 0.10 + next() * 0.17,
                path: motifPath(motif, size)
            )
        }
    }

    /// 每个图形都画在以自己为原点的 ±side/2 方框里
    static func motifPath(_ motif: Int, _ side: CGFloat) -> Path {
        let w = side * 0.72
        let h = side
        var path = Path()

        switch motif % 6 {
        case 0: // 小票
            path = Path(
                roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h * 0.88),
                cornerRadius: side * 0.06
            )
            var lineY = -h * 0.28
            for _ in 0..<3 {
                path.move(to: CGPoint(x: -w * 0.28, y: lineY))
                path.addLine(to: CGPoint(x: w * 0.28, y: lineY))
                lineY += h * 0.17
            }

        case 1: // 铜钱
            path.addEllipse(in: CGRect(x: -side * 0.30, y: -side * 0.30, width: side * 0.60, height: side * 0.60))
            path.addEllipse(in: CGRect(x: -side * 0.09, y: -side * 0.09, width: side * 0.18, height: side * 0.18))

        case 2: // 本子
            path = Path(
                roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h),
                cornerRadius: side * 0.07
            )
            path.move(to: CGPoint(x: -w * 0.22, y: -h / 2))
            path.addLine(to: CGPoint(x: -w * 0.22, y: h / 2))
            for index in 0..<3 {
                let y = -h * 0.20 + CGFloat(index) * h * 0.20
                path.move(to: CGPoint(x: -w * 0.36, y: y))
                path.addLine(to: CGPoint(x: -w * 0.08, y: y))
            }

        case 3: // 账柱
            path.move(to: CGPoint(x: -w * 0.42, y: h * 0.38))
            path.addLine(to: CGPoint(x: w * 0.42, y: h * 0.38))
            let heights: [CGFloat] = [0.32, 0.66, 0.46]
            for (index, fraction) in heights.enumerated() {
                let x = -w * 0.26 + CGFloat(index) * w * 0.26
                path.move(to: CGPoint(x: x, y: h * 0.38))
                path.addLine(to: CGPoint(x: x, y: h * 0.38 - h * fraction))
            }

        case 4: // ¥
            let top = -h * 0.40
            let mid = h * 0.02
            path.move(to: CGPoint(x: -w * 0.30, y: top))
            path.addLine(to: CGPoint(x: 0, y: mid))
            path.move(to: CGPoint(x: w * 0.30, y: top))
            path.addLine(to: CGPoint(x: 0, y: mid))
            path.move(to: CGPoint(x: 0, y: mid))
            path.addLine(to: CGPoint(x: 0, y: h * 0.40))
            for y in [h * 0.08, h * 0.24] {
                path.move(to: CGPoint(x: -w * 0.24, y: y))
                path.addLine(to: CGPoint(x: w * 0.24, y: y))
            }

        default: // 包裹
            path.move(to: CGPoint(x: -w * 0.40, y: -h * 0.32))
            path.addLine(to: CGPoint(x: w * 0.40, y: -h * 0.32))
            path.addLine(to: CGPoint(x: w * 0.30, y: h * 0.42))
            path.addLine(to: CGPoint(x: -w * 0.30, y: h * 0.42))
            path.closeSubpath()
            path.move(to: CGPoint(x: -w * 0.18, y: -h * 0.32))
            path.addLine(to: CGPoint(x: -w * 0.18, y: -h * 0.44))
            path.addLine(to: CGPoint(x: w * 0.18, y: -h * 0.44))
            path.addLine(to: CGPoint(x: w * 0.18, y: -h * 0.32))
        }

        return path
    }
}

// MARK: - 主按钮（墨绿底上的实心浅色）

private struct IntroSolidButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(IntroPalette.pillInk)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(IntroPalette.pill.opacity(configuration.isPressed ? 0.82 : 1))
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(Motion.scale(reduceMotion), value: configuration.isPressed)
    }
}
