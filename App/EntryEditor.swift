import SwiftUI
import SwiftData

/// 开「记一笔」时带进去的初始内容（语音解析、列表入口，或编辑已有的那一笔）
struct EntryDraft: Identifiable {
    let id = UUID()
    var amountText: String = ""
    var isExpense: Bool = false
    var category: String = Categories.income[0]
    var note: String = ""
    var customer: Customer?
    var isSettled: Bool = true
    var dueDate: Date?
    var date: Date = .now
    var nature: String = ""
    var channel: String = "微信"
    /// 编辑已有账目时带上这一条；nil 就是新记一笔
    var editingEntry: LedgerEntry?
}

extension EntryDraft {
    /// 从已有账目回填，保存时改这一条而不是新建
    init(entry: LedgerEntry) {
        self.init(
            amountText: entry.amount.plainAmount,
            isExpense: entry.isExpense,
            category: entry.category,
            note: entry.note,
            customer: entry.customer,
            isSettled: entry.isSettled,
            dueDate: entry.dueDate,
            date: entry.date,
            nature: entry.nature,
            channel: entry.channel
        )
        editingEntry = entry
    }
}

struct AddEntryView: View {
    @Environment(\.limber) private var limber
    @State private var entryPhase: SodaOperationPhase = .idle
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query(sort: [SortDescriptor(\Customer.createdAt)])
    private var customers: [Customer]

    /// 有值就是「改这一笔」，没值就是「记一笔」
    private let editingEntry: LedgerEntry?

    @State private var amountText: String
    @State private var isExpense: Bool
    @State private var category: String
    @State private var note: String
    @State private var selectedCustomer: Customer?
    @State private var isUnpaid: Bool
    @State private var dueDate: Date
    @State private var date: Date
    @State private var nature: String
    @State private var channel: String
    /// 按键弹跳：每按一位放大到 1.06，删一位缩到 0.94，再弹回 1
    @State private var amountPulse: CGFloat = 1
    @State private var pulseTask: Task<Void, Never>?

    init(draft: EntryDraft) {
        editingEntry = draft.editingEntry
        _amountText = State(initialValue: draft.amountText)
        _isExpense = State(initialValue: draft.isExpense)
        _category = State(initialValue: draft.category)
        _note = State(initialValue: draft.note)
        _selectedCustomer = State(initialValue: draft.customer)
        _isUnpaid = State(initialValue: !draft.isSettled)
        _dueDate = State(
            initialValue: draft.dueDate
                ?? Calendar.current.date(byAdding: .day, value: 7, to: .now)
                ?? .now
        )
        _date = State(initialValue: draft.date)
        _nature = State(
            initialValue: draft.isExpense
                ? (draft.nature.isEmpty ? Business.nature(for: draft.category) : draft.nature)
                : (draft.nature.isEmpty ? "成本" : draft.nature)
        )
        _channel = State(initialValue: draft.channel.isEmpty ? "微信" : draft.channel)
    }

