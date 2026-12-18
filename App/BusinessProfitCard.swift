import SwiftUI

// MARK: - 经营页：毛利小卡 + 毛利口径
//
// 从 BusinessView 拆出来（第 34 轮）：小卡一张、点开后长出来的整行卡一张。

/// 毛利小卡：收入 − 成本，点开在下面长出「毛利口径」
struct BusinessProfitCard: View {
    let grossProfit: Double
    let income: Double
    let cost: Double
    /// 正展开着（小卡换一颗箭头）
    let expanded: Bool
    let onToggle: () -> Void

    var body: some View {
        BentoStatCard(
            label: "毛利分析",
            value: Privacy.money(grossProfit),
            sentence: "收入 \(Privacy.money(income)) − 成本 \(Privacy.money(cost))",
            icon: "chart.line.uptrend.xyaxis",
            expanded: expanded
        ) {
            onToggle()
        }
    }
}

/// 点开毛利小卡后长出来的整行卡：启用 / 改回所选期间口径，再说明现在按什么算
struct BusinessScopePanel: View {
    /// 启用日（nil = 还没启用，先按所选期间口径）
    let sinceDate: Date?
    let scopeTitle: String
    let shortLine: String
    let footer: String
    let onEnable: () -> Void
    let onDisable: () -> Void

    var body: some View {
        BentoPanel(title: "毛利口径", footnote: footer) {
            if let sinceDate {
                // 启用了就给一条退路：以前按钮按下去就变灰，改不回所选期间口径
                CardLine {
                    Button {
                        onDisable()
                    } label: {
                        HStack(spacing: 6) {
                            Text("改回所选期间口径（现在从 \(sinceDate.shortDay) 起算）")
                                .font(.footnote)
                                .foregroundStyle(Ink.secondary)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("改回所选期间口径")
                }
            } else {
                CardLine {
                    Button {
                        onEnable()
                    } label: {
                        Text("从今天起启用毛利口径")
                            .font(.subheadline)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            CardLine(showsDivider: false) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(scopeTitle)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Ink.secondary)
                    Text(shortLine)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
