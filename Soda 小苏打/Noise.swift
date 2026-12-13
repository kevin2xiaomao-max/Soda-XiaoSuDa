import SwiftUI
import AVFoundation

// MARK: - 声音种类

/// 五种底噪 + 三档雨。全部在手机上算出来（不读音频文件、不联网），
/// 所以体积是零、想放多久放多久，也不会有循环接缝的那一声「咔」。
enum NoiseKind: String, CaseIterable, Identifiable {
    case white, pink, brown, wind, rainLight, rainHeavy, rainWindow

    var id: String { rawValue }

    var title: String {
        switch self {
        case .white: "白噪音"
        case .pink: "粉红噪音"
        case .brown: "棕色噪音"
        case .wind: "柔和风声"
        case .rainLight: "小雨"
        case .rainHeavy: "大雨"
        case .rainWindow: "雨打窗"
        }
    }

    var note: String {
        switch self {
        case .white: "全频段一样响，最「沙」"
        case .pink: "高频弱一点，像远处的瀑布"
        case .brown: "更低更闷，像雨棚外的雨"
        case .wind: "慢慢起伏的风，吹一阵停一阵"
        case .rainLight: "细密的沙沙声，不吵"
        case .rainHeavy: "成片的雨，带一点低沉的底"
        case .rainWindow: "雨点敲在玻璃上，一颗一颗"
        }
    }

    var icon: String {
        switch self {
        case .white: "waveform"
        case .pink: "waveform.path"
        case .brown: "waveform.path.ecg"
        case .wind: "wind"
        case .rainLight: "cloud.drizzle"
        case .rainHeavy: "cloud.rain"
        case .rainWindow: "drop"
        }
    }

    /// 三条独立的通道：底噪、风、雨，可以叠在一起各调音量
    var channel: NoiseChannel {
        switch self {
        case .white, .pink, .brown: .noise
        case .wind: .wind
        case .rainLight, .rainHeavy, .rainWindow: .rain
        }
    }
}

enum NoiseChannel: String, CaseIterable, Identifiable {
    case noise, wind, rain

    var id: String { rawValue }

    var title: String {
        switch self {
        case .noise: "底噪"
        case .wind: "风声"
        case .rain: "雨声"
        }
    }
}

// MARK: - 合成器

/// 一段震荡噪声。渲染块里跑，所以这里只有算术：没有分配、没有锁、不用系统随机数。
final class NoiseGenerator {
    private let kind: NoiseKind
    private var seed: UInt32 = 0x9E37_79B9

    // 滤波器状态
    private var pink0 = 0.0
    private var pink1 = 0.0
    private var pink2 = 0.0
    private var brown = 0.0
    private var lp = 0.0
    private var lp2 = 0.0
    /// 状态变量带通（雨打窗用）
    private var bandLow = 0.0
    private var band = 0.0
    // 风的口子
    private var lfo = 0.0
    // 雨点的余音
    private var dropEnv = 0.0
    private var dropPhase = 0.0
    private var dropInc = 0.0
    private var dropFreq = 0.0

    init(_ kind: NoiseKind) {
        self.kind = kind
        // 每路一个不同的种子，混在一起才不会「同一条噪声叠两遍」
        switch kind {
        case .white: seed = 0x1234_5678
        case .pink: seed = 0x2468_ACE0
        case .brown: seed = 0x0F1E_2D3C
        case .wind: seed = 0x5A5A_1234
        case .rainLight: seed = 0x7777_1111
        case .rainHeavy: seed = 0x3333_9999
        case .rainWindow: seed = 0xABCD_0001
        }
    }

    /// 快速白噪声：xorshift32，返回 -1…1
    private func white() -> Double {
        seed ^= seed << 13
        seed ^= seed >> 17
        seed ^= seed << 5
        return Double(seed) / Double(UInt32.max) * 2 - 1
    }

