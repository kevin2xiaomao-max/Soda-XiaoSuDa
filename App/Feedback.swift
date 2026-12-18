import SwiftUI
import AVFoundation

// MARK: - 四个时机

/// 会出声、会震的四个时机。名字取得死一点：一个时机就是一件事，
/// 加新时机要自己想清楚「这一声配哪一下震」。
enum FeedbackCue: String, CaseIterable, Identifiable {
    /// 开屏：轻响一声、轻震一下
    case launch
    /// 记账成功（新记一笔、改完一笔、助手/对账落账）
    case saved
    /// 把待办勾上
    case checked
    /// 删除（账目、待办、备忘、配送单）
    case deleted

    var id: String { rawValue }

    var title: String {
        switch self {
        case .launch: "开屏"
        case .saved: "记账成功"
        case .checked: "勾掉待办"
        case .deleted: "删除"
        }
    }

    var note: String {
        switch self {
        case .launch: "开 App 时轻轻一声，配一下轻震"
        case .saved: "写进账本的那一刻"
        case .checked: "勾上待办的圆圈"
        case .deleted: "删掉一条的时候"
        }
    }

    var icon: String {
        switch self {
        case .launch: "sparkles"
        case .saved: "checkmark.seal"
        case .checked: "checkmark.circle"
        case .deleted: "trash"
        }
    }

    /// 这一刻的音色：几段短音（频率、起始秒、时长、增益、泛音量）
    fileprivate var tones: [FeedbackTone] {
        switch self {
        case .launch:
            return [
                FeedbackTone(freq: 784.0, start: 0, duration: 0.20, gain: 0.16, harmonic: 0.22),
                FeedbackTone(freq: 1046.5, start: 0.085, duration: 0.26, gain: 0.13, harmonic: 0.18)
            ]
        case .saved:
            return [
                FeedbackTone(freq: 659.3, start: 0, duration: 0.15, gain: 0.15, harmonic: 0.25),
                FeedbackTone(freq: 987.8, start: 0.070, duration: 0.22, gain: 0.13, harmonic: 0.20)
            ]
        case .checked:
            return [
                FeedbackTone(freq: 1318.5, start: 0, duration: 0.085, gain: 0.13, harmonic: 0.10)
            ]
        case .deleted:
            return [
                FeedbackTone(freq: 392.0, start: 0, duration: 0.11, gain: 0.13, harmonic: 0.16),
                FeedbackTone(freq: 311.1, start: 0.075, duration: 0.14, gain: 0.11, harmonic: 0.12)
            ]
        }
    }

    fileprivate var impact: UIImpactFeedbackGenerator.FeedbackStyle {
        switch self {
        case .launch: .light
        case .saved: .medium
        case .checked: .light
        case .deleted: .soft
        }
    }

    /// 记账、勾待办用「成功」这一档通知震动，比撞击更有「办成了」的感觉
    fileprivate var notification: UINotificationFeedbackGenerator.FeedbackType? {
        switch self {
        case .saved: .success
        case .launch, .checked, .deleted: nil
        }
    }

    fileprivate var soundKey: String { "feedback.cue.\(rawValue)" }
}

// MARK: - 开关（和设置页共用同一批键）

enum Feedback {
    /// 总开关：声音
    static let soundKey = "feedback.sound"
    /// 总开关：震动
    static let hapticKey = "feedback.haptic"

    private static let defaults = UserDefaults.standard

    /// 没关过就是开着
    static var soundOn: Bool {
        get { defaults.object(forKey: soundKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: soundKey) }
    }

    static var hapticOn: Bool {
        get { defaults.object(forKey: hapticKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: hapticKey) }
    }

    static func isOn(_ cue: FeedbackCue) -> Bool {
        defaults.object(forKey: cue.soundKey) as? Bool ?? true
    }

    static func set(_ cue: FeedbackCue, on: Bool) {
        defaults.set(on, forKey: cue.soundKey)
    }

