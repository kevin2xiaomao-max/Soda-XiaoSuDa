import SwiftUI
import SwiftData

// MARK: - 经营页：其余几张整行卡（空状态 / 经营结果 / 客户簿 / AI 分析）
//
// 从 BusinessView 拆出来（第 34 轮）：结构、文案、入口都没动。
// V2 在这里新增三样：四层布局的节奏常量 `BusinessLayout`、分区标题 `BusinessSectionHeader`、
// 收入趋势入口 `BusinessTrendEntryCard`（核心功能的三个独立入口之一）。

// MARK: - 经营页 V2：四层布局的节奏与分区标题

/// 经营页 V2 纵向节奏：四层卡片共用一套间距（和 `TodayLayout` 同一组数值）。
enum BusinessLayout {
    /// 卡片与卡片之间（模块间距）
    static let gap: CGFloat = SodaSpacing.module
    /// 卡片左右内距
    static let paddingH: CGFloat = SodaSpacing.cardPadding
    /// 单块卡片的上下内距
    static let paddingV: CGFloat = SodaSpacing.cardPadding
}

/// 分区标题（核心功能 / 经营管理 / 账务管理）：普通文字，不套卡、不占玻璃。
struct BusinessSectionHeader: View {
    let title: String
    /// 右侧一行小字（这一层有哪几件事），没有就不给
    var note: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Ink.secondary)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            if let note {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(Ink.tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .padding(.horizontal, 2)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 收入趋势入口（核心功能第一件，独立入口）：近 6 月 / 近 12 月，点开就是整屏趋势。
/// 入口本身不放金额——首屏的数字只留给总览卡；合计与柱子在原来的
/// `IncomeTrendDetail` / `TrendMath` 里，统计口径一个字没动。
struct BusinessTrendEntryCard: View {
    let onOpen: () -> Void

    var body: some View {
        BentoPanel(title: "收入趋势") {
            CardLine(showsDivider: false) {
                Button {
                    onOpen()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.system(size: 16))
                            .foregroundStyle(Brand.color)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 3) {
                            Text("近 6 月 / 近 12 月")
                                .font(PaperType.action)
                                .foregroundStyle(.primary)
                            Text("按月看收入柱子，横滑看每个月。")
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
                .accessibilityLabel("打开收入趋势")
                .accessibilityHint("近 6 个月或近 12 个月的收入柱子")
            }
        }
    }
}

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
                    HStack(spacing: 12) {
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
    let period: String
    let onOpen: () -> Void

    var body: some View {
        BentoPanel(title: "AI 经营分析") {
            CardLine(showsDivider: false) {
                Button {
                    onOpen()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 16))
                            .foregroundStyle(Brand.color)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(period)
                                .font(PaperType.action)
                                .foregroundStyle(.primary)
                            Text("先看本机分析。需要进一步解读时，再确认发送脱敏汇总。")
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
                .accessibilityHint("查看所选时段的收支与待收")
            }
        }
    }
}
