import SwiftUI

// MARK: - 人民币大写

/// 数字转中文大写（人民币写法）：
/// 零壹贰叁肆伍陆柒捌玖 + 拾佰仟万亿 + 元角分整。
/// 四舍五入到分；整数只写「元整」；角位是零、分位有数时补一个「零」（如 1001.05 → 壹仟零壹元零伍分）。
enum RMBText {
    static let digits = ["零", "壹", "贰", "叁", "肆", "伍", "陆", "柒", "捌", "玖"]
    private static let places = ["", "拾", "佰", "仟"]
    private static let groups = ["", "万", "亿", "万亿"]

    /// 能写出来的上限：一万亿
    static let limit: Double = 1_0000_0000_0000

    static func upper(_ amount: Double) -> String {
        guard amount.isFinite else { return "这个数写不出来" }
        let absolute = Swift.abs(amount)
        guard absolute < limit else { return "超出范围（一万亿以内）" }

        let cents = Int((absolute * 100).rounded())
        if cents == 0 { return "零元整" }

        let integer = cents / 100
        let jiao = cents / 10 % 10
        let fen = cents % 10

        var text = ""
        if integer > 0 {
            text += integerText(integer) + "元"
        }

        if jiao == 0 && fen == 0 {
            text += "整"
        } else {
            if jiao > 0 {
                text += digits[jiao] + "角"
            } else if integer > 0 && fen > 0 {
                text += "零"
            }
            if fen > 0 {
                text += digits[fen] + "分"
            }
        }

        return (amount < 0 ? "负" : "") + text
    }

    /// 整数部分：四位一组，组内零的读法按中文习惯收
    private static func integerText(_ value: Int) -> String {
        var parts: [Int] = []
        var remaining = value
        while remaining > 0 {
            parts.append(remaining % 10_000)
            remaining /= 10_000
        }

        var text = ""
        var pendingZero = false

        for index in stride(from: parts.count - 1, through: 0, by: -1) {
            let group = parts[index]
            if group == 0 {
                if !text.isEmpty { pendingZero = true }
                continue
            }
            if !text.isEmpty && (pendingZero || group < 1000) {
                text += "零"
            }
            text += groupText(group) + groups[index]
            pendingZero = false
        }
        return text
    }

    private static func groupText(_ value: Int) -> String {
        let digitsInGroup = [value / 1000 % 10, value / 100 % 10, value / 10 % 10, value % 10]
        var text = ""
        var pendingZero = false

        for (position, digit) in digitsInGroup.enumerated() {
            let unitIndex = 3 - position
            if digit == 0 {
                if !text.isEmpty { pendingZero = true }
            } else {
                if pendingZero {
                    text += "零"
                    pendingZero = false
                }
                text += digits[digit] + places[unitIndex]
            }
        }
        return text
    }
}

// MARK: - 工具页

struct MoneyTextTool: View {
    let onBack: () -> Void

    @State private var input = "1280.5"
    @State private var copied = false
    @FocusState private var focused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var amount: Double? {
        let cleaned = input
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "，", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        return Double(cleaned)
    }

    private var result: String {
        guard let amount else { return "先敲一个数" }
        return RMBText.upper(amount)
    }

    var body: some View {
        ToolPage(title: "金额大写", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    inputCard
                    resultCard
                    examples
                    Text("按人民币的写法：整数写「元整」，角、分各有字，角位是零而分位有数时补一个「零」。收据、合同、手写单据上要写大写，敲一遍复制过去就行。小数最多认到分（两位），再多会四舍五入。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("数字")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Ink.tertiary)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("¥")
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .foregroundStyle(Ink.tertiary)

                TextField("0.00", text: $input)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .focused($focused)
                    .foregroundStyle(.primary)
                    .accessibilityLabel("要写成大写的金额")

                if !input.isEmpty {
                    Button {
                        Haptics.soft()
                        input = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Ink.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清空金额")
                }
            }

            if let amount {
                Text("千分位写法：\(Money.text(amount))")
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .monospacedDigit()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
    }

    private var resultCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("大写")
                    .font(.caption.weight(.semibold))
                    .tracking(1.4)
                    .foregroundStyle(Ink.tertiary)

                Spacer(minLength: 8)

                Button {
                    copy()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text(copied ? "已复制" : "复制")
                            .font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(minHeight: 36)
                    .background(Color.primary.opacity(0.08), in: Capsule(style: .continuous))
                    .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75))
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.pressScale)
                .disabled(amount == nil)
                .accessibilityLabel(copied ? "已复制大写金额" : "复制大写金额")
            }

            Text(result)
                .font(.system(.title, design: .default, weight: .semibold))
                .foregroundStyle(.primary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .accessibilityLabel("大写金额：\(result)")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light)
        .animation(reduceMotion ? nil : Motion.morph, value: result)
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("常用的几个数")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Ink.secondary)

            HStack(spacing: 8) {
                chip("8888.88")
                chip("10000")
                chip("1001.05")
                chip("660")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light)
    }

    private func chip(_ value: String) -> some View {
        Button {
            Haptics.tap()
            input = value
        } label: {
            Text(value)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(Color.primary.opacity(0.08), in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75))
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("试算 \(value)")
    }

    private func copy() {
        guard amount != nil else { return }
        UIPasteboard.general.string = result
        Haptics.success()
        copied = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            copied = false
        }
    }
}
