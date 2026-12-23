import SwiftUI
import AVFoundation
import Security

// MARK: - 设置键

/// 语音播报的几个键：设置页写、播报按钮读、引擎每次开口前再读一遍。
/// 用的是和反馈音同一套 `UserDefaults`，不联网、不进备份。
enum VoiceSettings {
    static let enabledKey = "voice.enabled"
    static let rateKey = "voice.rate"
    static let pitchKey = "voice.pitch"
    /// 用哪一套嗓子：系统本机合成 / 豆包在线合成
    static let engineKey = "voice.engine"

    /// 语速 / 音调的可调范围：这两段之外中文就读得糊了
    static let rateRange: ClosedRange<Double> = 0.30...0.62
    static let pitchRange: ClosedRange<Double> = 0.80...1.30

    static let defaultRate: Double = 0.48
    static let defaultPitch: Double = 1.0

    /// 「试听一句」读的就是这句：三段都有，听得出停连和语气
    static let preview = "\(Soda.name)：今天收了八百四，还有两笔没收回，三件待办没做完。"

    static var enabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    static var rate: Double {
        let stored = UserDefaults.standard.double(forKey: rateKey)
        guard stored > 0 else { return defaultRate }
        return min(max(stored, rateRange.lowerBound), rateRange.upperBound)
    }

    static var pitch: Double {
        let stored = UserDefaults.standard.double(forKey: pitchKey)
        guard stored > 0 else { return defaultPitch }
        return min(max(stored, pitchRange.lowerBound), pitchRange.upperBound)
    }

    /// 当前选中的引擎（没选过就是系统语音：离线、不要 Key）
    static var engine: VoiceEngine {
        VoiceEngine(rawValue: UserDefaults.standard.string(forKey: engineKey) ?? "") ?? .system
    }
}

// MARK: - 两套嗓子

/// 系统语音：`AVSpeechSynthesizer`，本机算，离线可用。
/// 豆包语音：火山引擎 TTS，走网络，音色更好听；要 AppID + Access Token + 音色 ID。
enum VoiceEngine: String, CaseIterable, Identifiable {
    case system
    case doubao

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "系统语音"
        case .doubao: "豆包语音"
        }
    }

    var caption: String {
        switch self {
        case .system: "iPhone 自带的中文语音，不联网、不用 Key，飞行模式也能读。"
        case .doubao: "火山引擎在线合成，音色更自然；要填 AppID、Access Token 和音色 ID。没配好或合成失败时自动退回系统语音。"
        }
    }

    var icon: String {
        switch self {
        case .system: "iphone.gen3"
        case .doubao: "waveform.circle"
        }
    }
}

// MARK: - 豆包的 Token 也进钥匙串

