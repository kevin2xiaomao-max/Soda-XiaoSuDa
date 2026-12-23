import SwiftUI

// MARK: - 简易计算器

/// 大按钮的四则运算，算完点「记一笔」把结果摆成一张确认卡（走助手页那套确认卡，不另做一套假表单）。
struct CalculatorTool: View {
    let onBack: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var display = "0"
    @State private var accumulator: Double?
    @State private var pending: CalcOp?
    /// 下一位数字从头写（刚按完运算符或等号）
    @State private var fresh = true
    /// 等号后那一行算式，抄进账目备注用
    @State private var expression = ""
    @State private var errorNote: String?
    @State private var confirm: AIRequest?

    private enum CalcOp: String {
        case add = "+"
        case sub = "−"
        case mul = "×"
        case div = "÷"
    }

    private enum CalcKey: Hashable {
        case digit(String)
        case dot
        case clear
        case backspace
        case percent
        case op(CalcOp)
        case equals
    }

    var body: some View {
        ToolPage(title: "简易计算器", onBack: onBack) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Radius.gap) {
                        readout
                        entryButton
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }
                .scrollIndicators(.hidden)

                keypad
            }
        }
        .sheet(item: $confirm) { request in
            AIView(mode: .assistant, seed: nil, preset: request.preset)
        }
    }

    // MARK: 读数

    private var readout: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(expression.isEmpty ? " " : expression)
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(Ink.tertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(display)
                .font(.system(size: 46, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(display == "0" && expression.isEmpty ? Ink.tertiary : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .contentTransition(.numericText())
                .animation(Motion.snappy(reduceMotion), value: display)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("结果")
                .accessibilityValue(display)

            if let errorNote {
                Text(errorNote)
                    .font(.footnote)
                    .foregroundStyle(Warning.color)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong, radius: Radius.card)
    }

    private var entryButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                makeConfirmCard()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.pencil")
                    Text(amountValue == nil ? "先算出个数" : "记一笔 \(Money.text(amountValue ?? 0))")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                }
                .font(PaperType.headline)
                .foregroundStyle(Color.primary)
                .frame(minHeight: 48)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .glassCard(.light, radius: Radius.card)
            }
            .buttonStyle(.pressScale)
            .disabled(amountValue == nil)
            .accessibilityLabel("用这个结果记一笔")

            Text("点「记一笔」会把这笔数摆成一张确认卡：收款还是支出、分类、客户都能在卡上改，确认后才写进账本。默认按收款。")
                .formNote()
                .padding(.horizontal, 4)
        }
    }

    // MARK: 键盘

    private var keypad: some View {
        VStack(spacing: 8) {
            keyRow([.clear, .backspace, .percent, .op(.div)])
            keyRow([.digit("7"), .digit("8"), .digit("9"), .op(.mul)])
            keyRow([.digit("4"), .digit("5"), .digit("6"), .op(.sub)])
            keyRow([.digit("1"), .digit("2"), .digit("3"), .op(.add)])
            HStack(spacing: 8) {
                keyButton(.digit("0"), wide: true)
                keyButton(.dot)
                keyButton(.equals)
            }
            .frame(height: 62)
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background {
            Paper.card
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Paper.hairline)
                        .frame(height: 0.5)
                }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func keyRow(_ keys: [CalcKey]) -> some View {
        HStack(spacing: 8) {
            ForEach(keys, id: \.self) { key in
                keyButton(key)
            }
        }
        .frame(height: 62)
    }

    private func keyButton(_ key: CalcKey, wide: Bool = false) -> some View {
        Button {
            press(key)
        } label: {
            keyLabel(key)
                .frame(maxWidth: .infinity, minHeight: 62)
                .background(keyFill(key), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.pressScale)
        .layoutPriority(wide ? 0 : 1)
        .accessibilityLabel(keyLabelText(key))
    }

    @ViewBuilder
    private func keyLabel(_ key: CalcKey) -> some View {
        switch key {
        case .backspace:
            Image(systemName: "delete.left")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(.primary)
        case .equals:
            Text("=")
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        default:
            Text(keyLabelText(key))
                .font(.system(size: 24, weight: .regular, design: .rounded))
                .foregroundStyle(keyTint(key))
        }
    }

    private func keyLabelText(_ key: CalcKey) -> String {
        switch key {
        case .digit(let value): value
        case .dot: "."
        case .clear: "AC"
        case .backspace: "删除"
        case .percent: "%"
        case .op(let op): op.rawValue
        case .equals: "="
        }
    }

    private func keyTint(_ key: CalcKey) -> Color {
        switch key {
        case .op: Brand.color
        case .clear, .percent: Ink.secondary
        default: Color.primary
        }
    }

    private func keyFill(_ key: CalcKey) -> Color {
        switch key {
        case .equals: Brand.color
        case .op: Brand.color.opacity(0.12)
        default: Color.primary.opacity(0.06)
        }
    }

    // MARK: 算

    private var amountValue: Double? {
        let value = Double(display.replacingOccurrences(of: ",", with: "")) ?? 0
        return value > 0 && value.isFinite ? value : nil
    }

    private func press(_ key: CalcKey) {
        Haptics.tap()
        errorNote = nil

        switch key {
        case .digit(let value):
            inputDigit(value)
        case .dot:
            inputDot()
        case .clear:
            display = "0"
            accumulator = nil
            pending = nil
            expression = ""
            fresh = true
        case .backspace:
            backspace()
        case .percent:
            display = Self.text((Double(display) ?? 0) / 100)
            fresh = true
        case .op(let op):
            choose(op)
        case .equals:
            evaluate()
        }
    }

    private func inputDigit(_ digit: String) {
        if fresh {
            display = digit
            fresh = false
            return
        }
        guard display.count < 12 else { return }
        display = display == "0" ? digit : display + digit
    }

    private func inputDot() {
        if fresh {
            display = "0."
            fresh = false
            return
        }
        guard !display.contains(".") else { return }
        display += "."
    }

    private func backspace() {
        guard !fresh else {
            display = "0"
            return
        }
        display.removeLast()
        if display.isEmpty {
            display = "0"
            fresh = true
        }
    }

    private func choose(_ op: CalcOp) {
        if let pending, let accumulator, !fresh {
            guard let value = Self.apply(accumulator, Double(display) ?? 0, pending) else {
                fail()
                return
            }
            self.accumulator = value
            display = Self.text(value)
        } else {
            accumulator = Double(display) ?? 0
        }
        pending = op
        fresh = true
        expression = "\(Self.text(accumulator ?? 0)) \(op.rawValue)"
    }

    private func evaluate() {
        guard let pending, let accumulator else { return }
        let rhs = Double(display) ?? 0
        guard let value = Self.apply(accumulator, rhs, pending) else {
            fail()
            return
        }
        expression = "\(Self.text(accumulator)) \(pending.rawValue) \(Self.text(rhs)) ="
        display = Self.text(value)
        self.accumulator = nil
        self.pending = nil
        fresh = true
    }

    private func fail() {
        display = "0"
        accumulator = nil
        pending = nil
        fresh = true
        expression = ""
        errorNote = "不能除以 0。"
        Haptics.warning()
    }

    private static func apply(_ lhs: Double, _ rhs: Double, _ op: CalcOp) -> Double? {
        switch op {
        case .add: return lhs + rhs
        case .sub: return lhs - rhs
        case .mul: return lhs * rhs
        case .div: return rhs == 0 ? nil : lhs / rhs
        }
    }

    /// 读数：整数就写整数，小数留到 4 位并去掉尾零（够记账用，也不会冒出科学计数法）
    private static func text(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        var text = String(format: "%.4f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text.isEmpty ? "0" : text
    }

    // MARK: 记一笔

    private func makeConfirmCard() {
        guard let value = amountValue else {
            Haptics.warning()
            return
        }
        let note = expression.isEmpty
            ? "计算器 \(display)"
            : "计算器 \(expression) \(display)"
        let card = AICard(
            kind: .entry,
            amountText: value.plainAmount,
            isExpense: false,
            category: Categories.income[0],
            note: note
        )
        confirm = AIRequest(seed: nil, preset: [card])
    }
}
