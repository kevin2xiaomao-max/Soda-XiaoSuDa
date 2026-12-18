import SwiftUI
import Speech
import AVFoundation
import UIKit

// MARK: - 语音识别引擎
//
// 生命周期（第 33 轮定）：
// 1. 连点开始 / 停止：所有状态切换都走同一个 token + phase 守卫；「停止」会取消还在等权限的启动，
//    启动回来发现号变了就自己收干净，绝不会再翻成「在听」。tap 只装一次、只拆一次，
//    音频后端里再挡一层重复启动，避免 AVAudioEngine 重复 installTap 抛异常。
// 2. 切后台 / 来电打断：收到通知立刻放开麦克风和音频会话，转写文字原样留着。
// 3. 权限被拒：phase = .denied、needsSettings = true，界面给「去设置」。
// 4. 页面关闭：reset() 收干净引擎、tap、识别任务、音频会话和等待链。
//
// 为了能把这些逐条跑出来，引擎拆成「协议 + 真机实现」，自检（VoiceLifecycleTests.swift）
// 用假音频 / 假识别器驱动同一套状态机。

// MARK: - 音频后端

@MainActor
protocol SpeechAudioBackend: AnyObject {
    var isCapturing: Bool { get }
    func activateSession() throws
    func start(append: @escaping (AVAudioPCMBuffer) -> Void, level: @escaping (Double) -> Void) throws
    func stop()
}

enum SpeechAudioError: LocalizedError {
    case noInput
    case alreadyCapturing

    var errorDescription: String? {
        switch self {
        case .noInput: return "当前没有可用的麦克风输入"
        case .alreadyCapturing: return "麦克风已经在录了"
        }
    }
}

/// 真机：AVAudioEngine + 输入 tap + 音频会话
@MainActor
final class LiveSpeechAudio: SpeechAudioBackend {
    private let engine = AVAudioEngine()
    private var tapInstalled = false

    var isCapturing: Bool { engine.isRunning || tapInstalled }

    func activateSession() throws {
        let session = AVAudioSession.sharedInstance()
        // 录语音不需要 duck 别人，.record + .measurement 也不接受 duckOthers
        try session.setCategory(.record, mode: .measurement, options: [])
        try session.setActive(true, options: [])
    }

    func start(append: @escaping (AVAudioPCMBuffer) -> Void, level: @escaping (Double) -> Void) throws {
        // 已经在录：直接拒绝，重复 installTap 会抛 ObjC 异常（闪退）
        guard !tapInstalled else { throw SpeechAudioError.alreadyCapturing }

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        // 没有输入路由时 format 是 0 通道 / 0 采样率，装 tap 一样会崩
        guard format.channelCount > 0, format.sampleRate > 0 else { throw SpeechAudioError.noInput }

        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            append(buffer)
            level(SpeechLevel.decibels(SpeechLevel.rms(buffer)))
        }
        tapInstalled = true
        engine.prepare()

        do {
            try engine.start()
        } catch {
            stop()
            throw error
        }
    }

    func stop() {
        if engine.isRunning { engine.stop() }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        try? AVAudioSession.sharedInstance()
            .setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// 音量换算：和 AVAudioRecorder.averagePower 同一条 dBFS 曲线
enum SpeechLevel {
    static func decibels(_ rms: Double) -> Double {
        20 * log10(max(rms, 0.000_003))
    }

    static func rms(_ buffer: AVAudioPCMBuffer) -> Double {
        guard let data = buffer.floatChannelData?[0] else { return 0 }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return 0 }
        var sum: Float = 0
        for index in 0..<frames {
            let value = data[index]
            sum += value * value
        }
        return Double((sum / Float(frames)).squareRoot())
    }
}

// MARK: - 识别后端

/// 送音频的那一头：音频线程会调用 append，所以故意不加 @MainActor
protocol SpeechRecognitionRequesting: AnyObject {
    func append(_ buffer: AVAudioPCMBuffer)
    func endAudio()
}

@MainActor
protocol SpeechRecognitionTasking: AnyObject {
    func cancel()
}

