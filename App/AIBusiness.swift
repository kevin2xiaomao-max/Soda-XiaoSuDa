import Foundation

// MARK: - 脱敏汇总

/// 近 30 天的经营汇总：**发出去之前就已经脱敏**——
/// 客户只留代号（客户A/B/C），不带店名、电话、地址，也不带任何备注原文。
struct BusinessDigest {
    struct DebtRow {
        let code: String
        let amount: Double
        let count: Int
        /// 这一家里最久的那笔逾期了多少天；没逾期就是 nil
        let oldestOverdue: Int?
    }

    struct CategoryRow {
        let name: String
        let amount: Double
    }

    struct DayRow {
        let label: String
        let income: Double
    }

    var days: Int = 30
    var scope: String?
    var scopeTitle: String { scope ?? "近 30 天" }
    var todayIncome = 0.0
    var todayExpense = 0.0
    var income: Double = 0
    var expense: Double = 0
    var settledIncome: Double = 0
    var outstanding: Double = 0
    var overdueCount: Int = 0
    var overdueTotal: Double = 0

    var yesterdayIncome: Double = 0
    var yesterdayExpense: Double = 0
    var yesterdayCount: Int = 0

    var week: [DayRow] = []
    var topCategories: [CategoryRow] = []
    var debts: [DebtRow] = []
    var biggestExpense: (category: String, amount: Double, daysAgo: Int)?

    var isEmpty: Bool { income == 0 && expense == 0 && outstanding == 0 }

