import SwiftUI
import SwiftData

// MARK: - 经营页：其余几张整行卡（空状态 / 经营结果 / 客户簿 / AI 分析）
//
// 从 BusinessView 拆出来（第 34 轮）：结构、文案、入口都没动。

/// 一笔账、一条规则、一份预算都没有时，整页先给的一张空状态卡
struct BusinessBlankCard: View {
    let onAdd: () -> Void

    var body: some View {
        BentoPanel {
            CardLine(showsDivider: false) {
                EmptyStateView(
                    icon: "chart.bar",
                    title: "还没有账目",
                    message: "记一笔，收支、毛利和预算就有数了；没空打字就说一句。"
                ) {
                    Button("记一笔") { onAdd() }
                        .buttonStyle(InkSolidButtonStyle())
                }
            }
        }
    }
}

/// 经营结果（毛利之后的净额与费用）
struct BusinessResultCard: View {
    let net: Double
    let operating: Double

    var body: some View {
        BentoPanel(title: "经营结果") {
            CardLine {
                HStack(alignment: .firstTextBaseline) {
                    Text("经营净额")
                    Spacer(minLength: 8)
                    AmountText(value: net)
                }
            }

            CardLine(showsDivider: false) {
                HStack(alignment: .firstTextBaseline) {
                    Text("经营费用")
                    Spacer(minLength: 8)
                    AmountText(value: operating, isExpense: true)
                }
            }
        }
    }
}

/// 客户簿入口（跨整行的一行卡）
struct BusinessCustomerCard: View {
    var body: some View {
        BentoPanel {
            CardLine(showsDivider: false) {
                NavigationLink {
                    CustomersView()
                } label: {
                    HStack(spacing: 10) {
                        Label("客户簿", systemImage: "person.2")
                            .foregroundStyle(.primary)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Ink.tertiary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// AI 经营分析入口（跨整行）
struct BusinessInsightCard: View {
    let onOpen: () -> Void

    var body: some View {
        BentoPanel(title: "AI 经营分析") {
            CardLine(showsDivider: false) {
                Button {
                    onOpen()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 16))
                            .foregroundStyle(Brand.color)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 3) {
                            Text("看这 30 天的账")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("近 30 天汇总脱敏后交给 AI：昨日概况、异常、欠款提醒、一条建议。没配 Key 就用本地规则算。")
                                .font(.caption)
                                .foregroundStyle(Ink.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 8)

                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Ink.tertiary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("打开 AI 经营分析")
                .accessibilityHint("汇总近 30 天收支、待收，脱敏后让 AI 给结论")
            }
        }
    }
}