    func render(into out: UnsafeMutablePointer<Float>, count: Int, sampleRate: Double) {
        let dt = 1.0 / sampleRate

        for index in 0..<count {
            let w = white()
            var sample = 0.0

            switch kind {
            case .white:
                sample = w * 0.20

            case .pink:
                // Kellet 的三段滤波：能量按 1/f 落下去
                pink0 = 0.99765 * pink0 + w * 0.0990460
                pink1 = 0.96300 * pink1 + w * 0.2965164
                pink2 = 0.57000 * pink2 + w * 1.0526913
                sample = (pink0 + pink1 + pink2 + w * 0.1848) * 0.26

            case .brown:
                brown = (brown + 0.02 * w) / 1.02
                sample = brown * 2.6

            case .wind:
                brown = (brown + 0.02 * w) / 1.02
                // 两级一阶低通：只留下呼呼的那一层
                lp += (brown - lp) * 0.020
                lp2 += (lp - lp2) * 0.020
                lfo += dt * 0.075
                // 两个不同周期的慢摆动叠起来，像一阵一阵的
                let gust = 0.5 + 0.5 * sin(2 * .pi * lfo)
                let swell = 0.55 + 0.45 * sin(2 * .pi * lfo * 0.29 + 1.1)
                sample = lp2 * 7.0 * (0.28 + 0.72 * gust * swell)

            case .rainLight, .rainHeavy, .rainWindow:
                sample = rainSample(w, dt: dt)
            }

            out[index] = Float(max(-1, min(1, sample)))
        }
    }

    // MARK: 雨

    private func rainSample(_ w: Double, dt: Double) -> Double {
        // 一阶低通 → 减掉就是高通，拿到沙沙的高频
        let hissCoefficient: Double
        let hissLevel: Double
        let dropChance: Double
        let dropLevel: Double
        let dropDecay: Double

        switch kind {
        case .rainLight:
            hissCoefficient = 0.05
            hissLevel = 0.11
            dropChance = 0.00008
            dropLevel = 0.030
            dropDecay = 0.99950
        case .rainHeavy:
            hissCoefficient = 0.16
            hissLevel = 0.16
            dropChance = 0.00030
            dropLevel = 0.040
            dropDecay = 0.99930
        default: // 雨打窗
            hissCoefficient = 0.30
            hissLevel = 0.09
            dropChance = 0.00060
            dropLevel = 0.075
            dropDecay = 0.99900
        }

        lp += (w - lp) * hissCoefficient
        var sample = (w - lp) * hissLevel

        if kind == .rainHeavy {
            // 大雨底下那层闷响
            brown = (brown + 0.02 * w) / 1.02
            sample += brown * 0.9
        }

        if kind == .rainWindow {
            // 状态变量带通：玻璃上「嗡」的那一点驻留
            let freq = 2_200.0
            let f = 2 * sin(.pi * freq * dt)
            let damping = 0.55
            bandLow += f * band
            let high = w - bandLow - damping * band
            band += f * high
            sample += band * 0.55
        }

        // 雨点：概率触发一段很快消失的正弦，一颗一颗听得出来
        if dropEnv <= 0.0001, Double.random(in: 0...1) < dropChance {
            dropEnv = 1
            dropFreq = kind == .rainWindow ? Double.random(in: 1_100...2_800) : Double.random(in: 700...1_800)
            dropInc = 2 * .pi * dropFreq * dt
            dropPhase = 0
        }

        if dropEnv > 0.0001 {
            dropPhase += dropInc
            if dropPhase > 2 * .pi { dropPhase -= 2 * .pi }
            sample += sin(dropPhase) * dropEnv * dropLevel
            dropEnv *= dropDecay
        }

        return sample
    }
}

// MARK: - 播放（三条通道各自一个混音节点）

/// 全 App 只开一台引擎：底噪 / 风 / 雨 各一路 source，各接一个混音节点，
/// 音量走混音节点的 `outputVolume`（不碰渲染块里的状态，改音量不会爆音）。
final class NoiseEngine {
    static let shared = NoiseEngine()

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!

    private struct Voice {
        let source: AVAudioSourceNode
        let mixer: AVAudioMixerNode
    }

    private var voices: [NoiseChannel: Voice] = [:]
    private(set) var running = false

