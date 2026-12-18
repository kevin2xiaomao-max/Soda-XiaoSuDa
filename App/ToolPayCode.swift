import SwiftUI
import PhotosUI

// MARK: - 收款码

enum PayCodeKind: String, Identifiable, Hashable {
    case wechat
    case alipay

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wechat: "微信收款码"
        case .alipay: "支付宝收款码"
        }
    }

    var short: String {
        switch self {
        case .wechat: "微信"
        case .alipay: "支付宝"
        }
    }

    var icon: String {
        switch self {
        case .wechat: "message.fill"
        case .alipay: "a.circle.fill"
        }
    }

    var fileName: String { "paycode-\(rawValue).jpg" }
}

/// 收款码存在 App 自己的文稿目录里（不打包、不上传、不进备份 JSON）：
/// 换掉一张就覆盖，删掉就是真的从本机删掉。
enum PayCodeStore {
    private static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PayCodes", isDirectory: true)
    }

    static func url(for kind: PayCodeKind) -> URL {
        folder.appendingPathComponent(kind.fileName)
    }

    static func image(for kind: PayCodeKind) -> UIImage? {
        UIImage(contentsOfFile: url(for: kind).path)
    }

    /// 存不进去就返回 false，界面上会直说哪一步败了，不会假装已保存
    @discardableResult
    static func save(_ data: Data, for kind: PayCodeKind) -> Bool {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: url(for: kind), options: .atomic)
            return UIImage(data: data) != nil
        } catch {
            return false
        }
    }

    static func remove(for kind: PayCodeKind) {
        do {
            try FileManager.default.removeItem(at: url(for: kind))
        } catch {
            // 文件本来就不在：没什么要删的
        }
    }
}

// MARK: - 工具页

struct PayCodeTool: View {
    let onBack: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var images: [PayCodeKind: UIImage] = [:]
    @State private var wechatItem: PhotosPickerItem?
    @State private var alipayItem: PhotosPickerItem?
    @State private var showImage: PayCodeKind?
    @State private var note: String?

    var body: some View {
        ToolPage(title: "收款码", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    ForEach([PayCodeKind.wechat, .alipay], id: \.id) { kind in
                        card(kind)
                    }

                    Text("从相册选一张收款码截图（微信「我 → 服务 → 收付款 → 收款码」里的那张），存进这台手机。点「全屏亮屏」把亮度调到最亮、屏幕不自动熄，客人扫完按右上角关掉，亮度会调回来。")
                        .formNote()
                        .padding(.horizontal, 4)

                    if let note {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(Warning.color)
                            .padding(.horizontal, 4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear(perform: reload)
        .onChange(of: wechatItem) { _, item in
            guard let item else { return }
            Task { await load(item, kind: .wechat) }
        }
        .onChange(of: alipayItem) { _, item in
            guard let item else { return }
            Task { await load(item, kind: .alipay) }
        }
        .fullScreenCover(item: $showImage) { kind in
            PayCodeFullScreen(kind: kind, image: images[kind])
        }
    }

    private func reload() {
        var loaded: [PayCodeKind: UIImage] = [:]
        for kind in [PayCodeKind.wechat, .alipay] {
            if let image = PayCodeStore.image(for: kind) { loaded[kind] = image }
        }
        images = loaded
    }

    private func card(_ kind: PayCodeKind) -> some View {
        let image = images[kind]

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: kind.icon)
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(Brand.color)
                    .accessibilityHidden(true)

                Text(kind.title)
                    .font(PaperType.headline)

                Spacer(minLength: 8)

                Text(image == nil ? "还没存" : "已存好")
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
            }

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 180)
                    .padding(10)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel("\(kind.short)收款码")

                Button {
                    Haptics.tap()
                    showImage = kind
                } label: {
                    Label("全屏亮屏", systemImage: "rectangle.expand.vertical")
                        .font(PaperType.headline)
                        .foregroundStyle(Color.primary)
                        .frame(minHeight: 48)
                        .frame(maxWidth: .infinity)
                        .glassCard(.light, radius: Radius.card)
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel("全屏亮屏显示\(kind.title)")
            } else {
                Text("还没有存\(kind.short)收款码。选一张图存进来，收钱时就能全屏亮给客人扫。")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 12) {
                picker(for: kind, hasImage: image != nil)

                if image != nil {
                    Button("删掉这张", role: .destructive) {
                        Haptics.soft()
                        PayCodeStore.remove(for: kind)
                        images[kind] = nil
                        note = "已删掉\(kind.short)收款码。"
                    }
                    .font(.subheadline)
                    .foregroundStyle(Warning.color)
                    .frame(minHeight: 44)
                }

                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light, radius: Radius.card)
    }

    @ViewBuilder
    private func picker(for kind: PayCodeKind, hasImage: Bool) -> some View {
        let label = HStack(spacing: 6) {
            Image(systemName: "photo")
            Text(hasImage ? "换一张" : "从相册选")
        }
        .font(.subheadline)
        .foregroundStyle(.primary)
        .frame(minHeight: 44)

        if kind == .wechat {
            PhotosPicker(selection: $wechatItem, matching: .images, photoLibrary: .shared()) {
                label
            }
            .accessibilityLabel("选一张\(kind.short)收款码图片")
        } else {
            PhotosPicker(selection: $alipayItem, matching: .images, photoLibrary: .shared()) {
                label
            }
            .accessibilityLabel("选一张\(kind.short)收款码图片")
        }
    }

    @MainActor
    private func load(_ item: PhotosPickerItem, kind: PayCodeKind) async {
        note = nil
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            note = "这张图读不出来，换一张试试。"
            Haptics.warning()
            return
        }
        guard PayCodeStore.save(data, for: kind) else {
            note = "存不进去：图可能坏了，或者手机空间满了。"
            Haptics.warning()
            return
        }
        images[kind] = PayCodeStore.image(for: kind)
        withAnimation(Motion.rows(reduceMotion)) { note = nil }
        Haptics.success()
    }
}

// MARK: - 全屏亮屏

/// 给客人扫的那一屏：纯白底、亮度拉满、屏幕不自动熄；关掉时把亮度原样还回去。
struct PayCodeFullScreen: View {
    let kind: PayCodeKind
    let image: UIImage?

    @Environment(\.dismiss) private var dismiss
    @State private var previousBrightness: CGFloat = UIScreen.main.brightness

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.white.ignoresSafeArea()

            VStack(spacing: 16) {
                Text(kind.title)
                    .font(PaperType.headline)
                    .foregroundStyle(.black)

                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(8)
                        .background(Color.white)
                        .accessibilityLabel("\(kind.short)收款码，全屏显示")
                } else {
                    Text("这张收款码没读出来，回去重新选一张。")
                        .font(.subheadline)
                        .foregroundStyle(.black)
                }

                Text("收完钱按右上角关掉")
                    .font(.footnote)
                    .foregroundStyle(.black.opacity(0.55))
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 44, height: 44)
                    .background(Color.black.opacity(0.08), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.pressScale)
            .padding(16)
            .accessibilityLabel("关闭收款码")
        }
        .onAppear {
            previousBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 1
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIScreen.main.brightness = previousBrightness
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .statusBarHidden()
    }
}
