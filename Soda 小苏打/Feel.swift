import SwiftUI
import AVFoundation

// MARK: - 点击音效

/// 点一下的声音：关 / 经典 / 清脆 / 柔和 / 纯净。
/// 都是本机合成的短音（不带音频文件），音量压得很轻：点到哪里响一下，不盖住别的。
enum ClickSound: String, CaseIterable, Identifiable {
    case off, classic, crisp, soft, pure

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: "关"
        case .classic: "经典"
        case .crisp: "清脆"
        case .soft: "柔和"
        case .pure: "纯净"
        }
    }

    var note: String {
        switch self {
        case .off: "点哪儿都不出声"
        case .classic: "木鱼似的一下，两段短音"
        case .crisp: "高一点、短一点，像敲玻璃"
        case .soft: "低而缓，几乎没有棱角"
        case .pure: "单一个音，最干净"
        }
    }

    var icon: String {
        switch self {
        case .off: "speaker.slash"
        case .classic: "bell"
        case .crisp: "sparkle"
        case .soft: "wind"
        case .pure: "circle.dotted"
        }
    }

    /// 频率、起始秒、时长、增益、泛音量
    fileprivate var tones: [ClickTone] {
        switch self {
        case .off:
            []
        case .classic:
            [
                ClickTone(freq: 880.0, start: 0, duration: 0.085, gain: 0.115, harmonic: 0.20),
                ClickTone(freq: 1320.0, start: 0.042, duration: 0.095, gain: 0.085, harmonic: 0.10)
            ]
        case .crisp:
            [
                ClickTone(freq: 1760.0, start: 0, duration: 0.050, gain: 0.095, harmonic: 0.04),
                ClickTone(freq: 2637.0, start: 0.018, duration: 0.045, gain: 0.055, harmonic: 0)
            ]
        case .soft:
            [
                ClickTone(freq: 523.3, start: 0, duration: 0.150, gain: 0.105, harmonic: 0.24)
            ]
        case .pure:
            [
                ClickTone(freq: 1046.5, start: 0, duration: 0.080, gain: 0.090, harmonic: 0)
            ]
        }
    }

    /// 连「关」也算一档：试听时什么都不放
    fileprivate var playsNothing: Bool { self == .off }
}

// MARK: - 点击触感

/// 点一下的震动：关 / 轻触 / 选择 / 柔和 / 标准 / 强烈。
/// 走系统自己的几种反馈马达，和「声音」各管各的。
enum ClickHaptic: String, CaseIterable, Identifiable {
    case off, light, select, soft, standard, strong

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: "关"
        case .light: "轻触"
        case .select: "选择"
        case .soft: "柔和"
        case .standard: "标准"
        case .strong: "强烈"
        }
    }

    var note: String {
        switch self {
        case .off: "点哪儿都不震"
        case .light: "最轻的一下，日常默认"
        case .select: "滚轮停住那种细震"
        case .soft: "闷闷的一下，像按到软的东西"
        case .standard: "中等力度，干脆"
        case .strong: "最重的一下，砸下去的感觉"
        }
    }

    var icon: String {
        switch self {
        case .off: "iphone.slash"
        case .light: "hand.tap"
        case .select: "dot.circle.and.hand.point.up.left.fill"
        case .soft: "hand.point.up.left"
        case .standard: "iphone.radiowaves.left.and.right"
        case .strong: "bolt.fill"
        }
    }

    /// 当场震一下（试听、以及全 App 的点击都走这里）
    func fire() {
        let work = {
            switch self {
            case .off:
                return
            case .select:
                let generator = UISelectionFeedbackGenerator()
                generator.prepare()
                generator.selectionChanged()
            case .light:
                Self.impact(.light)
            case .soft:
                Self.impact(.soft)
            case .standard:
                Self.impact(.medium)
            case .strong:
                Self.impact(.heavy)
            }
        }

        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }
}

// MARK: - 全局口径

/// 音效与触感存在 UserDefaults，全 App 共用这一处判断：
/// 点一下 = 选中的那一下震动 + 选中的那一声响（两个总开关关掉就不响/不震）。
enum Feel {
    static let soundKey = "feel.clickSound"
    static let hapticKey = "feel.clickHaptic"

