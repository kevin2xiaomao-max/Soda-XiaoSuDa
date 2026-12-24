import SwiftUI
import SwiftData

struct LedgerReview: View {
    @Query(sort: [SortDescriptor(\LedgerEntry.date, order: .reverse)])
    private var entries: [LedgerEntry]
    @State private var query = ""
    @State private var scope = LedgerScope.all
    @State private var limited = false
    @State private var from = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    @State private var to = Date.now
    @State private var low = ""
    @State private var high = ""
    @State private var draft: EntryDraft?
    @State private var undo: UndoBanner?
    @State private var limit = 60

    var body: some View {
        List {
            if Privacy.isHidden {
                Text("金额已隐藏，查账已暂停")
            } else {
                Section {
                    TextField("客户、备注、分类或渠道", text: $query)
                        .autocorrectionDisabled()
                    Picker("状态", selection: $scope) {
                        ForEach(LedgerScope.allCases, id: \.rawValue) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    Toggle("限定日期", isOn: $limited)
                    if limited {
                        DatePicker("从", selection: $from, displayedComponents: .date)
                        DatePicker("至", selection: $to, displayedComponents: .date)
                    }
                    HStack {
                        TextField("最低金额", text: $low)
                        Text("至").foregroundStyle(.secondary)
                        TextField("最高金额", text: $high).multilineTextAlignment(.trailing)
                    }.keyboardType(.decimalPad)
                }.listRowSeparator(.hidden)
                if let filter = LedgerWindow(from: limited ? from : nil, to: limited ? to : nil,
                                             minimum: low, maximum: high, scope: scope, query: query) {
                    results(entries.filter(filter.accepts))
                } else {
                    Text("请检查日期和金额范围").foregroundStyle(Warning.ink)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("查账").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("重置") {
                    query = ""
                    limited = false
                    scope = .all
                    low = ""
                    high = ""
                    limit = 60
                    from = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
                    to = .now
                }
            }
        }
        .undoInset($undo)
        .sheet(item: $draft) { AddEntryView(draft: $0, undo: $undo) }
        .presentationBlocker("ledger-review", active: draft != nil)
    }

    private func results(_ rows: [LedgerEntry]) -> some View {
        Section("账目 \(rows.count) 笔") {
            ForEach(rows.prefix(limit)) { entry in
                Button { draft = EntryDraft(entry: entry) } label: {
                    LedgerRowView(title: entry.displayTitle,
                        detail: entry.date.formatted(date: .numeric, time: .omitted) + " · " + entry.category,
                        status: StatusDescriptor.entry(entry), amount: entry.amount, isExpense: entry.isExpense)
                }.buttonStyle(.plain)
                .contextMenu { RepeatEntryButton(entry: entry) { draft = $0 } }
            }
            if rows.count > limit { Button("显示更多") { limit += 60 } }
        }
    }
}

struct RepeatEntryButton: View {
    let entry: LedgerEntry
    let present: (EntryDraft) -> Void
    var body: some View {
        if !Privacy.isHidden {
            Button("再记一笔", systemImage: "plus.square.on.square") {
                guard !Privacy.isHidden, !entry.isDeleted, entry.modelContext != nil else { return }
                present(EntryDraft(repeating: entry))
            }
        }
    }
}

struct StatementPreview: View {
    let document: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                if Privacy.isHidden { Text("金额已隐藏") }
                else {
                    Text(document).monospacedDigit().frame(maxWidth: .infinity, alignment: .leading)
                        .lineSpacing(8).padding(24).privacySensitive()
                }
            }
            .navigationTitle("分享预览").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    if !Privacy.isHidden { ShareLink(item: document) { Label("分享", systemImage: "square.and.arrow.up") } }
                }
            }
        }
    }
}