@MainActor
protocol SpeechRecognizing: AnyObject {
    var isAvailable: Bool { get }
    var supportsOnDeviceRecognition: Bool { get }
    func makeRequest() -> SpeechRecognitionRequesting
    func task(
        with request: SpeechRecognitionRequesting,
        handler: @escaping @MainActor (String?, Bool, Error?) -> Void
    ) -> SpeechRecognitionTasking
}

final class LiveSpeechRequest: SpeechRecognitionRequesting {
    let request = SFSpeechAudioBufferRecognitionRequest()

    init(onDevice: Bool) {
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        if onDevice {
            request.requiresOnDeviceRecognition = true
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        request.append(buffer)
    }

    func endAudio() {
        request.endAudio()
    }
}

@MainActor
final class LiveSpeechTask: SpeechRecognitionTasking {
    private let task: SFSpeechRecognitionTask?

    init(_ task: SFSpeechRecognitionTask?) {
        self.task = task
    }

    func cancel() {
        task?.cancel()
    }
}

@MainActor
final class LiveSpeechRecognizer: SpeechRecognizing {
    private let recognizer: SFSpeechRecognizer?

    init() {
        recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
            ?? SFSpeechRecognizer()
    }

    var isAvailable: Bool { recognizer?.isAvailable ?? false }
    var supportsOnDeviceRecognition: Bool { recognizer?.supportsOnDeviceRecognition ?? false }

    func makeRequest() -> SpeechRecognitionRequesting {
        LiveSpeechRequest(onDevice: supportsOnDeviceRecognition)
    }

    func task(
        with request: SpeechRecognitionRequesting,
        handler: @escaping @MainActor (String?, Bool, Error?) -> Void
    ) -> SpeechRecognitionTasking {
        guard let recognizer, let live = request as? LiveSpeechRequest else {
            return LiveSpeechTask(nil)
        }
        let task = recognizer.recognitionTask(with: live.request) { result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            Task { @MainActor in
                handler(text, isFinal, error)
            }
        }
        return LiveSpeechTask(task)
    }
}

// MARK: - 权限

enum SpeechPermission {
    static func speech() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    static func mic() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }
}

// MARK: - 语音识别状态机

@MainActor
@Observable
final class SpeechDictation {

    enum Phase: Equatable {
        case idle
        case starting
        case listening
        case finishing
        case denied
        case failed(String)
    }

    /// 上一次是怎么停的：界面据此说清楚「被打断了 / 切后台停了」
    enum StopReason: String, Equatable {
        case user
        case background
        case interruption
        case recognizer
    }

    struct Dependencies {
        var speechAuthorization: () async -> SFSpeechRecognizerAuthorizationStatus
        var micAuthorization: () async -> Bool
        var makeRecognizer: @MainActor () -> (any SpeechRecognizing)?
        var makeAudio: @MainActor () -> any SpeechAudioBackend

        static var live: Dependencies {
            Dependencies(
                speechAuthorization: { await SpeechPermission.speech() },
                micAuthorization: { await SpeechPermission.mic() },
                makeRecognizer: { LiveSpeechRecognizer() },
                makeAudio: { LiveSpeechAudio() }
            )
        }
    }

    private(set) var phase: Phase = .idle
    private(set) var transcript = ""
    /// 实时音量（0…1）：录音药丸后面的声波条跟着它跳
    private(set) var level: Double = 0
    /// 上一次停下是因为什么（正常松手 / 切后台 / 来电打断 / 识别报错）
    private(set) var lastStop: StopReason?

    private let deps: Dependencies
    private let audio: any SpeechAudioBackend
    private var request: (any SpeechRecognitionRequesting)?
    private var task: (any SpeechRecognitionTasking)?
    private var beginTask: Task<Void, Never>?
    private var settleTask: Task<Void, Never>?
    /// 每次开始 / 重置都换号：旧的异步启动、旧的等待链看到号变了就自己退出
    private var token = UUID()
    private var lastLevelStamp = 0.0
    /// 观察者令牌：deinit 在 nonisolated 环境里读，所以标 unsafe
    nonisolated(unsafe) private var observers: [NSObjectProtocol] = []