    /// 系统是否允许音频在后台继续（Info.plist 里的 UIBackgroundModes 有没有 audio）
    static var supportsBackground: Bool {
        (Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String])?.contains("audio") ?? false
    }

    func set(channel: NoiseChannel, kind: NoiseKind, volume: Double) {
        guard let voice = voices[channel] else {
            add(channel: channel, kind: kind, volume: volume)
            return
        }
        // 换种类就得换一路新的 source（渲染块里的滤波器状态和种子是绑死在种类上的）
        if let current = currentKinds[channel], current != kind {
            remove(channel: channel)
            add(channel: channel, kind: kind, volume: volume)
            return
        }
        voice.mixer.outputVolume = Float(max(0, min(1, volume)))
    }

    func remove(channel: NoiseChannel) {
        guard let voice = voices[channel] else { return }
        engine.disconnectNodeOutput(voice.source)
        engine.disconnectNodeOutput(voice.mixer)
        engine.detach(voice.source)
        engine.detach(voice.mixer)
        voices[channel] = nil
        currentKinds[channel] = nil
    }

    private var currentKinds: [NoiseChannel: NoiseKind] = [:]

    private func add(channel: NoiseChannel, kind: NoiseKind, volume: Double) {
        prepare()
        let generator = NoiseGenerator(kind)
        let sampleRate = format.sampleRate

        let source = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let frames = Int(frameCount)
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let first = buffers.first,
                  let base = first.mData?.assumingMemoryBound(to: Float.self) else { return noErr }

            generator.render(into: base, count: frames, sampleRate: sampleRate)

            for index in 1..<buffers.count {
                if let other = buffers[index].mData?.assumingMemoryBound(to: Float.self) {
                    other.update(from: base, count: frames)
                }
            }
            return noErr
        }

        let mixer = AVAudioMixerNode()
        engine.attach(source)
        engine.attach(mixer)
        engine.connect(source, to: mixer, format: format)
        engine.connect(mixer, to: engine.mainMixerNode, format: format)
        mixer.outputVolume = Float(max(0, min(1, volume)))

        voices[channel] = Voice(source: source, mixer: mixer)
        currentKinds[channel] = kind
        startEngineIfNeeded()
    }

    private func prepare() {
        let session = AVAudioSession.sharedInstance()
        // .playback：静音开关也照响，和别的 App 的声音分别管
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
    }

    private func startEngineIfNeeded() {
        guard !engine.isRunning else { return }
        engine.prepare()
        do {
            try engine.start()
            running = true
        } catch {
            running = false
        }
    }

    func stopAll() {
        for channel in voices.keys { remove(channel: channel) }
        engine.stop()
        running = false
    }
}

// MARK: - 界面状态（谁在响、多响、还有多久关）

@MainActor
@Observable
final class NoisePlayer {
    static let shared = NoisePlayer()

    private enum Key {
        static let color = "noise.color"
        static let windOn = "noise.windOn"
        static let rainKind = "noise.rainKind"
        static let noiseVolume = "noise.volume.noise"
        static let windVolume = "noise.volume.wind"
        static let rainVolume = "noise.volume.rain"
        static let minutes = "noise.timerMinutes"
    }

    private let defaults = UserDefaults.standard

    // 选了什么
    var color: NoiseKind = .white {
        didSet {
            defaults.set(color.rawValue, forKey: Key.color)
            apply(.noise)
        }
    }

    var windOn = true {
        didSet {
            defaults.set(windOn, forKey: Key.windOn)
            apply(.wind)
        }
    }

    var rain: NoiseKind = .rainLight {
        didSet {
            defaults.set(rain.rawValue, forKey: Key.rainKind)
            apply(.rain)
        }
    }

    // 各自的音量
    var noiseVolume: Double = 0.55 {
        didSet {
            defaults.set(noiseVolume, forKey: Key.noiseVolume)
            apply(.noise)
        }
    }

    var windVolume: Double = 0.35 {
        didSet {
            defaults.set(windVolume, forKey: Key.windVolume)
            apply(.wind)
        }
    }

    var rainVolume: Double = 0.45 {
        didSet {
            defaults.set(rainVolume, forKey: Key.rainVolume)
            apply(.rain)
        }
    }

    /// 定时关闭的分钟数；0 表示不关
    var timerMinutes: Int = 0 {
        didSet {
            defaults.set(timerMinutes, forKey: Key.minutes)
            if timerMinutes == 0 {
                endsAt = nil
            } else if playState == .playing {
                endsAt = .now.addingTimeInterval(TimeInterval(timerMinutes * 60))
            }
        }
    }

    private(set) var playState: PlayState = .stopped
    private(set) var endsAt: Date?

    enum PlayState { case stopped, playing }

    private var timerTask: Task<Void, Never>?

    init() {
        load()
    }

