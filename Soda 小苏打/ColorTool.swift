import SwiftUI
import PhotosUI
import CoreImage
import CoreImage.CIFilterBuiltins

// MARK: - 颜色与三套写法

/// 一个颜色，同时能写出 HEX / RGB / HSL / HSV 四种样子。
/// 内部只存 0…1 的 r,g,b：滑块调色最直接，另三套写法都是算出来的。
struct RGBColor: Equatable {
    var r: Double
    var g: Double
    var b: Double

    init(r: Double, g: Double, b: Double) {
        self.r = min(1, max(0, r))
        self.g = min(1, max(0, g))
        self.b = min(1, max(0, b))
    }

    init(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        if text.count == 3 {
            text = text.map { "\($0)\($0)" }.joined()
        }
        guard text.count == 6, let value = UInt32(text, radix: 16) else {
            self.init(r: 0.55, g: 0.55, b: 0.55)
            return
        }
        self.init(
            r: Double((value >> 16) & 0xFF) / 255,
            g: Double((value >> 8) & 0xFF) / 255,
            b: Double(value & 0xFF) / 255
        )
    }

    // MARK: 写法

    var hex6: String {
        String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    var rgb255: (r: Int, g: Int, b: Int) {
        (Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    var rgbText: String {
        let value = rgb255
        return "rgb(\(value.r), \(value.g), \(value.b))"
    }

    /// h 0…360，s / l 0…1
    var hsl: (h: Double, s: Double, l: Double) {
        let maxValue = max(r, g, b)
        let minValue = min(r, g, b)
        let lightness = (maxValue + minValue) / 2
        let delta = maxValue - minValue
        guard delta > 0.00001 else { return (0, 0, lightness) }

        let saturation = delta / (1 - abs(2 * lightness - 1))
        var hue: Double
        if maxValue == r {
            hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
        } else if maxValue == g {
            hue = (b - r) / delta + 2
        } else {
            hue = (r - g) / delta + 4
        }
        hue *= 60
        if hue < 0 { hue += 360 }
        return (hue, min(1, saturation), lightness)
    }

    var hslText: String {
        let value = hsl
        return String(format: "hsl(%.0f, %.0f%%, %.0f%%)", value.h, value.s * 100, value.l * 100)
    }

    /// h 0…360，s / v 0…1
    var hsv: (h: Double, s: Double, v: Double) {
        let maxValue = max(r, g, b)
        let minValue = min(r, g, b)
        let delta = maxValue - minValue
        guard maxValue > 0.00001 else { return (0, 0, 0) }
        let saturation = delta / maxValue
        guard delta > 0.00001 else { return (0, saturation, maxValue) }

        var hue: Double
        if maxValue == r {
            hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
        } else if maxValue == g {
            hue = (b - r) / delta + 2
        } else {
            hue = (r - g) / delta + 4
        }
        hue *= 60
        if hue < 0 { hue += 360 }
        return (hue, saturation, maxValue)
    }

    var hsvText: String {
        let value = hsv
        return String(format: "hsv(%.0f, %.0f%%, %.0f%%)", value.h, value.s * 100, value.v * 100)
    }

    // MARK: 从 HSL / HSV 回来

    static func from(h: Double, s: Double, l: Double) -> RGBColor {
        let hue = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let c = (1 - abs(2 * l - 1)) * s
        let x = c * (1 - abs((hue / 60).truncatingRemainder(dividingBy: 2) - 1))
        let m = l - c / 2
        let (r1, g1, b1): (Double, Double, Double)
        switch hue {
        case ..<60: (r1, g1, b1) = (c, x, 0)
        case ..<120: (r1, g1, b1) = (x, c, 0)
        case ..<180: (r1, g1, b1) = (0, c, x)
        case ..<240: (r1, g1, b1) = (0, x, c)
        case ..<300: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        return RGBColor(r: r1 + m, g: g1 + m, b: b1 + m)
    }

    static func fromHSV(h: Double, s: Double, v: Double) -> RGBColor {
        let hue = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let c = v * s
        let x = c * (1 - abs((hue / 60).truncatingRemainder(dividingBy: 2) - 1))
        let m = v - c
        let (r1, g1, b1): (Double, Double, Double)
        switch hue {
        case ..<60: (r1, g1, b1) = (c, x, 0)
        case ..<120: (r1, g1, b1) = (x, c, 0)
        case ..<180: (r1, g1, b1) = (0, c, x)
        case ..<240: (r1, g1, b1) = (0, x, c)
        case ..<300: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        return RGBColor(r: r1 + m, g: g1 + m, b: b1 + m)
    }

    var color: Color { Color(rgb: UInt32(hex6.dropFirst(), radix: 16) ?? 0x888888) }

    /// 文字压在这个颜色上该用黑还是白（按相对亮度算）
    var readableInk: Color {
        let luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        return luminance > 0.42 ? Color(rgb: 0x14140F) : Color.white
    }

    private func linear(_ value: Double) -> Double {
        value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
}

// MARK: - 从照片取色

enum PhotoColor {
    /// 一张图的平均色（CIAreaAverage，一张图缩成一个像素）
    static func average(of image: UIImage) -> RGBColor? {
        guard let source = CIImage(image: image) else { return nil }
        let filter = CIFilter.areaAverage()
        filter.inputImage = source
        filter.extent = source.extent
        guard let output = filter.outputImage else { return nil }

        var pixels = [UInt8](repeating: 0, count: 4)
        let context = CIContext(options: nil)
        context.render(
            output,
            toBitmap: &pixels,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        return RGBColor(
            r: Double(pixels[0]) / 255,
            g: Double(pixels[1]) / 255,
            b: Double(pixels[2]) / 255
        )
    }

    /// 取出来的灰扑扑的平均色，提一点饱和：照着当强调色用才有点像样的颜色
    static func vivid(_ color: RGBColor) -> RGBColor {
        let hsl = color.hsl
        guard hsl.s > 0.04 else { return color }
        return RGBColor.from(h: hsl.h, s: min(1, hsl.s * 1.25 + 0.06), l: min(0.62, max(0.34, hsl.l)))
    }
}

// MARK: - 工具页

struct ColorTool: View {
    let onBack: () -> Void

    @State private var color = RGBColor(hex: "#146B52")
    @State private var mode: Mode = .rgb
    @State private var pickerItem: PhotosPickerItem?
    @State private var pickingPhoto = false
    @State private var copied: String?
    @State private var hexField = "#146B52"
    @State private var accentNote: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var accent = ThemeAccent.shared

    private enum Mode: String, CaseIterable, Identifiable {
        case rgb, hsl, hsv
        var id: String { rawValue }
        var title: String {
            switch self {
            case .rgb: "RGB"
            case .hsl: "HSL"
            case .hsv: "HSV"
            }
        }
    }

    var body: some View {
        ToolPage(title: "颜色转换", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    swatch
                    sliderCard
                    codeCard
                    photoCard
                    accentCard

                    Text("四种写法都是同一个颜色换着说：HEX 给设计稿和网页，RGB 给屏幕，HSL 看明暗和饱和度最直观，HSV 是取色器那一套。取色时用系统相册选一张照片，算它的平均色再提一点饱和，照着当强调色才好看。设成强调色只改 App 里图标和选中态的那个色，不改账本、也不动外观和材质。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await load(item) }
        }
    }

    // MARK: 大色块

    private var swatch: some View {
        VStack(alignment: .leading, spacing: 10) {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(color.color)
                .frame(height: 132)
                .overlay(alignment: .bottomLeading) {
                    Text(color.hex6)
                        .font(.system(size: 22, weight: .bold, design: .monospaced))
                        .foregroundStyle(color.readableInk)
                        .padding(14)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                }
                .accessibilityLabel("当前颜色 \(color.hex6)")

            HStack(spacing: 8) {
                Text("HEX 直接改")
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)

                TextField("#146B52", text: $hexField)
                    .font(.system(.footnote, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit(applyHex)
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(Color.primary.opacity(0.06), in: Capsule(style: .continuous))
                    .accessibilityLabel("输入 HEX 色值")

                Button("用这个") { applyHex() }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("应用输入的 HEX 色值")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
    }

    // MARK: 滑块

    private var sliderCard: some View {
        BentoPanel(title: "滑块调色", note: mode.title) {
            CardLine {
                HStack(spacing: 8) {
                    ForEach(Mode.allCases) { option in
                        Button {
                            Haptics.tap()
                            withAnimation(reduceMotion ? nil : Motion.morph) { mode = option }
                        } label: {
                            Text(option.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(mode == option ? Color.primary : Ink.secondary)
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .background(
                                    mode == option ? Color.primary.opacity(0.10) : Color.primary.opacity(0.04),
                                    in: Capsule(style: .continuous)
                                )
                                .overlay {
                                    Capsule(style: .continuous)
                                        .strokeBorder(
                                            mode == option ? Color.primary.opacity(0.22) : Color.primary.opacity(0.08),
                                            lineWidth: 0.75
                                        )
                                }
                                .contentShape(Capsule(style: .continuous))
                        }
                        .buttonStyle(.pressScale)
                        .accessibilityLabel(option.title)
                        .accessibilityAddTraits(mode == option ? [.isSelected] : [])
                    }
                }
            }

            CardLine(showsDivider: false) {
                VStack(spacing: 12) {
                    switch mode {
                    case .rgb:
                        channel("R", value: binding(\.r), detail: "\(color.rgb255.r)")
                        channel("G", value: binding(\.g), detail: "\(color.rgb255.g)")
                        channel("B", value: binding(\.b), detail: "\(color.rgb255.b)")
                    case .hsl:
                        channel("色相", value: hslBinding(\.h), detail: String(format: "%.0f°", color.hsl.h))
                        channel("饱和", value: hslBinding(\.s), detail: String(format: "%.0f%%", color.hsl.s * 100))
                        channel("明度", value: hslBinding(\.l), detail: String(format: "%.0f%%", color.hsl.l * 100))
                    case .hsv:
                        channel("色相", value: hsvBinding(\.h), detail: String(format: "%.0f°", color.hsv.h))
                        channel("饱和", value: hsvBinding(\.s), detail: String(format: "%.0f%%", color.hsv.s * 100))
                        channel("明度", value: hsvBinding(\.v), detail: String(format: "%.0f%%", color.hsv.v * 100))
                    }
                }
            }
        }
    }

    private func channel(_ name: String, value: Binding<Double>, detail: String) -> some View {
        HStack(spacing: 10) {
            Text(name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Ink.secondary)
                .frame(width: 34, alignment: .leading)

            Slider(value: value, in: 0...1)
                .tint(Brand.color)
                .accessibilityLabel(name)
                .accessibilityValue(detail)

            Text(detail)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(Ink.secondary)
                .frame(width: 46, alignment: .trailing)
        }
    }

    // MARK: 四种写法

    private var codeCard: some View {
        BentoPanel(title: "四种写法", note: "点一行复制") {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                CardLine(showsDivider: index < rows.count - 1) {
                    Button {
                        copy(row.value)
                    } label: {
                        HStack(spacing: 10) {
                            Text(row.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Ink.tertiary)
                                .frame(width: 40, alignment: .leading)

                            Text(row.value)
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)

                            Spacer(minLength: 8)

                            Image(systemName: copied == row.value ? "checkmark" : "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(copied == row.value ? Brand.color : Ink.tertiary)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(row.title) \(row.value)")
                    .accessibilityHint("点一下复制")
                }
            }
        }
    }

    private var rows: [(title: String, value: String)] {
        [
            ("HEX", color.hex6),
            ("RGB", color.rgbText),
            ("HSL", color.hslText),
            ("HSV", color.hsvText)
        ]
    }

    // MARK: 照片取色

    private var photoCard: some View {
        BentoPanel(title: "照片取色", note: pickingPhoto ? "算着呢" : "选张图") {
            CardLine(showsDivider: false) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("从相册挑一张，算它的平均色，再提一点饱和。招牌、布料、菜、墙，什么都能取。")
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        HStack(spacing: 6) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.footnote.weight(.semibold))
                                .accessibilityHidden(true)
                            Text("从相册取色")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.primary.opacity(0.08), in: Capsule(style: .continuous))
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
                        }
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("从相册选一张照片取色")
                }
            }
        }
    }

    private func load(_ item: PhotosPickerItem) async {
        pickingPhoto = true
        defer { pickingPhoto = false }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data),
              let average = PhotoColor.average(of: image) else { return }
        let vivid = PhotoColor.vivid(average)
        withAnimation(reduceMotion ? nil : Motion.morph) { apply(vivid) }
        Haptics.success()
    }

    // MARK: 强调色

    private var accentCard: some View {
        BentoPanel(title: "主题强调色", note: accent.custom == nil ? "品牌绿" : "自定义") {
            CardLine {
                HStack(spacing: 10) {
                    Circle()
                        .fill(Brand.color)
                        .frame(width: 26, height: 26)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75))
                        .accessibilityHidden(true)

                    Text("现在的强调色")
                        .font(.subheadline)
                        .foregroundStyle(.primary)

                    Spacer(minLength: 8)

                    Text(currentAccentText)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(Ink.secondary)
                }
            }

            CardLine {
                Button {
                    setAccent()
                } label: {
                    Label("设为强调色", systemImage: "paintpalette")
                }
                .buttonStyle(.solidCapsule)
                .accessibilityHint("把当前颜色用到全 App 的图标和选中态上")
            }

            CardLine(showsDivider: false) {
                Button {
                    Haptics.soft()
                    accent.clearCustom()
                    accentNote = "已经改回品牌绿。"
                } label: {
                    Text("恢复品牌绿")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.primary.opacity(0.06), in: Capsule(style: .continuous))
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.pressScale)
                .disabled(accent.custom == nil)
                .opacity(accent.custom == nil ? 0.45 : 1)
                .accessibilityLabel("恢复品牌绿")
            }

            if let accentNote {
                CardLine(showsDivider: false) {
                    Text(accentNote)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var currentAccentText: String {
        let hexes = accent.hexes
        return String(format: "#%06X / #%06X", hexes.light, hexes.dark)
    }

    private func setAccent() {
        let pair = AccentMaker.pair(from: color)
        accent.setCustom(light: pair.light, dark: pair.dark)
        accentNote = "已设为强调色（浅色 \(String(format: "#%06X", pair.light))、深色 \(String(format: "#%06X", pair.dark))）。"
        Haptics.success()
    }

    // MARK: 动作

    private func applyHex() {
        let parsed = RGBColor(hex: hexField)
        withAnimation(reduceMotion ? nil : Motion.fade) { apply(parsed) }
        Haptics.tap()
    }

    private func apply(_ value: RGBColor) {
        color = value
        hexField = value.hex6
    }

    private func copy(_ text: String) {
        UIPasteboard.general.string = text
        Haptics.success()
        withAnimation(reduceMotion ? nil : Motion.morph) { copied = text }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            if copied == text { withAnimation(Motion.fade) { copied = nil } }
        }
    }

    // MARK: 滑块绑定

    private func binding(_ path: WritableKeyPath<RGBColor, Double>) -> Binding<Double> {
        Binding(
            get: { color[keyPath: path] },
            set: { newValue in
                var next = color
                next[keyPath: path] = newValue
                apply(next)
            }
        )
    }

    /// HSL / HSV 滑块：读当前三个分量，改其中一个再换回 RGB
    private func hslBinding(_ key: KeyPath<(h: Double, s: Double, l: Double), Double>) -> Binding<Double> {
        Binding(
            get: { color.hsl[keyPath: key] },
            set: { newValue in
                var value = color.hsl
                switch key {
                case \.h: value.h = newValue * 360
                case \.s: value.s = newValue
                default: value.l = newValue
                }
                apply(RGBColor.from(h: value.h, s: value.s, l: value.l))
            }
        )
    }

    private func hsvBinding(_ key: KeyPath<(h: Double, s: Double, v: Double), Double>) -> Binding<Double> {
        Binding(
            get: { color.hsv[keyPath: key] },
            set: { newValue in
                var value = color.hsv
                switch key {
                case \.h: value.h = newValue * 360
                case \.s: value.s = newValue
                default: value.v = newValue
                }
                apply(RGBColor.fromHSV(h: value.h, s: value.s, v: value.v))
            }
        )
    }
}

// MARK: - 由选中色推出一对强调色

/// 浅色下压深、深色下提亮：同一个色相，两个明度。
/// 浅色取到 L ≤ 0.42（白底上字才够深），深色取 L ≥ 0.62（压深底才够亮）。
enum AccentMaker {
    static func pair(from color: RGBColor) -> (light: UInt32, dark: UInt32) {
        let hsl = color.hsl
        let light = RGBColor.from(h: hsl.h, s: max(0.35, hsl.s), l: min(0.42, max(0.22, hsl.l)))
        let dark = RGBColor.from(h: hsl.h, s: max(0.35, hsl.s * 0.92), l: max(0.62, min(0.82, hsl.l + 0.30)))
        return (hexValue(light), hexValue(dark))
    }

    static func hexValue(_ color: RGBColor) -> UInt32 {
        let value = color.rgb255
        return UInt32(value.r) << 16 | UInt32(value.g) << 8 | UInt32(value.b)
    }
}