    /// 拼给 AI 看的那段（也是界面上「发了什么出去」的预览，可以逐字核对）
    var prompt: String {
        var lines: [String] = []
        lines.append("\(scopeTitle)汇总（已脱敏：客户只用代号，没有店名、电话、地址）")
        lines.append("- 交易总额（含待收）\(Money.text(income))，收入仅指已收 \(Money.text(settledIncome))，未收 \(Money.text(outstanding))")
        lines.append("- 支出 \(Money.text(expense))")
        if scope == nil {
            lines.append("- 昨天：收款 \(Money.text(yesterdayIncome))、支出 \(Money.text(yesterdayExpense))、记账 \(yesterdayCount) 笔")
        }

        if !week.isEmpty {
            let text = week.map { "\($0.label) \(Money.text($0.income))" }.joined(separator: "；")
            lines.append("- 区间末段收款：" + text)
        }
        if !topCategories.isEmpty {
            let text = topCategories.map { "\($0.name) \(Money.text($0.amount))" }.joined(separator: "、")
            lines.append("- 支出前三：" + text)
        }
        if debts.isEmpty {
            lines.append("- 没有未收的钱")
        } else {
            let text = debts.prefix(4).map { row -> String in
                var piece = "\(row.code) \(Money.text(row.amount))（\(row.count) 笔"
                if let overdue = row.oldestOverdue { piece += "，逾期 \(overdue) 天" }
                piece += "）"
                return piece
            }.joined(separator: "、")
            lines.append("- 待收：\(overdueCount) 笔逾期，共 \(Money.text(overdueTotal))；明细：" + text)
        }
        if let big = biggestExpense {
            lines.append("- 单笔最大支出：\(big.category) \(Money.text(big.amount))（\(big.daysAgo) 天前）")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: 从账本算

    static func build(entries: [LedgerEntry], now: Date = .now, calendar: Calendar = .current,
                      interval: Range<Date>? = nil) -> BusinessDigest {
        let start = interval?.lowerBound ?? calendar.startOfDay(for: calendar.date(byAdding: .day, value: -29, to: now) ?? now)
        let recent = entries.filter { row in
            if let interval { return interval.contains(row.date) }
            return row.date >= start && row.date <= now
        }

        let incomeEntries = recent.filter { !$0.isExpense }
        let expenseEntries = recent.filter(\.isExpense)

        var digest = BusinessDigest()
        if let interval {
            let end = interval.upperBound.addingTimeInterval(-1)
            digest.days = max(1, calendar.dateComponents([.day], from: start, to: interval.upperBound).day ?? 1)
            digest.scope = start.formatted(date: .abbreviated, time: .omitted) + " 至 " + end.formatted(date: .abbreviated, time: .omitted)
        }
        for row in recent where calendar.isDate(row.date, inSameDayAs: now) {
            if row.isExpense { digest.todayExpense += row.amount }
            else if row.isSettled { digest.todayIncome += row.amount }
        }
        digest.income = incomeEntries.reduce(0) { $0 + $1.amount }
        digest.expense = expenseEntries.reduce(0) { $0 + $1.amount }
        digest.settledIncome = incomeEntries.filter(\.isSettled).reduce(0) { $0 + $1.amount }

        let unpaid = incomeEntries.filter { !$0.isSettled }
        digest.outstanding = unpaid.reduce(0) { $0 + $1.amount }
        digest.overdueCount = unpaid.filter { $0.overdueDays != nil }.count
        digest.overdueTotal = unpaid.filter { $0.overdueDays != nil }.reduce(0) { $0 + $1.amount }

        let yesterday = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -1, to: now) ?? now)
        let yEntries = recent.filter { calendar.isDate($0.date, inSameDayAs: yesterday) }
        digest.yesterdayIncome = yEntries.filter { !$0.isExpense && $0.isSettled }.reduce(0) { $0 + $1.amount }
        digest.yesterdayExpense = yEntries.filter(\.isExpense).reduce(0) { $0 + $1.amount }
        digest.yesterdayCount = yEntries.count

        // 近 7 天：只放收款，够看节奏，也不至于太长
        var week: [DayRow] = []
        var byDay = [Date: Double]()
        let end = interval?.upperBound.addingTimeInterval(-1) ?? now
        let first = max(start, calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: end)) ?? start)
        for entry in incomeEntries where entry.isSettled && entry.date >= first {
            byDay[calendar.startOfDay(for: entry.date), default: 0] += entry.amount
        }
        for offset in 0..<min(7, digest.days) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: first) else { continue }
            week.append(DayRow(label: day.shortDay, income: byDay[day] ?? 0))
        }
        digest.week = week

        // 支出前三
        var byCategory: [String: Double] = [:]
        for entry in expenseEntries {
            byCategory[entry.category, default: 0] += entry.amount
        }
        digest.topCategories = byCategory
            .sorted { $0.value > $1.value }
            .prefix(3)
            .map { CategoryRow(name: $0.key, amount: $0.value) }

        // 待收：同一个客户合成一行，按金额从大到小给代号（代号只在这一次生成里有效）
        var byCustomer: [String: (amount: Double, count: Int, overdue: Int?)] = [:]
        for entry in unpaid {
            let key = entry.customer?.nameLine ?? "散客"
            var row = byCustomer[key] ?? (0, 0, nil)
            row.amount += entry.amount
            row.count += 1
            if let days = entry.overdueDays {
                row.overdue = max(row.overdue ?? 0, days)
            }
            byCustomer[key] = row
        }
        digest.debts = byCustomer
            .sorted { $0.value.amount > $1.value.amount }
            .prefix(6)
            .enumerated()
            .map { index, pair in
                DebtRow(
                    code: codeLetter(index),
                    amount: pair.value.amount,
                    count: pair.value.count,
                    oldestOverdue: pair.value.overdue
                )
            }

        if let biggest = expenseEntries.max(by: { $0.amount < $1.amount }) {
            let daysAgo = calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(for: biggest.date),
                to: calendar.startOfDay(for: now)
            ).day ?? 0
            digest.biggestExpense = (biggest.category, biggest.amount, max(daysAgo, 0))
        }

        return digest
    }

    /// 0 → A，25 → Z，再多就用 A1、A2（小店到不了这一步，但别崩）
    static func codeLetter(_ index: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        let base = letters[index % 26]
        let round = index / 26
        return round == 0 ? "客户\(base)" : "客户\(base)\(round)"
    }
}

// MARK: - AI 给的那份结论

