import Foundation
import Security

// MARK: - Key 变更通知（只用于刷新设置首页那一行「已配置 / 还没填 Key」）

extension Notification.Name {
    static let aiKeyDidChange = Notification.Name("soda.ai.keyDidChange")
}

// MARK: - 服务商

/// 只做「配置」：这一版不把请求接进解析流程，解析仍在本地跑。
/// 服务商、地址、模型名都不是秘密，走 UserDefaults；只有 Key 进钥匙串。
enum AIProvider: String, CaseIterable, Identifiable {
    case deepseek
    case openai
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .deepseek: "DeepSeek"
        case .openai: "OpenAI"
        case .custom: "自定义（OpenAI 兼容）"
        }
    }

    /// 选完服务商自动填的接口地址（自定义留空，让用户自己贴）
    var defaultBase: String {
        switch self {
        case .deepseek: "https://api.deepseek.com"
        case .openai: "https://api.openai.com/v1"
        case .custom: ""
        }
    }

    var defaultModel: String {
        switch self {
        case .deepseek: "deepseek-flash"
        case .openai: "gpt-4o-mini"
        case .custom: ""
        }
    }

    var note: String {
        switch self {
        case .deepseek:
            "DeepSeek 官方接口：https://api.deepseek.com，默认填 deepseek-flash；存好 Key 会自动拉一次模型列表，拉到的名字可以直接点选。"
        case .openai:
            "OpenAI 官方接口要带 /v1，模型名常用 gpt-4o-mini、gpt-4.1-mini。"
        case .custom:
            "任何 OpenAI 兼容的服务都行（智谱、月之暗面、通义、本地网关……）：填它的根地址，结尾带不带 /v1 都按上面写的那段。"
        }
    }
}

// MARK: - Key 的钥匙串

/// API Key 只存在这台设备的钥匙串里：
/// - `ThisDeviceOnly`：不同步到 iCloud 钥匙串，也不进 iTunes/iCloud 的加密备份；
/// - 不写进 UserDefaults、不写进源码、不写进 App 自己的备份 JSON（那份只导数据表）；
/// - 界面上永远只显示后 4 位。
enum AIKeychain {
    /// 服务名固定写死：不要改成 Bundle 名，换包名不该把用户填的 Key 弄丢
    private static let service = "xiaozhangfang.prototype.ai"
    private static let account = "apiKey"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    /// 读出来给「测试连接」用。界面上不显示原文，只显示 `last4`。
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
    static func save(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return delete() }

        let data = Data(trimmed.utf8)

        // 先试更新：同一条目已存在时 Add 会返回 errSecDuplicateItem
        let updated = SecItemUpdate(
            baseQuery as CFDictionary,
            [kSecValueData as String: data] as CFDictionary
        )
        if updated == errSecSuccess { return true }
        guard updated == errSecItemNotFound else { return false }

