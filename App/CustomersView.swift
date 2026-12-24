import SwiftUI
import SwiftData

// MARK: - 客户簿

struct CustomersView: View {
    @State private var returnCustomer: PersistentIdentifier?
    /// 从侧边栏整屏打开时走页眉制（App 自己的大标题 + 加客户 + 关闭）
    var asPage: Bool = false

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query(sort: [SortDescriptor(\Customer.createdAt)])
    private var customers: [Customer]

    @State private var showingAdd = false
    /// V5-B：本页搜索（店名、地址、结算约定、电话）
    @State private var scope: CustomerScope = .all
    @State private var query = ""
    @State private var pendingDelete: Customer?
    @State private var confirmingDelete = false

    // V5 修正：汇总口径跟着搜索走。搜了就只算筛出来的 found，
    // 没搜（found == customers）就是全体；欠款算法本身一字未改。
    private var totalDebt: Double {
        found.reduce(0) { $0 + $1.debt }
    }

    private var overdueCount: Int {
        found.reduce(0) { partial, customer in
            partial + customer.outstanding.filter { $0.overdueDays != nil }.count
        }
    }

    private var keyword: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 本页结果：口径和侧边栏的全局搜索一致（名字、结算约定、电话、地址）
    private var found: [Customer] {
        scope == .all ? matches : matches.filter { scope.includes($0) }
    }

    private var matches: [Customer] {
        guard !keyword.isEmpty else { return customers }
        return customers.filter { customer in
            [customer.name, customer.term, customer.phone ?? "", customer.addressLine ?? ""]
                .contains { $0.localizedCaseInsensitiveContains(keyword) }
        }
    }

    /// 还欠着：逾期最久的在前，其次欠得多的在前（同额按建档先后）
    private var owing: [Customer] {
        found.filter { $0.debt > 0 }.sorted { lhs, rhs in
            let l = lhs.worstOverdueDays ?? -1
            let r = rhs.worstOverdueDays ?? -1
            if l != r { return l > r }
            if lhs.debt != rhs.debt { return lhs.debt > rhs.debt }
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
            return lhs.name < rhs.name
        }
    }

    /// 已结清：最近有往来的在前
    private var settled: [Customer] {
        found.filter { $0.debt <= 0 }.sorted { lhs, rhs in
            let l = lhs.lastActivity ?? lhs.createdAt
            let r = rhs.lastActivity ?? rhs.createdAt
            if l != r { return l > r }
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
            return lhs.name < rhs.name
        }
    }

