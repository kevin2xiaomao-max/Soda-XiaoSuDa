import SwiftUI

// MARK: - 语音记账：底部边缘辉光（第 22 轮，借 Kites 简报）

/// 贴着屏幕底边的一条辉光线：品牌绿 ↔ 青，横向慢慢流动，
/// 亮度跟着实时音量呼吸，上面有几颗朝上飘的火花。
/// 停止录音时（`collapsed`）整条向内收成一小段再消失。
///
/// 减弱动效 / 省电档：**整层不画**——这一轮只剩玻璃胶囊（不呼吸、不流动）和字幕条，
/// 呼吸、流动、火花全部让路，不做慢动作版。
struct VoiceEdgeGlow: View {
    /// 实时音量 0…1
    var level: Double
    /// 停止：向内收缩 + 淡出
    var collapsed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    private var still: Bool { reduceMotion || !quality.animates }

    private var green: Color { Brand.color }
    private var cyan: Color { Color(rgb: 0x2AC8D6) }

    var body: some View {
        GeometryReader { geo in
            if still {
                EmptyView()
            } else {
                glow(size: geo.size)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func glow(size: CGSize) -> some View {
        let width = max(size.width, 1)
        let height = max(size.height, 1)

        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: collapsed)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            // 音量决定亮度：没声音时也留一点底光，说话时整条亮起来
            let breath = 0.42 + 0.58 * min(1, max(0, level))
            let flow = CGFloat((t / 5.2).truncatingRemainder(dividingBy: 1))

            ZStack(alignment: .bottom) {
                // 1 底光：宽、糊，负责「亮起一片」
                flowing(width: width, height: 62, flow: flow)
                    .blur(radius: 16)
                    .opacity(0.52 * breath)

                // 2 中层：把颜色收拢到边上
                flowing(width: width, height: 18, flow: flow)
                    .blur(radius: 5)
                    .opacity(0.82 * breath)

                // 3 线：2.5pt 的实体辉光线
                flowing(width: width, height: 2.5, flow: flow)
                    .opacity(0.92 * breath)

                // 4 火花
                sparks(width: width, t: t, breath: breath)
            }
            .frame(width: width, height: height, alignment: .bottom)
            // 停止：向内收成中间一小段（横向压扁、纵向压薄）后淡出
            .scaleEffect(
                x: collapsed ? 0.04 : 1,
                y: collapsed ? 0.55 : 1,
                anchor: .bottom
            )
            .opacity(collapsed ? 0 : 1)
            .blur(radius: collapsed ? 5 : 0)
        }
        .animation(Motion.snappy, value: collapsed)
    }

    /// 一条 2 倍宽、首尾同色的渐变，横向平移一格长度：颜色看着在「流」
    private func flowing(width: CGFloat, height: CGFloat, flow: CGFloat) -> some View {
        HStack(spacing: 0) {
            LinearGradient(
                stops: [
                    .init(color: green, location: 0.00),
                    .init(color: cyan, location: 0.18),
                    .init(color: green, location: 0.36),
                    .init(color: cyan, location: 0.54),
                    .init(color: green, location: 0.72),
                    .init(color: cyan, location: 0.90),
                    .init(color: green, location: 1.00)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: width * 2, height: height)
            .offset(x: -flow * width)
        }
        .frame(width: width, height: height, alignment: .leading)
        .clipped()
    }

    /// 少量火花：位置、速度、大小都由序号推出来（不存状态，每帧只算位置）
    private func sparks(width: CGFloat, t: TimeInterval, breath: Double) -> some View {
        ZStack(alignment: .bottom) {
            ForEach(0..<9, id: \.self) { index in
                let seed = Double(index)
                let x = 0.10 + 0.80 * frac(seed * 0.61803)
                let speed = 0.15 + 0.13 * frac(seed * 0.38197)
                let climb = frac(t * speed + seed * 0.37)
                let dot = 1.6 + 2.2 * frac(seed * 0.2718)

                Circle()
                    .fill(index.isMultiple(of: 2) ? green : cyan)
                    .frame(width: dot, height: dot)
                    .blur(radius: 0.5)
                    .offset(
                        x: (x - 0.5) * width,
                        y: -CGFloat(climb) * 92
                    )
                    .opacity(sin(climb * .pi) * 0.85 * breath)
            }
        }
        .frame(width: width, height: 96, alignment: .bottom)
    }

    private func frac(_ value: Double) -> Double {
        value - floor(value)
    }
}

// MARK: - 底部字幕条

/// 底部的实时字幕：转写一个字一个字追上来，末尾一颗光标。
/// 没开口时是一句例子（可读但不抢）。
struct VoiceCaptionBar: View {
    var text: String
    var placeholder: String
    var listening: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private var isEmpty: Bool { text.isEmpty }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: listening ? "waveform" : "ellipsis")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(isEmpty ? Ink.tertiary : Brand.color)
                .frame(width: 18)
                .accessibilityHidden(true)

            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(isEmpty ? placeholder : text)
                    .font(.subheadline)
                    .foregroundStyle(isEmpty ? Ink.tertiary : Color.primary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                if !isEmpty && listening {
                    Text("▍")
                        .font(.footnote)
                        .foregroundStyle(Brand.color)
                        .opacity(reduceMotion ? 0.7 : 1)
                        .accessibilityHidden(true)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                .fill(scrim)
        }
        .overlay {
            RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.16 : 0.08), lineWidth: 0.75)
        }
        // 转写是在玻璃/辉光上面的一层实底：字始终落在 ≥4.5:1 的底上
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: text)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isEmpty ? "字幕还没开始，\(placeholder)" : "字幕：\(text)")
    }

    /// 浅色提白、深色压暗，和页眉胶囊同一个口径
    private var scrim: Color {
        scheme == .dark ? Color.black.opacity(0.34) : Color.white.opacity(0.72)
    }
}
