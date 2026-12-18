import Foundation

// 语料回归脚手架：跑 voice_tests.json 里的 300 条语料
// 第 1 层走 App 里真正的那条管线（AICardFactory.cards：split → parse → 客户名匹配），比对期望；
// 第 2 层核对确认卡的落账形态（AICard.ledgerParts：已付 0 / 满额不拆，中间才拆成已收 + 待收）。
// 只有带 -voice-tests 启动参数才跑，平时不影响 App。

struct VoiceCase: Decodable {
    let category: String
    let text: String
    let expect: VoiceExpect
}

struct VoiceExpect: Decodable {
    let type: String?
    let amount: Double?
    let customer: String?
    let count: Int?
    let amounts: [Double]?
    let total: Double?
    let paid: Double?
    let unpaid: Double?
}

private func cents(_ value: Double) -> Int {
    Int((value * 100).rounded())
}

/// 管线拆出来的一张卡（只留比对要用的字段 + 它的落账形态）
private struct ProbeCard {
    let isEntry: Bool
    let amount: Double
    let isExpense: Bool
    let isSettled: Bool
    let customer: String?
    let parts: [AICard.LedgerPart]

    init(_ card: AICard) {
        isEntry = card.kind == .entry
        amount = card.amountValue
        isExpense = card.isExpense
        isSettled = card.isSettled
        customer = card.customerName
        parts = card.ledgerParts()
    }
}

