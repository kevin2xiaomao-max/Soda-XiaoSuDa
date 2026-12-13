import Foundation

// MARK: - 读配置

/// 一次解析要用的配置（Provider/地址/模型名在 UserDefaults，Key 只在钥匙串里）
struct AISettingsSnapshot {
    var provider: AIProvider
    var base: String
    var model: String
    var key: String?

    static func load(_ defaults: UserDefaults = .standard) -> AISettingsSnapshot {
        let raw = defaults.string(forKey: "aiProvider") ?? AIProvider.deepseek.rawValue
        let provider = AIProvider(rawValue: raw) ?? .deepseek
        // 设置页用的是 @AppStorage 的「默认值」：用户没改过时 UserDefaults 里压根没这个键。
        // 这里必须跟着服务商的默认值走，否则会误报「没填接口地址」。
        let base = (defaults.string(forKey: "aiBaseURL") ?? provider.defaultBase)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let model = (defaults.string(forKey: "aiModel") ?? provider.defaultModel)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return AISettingsSnapshot(provider: provider, base: base, model: model, key: AIKeychain.read())
    }

    /// 三样齐了才值得发请求
    var missing: String? {
        if (key ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "没填 API Key" }
        if base.isEmpty { return "没填接口地址" }
        if model.isEmpty { return "没填模型名" }
        return nil
    }

    var ready: Bool { missing == nil }
}

// MARK: - 什么时候该问 AI

/// 规则「拿不准」的三种情形。只有这里返回非 nil 才会发请求，
/// 规则自己认得准的句子一个 token 都不花。
enum AIGap: Equatable {
    /// 句子里有数，但规则认不出这一笔该怎么记
    case noAmount(String)
    /// 类型认出来了，分类掉进「其他」
    case unclearCategory(String)
    /// 一句话里有多件事，规则只能靠切词，容易切歪
    case compound(Int)

    var short: String {
        switch self {
        case .noAmount: "这句里的钱数规则拿不准"
        case .unclearCategory: "分类认不准"
        case .compound(let count): "一句话里有 \(count) 件事"
        }
    }
}

enum AIGate {
    /// 返回 nil = 本地规则够用，不用花钱
    static func gap(in input: String) -> AIGap? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        let clauses = AIEngine.split(text)
        if clauses.count > 1 { return .compound(clauses.count) }

        for clause in clauses {
            guard let parsed = VoiceEntryParser.parse(clause) else {
                // 认出了数却落不了账，才算「无金额」；
                // 整句一个数都没有的多半是待办（「明天送货给张三」），不送出去花钱
                if VoiceEntryParser.firstAmount(in: clause) != nil {
                    return .noAmount(clause)
                }
                continue
            }
            if parsed.category == "其他" { return .unclearCategory(clause) }
        }
        return nil
    }
}

// MARK: - AI 回来的那一条

/// 模型读出来的一笔账（纯值，不碰 SwiftData）
struct AIEntryItem: Equatable {
    var isExpense: Bool
    var amount: Double
    var category: String
    var customerName: String?
    var paid: Double
    var isSettled: Bool
    var note: String
}

enum AIEntryOutcome {
    /// 读出来了（至少一条）
    case ready([AIEntryItem], model: String)
    /// 没用上：没配置、网络、看不懂……总之退回本地规则
    case unusable(String)
}

// MARK: - 真正发请求

enum AIEntryService {
    static let timeout: TimeInterval = 30
    /// 语音输入最多也就一两百字，太长的直接截断，省 token
    static let maxChars = 500
    /// 金额上限：小店一年也到不了这个数，超了多半是模型读错
    static let maxAmount: Double = 9_999_999

    private struct Failure: Error {
        let text: String
        let status: Int
    }

    // MARK: 入口

    static func parse(
        text: String,
        roster: [String],
        gap: AIGap,
        config: AISettingsSnapshot
    ) async -> AIEntryOutcome {
        if let missing = config.missing { return .unusable(missing) }
        guard let key = config.key else { return .unusable("没填 API Key") }
        guard let url = AIConnection.endpoint(base: config.base, path: "chat/completions") else {
            return .unusable("接口地址不像一个网址")
        }

        let snippet = String(text.prefix(maxChars))
        let system = systemPrompt
        let user = userPrompt(text: snippet, roster: roster, gap: gap)

        var problem = "AI 这次没用上"
        // 有些兼容服务不认 response_format：400 时去掉它再试一次
        for jsonMode in [true, false] {
            do {
                let content = try await chat(
                    url: url,
                    key: key,
                    model: config.model,
                    system: system,
                    user: user,
                    jsonMode: jsonMode
                )
                guard let items = items(fromContent: content) else {
                    // 回来的不是 JSON：重试也没意义，直接退回规则
                    return .unusable("AI 回了看不懂的内容")
                }
                if items.isEmpty { return .unusable("AI 说这句里没有可记的钱") }
                return .ready(items, model: config.model)
            } catch let failure as Failure {
                problem = failure.text
                if failure.status == 400, jsonMode { continue }
                break
            } catch let error as URLError {
                problem = urlMessage(error)
                break
            } catch {
                problem = "连不上：\(error.localizedDescription)"
                break
            }
        }
        return .unusable(problem)
    }

