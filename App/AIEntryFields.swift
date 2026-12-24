import SwiftUI

struct AIEntryFields: View {
    let card: Binding<AICard>
    let customers: [Customer]
    let invalid: Bool

    var body: some View {
        VStack(spacing: 0) {
            cardSegment("金额") {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("¥")
                        .font(.title3)
                        .foregroundStyle(Ink.secondary)

                    TextField("0.00", text: card.amountText)
                        .keyboardType(.decimalPad)
                        .monospacedDigit()
                        .font(.title2.weight(.semibold))
                }

                if invalid {
                    Text(card.wrappedValue.exceedsTotal ? "已付金额不能超过总额" : "请核对总额和已付金额")
                        .font(.caption)
                        .foregroundStyle(Warning.ink)
                }
            }


            cardSegment("分类") {
                Picker("类型", selection: card.isExpense) {
                    Text("收款").tag(false)
                    Text("支出").tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: card.wrappedValue.isExpense) { _, newValue in
                    let options = Categories.list(isExpense: newValue)
                    if !options.contains(card.wrappedValue.category) {
                        card.wrappedValue.category = options.first ?? card.wrappedValue.category
                    }
                    // 支出没有「未收」这个说法
                    if newValue { card.wrappedValue.isSettled = true }
                }

                Picker("分类", selection: card.category) {
                    ForEach(Categories.list(isExpense: card.wrappedValue.isExpense), id: \.self) { name in
                        Text(name).tag(name)
                    }
                }
                .pickerStyle(.menu)
            }


            cardSegment("日期与客户") {
                LedgerFields(card: card, customers: customers)
            }

            if !card.wrappedValue.isExpense {

                cardSegment("") {
                    // 「已付」：客户当场掏了多少，剩下的自动记成待收
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("已付")
                            .foregroundStyle(Ink.secondary)
                        Spacer(minLength: 8)
                        Text("¥").foregroundStyle(Ink.secondary)
                        TextField("0", text: card.paidText)
                            .keyboardType(.decimalPad)
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 120)
                            .accessibilityLabel("已付金额")
                    }

                    if let split = card.wrappedValue.splitPreview {
                        Text("已收 \(Privacy.money(split.paid)) · 待收 \(Privacy.money(split.unpaid))")
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if card.wrappedValue.exceedsTotal {
                        EmptyView()
                    } else if card.wrappedValue.paidValue > 0 {
                        Text("已收齐")
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                    } else {
                        // 语音说「还没收钱」就得留成未收，不能默认已收
                        Toggle("还没收到钱", isOn: Binding(
                            get: { !card.wrappedValue.isSettled },
                            set: { card.wrappedValue.isSettled = !$0 }
                        ))
                    }
                }
            }


            cardSegment("") {
                TextField("备注（可选）", text: card.note, axis: .vertical)
                    .lineLimit(1...2)
            }
        }
    }

    /// 分段卡里的一段：小标题 + 内容，16 内距
    private func cardSegment<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !title.isEmpty { Text(title).font(.caption).foregroundStyle(Ink.secondary) }

            content()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
