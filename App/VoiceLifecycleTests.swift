import Foundation
import Speech
import UIKit
import AVFoundation

// MARK: - 语音生命周期自检（第 33 轮）
//
// 默认不跑：带 `-voice-lifecycle-tests` 启动参数才跑，跑完结果打在控制台。
// 用假的音频后端 / 假识别器 / 假权限驱动 SpeechDictation 的真实状态机，
// 逐条验证：连点开停、切后台、来电打断、权限被拒、关页释放。
// 界面上的「去设置」按钮只能代码复核（run 点不了系统权限弹窗），报告里如实标注。

@MainActor
enum VoiceLifecycleSelfCheck {

    struct Outcome {
        let name: String
        let passed: Bool
        let detail: String
    }

    static func run() {
        Task { @MainActor in
            var results: [Outcome] = []
            results.append(await stopDuringStart())
            results.append(await rapidToggle())
            results.append(await backgroundKeepsText())
            results.append(await interruptionResets())
            results.append(await speechDenied())
            results.append(await micDenied())
            results.append(await audioFailure())
            results.append(await recognizerError())
            results.append(await pageCloseReleases())

            for outcome in results {
                print("[LIFECYCLE] \(outcome.passed ? "PASS" : "FAIL") · \(outcome.name) · \(outcome.detail)")
            }
            print("[LIFECYCLE] 合计 \(results.filter(\.passed).count)/\(results.count)")
        }
    }

    // MARK: 用例

    /// 1a. 权限还没回来就点停止：绝不能启动完再翻成「在听」
    private static func stopDuringStart() async -> Outcome {
        let rig = makeRig()
        rig.dictation.start()
        rig.dictation.start()   // 连点开始
        rig.dictation.stop()    // 启动途中就停止
        let idle = await wait(1.5) { rig.dictation.phase == .idle }
        let pass = idle && !rig.audio.isCapturing && rig.audio.startCount == 0
        return Outcome(
            name: "启动途中点停止",
            passed: pass,
            detail: "phase=\(rig.dictation.phase) audioStart=\(rig.audio.startCount) capturing=\(rig.audio.isCapturing)"
        )
    }

    /// 1b. 连续快速开始 / 停止 15 轮：不崩、不叠麦克风、最终复位
    private static func rapidToggle() async -> Outcome {
        let rig = makeRig()
        var started = 0
        for index in 0..<15 {
            rig.dictation.start()
            try? await Task.sleep(for: .milliseconds(8))
            rig.dictation.stop()
            rig.dictation.stop()   // 连点停止：立刻收尾
            started += 1
            if index % 3 == 0 {
                try? await Task.sleep(for: .milliseconds(12))
            }
        }
        _ = await wait(1) { rig.dictation.phase == .idle }
        let pass = rig.dictation.phase == .idle
            && !rig.audio.isCapturing
            && rig.audio.overflowStarts == 0
            && rig.audio.startCount == rig.audio.stopCount
        return Outcome(
            name: "连续开停 \(started) 轮",
            passed: pass,
            detail: "start=\(rig.audio.startCount) stop=\(rig.audio.stopCount) 重复启动=\(rig.audio.overflowStarts) capturing=\(rig.audio.isCapturing)"
        )
    }

    /// 2. 录音中切后台：麦克风立刻放开，已识别文字保留
    private static func backgroundKeepsText() async -> Outcome {
        let rig = makeRig()
        rig.dictation.start()
        let listening = await wait(1) { rig.dictation.isListening }
        rig.recognizer.task?.push("给王家阿婆送货一千二")
        let heard = await wait(1) { rig.dictation.transcript.contains("一千二") }

        NotificationCenter.default.post(
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )

        let released = await wait(1) { !rig.audio.isCapturing }
        let idle = await wait(1) { rig.dictation.phase == .idle }
        let kept = rig.dictation.transcript == "给王家阿婆送货一千二"
        let pass = listening && heard && released && idle && kept && rig.dictation.lastStop == .background
        return Outcome(
            name: "切后台自动停 + 保留文字",
            passed: pass,
            detail: "listening=\(listening) released=\(released) idle=\(idle) 文字=「\(rig.dictation.transcript)」"
        )
    }

    /// 3. 来电/系统打断：立刻停、文字留着、状态复位，之后还能重新开始
    private static func interruptionResets() async -> Outcome {
        let rig = makeRig()
        rig.dictation.start()
        _ = await wait(1) { rig.dictation.isListening }
        rig.recognizer.task?.push("给王家阿婆送货一千二")
        _ = await wait(1) { !rig.dictation.transcript.isEmpty }

        postSessionInactive()
        let released = await wait(1) { !rig.audio.isCapturing }
        let idle = await wait(1) { rig.dictation.phase == .idle }
        let kept = rig.dictation.transcript.contains("一千二")
        let reason = rig.dictation.lastStop == .interruption

        postSessionResumable()
        try? await Task.sleep(for: .milliseconds(150))
        let stable = rig.dictation.phase == .idle && !rig.audio.isCapturing

        rig.dictation.start()
        let restarted = await wait(1) { rig.dictation.isListening }

        // 旧接口路径（interruptionNotification）也要能停
        postLegacyInterruption(.began)
        let legacyStopped = await wait(1) { !rig.audio.isCapturing }
        postLegacyInterruption(.ended)
        let legacyIdle = await wait(1) { rig.dictation.phase == .idle }

        let pass = released && idle && kept && reason && stable && restarted && legacyStopped && legacyIdle
        return Outcome(
            name: "来电打断后复位",
            passed: pass,
            detail: "released=\(released) idle=\(idle) 文字保留=\(kept) 原因=\(rig.dictation.lastStop?.rawValue ?? "-") 静止=\(stable) 可重开=\(restarted) 旧接口=\(legacyStopped)/\(legacyIdle)"
        )
    }

