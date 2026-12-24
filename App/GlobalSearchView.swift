import SwiftUI
import SwiftData

/// 全局搜索：一处搜账目、客户、待办、备忘、配送。
/// 结果按类型分组，点一条就打开对应的那一页（客户/备忘推入详情，账目/待办/配送打开编辑页）。
struct GlobalSearchView: View {
    /// 从侧边栏整屏打开时走页眉制（搜索框自己画一行）
    var asPage: Bool = false
    @Environment(AppShell.self) private var shell

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    @Query(sort: [SortDescriptor(\LedgerEntry.date, order: .reverse)])
    private var entries: [LedgerEntry]
    @Query(sort: [SortDescriptor(\Customer.createdAt)])
    private var customers: [Customer]
    @Query(sort: [SortDescriptor(\TodoItem.createdAt, order: .reverse)])
    private var todos: [TodoItem]
    @Query(sort: [SortDescriptor(\Memo.updatedAt, order: .reverse)])
    private var memos: [Memo]
    @Query(sort: [SortDescriptor(\Delivery.createdAt, order: .reverse)])
    private var deliveries: [Delivery]

    @State private var query = ""
    @State private var undo: UndoBanner?
    @State private var editingEntry: EntryDraft?
    @State private var editingTodo: TodoItem?
    @State private var editingDelivery: Delivery?
    @FocusState private var searchFocused: Bool

    /// 超大字号时名字和金额挤一行会互相压扁，改为上下堆叠（同 NameLineRow / LedgerRowView）
    private var stacks: Bool { typeSize.isAccessibilitySize }

    private var keyword: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func hit(_ candidates: [String]) -> Bool {
        guard !keyword.isEmpty else { return false }
        return candidates.contains { $0.localizedCaseInsensitiveContains(keyword) }
    }

    // MARK: 匹配

    private var matchedEntries: [LedgerEntry] {
        entries.filter { entry in
            hit([
                entry.note,
                entry.category,
                entry.channel,
                entry.customer?.name ?? ""
            ])
        }
    }

    private var matchedCustomers: [Customer] {
        customers.filter { hit([$0.name, $0.term, $0.phone ?? "", $0.addressLine ?? ""]) }
    }

    private var matchedTodos: [TodoItem] {
        todos.filter { hit([$0.title, $0.detail]) }
    }

    private var matchedMemos: [Memo] {
        memos.filter { hit([$0.title, $0.content]) }
    }

    private var matchedDeliveries: [Delivery] {
        deliveries.filter { delivery in
            hit([delivery.guestName, delivery.address, delivery.phone, delivery.items, delivery.feedback])
        }
    }

    private var noResult: Bool {
        !keyword.isEmpty
            && matchedEntries.isEmpty
            && matchedCustomers.isEmpty
            && matchedTodos.isEmpty
            && matchedMemos.isEmpty
            && matchedDeliveries.isEmpty
    }

    // MARK: 视图

    var body: some View {
        NavigationStack {
            List {
                if asPage { searchFieldRow }

                NavigationLink { LedgerReview() } label: {
                    Label("查账", systemImage: "line.3.horizontal.decrease")
                }.cardRow()
                if keyword.isEmpty {
                    Section {
                        EmptyStateView(
                            icon: "magnifyingglass",
                            title: "一处搜全",
                            message: "账目、客户、待办、备忘、配送，输个名字或一句备注就能找到。"
                        )
                        .cardRow()
                    }
                } else if noResult {
                    Section {
                        EmptyStateView(
                            icon: "magnifyingglass",
                            title: "没找到「\(keyword)」",
                            message: "换个词试试：客户名、地址、备注、电话都能搜。"
                        )
                        .cardRow()
                    }
                } else {
                    entriesSection
                    customersSection
                    todosSection
                    memosSection
                    deliveriesSection
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Radius.gap)
            .paperBackground()
            // 整屏页：系统导航栏收掉（那层玻璃会把壁纸糊成一条白雾），页眉用 App 自己的
            .navigationTitle(asPage ? "" : "搜索")
            .navigationBarTitleDisplayMode(.inline)
            .pageChrome("搜索", enabled: asPage, closeLabel: "关闭搜索") { dismiss() }
            // 页眉制下系统搜索框跟着导航栏一起没了：改用行内那一行（见 searchFieldRow）
            .modifier(SearchPlacement(isPage: asPage, query: $query))
            .toolbar {
                if !asPage {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { dismiss() }
                            .tint(.primary)
                            .foregroundStyle(Color(uiColor: .label))
                    }
                }
            }
            .undoInset($undo)
            .sheet(item: $editingEntry) { draft in
                AddEntryView(draft: draft, undo: $undo)
            }
            .sheet(item: $editingTodo) { todo in
                TodoEditorView(todo: todo)
            }
            .sheet(item: $editingDelivery) { delivery in
                DeliveryEditorView(delivery: delivery, undo: $undo)
            }
        }
        // NAV-02：本页局部 sheet 汇总上报
        .presentationBlocker(
            "search",
            active: editingEntry != nil || editingTodo != nil || editingDelivery != nil
        )
    }

