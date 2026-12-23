import SwiftUI

// MARK: - 找零计算

/// 应收 / 实收两行，找零写大字。点数字直接进「实收」，点另一行就切过去改它。
struct ChangeTool: View {
    let onBack: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var dueText = ""
    @State private var paidText = ""
    /// 键盘现在往哪一行送数字：默认「实收」（收钱时先按客人递过来的钱）
    @State private var active: Field = .paid

    private enum Field: Hashable {
        case due
        case paid

        var title: String {
            switch self {
            case .due: "应收"
            case .paid: "实收"
            }
        }
    }

    private var due: Double { Self.number(dueText) }
    private var paid: Double { Self.number(paidText) }
    private var change: Double { paid - due }

    /// 两边都填了才算得出结果
    private var ready: Bool { due > 0 && paid > 0 }

    var body: some View {
        ToolPage(title: "找零计算", onBack: onBack) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Radius.gap) {
                        fieldRow(.due)
                        fieldRow(.paid)
                        changeCard

                        HStack(spacing: 12) {
                            Button("实收 = 应收") {
                                Haptics.tap()
                                paidText = dueText
                                active = .paid
                            }
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                            .frame(minHeight: 44)

                            Spacer(minLength: 8)

                            Button("两个都清空") {
                                Haptics.soft()
                                dueText = ""
                                paidText = ""
                                active = .paid
                            }
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                            .frame(minHeight: 44)
                        }
                        .padding(.horizontal, 4)

                        Text("点一行就切到那一行输数；「实收 = 应收」是正好收齐。找零只看这里，不写进账本——真要记账回今天页「记一笔」。")
                            .formNote()
                            .padding(.horizontal, 4)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }
                .scrollIndicators(.hidden)

                AmountKeypad(onKey: pressKey)
            }
        }
    }

    // MARK: 两行金额

    private func fieldRow(_ field: Field) -> some View {
        let text = field == .due ? dueText : paidText
        let isActive = active == field

        return Button {
            Haptics.tap()
            active = field
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(field.title)
                    .font(PaperType.headline)
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                Text("¥")
                    .font(.title3)
                    .foregroundStyle(Ink.secondary)

                Text(text.isEmpty ? "0.00" : text)
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(text.isEmpty ? Ink.tertiary : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .animation(Motion.snappy(reduceMotion), value: text)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 64)
            .frame(maxWidth: .infinity)
            .glassCard(.light, radius: Radius.card)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(isActive ? Brand.color : Color.clear, lineWidth: 2)
            }
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("\(field.title)，\(text.isEmpty ? "还没填" : text)")
        .accessibilityHint("点一下，键盘就输这一行")
    }

    // MARK: 找零

    private var changeCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ready ? (change >= 0 ? "找零" : "还差") : "找零")
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("¥")
                    .font(.title2)
                    .foregroundStyle(Ink.secondary)
                    .opacity(ready ? 1 : 0.4)

                Text(ready ? Self.text(abs(change)) : "0.00")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(ready ? (change < 0 ? Warning.color : Color.primary) : Ink.tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .contentTransition(.numericText())
                    .animation(Motion.snappy(reduceMotion), value: change)
            }

            Text(sentence)
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong, radius: Radius.card)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("找零")
        .accessibilityValue(ready ? Self.text(abs(change)) : "还没填")
    }

    private var sentence: String {
        guard ready else { return "填好应收和实收，这里就写找多少。" }
        if change < 0 { return "实收比应收少 \(Money.text(abs(change)))，钱还没给够。" }
        if change == 0 { return "正好收齐，不用找。" }
        return "找给客人 \(Money.text(change))。"
    }

    // MARK: 键盘

    private func pressKey(_ key: AmountKey) {
        let current = active == .due ? dueText : paidText
        let next: String

        switch key {
        case .digit(let digit):
            next = Self.append("\(digit)", to: current)
        case .dot:
            guard !current.contains(".") else { return }
            next = current.isEmpty ? "0." : current + "."
        case .delete:
            guard !current.isEmpty else { return }
            next = String(current.dropLast())
        }

        Haptics.tap()
        if active == .due {
            dueText = next
        } else {
            paidText = next
        }
    }

    /// 和小键盘的手感一致：最多 9 位、小数最多两位、前导 0 不重复
    private static func append(_ piece: String, to text: String) -> String {
        guard text.count < 9 else { return text }
        if let dot = text.firstIndex(of: ".") {
            let decimals = text.distance(from: dot, to: text.endIndex) - 1
            guard decimals < 2 else { return text }
        }
        if text == "0" { return piece }
        return text + piece
    }

    private static func number(_ text: String) -> Double {
        Double(text.replacingOccurrences(of: ",", with: "")) ?? 0
    }

    private static func text(_ value: Double) -> String {
        guard value.isFinite else { return "0.00" }
        return String(format: "%.2f", value)
    }
}