    /// 4a. 语音识别权限被拒：denied + 引导去设置，麦克风一下都不碰
    private static func speechDenied() async -> Outcome {
        let rig = makeRig(speech: { .denied })
        rig.dictation.start()
        let denied = await wait(1) { rig.dictation.phase == .denied }
        let pass = denied
            && rig.dictation.needsSettings
            && rig.audio.activateCount == 0
            && !rig.audio.isCapturing
            && rig.dictation.statusText.contains("设置")
        return Outcome(
            name: "语音权限被拒",
            passed: pass,
            detail: "phase=\(rig.dictation.phase) needsSettings=\(rig.dictation.needsSettings) 会话=\(rig.audio.activateCount)"
        )
    }

    /// 4b. 麦克风权限被拒：同样 denied + 引导，会话不打开
    private static func micDenied() async -> Outcome {
        let rig = makeRig(mic: { false })
        rig.dictation.start()
        let denied = await wait(1) { rig.dictation.phase == .denied }
        let pass = denied && rig.dictation.needsSettings && rig.audio.activateCount == 0
        return Outcome(
            name: "麦克风权限被拒",
            passed: pass,
            detail: "phase=\(rig.dictation.phase) needsSettings=\(rig.dictation.needsSettings) 会话=\(rig.audio.activateCount)"
        )
    }

    /// 5. 音频启动失败：落到 failed，不留「在听」的假状态
    private static func audioFailure() async -> Outcome {
        let rig = makeRig()
        rig.audio.failActivate = true
        rig.dictation.start()
        let failed = await wait(1) {
            if case .failed = rig.dictation.phase { return true }
            return false
        }
        let pass = failed && !rig.dictation.isActive && !rig.audio.isCapturing

        // 会话能打开、引擎起不来
        let rig2 = makeRig()
        rig2.audio.failStart = true
        rig2.dictation.start()
        let failed2 = await wait(1) {
            if case .failed = rig2.dictation.phase { return true }
            return false
        }
        let pass2 = failed2 && !rig2.audio.isCapturing

        return Outcome(
            name: "音频启动失败",
            passed: pass && pass2,
            detail: "会话失败=\(failed) 引擎失败=\(failed2) capturing=\(rig2.audio.isCapturing)"
        )
    }

    /// 6. 识别报错：没文字时给 failed（可重试），有文字时保留文字回到 idle
    private static func recognizerError() async -> Outcome {
        let rig = makeRig()
        rig.dictation.start()
        _ = await wait(1) { rig.dictation.isListening }
        rig.recognizer.task?.fail(SelfError.boom)
        let failed = await wait(1) {
            if case .failed = rig.dictation.phase { return true }
            return false
        }
        let clean = !rig.audio.isCapturing

        let rig2 = makeRig()
        rig2.dictation.start()
        _ = await wait(1) { rig2.dictation.isListening }
        rig2.recognizer.task?.push("收了两百")
        _ = await wait(1) { !rig2.dictation.transcript.isEmpty }
        rig2.recognizer.task?.fail(SelfError.boom)
        let idle = await wait(1) { rig2.dictation.phase == .idle }
        let kept = rig2.dictation.transcript == "收了两百"

        return Outcome(
            name: "识别报错",
            passed: failed && clean && idle && kept,
            detail: "空文字=\(failed) 有文字保留=\(kept) phase=\(rig2.dictation.phase)"
        )
    }

    /// 7. 关页释放：引擎 / tap / 识别任务 / 音频会话全收，且不会再有迟到状态
    private static func pageCloseReleases() async -> Outcome {
        let rig = makeRig()
        rig.dictation.start()
        _ = await wait(1) { rig.dictation.isListening }
        rig.recognizer.task?.push("测试文字")
        _ = await wait(1) { !rig.dictation.transcript.isEmpty }

        rig.dictation.reset()

        let releasedNow = !rig.audio.isCapturing && rig.audio.stopCount >= 1
        let released = releasedNow
        let cleared = rig.dictation.phase == .idle
            && rig.dictation.transcript.isEmpty
            && rig.dictation.level == 0
        let cancelled = rig.recognizer.task?.cancelled == true

        // 关页后 1.6 秒：不能有迟到的等待链把状态翻回来
        try? await Task.sleep(for: .milliseconds(1600))
        let stayedIdle = rig.dictation.phase == .idle && !rig.audio.isCapturing

        // 同一页再打开还能用
        rig.dictation.start()
        let reopened = await wait(1) { rig.dictation.isListening }

        let pass = released && cleared && cancelled && stayedIdle && reopened
        return Outcome(
            name: "关页释放音频资源",
            passed: pass,
            detail: "关页时 capturing=false=\(releasedNow) stop=\(rig.audio.stopCount) 任务取消=\(cancelled) 静止=\(stayedIdle) 重开可用=\(reopened)"
        )
    }