    var body: some View {
        ScrollViewReader { reader in
        List {
            // 搜索入口统一：列表头一格，筛本页这一份数据
            ModuleSearchField(prompt: "搜店名、地址、结算约定、电话", query: $query, label: "搜索客户")

            if !customers.isEmpty {
                SodaFilterRail(options: CustomerScope.allCases, selection: $scope,
                               title: { $0.rawValue }, symbol: { $0.symbol })
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            if customers.isEmpty {
                // 一户都没记：一张空状态卡（图标 + 一句话 + 一个动作），和今天页同一个语气
                Section {
                    EmptyStateView(
                        icon: "person.2",
                        title: "客户簿还空着",
                        message: "把常来的几位记下来，对账时不用翻聊天记录。"
                    ) {
                        Button("记下第一位客户") { showingAdd = true }
                            .buttonStyle(InkSolidButtonStyle())
                    }
                    .cardRow()
                }
            } else if !matches.isEmpty && found.isEmpty {
                Section {
                    EmptyStateView(icon: "line.3.horizontal.decrease.circle",
                                   title: "没有符合「\(scope.rawValue)」的结果",
                                   message: "切回全部，保留当前搜索。") {
                        Button("显示全部") { scope = .all }
                            .buttonStyle(InkSolidButtonStyle())
                    }.cardRow()
                }
            } else if matches.isEmpty {
                Section {
                    ModuleSearchEmptyCard(
                        keyword: keyword,
                        hint: "换个词试试：店名、地址、结算约定、电话都能搜。"
                    ) {
                        query = ""
                    }
                }
            } else {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("待收合计").font(.subheadline.weight(.medium)).foregroundStyle(Color.primary.opacity(0.74))
                        PrivacyAmountText(value: totalDebt, font: PaperType.number, inkOverride: .primary)
                        Text("\(found.count) 位客户 · 当前筛选").font(.caption).foregroundStyle(Color.primary.opacity(0.72))
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(.strong)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    if overdueCount > 0 {
                        LabeledContent("逾期") {
                            Text("\(overdueCount) 笔")
                                .monospacedDigit()
                        }
                        .cardRow(bottom: true)
                    }
                }

                if !owing.isEmpty {
                    Section {
                        rows(owing)
                    } header: {
                        ModuleGroupHeader(
                            title: "还欠着",
                            count: owing.count,
                            unit: "位",
                            tone: overdueCount > 0 ? .warning : .neutral,
                            emphasized: true
                        )
                    }
                }

                if !settled.isEmpty {
                    Section {
                        rows(settled)
                    } header: {
                        ModuleGroupHeader(title: "已结清", count: settled.count, unit: "位")
                    }
                }

                Section {
                    Text(overviewNote)
                        .sectionNote()
                }
            }
        }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Radius.gap)
            .paperBackground()
            .onAppear {
                guard let key = returnCustomer else { return }
                returnCustomer = nil
                if found.contains(where: { $0.persistentModelID == key }) {
                    reader.scrollTo(key)
                }
            }
        }
            .navigationTitle(asPage ? "" : "客户")
            // 四个 Tab 页自己画标题、收了系统导航栏；这一页是推入的，得把导航栏要回来
            .toolbar(asPage ? .hidden : .visible, for: .navigationBar)
            // 从侧边栏整屏打开：壁纸一通到底，页眉用 App 自己的
            .pageChrome("客户", enabled: asPage) {
                PageActionButton(icon: "person.badge.plus", label: "加客户") {
                    showingAdd = true
                }
                PageCloseButton(label: "关闭客户簿") { dismiss() }
            }
            .toolbar {
                if !asPage {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showingAdd = true
                        } label: {
                            RoundIconLabel(icon: "person.badge.plus")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("加客户")
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
            .sheet(isPresented: $showingAdd) {
                AddCustomerView()
            }
            .confirmationDialog(
                "删除这个户头？",
                isPresented: $confirmingDelete,
                titleVisibility: .visible,
                presenting: pendingDelete
            ) { customer in
                Button("删掉户头", role: .destructive) { delete(customer) }
                Button("算了", role: .cancel) { pendingDelete = nil }
            } message: { customer in
                Text(deleteMessage(for: customer))
            }
            // NAV-02：本页局部 sheet / 删除确认框汇总上报
            .presentationBlocker("customers", active: showingAdd || confirmingDelete)
    }

    // MARK: V5-B 分组的行

    /// 一组的行：点进详情（资料与关联往来都在那一页），左滑删户头（删户头不删账，先问一句）
    @ViewBuilder
    private func rows(_ items: [Customer]) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, customer in
            NavigationLink {
                CustomerDetailView(customer: customer)
                    .onAppear { returnCustomer = customer.persistentModelID }
            } label: {
                customerRow(customer)
            }
            .id(customer.persistentModelID)
            .cardRow(top: index == 0, bottom: index == items.count - 1)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("删除户头", systemImage: "trash", role: .destructive) {
                    // 先问一句：删户头不删账，账会转成散客
                    pendingDelete = customer
                    confirmingDelete = true
                }
            }
        }
    }

    /// 卡片下面一句脚注（和备忘、配送列表同一个脚注样式）
    private var overviewNote: String {
        if !keyword.isEmpty {
            return "在本页 \(customers.count) 位客户里筛出 \(found.count) 位。"
        }
        var parts = ["共 \(customers.count) 位"]
        if overdueCount > 0 { parts.append("逾期 \(overdueCount) 笔") }
        parts.append("点一行看往来，左滑删户头")
        return parts.joined(separator: " · ")
    }

    /// 删客户只删户头：名下的账全都保留，只是不再挂在谁名下
    private func deleteMessage(for customer: Customer) -> String {
        let rows = customer.entries
        guard !rows.isEmpty else {
            return "「\(customer.nameLine)」名下没有账目，删掉就没了。"
        }
        let unsettled = rows.filter { !$0.isExpense && !$0.isSettled }.count
        var line = "名下的 \(rows.count) 笔账会保留，转成散客，不跟着删。"
        if unsettled > 0 {
            line += "其中 \(unsettled) 笔还没收到钱，转到散客后仍在待收里。"
        }
        return line
    }

    private func delete(_ customer: Customer) {
        // 先把账目从户头下摘下来（删关系不删账），再删户头
        let rows = customer.entries
        guard SaveHelper.transaction(context, "删除户头", change: {
            rows.forEach { $0.customer = nil }
            context.delete(customer)
        }) else { return }
        Feedback.play(.deleted)
        pendingDelete = nil
    }

    /// 一行只占两行：店名一行（超长截断），逾期挂在名字下面的橙胶囊里，
    /// 地址 + 结算约定跟在一行灰色小字里
    private func customerRow(_ customer: Customer) -> some View {
        var parts: [String] = []
        if let address = customer.addressLine, !address.isEmpty { parts.append(address) }
        parts.append(customer.term.isEmpty ? "未约定结算" : customer.term)

        let subtitle = parts.joined(separator: " · ")
        let debt = customer.debt
        let status = customer.worstOverdueDays.map { StatusDescriptor.overdue(days: $0) }

        return NameLineRow(
            title: customer.nameLine,
            subtitle: subtitle,
            amount: debt > 0 ? debt : nil,
            trailingText: debt > 0 ? nil : "已结清",
            status: status
        )
        .accessibilityLabel(
            "\(customer.nameLine)，\(debt > 0 ? "还欠 " + Privacy.money(debt) : "已结清")"
                + (status.map { "，\($0.spoken)" } ?? "")
                + "，\(subtitle)"
        )
    }
}