/// Access Token 和 AI 的 API Key 一样：只存这台设备的钥匙串——
/// 不进源码、不进 UserDefaults、不进 App 自己的备份 JSON、不打日志，界面上只露后 4 位。
enum VoiceKeychain {
    private static let service = "xiaozhangfang.prototype.voice"
    private static let account = "doubaoToken"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    static func read() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard
            status == errSecSuccess,
            let data = item as? Data,
            let text = String(data: data, encoding: .utf8),
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return text
    }

    /// 空串等于删除。返回是否真的写进去了。
    @discardableResult
    static func save(_ token: String) -> Bool {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return delete() }

        let data = Data(trimmed.utf8)

        let updated = SecItemUpdate(
            baseQuery as CFDictionary,
            [kSecValueData as String: data] as CFDictionary
        )
        if updated == errSecSuccess { return true }
        guard updated == errSecItemNotFound else { return false }

        var add = baseQuery
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        add[kSecAttrSynchronizable as String] = kCFBooleanFalse as Any
        add[kSecAttrLabel as String] = "\(Soda.name) · 豆包语音 Token"

        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    static func delete() -> Bool {
        let status = SecItemDelete(baseQuery as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    static func last4(_ token: String) -> String {
        String(token.trimmingCharacters(in: .whitespacesAndNewlines).suffix(4))
    }
}

// MARK: - 豆包的配置

/// AppID、音色 ID 不是秘密（也能在控制台里看到），走 UserDefaults；
/// Token 单独进钥匙串。音色默认填一个中文女声，开箱就能试听。
enum DoubaoConfig {
    static let appIDKey = "voice.doubao.appID"
    static let voiceIDKey = "voice.doubao.voiceID"
    static let clusterKey = "voice.doubao.cluster"

    /// 火山引擎语音合成（大模型 TTS 走同一个入口，cluster 换成控制台给的即可）
    static let endpoint = URL(string: "https://openspeech.bytedance.com/api/v1/tts")!
    static let defaultCluster = "volcano_tts"
    /// 默认音色：中文女声（爽快小思），也是控制台里最常见的那一个
    static let defaultVoice = "zh_female_shuangkuaisisi_moon_bigtts"

    static var appID: String {
        (UserDefaults.standard.string(forKey: appIDKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static var voiceID: String {
        let stored = (UserDefaults.standard.string(forKey: voiceIDKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stored.isEmpty ? defaultVoice : stored
    }

    static var cluster: String {
        let stored = (UserDefaults.standard.string(forKey: clusterKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stored.isEmpty ? defaultCluster : stored
    }

    /// 只在钥匙串里；界面上只露后 4 位
    static var token: String? { VoiceKeychain.read() }

    static var isConfigured: Bool {
        !appID.isEmpty && !(token ?? "").isEmpty
    }

    /// 还缺什么（给人看的一句话；不写 token 本身）
    static var missing: String? {
        var lacking: [String] = []
        if appID.isEmpty { lacking.append("AppID") }
        if token == nil { lacking.append("Access Token") }
        return lacking.isEmpty ? nil : "还缺 " + lacking.joined(separator: "、")
    }

    /// 语速：系统的 0.30…0.62 换成豆包的 speed_ratio 0.60…1.50（1.0 是正常）
    static var speedRatio: Double {
        let span = VoiceSettings.rateRange.upperBound - VoiceSettings.rateRange.lowerBound
        let ratio = (VoiceSettings.rate - VoiceSettings.rateRange.lowerBound) / span
        let value = 0.60 + ratio * 0.90
        return (value * 100).rounded() / 100
    }
}

// MARK: - 豆包合成（原生 URLSession）

/// 一次失败：`code` 是 HTTP 状态或接口返回的业务码，`message` 是对方原话，
/// `hint` 是照着这两样猜的排查方向。三样都给人看，不静默。
struct DoubaoFailure: Error {
    var code: String
    var message: String
    var hint: String?

    /// 一行摘要（设置页和提示条都用它）
    var summary: String {
        var text = code.isEmpty ? message : "\(code)：\(message)"
        if let hint, !hint.isEmpty { text += "（\(hint)）" }
        return text
    }
}

/// 火山引擎语音合成 HTTP 接口：POST JSON，回一段 base64 的 mp3。
/// 只发要读的那句话！账本、客户名、金额都不会另外拼进去。
enum DoubaoTTS {
    static let timeout: TimeInterval = 20

    static func synthesize(text: String) async -> Result<Data, DoubaoFailure> {
        guard let token = DoubaoConfig.token else {
            return .failure(DoubaoFailure(code: "", message: "还没填 Access Token", hint: "设置 → AI 声音"))
        }
        let appID = DoubaoConfig.appID
        guard !appID.isEmpty else {
            return .failure(DoubaoFailure(code: "", message: "还没填 AppID", hint: "设置 → AI 声音"))
        }

        guard let outbound = await PrivateTransport.prepare(text, to: DoubaoConfig.endpoint, purpose: "在线朗读", credential: token) else {
            return .failure(DoubaoFailure(code: "", message: SodaCopy.localOnly, hint: "改用系统朗读"))
        }
        var request = URLRequest(url: DoubaoConfig.endpoint, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // 火山的写法是 `Bearer;<token>`：分号，不是空格
        request.setValue("Bearer;" + token, forHTTPHeaderField: "Authorization")

        let payload: [String: Any] = [
            "app": [
                "appid": appID,
                "token": token,
                "cluster": DoubaoConfig.cluster
            ],
            "user": ["uid": "xiaozhangfang"],
            "audio": [
                "voice_type": DoubaoConfig.voiceID,
                "encoding": "mp3",
                "speed_ratio": DoubaoConfig.speedRatio,
                "rate": 24000
            ],
            "request": [
                "reqid": UUID().uuidString,
                "text": outbound,
                "text_type": "plain",
                "operation": "query"
            ]
        ]

        guard let body = try? JSONSerialization.data(withJSONObject: payload) else {
            return .failure(DoubaoFailure(code: "", message: "请求没拼出来", hint: nil))
        }
        request.httpBody = body

        do {
            let (data, response) = try await PrivateTransport.session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failure(DoubaoFailure(code: "", message: "对方返回的不是 HTTP 响应", hint: "检查网络或代理"))
            }

            let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            guard http.statusCode == 200 else {
                let message = (root?["message"] as? String)
                    ?? (root?["Message"] as? String)
                    ?? "服务器没给说明"
                return .failure(
                    DoubaoFailure(
                        code: "HTTP \(http.statusCode)",
                        message: message,
                        hint: hint(status: http.statusCode, code: businessCode(root))
                    )
                )
            }

            let code = businessCode(root)
            let message = (root?["message"] as? String) ?? "接口没说明原因"

            // 3000 = 正常
            if code == nil || code == 3000 {
                if let base64 = root?["data"] as? String,
                   let audio = Data(base64Encoded: base64),
                   !audio.isEmpty {
                    return .success(audio)
                }
                return .failure(
                    DoubaoFailure(
                        code: code.map(String.init) ?? "",
                        message: "接口说成功，但没带回音频",
                        hint: "音色 ID 或 encoding 可能不对"
                    )
                )
            }

            return .failure(
                DoubaoFailure(
                    code: code.map(String.init) ?? "",
                    message: message,
                    hint: hint(status: http.statusCode, code: code)
                )
            )
        } catch let error as URLError {
            return .failure(DoubaoFailure(code: "", message: message(for: error), hint: "检查网络"))
        } catch {
            return .failure(DoubaoFailure(code: "", message: error.localizedDescription, hint: nil))
        }
    }

    private static func businessCode(_ root: [String: Any]?) -> Int? {
        guard let value = root?["code"] else { return nil }
        if let number = value as? NSNumber { return number.intValue }
        if let text = value as? String { return Int(text) }
        return nil
    }

    /// 照着状态码和业务码给一句「往哪儿看」，都写成「可能」——对方的说明才是准的
    private static func hint(status: Int, code: Int?) -> String? {
        switch status {
        case 401: return "Token 不对或过期了，去控制台重新生成"
        case 403: return "这个 Token 可能没开语音合成权限"
        case 404: return "接口地址可能变了"
        case 429: return "调用太频繁，等一会儿再试"
        default: break
        }
        switch code {
        case 3001: return "可能音色 ID 或 cluster 不匹配"
        case 3003: return "并发超了，等一秒再试"
        case 3005, 3006: return "可能音色 ID 不存在"
        case 3010: return "要读的文字是空的"
        case 3050: return "可能额度用完了或没开通"
        default: return nil
        }
    }

    private static func message(for error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet: return "这台设备现在没网"
        case .timedOut: return "合成超时了"
        case .cannotFindHost: return "找不到 openspeech.bytedance.com"
        case .cannotConnectToHost: return "连不上服务器"
        case .secureConnectionFailed: return "https 握手没过"
        case .networkConnectionLost: return "连接中途断了"
        default: return error.localizedDescription
        }
    }
}

/// 谁让它开口的：手动点 = 一定出声；自动 = 跟着铃声开关走（静音就不响）
enum SpeakTrigger {
    case manual
    case auto
}

// MARK: - 把界面上的字收拾成能读的句子

enum VoiceText {
    /// 交给合成器之前先洗一遍：`¥`、千分位逗号、勾、箭头这些念出来是「人民币符号」一类的怪话
    static func clean(_ text: String) -> String {
        var out = text
        // P1：藏金额时 scrub 留下的遮罩念成「已隐藏」，不念成一串点
        out = out.replacingOccurrences(of: Privacy.mask, with: "已隐藏")
        out = out.replacingOccurrences(of: "¥", with: "")
        out = out.replacingOccurrences(of: "￥", with: "")
        out = out.replacingOccurrences(of: ",", with: "")
        out = out.replacingOccurrences(of: "✓", with: "")
        out = out.replacingOccurrences(of: "•", with: "")
        out = out.replacingOccurrences(of: "↑", with: "上升")
        out = out.replacingOccurrences(of: "↓", with: "下降")
        out = out.replacingOccurrences(of: "—", with: "没有")
        out = out.replacingOccurrences(of: "\n", with: "，")
        while out.contains("。。") {
            out = out.replacingOccurrences(of: "。。", with: "。")
        }
        while out.contains("，，") {
            out = out.replacingOccurrences(of: "，，", with: "，")
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 金额说给人听：整数不带小数点，两位小数照原样
    static func money(_ value: Double) -> String {
        // P1：藏金额时念出来的只是「已隐藏」，不把数字读出来
        if Privacy.isHidden { return "已隐藏" }
        if abs(value - value.rounded()) < 0.005 {
            return "\(Int(value.rounded())) 元"
        }
        return String(format: "%.2f 元", value)
    }
}

// MARK: - 晨报要读的那句话

/// 侧边栏那一行「晨报播报」读的就是这里算出来的句子：今日收款、待收笔数、待办数。
/// 口径和今天页那张「今日晨报」卡对齐——待办数**含没定日子的**，
/// 不能只数「今天及以前有日期」的那一批，否则卡上说三件、播报说没有。
enum MorningSpeech {
    static func text(
        entries: [LedgerEntry],
        todos: [TodoItem],
        car: CarSnapshot? = nil,
        date: Date = .now,
        calendar: Calendar = .current
    ) -> String {
        let isToday = calendar.isDateInToday(date)

        func dayEntries() -> [LedgerEntry] {
            entries.filter { calendar.isDate($0.date, inSameDayAs: date) }
        }

        let income = dayEntries()
            .filter { !$0.isExpense && $0.isSettled }
            .reduce(0) { $0 + $1.amount }

        let receivables = entries.filter { !$0.isExpense && !$0.isSettled }
        let overdue = receivables.filter { $0.overdueDays != nil }.count
        let openTodos = todos.filter { !$0.isDone }

        var parts: [String] = [isToday ? "今天" : date.shortDay]

        parts.append(income > 0 ? "收款 " + VoiceText.money(income) : "还没有收款")

        if receivables.isEmpty {
            parts.append("没有待收的钱")
        } else {
            let total = receivables.reduce(0) { $0 + $1.amount }
            var line = "待收 \(receivables.count) 笔，共 " + VoiceText.money(total)
            if overdue > 0 { line += "，其中 \(overdue) 笔已逾期" }
            parts.append(line)
        }

        parts.append(openTodos.isEmpty ? "没有待办" : "还有 \(openTodos.count) 件待办")

        // 车况：只念缓存里那一条（没读过就不提；超过 6 小时只敢说「上次看到」）
        if let line = car?.speechLine {
            parts.append(line)
        }

        return parts.joined(separator: "，") + "。"
    }
}

// MARK: - 播报引擎

/// 一个 App 只有一个嗓子，两套引擎换着用：系统合成（本机）或豆包（在线）。
///
/// 四条规矩：
/// 1. 同一时刻只读一段——按钮靠 `speakingID` 判断自己是不是「正在读」，再点就是停。
/// 2. 手动点一定出声：音频会话走 `.playback`，手机拨到静音也读得出来。
///    自动播报走 `.ambient`（跟着铃声开关走），静音模式下系统自己就不放。
/// 3. 切页面、切后台、来电话：一律停下（页内由调用方停，系统事件在这里收）。
/// 4. 豆包失败不静默：错误码和信息挂到 `errorNote`（设置页显示）并弹一条提示，
///    同时立刻用系统语音把这一段读完——用户听到的永远是句子，不是沉默。
@Observable
final class VoiceReader {
    static let shared = VoiceReader()

    /// 正在读的那一段；nil 就是没在播。按钮只看它：@Observable 的存储属性才会触发重画
    private(set) var speakingID: String?
    /// 只给自己看：最后一步做了什么。**不进界面**（生产代码不往用户眼前摆状态字串）
    private(set) var lastNote = ""
    /// 这一遍是怎么起来的
    private(set) var lastTrigger: SpeakTrigger = .manual
    /// 豆包最近一次失败的「码：说明（往哪儿看）」；设置页显示，下次开口前清掉
    private(set) var errorNote: String?

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let player = SpeechPlayer()
    @ObservationIgnored private var bridge: SpeechBridge?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// 正在等/正在放的那一段豆包音频（用来判断「回调是不是这一段的」）
    @ObservationIgnored private var playingID: String?
    /// 正在合成的那一次请求：换段、停止都要取消
    @ObservationIgnored private var synthesis: Task<Void, Never>?
    /// 开口前那份音频会话（读完原样还回去）
    @ObservationIgnored private var priorSession: SessionSnapshot?
    /// 切后台时连「自动」也不开口：回来再说
    @ObservationIgnored private var inBackground = false

    /// 开口前那份会话的参数：读完原样还回去，别把别人的声音一起掐掉
    private struct SessionSnapshot {
        let category: AVAudioSession.Category
        let mode: AVAudioSession.Mode
        let options: AVAudioSession.CategoryOptions
    }

    init() {
        let bridge = SpeechBridge()
        self.bridge = bridge
        synthesizer.delegate = bridge
        bridge.owner = self
        player.onFinish = { [weak self] in self?.audioFinished() }
        observeSystem()
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// 合成器自己那份状态：只用来兜底判断「该不该停」，界面别拿它当开关
    var isSpeaking: Bool { synthesizer.isSpeaking }

    /// 按钮只看这一条。
    /// 早先是 `speakingID == id && synthesizer.isSpeaking`：`speak()` 刚把句子排进队列时
    /// `isSpeaking` 常常还是 false，按钮就一直停在「朗读」上，再点也停不下来（它不是被观察的属性）。
    /// 豆包那一路根本没有合成器在说话，所以状态只能认 `speakingID`。
    func isSpeaking(id: String) -> Bool {
        speakingID == id
    }

    /// 播报按钮就调这一个：正在读这一段 → 停；否则从头读
    func toggle(_ text: String, id: String) {
        guard VoiceSettings.enabled else { return }
        if speakingID == id {
            stop()
            return
        }
        speak(text, id: id, trigger: .manual)
    }

    func speak(_ text: String, id: String, trigger: SpeakTrigger = .manual) {
        guard VoiceSettings.enabled else { return }
        // 后台不开口（自动那条尤其要挡）
        if Privacy.isHidden { stop(); return }
        if trigger == .auto, inBackground { return }
        // P1：藏金额时朗读句里带 ¥ 的金额一律换成「已隐藏」（只改要念出口的文字）
        let clean = VoiceText.clean(Privacy.text(text))
        guard !clean.isEmpty else { return }

        switch VoiceSettings.engine {
        case .doubao:
            speakDoubao(clean, id: id, trigger: trigger)
        case .system:
            startSystem(clean, id: id, trigger: trigger)
        }
    }

    func stop() {
        synthesis?.cancel()
        synthesis = nil
        player.stop()
        playingID = nil

        let systemBusy = synthesizer.isSpeaking || synthesizer.isPaused
        guard speakingID != nil || systemBusy else {
            restoreSession()
            return
        }
        if systemBusy { synthesizer.stopSpeaking(at: .immediate) }
        if let id = speakingID { lastNote = "停止 \(id)" }
        speakingID = nil
        restoreSession()
    }

    // MARK: 系统语音

    private func startSystem(_ text: String, id: String, trigger: SpeakTrigger) {
        haltEverything()
        speakingID = id
        lastTrigger = trigger
        // 每开口一次就把上一段的诊断清掉，免得一层层往下堆
        lastNote = "开始朗读 \(id)"

        activateSession(trigger)

        let utterance = AVSpeechUtterance(string: text)
        let voice = chineseVoice()
        utterance.voice = voice
        utterance.rate = Float(VoiceSettings.rate)
        utterance.pitchMultiplier = Float(VoiceSettings.pitch)
        utterance.volume = 1
        utterance.preUtteranceDelay = 0
        utterance.postUtteranceDelay = 0
        synthesizer.speak(utterance)
    }

    /// 中文嗓子：zh-CN 优先，退到任意中文；系统真没有就用默认（至少能读数字）
    private func chineseVoice() -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice(language: "zh-CN")
            ?? AVSpeechSynthesisVoice.speechVoices().first { $0.language.hasPrefix("zh") }
            ?? AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
    }

    // MARK: 豆包语音

    private func speakDoubao(_ text: String, id: String, trigger: SpeakTrigger) {
        guard let missing = DoubaoConfig.missing else {
            haltEverything()
            speakingID = id
            playingID = id
            lastTrigger = trigger
            lastNote = "豆包合成 \(id)"
            activateSession(trigger)

            synthesis?.cancel()
            synthesis = Task { [weak self] in
                let result = await DoubaoTTS.synthesize(text: text)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self, self.speakingID == id else { return }
                    self.synthesis = nil
                    switch result {
                    case .success(let audio):
                        self.errorNote = nil
                        if !self.player.play(audio) {
                            self.fallback(
                                text,
                                id: id,
                                trigger: trigger,
                                failure: DoubaoFailure(
                                    code: "",
                                    message: "返回的音频放不出来",
                                    hint: "可能音色 ID 或编码不对"
                                )
                            )
                        } else {
                            self.lastNote = "豆包播放 \(id)"
                        }
                    case .failure(let failure):
                        self.fallback(text, id: id, trigger: trigger, failure: failure)
                    }
                }
            }
            return
        }

        // 没配全：不静默（设置页能看到这句），这次直接用系统语音读
        errorNote = "豆包没配全，\(missing)。这次用系统语音读。"
        lastNote = "豆包未配置 → 系统语音"
        startSystem(text, id: id, trigger: trigger)
    }

    /// 豆包这一路断了：把错误留下来、弹一条提示，再用系统语音把这一段读完
    private func fallback(_ text: String, id: String, trigger: SpeakTrigger, failure: DoubaoFailure) {
        let line = failure.summary
        errorNote = "豆包失败 \(line) · 已改用系统语音"
        lastNote = "回退系统语音 \(id)"
        playingID = nil

        let subtitle = failure.hint ?? failure.message
        Task { @MainActor in
            IslandToastCenter.shared.show(
                IslandToast(
                    icon: "exclamationmark.bubble",
                    title: "豆包没读出来",
                    subtitle: subtitle,
                    action: nil
                )
            )
        }

        startSystem(text, id: id, trigger: trigger)
    }

    private func audioFinished() {
        guard let playing = playingID, playing == speakingID else { return }
        playingID = nil
        lastNote = "读完了"
        speakingID = nil
        restoreSession()
    }

    // MARK: 会话

    /// 把合成器、播放器都按停，但不动音频会话（换段时紧接着还要用）
    private func haltEverything() {
        synthesis?.cancel()
        synthesis = nil
        player.stop()
        playingID = nil
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        speakingID = nil
    }

    private func activateSession(_ trigger: SpeakTrigger) {
        let session = AVAudioSession.sharedInstance()
        // 第一次拿会话时把原来的样子记下来；连着读下一段就别覆盖了
        if priorSession == nil {
            priorSession = SessionSnapshot(
                category: session.category,
                mode: session.mode,
                options: session.categoryOptions
            )
        }
        switch trigger {
        case .manual:
            // 手动点：拨到静音也要读出来
            try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        case .auto:
            // 自动播：.ambient 由系统按铃声开关处理，静音自然不响
            try? session.setCategory(.ambient, mode: .spokenAudio, options: [.mixWithOthers])
        }
        try? session.setActive(true, options: [])
    }

    /// 读完把会话调回开口前的样子，并撤掉我们这次激活。
    /// 只在「确实是我们拿的会话」时动它：切页面、来电引起的停不该把别人的声音一起掐掉；
    /// 反馈音（Feedback）和录音（Speech）下次要放时会自己重新激活会话。
    private func restoreSession() {
        guard let snapshot = priorSession else { return }
        priorSession = nil
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(snapshot.category, mode: snapshot.mode, options: snapshot.options)
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    fileprivate func utteranceEnded() {
        // 已经接着读下一段了就别把它的状态抹掉
        guard !synthesizer.isSpeaking, speakingID != nil else { return }
        lastNote = "读完了"
        speakingID = nil
        restoreSession()
    }

    // MARK: 系统事件：切后台、来电打断 → 停

    private func observeSystem() {
        let center = NotificationCenter.default

        observers.append(
            center.addObserver(
                forName: UIApplication.didEnterBackgroundNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.inBackground = true
                self?.stop()
            }
        )

        observers.append(
            center.addObserver(
                forName: UIApplication.willEnterForegroundNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.inBackground = false
            }
        )

        // 来电 / 别的 App 抢走音频会话
        if #available(iOS 27.0, *) {
            observers.append(
                center.addObserver(
                    forName: Notification.Name("AVAudioSessionDidBecomeInactiveNotification"),
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.stop()
                }
            )
        }

        observers.append(
            center.addObserver(
                forName: AVAudioSession.interruptionNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                let raw = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) ?? 0
                guard AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
                self?.stop()
            }
        )
    }
}

/// 合成器的回调不在主线程：转一手再改状态
private final class SpeechBridge: NSObject, AVSpeechSynthesizerDelegate {
    weak var owner: VoiceReader?

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            self?.owner?.utteranceEnded()
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            self?.owner?.utteranceEnded()
        }
    }
}

/// 豆包回来的 mp3 用 `AVAudioPlayer` 播；播完/解不开都回主线程知会一声
private final class SpeechPlayer: NSObject, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    var onFinish: (() -> Void)?

    func play(_ data: Data) -> Bool {
        stop()
        guard let audio = try? AVAudioPlayer(data: data) else { return false }
        audio.delegate = self
        audio.prepareToPlay()
        player = audio
        return audio.play()
    }

    func stop() {
        player?.stop()
        player = nil
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        self.player = nil
        DispatchQueue.main.async { [weak self] in
            self?.onFinish?()
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        audioPlayerDidFinishPlaying(player, successfully: false)
    }
}

// MARK: - 播报按钮

/// 三处播报共用这一颗：点一下读，再点一下停，读的时候图标变方块。
/// 用哪套嗓子由设置决定，按钮自己不关心；豆包失败会自动回退系统语音。
/// 设置里关掉「语音播报」时整颗不出现（不留一个按不动的钮）。
struct SpeakButton: View {
    enum Style {
        /// 卡角、行尾：圆形小钮
        case icon
        /// 表单里的一行：图标 + 文字 + 整行可点
        case row
        /// 卡片下方、壁纸上的玻璃小胶囊
        case capsule
    }

    let text: String
    /// 同一时刻只读一段：用它判断「正在读的是不是我」
    let id: String
    var title: String = "朗读"
    var style: Style = .icon

    @AppStorage(VoiceSettings.enabledKey) private var enabled = true
    @State private var reader = VoiceReader.shared

    private var speaking: Bool { reader.isSpeaking(id: id) }

    var body: some View {
        if enabled {
            switch style {
            case .icon: iconButton
            case .row: rowButton
            case .capsule: capsuleButton
            }
        }
    }

    private var iconButton: some View {
        Button {
            Haptics.tap()
            reader.toggle(text, id: id)
        } label: {
            Image(systemName: speaking ? "stop.fill" : "speaker.wave.2.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(speaking ? Brand.color : Ink.secondary)
                .frame(width: 30, height: 30)
                .background(Color.primary.opacity(speaking ? 0.12 : 0.06), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(speaking ? "停止朗读" : title)
    }

    private var rowButton: some View {
        Button {
            Haptics.tap()
            reader.toggle(text, id: id)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: speaking ? "stop.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(speaking ? Brand.color : Ink.secondary)
                    .frame(width: 18)
                    .accessibilityHidden(true)

                Text(speaking ? "停止朗读" : title)
                    .font(.subheadline)
                    .foregroundStyle(Color.primary)

                Spacer(minLength: 8)

                if speaking {
                    Text("正在读")
                        .font(.caption)
                        .foregroundStyle(Ink.tertiary)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(speaking ? "停止朗读" : title)
    }

    private var capsuleButton: some View {
        Button {
            Haptics.tap()
            reader.toggle(text, id: id)
        } label: {
            Label(speaking ? "停止播报" : title, systemImage: speaking ? "stop.fill" : "speaker.wave.2.fill")
                .font(.footnote.weight(.semibold))
        }
        .buttonStyle(.glassCapsule(fullWidth: false))
        .accessibilityLabel(speaking ? "停止播报" : title)
    }
}

// MARK: - 设置页那一组（开关 / 语速 / 音调）

/// 设置 → 语音播报：总开关、语速、音调、试听。
/// 引擎在下面那组「AI 声音」里选；这里的语速同时作用于系统语音和豆包。
struct VoiceSettingsSection: View {
    @AppStorage(VoiceSettings.enabledKey) private var enabled = true
    @AppStorage(VoiceSettings.rateKey) private var rate = VoiceSettings.defaultRate
    @AppStorage(VoiceSettings.pitchKey) private var pitch = VoiceSettings.defaultPitch
    @AppStorage(VoiceSettings.engineKey) private var engineRaw = VoiceEngine.system.rawValue

    @State private var reader = VoiceReader.shared

    private var previewID: String { "voice.preview" }
    private var previewing: Bool { reader.isSpeaking(id: previewID) }

    private var engine: VoiceEngine { VoiceEngine(rawValue: engineRaw) ?? .system }

    /// 语速的百分比：合成器的 0…1 换算成「慢—快」更好懂
    private var ratePercent: Int {
        let span = VoiceSettings.rateRange.upperBound - VoiceSettings.rateRange.lowerBound
        let ratio = (rate - VoiceSettings.rateRange.lowerBound) / span
        return Int((ratio * 100).rounded())
    }

    var body: some View {
        Section {
            Toggle("语音播报", isOn: $enabled)
                .settingsRow()
                .onChange(of: enabled) { _, on in
                    if on {
                        Haptics.tap()
                    } else {
                        // 关掉就闭嘴，别留一段读到一半
                        reader.stop()
                    }
                }

            if enabled {
                rateRow
                    .settingsRow()

                pitchRow
                    .settingsRow()

                Button {
                    Haptics.tap()
                    reader.toggle(VoiceSettings.preview, id: previewID)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: previewing ? "stop.fill" : "play.circle")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(previewing ? Brand.color : Ink.secondary)
                            .frame(width: 20)
                            .accessibilityHidden(true)

                        Text(previewing ? "停止试听" : "试听一句")
                            .font(.subheadline)
                            .foregroundStyle(Color.primary)

                        Spacer(minLength: 8)

                        Text("用 \(engine.title)")
                            .font(.caption)
                            .foregroundStyle(Ink.tertiary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .settingsRow()
                .accessibilityLabel(previewing ? "停止试听" : "试听一句")
            }

            SettingsHint("AI 回复、晨报播报、经营分析结果都走这里选的嗓子。手动点一定出声（手机拨到静音也读）；自动播报跟着铃声开关走，静音时不出声。切页面、切后台、来电话会自动停。")
        } header: {
            Text("语音播报")
        }
    }

    // MARK: 两根滑杆

    private var rateRow: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Label("语速", systemImage: "hare")
                    .foregroundStyle(Color.primary)
                Spacer(minLength: 8)
                Text("\(ratePercent)%")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Ink.secondary)
            }
            .frame(minHeight: 44)

            Slider(value: $rate, in: VoiceSettings.rateRange) {
                Text("语速")
            } minimumValueLabel: {
                Text("慢")
                    .font(.caption2)
                    .foregroundStyle(Ink.tertiary)
            } maximumValueLabel: {
                Text("快")
                    .font(.caption2)
                    .foregroundStyle(Ink.tertiary)
            }
            .tint(.primary)
            .accessibilityLabel("语速")
            .accessibilityValue("\(ratePercent)%")
        }
    }

    private var pitchRow: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Label("音调", systemImage: "tuningfork")
                    .foregroundStyle(Color.primary)
                Spacer(minLength: 8)
                Text(String(format: "%.2f", pitch))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Ink.secondary)
            }
            .frame(minHeight: 44)

            Slider(value: $pitch, in: VoiceSettings.pitchRange) {
                Text("音调")
            } minimumValueLabel: {
                Text("低")
                    .font(.caption2)
                    .foregroundStyle(Ink.tertiary)
            } maximumValueLabel: {
                Text("高")
                    .font(.caption2)
                    .foregroundStyle(Ink.tertiary)
            }
            .tint(.primary)
            .accessibilityLabel("音调")
            .accessibilityValue(String(format: "%.2f", pitch))
        }
    }
}

// MARK: - 设置页那一组（AI 声音 / 引擎）

/// 设置 → AI 声音：系统语音 / 豆包语音二选一，豆包要 AppID、Access Token、音色 ID。
/// Token 只进钥匙串；试听走当前引擎，失败的样子和真播报时一模一样（错误码 + 说明）。
struct DoubaoSettingsSection: View {
    @AppStorage(VoiceSettings.engineKey) private var engineRaw = VoiceEngine.system.rawValue
    @AppStorage(DoubaoConfig.appIDKey) private var appID = ""
    @AppStorage(DoubaoConfig.voiceIDKey) private var voiceID = DoubaoConfig.defaultVoice
    @AppStorage(DoubaoConfig.clusterKey) private var cluster = DoubaoConfig.defaultCluster

    @State private var savedToken: String?
    @State private var draftToken = ""
    @State private var editingToken = false
    @State private var tokenMessage: String?
    @State private var reader = VoiceReader.shared

    private var engine: VoiceEngine { VoiceEngine(rawValue: engineRaw) ?? .system }
    private var previewID: String { "voice.doubao.preview" }
    private var previewing: Bool { reader.isSpeaking(id: previewID) }
    private var configured: Bool { DoubaoConfig.isConfigured }

    var body: some View {
        Section {
            engineRow
                .settingsRow()

            if engine == .doubao {
                appIDRow
                    .settingsRow()

                tokenRow
                    .settingsRow()

                voiceRow
                    .settingsRow()

                previewRow
                    .settingsRow()

                if let errorNote = reader.errorNote {
                    errorRow(errorNote)
                }
            }

            SettingsHint(engine.caption)

            if engine == .doubao {
                SettingsHint("AppID、音色 ID 走本机设置，Token 只进这台设备的钥匙串：不进源码、不进备份 JSON、不进日志，界面上只显示后 4 位。合成走 https://openspeech.bytedance.com（只发要读的那句话），账本数据不会跟着出去；断网或失败时自动用系统语音把这一段读完，错误码留在这一组里。")
            }
        } header: {
            Text("AI 声音")
        }
        .task {
            if savedToken == nil {
                savedToken = VoiceKeychain.read()
                editingToken = savedToken == nil
            }
        }
        .onChange(of: engineRaw) { _, _ in
            // 换引擎就别让上一套嗓子继续念
            reader.stop()
            Haptics.tap()
        }
    }

    // MARK: 引擎

    private var engineRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Label("引擎", systemImage: "waveform")
                    .foregroundStyle(Color.primary)

                Spacer(minLength: 8)

                Menu {
                    ForEach(VoiceEngine.allCases) { option in
                        Button {
                            engineRaw = option.rawValue
                        } label: {
                            if option == engine {
                                Label(option.title, systemImage: "checkmark")
                            } else {
                                Text(option.title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(engine.title)
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Ink.tertiary)
                    }
                }
                .accessibilityLabel("引擎，当前 \(engine.title)")
                .accessibilityHint("可切换系统语音和豆包语音")
            }
            .frame(minHeight: 44)

            Text(engine == .doubao && !configured
                 ? (DoubaoConfig.missing ?? "豆包还没配好") + "，现在会先用系统语音读"
                 : engine.caption)
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 豆包三件套

    private var appIDRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("AppID", systemImage: "app.badge")
                .foregroundStyle(Color.primary)
                .frame(minHeight: 44)

            TextField("控制台里的 AppID", text: $appID)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.numberPad)
                .font(.system(.subheadline, design: .monospaced))
                .foregroundStyle(.primary)
                .frame(minHeight: 44)
                .accessibilityLabel("AppID")
        }
    }

    private var tokenRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Label("Access Token", systemImage: "key")
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if let savedToken, !editingToken {
                    Text("后 4 位 \(VoiceKeychain.last4(savedToken))")
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundStyle(Ink.secondary)

                    Button("更换") {
                        editingToken = true
                        draftToken = ""
                        tokenMessage = nil
                    }
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                }
            }
            .frame(minHeight: 44)

            if editingToken || savedToken == nil {
                HStack(spacing: 12) {
                    SecureField("粘贴 Token，存进本机钥匙串", text: $draftToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.subheadline, design: .monospaced))
                        .frame(minHeight: 44)
                        .accessibilityLabel("Access Token")

                    Button("保存") { commitToken() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .disabled(draftToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if savedToken != nil {
                        Button("取消") {
                            editingToken = false
                            draftToken = ""
                            tokenMessage = nil
                        }
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                    }
                }
            } else {
                Button("清除 Token") {
                    clearToken()
                }
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .frame(minHeight: 32)
            }

            if let tokenMessage {
                Text(tokenMessage)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var voiceRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Text("音色 ID")
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if voiceID != DoubaoConfig.defaultVoice {
                    Button("用默认") { voiceID = DoubaoConfig.defaultVoice }
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                        .accessibilityLabel("音色 ID 恢复默认")
                }
            }
            .frame(minHeight: 44)

            TextField(DoubaoConfig.defaultVoice, text: $voiceID)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(.subheadline, design: .monospaced))
                .foregroundStyle(.primary)
                .frame(minHeight: 44)
                .accessibilityLabel("音色 ID")
        }
    }

    private var previewRow: some View {
        Button {
            Haptics.tap()
            reader.toggle(VoiceSettings.preview, id: previewID)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: previewing ? "stop.fill" : "play.circle")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(previewing ? Brand.color : Ink.secondary)
                    .frame(width: 20)
                    .accessibilityHidden(true)

                Text(previewing ? "停止试听" : "试听一句")
                    .font(.subheadline)
                    .foregroundStyle(Color.primary)

                Spacer(minLength: 8)

                Text(configured ? "豆包语音" : "还没配全")
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(previewing ? "停止试听" : "试听一句")
    }

    /// 豆包失败的样子：码 + 对方原话 + 往哪儿看。红色只给这一处真正的错误。
    private func errorRow(_ note: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Warning.color)
                .accessibilityHidden(true)

            Text(note)
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: 存 Token

    private func commitToken() {
        let trimmed = draftToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        guard VoiceKeychain.save(trimmed) else {
            tokenMessage = "没写进钥匙串，再试一次。"
            Haptics.error()
            return
        }

        savedToken = trimmed
        draftToken = ""
        editingToken = false
        tokenMessage = "已存进本机钥匙串，备份里不会有它。"
        Haptics.success()
    }

    private func clearToken() {
        VoiceKeychain.delete()
        savedToken = nil
        draftToken = ""
        editingToken = true
        tokenMessage = "已清除。"
        Haptics.warning()
    }
}