    private static var defaults: UserDefaults { .standard }

    static var sound: ClickSound {
        get {
            guard let raw = defaults.string(forKey: soundKey),
                  let value = ClickSound(rawValue: raw) else { return .classic }
            return value
        }
        set { defaults.set(newValue.rawValue, forKey: soundKey) }
    }

    static var haptic: ClickHaptic {
        get {
            guard let raw = defaults.string(forKey: hapticKey),
                  let value = ClickHaptic(rawValue: raw) else { return .light }
            return value
        }
        set { defaults.set(newValue.rawValue, forKey: hapticKey) }
    }

    /// 全 App 的「点一下」：声音和震动各看自己的总开关和档位
    static func click() {
        if Feedback.hapticOn { haptic.fire() }
        if Feedback.soundOn { ClickChime.play(sound) }
    }

    /// 设置页里试听：不管总开关，选了就响给你听
    static func preview(_ sound: ClickSound) {
        ClickChime.play(sound)
    }
}

// MARK: - 合成一声

fileprivate struct ClickTone {
    let freq: Double
    let start: Double
    let duration: Double
    let gain: Double
    let harmonic: Double
}

/// 和开屏那声用的是同一手写法：几段衰减正弦算成 16 位单声道 WAV，
/// 落到临时目录，用 AVAudioPlayer 播。.ambient 会话跟着静音开关走，也不打断用户的歌。
private enum ClickChime {
    private static let sampleRate = 44_100.0
    /// 合成、激活会话走后台串行队列；只有起播回主队列。
    private static let prep = DispatchQueue(label: "feel.click.prep")
    /// 只在 `prep` 队列上读写
    private static var players: [ClickSound: AVAudioPlayer] = [:]
    private static var sessionReady = false

    static func play(_ sound: ClickSound) {
        guard !sound.playsNothing else { return }
        prep.async {
            guard let player = player(for: sound) else { return }
            DispatchQueue.main.async {
                if player.isPlaying {
                    player.currentTime = 0
                } else {
                    player.play()
                }
            }
        }
    }

    private static func player(for sound: ClickSound) -> AVAudioPlayer? {
        if let ready = players[sound] { return ready }
        prepareSession()
        guard let url = write(sound), let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player.prepareToPlay()
        players[sound] = player
        return player
    }