// MARK: - 一户的账

struct CustomerDetailView: View {
    @State private var arranging = false
    private struct Statement: Identifiable {
        let id = UUID()
        let text: String
    }
    @State private var statement: Statement?
    @Environment(\.modelContext) private var context

    @Bindable var customer: Customer

    @State private var draft: EntryDraft?
    /// 删掉的往来：4.5 秒内抽得回来
    @State private var undo: UndoBanner?

    private var sortedEntries: [LedgerEntry] {
        customer.entries.sorted { $0.date > $1.date }
    }

    private var dealTotal: Double {
        customer.entries
            .filter { !$0.isExpense }
            .reduce(0) { $0 + $1.amount }
    }

    var body: some View {
        let rows = sortedEntries
        return ScrollViewReader { proxy in
        List {
            Section {
                // 客户卡：四个动作，点「排配送」原地形变成排期器（第 24 轮）
                CustomerActionCard(
                    customer: customer,
                    onRecord: { draft = EntryDraft(customer: customer) },
                    onLedger: {
                        withAnimation(Motion.spring) {
                            proxy.scrollTo("ledger", anchor: .top)
                        }
                    }
                )
                .cardRow(strong: true)
            }

            Section {
                Button { arranging = true } label: {
                    Label("为这位客户安排配送", systemImage: "bicycle").frame(minHeight: 44)
                }.cardRow()
            }
            if rows.isEmpty {
                Section {
                    EmptyStateView(
                        icon: "book",
                        title: "这一页还空着",
                        message: "记上第一笔，欠款就会开始累计。"
                    ) {
                        Button("给他记一笔") { draft = EntryDraft(customer: customer) }
                            .buttonStyle(InkSolidButtonStyle())
                    }
                    .cardRow()
                }
            } else {
                Section {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, entry in
                        entryRow(entry)
                            .id(entry.persistentModelID)
                            .cardRow(top: index == 0, bottom: index == rows.count - 1)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button("删除", systemImage: "trash", role: .destructive) {
                                    deleteEntry(entry)
                                }
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                if !entry.isExpense && !entry.isSettled {
                                    Button("标记已收", systemImage: "checkmark") {
                                        if let receipt = Settlement.mark(entry, in: context) {
                                            undo = receipt
                                            Haptics.success()
                                        }
                                    }
                                    .tint(Brand.color)
                                }
                            }
                    }
                } header: {
                    // V5-B：和其它列表同一套分组标题（标题 + 件数胶囊），仍留锚点给「看账目」滚动
                    ModuleGroupHeader(title: "往来", count: rows.count, unit: "笔", emphasized: true)
                        .id("ledger")
                }

                Section {
                    LabeledContent("累计成交") {
                        AmountText(value: dealTotal, weight: .semibold)
                    }
                    .cardRow()
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Radius.gap)
        .paperBackground()
        .undoInset($undo)
        .navigationTitle(customer.name)
        .navigationBarTitleDisplayMode(.inline)
        // 从「今天」或客户簿推入：上层收起了导航栏，这里要把返回按钮要回来
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("对账单") {
                    guard !Privacy.isHidden else { return }
                    guard let text = CustomerStatementText.make(rows) else {
                        AlertPresenter.present(title: "无法生成对账单", message: "请检查收款记录。")
                        return
                    }
                    statement = Statement(text: text)
                }.disabled(Privacy.isHidden || !rows.contains(where: { !$0.isExpense }))
            }
        }
        .sheet(item: $statement) { StatementPreview(document: $0.text) }
        .sheet(isPresented: $arranging) { DeliveryEditorView(sourceCustomer: customer) }
        .onChange(of: draft?.editingEntry?.persistentModelID) { previous, current in
            guard current == nil, let previous,
                  customer.entries.contains(where: { $0.persistentModelID == previous }) else { return }
            proxy.scrollTo(previous)
        }
        .sheet(item: $draft) { item in
            AddEntryView(draft: item, undo: $undo)
        }
        }
        // NAV-02：客户详情可被今天页 / 经营页推入，自己的记账 sheet 也要上报
        .presentationBlocker("customer-detail", active: arranging || statement != nil || draft != nil)
    }

    private func entryRow(_ entry: LedgerEntry) -> some View {
        // 待收/逾期交给胶囊说；支出没胶囊，在这写「支出」
        let detail = "\(entry.date.shortDay) · \(entry.category)" + (entry.isExpense ? " · 支出" : "")

        return Button {
            // 点一行就改这一笔：金额、日期、收没收到都能在这里改
            draft = EntryDraft(entry: entry)
        } label: {
            LedgerRowView(
                title: entry.displayTitle,
                detail: detail,
                status: StatusDescriptor.entry(entry),
                amount: entry.amount,
                isExpense: entry.isExpense
            )
        }
        .buttonStyle(.plain)
        .contextMenu { RepeatEntryButton(entry: entry) { draft = $0 } }
        .accessibilityHint("点开可以改这一笔")
    }

    private func deleteEntry(_ entry: LedgerEntry) {
        let snapshot = entry.snapshot
        guard withAnimation(Motion.rows(false), {
            SaveHelper.transaction(context, "删除这一笔") { context.delete(entry) }
        }) else { return }
        Feedback.play(.deleted)
        withAnimation(Motion.slide(false)) {
            undo = UndoBanner(message: "已删除这一笔") {
                snapshot.restore(in: context)
            }
        }
    }
}