    init(dependencies: Dependencies = .live) {
        deps = dependencies
        audio = dependencies.makeAudio()
        observeLifecycle()
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var isActive: Bool {
        switch phase {
        case .starting, .listening, .finishing: return true
        default: return false
        }
    }

    var isListening: Bool { phase == .listening }

    var statusText: String {
        switch phase {
        case .idle:
            switch lastStop {
            case .background:
                return "切到后台时已经自动停下，识别到的文字保留在上面。"
            case .interruption:
                return "被来电或别的 App 打断，录音已经停下，识别到的文字还在。"
            default:
                return "点一下麦克风开始说话，说完再点一下停止"
            }
        case .starting:
            return "正在准备麦克风…"
        case .listening:
            return "正在聆听，说完点一下停止"
        case .finishing:
            return "正在整理文字…"
        case .denied:
            return "没有麦克风或语音识别权限。可以在设置里开启，也可以直接手动输入。"
        case .failed(let message):
            return message
        }
    }

    var needsSettings: Bool {
        if case .denied = phase { return true }
        return false
    }

    // MARK: 控制

    func start() {
        // 播报和录音抢同一个音频会话：豆包 mp3（`.playback`）或系统语音还在读的时候
        // 开麦克风（`.record`），两边的 setActive / setCategory 会互相覆盖，
        // 之后谁 restore 谁都可能把对方的会话拆了。开口录音之前先把播报停了。
        VoiceReader.shared.stop()

        guard !isActive else { return }
        beginTask?.cancel()
        beginTask = nil
        settleTask?.cancel()
        settleTask = nil

        token = UUID()
        let current = token
        transcript = ""
        level = 0
        lastStop = nil
        phase = .starting

        beginTask = Task { [weak self] in
            await self?.begin(current)
        }
    }

    func stop() {
        switch phase {
        case .starting, .listening:
            let hadAudio = audio.isCapturing
            lastStop = .user
            phase = .finishing
            request?.endAudio()
            audio.stop()
            // 有音频就等识别把最后一句吐完；还在等权限的直接快速收尾
            settle(after: hadAudio ? 1400 : 200)
        case .finishing:
            // 连点停止：不再等，立刻收干净
            settleNow()
        case .idle, .denied, .failed:
            break
        }
    }

    /// 切后台 / 来电打断：立刻放开麦克风和音频会话，已识别的文字留着
    func suspend(reason: StopReason) {
        guard phase == .starting || phase == .listening else { return }
        lastStop = reason
        phase = .finishing
        request?.endAudio()
        audio.stop()
        settle(after: 320)
    }

    /// 页面关闭：所有异步、音频、识别任务、观察者之外的状态全部归零
    func reset() {
        token = UUID()
        beginTask?.cancel()
        beginTask = nil
        settleTask?.cancel()
        settleTask = nil
        task?.cancel()
        task = nil
        request = nil
        audio.stop()
        phase = .idle
        transcript = ""
        level = 0
        lastStop = nil
    }

    // MARK: 内部

    private func isStarting(_ current: UUID) -> Bool {
        token == current && phase == .starting
    }

    private func begin(_ current: UUID) async {
        let speechStatus = await deps.speechAuthorization()
        guard isStarting(current) else { return }
        guard speechStatus == .authorized else {
            phase = .denied
            return
        }

        let micAllowed = await deps.micAuthorization()
        guard isStarting(current) else { return }
        guard micAllowed else {
            phase = .denied
            return
        }

        guard let recognizer = deps.makeRecognizer(), recognizer.isAvailable else {
            phase = .failed("语音识别暂时不可用，请检查网络后重试。")
            return
        }

        do {
            try audio.activateSession()
        } catch {
            audio.stop()
            phase = .failed("无法打开麦克风：\(error.localizedDescription)")
            return
        }

        // 会话起来的空档里用户可能已经点了停止
        guard isStarting(current) else {
            audio.stop()
            return
        }

        let request = recognizer.makeRequest()
        self.request = request

        do {
            try audio.start(
                append: { buffer in
                    request.append(buffer)
                },
                level: { [weak self] dbfs in
                    // 声卡每秒四十多个回调：只把 dB 值丢回主线程
                    Task { @MainActor in
                        self?.pushLevel(dbfs)
                    }
                }
            )
        } catch {
            self.request = nil
            audio.stop()
            phase = .failed("麦克风没启起来（可能被别的 App 占着）。稍等一下点「重录」，或者关掉这页手动记一笔。")
            return
        }

        guard isStarting(current) else {
            // 启动途中已经点了停止 / 被系统打断：把刚起来的音频收干净，别再翻成「在听」
            settleNow()
            return
        }

        task = recognizer.task(with: request) { [weak self] text, isFinal, error in
            guard let self, self.token == current else { return }
            self.handle(text: text, isFinal: isFinal, error: error)
        }
        phase = .listening
    }

    private func handle(text: String?, isFinal: Bool, error: Error?) {
        if let text, !text.isEmpty {
            transcript = text
        }

        if isFinal {
            if phase == .listening || phase == .finishing {
                settleNow()
            }
            return
        }

        guard error != nil else { return }

        if phase == .finishing {
            // 已经停了，识别报错只当收尾
            settleNow()
            return
        }

        guard phase == .listening else { return }

        if transcript.isEmpty {
            lastStop = .recognizer
            audio.stop()
            task?.cancel()
            task = nil
            request = nil
            level = 0
            phase = .failed("没听清，请再试一次（检查网络和麦克风）。")
        } else {
            settleNow()
        }
    }

    private func settle(after milliseconds: Int) {
        settleTask?.cancel()
        let current = token
        settleTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(milliseconds))
            guard let self, self.token == current, self.phase == .finishing else { return }
            self.settleNow()
        }
    }

    private func settleNow() {
        settleTask?.cancel()
        settleTask = nil
        audio.stop()
        task?.cancel()
        task = nil
        request = nil
        level = 0
        if phase == .listening || phase == .finishing {
            phase = .idle
        }
    }

    private func pushLevel(_ dbfs: Double) {
        // 声卡每秒给四十多个回调：这里 60ms 只收一次，够声波跳，也不刷爆主线程
        let now = Date.timeIntervalSinceReferenceDate
        guard now - lastLevelStamp > 0.06 else { return }
        lastLevelStamp = now

        // 走 averagePower 那条 dB 曲线：−50 dB 以下算静音、0 dB 算满格。
        // 说话时电平大约落在 −34…−12 dB，映射出来 0.3…0.75，玻璃里的彩光才会跟着说话起伏。
        let floor: Double = -50
        let normalized = min(1, max(0, (dbfs - floor) / -floor))
        // 起音快、落叶慢：说话一下子上来，停顿时慢慢沉下去（更像音量表）
        let rate = normalized > level ? 0.55 : 0.22
        level = level * (1 - rate) + normalized * rate
    }

    // MARK: 系统通知

    private func observeLifecycle() {
        let center = NotificationCenter.default

        observers.append(
            center.addObserver(
                forName: UIApplication.didEnterBackgroundNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.suspend(reason: .background)
                }
            }
        )

        if #available(iOS 27.0, *) {
            // iOS 27 的音频会话通知：会话被系统拿走（来电、别的 App 占了麦克风）
            observers.append(
                center.addObserver(
                    forName: Notification.Name("AVAudioSessionDidBecomeInactiveNotification"),
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor in
                        self?.suspend(reason: .interruption)
                    }
                }
            )

            // iOS 27 的「可以恢复了」：不自动续录，只把状态彻底归位
            observers.append(
                center.addObserver(
                    forName: Notification.Name("AVAudioSessionResumptionRecommendationNotification"),
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor in
                        self?.recoverAfterInterruption()
                    }
                }
            )
        }

        // 旧接口也留着：老系统路径 / 某些打断只发这个
        observers.append(
            center.addObserver(
                forName: AVAudioSession.interruptionNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                let raw = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) ?? 0
                Task { @MainActor in
                    self?.handleInterruption(raw)
                }
            }
        )
    }

    private func handleInterruption(_ raw: UInt) {
        guard let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            suspend(reason: .interruption)
        case .ended:
            recoverAfterInterruption()
        @unknown default:
            break
        }
    }

    /// 打断结束：状态彻底归位。录音不自动续上（用户可能正打着电话），下次点麦克风重来。
    private func recoverAfterInterruption() {
        if phase == .starting || phase == .listening {
            suspend(reason: .interruption)
        }
        audio.stop()
        if phase == .finishing {
            settle(after: 200)
        }
    }
}