    private static func prepareSession() {
        guard !sessionReady else { return }
        sessionReady = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    private static func write(_ sound: ClickSound) -> URL? {
        let tones = sound.tones
        guard !tones.isEmpty else { return nil }

        let length = tones.map { $0.start + $0.duration }.max() ?? 0.12
        let tail = 0.03
        let frames = Int((length + tail) * sampleRate)
        guard frames > 0 else { return nil }

        var samples = [Int16](repeating: 0, count: frames)
        for frame in 0..<frames {
            let t = Double(frame) / sampleRate
            var value = 0.0
            for tone in tones {
                let local = t - tone.start
                guard local >= 0, local < tone.duration else { continue }
                let attack = min(1.0, local / 0.003)
                let decay = exp(-local * 22.0)
                let phase = 2 * Double.pi * tone.freq * local
                value += (sin(phase) + tone.harmonic * sin(phase * 2))
                    * attack * decay * tone.gain
            }
            let clamped = max(-1.0, min(1.0, value))
            samples[frame] = Int16(clamped * 32_000)
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("click-\(sound.rawValue).wav")
        do {
            try wav(samples: samples).write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    private static func wav(samples: [Int16]) -> Data {
        let byteRate = UInt32(sampleRate) * 2
        let dataBytes = UInt32(samples.count * 2)

        var data = Data()
        func put(_ text: String) { data.append(contentsOf: Array(text.utf8)) }
        func put32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func put16(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }

        put("RIFF")
        put32(36 + dataBytes)
        put("WAVE")
        put("fmt ")
        put32(16)
        put16(1)
        put16(1)
        put32(UInt32(sampleRate))
        put32(byteRate)
        put16(2)
        put16(16)
        put("data")
        put32(dataBytes)
        for sample in samples {
            withUnsafeBytes(of: sample.littleEndian) { data.append(contentsOf: $0) }
        }
        return data
    }
}

// MARK: - 设置内容

/// 音效与触感的选项本体：工具页和设置里的弹窗共用这一块。
struct FeelSettingsContent: View {
    @AppStorage(Feel.soundKey) private var soundRaw = ClickSound.classic.rawValue
    @AppStorage(Feel.hapticKey) private var hapticRaw = ClickHaptic.light.rawValue
    @AppStorage(Feedback.soundKey) private var soundOn = true
    @AppStorage(Feedback.hapticKey) private var hapticOn = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sound: ClickSound { ClickSound(rawValue: soundRaw) ?? .classic }
    private var haptic: ClickHaptic { ClickHaptic(rawValue: hapticRaw) ?? .light }

    var body: some View {
        VStack(alignment: .leading, spacing: Radius.gap) {
            masterCard
            soundCard
            hapticCard

            Text("这两项一改，全 App 立刻跟着变：底栏、侧边栏、页面里的按钮、勾待办、复制成功都会用你选的这一声和这一下。声音和震动各有自己的总开关；手机拨到侧边静音时只震不响。")
                .formNote()
                .padding(.horizontal, 4)
        }
    }

    // MARK: 总开关

    private var masterCard: some View {
        BentoPanel(title: "总开关", note: soundOn || hapticOn ? "至少开着一项" : "都关着") {
            CardLine {
                Toggle(isOn: $soundOn) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("声音")
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Text("关掉之后全 App 一点声音都不出")
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                    }
                }
                .onChange(of: soundOn) { _, on in
                    if on { Feel.preview(sound) }
                }
            }

            CardLine(showsDivider: false) {
                Toggle(isOn: $hapticOn) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("震动")
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Text("关掉之后点了不震，声音照旧")
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                    }
                }
                .onChange(of: hapticOn) { _, on in
                    if on { haptic.fire() }
                }
            }
        }
    }

    // MARK: 音效

    private var soundCard: some View {
        BentoPanel(title: "点击音效", note: sound.title) {
            let list = ClickSound.allCases
            ForEach(Array(list.enumerated()), id: \.element.id) { index, option in
                CardLine(showsDivider: index < list.count - 1) {
                    optionRow(
                        title: option.title,
                        note: option.note,
                        icon: option.icon,
                        selected: sound == option
                    ) {
                        Feel.haptic.fire()
                        soundRaw = option.rawValue
                        Feel.preview(option)
                    }
                }
            }
        }
    }

    // MARK: 触感

    private var hapticCard: some View {
        BentoPanel(title: "点击触感", note: haptic.title) {
            let list = ClickHaptic.allCases
            ForEach(Array(list.enumerated()), id: \.element.id) { index, option in
                CardLine(showsDivider: index < list.count - 1) {
                    optionRow(
                        title: option.title,
                        note: option.note,
                        icon: option.icon,
                        selected: haptic == option
                    ) {
                        hapticRaw = option.rawValue
                        option.fire()
                    }
                }
            }
        }
    }

    // MARK: 一行

    private func optionRow(
        title: String,
        note: String,
        icon: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundStyle(selected ? Brand.color : Ink.tertiary)
                    .frame(width: 24)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(.primary)

                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                if selected {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Brand.color)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title)，\(note)")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .animation(reduceMotion ? nil : Motion.morph, value: selected)
    }
}

// MARK: - 工具页 / 设置里的弹窗

struct FeelTool: View {
    let onBack: () -> Void

    var body: some View {
        ToolPage(title: "音效与触感", onBack: onBack) {
            ScrollView {
                FeelSettingsContent()
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
    }
}

struct FeelSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                FeelSettingsContent()
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
            }
            .background { WallpaperBackground().ignoresSafeArea() }
            .scrollEdgeEffectHidden(true, for: .top)
            .navigationTitle("音效与触感")
            .navigationBarTitleDisplayMode(.inline)
            .tint(.primary)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