    private var amount: Double? {
        let cleaned = amountText
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard let value = Double(cleaned), value.isFinite, value > 0 else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("金额") {
                    AmountReadout(text: amountText, pulse: amountPulse)

                    // 快捷金额：50 / 100 / 200 / 500，点一下直接填进金额（不改类型、不落账）
                    AmountQuickChips(text: amountText) { value in
                        amountText = value.plainAmount
                        pulse(up: true)
                    }

                    Picker("类型", selection: $isExpense) {
                        Text("收款").tag(false)
                        Text("支出").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                .paperRowFill()

                Section("来往") {
                    Picker("客户", selection: $selectedCustomer) {
                        Text("散客（不记名）").tag(Customer?.none)
                        ForEach(customers) { customer in
                            Text(customer.name).tag(Optional(customer))
                        }
                    }

                    Picker("分类", selection: $category) {
                        ForEach(Categories.list(isExpense: isExpense), id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }

                    if isExpense {
                        Picker("支出性质", selection: $nature) {
                            Text("成本").tag("成本")
                            Text("经营").tag("经营")
                        }
                    } else {
                        Picker("收款渠道", selection: $channel) {
                            ForEach(Business.channels, id: \.self) { name in
                                Text(name).tag(name)
                            }
                        }
                    }

                    DatePicker("日期", selection: $date, displayedComponents: .date)
                }
                .paperRowFill()

                if !isExpense {
                    Section {
                        Toggle("还没收到钱", isOn: $isUnpaid.animation())
                        if isUnpaid {
                            DatePicker("约定收款日", selection: $dueDate, displayedComponents: .date)
                        }

                        Text("开着这个开关，这笔钱会进「待收」，过了约定日会标成逾期。")
                            .formNote()
                    } header: {
                        Text("收款")
                    }
                    .paperRowFill()
                }

                Section("备注") {
                    TextField("备注（可选）", text: $note, axis: .vertical)
                        .lineLimit(1...3)
                    VoiceFill(text: $note, buttonTitle: "语音说备注")
                }
                .paperRowFill()

                if let editingEntry {
                    Section {
                        Button("删掉这一笔", role: .destructive) {
                            guard SaveHelper.transaction(context, "删除这一笔", change: { context.delete(editingEntry) }) else { return }
                            Feedback.play(.deleted)
                            dismiss()
                        }

                        Text("删掉就找不回来了。只是钱还没收到的话，把上面的「还没收到钱」打开就好。")
                            .formNote()
                    }
                    .paperRowFill()
                }
            }
            .navigationTitle(editingEntry == nil ? "记一笔" : "改这一笔")
            .navigationBarTitleDisplayMode(.inline)
            .paperBackground()
            // 自己画的金额键盘：贴在底部，不弹系统键盘
            .safeAreaInset(edge: .bottom, spacing: 0) {
                AmountKeypad(onKey: pressKey)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editingEntry == nil ? "记上" : "存下") { save() }
                        .disabled(amount == nil || !entryPhase.canStart)
                }
            }
            .onChange(of: isExpense) { _, newValue in
                category = Categories.list(isExpense: newValue)[0]
                nature = Business.nature(for: category)
            }
            .onChange(of: category) { _, newValue in
                nature = Business.nature(for: newValue)
            }
        }
    }

    // MARK: 金额键盘

    /// 每按一位：数字弹簧弹一下、金额滚一下；删一位反向收缩。
    /// 只管把字改对，动画只是跟着变——连按不会排队
    private func pressKey(_ key: AmountKey) {
        guard entryPhase.canStart else { return }
        let old = amountText
        switch key {
        case .digit(let digit):
            append("\(digit)")
        case .dot:
            guard !amountText.contains(".") else { return }
            amountText = amountText.isEmpty ? "0." : amountText + "."
        case .delete:
            guard !amountText.isEmpty else { return }
            amountText.removeLast()
        }

        guard old != amountText else { return }
        Haptics.tap()
        pulse(up: key != .delete)
    }

    private func append(_ piece: String) {
        guard amountText.count < 9 else { return }
        if let dot = amountText.firstIndex(of: ".") {
            let decimals = amountText.distance(from: dot, to: amountText.endIndex) - 1
            guard decimals < 2 else { return }
        }
        if amountText == "0" { amountText = "" }
        amountText += piece
    }

    private func pulse(up: Bool) {
        pulseTask?.cancel()
        guard !reduceMotion, limber != .simple else { amountPulse = 1; return }
        let delta: CGFloat = limber == .lively ? 0.05 : 0.025
        withAnimation(limber.press(true)) { amountPulse = up ? 1 + delta : 1 - delta }

        pulseTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled else { return }
            withAnimation(limber.press(false)) { amountPulse = 1 }
        }
    }

    private func save() {
        guard let amount, entryPhase.canStart else { return }
        entryPhase = .working
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let settled = isExpense ? true : !isUnpaid
        let due = (!isExpense && isUnpaid) ? dueDate : nil

        var saved: LedgerEntry?
        guard SaveHelper.transaction(context, editingEntry == nil ? "这一笔" : "这一笔的改动", change: {
            if let entry = editingEntry {
                entry.amount = amount
                entry.isExpense = isExpense
                entry.category = category
                entry.note = cleanNote
                entry.date = date
                entry.isSettled = settled
                entry.dueDate = due
                entry.customer = selectedCustomer
                entry.channel = channel
                entry.nature = isExpense ? nature : ""
                saved = entry
            } else {
                let entry = LedgerEntry(
                    amount: amount,
                    isExpense: isExpense,
                    category: category,
                    note: cleanNote,
                    date: date,
                    isSettled: settled,
                    dueDate: due,
                    customer: selectedCustomer,
                    channel: channel,
                    nature: isExpense ? nature : ""
                )
                context.insert(entry)
                saved = entry
            }

            // 写不进去就停在原地：金额、备注、客户都还在，改完再按一次
        }), let saved else {
            entryPhase = .failed
            return
        }
        entryPhase = .succeeded
        Feedback.play(.saved)

        // 新记的一笔：等弹层收完再播灵动岛提示条（已记账 + 客户名）和那段小卡回执。
        // 改已有的一笔只存不打扰
        if editingEntry == nil {
            let title = cleanNote.isEmpty ? category : cleanNote
            let subtitle = selectedCustomer?.nameLine
                ?? "\(Categories.name(isExpense: isExpense)) · \(category)"
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(420))
                IslandToastCenter.shared.show(
                    IslandToast(
                        icon: isExpense ? "minus.circle.fill" : "square.and.pencil",
                        title: "已记账 " + Privacy.money(amount),
                        subtitle: subtitle,
                        action: { IslandRouter.shared.open(saved) }
                    )
                )
                EntryCelebration.shared.celebrate(
                    amount: amount,
                    title: title,
                    target: EntryCelebration.tabBarTarget
                )
            }
        }

        dismiss()
    }
}