// MARK: - 麦克风控件

struct MicControl: View {
    let dictation: SpeechDictation
    let onToggle: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: dictation.isActive ? "stop.circle.fill" : "mic.circle.fill")
                    .font(.system(size: 56))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(dictation.isActive ? Brand.color : Ink.secondary)
                    .modifier(SodaListeningEffect(listening: dictation.isListening))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(dictation.isActive ? "停止语音输入" : "开始语音输入")

            Text(dictation.statusText)
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if dictation.needsSettings {
                SpeechSettingsButton()
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

/// 权限被拒时的「去设置」：语音页和表单共用一颗
struct SpeechSettingsButton: View {
    var title: String = "打开设置，开启麦克风与语音识别"

    var body: some View {
        Button {
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        } label: {
            Label(title, systemImage: "gearshape")
                .font(.footnote.weight(.medium))
        }
        .buttonStyle(.bordered)
        .accessibilityHint("到系统设置里打开 \(Soda.name) 的权限")
    }
}

// MARK: - 文本拼接

enum TextJoin {
    static func append(_ base: String, _ extra: String) -> String {
        let addition = extra.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !addition.isEmpty else { return base }
        let trimmedBase = base.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBase.isEmpty else { return addition }
        guard let last = trimmedBase.last else { return addition }
        if last.isWhitespace { return base + addition }
        if last.isASCII { return trimmedBase + " " + addition }
        return trimmedBase + addition
    }
}

// MARK: - 表单里的内联语音输入

struct VoiceFill: View {
    @Binding var text: String
    var buttonTitle: String = "语音输入（说完自动填到上面）"

    @State private var dictation = SpeechDictation()
    @State private var base = ""
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                if expanded {
                    expanded = false
                    dictation.reset()
                    base = ""
                } else {
                    base = text
                    expanded = true
                    dictation.start()
                }
            } label: {
                Label(
                    expanded ? "结束语音输入" : buttonTitle,
                    systemImage: expanded ? "mic.slash.fill" : "mic.fill"
                )
                .font(.subheadline.weight(.medium))
            }
            .buttonStyle(.borderless)

            if expanded {
                MicControl(dictation: dictation) {
                    if dictation.isActive {
                        dictation.stop()
                        base = text
                    } else {
                        base = text
                        dictation.start()
                    }
                }
            }
        }
        .padding(.vertical, 2)
        .onChange(of: dictation.transcript) { _, newValue in
            guard !newValue.isEmpty else { return }
            text = TextJoin.append(base, newValue)
        }
        .onDisappear { dictation.reset() }
    }
}