    // MARK: 请求

    private static func chat(
        url: URL,
        key: String,
        model: String,
        system: String,
        user: String,
        jsonMode: Bool
    ) async throws -> String {
        var body: [String: Any] = [
            "model": model,
            "temperature": 0,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ]
        ]
        if jsonMode { body["response_format"] = ["type": "json_object"] }

        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        // 花了一次 token：顺手让余额那行数字跟着变
        AIUsage.note()
        guard let http = response as? HTTPURLResponse else {
            throw Failure(text: "对方返回的不是 HTTP 响应", status: 0)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw Failure(text: describe(status: http.statusCode), status: http.statusCode)
        }
        return try messageContent(from: data)
    }

    private static func describe(status: Int) -> String {
        switch status {
        case 401, 403:
            return "Key 没被认（HTTP \(status)）：到设置页核一下 API Key"
        case 402:
            return "这个 Key 余额不够了（HTTP 402）"
        case 404:
            return "接口地址上没有这个接口（HTTP 404）：多半漏了 /v1"
        case 429:
            return "被限流了（HTTP 429）：等一会儿再点"
        case 400..<500:
            return "请求被拒（HTTP \(status)）：模型名或地址再核一下"
        default:
            return "对方服务端出问题（HTTP \(status)）"
        }
    }

    /// `choices[0].message.content`
    private static func messageContent(from data: Data) throws -> String {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = root["choices"] as? [[String: Any]],
            let first = choices.first,
            let message = first["message"] as? [String: Any]
        else {
            throw Failure(text: "AI 回的不像标准回复", status: 0)
        }
        if let text = message["content"] as? String { return text }
        // 少数实现把 content 拆成段落
        if let parts = message["content"] as? [[String: Any]] {
            let joined = parts.compactMap { $0["text"] as? String }.joined()
            if !joined.isEmpty { return joined }
        }
        throw Failure(text: "AI 回了空内容", status: 0)
    }

    // MARK: 解析模型给的 JSON

    /// 解析不了返回 nil；解析成功但一条都不合格返回 []
    static func items(fromContent content: String) -> [AIEntryItem]? {
        let cleaned = stripFences(content)
        guard let data = cleaned.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data)
        else { return nil }

        let rows: [[String: Any]]
        if let list = root as? [[String: Any]] {
            rows = list
        } else if let dict = root as? [String: Any] {
            if let list = dict["items"] as? [[String: Any]] {
                rows = list
            } else if dict["amount"] != nil || dict["type"] != nil {
                rows = [dict]
            } else {
                return []
            }
        } else {
            return nil
        }

        return rows.compactMap(makeItem)
    }

    /// 去掉 ```json 包一层的情况，再抠出最外层的对象/数组
    private static func stripFences(_ content: String) -> String {
        var text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: firstNewline)...])
            }
            if let fence = text.range(of: "```", options: .backwards) {
                text = String(text[text.startIndex..<fence.lowerBound])
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // 前后可能还挂了「好的，这是结果：」这类话
        if let start = text.firstIndex(where: { $0 == "{" || $0 == "[" }) {
            let closing: Character = text[start] == "{" ? "}" : "]"
            if let end = text.lastIndex(of: closing), end > start {
                text = String(text[start...end])
            }
        }
        return text
    }

    private static func makeItem(_ row: [String: Any]) -> AIEntryItem? {
        // 类型：认英文，也认模型自作主张写的中文
        let typeText = (row["type"] as? String ?? "").lowercased()
        let isExpense: Bool
        if ["expense", "spend", "out", "支出", "支出项", "花销", "付款"].contains(typeText) {
            isExpense = true
        } else if ["income", "receive", "in", "收入", "收款", "进账", "货款"].contains(typeText) {
            isExpense = false
        } else {
            return nil // 类型都不给，这张卡没法摆
        }

        // 金额：只认正数，字符串数字也顺手认
        let amount: Double
        if let value = row["amount"] as? Double {
            amount = value
        } else if let value = row["amount"] as? Int {
            amount = Double(value)
        } else if let text = row["amount"] as? String,
                  let value = Double(text.replacingOccurrences(of: ",", with: "")) {
            amount = value
        } else {
            return nil
        }
        guard amount > 0, amount.isFinite, amount <= maxAmount else { return nil }

        // 已付：负数当 0，超过总额按总额（拆账那套自己会收口）
        var paid: Double = 0
        if let value = row["paid"] as? Double {
            paid = value
        } else if let value = row["paid"] as? Int {
            paid = Double(value)
        } else if let text = row["paid"] as? String, let value = Double(text) {
            paid = value
        }
        if !paid.isFinite || paid < 0 { paid = 0 }
        if paid > amount { paid = amount }

        // 收没收：模型没写就按「全额收到」算，别悄悄把人记成欠款
        var settled = true
        if let value = row["settled"] as? Bool {
            settled = value
        } else if let text = row["settled"] as? String {
            settled = !["false", "no", "0", "未收", "欠"].contains(text.lowercased())
        }

        let rawCustomer = (row["customer"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let note = (row["note"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        return AIEntryItem(
            isExpense: isExpense,
            amount: amount,
            category: category(row["category"] as? String, isExpense: isExpense),
            customerName: rawCustomer.isEmpty ? nil : rawCustomer,
            paid: paid,
            isSettled: isExpense ? true : settled,
            note: note
        )
    }

    /// 模型给的分类必须落在 App 自己的那两份清单里，否则一律「其他」
    private static func category(_ raw: String?, isExpense: Bool) -> String {
        let options = Categories.list(isExpense: isExpense)
        let fallback = "其他"
        guard let raw else { return fallback }
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return fallback }
        if options.contains(name) { return name }
        if let hit = options.first(where: { !$0.isEmpty && $0 != fallback && (name.contains($0) || $0.contains(name)) }) {
            return hit
        }
        return fallback
    }

    // MARK: 提示词

    /// 只说规则、不说客套：温度 0 + JSON 模式，让模型只干一件事
    static let systemPrompt = """
    你是「\(Soda.name)」的记账解析器。用户是小店老板，说的是普通话口语。把用户这句话拆成若干条已经发生的钱，只输出 JSON：
    {"items":[{"type":"income|expense","amount":96,"customer":"张三","category":"货款","paid":0,"settled":true,"note":"原话片段"}]}
    规则：
    1. 只记已经发生的收付款。「明天送货」「周五盘点」「给李四打电话」这类待办不要输出；一条都没有就输出 {"items":[]}。
    2. 一句里有多笔钱就输出多条，顺序按原话。
    3. 没提到钱数的那条不要输出。
    4. type：income 是客户给钱（货款、结账、收款）；expense 是本店花钱（进货、房租、水电、运费、工资、吃饭、打车、买东西）。
    5. amount 只写数字，单位元；「一千二」=1200，「1.2万」=12000，「4万2800」=42800。
    6. category 只能是这两组里的一个——支出：进货、房租、水电、运费、人工、餐饮、交通、购物、其他；收款：货款、工资、奖金、红包、其他。
    7. paid 是客户当场已经付了多少，没提就写 0；settled 是这笔钱已经到手/付清填 true，「欠着」「还没收」「过几天给」填 false。
    8. customer 只填原话里出现的名字，没有就写空字符串。
    9. note 写这一条对应的原话片段，方便老板核对。
    只输出 JSON，不要解释、不要代码块。
    """

    static func userPrompt(text: String, roster: [String], gap: AIGap) -> String {
        var lines: [String] = []
        if !roster.isEmpty {
            // 给一份名单只是帮它把名字写准，名单不带任何账目信息
            lines.append("本店客户（名字以这里为准，认得出就用原名，认不出就留空）：" + roster.prefix(40).joined(separator: "、"))
        }
        lines.append("规则解析卡在：\(gap.short)。")
        lines.append("要解析的话：" + text)
        return lines.joined(separator: "\n")
    }

    private static func urlMessage(_ error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet: return "这台设备现在没网"
        case .timedOut: return "AI 超时没回"
        case .cannotFindHost: return "找不到接口域名"
        case .cannotConnectToHost: return "连不上接口"
        case .secureConnectionFailed, .serverCertificateUntrusted: return "https 握手没过"
        case .appTransportSecurityRequiresSecureConnection: return "系统只让连 https"
        case .networkConnectionLost: return "网络中途断了"
        default: return "连不上：\(error.localizedDescription)"
        }
    }
}

// MARK: - AI 结果 → 确认卡

enum AIEntryFactory {
    /// 把读出来的一笔笔账摆成确认卡。
    /// 客户名先按名单认（认不出就留空），备注拿原话片段，卡上的东西用户都能改。
    static func cards(
        items: [AIEntryItem],
        customers: [Customer],
        keep todos: [AICard]
    ) -> [AICard] {
        var result: [AICard] = []

        for item in items {
            let spoken = item.note
            // 先按原话找客户，再按模型报的名字找，都不行就当散客
            let fromNote = spoken.isEmpty ? nil : CustomerMatcher.match(spoken, in: customers)
            let explicit = item.customerName.flatMap { name in
                customers.first { $0.name == name }
                    ?? customers.first { $0.nameLine == name }
                    ?? CustomerMatcher.match(name, in: customers)
            }

            result.append(
                AICard(
                    kind: .entry,
                    amountText: item.amount.plainAmount,
                    paidText: item.paid > 0 ? item.paid.plainAmount : "",
                    isExpense: item.isExpense,
                    category: item.category,
                    note: spoken,
                    customerName: (explicit ?? fromNote)?.name,
                    isSettled: item.isSettled,
                    origin: .ai
                )
            )
        }

        // 待办还是本地规则认的（AI 这一步只管钱）：原样留着，别把用户的待办吞了
        result.append(contentsOf: todos.filter { $0.kind == .todo })
        return result
    }
}
