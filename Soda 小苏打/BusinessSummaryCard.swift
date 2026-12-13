import SwiftUI

// MARK: - 经营页：本月收入大卡
//
// 从 BusinessView 拆出来（第 34 轮）。展开整屏「收入趋势」的那一下仍由 BusinessView 管，
// 这里只画卡、把手势交出去。

/// 本月收入：收入是这页最大的数字，支出是下面一行；整张卡点一下展开趋势。
struct BusinessSummaryCard: View {
    let income: Double
    let expense: Double
    /// 这个月多少笔（只进副文，不影响金额）
    let count: Int
    let onOpen: () -> Void

    var body: some View {
        Button {
            onOpen()
        } label: {
            card
        }
        .buttonStyle(.pressScale)
        .accessibilityHint("展开收入趋势，按月看柱子")
        .accessibilityAddTraits(.isButton)
    }

    /// 一张卡只讲一件事：这张就是本月收支。
    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("本月收入")
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)

                    Spacer(minLength: 4)

                    // 能点开就说一句：不然只有卡片自己知道
                    HStack(spacing: 3) {
                        Text("看趋势")
                            .font(.caption.weight(.medium))
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(Ink.tertiary)
                }

                PrivacyAmountText(value: income, font: .largeTitle.weight(.semibold))

                Text(count == 0 ? "这个月还没有记账。" : "共 \(count) 笔，含待收")
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)

            Rectangle()
                .fill(Paper.hairline)
                .frame(height: 0.5)

            HStack(alignment: .firstTextBaseline) {
                Text("支出")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                Spacer(minLength: 8)
                // 和今天页同一份藏金额开关：藏起来时这里也跟着变 ••••
                PrivacyAmountText(
                    value: expense,
                    isExpense: true,
                    font: .subheadline,
                    weight: .medium,
                    muted: true
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
    }
}