// MARK: - 整页语音输入（从列表工具栏唤起）

struct VoiceSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let placeholder: String
    let confirmTitle: String
    let onCommit: (String) -> Void

    @State private var dictation = SpeechDictation()
    @State private var text = ""
    @State private var base = ""
    @State private var started = false

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(placeholder, text: $text, axis: .vertical)
                        .lineLimit(3...6)
                        .font(.body)
                }
                .paperRowFill()

                Section {
                    MicControl(dictation: dictation) {
                        if dictation.isActive {
                            dictation.stop()
                            base = text
                        } else {
                            base = text
                            dictation.start()
                        }
                    }

                    if !text.isEmpty {
                        Button("清空", systemImage: "xmark.circle", role: .destructive) {
                            text = ""
                            base = ""
                            dictation.reset()
                        }
                    }
                }
                .paperRowFill()
            }
            .navigationTitle(title)
            // 弹层也垫壁纸（和其他编辑器一致：默认的系统分组灰底是另一套）
            .paperBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dictation.reset()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(confirmTitle) {
                        guard !trimmed.isEmpty else { return }
                        onCommit(trimmed)
                        dictation.reset()
                        dismiss()
                    }
                    .disabled(trimmed.isEmpty)
                }
            }
            .onAppear {
                guard !started else { return }
                started = true
                base = ""
                dictation.start()
            }
            .onDisappear { dictation.reset() }
            .onChange(of: dictation.transcript) { _, newValue in
                guard !newValue.isEmpty else { return }
                text = TextJoin.append(base, newValue)
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct SodaListeningEffect: ViewModifier {
    let listening: Bool
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualQuality) private var quality
    func body(content: Content) -> some View {
        content.symbolEffect(.variableColor.iterative,
            isActive: listening && scene == .active && !reduced && quality.animates)
    }
}
