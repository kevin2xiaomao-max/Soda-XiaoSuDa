import SwiftUI

// MARK: - 记一笔的金额键盘（Add money 式按键弹跳）

/// 金额上的一键：数字、小数点、删一位
enum AmountKey: Hashable {
    case digit(Int)
    case dot
    case delete

    var label: String {
        switch self {
        case .digit(let value): return "\(value)"
        case .dot: return "."
        case .delete: return "删除"
        }
    }
}

/// 金额读数：大号圆体等宽数字。每按一位，整串弹一下放大；删一位反向收缩。
/// 数字本身走 numericText，按键时是「滚」上去的，不是直接跳。
struct AmountReadout: View {
    let text: String
    let pulse: CGFloat

    private var shown: String { text.isEmpty ? "0.00" : text }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("¥")
                .font(.title2)
                .foregroundStyle(Ink.secondary)
                .accessibilityHidden(true)

            Text(shown)
                .font(.system(size: 38, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(text.isEmpty ? Ink.tertiary : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .scaleEffect(pulse, anchor: .leading)
                .animation(Motion.snappy, value: shown)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("金额")
        .accessibilityValue(text.isEmpty ? "0" : text)
    }
}

/// 金额下面那排快捷金额：50 / 100 / 200 / 500。
/// 点一下直接填进去（盖掉原数，不是相加）；选中的那颗用品牌绿浅底——
/// 「选中」是绿允许的三个位置之一，不铺一整块绿底。
struct AmountQuickChips: View {
    var values: [Double] = [50, 100, 200, 500]
    let text: String
    let onPick: (Double) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pickedValue: Double? {
        Double(text.replacingOccurrences(of: ",", with: ""))
    }

    var body: some View {
        HStack(spacing: 8) {
            ForEach(values, id: \.self) { value in
                let picked = pickedValue == value

                Button {
                    Haptics.tap()
                    onPick(value)
                } label: {
                    Text(value.plainAmount)
                        .font(PaperType.action)
                        .monospacedDigit()
                        .foregroundStyle(picked ? StatusTone.success.ink : Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(
                            picked ? AnyShapeStyle(StatusTone.success.fill) : AnyShapeStyle(Color.primary.opacity(0.06)),
                            in: Capsule(style: .continuous)
                        )
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    picked ? AnyShapeStyle(StatusTone.success.stroke) : AnyShapeStyle(Paper.hairline),
                                    lineWidth: 0.75
                                )
                        }
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.pressScale)
                .animation(Motion.pill(reduceMotion), value: picked)
                .accessibilityLabel("金额 \(value.plainAmount)")
                .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

/// 自己画的小键盘：不再弹系统数字键盘，
/// 这样每一位都能跟着弹簧弹一下，金额也能跟着滚。
struct AmountKeypad: View {
    let onKey: (AmountKey) -> Void

    private let rows: [[AmountKey]] = [
        [.digit(1), .digit(2), .digit(3)],
        [.digit(4), .digit(5), .digit(6)],
        [.digit(7), .digit(8), .digit(9)],
        [.dot, .digit(0), .delete]
    ]

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 4) {
                    ForEach(row, id: \.self) { key in
                        Button {
                            onKey(key)
                        } label: {
                            label(for: key)
                        }
                        .buttonStyle(KeyStyle())
                        .accessibilityLabel(key.label)
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 6)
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

    @ViewBuilder
    private func label(for key: AmountKey) -> some View {
        switch key {
        case .digit(let value):
            Text("\(value)")
                .font(.system(size: 25, weight: .regular, design: .rounded))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
        case .dot:
            Text(".")
                .font(.system(size: 25, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
        case .delete:
            Image(systemName: "delete.left")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
        }
    }

    /// 键帽：按住时浅底 + 缩一点，用的是同一档 response 0.4 / damping 0.82
    private struct KeyStyle: ButtonStyle {
        @Environment(\.limber) private var limber
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(configuration.isPressed ? 0.09 : 0))
                )
                .scaleEffect(configuration.isPressed && !reduceMotion && limber != .simple ? 0.97 : 1)
                .animation(reduceMotion ? nil : limber.press(configuration.isPressed), value: configuration.isPressed)
        }
    }
}

enum AmountInput {
    static func next(_ text: String, _ key: AmountKey) -> String {
        switch key {
        case .digit(let number):
            guard (0...9).contains(number), text.count < 9 else { return text }
            if let dot = text.firstIndex(of: "."), text[dot...].count > 2 { return text }
            return (text == "0" ? "" : text) + String(number)
        case .dot:
            return text.contains(".") ? text : (text.isEmpty ? "0." : text + ".")
        case .delete:
            return String(text.dropLast())
        }
    }
}