        var add = baseQuery
        add[kSecValueData as String] = data
        // 只在本机可用：换机、恢复备份都带不走
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        // 明确不进 iCloud 钥匙串
        add[kSecAttrSynchronizable as String] = kCFBooleanFalse as Any
        add[kSecAttrLabel as String] = "\(Soda.name) · AI 接口 Key"

        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    static func delete() -> Bool {
        let status = SecItemDelete(baseQuery as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    /// 界面上只露这一段
    static func last4(_ key: String) -> String {
        String(key.trimmingCharacters(in: .whitespacesAndNewlines).suffix(4))
    }
}

// MARK: - 测试连接

/// 连一下 `{接口地址}/models`：不花 token、不看余额，只回答三件事——
/// 地址通不通、Key 认不认、模型名在不在列表里。
struct AIProbeResult {
    var ok: Bool
    var message: String
}

enum AIConnection {
    static let timeout: TimeInterval = 15

    /// 把用户填的各种写法收敛成 `{根地址}/{path}`：
    /// 去掉尾部斜杠、去掉误粘进来的 `/chat/completions`。
    static func endpoint(base: String, path: String) -> URL? {
        var text = base.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        for tail in ["/chat/completions", "/completions"] where text.hasSuffix(tail) {
            text.removeLast(tail.count)
            while text.hasSuffix("/") { text.removeLast() }
        }
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        guard let url = URL(string: text + "/" + path), PrivateTransport.allowed(url) else { return nil }
        return url
    }

    /// 查模型列表用
    static func modelsEndpoint(base: String) -> URL? {
        endpoint(base: base, path: "models")
    }

    /// 拉一次模型列表（存好 Key 之后自动跑，让模型名能点选）
    struct ModelFetch {
        var models: [String] = []
        var error: String?
        var ok: Bool { error == nil && !models.isEmpty }
    }

    static func fetchModels(base: String, key: String) async -> ModelFetch {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return ModelFetch(error: "还没存 Key") }
        guard let url = modelsEndpoint(base: base) else {
            return ModelFetch(error: "接口地址不像一个网址，先改地址")
        }

        guard await PrivateTransport.confirmKey(url, purpose: "获取模型列表") else { return ModelFetch(error: SodaCopy.localOnly) }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "GET"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await PrivateTransport.session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return ModelFetch(error: "对方返回的不是 HTTP 响应")
            }
            switch http.statusCode {
            case 200..<300:
                let ids = modelIDs(from: data)
                if ids.isEmpty { return ModelFetch(error: "这个服务没返回可用模型名，手动填吧") }
                return ModelFetch(models: ids)
            case 401, 403:
                return ModelFetch(error: "Key 没被认（HTTP \(http.statusCode)）")
            case 404:
                return ModelFetch(error: "地址上没有 /models（HTTP 404），多半漏了 /v1")
            case 429:
                return ModelFetch(error: "被限流了（HTTP 429），过会儿再拉")
            default:
                return ModelFetch(error: "拉列表失败（HTTP \(http.statusCode)）")
            }
        } catch let error as URLError {
            return ModelFetch(error: message(for: error))
        } catch {
            return ModelFetch(error: "连不上：\(error.localizedDescription)")
        }
    }

    static func probe(base: String, model: String, key: String) async -> AIProbeResult {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            return AIProbeResult(ok: false, message: "还没填 API Key。")
        }
        guard let url = modelsEndpoint(base: base) else {
            return AIProbeResult(ok: false, message: "接口地址不像一个网址：要以 https:// 开头，例如 https://api.deepseek.com。")
        }

        guard await PrivateTransport.confirmKey(url, purpose: "测试 AI 服务") else { return AIProbeResult(ok: false, message: SodaCopy.localOnly) }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "GET"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await PrivateTransport.session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return AIProbeResult(ok: false, message: "对方返回的不是 HTTP 响应，地址可能填错了。")
            }

            switch http.statusCode {
            case 200..<300:
                let models = modelIDs(from: data)
                let wanted = model.trimmingCharacters(in: .whitespacesAndNewlines)
                if models.isEmpty {
                    return AIProbeResult(ok: true, message: "连上了，Key 可用（这个服务没返回模型列表）。")
                }
                if wanted.isEmpty {
                    return AIProbeResult(ok: true, message: "连上了，Key 可用。模型名还空着，从这几个里挑：\(samples(models))")
                }
                if models.contains(wanted) {
                    return AIProbeResult(ok: true, message: "连上了，Key 可用，模型「\(wanted)」在列表里。")
                }
                return AIProbeResult(
                    ok: true,
                    message: "连上了，Key 可用，但列表里没有「\(wanted)」。可能的名字：\(samples(models))"
                )

            case 401, 403:
                return AIProbeResult(ok: false, message: "地址通了，Key 没被认（HTTP \(http.statusCode)）：检查是不是粘漏了字符、或这个 Key 没开权限。")
            case 404:
                return AIProbeResult(ok: false, message: "这个地址上没有 /models（HTTP 404）：接口地址很可能漏了 /v1，或者多写了一段路径。")
            case 429:
                return AIProbeResult(ok: false, message: "被限流了（HTTP 429）：Key 可能是好的，等一分钟再试。")
            case 400..<500:
                return AIProbeResult(ok: false, message: "对方说请求不对（HTTP \(http.statusCode)）：地址或 Key 的格式再核一下。")
            default:
                return AIProbeResult(ok: false, message: "对方服务端出问题（HTTP \(http.statusCode)）：不是你的配置问题，过会儿再试。")
            }
        } catch let error as URLError {
            return AIProbeResult(ok: false, message: message(for: error))
        } catch {
            return AIProbeResult(ok: false, message: "连不上：\(error.localizedDescription)")
        }
    }

    /// 只取 id，别的字段一概不碰：各家实现的 /models 长得都不一样
    private static func modelIDs(from data: Data) -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        for key in ["data", "models"] {
            if let list = root[key] as? [[String: Any]] {
                let ids = list.compactMap { $0["id"] as? String }.filter { !$0.isEmpty }
                if !ids.isEmpty { return ids.sorted() }
            }
        }
        return []
    }

    private static func samples(_ models: [String]) -> String {
        models.prefix(4).joined(separator: "、")
    }

    private static func message(for error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet:
            return "这台设备现在没网。连上 Wi-Fi 或流量再试。"
        case .timedOut:
            return "连接超时：地址可能不对，或者网络被挡住了。"
        case .cannotFindHost:
            return "找不到这个域名：接口地址里的主机名写错了。"
        case .cannotConnectToHost:
            return "域名在，但连不上（端口不通或防火墙拦了）。"
        case .secureConnectionFailed, .serverCertificateUntrusted:
            return "https 握手没过：证书有问题，或者这个地址其实不支持 https。"
        case .appTransportSecurityRequiresSecureConnection:
            return "系统只让连 https 地址；http 只有本机网关能用。"
        case .networkConnectionLost:
            return "连接中途断了，再试一次。"
        default:
            return "连不上：\(error.localizedDescription)"
        }
    }
}
