import SwiftUI

// MARK: - 规格

/// 一块会伸缩的玻璃录音条（Kites「liquid glass voice recorder」简报到这个 App 里的落地）。
///
/// 收起是一颗 96 的圆玻璃钮；点下去长成 360×96 的胶囊，果冻弹簧
/// response 0.45 / damping 0.55；玻璃里一层品牌绿渐变光随真实音量呼吸；
/// 拖动时整块往手指方向拉长、松手弹回；点右边方块收回那颗圆钮。
enum GlassRecorder {
    static let collapsed: CGFloat = 96
    static let expanded: CGFloat = 360
    static let height: CGFloat = 96

    /// 简报指定的果冻弹簧：弹过头一点再稳住
    static let jelly = Animation.spring(response: 0.45, dampingFraction: 0.55)
    /// 拉伸松手后回弹：比长出来更软、更慢一点，才像液体
    static let liquid = Animation.spring(response: 0.5, dampingFraction: 0.62)

    // 彩光收在品牌绿这一族里：浅薄荷 → 品牌亮绿 → 定版深绿，再回到亮绿。
    // 不再用粉紫橙——这一版是记账的语音输入，颜色得跟 App 的绿一致。
    static let glowMint = Color(rgb: 0xA8F0CC)
    static let glowBright = Color(rgb: 0x3ED98A)
    static let glowDeep = Color(rgb: 0x0E6B52)

    // 玻璃的染色也从墨蓝换成深墨绿：白字（计时）压在上面才立得住
    static let tintBase = Color(rgb: 0x08201A)
    static let tintGlass = Color(rgb: 0x0C2A20)
    static let shade = Color(rgb: 0x04150F)
    /// 降低透明度时玻璃降级成的实色
    static let solid = Color(rgb: 0x123529)