struct BusinessInsight {
    /// 哪来的：AI 还是本地规则
    enum Source: Equatable {
        case ai(String)
        case local(String)

        var title: String {
            switch self {
            case .ai(let model): "AI 分析 · \(model)"
            case .local: "本地规则分析"
            }
        }

        var usesAI: Bool {
            if case .ai = self { return true }
            return false
        }

        var note: String {
            switch self {
            case .ai:
                "只把上面那段脱敏汇总发了出去，回来的结论是建议、不是账。"
            case .local(let reason):
                "\(reason)。这份结论按本机汇总计算。"
            }
        }
    }

    var yesterday: String = ""
    var anomalies: [String] = []
    var debts: [String] = []
    var suggestion: String = ""
    var source: Source = .local("没配 AI")

    var isBlank: Bool {
        yesterday.isEmpty && anomalies.isEmpty && debts.isEmpty && suggestion.isEmpty
    }
}

// MARK: - 发请求

enum BusinessAI {
    static let timeout: TimeInterval = 45

    enum Outcome {
        case ready(BusinessInsight)
        case failed(String)
    }

    // MARK: 分析

    static func analyze(digest: BusinessDigest, config: AISettingsSnapshot) async -> Outcome {
        if let missing = config.missing { return .failed(missing) }

        let system = """
        你是「\(Soda.name)」里帮小店老板看账的伙计。用户会给你指定日期范围的脱敏汇总（客户只有代号）。
        只根据汇总说话，不许编数字，不许猜行业。输出 JSON：
        {"yesterday":"所选期间概况一句话","anomalies":["异常"],"debts":["欠款提醒"],"suggestion":"一条建议"}
        要求：
        1. 全部中文，口语，像跟老板当面说。
        2. yesterday 一句，≤40 字，汇总包含昨天时概括昨天，否则概括所选区间，不要编造日期。
        3. anomalies 0～3 条，每条 ≤30 字，只说汇总里确实存在的现象（逾期、支出偏高、连续没开张、单笔过大）。
        4. debts 0～3 条，每条 ≤30 字，用「客户A」这样的代号和金额、逾期天数。
        5. suggestion 只给一条，≤40 字，能当天做的具体动作。
        6. 数字照抄汇总里的，不要自己加减。
        只输出 JSON，不要解释、不要代码块。
        """

        switch await AIChat.complete(system: system, user: digest.prompt, config: config, jsonMode: true) {
        case .failure(let reason):
            return .failed(reason.message)
        case .success(let content):
            guard let root = AIChat.jsonObject(from: content) else {
                return .failed("AI 回了看不懂的内容")
            }
            var insight = BusinessInsight()
            insight.yesterday = AIChat.text(root["yesterday"])
            insight.anomalies = AIChat.stringList(root["anomalies"])
            insight.debts = AIChat.stringList(root["debts"])
            insight.suggestion = AIChat.text(root["suggestion"])
            guard !insight.isBlank else { return .failed("AI 说这次没什么可讲的") }
            insight.source = .ai(config.model)
            return .ready(insight)
        }
    }

    // MARK: 问一个问题

