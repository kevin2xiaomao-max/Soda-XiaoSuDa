import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins

// MARK: - 生成二维码

/// 文本 / 链接 → 二维码图片。用系统的 CIQRCodeGenerator，不联网、不装库。
/// 输出统一是 900×900 的白底正方形，四周留 72pt 的静区：扫得出来，也好直接发出去。
enum QRCodeMaker {
    static let side: CGFloat = 900
    private static let margin: CGFloat = 72

    static func image(from text: String) -> UIImage? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(trimmed.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }

        let context = CIContext(options: nil)
        guard let cgImage = context.createCGImage(output, from: output.extent) else { return nil }

        let size = CGSize(width: side, height: side)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            // 一个模块一个像素地放大：插值一开边缘就糊，扫码枪会挑剔
            ctx.cgContext.interpolationQuality = .none
            let box = CGRect(
                x: margin,
                y: margin,
                width: side - margin * 2,
                height: side - margin * 2
            )
            UIImage(cgImage: cgImage).draw(in: box)
        }
    }

    /// 存一份到临时目录，给分享用
    static func file(text: String) -> URL? {
        guard let image = image(from: text), let data = image.pngData() else { return nil }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Soda.filePrefix)-二维码-\(Date.now.fileStamp).png")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

// MARK: - 工具页

struct QRCodeTool: View {
    let onBack: () -> Void

    @State private var text = "https://"
    @State private var image: UIImage?
    @State private var fileURL: URL?
    @State private var copied = false
    @FocusState private var focused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ToolPage(title: "二维码", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    inputCard

                    if let image {
                        codeCard(image)
                    } else {
                        emptyCard
                    }

                    hints

                    Text("二维码在手机本机算，不发到任何服务器。发出去用系统分享（存到照片、发微信都行）；扫不出来就把内容写短一点，或把图片放大再扫。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear(perform: refresh)
        .onChange(of: text) { _, _ in refresh() }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("内容")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Ink.tertiary)

                Spacer(minLength: 8)

                Text(trimmed.isEmpty ? "空" : "\(trimmed.count) 字")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Ink.tertiary)
            }

            TextField("链接或一段文字", text: $text, axis: .vertical)
                .lineLimit(2...5)
                .font(.body)
                .focused($focused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityLabel("二维码内容")

            HStack(spacing: 8) {
                chip("网址") { text = "https://" }
                chip("电话") { text = "tel:" }
                chip("清空") {
                    text = ""
                    focused = true
                }

                Spacer(minLength: 0)

                if !trimmed.isEmpty {
                    Button {
                        UIPasteboard.general.string = trimmed
                        Haptics.success()
                        copied = true
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(1.8))
                            copied = false
                        }
                    } label: {
                        Text(copied ? "已复制" : "复制文字")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.primary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .background(Color.primary.opacity(0.08), in: Capsule(style: .continuous))
                            .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75))
                            .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("复制二维码里的文字")
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
    }

    private func codeCard(_ image: UIImage) -> some View {
        VStack(spacing: 14) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 260)
                .padding(10)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityLabel("二维码，内容是 \(trimmed)")

            HStack(spacing: 10) {
                if let fileURL {
                    ShareLink(item: fileURL) {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.footnote.weight(.semibold))
                            Text("保存 / 分享")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(Color(uiColor: .systemBackground))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.primary, in: Capsule(style: .continuous))
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("保存或分享这张二维码")
                } else {
                    Text("正在准备图片…")
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .glassCard(.light)
        .animation(reduceMotion ? nil : Motion.morph, value: trimmed.isEmpty)
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "qrcode")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Ink.tertiary)
                .environment(\.locale, Locale(identifier: "en_US"))
                .accessibilityHidden(true)

            Text("敲一段字或一个链接，上面就有二维码")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .glassCard(.light)
    }

    private var hints: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("能拿来干什么")
                .font(.footnote.weight(.medium)
                )
                .foregroundStyle(Ink.secondary)

            ForEach([
                "收货地址、取货点贴一张，客户扫了自己填。",
                "微信号、支付宝收款说明、群邀请链接。",
                "店门口的菜单、Wi-Fi 名称和密码。"
            ], id: \.self) { line in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(Brand.color)
                        .frame(width: 5, height: 5)
                        .padding(.top, 6)
                        .accessibilityHidden(true)
                    Text(line)
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light)
    }

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(Color.primary.opacity(0.08), in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75))
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.pressScale)
    }

    /// 内容一变就重算一次（本机算，很快；空内容不出图）
    private func refresh() {
        guard !trimmed.isEmpty else {
            image = nil
            fileURL = nil
            return
        }
        image = QRCodeMaker.image(from: trimmed)
        fileURL = QRCodeMaker.file(text: trimmed)
    }
}