    static var glowGradient: LinearGradient {
        LinearGradient(
            colors: [glowMint, glowBright, glowDeep, glowBright, glowMint],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

/// 外部（真实语音记账）交给玻璃的三个数：录没录、录了几秒、此刻的音量。
/// 给了它，玻璃就完全听外面的——自己不再计时、不再模拟音量。
struct GlassRecorderInput: Equatable {
    var recording: Bool
    var seconds: Int
    /// 实时音量 0…1（来自麦克风的 averagePower 曲线）
    var level: Double
}

/// 模拟麦克风电平：几层不同周期的正弦叠起来，像人说话时的起伏（含换气停顿）。
///
/// 只在**样片页**用它——样片不该弹麦克风权限。真实语音记账走 `GlassRecorderInput.level`，
/// 那个值是 SpeechDictation 从麦克风 dBFS 换算来的。
struct SimulatedMicLevel {
    func level(at t: TimeInterval) -> Double {
        let slow = sin(t * 2.1) * 0.30
        let mid = sin(t * 4.7 + 1.3) * 0.22
        let fast = sin(t * 9.3 + 0.6) * 0.10
        let breath = 0.5 + slow + mid + fast
        // 偶尔换气：整条彩光沉一下
        let pause = sin(t * 0.7) > 0.86 ? 0.28 : 1
        return min(1, max(0.06, breath * pause))
    }
}

// MARK: - 录音胶囊

struct LiquidGlassRecorder: View {
    /// 展开后的宽度（窄屏由外面算好传进来）
    var expandedWidth: CGFloat = GlassRecorder.expanded
    /// 受控模式：真实语音记账把自己那一份状态和处理函数交进来
    var input: GlassRecorderInput? = nil
    /// 受控模式下按麦克风（还没开始录时）
    var onStart: (() -> Void)? = nil
    /// 受控模式下按停止：把已录秒数交出去
    var onStop: ((Int) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.visualQuality) private var quality

    @State private var recording = false
    @State private var seconds = 0
    @State private var startedAt: Date?
    /// 拖动位移（不插值：跟手）
    @State private var drag: CGSize = .zero
    /// 自己的尺寸：算朝哪边拉、点按点的相对位置
    @State private var size: CGSize = .zero
    /// 连点保护：只挡住同一帧里的重复触发，不做队列
    @State private var busy = false

    /// 减弱动效 / 省电档：只淡入淡出，不位移不缩放
    private var still: Bool { reduceMotion || !quality.animates }
    /// 玻璃降级成实色
    @Environment(\.paperGlass) private var paperGlass
    private var solid: Bool { !paperGlass || reduceTransparency }

    /// 录没录：给外部就用外部的
    private var isRecording: Bool { input?.recording ?? recording }
    private var shownSeconds: Int { input?.seconds ?? seconds }
    private var liveLevel: Double? { input?.level }

    private var width: CGFloat { isRecording ? expandedWidth : GlassRecorder.collapsed }
    private var morph: Animation { still ? .easeInOut(duration: 0.2) : GlassRecorder.jelly }
    private var timeText: String {
        String(format: "%02d:%02d", shownSeconds / 60, shownSeconds % 60)
    }

    var body: some View {
        ZStack {
            glass

            // 玻璃里面的品牌绿彩光（只在录音时）
            if isRecording {
                RecorderGlow(still: still, live: liveLevel)
                    .transition(.opacity)
            }

            highlights

            content
        }
        .frame(width: width, height: GlassRecorder.height)
        .clipShape(Capsule(style: .continuous))
        .shadow(color: GlassRecorder.shade.opacity(0.32), radius: 20, y: 12)
        // 液体：往手指方向拉长、另一头略收（横向拉长时纵向变薄，体积才守恒）
        .scaleEffect(x: stretchX, y: stretchY)
        .offset(x: drag.width * 0.34, y: drag.height * 0.30)
        .rotationEffect(.degrees(still ? 0 : Double(drag.width) * 0.018))
        .animation(morph, value: isRecording)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        // 拖 / 按住：跟手拉伸，松手弹回。按钮照样能点（simultaneousGesture 不吃 tap）
        .simultaneousGesture(liquidDrag)
        .simultaneousGesture(tapLean)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isRecording ? "正在录音，\(timeText)" : "录音按钮，未开始")
        .task(id: recording) { await runClock() }
    }

    // MARK: 内容

    private var content: some View {
        ZStack {
            // 左：麦克风（收起时它就是整颗按钮）
            // 用 leading 对齐：收起时 96 宽刚好装下左边那个 96 的格子，麦克风落在圆心；
            // 展开时 Spacer 把停止键顶到右端。
            HStack(spacing: 0) {
                micButton
                    .frame(width: GlassRecorder.collapsed, height: GlassRecorder.height)

                Spacer(minLength: 0)

                stopButton
                    .frame(width: GlassRecorder.collapsed, height: GlassRecorder.height)
                    .opacity(isRecording ? 1 : 0)
                    .scaleEffect(isRecording ? 1 : 0.55)
                    .allowsHitTesting(isRecording)
            }
            .frame(width: width, height: GlassRecorder.height, alignment: .leading)

            // 中：计时（数字滚动）
            Text(timeText)
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText(countsDown: false))
                .animation(reduceMotion ? nil : .snappy(duration: 0.26), value: shownSeconds)
                .shadow(color: GlassRecorder.shade.opacity(0.35), radius: 6, y: 1)
                .opacity(isRecording ? 1 : 0)
                .scaleEffect(isRecording ? 1 : 0.94)
                .animation(morph, value: isRecording)
                .accessibilityHidden(true)
        }
        .frame(width: width, height: GlassRecorder.height)
    }

    private var micButton: some View {
        Button {
            guard !isRecording else { return }
            setRecording(true)
        } label: {
            Image(systemName: "mic.fill")
                .font(.system(size: 25, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background {
                    Circle()
                        .fill(.white.opacity(isRecording ? 0.10 : 0.20))
                        .overlay {
                            Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.75)
                        }
                }
                .contentShape(Circle())
                .scaleEffect(isRecording ? 0.92 : 1)
                .animation(morph, value: isRecording)
        }
        .buttonStyle(PressDimStyle())
        .disabled(isRecording)
        .accessibilityLabel(isRecording ? "正在录音" : "开始录音")
        .accessibilityHint(isRecording ? "" : "点一下，玻璃长成录音条")
    }

    private var stopButton: some View {
        Button {
            setRecording(false)
        } label: {
            ZStack {
                Circle()
                    .fill(.white.opacity(0.18))
                    .overlay {
                        Circle().strokeBorder(.white.opacity(0.45), lineWidth: 0.75)
                    }
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(.white)
                    .frame(width: 20, height: 20)
            }
            .frame(width: 56, height: 56)
            .contentShape(Circle())
        }
        .buttonStyle(PressDimStyle())
        .accessibilityLabel("停止录音")
    }

    // MARK: 玻璃

    private var glass: some View {
        ZStack {
            if solid {
                Capsule(style: .continuous)
                    .fill(GlassRecorder.solid)
            } else {
                Capsule(style: .continuous)
                    .fill(GlassRecorder.tintBase.opacity(0.30))
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // 染一层深墨绿：玻璃本身偏白，白字（计时）压在淡玻璃上不到 3:1，
                    // 染深才立得住，同时还是真玻璃（折射 + 系统镜面）。
                    // 用墨绿而不是墨蓝：这一层要和底下的绿彩光同色系，不然会发脏。
                    .glassEffect(
                        .regular.tint(GlassRecorder.tintGlass.opacity(0.58)),
                        in: Capsule(style: .continuous)
                    )
            }
        }
    }

    private var highlights: some View {
        ZStack {
            if !solid {
                // 上沿：光擦过去的一层镜面
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.26), .white.opacity(0)],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                    .blur(radius: 7)
                    .allowsHitTesting(false)

                // 棱：左上强、右下弱，玻璃才有厚度
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.92), location: 0),
                                .init(color: .white.opacity(0.10), location: 0.42),
                                .init(color: .white.opacity(0.55), location: 1)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.5
                    )
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: 手势

