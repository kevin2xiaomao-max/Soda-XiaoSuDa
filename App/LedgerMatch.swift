import SwiftUI
import SwiftData

enum LedgerMatch {
    static func owners(_ source: String, _ customers: [Customer]) -> [Customer] {
        let text = source.replacingOccurrences(of: " ", with: "")
        let exact = customers.filter { customer in
            [customer.name, customer.nameLine].contains { raw in
                let name = raw.replacingOccurrences(of: " ", with: "")
                return !name.isEmpty && text.localizedCaseInsensitiveContains(name)
            }
        }
        if !exact.isEmpty { return exact }
        guard let match = CustomerMatcher.match(text, in: customers) else { return [] }
        let prefix = String(match.nameLine.prefix(2))
        return customers.filter { $0.nameLine.hasPrefix(prefix) }
    }

    // Mask locally recognized short forms too. PrivateTransport still redacts the entire request.
    static func transportText(_ source: String, customers: [Customer]) -> String {
        var aliases: Set<String> = []
        for customer in owners(source, customers) {
            for raw in [customer.name, customer.nameLine] where !raw.isEmpty {
                let name = raw.replacingOccurrences(of: " ", with: "")
                aliases.insert(raw)
                if name.count >= 2 {
                    for count in stride(from: name.count, through: 2, by: -1) {
                        let prefix = String(name.prefix(count))
                        if source.localizedCaseInsensitiveContains(prefix) { aliases.insert(prefix); break }
                    }
                }
            }
        }
        return aliases.sorted { $0.count > $1.count }.reduce(source) {
            $0.replacingOccurrences(of: $1, with: "〔已隐藏〕", options: .caseInsensitive)
        }
    }

    static func enrich(_ cards: [AICard], source: String, customers: [Customer],
                       reference: Date, cloud: Bool) -> [AICard] {
        let count = cards.filter { $0.kind == .entry }.count
        let clauses = AIEngine.split(source)
        let overall = LedgerHints(source, now: reference)
        return cards.map { original in
            guard original.kind == .entry else { return original }
            var card = original
            let localText = count == 1 && clauses.count == 1 ? source : original.note
            let hints = LedgerHints(localText, now: reference)
            card.entryDate = hints.date
            card.paymentChannel = hints.channel ?? "微信"
            let matches = owners(localText, customers)
            card.customerName = nil
            card.ownerID = nil
            if matches.count == 1, let owner = matches.first {
                card.customerName = owner.name
                card.ownerID = owner.persistentModelID
            }
            card.reviewNeeded = matches.count > 1 || hints.needsReview
            if cloud && count == 1 && clauses.count == 1 && card.note.contains("〔已隐藏〕") {
                card.note = source
            }
            if cloud && (count > 1 || clauses.count > 1) {
                // A model may reorder rows. Never bind customers by array position.
                card.customerName = nil
                card.ownerID = nil
                card.reviewNeeded = true
            }
            if !hints.dated && overall.dated || hints.channel == nil && overall.channel != nil {
                card.reviewNeeded = true
            }
            return card
        }
    }

    static func requiresChoice(_ source: String, customers: [Customer]) -> Bool {
        let matches = owners(source, customers)
        if matches.count > 1 || LedgerHints(source).needsReview { return true }
        if matches.isEmpty { return !source.contains("刚才") && !source.contains("刚刚") }
        return false
    }

    static func targets(_ text: String, entries: [LedgerEntry], customers: [Customer]) -> [LedgerEntry] {
        let ids = Set(owners(text, customers).map(\.persistentModelID))
        let hint = LedgerHints(text)
        let pool = entries.filter { entry in
            if !ids.isEmpty {
                guard let owner = entry.customer, ids.contains(owner.persistentModelID) else { return false }
            }
            if hint.dated && !hint.needsReview && !Calendar.current.isDate(entry.date, inSameDayAs: hint.date) { return false }
            return !entry.isDeleted
        }.sorted { $0.date > $1.date }
        if text.contains("刚才") || text.contains("刚刚") { return Array(pool.prefix(1)) }
        return pool
    }
}

struct LedgerFields: View {
    @Binding var card: AICard
    let customers: [Customer]

    private func label(_ customer: Customer) -> String {
        guard customers.contains(where: { $0.name == customer.name && $0.persistentModelID != customer.persistentModelID }) else { return customer.name }
        let suffix = String((customer.phone ?? "").filter(\.isNumber).suffix(4))
        let detail = suffix.isEmpty || Privacy.isHidden ? customer.createdAt.formatted() : "尾号 " + suffix
        return customer.name + " · " + detail
    }

    var body: some View {
        DatePicker("日期", selection: $card.entryDate, displayedComponents: .date)
        if !card.isExpense {
            Picker("收款渠道", selection: $card.paymentChannel) {
                ForEach(Business.channels, id: \.self) { Text($0).tag($0) }
            }.pickerStyle(.segmented)
        }
        Picker("客户", selection: Binding<PersistentIdentifier?>(
            get: { card.ownerID },
            set: { id in
                card.ownerID = id
                card.customerName = customers.first { $0.persistentModelID == id }?.name
            }
        )) {
            Text("散客").tag(PersistentIdentifier?.none)
            ForEach(customers) { customer in
                Text(label(customer)).tag(Optional(customer.persistentModelID))
            }
        }.pickerStyle(.menu)
        if card.reviewNeeded {
            Button("已核对日期、客户和渠道") { card.reviewNeeded = false }
                .buttonStyle(.borderless).foregroundStyle(Warning.ink).frame(minHeight: 44)
        }
    }
}

struct LedgerChoice: Identifiable {
    let id = UUID()
    let text: String
    let generation: Int
    let entries: [LedgerEntry]
}

struct LedgerChoiceView: View {
    let choice: LedgerChoice
    let select: (LedgerEntry) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List(Privacy.isHidden ? [] : choice.entries) { entry in
                Button {
                    guard !Privacy.isHidden, !entry.isDeleted else { return }
                    select(entry)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(EditRules.Read.headline(entry))
                        Text(entry.date.formatted() + " · " + Privacy.money(entry.amount))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }.foregroundStyle(.primary)
            }
            .navigationTitle("选择要修改的账目")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }
    }
}
