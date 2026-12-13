import SwiftUI

/// 开屏：**绿色介绍页那一屏**——深墨绿渐变 + 一抹品牌绿柔光，
/// 中间是应用图标、字标「Soda」、中文名「小苏打」、slogan「经营 · 助手 · 阅读」，
/// 底下一根品牌绿线从中间向两边拉开。整段约 1.5 秒，点任意处立即跳过。
///
/// 第 63 轮：**开屏的底换成一条静态渐变，不再用 Canvas**。
/// 以前整屏是 `IntroField`（渐变 + 两团柔光 + 26 条路径的落雪全画在 Canvas 里，
/// 外面还套一层 TimelineView）。冷启动第二帧才建这一屏，而那一帧同时还有账本在后台开库：
/// 用户机上内存峰值最高的一下就落在这里。现在底是**纯渐变 + 两团径向光**——
/// 肉眼就是同一块墨绿，但没有 Canvas、没有时间线、没有材质缓冲。
/// 飘动的雪只留在介绍页（`IntroView`），那时候 App 已经站稳了。
///
/// 节奏：
/// 1. 0.00s 玻璃方标（应用图标）淡入并放大到 1；
/// 2. 0.22s 字标、中文名、slogan 依次淡入上浮；
/// 3. 0.48s 底部品牌绿线从中间拉满；
/// 4. 1.50s 交回 ContentView，首页从同一处接力展开。
///
/// 减弱动效：不缩放、不位移，内容**直接显示**，停一下就进主页。
/// 主页在开屏背后就已经在读了，这一段不拦数据加载。
struct SplashView: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 图标淡入
    @State private var markIn = false
    /// 字标、中文名、slogan 淡入
    @State private var wordIn = false
    /// 底部品牌绿线拉开
    @State private var lineIn = false
    /// 已经交过班（点跳过和自动结束只算一次）
    @State private var finished = false

    var body: some View {
        ZStack {
            // 开屏固定这一块墨绿，不管系统什么外观都是它
            SplashBackdrop()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 0)

                // 应用图标（`flat`：不铺 ultraThinMaterial，见 `SodaGlassMark`）
                SodaGlassMark(side: 92, flat: true)
                    .scaleEffect(markIn || reduceMotion ? 1 : 0.86)
                    .opacity(markIn || reduceMotion ? 1 : 0)
                    .animation(reduceMotion ? Motion.fade : Motion.snappy, value: markIn)

                Text(Soda.mark)
                    .font(.system(size: 46, weight: .bold))
                    .tracking(2)
                    .foregroundStyle(IntroPalette.bone)
                    .padding(.top, 26)
                    .opacity(wordIn || reduceMotion ? 1 : 0)
                    .offset(y: wordIn || reduceMotion ? 0 : 10)

                Text(Soda.markZh)
                    .font(.system(size: 19, weight: .semibold))
                    .tracking(9)
                    .foregroundStyle(IntroPalette.mist)
                    .padding(.top, 6)
                    .opacity(wordIn || reduceMotion ? 1 : 0)
                    .offset(y: wordIn || reduceMotion ? 0 : 8)

                // 品牌 slogan
                Text(Soda.tagline)
                    .font(.system(size: 13, weight: .medium))
                    .tracking(5)
                    .foregroundStyle(IntroPalette.faint)
                    .padding(.top, 10)
                    .opacity(wordIn || reduceMotion ? 1 : 0)
                    .offset(y: wordIn || reduceMotion ? 0 : 6)

                Spacer(minLength: 0)

                brandLine
                    .padding(.bottom, 62)
            }
            .padding(.horizontal, 32)
            // 整体上移一点：光晕中心偏上，字压在视觉中线上
            .offset(y: -24)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: finish)
        .task { await play() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Soda 小苏打，经营 助手 阅读")
        .accessibilityHint("轻点跳过")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: 底部那条品牌绿线

    /// 一根 2.5pt 的品牌绿线，从中间向两边拉开
    private var brandLine: some View {
        Capsule(style: .continuous)
            .fill(Brand.color)
            .frame(width: lineIn || reduceMotion ? 120 : 0, height: 2.5)
            .opacity(lineIn || reduceMotion ? 1 : 0)
            .animation(.easeOut(duration: 0.45), value: lineIn)
            .frame(height: 3)
            .accessibilityHidden(true)
    }

    // MARK: 节奏

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish()
    }

    /// 整条时间线都钉在主线程：`Task.sleep` 之后不回到主线程就改 @State 是未定义行为，
    /// 冷启动头几帧会直接崩（崩之前一行日志都来不及打）。
    @MainActor
    private func play() async {
        // 开屏轻响一声 + 轻震（设置里能分别关；手机静音时只震）
        Feedback.play(.launch)

        if reduceMotion {
            // 减弱动效：不缩放、不位移，内容直接显示，稍停一下就交班
            withAnimation(Motion.fade) {
                markIn = true
                wordIn = true
                lineIn = true
            }
            _ = await wait(1100)
            finish()
            return
        }

        // 1. 0.00s：图标成形
        withAnimation(Motion.snappy) { markIn = true }

        // 2. 0.22s：字标、中文名、slogan 淡入上浮（0.30s）
        guard await wait(220) else { return }
        withAnimation(.easeOut(duration: 0.30)) { wordIn = true }

        // 3. 0.48s：品牌绿线拉开（0.45s，到 0.93s 拉满）
        guard await wait(260) else { return }
        withAnimation(.easeOut(duration: 0.45)) { lineIn = true }

        // 4. 停到 1.50s 再交班
        guard await wait(1020) else { return }
        finish()
    }

    /// 等一段再继续；这一段期间视图被收掉（点了跳过、已交班、task 被取消）就返回 false。
    @MainActor
    private func wait(_ milliseconds: Int) async -> Bool {
        do {
            try await Task.sleep(for: .milliseconds(milliseconds))
        } catch {
            return false
        }
        return !Task.isCancelled && !finished
    }
}

// MARK: - 开屏的底

/// 一块**纯渐变**的深墨绿 + 两团柔光（右上品牌绿、左下深墨绿）+ 顶上一点点白雾。
/// 色值和介绍页 `IntroField.backdrop` 完全一样：两处是同一块绿，但这里没有 Canvas、
/// 没有 TimelineView、没有半透明材质——冷启动第二帧建它几乎不花内存。
private struct SplashBackdrop: View {
    var body: some View {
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

            // 右上角一团品牌绿的柔光
            RadialGradient(
                colors: [Color(rgb: 0x2FBF71).opacity(0.30), .clear],
                center: UnitPoint(x: 0.84, y: 0.10),
                startRadius: 4,
                endRadius: 330
            )

            // 左下角压一档更深的墨绿，字标那一块才亮得起来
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
}