    /// 拖动：整块往手指方向拉长再弹回
    private var liquidDrag: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard !still else { return }
                // 只认一点点位移，别让计时和按钮抖得太夸张
                drag = CGSize(
                    width: max(-160, min(160, value.translation.width)),
                    height: max(-120, min(120, value.translation.height))
                )
            }
            .onEnded { _ in
                guard !still else { return }
                withAnimation(GlassRecorder.liquid) { drag = .zero }
            }
    }

    /// 轻点：玻璃朝落点探一下再粘回去（点按钮时也照做，但按钮的动作照常走）
    private var tapLean: some Gesture {
        SpatialTapGesture()
            .onEnded { value in
                guard !still, size.width > 0 else { return }
                let dx = value.location.x - size.width / 2
                let dy = value.location.y - size.height / 2
                drag = CGSize(width: dx * 0.22, height: dy * 0.18)
                withAnimation(GlassRecorder.liquid) { drag = .zero }
            }
    }

    private var stretchX: CGFloat {
        guard !still else { return 1 }
        let pull = min(0.13, abs(drag.width) / 1500)
        let squash = min(0.09, abs(drag.height) / 1600)
        return 1 + pull - squash
    }

    private var stretchY: CGFloat {
        guard !still else { return 1 }
        let pull = min(0.12, abs(drag.height) / 1300)
        let squash = min(0.07, abs(drag.width) / 2200)
        return 1 + pull - squash
    }

    // MARK: 状态机

    private func setRecording(_ on: Bool) {
        // 受控模式：自己一个数都不改，只把动作报出去（谁在听谁负责）
        if let input {
            guard input.recording != on, !busy else { return }
            busy = true
            if on { onStart?() } else { onStop?(input.seconds) }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(still ? 90 : 180))
                busy = false
            }
            return
        }

        guard recording != on, !busy else { return }
        busy = true

        if on {
            startedAt = .now
            seconds = 0
            recording = true
            Haptics.tap()
        } else {
            recording = false
            drag = .zero
            Haptics.success()
            onStop?(seconds)
            startedAt = nil
        }

        // 只锁一小段时间：动画中途再点也能立刻改方向（retarget），不会排队
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(still ? 90 : 180))
            busy = false
        }
    }

    /// 计时：每 200ms 从起点重算一次，只在秒数真的变了才改 state（数字才滚）
    private func runClock() async {
        guard recording else { return }
        while !Task.isCancelled {
            let origin = startedAt ?? .now
            let elapsed = max(0, Int(Date.now.timeIntervalSince(origin)))
            if elapsed != seconds { seconds = elapsed }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }
}

// MARK: - 按下变淡（不缩放：玻璃自己在动）

private struct PressDimStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - 玻璃里的彩光

/// 品牌绿渐变，随音量呼吸；只在录音时渲染。
/// - `live` 给了就用真实音量（语音记账那条路），
/// - 没给就用模拟电平（样片页，不弹麦克风权限）。
/// 减弱动效：不呼吸（亮度定在中间值），光还在，只是不动。
private struct RecorderGlow: View {
    var still: Bool
    var live: Double? = nil

    private let meter = SimulatedMicLevel()

