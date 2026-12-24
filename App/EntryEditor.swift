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
    var paidText: String = ""
    /// 编辑已有账目时带上这一条；nil 就是新记一笔
    var editingEntry: LedgerEntry?
}

extension EntryDraft {
    init(repeating entry: LedgerEntry, today: Date = .now) {
        self.init(amountText: entry.amount.plainAmount, isExpense: entry.isExpense,
                  category: entry.category, note: entry.note, customer: entry.customer,
                  isSettled: entry.isExpense || entry.isSettled, date: today,
                  nature: entry.nature, channel: entry.channel)
    }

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
    @State private var paidText: String
    @FocusState private var writingPaid: Bool
    @State private var customDue: Bool
    @State private var isUnpaid: Bool
    @State private var dueDate: Date
    @State private var date: Date
    @State private var nature: String
    @State private var channel: String
    /// 按键弹跳：每按一位放大到 1.06，删一位缩到 0.94，再弹回 1
    @State private var amountPulse: CGFloat = 1
    @State private var pulseTask: Task<Void, Never>?

    @Binding private var deletionUndo: UndoBanner?
    @State private var baseline: EditApplier.Snapshot?
    @State private var confirmingDuplicate = false
    @State private var continueAfterCheck = false
    @State private var confirmingDelete = false
    @State private var expanded = false
    @State private var consecutiveCount = 0
    @FocusState private var writingNote: Bool
    @AppStorage("soda.recentIncome") private var incomeHistory = ""
    @AppStorage("soda.recentExpense") private var expenseHistory = ""