    var isPlaying: Bool { playState == .playing }

    /// 还有哪天关（只在播放且有定时时给）
    var remainingText: String? {
        guard isPlaying, let endsAt else { return nil }
        let seconds = max(0, Int(endsAt.timeIntervalSinceNow.rounded()))
        if seconds == 0 { return "这就停" }
        let minutes = seconds / 60
        let rest = seconds % 60
        if minutes >= 60 {
            return "还有 \(minutes / 60) 小时 \(minutes % 60) 分关"
        }
        return "还有 \(minutes) 分 \(rest) 秒关"
    }

    // MARK: 开始 / 停止

    func toggle() {
        isPlaying ? stop() : start()
    }

    func start() {
        guard playState != .playing else { return }
        playState = .playing
        for channel in NoiseChannel.allCases { apply(channel) }
        // 有定时就从现在开始算
        if timerMinutes > 0 {
            endsAt = .now.addingTimeInterval(TimeInterval(timerMinutes * 60))
        }
        startCountdown()
    }

    func stop() {
        playState = .stopped
        endsAt = nil
        timerTask?.cancel()
        timerTask = nil
        NoiseEngine.shared.stopAll()
    }

    // MARK: 通道

    /// 这一路现在该不该响、响多大声
    private func apply(_ channel: NoiseChannel) {
        guard playState == .playing else { return }

        switch channel {
        case .noise:
            NoiseEngine.shared.set(channel: .noise, kind: color, volume: noiseVolume)
        case .wind:
            if windOn {
                NoiseEngine.shared.set(channel: .wind, kind: .wind, volume: windVolume)
            } else {
                NoiseEngine.shared.remove(channel: .wind)
            }
        case .rain:
            NoiseEngine.shared.set(channel: .rain, kind: rain, volume: rainVolume)
        }
    }

    // MARK: 定时

    private func startCountdown() {
        timerTask?.cancel()
        guard timerMinutes > 0 else { return }
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                guard let endsAt = self.endsAt else { return }
                if Date.now >= endsAt {
                    self.stop()
                    return
                }
            }
        }
    }

    // MARK: 存取

    private func load() {
        if let raw = defaults.string(forKey: Key.color), let value = NoiseKind(rawValue: raw),
           value.channel == .noise {
            color = value
        }
        if let raw = defaults.string(forKey: Key.rainKind), let value = NoiseKind(rawValue: raw),
           value.channel == .rain {
            rain = value
        }
        windOn = defaults.object(forKey: Key.windOn) as? Bool ?? true

        if defaults.object(forKey: Key.noiseVolume) != nil {
            noiseVolume = defaults.double(forKey: Key.noiseVolume)
        }
        if defaults.object(forKey: Key.windVolume) != nil {
            windVolume = defaults.double(forKey: Key.windVolume)
        }
        if defaults.object(forKey: Key.rainVolume) != nil {
            rainVolume = defaults.double(forKey: Key.rainVolume)
        }
        timerMinutes = defaults.integer(forKey: Key.minutes)
    }
}

// MARK: - 工具页

struct NoiseTool: View {
    let onBack: () -> Void

    @State private var player = NoisePlayer.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let timerChoices: [Int] = [0, 15, 30, 60, 90]

