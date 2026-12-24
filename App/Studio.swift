import SwiftUI
import UIKit
import PhotosUI
import ImageIO
import Observation

enum StudioMath {
    static func scale(_ size: CGSize, _ image: CGSize, _ zoom: Double) -> CGFloat {
        max(size.width / max(1, image.width), size.height / max(1, image.height)) * CGFloat(zoom)
    }
    static func position(_ initial: CGFloat, _ delta: CGFloat, _ available: CGFloat) -> Double {
        available > 1 ? Double(min(1, max(-1, initial + delta * 2 / available))) : 0
    }
    static func minimumVeil(luminance: Double, brightness: Double, dark: Bool, increased: Bool) -> Double {
        let light = min(1.0, max(0.0, luminance + brightness))
        return increased ? 0.8 : (dark ? 0.30 + light * 0.44 : 0.12 + (1 - light) * 0.54)
    }
}

enum StudioZone: String, CaseIterable {
    case cards, sidebar, dock, plus, input
    var title: String {
        switch self {
        case .cards: "内容卡片"
        case .sidebar: "侧边栏"
        case .dock: "底部导航栏"
        case .plus: "独立加号"
        case .input: "AI 输入栏"
        }
    }
    var key: String { "soda.studio.v1." + rawValue }
    var initial: String { self == .cards || self == .sidebar ? ThemeMaterial.frosted.rawValue : "inherit" }
}

struct StudioChoice: View {
    let zone: StudioZone
    @AppStorage private var choice: String
    init(_ zone: StudioZone) {
        self.zone = zone
        _choice = AppStorage(wrappedValue: zone.initial, zone.key)
    }
    var body: some View {
        Picker(zone.title, selection: $choice) {
            Text("跟随全局").tag("inherit")
            ForEach(ThemeMaterial.allCases) { Text($0.title).tag($0.rawValue) }
        }.pickerStyle(.menu)
    }
}

private struct StudioBase: EnvironmentKey { static let defaultValue = ThemeMaterial.liquid }
private struct StudioLock: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var studioBase: ThemeMaterial {
        get { self[StudioBase.self] }
        set { self[StudioBase.self] = newValue }
    }
    var studioLocked: Bool {
        get { self[StudioLock.self] }
        set { self[StudioLock.self] = newValue }
    }
}

private struct ZoneModifier: ViewModifier {
    @Environment(\.studioBase) private var global
    @Environment(\.studioLocked) private var locked
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @AppStorage private var raw: String
    init(_ zone: StudioZone) {
        _raw = AppStorage(wrappedValue: zone.initial, zone.key)
    }
    func body(content: Content) -> some View {
        let mode: ThemeMaterial = locked || opaque ? .solid : (ThemeMaterial(rawValue: raw) ?? global)
        content.environment(\.themeMaterial, mode).environment(\.paperGlass, mode == .liquid)
    }
}
extension View {
    func studioZone(_ zone: StudioZone) -> some View { modifier(ZoneModifier(zone)) }
}

// Separate local files. Do not put photos or their source URLs in defaults, App Groups or ledger exports.
struct StudioPhoto: Codable, Sendable {
    let bytes: Data
    var luminance: Double = 0.5
    var zoom = 1.0
    var x = 0.0
    var y = 0.0
    var blur = 0.0
    var brightness = 0.0
    var veil = 0.28

