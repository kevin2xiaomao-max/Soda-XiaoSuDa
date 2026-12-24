import Foundation
import SwiftData

struct AICard: Identifiable {
    enum Kind {
        case entry
        case todo
    }

    let id = UUID()
    var kind: Kind
    var amountText: String = ""
    /// 客户当场已经掏出来的钱（「先付 86」）：0 或不填就是一分没付
    var paidText: String = ""
    var isExpense: Bool = true
    var category: String = "进货"
    var note: String = ""
    var customerName: String?
    /// 收款是不是已经收到：语音说「还没收钱」时不能默认已收
    var isSettled: Bool = true
    /// 从晨报拆出来时的排单理由（例如「逾期 6 天，排在前面」）
    var planReason: String?
    /// 从已有待办拆出来的卡：保存时改这条待办，而不是新增
    var linkedTodoID: PersistentIdentifier?
    /// 这张卡是本地规则读的还是 AI 读的：只用来在卡上标注，不影响落账
    var origin: AICardOrigin = .local
    var entryDate = Date.now
    var paymentChannel = "微信"
    var ownerID: PersistentIdentifier?
    var reviewNeeded = false
}

enum AICardOrigin {
    case local
    case ai
}

extension AICard {
    /// 落账的一笔：拆账时一张卡会变成两笔
    struct LedgerPart {
        let amount: Double
        let isSettled: Bool
        let note: String
    }

    static func moneyValue(_ text: String) -> Double? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.range(of: #"^(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]{0,2})?$"#,
                        options: .regularExpression) != nil,
              let value = Double(raw.replacingOccurrences(of: ",", with: "")),
              value.isFinite, (value * 100).isFinite, value + 0.01 > value else { return nil }
        return value
    }

    var amountValue: Double { Self.moneyValue(amountText) ?? 0 }
    var paidValue: Double { Self.moneyValue(paidText) ?? 0 }
    var exceedsTotal: Bool { !isExpense && amountValue > 0 && paidValue > amountValue }
    var paidIsInvalid: Bool {
        !isExpense && !paidText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && Self.moneyValue(paidText) == nil
    }

    /// 要拆的话给出两笔的金额（已收 / 待收）；不需要拆就是 nil
    var splitPreview: (paid: Double, unpaid: Double)? {
        guard kind == .entry, !isExpense, !paidIsInvalid else { return nil }
        let total = amountValue
        let paid = paidValue
        guard total.isFinite, paid.isFinite, total > 0, paid > 0, paid < total else { return nil }
        return (paid, ((total - paid) * 100).rounded() / 100)
    }

    /// 这张卡落账后的形态：
    /// - 已付 0：一笔，收没收看「还没收到钱」那个开关；
    /// - 已付满额（或多付）：一笔，按收齐算；
    /// - 中间的才拆成「已收 paid」+「待收 余款」两笔。
    func ledgerParts() -> [LedgerPart] {
        let total = amountValue
        guard kind == .entry, !paidIsInvalid, total.isFinite, total > 0 else { return [] }

        if let split = splitPreview {
            let base = note.trimmingCharacters(in: .whitespacesAndNewlines)
            return [
                LedgerPart(amount: split.paid, isSettled: true, note: base),
                LedgerPart(
                    amount: split.unpaid,
                    isSettled: false,
                    note: base.isEmpty ? "余款" : base + " · 余款"
                )
            ]
        }

        let settled = isExpense ? true : (paidValue >= total ? true : isSettled)
        return [LedgerPart(amount: total, isSettled: settled, note: note)]
    }
}

/// 把一句话变成确认卡：解析 → 客户名匹配 → 一张卡一张卡地摆出来
/// （抽成工厂是为了让语料回归能跑同一条管线，而不是另写一份）
enum AICardFactory {
    static func cards(for input: String, customers: [Customer]) -> [AICard] {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        var result: [AICard] = []

        for clause in AIEngine.split(trimmed) {
            if let parsed = VoiceEntryParser.parse(clause) {
                result.append(
                    AICard(
                        kind: .entry,
                        amountText: parsed.amount.plainAmount,
                        paidText: parsed.paid.map { $0.plainAmount } ?? "",
                        isExpense: parsed.isExpense,
                        category: parsed.category,
                        note: clause,
                        customerName: CustomerMatcher.match(clause, in: customers)?.name,
                        isSettled: parsed.isSettled
                    )
                )
            } else if clause.count >= 2 {
                result.append(AICard(kind: .todo, note: clause))
            }
        }

        if result.isEmpty {
            result = [AICard(kind: .todo, note: trimmed)]
        }
        return result
    }
}

enum AIEngine {
    /// 复合意图：一句话里可能有多件事
    static func split(_ text: String) -> [String] {
        let separators = ["。", "；", ";", "\n", "，还有", "，然后", "，另外", "，顺便", "，还", "，又"]
        var parts = [text]
        for separator in separators {
            parts = parts.flatMap { $0.components(separatedBy: separator) }
        }
        return parts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