    static func answer(
        question: String,
        digest: BusinessDigest,
        config: AISettingsSnapshot,
        suggestCard: Bool = false,
        partial: (@MainActor @Sendable (String) -> Void)? = nil
    ) async -> Result<String, AIFailure> {
        if let missing = config.missing { return .failure(AIFailure(missing)) }

        let system = """
        你是「\(Soda.name)」里帮小店老板看账的伙计。用户会给你近 30 天脱敏汇总（客户只有代号），再问一个问题。
        只根据汇总回答；汇总里没有的就说「账上没这个数」。数字照抄，不许估算。
        中文口语，直接说结论，最多 3 句、总长不超过 120 字，不要列点，不要复述题目。
        """
        let cardGuide = """
        若用户适合继续查账或试算，可在正常答案后另起一行追加下列一种标记。否则只输出答案。
        [SODA_CARD]{"v":1,"kind":"review","period":"month","blocks":["metrics","incomeTrend","simulationLink","quote"]}
        [SODA_CARD]{"v":1,"kind":"estimate","blocks":["estimateTotal","parameters","compare","quote"]}
        period 只允许 today、week、month。不要输出实收数字作为参数，不要添加操作。
        """
        let user = digest.prompt + "\n\n老板问：" + question

        switch await AIChat.complete(system: suggestCard ? system + "\n" + cardGuide : system, user: user, config: config, jsonMode: false, partial: partial) {
        case .failure(let reason):
            return .failure(reason)
        case .success(let content):
            let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return .failure("AI 回了空内容") }
            return .success(text)
        }
    }

    // MARK: 催款话术

    /// 本地模板：一分钱的数据都不出手机，名字、金额、天数都从账本直接填进去
    static func localDunning(for entries: [LedgerEntry], ownerName: String = "老板") -> String {
        guard !entries.isEmpty else { return "" }

        let total = entries.reduce(0) { $0 + $1.amount }
        let names = Set(entries.map { $0.customer?.nameLine ?? "散客" })
        let who = names.count == 1 ? (names.first ?? "老板") : "几位老板"
        let worst = entries.compactMap(\.overdueDays).max()
        let earliest = entries.map { $0.dueDate ?? $0.date }.min()

        var lines: [String] = []
        lines.append("\(who)您好，我是\(ownerName)。冒昧打扰，跟您对一下账：")

        if names.count == 1 {
            let detail = entries
                .sorted { ($0.dueDate ?? $0.date) < ($1.dueDate ?? $1.date) }
                .prefix(3)
                .map { entry -> String in
                    var piece = Money.text(entry.amount)
                    if let due = entry.dueDate { piece += "（约定 \(due.shortDay)）" }
                    return piece
                }
                .joined(separator: "、")
            lines.append("您名下还有 \(entries.count) 笔货款没收：\(detail)，合计 \(Money.text(total))。")
        } else {
            lines.append("您名下还有 \(entries.count) 笔货款没收，合计 \(Money.text(total))。")
        }

        if let worst, worst > 0 {
            var sentence = "最早的一笔已经逾期 \(worst) 天"
            if let earliest { sentence += "（\(earliest.shortDay) 就该结）" }
            lines.append(sentence + "，麻烦您抽空看一下。")
        } else if let earliest {
            lines.append("约定 \(earliest.shortDay) 结账，您方便的时候转一下就行。")
        }

        lines.append("微信、支付宝、现金都行，转完跟我说一声，我马上销账。谢谢您！")
        return lines.joined(separator: "\n")
    }

    /// 让 AI 改得更客气：只发这一家的名字、金额和天数，账本别的内容不出去
    static func polishedDunning(base: String, config: AISettingsSnapshot) async -> Result<String, AIFailure> {
        if let missing = config.missing { return .failure(AIFailure(missing)) }
        let system = """
        你是帮小店老板写催款消息的助手。把用户给你的这段催款草稿改得更客气、更短、更好回话：
        保留所有金额和日期，不许加新数字，不许道歉过度，不许提「AI」。
        中文口语，只输出改好的正文，不要解释、不要代码块。
        """
        switch await AIChat.complete(system: system, user: base, config: config, jsonMode: false) {
        case .failure(let reason):
            return .failure(reason)
        case .success(let content):
            let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return .failure("AI 回了空内容") }
            return .success(text)
        }
    }

    // MARK: 本地的结论（没 Key、或 AI 失败时用）

    static func localInsight(digest: BusinessDigest, why: String = "没配 AI") -> BusinessInsight {
        var insight = BusinessInsight()
        insight.source = .local(why)

        if digest.scope != nil {
            insight.yesterday = "本期实收 \(Money.text(digest.settledIncome))，支出 \(Money.text(digest.expense))。"
        } else if digest.yesterdayCount == 0 {
            insight.yesterday = "昨天没有记账。"
        } else {
            insight.yesterday = "昨天收 \(Money.text(digest.yesterdayIncome))、支 \(Money.text(digest.yesterdayExpense))，记了 \(digest.yesterdayCount) 笔。"
        }

        if digest.overdueCount > 0 {
            let worst = digest.debts.compactMap(\.oldestOverdue).max() ?? 0
            insight.anomalies.append("有 \(digest.overdueCount) 笔逾期，最长 \(worst) 天。")
        }
        if digest.expense > 0, digest.settledIncome > 0, digest.expense > digest.settledIncome * 0.9 {
            insight.anomalies.append("本期支出超过实收的九成。")
        }
        if let big = digest.biggestExpense, digest.expense > 0, big.amount > digest.expense * 0.5 {
            insight.anomalies.append("单笔「\(big.category)」占了支出大半。")
        }
        let quietDays = digest.week.filter { $0.income == 0 }.count
        if quietDays >= 3 {
            insight.anomalies.append("区间最后 \(digest.week.count) 天中有 \(quietDays) 天没有实收。")
        }

        for row in digest.debts.prefix(3) {
            var text = "\(row.code) 还差 \(Money.text(row.amount))"
            if let overdue = row.oldestOverdue { text += "，逾期 \(overdue) 天" }
            insight.debts.append(text)
        }

        if digest.overdueCount > 0 {
            let names = digest.debts.filter { $0.oldestOverdue != nil }.count
            insight.suggestion = "先把逾期的 \(names) 家催一遍，共 \(Money.text(digest.overdueTotal))。"
        } else if digest.outstanding > 0 {
            insight.suggestion = "待收 \(Money.text(digest.outstanding)) 都还没到期，到期前一天提醒一次。"
        } else if digest.expense > digest.settledIncome * 0.9, digest.expense > 0 {
            insight.suggestion = "支出偏高，这周先压一压进货，别压货。"
        } else if digest.settledIncome == 0 && digest.expense == 0 {
            insight.suggestion = "还没有账，先记今天的第一笔。"
        } else {
            insight.suggestion = "收支还算稳，把这段时间的账核一遍再打算。"
        }

        return insight
    }

    /// 没 Key 时回答经营问题：只答汇总里真有的那几类
    static func localAnswer(question: String, digest: BusinessDigest) -> String {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)

        if ["欠", "催", "收不回", "待收", "逾期"].contains(where: { text.contains($0) }) {
            if digest.debts.isEmpty { return "账上没有还没收回来的钱。" }
            let parts = digest.debts.prefix(3).map { row -> String in
                var piece = "\(row.code) \(Money.text(row.amount))"
                if let overdue = row.oldestOverdue { piece += "（逾期 \(overdue) 天）" }
                return piece
            }
            return "待收共 \(Money.text(digest.outstanding))，其中逾期 \(digest.overdueCount) 笔 \(Money.text(digest.overdueTotal))。\(parts.joined(separator: "、"))。"
        }

        if text.contains("今天") {
            return "今天实收 \(Money.text(digest.todayIncome))、支出 \(Money.text(digest.todayExpense))。"
        }
        if text.contains("昨天") {
            if digest.yesterdayCount == 0 { return "昨天没有记账，收款和支出都是 0。" }
            return "昨天收款 \(Money.text(digest.yesterdayIncome))、支出 \(Money.text(digest.yesterdayExpense))，共 \(digest.yesterdayCount) 笔。"
        }

        if ["支出", "花", "成本", "进货"].contains(where: { text.contains($0) }) {
            guard !digest.topCategories.isEmpty else { return "近 30 天没有支出记录。" }
            let parts = digest.topCategories.map { "\($0.name) \(Money.text($0.amount))" }.joined(separator: "、")
            return "近 30 天支出了 \(Money.text(digest.expense))，金额最高的分类是：\(parts)。"
        }

        if ["收入", "收了", "卖"].contains(where: { text.contains($0) }) {
            return "近 30 天交易总额 \(Money.text(digest.income))，其中已收 \(Money.text(digest.settledIncome))、未收 \(Money.text(digest.outstanding))。"
        }

        if ["建议", "怎么办", "注意", "改善"].contains(where: { text.contains($0) }) {
            return localInsight(digest: digest).suggestion
        }

        return "近 30 天：已收 \(Money.text(digest.settledIncome))、支 \(Money.text(digest.expense))、待收 \(Money.text(digest.outstanding))。本地模式只答欠款、昨天、收支、建议这几类；配了 Key 就能随便问。"
    }
}

