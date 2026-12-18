import SwiftUI
import SwiftData
import UIKit
import UserNotifications

enum SodaCopy {
    static let localOnly = "未授权发送，本次仅使用本机功能。"
    static let secureURL = "请填写有效的 HTTPS 服务地址。"
    static let offline = "未连接网络，可使用本机功能。"
    static let draft = "保存失败，草稿已保留。"
    static let blocked = "金额已隐藏，请先在应用内恢复显示。"
}

private final class BlockRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum PrivateTransport {
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.urlCredentialStorage = nil
        return URLSession(configuration: config, delegate: BlockRedirects(), delegateQueue: nil)
    }()
    static func allowed(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host?.isEmpty == false &&
        url.user == nil && url.password == nil && url.fragment == nil && url.query == nil
    }
    @MainActor private static var container: ModelContainer?
    @MainActor static func bind(_ value: ModelContainer) { container = value }

    // Only inspect the local directory to redact the text; never serialize a roster.
    @MainActor static func prepare(_ source: String, to url: URL, purpose: String,
                                   credential: String? = nil, search: Bool = false) async -> String? {
        guard !Task.isCancelled, !Privacy.isHidden, let container,
              allowed(url), let host = url.host else { return nil }
        let db = ModelContext(container)
        db.autosaveEnabled = false
        guard let customers = try? db.fetch(FetchDescriptor<Customer>()),
              let deliveries = try? db.fetch(FetchDescriptor<Delivery>()) else { return nil }
        var words = Set<String>()
        for c in customers { words.formUnion([c.name, c.nameLine, c.phone ?? "", c.addressLine ?? ""]) }
        for d in deliveries { words.formUnion([d.guestName, d.address, d.phone]) }
        for key in [credential, AIKeychain.read(), DoubaoConfig.token] {
            if let key, !key.isEmpty { words.insert(key) }
        }
        let outgoing = redact(source, words: words)
        guard !outgoing.isEmpty else { return nil }
        let authorized = await ConsentPrompt.ask(host: host + (url.port.map { ":\($0)" } ?? ""),
            purpose: purpose, text: outgoing, key: !search)
        guard authorized, !Task.isCancelled, !Privacy.isHidden else { return nil }
        return outgoing
    }
    static func redact(_ source: String, words: Set<String>) -> String {
        var text = source
        for word in words.filter({ !$0.isEmpty }).sorted(by: { $0.count > $1.count }) {
            text = text.replacingOccurrences(of: word, with: "〔已隐藏〕", options: .caseInsensitive)
        }
        for pattern in [#"(?i)(?:sk-|bearer\s+)[a-z0-9_./+=-]+"#,
                        #"[a-zA-Z0-9_.+-]+@[a-zA-Z0-9_.-]+\.[a-zA-Z]+"#,
                        #"\+?\d(?:[ -]?\d){6,}"#,
                        #"(?:收件人|联系人|姓名|地址|住址|电话|密钥|密码)[：: ]*[^\n，,；;]+"#,
                        #"[\p{Han}]{2,}(?:街道|路|巷|街|小区|村)\d+号[^\s，,]*"#] {
            text = text.replacingOccurrences(of: pattern, with: "〔已隐藏〕", options: .regularExpression)
        }
        return text
    }
    @MainActor static func confirmKey(_ url: URL, purpose: String) async -> Bool {
        guard allowed(url), let host = url.host, !Task.isCancelled else { return false }
        let ok = await ConsentPrompt.ask(host: host + (url.port.map { ":\($0)" } ?? ""),
                                          purpose: purpose, text: "只发送验证请求，不附带账目。", key: true)
        return ok && !Task.isCancelled
    }
}

@MainActor private enum ConsentPrompt {
    static var presenting = false
    static func ask(host: String, purpose: String, text: String, key: Bool) async -> Bool {
        guard !presenting, UIApplication.shared.applicationState == .active,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
              var top = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return false }
        while let next = top.presentedViewController { top = next }
        guard top.viewIfLoaded?.window != nil, !top.isBeingDismissed, !(top is UIAlertController) else { return false }
        presenting = true
        defer { presenting = false }
        let note = key ? "会使用该服务的密钥。请核对接收方，确认下方内容可发送。" : "请确认下方内容可发送。"
        let prompt = UIAlertController(title: purpose + " · " + host, message: note + "\n\n" + text, preferredStyle: .alert)
        var choice: Bool?
        prompt.addAction(UIAlertAction(title: "取消发送", style: .cancel) { _ in choice = false })
        prompt.addAction(UIAlertAction(title: "仅本次允许", style: .default) { _ in choice = true })
        top.present(prompt, animated: true)
        let timeout = ContinuousClock.now.advanced(by: .seconds(120))
        while choice == nil && !Task.isCancelled && ContinuousClock.now < timeout &&
                UIApplication.shared.applicationState == .active {
            try? await Task.sleep(for: .milliseconds(120))
        }
        if choice == nil { prompt.dismiss(animated: false) }
        return choice == true && UIApplication.shared.applicationState == .active
    }
}

@MainActor enum NoticePrivacy {
    static func migrate() async {
        let key = "soda.notifications.generic.v35"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let center = UNUserNotificationCenter.current()
        center.removeAllDeliveredNotifications()
        let old = await center.pendingNotificationRequests()
        var ok = true
        for request in old {
            let content = UNMutableNotificationContent()
            content.title = Soda.name
            content.body = "有一条提醒，请打开查看。"
            content.sound = request.content.sound
            do {
                try await center.add(UNNotificationRequest(identifier: request.identifier, content: content, trigger: request.trigger))
            } catch {
                ok = false
                center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
                AlertPresenter.present(title: "提醒未能更新", message: "已移除无法隐藏内容的旧通知，请在应用内核对提醒。")
            }
        }
        if ok { UserDefaults.standard.set(true, forKey: key) }
    }
}

struct PrivacyCurtain: ViewModifier {
    @Environment(\.scenePhase) private var phase
    @State private var cover: UIView?
    func body(content: Content) -> some View {
        content.onChange(of: phase) { _, value in
            if value == .active {
                cover?.removeFromSuperview(); cover = nil
            } else if cover == nil {
                VoiceReader.shared.stop()
                guard let win = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                    .flatMap({ $0.windows }).first(where: { $0.isKeyWindow }) else { return }
                let view = UIView(frame: win.bounds)
                view.isUserInteractionEnabled = false
                view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                view.backgroundColor = .systemBackground
                win.addSubview(view)
                cover = view
            }
        }
    }
}