    // MARK: 页眉制下的搜索框

    /// 系统导航栏收了之后，搜索框自己占一行：玻璃胶囊里一个放大镜 + 输入框 + 清空。
    /// 和弹窗里那颗系统搜索框同一个语气，只是不再糊在壁纸上。
    private var searchFieldRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Ink.secondary)
                .accessibilityHidden(true)

            TextField("账目、客户、待办、备忘、配送", text: $query)
                .font(.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocused)

            Button {
                query = ""
                searchFocused = true
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Ink.tertiary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressScale)
            .opacity(query.isEmpty ? 0 : 1)
            .disabled(query.isEmpty)
            .accessibilityHidden(query.isEmpty)
            .accessibilityLabel("清空搜索")

        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        // 自己一块玻璃卡，不靠 listRowBackground：键盘弹起时列表一滚，行底会被行框裁掉一半
        .glassCard(.strong, radius: 16)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .accessibilityLabel("搜索")
    }

    // MARK: 分组的账目

    @ViewBuilder
    private var entriesSection: some View {
        let items = matchedEntries
        if !items.isEmpty {
            let shown = items
            Section {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, entry in
                    Button {
                        editingEntry = EntryDraft(entry: entry)
                    } label: {
                        entryRow(entry)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { RepeatEntryButton(entry: entry) { editingEntry = $0 } }
                    .accessibilityHint("打开这一笔账")
                    .cardRow(top: index == 0, bottom: index == shown.count - 1)
                }
            } header: {
                Text("账目 \(items.count) 笔").pinnedHeader()
            }
        }
    }

    /// 拆成独立函数：一行里塞太多类型推断，编译器会罢工
    private func entryRow(_ entry: LedgerEntry) -> some View {
        LedgerRowView(
            title: entry.displayTitle,
            detail: entrySubtitle(entry),
            status: StatusDescriptor.entry(entry),
            amount: entry.amount,
            isExpense: entry.isExpense
        )
        .contentShape(Rectangle())
    }

    /// 状态改由胶囊说（待收 / 逾期），这里只留日期、客户、分类；支出没胶囊，把「支出」写在这
    private func entrySubtitle(_ entry: LedgerEntry) -> String {
        var parts: [String] = [entry.date.shortDay]
        if let customer = entry.customer { parts.append(customer.nameLine) }
        parts.append(entry.category)
        if entry.isExpense { parts.append("支出") }
        return parts.joined(separator: " · ")
    }

    // MARK: 客户

    @ViewBuilder
    private var customersSection: some View {
        let items = matchedCustomers
        if !items.isEmpty {
            let shown = items
            Section {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, customer in
                    NavigationLink {
                        CustomerDetailView(customer: customer)
                    } label: {
                        NameLineRow(
                            title: customer.nameLine,
                            subtitle: customerSubtitle(customer),
                            amount: customer.debt > 0 ? customer.debt : nil,
                            trailingText: customer.debt > 0 ? nil : "已结清",
                            status: customer.worstOverdueDays.map { StatusDescriptor.overdue(days: $0) }
                        )
                    }
                    .cardRow(top: index == 0, bottom: index == shown.count - 1)
                }
            } header: {
                Text("客户 \(items.count) 位").pinnedHeader()
            }
        }
    }

    private func customerSubtitle(_ customer: Customer) -> String {
        var parts: [String] = []
        if let address = customer.addressLine, !address.isEmpty { parts.append(address) }
        parts.append(customer.term.isEmpty ? "未约定结算" : customer.term)
        return parts.joined(separator: " · ")
    }

    // MARK: 待办

    @ViewBuilder
    private var todosSection: some View {
        let items = matchedTodos
        if !items.isEmpty {
            let shown = items
            Section {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, todo in
                    Button {
                        editingTodo = todo
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(todo.title)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(todo.isDone ? Ink.secondary : .primary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)

                            if let days = todo.overdueDays {
                                StatusPill(.overdue(days: days))
                            }

                            Text(todoSubtitle(todo))
                                .font(.caption)
                                .foregroundStyle(Ink.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("打开这件待办")
                    .cardRow(top: index == 0, bottom: index == shown.count - 1)
                }
            } header: {
                Text("待办 \(items.count) 件").pinnedHeader()
            }
        }
    }

    private func todoSubtitle(_ todo: TodoItem) -> String {
        var parts: [String] = []
        if let due = todo.dueDate { parts.append(due.dayTitle + due.timeSuffix) }
        parts.append(todo.isDone ? "已完成" : "未完成")
        return parts.joined(separator: " · ")
    }

    // MARK: 备忘

    @ViewBuilder
    private var memosSection: some View {
        let items = matchedMemos
        if !items.isEmpty {
            let shown = items
            Section {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, memo in
                    Button {
                        searchFocused = false
                        shell.memoFromSearch = memo
                        shell.tab = .todos
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(memo.displayTitle)
                                .font(.body.weight(.semibold))
                                .lineLimit(1)
                                .multilineTextAlignment(.leading)

                            Text(memo.snippet)
                                .font(.caption)
                                .foregroundStyle(Ink.secondary)
                                .lineLimit(1)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .cardRow(top: index == 0, bottom: index == shown.count - 1)
                }
            } header: {
                Text("备忘 \(items.count) 条").pinnedHeader()
            }
        }
    }

    // MARK: 配送

    @ViewBuilder
    private var deliveriesSection: some View {
        let items = matchedDeliveries
        if !items.isEmpty {
            let shown = items
            Section {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, delivery in
                    Button {
                        editingDelivery = delivery
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            if stacks {
                                VStack(alignment: .leading, spacing: 4) {
                                    nameText(delivery)
                                    if delivery.amount > 0 {
                                        AmountText(value: delivery.amount, font: .subheadline, weight: .medium, muted: true)
                                    }
                                }
                            } else {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    nameText(delivery)
                                    Spacer(minLength: 6)
                                    if delivery.amount > 0 {
                                        AmountText(value: delivery.amount, font: .subheadline, weight: .medium, muted: true)
                                    }
                                }
                            }

                            // 和配送列表同一颗胶囊、同一个位置：名字下面单独一行
                            StatusPill(StatusDescriptor.delivery(delivery))

                            if !delivery.address.isEmpty {
                                Text(delivery.address)
                                    .font(.caption)
                                    .foregroundStyle(Ink.secondary)
                                    .lineLimit(stacks ? nil : 1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("打开这一单配送")
                    .cardRow(top: index == 0, bottom: index == shown.count - 1)
                }
            } header: {
                Text("配送 \(items.count) 单").pinnedHeader()
            }
        }
    }

    private func nameText(_ delivery: Delivery) -> some View {
        Text(delivery.displayName)
            .font(.body.weight(.semibold))
            .foregroundStyle(delivery.isDone ? Ink.secondary : Color.primary)
            .lineLimit(stacks ? nil : 1)
            .multilineTextAlignment(.leading)
    }
}

/// 非页眉制（弹窗里的搜索）仍用系统搜索框；页眉制下系统导航栏收了，改用行内那一行
private struct SearchPlacement: ViewModifier {
    let isPage: Bool
    @Binding var query: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if isPage {
            content
        } else {
            content.searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "账目、客户、待办、备忘、配送"
            )
        }
    }
}