    // MARK: 出声 + 震动

    /// 四个时机统一走这里：先看这个时机开没开，再看声音/震动两个总开关。
    /// 手机拨到静音时系统不放声音（音频会话是 .ambient），震动照旧。
    static func play(_ cue: FeedbackCue) {
        guard isOn(cue) else { return }
        if hapticOn { vibrate(cue) }
        if soundOn { Chime.play(cue) }
    }

    private static func vibrate(_ cue: FeedbackCue) {
        let work = {
            if let type = cue.notification {
                let generator = UINotificationFeedbackGenerator()
                generator.prepare()
                generator.notificationOccurred(type)
            } else {
                let generator = UIImpactFeedbackGenerator(style: cue.impact)
                generator.prepare()
                generator.impactOccurred()
            }
        }

        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }
}

// MARK: - 合成一小段声音（不带音频文件，免得为一个「嗒」装一个 wav）

/// 一段衰减的正弦音：起点、时长、增益、泛音量
fileprivate struct FeedbackTone {
    let freq: Double
    let start: Double
    let duration: Double
    let gain: Double
    let harmonic: Double
}

/// 把几段短音算成 16 位单声道 WAV，落到临时目录，再用 AVAudioPlayer 播。
///
/// 为什么不用系统提示音（AudioServicesPlaySystemSound）：那一套的静音表现随系统版本变，
/// 而这个 App 明确要「静音不响、只震」。.ambient 音频会话由系统按铃声开关处理，最稳。
private enum Chime {
    private static let sampleRate = 44_100.0
    /// 合成 WAV、激活音频会话都在这条串行队列上做：
    /// 开屏那一声不必赶在主线程上，冷启动时音频那一侧的准备更不许占着主线程。
    private static let prep = DispatchQueue(label: "feedback.chime.prep")
    /// 只在 `prep` 队列上读写
    private static var players: [FeedbackCue: AVAudioPlayer] = [:]
    private static var sessionReady = false

    static func play(_ cue: FeedbackCue) {
        prep.async {
            guard let player = player(for: cue) else { return }
            // 真正的 play() 还是得在主线程：音频会话的起播归主队列管
            DispatchQueue.main.async {
                if player.isPlaying {
                    player.currentTime = 0
                } else {
                    player.play()
                }
            }
        }
    }

    private static func player(for cue: FeedbackCue) -> AVAudioPlayer? {
        if let ready = players[cue] { return ready }

        prepareSession()
        guard let url = write(cue), let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player.prepareToPlay()
        players[cue] = player
        return player
    }

    /// .ambient：跟着铃声开关走（静音就不出声），并且不打断用户正在听的歌
    private static func prepareSession() {
        guard !sessionReady else { return }
        sessionReady = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    private static func write(_ cue: FeedbackCue) -> URL? {
        let tones = cue.tones
        let length = tones.map { $0.start + $0.duration }.max() ?? 0.2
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
                // 4ms 起音，之后指数衰减：听起来像木琴轻敲一下，不像电子「嘀」
                let attack = min(1.0, local / 0.004)
                let decay = exp(-local * 15.0)
                let envelope = attack * decay
                let phase = 2 * Double.pi * tone.freq * local
                value += (sin(phase) + tone.harmonic * sin(phase * 2)) * envelope * tone.gain
            }
            let clamped = max(-1.0, min(1.0, value))
            samples[frame] = Int16(clamped * 32_000)
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("feedback-\(cue.rawValue).wav")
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
        put16(1)                      // PCM
        put16(1)                      // 单声道
        put32(UInt32(sampleRate))
        put32(byteRate)
        put16(2)                      // 每帧字节
        put16(16)                     // 位深
        put("data")
        put32(dataBytes)
        for sample in samples {
            withUnsafeBytes(of: sample.littleEndian) { data.append(contentsOf: $0) }
        }
        return data
    }
}