    var body: some View {
        Group {
            if let live {
                field(level: still ? 0.55 : min(1, max(0, live)))
                    // 音量每 60ms 来一次：这里插一点点值，光才不是一跳一跳
                    .animation(still ? nil : .linear(duration: 0.12), value: live)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { context in
                    field(
                        level: still
                            ? 0.55
                            : meter.level(at: context.date.timeIntervalSinceReferenceDate)
                    )
                }
            }
        }
        .mask(Capsule(style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func field(level: Double) -> some View {
        ZStack {
            // 大面积底色光
            GlassRecorder.glowGradient
                .scaleEffect(x: 1.5, y: 1.8)
                .rotationEffect(.degrees(-8))
                .blur(radius: 26)
                .opacity(0.24 + 0.40 * level)

            // 贴着下沿的一条亮芯：光在玻璃里贴着边走
            LinearGradient(
                colors: [GlassRecorder.glowDeep, GlassRecorder.glowBright, GlassRecorder.glowMint],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 22)
            .blur(radius: 11)
            .offset(y: 26)
            .opacity(0.20 + 0.48 * level)
        }
        .scaleEffect(0.90 + 0.16 * level)
    }
}

// MARK: - 样片页

/// 样片：一块柔和蓝底 + 几团虚球，中间摆那块玻璃。
/// 从「设置 → 动效样片」整屏打开。
struct LiquidGlassRecorderDemo: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var lastDuration: Int?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                GlassRecorderBackdrop()

                VStack(alignment: .leading, spacing: 0) {
                    header

                    Spacer(minLength: 16)

                    LiquidGlassRecorder(
                        expandedWidth: min(GlassRecorder.expanded, geo.size.width - 32),
                        onStop: { lastDuration = $0 }
                    )
                    .frame(maxWidth: .infinity)

                    Spacer(minLength: 16)

                    footer
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 30)
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .tint(.white)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("液体玻璃录音")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)

                Text("点麦克风长成胶囊，拖它会像液体一样跟手")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(GlassRecorder.tintBase.opacity(0.22)))
                    .contentShape(Circle())
            }
            .buttonStyle(PressDimStyle())
            .accessibilityLabel("关闭样片")
        }
        .shadow(color: GlassRecorder.shade.opacity(0.18), radius: 10, y: 2)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let lastDuration {
                Text("上一段 \(String(format: "%02d:%02d", lastDuration / 60, lastDuration % 60))")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
            }

            Text("品牌绿的彩光跟着音量呼吸；样片里用模拟音量，不弹麦克风权限（语音记账那条路接的是真实麦克风电平）。开了「减弱动态效果」就只有淡入淡出，玻璃不位移。")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
        }
        .shadow(color: GlassRecorder.shade.opacity(0.20), radius: 10, y: 2)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: lastDuration)
    }
}

// MARK: - 蓝底 + 虚球

/// 柔和蓝底：几团大而虚的球（蓝、天青、紫、薄荷），够糊才像失焦的背景板。
struct GlassRecorderBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(rgb: 0x7FA8E8),
                    Color(rgb: 0xA9C4EE),
                    Color(rgb: 0xD8E4F7)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            sphere(Color(rgb: 0x3B6FE0).opacity(0.70), size: 330, x: -110, y: -250)
            sphere(Color(rgb: 0x6FD3F5).opacity(0.58), size: 260, x: 140, y: -170)
            sphere(Color(rgb: 0x8E7BF0).opacity(0.50), size: 300, x: 130, y: 260)
            sphere(Color(rgb: 0x9BE7D0).opacity(0.44), size: 220, x: -140, y: 300)

            // 顶部一点高光，玻璃的边缘才反射得到东西
            LinearGradient(
                colors: [.white.opacity(0.35), .clear],
                startPoint: .top,
                endPoint: .center
            )
        }
        .ignoresSafeArea()
        .overlay {
            // 四周压一点暗，中间那块玻璃才浮得起来
            RadialGradient(
                colors: [.clear, Color(rgb: 0x0C2A20).opacity(0.18)],
                center: .center,
                startRadius: 120,
                endRadius: 420
            )
            .ignoresSafeArea()
        }
        .accessibilityHidden(true)
    }

    private func sphere(_ color: Color, size: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [color, color.opacity(0.05)],
                    center: .center,
                    startRadius: 0,
                    endRadius: size / 2
                )
            )
            .frame(width: size, height: size)
            .offset(x: x, y: y)
            .blur(radius: 34)
    }
}