// MARK: - 新建客户

struct AddCustomerView: View {
    @State private var submitPhase: SodaOperationPhase = .idle
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name = ""
    @State private var term = ""
    @State private var phone = ""
    @FocusState private var nameFocused: Bool

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("例如：南桥老街 王家阿婆小卖部", text: $name, axis: .vertical)
                        .lineLimit(1...3)
                        .focused($nameFocused)
                    VoiceFill(text: $name, buttonTitle: "语音说出客户名")

                    Text(canSave
                         ? "名字可以写长一点，地址和店名一起记，找起来更方便。"
                         : "名字是必填的。地址和店名一起记，找起来更方便。")
                        .formNote()
                } header: {
                    Text("户头")
                }
                .paperRowFill()

                Section("结算约定") {
                    TextField("例如：半月结、月结、现结", text: $term)

                    TextField("电话（客户卡上直接拨）", text: $phone)
                        .keyboardType(.phonePad)
                        .monospacedDigit()
                }
                .paperRowFill()
            }
            // 和别的编辑页一样垫壁纸，不再是系统分组灰底
            .paperBackground()
            .tint(.primary)
            .navigationTitle("新客户")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("记上") { save() }
                        .disabled(!canSave || !submitPhase.canStart)
                }
            }
            .onAppear { nameFocused = true }
        }
    }

    private func save() {
        guard canSave, submitPhase.canStart else { return }
        submitPhase = .working
        let customer = Customer(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            term: term.trimmingCharacters(in: .whitespacesAndNewlines),
            phone: phone.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        guard SaveHelper.transaction(context, "这位客户", change: {
            context.insert(customer)
        }) else { submitPhase = .failed; return }
        submitPhase = .succeeded
        Haptics.success()
        dismiss()
    }
}
