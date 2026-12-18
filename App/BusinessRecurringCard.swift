import SwiftUI
import SwiftData

// MARK: - 经营页：周期记账
//
// 从 BusinessView 拆出来（第 34 轮）：小卡 + 点开的整行卡 + 新增规则的页。

/// 周期记账小卡
struct BusinessRecurringCard: View {
    let count: Int
    let sentence: String
    let expanded: Bool
    let onToggle: () -> Void

    var body: some View {
        BentoStatCard(
            label: "周期记账",
            value: count == 0 ? "未设" : "\(count) 条",
            sentence: sentence,
            icon: "arrow.triangle.2.circlepath",
            expanded: expanded
        ) {
            onToggle()
        }
    }
}

/// 点开周期记账小卡后长出来的整行卡
struct BusinessRecurringPanel: View {
    let rules: [RecurringRule]
    let onAdd: () -> Void
    let onDelete: (RecurringRule) -> Void

    var body: some View {
        BentoPanel(
            title: "周期记账",
            note: rules.isEmpty ? nil : "\(rules.count) 条",
            footnote: "同一个月只会生成一次，改规则不会重复入账。"
        ) {
            if rules.isEmpty {
                CardLine {
                    Text("还没设周期规则。房租、水电这类固定支出可以设成每月自动记一笔。")
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(Array(rules.enumerated()), id: \.element.id) { index, rule in
                    CardLine(showsDivider: index < rules.count - 1) {
                        LedgerRowView(
                            title: rule.title,
                            detail: "每月 \(rule.dayOfMonth) 日 · \(rule.category)",
                            amount: rule.amount,
                            isExpense: rule.isExpense
                        )
                        // ScrollView 里没有左滑，删除改成已有的长按菜单；删错了能抽回来
                        .contextMenu {
                            Button("删除这条规则", systemImage: "trash", role: .destructive) {
                                onDelete(rule)
                            }
                        }
                        .accessibilityAction(named: "删除这条规则") {
                            onDelete(rule)
                        }
                    }
                }
            }

            CardLine(showsDivider: false) {
                Button {
                    onAdd()
                } label: {
                    HStack(spacing: 6) {
                        Text("加一条周期规则")
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                        Spacer(minLength: 0)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 周期规则

struct AddRecurringView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var title = "房租"
    @State private var amountText = ""
    @State private var category = "房租"
    @State private var day = 1

    private var amount: Double? {
        Double(amountText.replacingOccurrences(of: ",", with: ""))
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (amount ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("这笔叫什么") {
                    TextField("例如：房租、水电、固定进货", text: $title)
                }
                .paperRowFill()

                Section("金额与分类") {
                    HStack(spacing: 6) {
                        Text("¥").foregroundStyle(Ink.secondary)
                        TextField("0.00", text: $amountText)
                            .keyboardType(.decimalPad)
                            .monospacedDigit()
                    }
                    Picker("分类", selection: $category) {
                        ForEach(Categories.expense, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                }
                .paperRowFill()

                Section {
                    Stepper("每月 \(day) 日", value: $day, in: 1...28)

                    Text("只在这个月第一次打开 App 时生成，同一个月不会重复。")
                        .formNote()
                }
                .paperRowFill()
            }
            .paperBackground()
            .navigationTitle("周期记账")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("记上") { save() }
                        .disabled(!canSave)
                }
            }
        }
    }

    private func save() {
        guard let amount, amount.isFinite, amount > 0 else { return }
        let rule = RecurringRule(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            amount: amount,
            isExpense: true,
            category: category,
            dayOfMonth: day
        )
        context.insert(rule)
        guard SaveHelper.save(context, "这条周期规则") else { context.delete(rule); return }
        dismiss()
    }
}