    static func make(_ data: Data) throws -> StudioPhoto {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw CocoaError(.fileReadCorruptFile) }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2048,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.87)
        else { throw CocoaError(.fileReadCorruptFile) }
        var gray = [UInt8](repeating: 0, count: 64)
        gray.withUnsafeMutableBytes { buffer in
            if let context = CGContext(data: buffer.baseAddress, width: 8, height: 8,
                                       bitsPerComponent: 8, bytesPerRow: 8,
                                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) {
                context.interpolationQuality = .medium
                context.draw(image, in: CGRect(x: 0, y: 0, width: 8, height: 8))
            }
        }
        let mean = gray.reduce(0.0) { $0 + Double($1) } / (64.0 * 255.0)
        return StudioPhoto(bytes: jpeg, luminance: mean)
    }

    static func file(_ dark: Bool) throws -> URL {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        var folder = root.appendingPathComponent("SodaStudio-v1", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try folder.setResourceValues(flags)
        return folder.appendingPathComponent(dark ? "night.json" : "day.json")
    }

    static func read(_ dark: Bool) throws -> StudioPhoto? {
        let url = try file(dark)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let value = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard (0...1).contains(value.luminance), (1...4).contains(value.zoom), abs(value.x) <= 1, abs(value.y) <= 1,
              (0...24).contains(value.blur), abs(value.brightness) <= 0.3, (0...1).contains(value.veil)
        else { throw CocoaError(.fileReadCorruptFile) }
        return value
    }

    static func write(_ value: StudioPhoto?, dark: Bool) throws {
        let url = try file(dark)
        if let value {
            try JSONEncoder().encode(value).write(to: url, options: [.atomic, .completeFileProtection])
        } else if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}

@MainActor @Observable final class StudioAlbum {
    static let shared = StudioAlbum()
    struct Frame {
        let photo: StudioPhoto
        let image: UIImage
        init?(_ photo: StudioPhoto?) throws {
            guard let photo else { return nil }
            guard let image = UIImage(data: photo.bytes) else { throw CocoaError(.fileReadCorruptFile) }
            self.photo = photo
            self.image = image
        }
    }
    private(set) var cache: [Bool: Frame] = [:]
    private(set) var failed = Set<Bool>()
    private var loaded = Set<Bool>()
    private var generations: [Bool: Int] = [:]

    func load(_ dark: Bool) async {
        guard !loaded.contains(dark) else { return }
        let stamp = generations[dark, default: 0]
        let result = await Task.detached(priority: .utility) { try StudioPhoto.read(dark) }.result
        guard stamp == generations[dark, default: 0], !loaded.contains(dark) else { return }
        do {
            cache[dark] = try Frame(result.get())
            loaded.insert(dark)
            failed.remove(dark)
        } catch { failed.insert(dark) }
    }
    func save(_ value: StudioPhoto?, dark: Bool) async throws {
        let next = try Frame(value)
        generations[dark, default: 0] += 1
        try await Task.detached(priority: .utility) { try StudioPhoto.write(value, dark: dark) }.value
        generations[dark, default: 0] += 1
        cache[dark] = next
        loaded.insert(dark)
        failed.remove(dark)
    }
}

private struct PhotoPlane: View {
    let photo: StudioPhoto
    let image: UIImage
    let dark: Bool
    var preview = false
    @Environment(\.studioLocked) private var locked
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let scale = StudioMath.scale(size, image.size, photo.zoom)
            let w = image.size.width * scale
            let h = image.size.height * scale
            let radius = locked ? 0 : photo.blur * (preview ? min(1, size.width / 390) : 1)
            let minimum = StudioMath.minimumVeil(luminance: photo.luminance, brightness: photo.brightness,
                                                 dark: dark, increased: contrast == .increased)
            Image(uiImage: image).resizable()
                .frame(width: w, height: h)
                .offset(x: (w - size.width) * photo.x / 2, y: (h - size.height) * photo.y / 2)
                .frame(width: size.width, height: size.height)
                .clipped()
                .brightness(photo.brightness)
                .blur(radius: radius)
                .overlay((dark ? Color.black : Color.white).opacity(max(minimum, photo.veil)))
        }.clipped().accessibilityHidden(true)
    }
}

