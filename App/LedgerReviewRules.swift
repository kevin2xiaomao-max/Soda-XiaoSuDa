import Foundation
import SwiftData

enum LedgerScope: String, CaseIterable {
    case all = "全部", received = "已收", open = "待收", spent = "支出"
    func accepts(expense: Bool, settled: Bool) -> Bool {
        switch self {
        case .all: return true
        case .received: return !expense && settled
        case .open: return !expense && !settled
        case .spent: return expense
        }
    }
}

struct LedgerWindow {
    let start: Date?
    let end: Date?
    let low: Double?
    let high: Double?
    let scope: LedgerScope
    let words: [String]

    init?(from: Date?, to: Date?, minimum: String, maximum: String,
          scope: LedgerScope, query: String, calendar: Calendar = .current) {
        start = from.map { calendar.startOfDay(for: $0) }
        end = to.flatMap { calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: $0)) }
        if to != nil && end == nil { return nil }
        if let start, let end, start >= end { return nil }
        let a = minimum.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = maximum.trimmingCharacters(in: .whitespacesAndNewlines)
        low = AICard.moneyValue(a)
        high = AICard.moneyValue(b)
        if (!a.isEmpty && low == nil) || (!b.isEmpty && high == nil) { return nil }
        if let low, let high, low > high { return nil }
        self.scope = scope
        words = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    func accepts(_ entry: LedgerEntry) -> Bool {
        if entry.isDeleted || !scope.accepts(expense: entry.isExpense, settled: entry.isSettled) { return false }
        if let start, entry.date < start { return false }
        if let end, entry.date >= end { return false }
        if let low, entry.amount < low { return false }
        if let high, entry.amount > high { return false }
        if words.isEmpty { return true }
        let fields = [entry.customer?.name ?? "", entry.category, entry.note, entry.channel]
        return words.allSatisfy { word in fields.contains { $0.localizedCaseInsensitiveContains(word) } }
    }
}

/// Document built on demand. The share sheet receives only what was previewed.
enum CustomerStatementText {
    static func make(_ entries: [LedgerEntry], calendar: Calendar = .current) -> String? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        var paid = Decimal.zero
        var pending = Decimal.zero
        var lines: [String] = []
        for entry in entries where !entry.isDeleted && !entry.isExpense {
            guard entry.amount.isFinite, entry.amount >= 0,
                  let value = Decimal(string: entry.amount.plainAmount, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
            if entry.isSettled { paid += value } else { pending += value }
            let status = entry.isSettled ? "已收" : "待收"
            lines.append(formatter.string(from: entry.date) + "  " + status + "  ¥" + entry.amount.plainAmount)
        }
        guard !lines.isEmpty else { return nil }
        func yuan(_ value: Decimal) -> String { "¥" + NSDecimalNumber(decimal: value).stringValue }
        return (["客户对账单 · \(lines.count) 笔", "合计 " + yuan(paid + pending),
                 "已收 " + yuan(paid) + "  待收 " + yuan(pending), ""] + lines).joined(separator: "\n")
    }
}

/// A collision asks for confirmation. It never merges or removes sales.
struct LedgerFingerprint: Hashable {
    let day: Date
    let owner: PersistentIdentifier?
    let expense: Bool
    let category: String
    let amount: Double

    init(date: Date, owner: PersistentIdentifier?, expense: Bool, category: String, amount: Double) {
        self.day = Calendar.current.startOfDay(for: date)
        self.owner = owner
        self.expense = expense
        self.category = category
        self.amount = (amount * 100).rounded()
    }

    init(_ entry: LedgerEntry) {
        self.init(date: entry.date, owner: entry.customer?.persistentModelID,
                  expense: entry.isExpense, category: entry.category, amount: entry.amount)
    }

    static func possibleRepeat(cards: [AICard], existing: [LedgerEntry]) -> Bool {
        var keys = Set<LedgerFingerprint>()
        for card in cards where card.kind == .entry {
            let amounts = Set([card.amountValue] + card.ledgerParts().map(\.amount))
            for value in amounts {
                let key = LedgerFingerprint(date: card.entryDate, owner: card.ownerID,
                                            expense: card.isExpense, category: card.category, amount: value)
                if !keys.insert(key).inserted { return true }
            }
        }
        guard !keys.isEmpty else { return false }
        let days = Set(keys.map(\.day))
        let calendar = Calendar.current
        return existing.contains {
            !$0.isDeleted && days.contains(calendar.startOfDay(for: $0.date)) && keys.contains(LedgerFingerprint($0))
        }
    }
}

extension AICard.LedgerPart {
    func makeEntry(expense: Bool, category: String, date: Date, dueDate: Date?,
                   customer: Customer?, channel: String, nature: String) -> LedgerEntry {
        LedgerEntry(amount: amount, isExpense: expense, category: category,
                    note: note, date: date, isSettled: expense || isSettled,
                    dueDate: expense || isSettled ? nil : dueDate, customer: customer,
                    channel: channel, nature: expense ? nature : "")
    }
}