    init(draft: EntryDraft, undo: Binding<UndoBanner?> = .constant(nil)) {
        _deletionUndo = undo
        editingEntry = draft.editingEntry
        _baseline = State(initialValue: draft.editingEntry.map { EditApplier.snapshot(of: $0) })
        _amountText = State(initialValue: draft.amountText)
        _isExpense = State(initialValue: draft.isExpense)
        _category = State(initialValue: draft.category)
        _note = State(initialValue: draft.note)
        _selectedCustomer = State(initialValue: draft.customer)
        _paidText = State(initialValue: draft.paidText)
        _customDue = State(initialValue: draft.editingEntry != nil && draft.dueDate != nil)
        _isUnpaid = State(initialValue: !draft.isSettled || !draft.paidText.isEmpty)
        _dueDate = State(
            initialValue: draft.dueDate
                ?? Calendar.current.date(byAdding: .day, value: 7, to: draft.date)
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
            .replacingOccurrences(of: "¥", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard let value = AICard.moneyValue(cleaned), value > 0 else { return nil }
        return value
    }

    private var payment: AICard {
        AICard(kind: .entry, amountText: amount?.plainAmount ?? "",
               paidText: editingEntry == nil && isUnpaid && !isExpense ? paidText : "",
               isExpense: isExpense, note: note.trimmingCharacters(in: .whitespacesAndNewlines), isSettled: !isUnpaid)
    }

    private var invalidPayment: Bool { payment.paidIsInvalid || payment.exceedsTotal }

    var body: some View {
        NavigationStack {
            Form {
                Section("金额") {
                    Button { writingNote = false; writingPaid = false } label: {
                        AmountReadout(text: amountText, pulse: amountPulse)
                    }.buttonStyle(.plain).accessibilityHint("显示金额键盘")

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

                Section {
                    categoryStrip
                    Picker("客户", selection: $selectedCustomer) {
                        Text("散客").tag(Customer?.none)
                        ForEach(customers) { customer in
                            Text(customer.name).tag(Optional(customer))
                        }
                    }
                    if !isExpense {
                        Toggle("待收", isOn: $isUnpaid.animation())
                        if isUnpaid {
                            if editingEntry == nil {
                                HStack {
                                    Text("已收")
                                    TextField("0.00", text: $paidText)
                                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                        .focused($writingPaid).accessibilityLabel("已收金额")
                                }
                                if invalidPayment {
                                    Text(payment.exceedsTotal ? "已收金额不能超过总额" : "请核对已收金额")
                                        .foregroundStyle(Warning.ink)
                                } else if let split = payment.splitPreview {
                                    LabeledContent("余款", value: Privacy.money(split.unpaid))
                                } else if payment.paidValue > 0 && amount != nil {
                                    Text("已收齐")
                                }
                            }
                            if payment.paidValue == 0 || payment.splitPreview != nil {
                                DatePicker("约定收款日", selection: Binding(
                                    get: { dueDate },
                                    set: { dueDate = $0; customDue = true }
                                ), displayedComponents: .date)
                            }
                        }
                    }
                }.paperRowFill()

                Section("备注") {
                    TextField("备注（可选）", text: $note, axis: .vertical)
                        .focused($writingNote)
                        .lineLimit(1...3)
                    VoiceFill(text: $note, buttonTitle: "语音说备注")
                }
                .paperRowFill()

                Section {
                    DisclosureGroup(isExpanded: $expanded) {
                        DatePicker("日期", selection: $date, displayedComponents: .date)
                        if isExpense {
                            Picker("支出性质", selection: $nature) {
                                Text("成本").tag("成本")
                                Text("经营").tag("经营")
                            }
                        } else {
                            Picker("收款渠道", selection: $channel) {
                                ForEach(Business.channels, id: \.self) { Text($0).tag($0) }
                            }
                        }
                    } label: {
                        HStack {
                            Text("更多")
                            Spacer()
                            Text(date.formatted(date: .numeric, time: .omitted) + " · " + (isExpense ? nature : channel))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }.paperRowFill()

                if editingEntry != nil {
                    Section {
                        Button("删除这笔账", role: .destructive) { confirmingDelete = true }
                    }.paperRowFill()
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .alert("当天已有相似账目", isPresented: $confirmingDuplicate) {
                Button("返回核对", role: .cancel) {}
                Button("仍然记一笔") { save(continuing: continueAfterCheck, checked: true) }
            } message: { Text("客户、分类和金额相同。") }
            .confirmationDialog("删除这笔账？", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("删除", role: .destructive) { deleteEntry() }
                Button("取消", role: .cancel) {}
            }
            .navigationTitle(editingEntry == nil ? "记一笔" : "改这一笔")
            .navigationBarTitleDisplayMode(.inline)
            .paperBackground()
            // 自己画的金额键盘：贴在底部，不弹系统键盘
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !writingNote && !writingPaid {
                    VStack(spacing: 0) {
                        if editingEntry == nil {
                            HStack {
                                if consecutiveCount > 0 {
                                    Text("已记 \(consecutiveCount) 笔").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("记上并继续") { save(continuing: true) }
                                    .frame(minHeight: 44).disabled(amount == nil || invalidPayment || !entryPhase.canStart)
                            }.padding(.horizontal, 16)
                        }
                        AmountKeypad(onKey: pressKey)
                    }.background(Paper.background)
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { writingNote = false; writingPaid = false }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editingEntry == nil ? "记上" : "存下") { save() }
                        .disabled(amount == nil || invalidPayment || !entryPhase.canStart)
                }
            }
            .onChange(of: date) { _, newDate in
                if !customDue { dueDate = Calendar.current.date(byAdding: .day, value: 7, to: newDate) ?? newDate }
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
        amountText = AmountInput.next(old, key)
        guard old != amountText else { return }
        Haptics.tap()
        pulse(up: key != .delete)
    }

    private var categoryOrder: [String] {
        let all = Categories.list(isExpense: isExpense)
        let history = (isExpense ? expenseHistory : incomeHistory).split(separator: "|").map(String.init)
        let recent = history.filter { all.contains($0) }
        return recent + all.filter { !recent.contains($0) }
    }

    private var categoryStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(categoryOrder, id: \.self) { name in
                        Button { category = name } label: {
                            Text(name).font(.subheadline.weight(.medium))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .foregroundStyle(category == name ? Paper.background : Color.primary)
                                .background(category == name ? Color.primary : Color.secondary.opacity(0.09), in: Capsule())
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain).id(name)
                            .accessibilityAddTraits(name == category ? .isSelected : [])
                    }
                }
            }
            .onAppear { proxy.scrollTo(category, anchor: .center) }
            .onChange(of: category) { _, name in proxy.scrollTo(name, anchor: .center) }
        }
    }

    private func currentRecordIsValid() -> Bool {
        if let entry = editingEntry {
            guard !entry.isDeleted, entry.modelContext === context, let baseline,
                  EditApplier.snapshot(of: entry) == baseline else {
                AlertPresenter.present(title: "账目已变更", message: "请关闭后重新打开这笔账。")
                return false
            }
        }
        return true
    }

    private func deleteEntry() {
        guard currentRecordIsValid(), let entry = editingEntry, !entry.isDeleted else { return }
        let snapshot = entry.snapshot
        let db = context
        guard SaveHelper.transaction(db, "删除账目", change: { db.delete(entry) }) else { return }
        deletionUndo = UndoBanner(message: "已删除账目") { snapshot.restore(in: db) }
        Feedback.play(.deleted)
        dismiss()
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

    private func save(continuing: Bool = false, checked: Bool = false) {
        guard let amount, !invalidPayment, entryPhase.canStart else { return }
        guard currentRecordIsValid() else { return }
        if let customer = selectedCustomer, customer.isDeleted || customer.modelContext !== context {
            AlertPresenter.present(title: "客户已变更", message: "请重新选择客户。")
            return
        }
        var card = payment
        card.entryDate = date
        card.ownerID = selectedCustomer?.persistentModelID
        card.category = category
        if editingEntry == nil && !checked {
            let lower = Calendar.current.startOfDay(for: date)
            guard let upper = Calendar.current.date(byAdding: .day, value: 1, to: lower) else { return }
            do {
                let descriptor = FetchDescriptor<LedgerEntry>(predicate: #Predicate<LedgerEntry> { $0.date >= lower && $0.date < upper })
                if LedgerFingerprint.possibleRepeat(cards: [card], existing: try context.fetch(descriptor)) {
                    continueAfterCheck = continuing
                    confirmingDuplicate = true
                    return
                }
            } catch {
                AlertPresenter.present(title: "查重失败", message: "账目未保存，请重试。")
                return
            }
        }
        let parts = card.ledgerParts()
        guard editingEntry != nil || !parts.isEmpty else { return }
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
                for part in parts {
                    let entry = part.makeEntry(
                        expense: isExpense, category: category, date: date,
                        dueDate: dueDate, customer: selectedCustomer,
                        channel: channel, nature: isExpense ? nature : ""
                    )
                    context.insert(entry)
                    saved = entry
                }
            }

            // 写不进去就停在原地：金额、备注、客户都还在，改完再按一次
        }), let saved else {
            entryPhase = .failed
            return
        }
        entryPhase = .succeeded
        Feedback.play(.saved)
        let history = ([category] + categoryOrder.filter { $0 != category }).prefix(4).joined(separator: "|")
        if isExpense { expenseHistory = history } else { incomeHistory = history }
        if continuing && editingEntry == nil {
            consecutiveCount += parts.count
            paidText = ""
            customDue = false
            writingPaid = false
            amountText = ""
            note = ""
            selectedCustomer = nil
            isUnpaid = false
            dueDate = Calendar.current.date(byAdding: .day, value: 7, to: date) ?? date
            entryPhase = .idle
            return
        }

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
