import SwiftUI

// MARK: - 单位

/// 换算只做店里真用得上的三组：重量、面积、容积。
/// 每组一个基准单位（克 / 平方米 / 毫升），其余都写成「1 个 = 多少个基准」。
enum UnitKind: String, CaseIterable, Identifiable {
    case weight, area, volume

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weight: "重量"
        case .area: "面积"
        case .volume: "容积"
        }
    }

    var icon: String {
        switch self {
        case .weight: "scalemass"
        case .area: "square.dashed"
        case .volume: "drop"
        }
    }

    var units: [UnitDef] {
        switch self {
        case .weight:
            [
                UnitDef(name: "斤", factor: 500, base: "克"),
                UnitDef(name: "公斤", factor: 1000, base: "克"),
                UnitDef(name: "克", factor: 1, base: "克"),
                UnitDef(name: "两", factor: 50, base: "克")
            ]
        case .area:
            [
                UnitDef(name: "亩", factor: 666.666_666_7, base: "平方米"),
                UnitDef(name: "平方米", factor: 1, base: "平方米"),
                UnitDef(name: "公顷", factor: 10_000, base: "平方米")
            ]
        case .volume:
            [
                UnitDef(name: "升", factor: 1000, base: "毫升"),
                UnitDef(name: "毫升", factor: 1, base: "毫升")
            ]
        }
    }

    /// 一句换算口径（脚注用）
    var note: String {
        switch self {
        case .weight: "1 斤 = 500 克 = 0.5 公斤；1 公斤 = 2 斤 = 1000 克；1 斤 = 10 两。"
        case .area: "1 亩 ≈ 666.67 平方米（约 60 平方丈）；1 公顷 = 15 亩 = 10000 平方米。"
        case .volume: "1 升 = 1000 毫升；1 升水约 1 公斤。"
        }
    }
}

struct UnitDef: Identifiable, Hashable {
    let name: String
    /// 1 个这个单位 = 多少个基准单位
    let factor: Double
    let base: String

    var id: String { name }
}

// MARK: - 数字排版

enum UnitNumber {
    static func text(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        if value == 0 { return "0" }

        let magnitude = Swift.abs(value)
        let digits: Int
        if magnitude >= 10_000 { digits = 2 }
        else if magnitude >= 100 { digits = 2 }
        else if magnitude >= 1 { digits = 4 }
        else { digits = 6 }

        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = AppLocale.zh
        formatter.groupingSeparator = ","
        formatter.groupingSize = 3
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.4f", value)
    }
}

// MARK: - 工具页

struct UnitsTool: View {
    let onBack: () -> Void

    @State private var kind: UnitKind = .weight
    @State private var input = "1"
    @State private var from = "斤"
    @State private var copied: String?
    @FocusState private var inputFocused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var units: [UnitDef] { kind.units }
    private var selected: UnitDef { units.first { $0.name == from } ?? units[0] }
    private var amount: Double { Double(input.replacingOccurrences(of: ",", with: "")) ?? 0 }
    private var baseValue: Double { amount * selected.factor }

    var body: some View {
        ToolPage(title: "单位换算", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    kindPicker

                    inputCard

                    BentoPanel(title: "换成别的", note: "\(UnitNumber.text(amount)) \(selected.name)") {
                        let list = units
                        ForEach(Array(list.enumerated()), id: \.element.id) { index, unit in
                            CardLine(showsDivider: index < list.count - 1) {
                                row(unit)
                            }
                        }
                    }

                    Text(kind.note)
                        .formNote()
                        .padding(.horizontal, 4)

                    Text("换出来的数按四舍五入留几位小数，点一行就复制。地里、秤上、桶上量的数都能直接敲进来，比如「2.5」。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .onChange(of: kind) { _, newValue in
            // 换类别时把「从哪个单位」落回这一组的第一项，数字留着
            from = newValue.units[0].name
        }
    }

    // MARK: 类别

    private var kindPicker: some View {
        HStack(spacing: 8) {
            ForEach(UnitKind.allCases) { option in
                Button {
                    Haptics.tap()
                    withAnimation(reduceMotion ? nil : Motion.morph) { kind = option }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: option.icon)
                            .font(.caption.weight(.semibold))
                            .environment(\.locale, Locale(identifier: "en_US"))
                            .accessibilityHidden(true)
                        Text(option.title)
                            .font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(kind == option ? Color.primary : Ink.secondary)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(
                        (kind == option ? Color.primary.opacity(0.10) : Color.primary.opacity(0.04)),
                        in: Capsule(style: .continuous)
                    )
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(
                                kind == option ? Color.primary.opacity(0.24) : Color.primary.opacity(0.10),
                                lineWidth: 0.75
                            )
                    }
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(kind == option ? [.isSelected] : [])
            }
        }
    }

    // MARK: 输入

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("数量")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Ink.tertiary)

                Spacer(minLength: 8)

                Menu {
                    ForEach(units) { unit in
                        Button(unit.name) {
                            Haptics.tap()
                            from = unit.name
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(selected.name)
                            .font(.footnote.weight(.semibold))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.08), in: Capsule(style: .continuous))
                    .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75))
                }
                .accessibilityLabel("从 \(selected.name) 换算")
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("0", text: $input)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .focused($inputFocused)
                    .foregroundStyle(.primary)
                    .accessibilityLabel("要换算的数量，单位\(selected.name)")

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
                    .accessibilityLabel("清空数量")
                }
            }

            Text("基准：\(selected.name) → \(UnitNumber.text(baseValue)) \(selected.base)")
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
    }

    // MARK: 一行

    private func row(_ unit: UnitDef) -> some View {
        let value = baseValue / unit.factor
        let isSource = unit.name == selected.name

        return Button {
            copy(value: value, unit: unit)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(unit.name)
                    .font(.subheadline.weight(isSource ? .semibold : .regular))
                    .foregroundStyle(isSource ? Color.primary : Ink.secondary)
                    .frame(width: 64, alignment: .leading)

                Spacer(minLength: 8)

                Text(UnitNumber.text(value))
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                Image(systemName: copied == unit.id ? "checkmark" : "doc.on.doc")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(copied == unit.id ? Brand.color : Ink.tertiary)
                    .frame(width: 20)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(UnitNumber.text(value)) \(unit.name)")
        .accessibilityHint("点一下复制这个数")
    }

    private func copy(value: Double, unit: UnitDef) {
        UIPasteboard.general.string = UnitNumber.text(value)
        Haptics.success()
        withAnimation(reduceMotion ? nil : Motion.morph) { copied = unit.id }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            if copied == unit.id { withAnimation(Motion.fade) { copied = nil } }
        }
    }
}
