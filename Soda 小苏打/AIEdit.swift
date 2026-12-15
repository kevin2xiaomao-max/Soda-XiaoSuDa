import Foundation
import SwiftData

// MARK: - 改一笔账：一句话 → 找那笔 → 改前改后对比

/// 这次是谁找到的那一笔：本地规则，还是真问了 AI
enum EditOrigin: Equatable {
    case rules
    case ai(String)

    var usesAI: Bool {
        if case .ai = self { return true }
        return false
    }

    var title: String {
        switch self {
        case .rules: "本地规则找到的"
        case .ai(let model): "AI 找的 · \(model)"
        }
    }

    var note: String {
        switch self {
        case .rules:
            "按「刚才那笔」「今天的进货」这类说法在账本里找的。确认后才会改，改完还能撤销。"
        case .ai:
            "只把最近几笔的日期、类型、分类、备注、金额发了出去，没有客户电话和地址。确认后才会改。"
        }
    }
}

/// 一行「改前 → 改后」
struct EditChange: Identifiable {
    let id = UUID()
    let label: String
    let before: String
    let after: String

    var changed: Bool { before != after }
}

/// 要落到实体上的改动（nil = 这一项不动）
struct EditPatch {
    var amount: Double?
    var note: String?
    var category: String?
    var isExpense: Bool?
    var isSettled: Bool?
}

/// 摆上确认卡的一份改动
struct EditProposal: Identifiable {
    let id = UUID()
    let entryID: PersistentIdentifier
    /// 改的是哪一笔：12月13日 · 门店补货 · 微信
    let headline: String
    /// 为什么是它
    let reason: String
    let changes: [EditChange]
    let patch: EditPatch
    let origin: EditOrigin

    var changed: [EditChange] { changes.filter(\.changed) }
    var isNoop: Bool { changed.isEmpty }
}

// MARK: - 认出来这是一句改账的话

enum EditDetector {
    private static let verbs = [
        "改成", "改到", "改为", "改一下", "记错", "写错", "少记了", "多记了",
        "应该是", "不是这", "弄错", "改下"
    ]

    private static let pointers = [
        "刚才", "刚刚", "上笔", "上一笔", "那笔", "这笔", "刚才那笔", "最后那笔", "刚记"
    ]

    /// 有改的动词 + 指着某笔的记号（「刚才那笔」「上一笔」「这笔」）；
    /// 只说「进货改成 320」也认：那是新的一笔，不该落到这里 —— 所以要求有指代。
    static func wantsEdit(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 4 else { return false }
        guard verbs.contains(where: { trimmed.contains($0) }) else { return false }
        return pointers.contains(where: { trimmed.contains($0) })
            || trimmed.contains("那笔")
            || trimmed.contains("这笔")
    }
}

// MARK: - 本地定位（不联网也能改）

enum EditRules {
    /// 账本里最近的那几笔：先今天，再往前
    static func candidates(_ entries: [LedgerEntry], limit: Int = 12) -> [LedgerEntry] {
        entries
            .sorted { $0.date > $1.date }
            .prefix(limit)
            .map { $0 }
    }

    static func propose(
        text: String,
        entries: [LedgerEntry],
        customers: [Customer]
    ) -> EditProposal? {
        let pool = candidates(entries)
        guard !pool.isEmpty else { return nil }

        let patch = Read.patch(from: text)
        guard patch.amount != nil || patch.category != nil || patch.isExpense != nil || patch.isSettled != nil else {
            return nil
        }

        guard let target = Read.target(from: text, pool: pool, customers: customers) else { return nil }

        var changes: [EditChange] = []
        if let amount = patch.amount {
            changes.append(EditChange(label: "金额", before: Privacy.money(target.amount), after: Privacy.money(amount)))
        }
        if let isExpense = patch.isExpense {
            changes.append(EditChange(label: "类型", before: Read.kindText(target.isExpense), after: Read.kindText(isExpense)))
        }
        if let category = patch.category {
            changes.append(EditChange(label: "分类", before: target.category, after: category))
        }
        if let settled = patch.isSettled {
            changes.append(EditChange(label: "钱到没到", before: Read.settledText(target), after: settled ? "已收到" : "还没收"))
        }
        if let note = patch.note {
            changes.append(EditChange(
                label: "备注",
                before: target.note.isEmpty ? "（空）" : target.note,
                after: note.isEmpty ? "（空）" : note
            ))
        }

        let proposal = EditProposal(
            entryID: target.persistentModelID,
            headline: Read.headline(target),
            reason: "按你说的「\(Read.squeeze(text))」找到这一笔，是最近记录里最像的那一条。",
            changes: changes,
            patch: patch,
            origin: .rules
        )
        guard !proposal.isNoop else { return nil }
        return proposal
    }