    var body: some View {
        ToolPage(title: "白噪音", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    playCard
                    colorCard
                    windCard
                    rainCard
                    timerCard

                    Text(footNote)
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

    private var footNote: String {
        let background = NoiseEngine.supportsBackground
            ? "切到别的 App 或者锁屏，声音会接着放。"
            : "锁屏或切走以后，系统会把 App 挂起、声音停下（这个包没开后台音频），回来点一下接着放。"
        return "这些声音都是手机上算出来的：不读音频文件、不联网、不占存储，也就没有循环接头那一声咔。底噪、风声、雨声是三路，可以叠在一起各调各的音量。播放时按「放媒体」的方式占声音通道，所以手机拨到静音也照响；戴耳机注意音量。\(background)"
    }

    // MARK: 播放

    private var playCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: player.isPlaying ? "speaker.wave.3.fill" : "speaker.slash")
                    .font(.system(size: 20))
                    .foregroundStyle(player.isPlaying ? Brand.color : Ink.tertiary)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(player.isPlaying ? "正在放着" : "没在放")
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)
            }

            Button {
                Haptics.tap()
                withAnimation(reduceMotion ? nil : Motion.morph) { player.toggle() }
            } label: {
                Label(player.isPlaying ? "停下" : "开始放", systemImage: player.isPlaying ? "stop.fill" : "play.fill")
            }
            .buttonStyle(.solidCapsule)

            if let remaining = player.remainingText {
                Text(remaining)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Ink.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
        .accessibilityElement(children: .contain)
    }

    private var summary: String {
        var parts: [String] = [player.color.title]
        if player.windOn { parts.append("风声") }
        parts.append(player.rain.title)
        return parts.joined(separator: " + ")
    }

    // MARK: 底噪

    private var colorCard: some View {
        BentoPanel(title: "底噪", note: player.color.title) {
            let list: [NoiseKind] = [.white, .pink, .brown]
            ForEach(Array(list.enumerated()), id: \.element.id) { index, kind in
                CardLine(showsDivider: index < list.count - 1) {
                    pickRow(kind, selected: player.color == kind) {
                        player.color = kind
                        if !player.isPlaying { player.start() }
                    }
                }
            }

            CardLine(showsDivider: false) {
                volumeSlider(value: $player.noiseVolume, label: "底噪音量")
            }
        }
    }

    // MARK: 风

    private var windCard: some View {
        BentoPanel(title: "风声", note: player.windOn ? "开着" : "关着") {
            CardLine {
                Toggle(isOn: $player.windOn) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("柔和风声")
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Text("慢慢起伏的一阵一阵，可以和雨叠在一起")
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            CardLine(showsDivider: false) {
                volumeSlider(value: $player.windVolume, label: "风声音量")
                    .opacity(player.windOn ? 1 : 0.45)
                    .disabled(!player.windOn)
            }
        }
    }

    // MARK: 雨

    private var rainCard: some View {
        BentoPanel(title: "雨声", note: player.rain.title) {
            let list: [NoiseKind] = [.rainLight, .rainHeavy, .rainWindow]
            ForEach(Array(list.enumerated()), id: \.element.id) { index, kind in
                CardLine(showsDivider: index < list.count - 1) {
                    pickRow(kind, selected: player.rain == kind) {
                        player.rain = kind
                        if !player.isPlaying { player.start() }
                    }
                }
            }

            CardLine(showsDivider: false) {
                volumeSlider(value: $player.rainVolume, label: "雨声音量")
            }
        }
    }

    // MARK: 定时

    private var timerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("定时关闭")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Ink.secondary)

            HStack(spacing: 8) {
                ForEach(timerChoices, id: \.self) { minutes in
                    let selected = player.timerMinutes == minutes
                    Button {
                        Haptics.tap()
                        player.timerMinutes = minutes
                    } label: {
                        Text(minutes == 0 ? "不关" : "\(minutes) 分")
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(selected ? Color.primary : Ink.secondary)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(
                                selected ? Color.primary.opacity(0.10) : Color.primary.opacity(0.04),
                                in: Capsule(style: .continuous)
                            )
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        selected ? Color.primary.opacity(0.24) : Color.primary.opacity(0.10),
                                        lineWidth: 0.75
                                    )
                            }
                            .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel(minutes == 0 ? "不自动关闭" : "\(minutes) 分钟后关闭")
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light)
    }

    // MARK: 小件

    private func pickRow(_ kind: NoiseKind, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            withAnimation(reduceMotion ? nil : Motion.morph) { action() }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: kind.icon)
                    .font(.system(size: 16))
                    .foregroundStyle(selected ? Brand.color : Ink.tertiary)
                    .frame(width: 24)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.title)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                    Text(kind.note)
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
        .accessibilityLabel("\(kind.title)，\(kind.note)")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func volumeSlider(value: Binding<Double>, label: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill")
                .font(.caption)
                .foregroundStyle(Ink.tertiary)
                .accessibilityHidden(true)

            Slider(value: value, in: 0...1) {
                Text(label)
            }
            .tint(Brand.color)
            .accessibilityLabel(label)
            .accessibilityValue("\(Int(value.wrappedValue * 100))%")

            Image(systemName: "speaker.wave.3.fill")
                .font(.caption)
                .foregroundStyle(Ink.tertiary)
                .accessibilityHidden(true)
        }
    }
}