struct StudioBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.scenePhase) private var phase
    var body: some View {
        let dark = scheme == .dark
        ZStack {
            PageBackgroundFill()
            if !opaque, let frame = StudioAlbum.shared.cache[dark] {
                PhotoPlane(photo: frame.photo, image: frame.image, dark: dark)
            }
        }
        .task(id: dark) { await StudioAlbum.shared.load(dark) }
        .onChange(of: phase) { _, next in
            if next == .active { Task { await StudioAlbum.shared.load(dark) } }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct StudioEditor: View {
    let dark: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @State private var item: PhotosPickerItem?
    @State private var draft: StudioPhoto?
    @State private var image: UIImage?
    @State private var busy = true
    @State private var message: String?
    @State private var confirmReset = false
    @State private var dragOrigin: CGPoint?
    @State private var initialZoom: Double?
    @State private var dirty = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    preview
                    PhotosPicker(selection: $item, matching: .images) {
                        Label(image == nil ? "从相册添加" : "更换照片", systemImage: "photo")
                            .padding(.horizontal, 16).frame(minHeight: 44)
                    }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                    if draft != nil {
                        Text("拖动调整裁剪位置，双指缩放。系统根据照片明暗保留最低遮罩。仅在本机使用。")
                            .font(.footnote).foregroundStyle(.secondary)
                        adjustment("缩放", \.zoom, 1...4)
                        adjustment("模糊", \.blur, 0...24)
                        adjustment("亮度", \.brightness, -0.3...0.3)
                        adjustment("遮罩", \.veil, 0...1)
                        Button("重置调整") {
                            if let photo = draft { draft = StudioPhoto(bytes: photo.bytes, luminance: photo.luminance); dirty = true }
                        }
                    }
                    if opaque { Text("已开启降低透明度，应用内将使用实色背景。").font(.footnote) }
                    if draft != nil || StudioAlbum.shared.failed.contains(dark) {
                        Button("恢复默认背景", role: .destructive) { confirmReset = true }
                    }
                }.padding(20).disabled(busy)
            }
            .overlay { if busy { ProgressView() } }
            .navigationTitle(dark ? "深色壁纸" : "浅色壁纸")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save(draft) }.disabled(busy || !dirty || draft == nil)
                }
            }
        }
        .interactiveDismissDisabled(busy || dirty)
        .task {
            await StudioAlbum.shared.load(dark)
            let current = StudioAlbum.shared.cache[dark]
            draft = current?.photo
            image = current?.image
            if StudioAlbum.shared.failed.contains(dark) { message = "壁纸暂时无法读取，可稍后重试或更换照片。" }
            busy = false
        }
        .onChange(of: item) { _, selected in
            guard let selected else { return }
            busy = true
            Task {
                defer { busy = false; item = nil }
                do {
                    guard let raw = try await selected.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadCorruptFile) }
                    let photo = try await Task.detached(priority: .userInitiated) { try StudioPhoto.make(raw) }.value
                    guard let decoded = UIImage(data: photo.bytes) else { throw CocoaError(.fileReadCorruptFile) }
                    image = decoded
                    draft = photo
                    dirty = true
                } catch { message = "照片读取失败，请换一张照片再试。原壁纸仍保留。" }
            }
        }
        .confirmationDialog("移除当前模式的壁纸？", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("恢复默认背景", role: .destructive) { save(nil) }
        }
        .alert("壁纸", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("好") { message = nil }
        } message: { Text(message ?? "") }
    }

    private func save(_ value: StudioPhoto?) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await StudioAlbum.shared.save(value, dark: dark)
                dismiss()
            } catch { message = "未能保存，请检查设备可用空间后重试。" }
        }
    }

    private func adjustment(_ title: String, _ key: WritableKeyPath<StudioPhoto, Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Slider(value: Binding(get: { draft?[keyPath: key] ?? range.lowerBound }, set: {
                draft?[keyPath: key] = $0
                dirty = true
            }), in: range).accessibilityLabel(title)
        }
    }

    private var preview: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                ThemePalette.of(dark ? .dark : .light).background
                if let image, let draft { PhotoPlane(photo: draft, image: image, dark: dark, preview: true) }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Soda").font(.title.bold())
                    VStack(alignment: .leading, spacing: 6) {
                        Text("今日实收").font(.caption)
                        Text("¥ ••••").font(.title2.bold())
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard()
                    Spacer()
                    Image(systemName: "plus").padding(14)
                        .foregroundStyle(dark ? Color.black : Color.white)
                        .paperFloat(Circle(), solid: dark ? .white : .black, tint: dark ? .white : .black)
                        .studioZone(.plus)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }.padding(16).allowsHitTesting(false)
            }
            .environment(\.colorScheme, dark ? .dark : .light)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .contentShape(Rectangle())
            .gesture(DragGesture().onChanged { value in
                guard let image, let current = draft else { return }
                let size = proxy.size
                let scale = StudioMath.scale(size, image.size, current.zoom)
                let start = dragOrigin ?? CGPoint(x: current.x, y: current.y)
                dragOrigin = start
                draft?.x = StudioMath.position(start.x, value.translation.width, image.size.width * scale - size.width)
                draft?.y = StudioMath.position(start.y, value.translation.height, image.size.height * scale - size.height)
                dirty = true
            }.onEnded { _ in dragOrigin = nil })
            .simultaneousGesture(MagnificationGesture().onChanged { amount in
                guard let current = draft else { return }
                let start = initialZoom ?? current.zoom
                initialZoom = start
                draft?.zoom = min(4, max(1, start * Double(amount)))
                dirty = true
            }.onEnded { _ in initialZoom = nil })
        }.aspectRatio(0.48, contentMode: .fit).frame(maxHeight: 370)
    }
}