// MARK: - 通用对话请求

/// 请求失败的原因（带人话）：用字面量构造，`.failure("…")` 直接写
struct AIFailure: Error, ExpressibleByStringLiteral {
    let message: String
    init(stringLiteral value: String) { message = value }
    init(_ message: String) { self.message = message }
}

/// 只要一段文字回来的那类请求（分析、问答、润色）共用这一份
enum AIChat {
    enum Failure: Error {
        case message(String)
    }

    static func complete(
        system: String,
        user: String,
        config: AISettingsSnapshot,
        jsonMode: Bool,
        partial: (@MainActor @Sendable (String) -> Void)? = nil
    ) async -> Result<String, AIFailure> {
        guard let key = config.key, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure("没填 API Key")
        }
        guard let url = AIConnection.endpoint(base: config.base, path: "chat/completions") else {
            return .failure("接口地址不像一个网址")
        }

        guard let outbound = await PrivateTransport.prepare(user, to: url, purpose: jsonMode ? "AI 分析" : "AI 文本处理", credential: key) else {
            return .failure(AIFailure(SodaCopy.localOnly))
        }
        // 有些兼容服务不认 response_format：400 时去掉再试一次
        // （非 JSON 的请求只跑一轮：以前这里写成 [jsonMode, false] + where 过滤，
        //   jsonMode == false 时一轮都不跑，所有问答/润色都直接回「请求失败」）
        let attempts: [Bool] = jsonMode ? [true, false] : [false]
        for attempt in attempts {
            var body: [String: Any] = [
                "model": config.model,
                "temperature": 0.2,
                "messages": [
                    ["role": "system", "content": system],
                    ["role": "user", "content": outbound]
                ]
            ]
            if attempt { body["response_format"] = ["type": "json_object"] }

            do {
                if let partial, !jsonMode {
                    body["stream"] = true
                    return .success(try await streaming(url: url, key: key, body: body, partial: partial))
                }
                return .success(try await send(url: url, key: key, body: body))
            } catch let failure as Failure {
                if case .message(let text) = failure, text.hasPrefix("HTTP 400"), attempt { continue }
                if case .message(let text) = failure { return .failure(AIFailure(text)) }
                return .failure(AIFailure("请求失败"))
            } catch let error as URLError {
                return .failure(AIFailure(urlMessage(error)))
            } catch {
                return .failure(AIFailure("连不上：\(error.localizedDescription)"))
            }
        }
        return .failure("请求失败")
    }

    private static func streaming(url: URL, key: String, body: [String: Any],
                                  partial: @MainActor @Sendable (String) -> Void) async throws -> String {
        var request = URLRequest(url: url, timeoutInterval: BusinessAI.timeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream, application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (bytes, response) = try await PrivateTransport.session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw Failure.message("服务响应异常") }
        guard (200..<300).contains(http.statusCode) else { throw Failure.message(statusText(http.statusCode)) }
        AIUsage.note()
        var output = "", json = ""
        var finished = false
        var last = Date.distantPast
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.utf8.count < 131072 else { throw Failure.message("响应过长") }
            if !line.hasPrefix("data:") {
                if !line.hasPrefix(":") && !line.hasPrefix("event:") {
                    json += line
                    guard json.utf8.count < 262144 else { throw Failure.message("响应过长") }
                }
                continue
            }
            let part = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if part == "[DONE]" { finished = true; break }
            guard let packet = try JSONSerialization.jsonObject(with: Data(part.utf8)) as? [String: Any],
                  packet["error"] == nil else { throw Failure.message("服务响应异常") }
            guard let choices = packet["choices"] as? [[String: Any]], let choice = choices.first else { continue }
            if let reason = choice["finish_reason"] as? String {
                guard reason == "stop" else { throw Failure.message("回复被截断") }
                finished = true
            }
            guard let delta = choice["delta"] as? [String: Any], let text = delta["content"] as? String else { continue }
            output += text
            guard output.utf8.count <= 16384 else { throw Failure.message("回复过长") }
            if Date.now.timeIntervalSince(last) >= 0.08 {
                last = .now
                await partial(output)
            }
        }
        try Task.checkCancellation()
        if output.isEmpty && !json.isEmpty { return try content(from: Data(json.utf8)) }
        guard finished else { throw Failure.message("回复中断，请重试") }
        return output
    }

    private static func send(url: URL, key: String, body: [String: Any]) async throws -> String {
        var request = URLRequest(url: url, timeoutInterval: BusinessAI.timeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await PrivateTransport.session.data(for: request)
        // 花了一次 token：顺手让余额那行数字跟着变
        AIUsage.note()
        guard let http = response as? HTTPURLResponse else {
            throw Failure.message("对方返回的不是 HTTP 响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw Failure.message(statusText(http.statusCode))
        }
        return try content(from: data)
    }

    private static func statusText(_ status: Int) -> String {
        switch status {
        case 400: return "HTTP 400：模型名或请求格式不对"
        case 401, 403: return "HTTP \(status)：Key 没被认，去设置页核一下"
        case 402: return "HTTP 402：这个 Key 余额不够了"
        case 404: return "HTTP 404：接口地址上没有这个接口，多半漏了 /v1"
        case 429: return "HTTP 429：被限流了，等一会儿再点"
        case 500..<600: return "HTTP \(status)：对方服务端出问题"
        default: return "HTTP \(status)：请求被拒"
        }
    }

    private static func content(from data: Data) throws -> String {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = root["choices"] as? [[String: Any]],
            let first = choices.first,
            let message = first["message"] as? [String: Any]
        else {
            throw Failure.message("AI 回的不像标准回复")
        }
        if let text = message["content"] as? String { return text }
        if let parts = message["content"] as? [[String: Any]] {
            let joined = parts.compactMap { $0["text"] as? String }.joined()
            if !joined.isEmpty { return joined }
        }
        throw Failure.message("AI 回了空内容")
    }

    static func urlMessage(_ error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet: return "这台设备现在没网"
        case .timedOut: return "AI 超时没回"
        case .cannotFindHost: return "找不到接口域名"
        case .cannotConnectToHost: return "连不上接口"
        case .networkConnectionLost: return "网络中途断了"
        default: return "连不上：\(error.localizedDescription)"
        }
    }

    // MARK: 抠 JSON

    static func jsonObject(from content: String) -> [String: Any]? {
        let cleaned = clean(content)
        guard let data = cleaned.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data)
        else { return nil }
        if let dict = object as? [String: Any] { return dict }
        if let list = object as? [[String: Any]] { return ["items": list] }
        return nil
    }

    static func clean(_ content: String) -> String {
        var text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let newline = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: newline)...])
            }
            if let fence = text.range(of: "```", options: .backwards) {
                text = String(text[text.startIndex..<fence.lowerBound])
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = text.firstIndex(where: { $0 == "{" || $0 == "[" }) {
            let closing: Character = text[start] == "{" ? "}" : "]"
            if let end = text.lastIndex(of: closing), end > start {
                text = String(text[start...end])
            }
        }
        return text
    }

    static func text(_ value: Any?) -> String {
        if let string = value as? String {
            return string.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let number = value as? NSNumber {
            return number.stringValue
        }
        return ""
    }

    static func stringList(_ value: Any?) -> [String] {
        guard let list = value as? [Any] else {
            if let single = value as? String, !single.isEmpty { return [single] }
            return []
        }
        return list.compactMap { item -> String? in
            let text = AIChat.text(item)
            return text.isEmpty ? nil : text
        }
    }
}
