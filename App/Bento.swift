import SwiftUI

// MARK: - 便当格：两列并排

/// 便当格的一行两列：两张卡**同高**（同一条上沿、同一条下沿），间距 12，
/// 加上页面左右 16 的内距，整页才拼成一块、边缘齐平。
///
/// 大字号（`.xxLarge` 起）自动落成上下两整行：小卡宁可整行，也不把字挤断。
/// 默认字号到 `.xLarge` 之间才并排——再大，两列各 150 多点的宽度就放不下一句话了。
struct BentoRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var content: () -> Content

    private var stacked: Bool { typeSize > .xLarge }

    var body: some View {
        if stacked {
            VStack(spacing: Radius.gap) { content() }
        } else {
            BentoRowLayout(spacing: Radius.gap) { content() }
        }
    }
}

/// 两列等高的排版。
/// HStack 不给子视图回递行高，两张卡内容一长一短就会参差；
/// 这里先量出高的那张，再把同一个高度分给两列，矮的那张用
/// `.frame(maxHeight: .infinity)` 填满——下沿永远落在同一条线上。
struct BentoRowLayout: Layout {
    var spacing: CGFloat = Radius.gap

    private func columnWidth(_ width: CGFloat) -> CGFloat {
        max(0, (width - spacing) / 2)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let column = columnWidth(width)
        var height: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: column, height: nil))
            height = max(height, size.height)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let column = columnWidth(bounds.width)
        for (index, subview) in subviews.enumerated() where index < 2 {
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(index) * (column + spacing), y: bounds.minY),
                proposal: ProposedViewSize(width: column, height: bounds.height)
            )
        }
    }
}

// MARK: - 小卡：一个一个数字 + 一句话

/// 便当格里的小卡：**只放一个数字 + 一句话**（外加一个标签）。
/// 一张卡一件事，卡里不再塞列表、不再塞第二个数字。
///
/// - 数字用 `title3` 等宽，够不上就等比缩一点，绝不截成「…」；
/// - 一句话随卡放宽，行数不设上限（`.fixedSize` 保住完整换行）；
/// - 可展开的卡右上角一颗箭头，展开时转 180°；带 `accessory` 的卡（比如晨报的 sparkles）用它示意动作。
enum PaperCardTone: Equatable {
    case paper, ink
}

struct BentoStatCard: View {
    var label: String
    /// 那张卡的主数字；给 nil 就是纯文字卡（晨报这种本来就没有数字）
    var value: String? = nil
    var sentence: String
    var icon: String? = nil
    /// 状态胶囊（逾期才挂橙）：和别处同一颗、同一套颜色规则
    var status: StatusDescriptor? = nil
    /// 右上角的提示图标
    var accessory: String? = nil
    /// 非 nil 就是可展开的卡：箭头跟着 `expanded` 转
    var expanded: Bool? = nil
    var strength: GlassStrength = .light
    /// 卡内水位（0…1）：预算卡用它表示已花比例；nil 就没有水位
    var level: Double? = nil
    /// 水位是否报橙（超支）
    var levelWarns: Bool = false
    var tone: PaperCardTone = .paper
    var action: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private var primaryInk: Color { tone == .ink ? Paper.onInk : ThemePalette.of(scheme).textPrimary }
    private var secondaryInk: Color { tone == .ink ? Paper.onInkSoft : ThemePalette.of(scheme).textSecondary }

    var body: some View {
        if let action {
            Button(action: action) { card }
                .buttonStyle(.pressScale)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
        } else {
            card
                .accessibilityElement(children: .combine)
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(secondaryInk)
                        .accessibilityHidden(true)
                }

                Text(label)
                    .font(PaperType.cardLabel)
                    .foregroundStyle(secondaryInk)

                Spacer(minLength: 4)

                if let expanded {
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(secondaryInk)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .animation(Motion.spring, value: expanded)
                        .accessibilityHidden(true)
                } else if let accessory {
                    Image(systemName: accessory)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(secondaryInk)
                        .accessibilityHidden(true)
                }
            }

            if let value {
                Text(value)
                    .font(PaperType.metric)
                    .monospacedDigit()
                    .foregroundStyle(primaryInk)
                    // 金额不再截断：一行放不下就等比缩，最窄缩到 70%
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            Text(sentence)
                .font(.footnote)
                .foregroundStyle(secondaryInk)
                .multilineTextAlignment(.leading)
                // 小卡的文字一律完整换行，不截断、不压扁
                .fixedSize(horizontal: false, vertical: true)

            if let status {
                StatusPill(status, small: true)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            // 卡底两级：统一材质入口（液态 / 毛玻璃 / 实色）+ 可选水位层。水位在文字之下。
            ZStack {
                if tone == .ink {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .fill(Paper.ink(for: scheme))
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                .strokeBorder(Paper.inkLine, lineWidth: 1)
                        }
                } else {
                    Color.clear
                        .themeSurface(
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous),
                            role: strength.surfaceRole
                        )
                }

                if let level {
                    CardLiquidLevel(level: level, warn: levelWarns)
                }
            }
        }
    }
}

// MARK: - 整行卡：抬头 + 若干行

/// 便当格里跨整行的卡：可选抬头 + 若干 `CardLine` + 可选脚注。
/// 行自己带 16/12 的内距和分隔线，所以这里**不再**给内容加左右内距，
/// 抬头和脚注用同一个 16，才和行里的字对齐。
struct BentoPanel<Content: View>: View {
    var title: String? = nil
    /// 抬头右侧的一句话（金额、笔数这类）
    var note: String? = nil
    var footnote: String? = nil
    var strength: GlassStrength = .light
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(spacing: 0) {
                if let title {
                    CardLine {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(title)
                                .font(PaperType.action)
                                .foregroundStyle(.primary)
                                .accessibilityAddTraits(.isHeader)

                            Spacer(minLength: 8)

                            if let note {
                                Text(note)
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(Ink.secondary)
                            }
                        }
                    }
                }

                content()
            }
            .glassCard(strength)

            if let footnote {
                Text(footnote)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
