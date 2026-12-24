import SwiftUI

// MARK: - 经营页 V2：首屏总览卡（收入 / 支出 / 结余）
//
// 四层布局的第一层：上面是月份切换（`BusinessMonthCard`，去玻璃），下面就是这一张卡。
// 一张卡讲清这个月：收入（大数字）+ 支出 + 结余；其余三层的入口全部下沉到后面三层。
//
// 口径一个字没动：收入 / 支出 / 结余 全部直接读 `Business.Summary`
// （income = 已收收入；expense = 成本 + 经营；net = income − expense）。
// 金额隐藏仍沿用已有的 `PrivacyAmountText`（同一个全局开关），没改 `Privacy.swift`。

/// 本月总览卡：收入、支出、结余——首屏唯一焦点（`.glassCard(.strong)` = 重点卡片）。
struct BusinessSummaryCard: View {
    /// 已收收入（Business.Summary.income）
    let income: Double
    /// 全部支出（Business.Summary.expense = 成本 + 经营）
    let expense: Double
    /// 结余 = 收入 − 支出（Business.Summary.net）
    let net: Double
    /// 这个月多少笔（只进副文，不影响金额）
    let count: Int
    let gross: Double?
    let profitCaption: String

    var body: some View {
        VStack(alignment: .leading, spacing: BusinessLayout.gap) {
            VStack(alignment: .leading, spacing: SodaSpacing.group) {
                Text("实收")
                    .font(.subheadline)
                    .foregroundStyle(Color.primary.opacity(0.72))

                PrivacyAmountText(value: income, font: PaperType.number, inkOverride: .primary)

                Text(count == 0 ? "所选日期暂无记录" : "共 \(count) 笔，含待收")
                    .font(.footnote)
                    .foregroundStyle(Color.primary.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)



            VStack(alignment: .leading, spacing: SodaSpacing.module) {
                row("支出") {
                    PrivacyAmountText(
                        value: expense,
                        isExpense: true,
                        font: .subheadline,
                        weight: .medium,
                        muted: true,
                        inkOverride: .primary
                    )
                }

                row(profitCaption) {
                    if let gross { PrivacyAmountText(value: gross, font: .subheadline, inkOverride: .primary) }
                    else { Text("暂无数据").font(.subheadline).foregroundStyle(.primary) }
                }
                row("结余") {
                    PrivacyAmountText(value: net, font: .title3.weight(.semibold), inkOverride: .primary)
                }
            }
        }
        .padding(.horizontal, SodaSpacing.pageMargin)
        .padding(.vertical, SodaSpacing.keyCardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
        .accessibilityElement(children: .contain)
    }

    /// 一行「标签 + 金额」：合并着读，VoiceOver 念成「支出 −¥332.34」
    private func row<Content: View>(
        _ label: String,
        @ViewBuilder value: () -> Content
    ) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: SodaSpacing.group) {
                Text(label).font(.subheadline).foregroundStyle(Color.primary.opacity(0.72))
                Spacer(minLength: SodaSpacing.group)
                value()
            }
            VStack(alignment: .leading, spacing: SodaSpacing.iconText) {
                Text(label).font(.subheadline).foregroundStyle(Color.primary.opacity(0.72))
                value()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