    enum Read {
        static func headline(_ entry: LedgerEntry) -> String {
            let name = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = name.isEmpty ? entry.category : name
            return entry.date.dayTitle + " · " + title + " · " + entry.channel
        }

        static func kindText(_ isExpense: Bool) -> String { isExpense ? "支出" : "收款" }

        static func settledText(_ entry: LedgerEntry) -> String {
            if entry.isExpense { return "已付" }
            return entry.isSettled ? "已收到" : "还没收"
        }

        static func squeeze(_ text: String) -> String {
            text.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        /// 从这句话里挑出要改的项
        static func patch(from text: String) -> EditPatch {
            var patch = EditPatch()

            // 金额：「改成 86」「应该是 86」「不是 520，是 86」
            patch.amount = VoiceEntryParser.firstAmount(in: text)

            // 类型
            if ["是支出", "算支出", "记成支出", "是花的", "花钱的"].contains(where: { text.contains($0) }) {
                patch.isExpense = true
            } else if ["是收款", "算收款", "记成收款", "是收的钱", "是进账"].contains(where: { text.contains($0) }) {
                patch.isExpense = false
            }

            // 收没收到
            if ["还没收", "没收钱", "没收款", "没给钱", "先欠", "欠着"].contains(where: { text.contains($0) }) {
                patch.isSettled = false
            } else if ["已经收了", "收到了", "收齐了", "钱到了", "给清了"].contains(where: { text.contains($0) }) {
                patch.isSettled = true
            }

            // 分类：只有说了「分类」才改，免得把备注里的词当成分类
            if text.contains("分类") || text.contains("类目") {
                let all = Categories.expense + Categories.income
                if let hit = all.first(where: { text.contains($0) }) {
                    patch.category = hit
                }
                if let category = patch.category {
                    // 分类一旦点明，类型跟着走
                    if Categories.expense.contains(category) { patch.isExpense = true }
                    if Categories.income.contains(category), patch.isExpense == nil { patch.isExpense = false }
                }
            }

            // 备注：「备注改成…」
            if let mark = ["备注改成", "备注是", "备注写"].compactMap({ text.range(of: $0) }).first {
                let tail = String(text[mark.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !tail.isEmpty { patch.note = tail }
            }

            return patch
        }

        /// 找那笔账：日期、客户、旧金额三个线索，越具体越优先
        static func target(from text: String, pool: [LedgerEntry], customers: [Customer]) -> LedgerEntry? {
            var pool = pool

            // 1. 日子：「昨天的」「12月13日」
            if let day = dayHint(in: text) {
                let same = pool.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
                if !same.isEmpty { pool = same }
            }

            // 2. 客户名
            if let customer = CustomerMatcher.match(text, in: customers) {
                let owned = pool.filter { $0.customer?.id == customer.id }
                if !owned.isEmpty { pool = owned }
            }

            // 3. 旧金额：「把 520 改成 86」里的 520
            let newAmount = VoiceEntryParser.firstAmount(in: text)
            let hits = amountList(in: text)
            if hits.count >= 2 {
                let old = hits.first { $0 != newAmount }
                if let old {
                    let matched = pool.filter { abs($0.amount - old) < 0.005 }
                    if !matched.isEmpty { pool = matched }
                }
            }

            // 4. 类型：说「那笔支出」就先在支出里找
            if text.contains("支出") {
                let only = pool.filter(\.isExpense)
                if !only.isEmpty { pool = only }
            } else if text.contains("收款") {
                let only = pool.filter { !$0.isExpense }
                if !only.isEmpty { pool = only }
            }

            return pool.first
        }

        /// 句子里所有的钱数（用来认「把 520 改成 86」）
        static func amountList(in text: String) -> [Double] {
            var result: [Double] = []
            var rest = text
            while let value = VoiceEntryParser.firstAmount(in: rest) {
                result.append(value)
                // 把最后那个数从串里挖掉，再找下一个
                let token = value.plainAmount
                if let range = rest.range(of: token, options: .backwards) {
                    rest = String(rest[rest.startIndex..<range.lowerBound])
                } else {
                    break
                }
            }
            return result
        }

        /// 「昨天」「前天」「12月13日」
        static func dayHint(in text: String) -> Date? {
            let calendar = Calendar.current
            if text.contains("前天") {
                return calendar.date(byAdding: .day, value: -2, to: .now)
            }
            if text.contains("昨天") {
                return calendar.date(byAdding: .day, value: -1, to: .now)
            }
            if text.contains("今天") || text.contains("刚才") || text.contains("刚刚") {
                return .now
            }
            // 12月13日 / 12月13号
            guard let monthRange = text.range(of: "月") else { return nil }
            let head = text[text.startIndex..<monthRange.lowerBound]
            let monthDigits = head.reversed().prefix { $0.isNumber }.reversed()
            guard let month = Int(String(monthDigits)), (1...12).contains(month) else { return nil }

            let tail = text[monthRange.upperBound...]
            let dayDigits = tail.prefix { $0.isNumber }
            guard let day = Int(String(dayDigits)), (1...31).contains(day) else { return nil }

            var comps = calendar.dateComponents([.year], from: .now)
            comps.month = month
            comps.day = day
            return calendar.date(from: comps)
        }
    }
}

// MARK: - 让 AI 认（能认出「刚才那笔」指的是哪一笔）

enum AIEditService {
    static func propose(
        text: String,
        entries: [LedgerEntry],
        customers: [Customer],
        config: AISettingsSnapshot
    ) async -> Result<EditProposal, AIFailure> {
        if let missing = config.missing { return .failure(AIFailure(missing)) }

        let pool = EditRules.candidates(entries)
        guard !pool.isEmpty else { return .failure("账本里还没有能改的账。") }

        var lines: [String] = []
        for (index, entry) in pool.enumerated() {
            var line = "\(index + 1). \(entry.date.dayTitle) \(entry.isExpense ? "支出" : "收款") \(entry.category) \(Money.text(entry.amount))"
            if !entry.note.isEmpty { line += " 备注：\(entry.note)" }
            if let customer = entry.customer { line += " 客户：\(customer.nameLine)" }
            if !entry.isExpense, !entry.isSettled { line += " 未收" }
            lines.append(line)
        }

        let system = """
        你是「\(Soda.name)」里帮店主改账的伙计。用户说一句要改哪一笔、改成什么，你从给的列表里挑出最像的那一笔。
        只输出 JSON：
        {"index":3,"amount":86,"note":null,"category":null,"kind":null,"settled":null,"why":"一句话为什么是这笔"}
        规则：
        1. index 是列表里的序号（从 1 开始），必须真实存在；完全找不到就给 0。
        2. 只填用户明确要改的字段，其余一律 null：
           amount 数字；note 字符串；category 只能是 进货/房租/水电/运费/人工/餐饮/交通/购物/其他/货款/工资/奖金/红包；
           kind 只能是 "expense" 或 "income"；settled 只能是 true 或 false。
        3. 用户说「刚才那笔」就是列表里最新的一笔（序号 1）。
        4. 不要改日期，不要编数字。
        5. why 用中文，≤20 字。
        只输出 JSON，不要解释、不要代码块。
        """

        let user = "最近几笔账（新的在前）：\n" + lines.joined(separator: "\n") + "\n\n店主说：" + text

        switch await AIChat.complete(system: system, user: user, config: config, jsonMode: true) {
        case .failure(let reason):
            return .failure(reason)
        case .success(let content):
            guard let root = AIChat.jsonObject(from: content) else {
                return .failure("AI 回了看不懂的内容")
            }
            guard let index = (root["index"] as? NSNumber)?.intValue ?? Int(AIChat.text(root["index"])),
                  index >= 1, index <= pool.count
            else {
                return .failure("AI 没认出是哪一笔")
            }
            let entry = pool[index - 1]

            var patch = EditPatch()
            if let raw = root["amount"], !(raw is NSNull) {
                if let number = Double(AIChat.text(raw)), number > 0 { patch.amount = number }
            }
            let note = AIChat.text(root["note"])
            if !note.isEmpty, note.lowercased() != "null" { patch.note = note }
            let category = AIChat.text(root["category"])
            if !category.isEmpty, category.lowercased() != "null" {
                let all = Categories.expense + Categories.income
                if all.contains(category) { patch.category = category }
            }
            let kind = AIChat.text(root["kind"]).lowercased()
            if kind == "expense" { patch.isExpense = true }
            if kind == "income" { patch.isExpense = false }
            if let raw = root["settled"], !(raw is NSNull) {
                if let flag = raw as? Bool { patch.isSettled = flag }
            }

            guard patch.amount != nil || patch.note != nil || patch.category != nil
                    || patch.isExpense != nil || patch.isSettled != nil
            else {
                return .failure("AI 没说要改什么")
            }

            var changes: [EditChange] = []
            if let amount = patch.amount {
                changes.append(EditChange(label: "金额", before: Privacy.money(entry.amount), after: Privacy.money(amount)))
            }
            if let isExpense = patch.isExpense {
                changes.append(EditChange(
                    label: "类型",
                    before: EditRules.Read.kindText(entry.isExpense),
                    after: EditRules.Read.kindText(isExpense)
                ))
            }
            if let category = patch.category {
                changes.append(EditChange(label: "分类", before: entry.category, after: category))
            }
            if let settled = patch.isSettled {
                changes.append(EditChange(
                    label: "钱到没到",
                    before: EditRules.Read.settledText(entry),
                    after: settled ? "已收到" : "还没收"
                ))
            }
            if let note = patch.note {
                changes.append(EditChange(
                    label: "备注",
                    before: entry.note.isEmpty ? "（空）" : entry.note,
                    after: note.isEmpty ? "（空）" : note
                ))
            }

            let why = AIChat.text(root["why"])
            let proposal = EditProposal(
                entryID: entry.persistentModelID,
                headline: EditRules.Read.headline(entry),
                reason: why.isEmpty ? "AI 从最近几笔里挑的这一条。" : why,
                changes: changes,
                patch: patch,
                origin: .ai(config.model)
            )
            guard !proposal.isNoop else { return .failure("这句话改完和原来一样") }
            return .success(proposal)
        }
    }
}

// MARK: - 落实改动 & 撤销

enum EditApplier {
    /// 改之前抄一份，撤销时按字段写回去（不删不建，id、对账状态都不动）
    struct Snapshot {
        let amount: Double
        let note: String
        let category: String
        let isExpense: Bool
        let isSettled: Bool
        let dueDate: Date?
    }

    static func snapshot(of entry: LedgerEntry) -> Snapshot {
        Snapshot(
            amount: entry.amount,
            note: entry.note,
            category: entry.category,
            isExpense: entry.isExpense,
            isSettled: entry.isSettled,
            dueDate: entry.dueDate
        )
    }

    static func apply(_ proposal: EditProposal, to entry: LedgerEntry) {
        let patch = proposal.patch
        if let amount = patch.amount { entry.amount = amount }
        if let note = patch.note { entry.note = note }
        if let category = patch.category { entry.category = category }
        if let isExpense = patch.isExpense {
            entry.isExpense = isExpense
            // 收款才有「未收」；改成支出就是已经付掉了
            if isExpense { entry.isSettled = true }
        }
        if let isSettled = patch.isSettled, !entry.isExpense {
            entry.isSettled = isSettled
            if isSettled {
                entry.dueDate = nil
            } else if entry.dueDate == nil {
                entry.dueDate = Calendar.current.date(byAdding: .day, value: 7, to: .now)
            }
        }
    }

    static func restore(_ snapshot: Snapshot, to entry: LedgerEntry) {
        entry.amount = snapshot.amount
        entry.note = snapshot.note
        entry.category = snapshot.category
        entry.isExpense = snapshot.isExpense
        entry.isSettled = snapshot.isSettled
        entry.dueDate = snapshot.dueDate
    }
}