enum VoiceTestRunner {
    static func run() {
        guard let url = Bundle.main.url(forResource: "voice_tests", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let cases = try? JSONDecoder().decode([VoiceCase].self, from: data)
        else {
            print("[语料] 读不到 voice_tests.json")
            return
        }

        // 客户簿里先存好语料里出现过的户头：客户名就是对着这份名单认的
        let roster = Set(cases.compactMap { $0.expect.customer })
            .sorted()
            .map { Customer(name: $0) }

        var parsePass = 0
        var ledgerPass = 0
        var bothPass = 0
        var tally: [String: (pass: Int, total: Int)] = [:]
        var failures: [(category: String, text: String, reason: String)] = []
        var splitCases = 0
        var singleCases = 0

        for item in cases {
            let cards = AICardFactory.cards(for: item.text, customers: roster).map(ProbeCard.init)
            var line = tally[item.category] ?? (0, 0)
            line.total += 1

            let parseReason = judge(item, cards: cards, roster: roster)
            let ledgerReason = judgeLedger(item, cards: cards)
            if parseReason == nil { parsePass += 1 }
            if ledgerReason == nil { ledgerPass += 1 }
            if item.expect.total != nil {
                let parts = cards.first(where: { $0.isEntry })?.parts.count ?? 0
                if parts == 2 { splitCases += 1 } else { singleCases += 1 }
            }

            if let reason = parseReason ?? ledgerReason {
                failures.append((item.category, item.text, reason))
            } else {
                bothPass += 1
                line.pass += 1
            }
            tally[item.category] = line
        }

        let rate = cases.isEmpty ? 0 : Double(bothPass) / Double(cases.count) * 100
        print("[语料] 共 \(cases.count) 条 · 全部通过 \(bothPass) · 失败 \(cases.count - bothPass) · 通过率 \(String(format: "%.1f", rate))%")
        print("[语料] 分项：解析 \(parsePass)/\(cases.count) · 落账形态 \(ledgerPass)/\(cases.count)")
        for (name, line) in tally.sorted(by: { $0.key < $1.key }) {
            print("[语料] \(name) \(line.pass)/\(line.total)")
        }
        print("[语料] 欠款组落账：拆两笔 \(splitCases) 条 · 一笔 \(singleCases) 条")

        // 同一句话在语料里重复 5 次：只报一行，带上重复次数
        var order: [String] = []
        var grouped: [String: (count: Int, category: String, reason: String)] = [:]
        for item in failures {
            let key = item.category + "｜" + item.text
            if var existing = grouped[key] {
                existing.count += 1
                grouped[key] = existing
            } else {
                grouped[key] = (1, item.category, item.reason)
                order.append(key)
            }
        }
        print("[语料] 唯一失败 \(order.count) 组")
        for key in order {
            let item = grouped[key]!
            print("[语料] ✗ \(item.category) ×\(item.count) ｜ \(key.components(separatedBy: "｜").last ?? "") ｜ \(item.reason)")
        }

        // 语料没断言类型，但欠款必须算成「收款」：这里自行核一遍
        let debt = cases.filter { $0.expect.total != nil }
        let asExpense = debt.filter { VoiceEntryParser.parse($0.text)?.isExpense == true }
        let settled = debt.filter { VoiceEntryParser.parse($0.text)?.isSettled == true }
        print("[语料] 欠款 \(debt.count) 条：错当支出 \(asExpense.count) · 错当已收 \(settled.count)（都应为 0）")

        // 拆账规则的边界：语料只覆盖了「中间值」和「多付」，0 和满额得自己造
        let problems = checkSplitRules()
        if problems.isEmpty {
            print("[语料] 拆账边界自检通过（含非有限金额）")
        } else {
            print("[语料] 拆账边界自检失败 \(problems.count) 项：")
            for problem in problems { print("[语料] ✗ \(problem)") }
        }

        // AI 这一层：闸门（什么时候该问）与解析（模型回来的 JSON 怎么验）
        let gateProblems = checkAIGate()
        if gateProblems.isEmpty {
            print("[语料] AI 闸门自检：5 项全过（规则够用不送 / 复合句送 / 分类不明送 / 待办不送 / 带件数的待办不送）")
        } else {
            print("[语料] AI 闸门自检失败 \(gateProblems.count) 项：")
            for problem in gateProblems { print("[语料] ✗ \(problem)") }
        }

        let decodeProblems = checkAIDecode()
        if decodeProblems.isEmpty {
            print("[语料] AI 返回解析自检：7 项全过（代码块 / 裸数组 / 中文类型+字符串金额 / 越界金额 / 未知分类 / 空列表 / 不是 JSON）")
        } else {
            print("[语料] AI 返回解析自检失败 \(decodeProblems.count) 项：")
            for problem in decodeProblems { print("[语料] ✗ \(problem)") }
        }
    }

    // MARK: 第 1 层：解析与语义

    private static func judge(_ item: VoiceCase, cards: [ProbeCard], roster: [Customer]) -> String? {
        let expect = item.expect

        // 复合记账：笔数与每笔金额
        if let count = expect.count {
            let entries = cards.filter { $0.isEntry }
            let got = entries.map { $0.amount.plainAmount }.joined(separator: ",")
            let want = (expect.amounts ?? []).map { $0.plainAmount }.joined(separator: ",")
            if entries.count != count { return "期望 \(count) 笔 [\(want)]，实得 \(entries.count) 张卡 [\(got)]" }
            if let amounts = expect.amounts, entries.map({ cents($0.amount) }) != amounts.map(cents) {
                return "期望金额 [\(want)]，实得 [\(got)]"
            }
            if let type = expect.type,
               entries.contains(where: { $0.isExpense != (type == "expense") }) {
                return "期望 \(type)，实得 \(entries.contains(where: { $0.isExpense }) ? "expense" : "income")"
            }
            return nil
        }

        // 欠款未收：总额 / 已付 / 欠款
        if let total = expect.total {
            guard let parsed = VoiceEntryParser.parse(item.text) else { return "没解析出金额" }
            guard cents(parsed.amount) == cents(total) else {
                return "期望总额 \(total.plainAmount)，实得 \(parsed.amount.plainAmount)"
            }
            let paid = paidOf(item.text)
            let unpaid = parsed.amount - paid
            let got = "总额 \(parsed.amount.plainAmount) 已付 \(paid.plainAmount) 欠 \(unpaid.plainAmount)"
            let want = "总额 \(total.plainAmount) 已付 \((expect.paid ?? 0).plainAmount) 欠 \((expect.unpaid ?? 0).plainAmount)"
            guard let wantPaid = expect.paid, cents(paid) == cents(wantPaid),
                  let wantUnpaid = expect.unpaid, cents(unpaid) == cents(wantUnpaid)
            else { return "期望 \(want)，实得 \(got)" }
            if let name = expect.customer,
               CustomerMatcher.match(item.text, in: roster)?.name != name {
                return "期望客户 \(name)，实得 \(CustomerMatcher.match(item.text, in: roster)?.name ?? "散客")"
            }
            if parsed.isSettled { return "期望还没收到钱，实得已收" }
            return nil
        }

        // 待办日程：不许被拆成账
        if let type = expect.type, type == "todo" {
            let entries = cards.filter { $0.isEntry }
            if !entries.isEmpty {
                let got = entries.map { $0.amount.plainAmount }.joined(separator: ",")
                return "期望待办，实得账目 [\(got)]"
            }
            return nil
        }

        // 单笔：类型 / 金额 / 客户
        if let type = expect.type {
            guard cards.count == 1, let card = cards.first, card.isEntry else {
                return "期望 1 笔 \(type)，实得 \(cards.count) 张卡且其中 \(cards.filter { $0.isEntry }.count) 张是账"
            }
            if card.isExpense != (type == "expense") {
                return "期望 \(type == "expense" ? "支出" : "收款")，实得 \(card.isExpense ? "支出" : "收款")"
            }
            if let amount = expect.amount, cents(card.amount) != cents(amount) {
                return "期望金额 \(amount.plainAmount)，实得 \(card.amount.plainAmount)"
            }
            if let name = expect.customer, card.customer != name {
                return "期望客户 \(name)，实得 \(card.customer ?? "散客")"
            }
            return nil
        }

        // 只看金额
        if let amount = expect.amount {
            guard let parsed = VoiceEntryParser.parse(item.text) else { return "没解析出金额" }
            if cents(parsed.amount) != cents(amount) {
                return "期望金额 \(amount.plainAmount)，实得 \(parsed.amount.plainAmount)"
            }
            return nil
        }

        return "期望里没有可比字段（语料本身有问题）"
    }

    // MARK: 第 2 层：确认卡 → 落账

    /// 一张卡最后会写成几笔账、每笔多少钱、收没收，都要对得上语料
    private static func judgeLedger(_ item: VoiceCase, cards: [ProbeCard]) -> String? {
        let entries = cards.filter { $0.isEntry }
        guard !entries.isEmpty else { return nil } // 待办卡不落账

        for entry in entries {
            if entry.parts.isEmpty { return "账目卡算不出落账形态" }
            let sum = entry.parts.reduce(0) { $0 + cents($1.amount) }
            if sum != cents(entry.amount) {
                let detail = entry.parts.map { $0.amount.plainAmount }.joined(separator: "+")
                return "两笔加起来 \(detail) ≠ 总额 \(entry.amount.plainAmount)"
            }
        }

        let expect = item.expect
        guard entries.count == 1 else {
            // 复合记账：每张卡都只能是一笔，不许自己多拆
            if entries.contains(where: { $0.parts.count != 1 }) { return "复合记账不该拆账" }
            return nil
        }
        let card = entries[0]

        if let paid = expect.paid, let unpaid = expect.unpaid {
            if unpaid > 0 {
                guard card.parts.count == 2 else {
                    return "欠款 \(unpaid.plainAmount) 应拆成两笔，实得 \(card.parts.count) 笔"
                }
                if cents(card.parts[0].amount) != cents(paid) || !card.parts[0].isSettled {
                    return "已收那笔应为 \(paid.plainAmount) 且已收，实得 \(card.parts[0].amount.plainAmount)"
                }
                if cents(card.parts[1].amount) != cents(unpaid) || card.parts[1].isSettled {
                    return "待收那笔应为 \(unpaid.plainAmount) 且未收，实得 \(card.parts[1].amount.plainAmount)"
                }
            } else {
                guard card.parts.count == 1 else {
                    return "已付不小于总额不该拆，实得 \(card.parts.count) 笔"
                }
                if !card.parts[0].isSettled { return "已付不小于总额，应按收齐一笔记" }
                if cents(card.parts[0].amount) != cents(card.amount) {
                    return "应按总额 \(card.amount.plainAmount) 记一笔"
                }
            }
            return nil
        }

        if card.parts.count != 1 { return "不该拆账，实得 \(card.parts.count) 笔" }
        return nil
    }

    // MARK: 拆账边界自检

    private static func checkSplitRules() -> [String] {
        var problems: [String] = []

        func card(_ amount: String, paid: String = "", expense: Bool = false, settled: Bool = true) -> AICard {
            AICard(
                kind: .entry,
                amountText: amount,
                paidText: paid,
                isExpense: expense,
                category: expense ? "进货" : "货款",
                note: "自检",
                isSettled: settled
            )
        }

        // 1. 已付 0 + 还没收到钱 = 一笔待收
        var first = card("96", settled: false)
        if first.ledgerParts().count != 1 || first.ledgerParts()[0].isSettled {
            problems.append("已付 0 且未收，应是一笔 96 待收")
        }
        // 2. 已付 0 + 已收 = 一笔已收
        first.isSettled = true
        if !first.ledgerParts()[0].isSettled { problems.append("已付 0 且已收，应是一笔已收") }
        // 3. 已付 86 / 96 = 两笔
        if card("96", paid: "86", settled: false).ledgerParts().count != 2 {
            problems.append("已付 86 / 96 应拆两笔")
        }
        // 4. 已付等于总额 = 一笔已收
        let full = card("96", paid: "96", settled: false).ledgerParts()
        if full.count != 1 || !full[0].isSettled || cents(full[0].amount) != 9600 {
            problems.append("已付 = 总额应一笔已收 96")
        }
        // 5. 已付超过总额 = 一笔已收，按总额记
        let over = card("96", paid: "120", settled: false).ledgerParts()
        if over.count != 1 || !over[0].isSettled || cents(over[0].amount) != 9600 {
            problems.append("已付 > 总额应一笔已收 96")
        }
        // 6. 支出卡带已付 = 仍一笔已收，不拆
        let spend = card("96", paid: "50", expense: true, settled: false).ledgerParts()
        if spend.count != 1 || !spend[0].isSettled { problems.append("支出卡不该拆账") }
        // 7. 已付写坏 = 判无效、算不出落账形态
        let broken = card("96", paid: "abc")
        if !broken.paidIsInvalid || !broken.ledgerParts().isEmpty {
            problems.append("已付 abc 应判无效")
        }
        // 8. 分账不丢分：100 收 33.33
        let decimals = card("100", paid: "33.33", settled: false).ledgerParts()
        let sum = decimals.reduce(0.0) { $0 + $1.amount }
        if decimals.count != 2 || abs(sum - 100) > 0.000001 {
            problems.append("100 收 33.33 应拆成 33.33 + 66.67")
        }

        // 非有限金额绝不能进入 SwiftData 或金额汇总。
        for value in ["nan", "inf", "-inf"] {
            if !card(value).ledgerParts().isEmpty {
                problems.append("非有限总额必须拒绝：\(value)")
            }
            let invalidPaid = card("96", paid: value)
            if !invalidPaid.paidIsInvalid || !invalidPaid.ledgerParts().isEmpty {
                problems.append("非有限已付必须拒绝：\(value)")
            }
        }
        return problems
    }

    /// 「已付」由解析器给
    private static func paidOf(_ text: String) -> Double {
        VoiceEntryParser.paidAmount(in: text) ?? 0
    }

    // MARK: AI 闸门

    /// 只有「规则拿不准」才该花钱；认得准的、以及根本是待办的，一律不送
    private static func checkAIGate() -> [String] {
        var problems: [String] = []

        if AIGate.gap(in: "进货96元") != nil {
            problems.append("「进货96元」规则认得准，不该送 AI")
        }
        if AIGate.gap(in: "进货96，还买了胶带580") != .compound(2) {
            problems.append("「进货96，还买了胶带580」应判成复合句")
        }
        if case .unclearCategory = AIGate.gap(in: "付了 500 块") {
            // 对：支出认出来了，但分类落进「其他」
        } else {
            problems.append("「付了 500 块」分类不明，应送 AI")
        }
        if AIGate.gap(in: "明天下午送货给张三") != nil {
            problems.append("「明天下午送货给张三」是待办，没有钱，不该送 AI")
        }
        if AIGate.gap(in: "周六送3箱水到陈记") != nil {
            problems.append("「周六送3箱水到陈记」没有钱，不该送 AI")
        }
        return problems
    }

    // MARK: AI 返回的 JSON

    /// 模型可能给代码块、数组、字符串金额、越界值、胡写的分类……都不能直接上屏
    private static func checkAIDecode() -> [String] {
        var problems: [String] = []

        // 1. ```json 包了一层
        let fenced = """
        ```json
        {"items":[{"type":"income","amount":96,"customer":"张三","category":"货款","paid":86,"settled":false,"note":"张三拿货96元，先付86"}]}
        ```
        """
        if let items = AIEntryService.items(fromContent: fenced) {
            if items.count != 1 { problems.append("代码块包裹：应得 1 条，实得 \(items.count)") }
            if let first = items.first {
                if cents(first.amount) != 9600 { problems.append("代码块包裹：金额应为 96") }
                if cents(first.paid) != 8600 { problems.append("代码块包裹：已付应为 86") }
                if first.isSettled { problems.append("代码块包裹：settled=false 应判未收") }
                if first.category != "货款" { problems.append("代码块包裹：分类应为货款") }
                if first.isExpense { problems.append("代码块包裹：income 应判收款") }
            }
        } else {
            problems.append("代码块包裹：解析不出来")
        }

        // 2. 裸数组 + 两句
        let bare = "[{\"type\":\"expense\",\"amount\":96,\"category\":\"进货\"},{\"type\":\"expense\",\"amount\":580,\"category\":\"购物\"}]"
        if AIEntryService.items(fromContent: bare)?.count != 2 {
            problems.append("裸数组：应得 2 条")
        }

        // 3. 中文类型 + 字符串金额
        let chinese = "{\"items\":[{\"type\":\"支出\",\"amount\":\"1,200\",\"category\":\"进货\"}]}"
        if let item = AIEntryService.items(fromContent: chinese)?.first {
            if !item.isExpense { problems.append("字符串金额：支出类型没认出来") }
            if cents(item.amount) != 120000 { problems.append("字符串金额：1,200 应读成 1200") }
        } else {
            problems.append("字符串金额：解析不出来")
        }

        // 4. 越界金额（0 / 负数 / 超大）一条都不收
        let bad = "{\"items\":[{\"type\":\"income\",\"amount\":0},{\"type\":\"income\",\"amount\":-12},{\"type\":\"income\",\"amount\":123456789}]}"
        if AIEntryService.items(fromContent: bad)?.isEmpty != true {
            problems.append("越界金额：0 / 负数 / 超大都不该收")
        }

        // 5. 未知分类一律落「其他」，没写类型则整条丢弃
        let odd = "{\"items\":[{\"type\":\"expense\",\"amount\":30,\"category\":\"莫名其妙\"},{\"type\":\"\",\"amount\":50}]}"
        if let items = AIEntryService.items(fromContent: odd) {
            if items.count != 1 { problems.append("未知分类：应只留 1 条，实得 \(items.count)") }
            if items.first?.category != "其他" { problems.append("未知分类：应落「其他」") }
        } else {
            problems.append("未知分类：解析不出来")
        }

        // 6. 明确的空列表不是错（「这句里没有可记的钱」）
        if AIEntryService.items(fromContent: "{\"items\":[]}")?.isEmpty != true {
            problems.append("空列表应解析成 0 条（而不是 nil）")
        }

        // 7. 不是 JSON
        if AIEntryService.items(fromContent: "抱歉，我没看懂这句话。") != nil {
            problems.append("非 JSON 应返回 nil，好退回本地规则")
        }

        return problems
    }
}
