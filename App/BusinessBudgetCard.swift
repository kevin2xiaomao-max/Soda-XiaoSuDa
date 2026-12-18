import SwiftUI

// MARK: - 经营页：月度预算小卡 + 预算页
//
// 从 BusinessView 拆出来（第 34 轮）。

/// 月度预算小卡：水位就是已花比例，超支整层变橙，点开是预算页
struct BusinessBudgetCard: View {
    let budget: Double
    let expense: Double
    /// 已花 / 预算（0…1 之外不截，用来判断超支）
    let ratio: Double
    let overPace: Bool
    let overBudget: Bool
    let onOpen: () -> Void

    var body: some View {
        BentoStatCard(
            label: "月度预算",
            value: budget > 0 ? "\(Int((ratio * 100).rounded()))%" : "未设",
            sentence: budget > 0
                ? "已用 \(Privacy.money(expense)) / \(Privacy.money(budget))"
                : "设一个数，才有节奏线和超支提醒。",
            icon: "gauge.with.dots.needle.33percent",
            status: overPace
                ? StatusDescriptor(
                    text: overBudget ? "超出预算" : "比节奏多",
                    tone: .warning,
                    icon: "exclamationmark"
                )
                : nil,
            accessory: "chevron.right",
            // 水位：液面高度就是已花比例；超支整层变橙（不和绿搭）
            level: budget > 0 ? ratio : nil,
            levelWarns: overBudget
        ) {
            onOpen()
        }
    }
}

// MARK: - 预算

struct BudgetSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var budget: Double

    @State private var text: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("¥").foregroundStyle(Ink.secondary)
                        TextField("0", text: $text)
                            .keyboardType(.decimalPad)
                            .monospacedDigit()
                    }

                    Text("只用于节奏线和超支提醒，不改任何账目。")
                        .formNote()
                } header: {
                    Text("一个月最多花")
                }
                .paperRowFill()

                Section {
                    Button("清掉预算", role: .destructive) {
                        budget = 0
                        dismiss()
                    }
                }
                .paperRowFill()
            }
            .paperBackground()
            .navigationTitle("月度预算")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("记上") {
                        let cleaned = text.replacingOccurrences(of: ",", with: "")
                        budget = max(Double(cleaned) ?? 0, 0)
                        dismiss()
                    }
                }
            }
            .onAppear {
                text = budget > 0 ? budget.plainAmount : ""
            }
        }
    }
}