    // MARK: 脚手架

    struct Rig {
        let dictation: SpeechDictation
        let audio: MockSpeechAudio
        let recognizer: MockSpeechRecognizer
    }

    private static func makeRig(
        speech: @escaping () async -> SFSpeechRecognizerAuthorizationStatus = { .authorized },
        mic: @escaping () async -> Bool = { true }
    ) -> Rig {
        let audio = MockSpeechAudio()
        let recognizer = MockSpeechRecognizer()
        let dictation = SpeechDictation(
            dependencies: SpeechDictation.Dependencies(
                speechAuthorization: speech,
                micAuthorization: mic,
                makeRecognizer: { recognizer },
                makeAudio: { audio }
            )
        )
        return Rig(dictation: dictation, audio: audio, recognizer: recognizer)
    }

    private static func wait(
        _ timeout: Double = 2,
        _ condition: @MainActor () -> Bool
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(15))
        }
        return condition()
    }

    private static func postSessionInactive() {
        guard #available(iOS 27.0, *) else { return postLegacyInterruption(.began) }
        NotificationCenter.default.post(
            name: Notification.Name("AVAudioSessionDidBecomeInactiveNotification"),
            object: nil
        )
    }

    private static func postSessionResumable() {
        guard #available(iOS 27.0, *) else { return postLegacyInterruption(.ended) }
        NotificationCenter.default.post(
            name: Notification.Name("AVAudioSessionResumptionRecommendationNotification"),
            object: nil
        )
    }

    private static func postLegacyInterruption(_ type: AVAudioSession.InterruptionType) {
        NotificationCenter.default.post(
            name: AVAudioSession.interruptionNotification,
            object: nil,
            userInfo: [AVAudioSessionInterruptionTypeKey: type.rawValue]
        )
    }

    enum SelfError: Error {
        case boom
    }
}

// MARK: - 假音频后端

@MainActor
final class MockSpeechAudio: SpeechAudioBackend {
    var isCapturing = false
    var activateCount = 0
    var startCount = 0
    var stopCount = 0
    /// 已经录着又收到 start：真机上这一下就是「重复 installTap」的闪退
    var overflowStarts = 0
    var failActivate = false
    var failStart = false
    private var levelHandler: ((Double) -> Void)?

    func activateSession() throws {
        activateCount += 1
        if failActivate { throw SpeechAudioError.noInput }
    }

    func start(append: @escaping (AVAudioPCMBuffer) -> Void, level: @escaping (Double) -> Void) throws {
        if isCapturing { overflowStarts += 1 }
        if failStart { throw SpeechAudioError.noInput }
        startCount += 1
        isCapturing = true
        levelHandler = level
    }

    func stop() {
        if isCapturing { stopCount += 1 }
        isCapturing = false
        levelHandler = nil
    }

    func emitLevel(_ dbfs: Double) {
        levelHandler?(dbfs)
    }
}

// MARK: - 假识别器

final class MockSpeechRequest: SpeechRecognitionRequesting {
    private(set) var appended = 0
    private(set) var ended = 0

    func append(_ buffer: AVAudioPCMBuffer) {
        appended += 1
    }

    func endAudio() {
        ended += 1
    }
}

@MainActor
final class MockSpeechTask: SpeechRecognitionTasking {
    private var handler: (@MainActor (String?, Bool, Error?) -> Void)?
    private(set) var cancelled = false

    init(handler: @escaping @MainActor (String?, Bool, Error?) -> Void) {
        self.handler = handler
    }

    func cancel() {
        cancelled = true
        handler = nil
    }

    /// 识别出半句（部分结果）
    func push(_ text: String) {
        handler?(text, false, nil)
    }

    /// 识别收尾
    func finish(_ text: String) {
        handler?(text, true, nil)
    }

    /// 识别报错（网络、没听清…）
    func fail(_ error: Error) {
        handler?(nil, false, error)
    }
}

@MainActor
final class MockSpeechRecognizer: SpeechRecognizing {
    var isAvailable = true
    var supportsOnDeviceRecognition = false
    private(set) var request: MockSpeechRequest?
    private(set) var task: MockSpeechTask?
    private(set) var taskCount = 0

    func makeRequest() -> SpeechRecognitionRequesting {
        let request = MockSpeechRequest()
        self.request = request
        return request
    }

    func task(
        with request: SpeechRecognitionRequesting,
        handler: @escaping @MainActor (String?, Bool, Error?) -> Void
    ) -> SpeechRecognitionTasking {
        taskCount += 1
        let task = MockSpeechTask(handler: handler)
        self.task = task
        return task
    }
}
