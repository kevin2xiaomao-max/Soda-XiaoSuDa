import SwiftUI

// MARK: - 待办页顶部：完成度卡
//
// 全项目第二张、也是最后一张「深墨绿渐变」卡：跟经营页的洞察卡同一套长相
// （同一组渐变端点、同样的内发光描边、同样的白字分层），除此之外所有卡片仍是液态玻璃。
// 里面的一切都用白色透明度分层：不掺金、不掺第二种色相，品牌绿也不进来——
// 深墨绿底上的绿自己会糊成一片，做完的段用实色白才看得清。
// 减弱动效：分段不生长，直接到位。
//
// V3：待办页把这张卡降为「紧凑辅助」——`compact: true` 时字号、进度条、上下内距都收一档；
// 数字、分段、那句话、无障碍朗读全部保留，只是不再抢首屏第一眼（第一眼交给「今天」那一组）。

struct TodoProgressCard: View {
    let done: Int
    let total: Int
    /// 「今天」「这天」「全部」：卡片自己说清在数哪一摊
    let scope: String
    /// V3：紧凑辅助档（默认 false，保持原来的大卡长相）
    var compact: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    /// 分段是否已经长到该有的长度
    @State private var grown = false

    private var still: Bool { reduceMotion || !quality.animates }

    private static let maxSegments = 12

    private var segments: Int {
        guard total > 0 else { return 0 }
        return min(total, Self.maxSegments)
    }

    /// 段数 = 件数时一段一件；件数太多就按比例亮
    private var litSegments: Int {
        guard segments > 0 else { return 0 }
        if total <= Self.maxSegments { return min(done, segments) }
        return Int((Double(done) / Double(total) * Double(segments)).rounded())
    }

    private var percent: Int {
        guard total > 0 else { return 0 }
        return Int((Double(done) / Double(total) * 100).rounded())
    }

    private var sentence: String {
        guard total > 0 else { return "\(scope)还没有安排，写一件就会出现在这里。" }
        let left = max(total - done, 0)
        if left == 0 { return "\(scope)这 \(total) 件都做完了。" }
        return "\(scope)还有 \(left) 件开着。"
    }

    /// 进度条粗细：紧凑档 5pt，大卡 8pt
    private var barHeight: CGFloat { compact ? 5 : 8 }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 7 : 12) {
            header

            segmentsBar

            Text(sentence)
                .font(compact ? .caption2 : .caption)
                .foregroundStyle(.white.opacity(0.62))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, compact ? 16 : 18)
        .padding(.vertical, compact ? 11 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { cardBackground }
        .overlay { innerGlow }
        .onAppear {
            if still {
                grown = true
            } else {
                withAnimation(Motion.snappy.delay(0.08)) { grown = true }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            total > 0
                ? "完成度，已完成 \(done)，共 \(total) 件，\(percent)%。\(sentence)"
                : "完成度，\(scope)还没有安排。"
        )
    }

    // MARK: 抬头：已完成 done/total + 百分比

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("已完成")
                .font(compact ? .caption : .subheadline)
                .foregroundStyle(.white.opacity(0.78))

            Text(total > 0 ? "\(done)/\(total)" : "—")
                .font(.system(size: compact ? 20 : 32, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Spacer(minLength: 8)

            if total > 0 {
                Text("\(percent)%")
                    .font(compact ? .caption2.weight(.medium) : .footnote.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.72))
            }
        }
    }

    // MARK: 分段进度条（段=件数，做完的段实色白）

    private var segmentsBar: some View {
        Group {
            if segments > 0 {
                HStack(spacing: compact ? 3 : 4) {
                    ForEach(0..<segments, id: \.self) { index in
                        Capsule(style: .continuous)
                            .fill(index < litSegments ? Color.white : Color.white.opacity(0.20))
                            .frame(height: barHeight)
                            .frame(maxWidth: .infinity)
                            .scaleEffect(x: 1, y: grown ? 1 : 0.55, anchor: .center)
                            .opacity(grown ? 1 : 0.35)
                    }
                }
                .frame(height: barHeight)
                .animation(still ? nil : Motion.pill(reduceMotion), value: litSegments)
            } else {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.18))
                    .frame(height: barHeight)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: 长相：跟 BusinessInsightHero 同一套

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
    }

    private var cardBackground: some View {
        shape
            .fill(
                LinearGradient(
                    colors: [Color(rgb: 0x0F5F3A), Color(rgb: 0x08301F)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
            }
            .shadow(
                color: .black.opacity(compact ? 0.14 : 0.20),
                radius: compact ? 10 : 14,
                y: compact ? 6 : 8
            )
    }

    /// 内发光描边：一圈亮白描边，外加一圈糊开的同色光，用卡形自己裁边，
    /// 光只留在内侧，看着像玻璃被从里面点亮。
    private var innerGlow: some View {
        ZStack {
            shape
                .inset(by: 1)
                .stroke(Color.white.opacity(0.5), lineWidth: 2.5)
                .blur(radius: 5)
                .mask(
                    shape.fill(
                        LinearGradient(
                            colors: [Color.white, Color.white.opacity(0.35), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
