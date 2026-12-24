import SwiftUI
import SwiftData

// MARK: - 一行配送

/// 列表里的一单：谁、状态、点了什么、地址、电话；已送达的带上反馈。
/// 状态胶囊单独占一行、紧贴在名字下面：扫读时先看到「待送还是已送达」，再看货品和地址。
/// 已送达整行降为次要灰，金额也灰掉（绿只留在对勾和胶囊上）。
struct DeliveryRow: View {
    @Environment(\.limber) private var limber
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL

    let delivery: Delivery
    /// 点整行去编辑；地址和电话自己吃掉点击，不会顺带把编辑页开出来
    var onEdit: (() -> Void)? = nil

    /// 超大字号下横排会把地址和电话都挤成碎片，让每行自己换行
    private var stacks: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { onEdit?() } label: {
                VStack(alignment: .leading, spacing: 6) {
                    header
                    detailLine
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(onEdit == nil)
            contactRow
        }
        .padding(.vertical, 2)
        // 送达那一刻：对勾、金额变灰、胶囊换绿，一起走同一个弹簧
        .animation(reduceMotion ? nil : limber.selection, value: delivery.isDone)
        // VoiceOver：整行当一个元素一次读完（名字、状态、货品、金额），
        // 地址/电话/编辑改成自定义动作，不会在列表里多出三四个零碎元素
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(delivery.accessibilityLine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("双击改这一单；上下滑动有打开地图和拨打电话")
        .accessibilityAction { onEdit?() }
        .accessibilityAction(named: "在地图里打开") {
            if let mapURL { openURL(mapURL) }
        }
        .accessibilityAction(named: "拨打电话") {
            if let dialURL { openURL(dialURL) }
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: 抬头：对勾 + 名字 + 金额；状态另起一行

    @ViewBuilder
    private var header: some View {
        if stacks {
            VStack(alignment: .leading, spacing: 6) {
                nameBlock
                amountBlock
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                nameBlock
                Spacer(minLength: 6)
                amountBlock
            }
        }
    }

    private var detailLine: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let scheduleNote {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        StatusPill(StatusDescriptor.delivery(delivery), small: true)
                        Text(scheduleNote).font(.caption.monospacedDigit())
                    }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 4) {
                        StatusPill(StatusDescriptor.delivery(delivery), small: true)
                        Text(scheduleNote).font(.caption.monospacedDigit())
                    }
                }
            } else {
                StatusPill(StatusDescriptor.delivery(delivery), small: true)
            }
            if !delivery.items.isEmpty {
                Text(delivery.items).font(.subheadline).foregroundStyle(Ink.secondary)
                    .lineLimit(stacks ? nil : 2).multilineTextAlignment(.leading)
            }
            if delivery.isDone && !delivery.feedback.isEmpty {
                Text("反馈：" + delivery.feedback).font(.caption).foregroundStyle(Ink.secondary)
                    .multilineTextAlignment(.leading)
            }
        }
    }

    @ViewBuilder private var contactRow: some View {
        if !delivery.address.isEmpty || dialURL != nil {
            if stacks {
                VStack(alignment: .leading, spacing: 4) { contactActions }
            } else {
                HStack(spacing: 12) { contactActions }
            }
        }
    }

    @ViewBuilder private var contactActions: some View {
        if !delivery.address.isEmpty { addressButton }
        if let dialURL { phoneButton(dialURL) }
    }

    private var scheduleNote: String? {
        guard !delivery.isDone, let expected = delivery.expectedAt else { return nil }
        let calendar = Calendar.current
        let day = calendar.isDateInToday(expected) ? "" : expected.dayTitle + " "
        return "约定 " + day + expected.clockText
    }

    @ViewBuilder
    private var nameBlock: some View {
        HStack(spacing: 5) {
            if delivery.isDone {
                Image(systemName: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(Brand.color)
                    .accessibilityHidden(true)
            }

            Text(delivery.displayName)
                .font(.body.weight(.semibold))
                // 已送达：名字也降到次要灰，整行安静下去（粗体保留，层次不塌）
                .foregroundStyle(delivery.isDone ? Ink.secondary : Color.primary)
                .lineLimit(stacks ? nil : 2)
                .truncationMode(.tail)
        }
    }

    @ViewBuilder
    private var amountBlock: some View {
        if delivery.amount > 0 {
            // 每行只留一个最强的元素（名字），金额退成中黑中性色，但仍等宽
            AmountText(value: delivery.amount, font: .subheadline, weight: .medium, muted: true)
                .lineLimit(1).minimumScaleFactor(0.65).layoutPriority(1)
        }
    }

    private var statusTone: StatusTone { delivery.statusTone }

    // MARK: 地址与电话：可点（墨色 + 下划线 + 前置图标，命中区 44）

    private var addressButton: some View {
        Button {
            if let mapURL { openURL(mapURL) }
        } label: {
            Label(delivery.address, systemImage: "mappin.and.ellipse")
                .font(.caption).foregroundStyle(Color.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(mapURL == nil)
        .accessibilityLabel("地址" + delivery.address)
        .accessibilityHint("在地图里打开")
    }

    private func phoneButton(_ url: URL) -> some View {
        Button {
            openURL(url)
        } label: {
            Label(delivery.phone, systemImage: "phone")
                .font(.caption.monospacedDigit()).foregroundStyle(Color.primary)
                .lineLimit(stacks ? nil : 1).minimumScaleFactor(0.75)
                .padding(.horizontal, 10).frame(minWidth: 44, minHeight: 44)
                .background(Color.primary.opacity(0.065), in: Capsule())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .layoutPriority(1)
        .accessibilityLabel("电话" + delivery.phone)
        .accessibilityHint("拨打这个号码")
    }

    private var dialURL: URL? {
        let digits = delivery.dialNumber
        guard digits.count >= 3 else { return nil }
        return URL(string: "tel://" + digits)
    }

    private var mapURL: URL? {
        let text = delivery.address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var comps = URLComponents()
        comps.scheme = "maps"
        comps.queryItems = [URLQueryItem(name: "q", value: text)]
        return comps.url
    }
}

// MARK: - 配送列表（今天页点开）

struct DeliveryListView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppShell.self) private var shell: AppShell?

    /// 从侧边栏进来时是页面，从今天页进来时是弹窗（多一个「完成」）
    var isSheet: Bool = true
    /// 整屏「页」：页眉用 App 自己的大标题 + 关闭（侧边栏打开时）
    var asPage: Bool = false

    @Query(sort: [SortDescriptor(\Delivery.createdAt, order: .reverse)])
    private var deliveries: [Delivery]

    @State private var editing: Delivery?
    @State private var adding = false
    /// 删掉的配送单：4.5 秒内抽得回来
    @State private var undo: UndoBanner?
    /// 已送达默认只摆最近 30 单，剩下的点一行展开（以前是硬截断，第 31 单起看不到）
    @State private var showAllFinished = false
    /// V5-C：本页搜索（客人、地址、电话、货品、反馈）
    @State private var scope: DeliveryScope = .all
    @State private var query = ""

    private var keyword: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 本页结果：口径和侧边栏的全局搜索一致（客人、地址、电话、货品、反馈）
    private var found: [Delivery] {
        scope == .all ? matches : matches.filter { scope.includes($0) }
    }

    private var matches: [Delivery] {
        guard !keyword.isEmpty else { return deliveries }
        return deliveries.filter { delivery in
            [
                delivery.guestName,
                delivery.address,
                delivery.phone,
                delivery.items,
                delivery.feedback
            ].contains { $0.localizedCaseInsensitiveContains(keyword) }
        }
    }

    /// 待送：说好先到的排在前面，没写时间的按下单时间
    private var pending: [Delivery] {
        found
            .filter { !$0.isDone }
            .sorted { ($0.expectedAt ?? $0.orderedAt) < ($1.expectedAt ?? $1.orderedAt) }
    }

    /// 已送达：最近送的在前
    private var finished: [Delivery] {
        found
            .filter { $0.isDone }
            .sorted { ($0.deliveredAt ?? .distantPast) > ($1.deliveredAt ?? .distantPast) }
    }

    /// 待送里有没有已经过了说好时间的（分组标题用橙胶囊提醒，和行内胶囊同一个语气）
    private var hasLate: Bool {
        pending.contains { $0.lateMinutes != nil }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
            List {
                DeliveryActivityControl(rows: pending)
                // 搜索入口统一：列表头一格，筛本页这一份数据
                ModuleSearchField(prompt: "搜客人、地址、电话", query: $query, label: "搜索配送")

                if !deliveries.isEmpty {
                    SodaFilterRail(options: DeliveryScope.allCases, selection: $scope,
                                   title: { $0.rawValue }, symbol: { $0.symbol })
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                if deliveries.isEmpty {
                    // 空状态统一走 EmptyStateView，放在一张实色卡里（和备忘、客户簿同一套）
                    Section {
                        empty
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
                            hint: "换个词试试：客人、地址、电话、货品、反馈都能搜。"
                        ) {
                            query = ""
                        }
                    }
                } else {
                    Section {
                        BentoRow {
                            BentoStatCard(label: "待送", value: "\(pending.count)", sentence: "当前筛选", icon: "bicycle", tone: .paper)
                            BentoStatCard(label: "已送达", value: "\(finished.count)", sentence: "当前筛选", icon: "checkmark.circle")
                        }
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                    if !pending.isEmpty {
                        Section {
                            ForEach(Array(pending.enumerated()), id: \.element.id) { index, delivery in
                                row(delivery)
                                    .cardRow(top: index == 0, bottom: index == pending.count - 1)
                            }
                        } header: {
                            ModuleGroupHeader(
                                title: "待送",
                                count: pending.count,
                                unit: "单",
                                tone: hasLate ? .warning : .neutral,
                                emphasized: true
                            )
                        }
                    }

                    if !finished.isEmpty {
                        let shown = showAllFinished ? finished : Array(finished.prefix(30))

                        Section {
                            ForEach(Array(shown.enumerated()), id: \.element.id) { index, delivery in
                                row(delivery)
                                    .cardRow(
                                        top: index == 0,
                                        bottom: index == shown.count - 1 && finished.count == shown.count
                                    )
                            }

                            if finished.count > shown.count {
                                Button {
                                    Haptics.tap()
                                    withAnimation(Motion.rows(true)) { showAllFinished = true }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text("还有 \(finished.count - shown.count) 单 · 全部展开")
                                        Image(systemName: "chevron.down")
                                            .font(.caption2.weight(.semibold))
                                        Spacer(minLength: 0)
                                    }
                                    .font(.subheadline)
                                    .foregroundStyle(Ink.secondary)
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .cardRow(bottom: true)
                            }

                            Text("点一行能补反馈；反馈会留在这一单里。")
                                .sectionNote()
                        } header: {
                            ModuleGroupHeader(title: "已送达", count: finished.count, unit: "单")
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
            .undoInset($undo)
            .navigationTitle(asPage ? "" : "配送列表")
            .navigationBarTitleDisplayMode(isSheet ? .inline : .large)
            // 从侧边栏整屏打开：壁纸一通到底，页眉用 App 自己的
            .pageChrome("配送", enabled: asPage) {
                PageActionButton(icon: "plus", label: "新增配送") { adding = true }
                PageCloseButton(label: "关闭配送列表") { dismiss() }
            }
            .toolbar {
                if isSheet {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("完成") { dismiss() }
                    }
                }
                if !asPage {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            adding = true
                        } label: {
                            RoundIconLabel(icon: "plus")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("新增配送")
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
            // 只在侧边栏停靠后收导航栏/底栏，拖拽过程中不改安全区
            .toolbar(asPage || shell?.sidebarOpen == true ? .hidden : .visible, for: .navigationBar)
            .onChange(of: editing?.persistentModelID) { old, current in
                guard current == nil, let old, found.contains(where: { $0.persistentModelID == old }) else { return }
                reader.scrollTo(old)
            }
            }
            .sheet(isPresented: $adding) {
                DeliveryEditorView()
            }
            .sheet(item: $editing) { delivery in
                DeliveryEditorView(delivery: delivery, undo: $undo)
            }
        }
        // NAV-02：本页局部 sheet 汇总上报
        .presentationBlocker("deliveries", active: adding || editing != nil)
    }

    /// 卡片下面一句脚注（和备忘、客户簿同一个脚注样式）
    private var overviewNote: String {
        if !keyword.isEmpty {
            return "在本页 \(deliveries.count) 单里筛出 \(found.count) 单。"
        }
        var parts = ["共 \(deliveries.count) 单"]
        if !pending.isEmpty { parts.append("待送 \(pending.count) 单") }
        parts.append("左滑后选择送达或删除")
        return parts.joined(separator: " · ")
    }

    private func row(_ delivery: Delivery) -> some View {
        DeliveryRow(delivery: delivery) {
            editing = delivery
        }
        .id(delivery.persistentModelID)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("删除", systemImage: "trash", role: .destructive) {
                delete(delivery)
            }

            if !delivery.isDone {
                Button("送达", systemImage: "checkmark.circle") {
                    markDelivered(delivery)
                }
                .tint(Brand.color)
            }
        }
    }

    private var empty: some View {
        // 空状态统一走 EmptyStateView（和今天/待办/经营同一套字号与呼吸图标）
        EmptyStateView(
            icon: "bicycle",
            title: "还没有配送单",
            message: "新单一来，记上电话和地址；送到后标一下，顺手记一句反馈。"
        ) {
            Button("记一单") { adding = true }
                .buttonStyle(InkSolidButtonStyle())
        }
        .cardRow()
    }

    private func markDelivered(_ delivery: Delivery) {
        guard !delivery.isDone else { return }
        guard SaveHelper.transaction(context, "标为已送达", change: {
            delivery.deliveredAt = .now
        }) else { return }
        Haptics.success()
    }

    private func delete(_ delivery: Delivery) {
        let snapshot = delivery.snapshot
        guard withAnimation(Motion.rows(true), {
            SaveHelper.transaction(context, "删除配送单") { context.delete(delivery) }
        }) else { return }
        Feedback.play(.deleted)
        withAnimation(Motion.slide(true)) {
            undo = UndoBanner(
                message: "已删除「\(snapshot.guestName.isEmpty ? "这一单" : snapshot.guestName)」"
            ) {
                snapshot.restore(in: context)
            }
        }
    }
}

// MARK: - 新建 / 编辑一单

struct DeliveryEditorView: View {
    @State private var submitPhase: SodaOperationPhase = .idle
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL

    private let delivery: Delivery?

    @State private var name: String
    @State private var phone: String
    @State private var address: String
    @State private var items: String
    @State private var amountText: String
    @State private var orderedAt: Date
    @State private var hasExpected: Bool
    @State private var expectedAt: Date
    @State private var isDone: Bool
    @State private var deliveredAt: Date
    @State private var feedback: String

    @FocusState private var nameFocused: Bool

    @Binding private var deletionUndo: UndoBanner?
    @State private var confirmingDelete = false
    @State private var amountSheet = false
    @State private var amountDraft = ""

    init(delivery: Delivery? = nil, defaultExpected: Date? = nil, sourceCustomer: Customer? = nil,
         undo: Binding<UndoBanner?> = .constant(nil)) {
        _deletionUndo = undo
        self.delivery = delivery

        let calendar = Calendar.current
        let expected = delivery?.expectedAt
            ?? defaultExpected
            ?? calendar.date(byAdding: .minute, value: 30, to: .now)
            ?? .now

        _name = State(initialValue: delivery?.guestName ?? sourceCustomer?.name ?? "")
        _phone = State(initialValue: delivery?.phone ?? sourceCustomer?.phone ?? "")
        _address = State(initialValue: delivery?.address ?? "")
        _items = State(initialValue: delivery?.items ?? "")
        _amountText = State(initialValue: (delivery?.amount ?? 0) > 0 ? (delivery?.amount.plainAmount ?? "") : "")
        _orderedAt = State(initialValue: delivery?.orderedAt ?? .now)
        _hasExpected = State(initialValue: delivery?.expectedAt != nil || delivery == nil)
        _expectedAt = State(initialValue: expected)
        _isDone = State(initialValue: delivery?.isDone ?? false)
        _deliveredAt = State(initialValue: delivery?.deliveredAt ?? .now)
        _feedback = State(initialValue: delivery?.feedback ?? "")
    }

    private let quickFeedback = ["放门口了", "客人签收", "交给物业", "没人在家，改天送", "客人说下次早点"]

    private var trimmedPhone: String {
        phone.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var dialURL: URL? {
        let digits = phone.filter { $0.isNumber }
        guard digits.count >= 3 else { return nil }
        return URL(string: "tel://" + digits)
    }

    private var mapURL: URL? {
        let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var comps = URLComponents()
        comps.scheme = "maps"
        comps.queryItems = [URLQueryItem(name: "q", value: text)]
        return comps.url
    }

    private var amount: Double {
        let cleaned = amountText
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard let value = Double(cleaned), value.isFinite, value > 0 else { return 0 }
        return value
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !trimmedPhone.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("客人怎么称呼", text: $name)
                        .focused($nameFocused)

                    HStack(spacing: 8) {
                        TextField("电话", text: $phone)
                            .keyboardType(.phonePad)
                            .monospacedDigit()

                        if let dialURL {
                            Button {
                                openURL(dialURL)
                            } label: {
                                Image(systemName: "phone.fill")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("拨打这单的电话")
                        }
                    }

                    HStack(alignment: .top, spacing: 8) {
                        TextField("配送地址", text: $address, axis: .vertical)
                            .lineLimit(1...3)

                        if let mapURL {
                            Button {
                                openURL(mapURL)
                            } label: {
                                Image(systemName: "map")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("在地图里打开这个地址")
                        }
                    }

                    VoiceFill(text: $address, buttonTitle: "语音说地址")

                    Text("电话和地址都写上，送的时候就不用再问一遍。")
                        .formNote()
                } header: {
                    Text("送到谁手上")
                }
                .paperRowFill()

                Section {
                    TextField("点了什么（如：两荤一素、3 箱水）", text: $items, axis: .vertical)
                        .lineLimit(1...3)

                    HStack(spacing: 8) {
                        Text("金额")
                            .foregroundStyle(Ink.secondary)
                        Spacer(minLength: 8)
                        Button {
                            nameFocused = false
                            amountDraft = amountText
                            amountSheet = true
                        } label: {
                            Text(amountText.isEmpty ? "0.00" : amountText)
                                .monospacedDigit().frame(minWidth: 88, minHeight: 44, alignment: .trailing)
                        }.buttonStyle(.borderless).accessibilityLabel("配送金额 " + amountText)
                    }

                    DatePicker("下单时间", selection: $orderedAt, displayedComponents: [.date, .hourAndMinute])

                    Toggle("说好几点送到", isOn: $hasExpected.animation())
                    if hasExpected {
                        DatePicker(
                            "说好的时间",
                            selection: $expectedAt,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                    }

                    Text("过了说好的时间还没标送达，今天页会写「晚了多少」。")
                        .formNote()
                } header: {
                    Text("这单是什么")
                }
                .paperRowFill()

                Section {
                    Toggle("已送达", isOn: $isDone.animation())

                    if isDone {
                        DatePicker(
                            "送达时间",
                            selection: $deliveredAt,
                            displayedComponents: [.date, .hourAndMinute]
                        )

                        TextField("送完反馈（如：放门口了）", text: $feedback, axis: .vertical)
                            .lineLimit(1...3)

                        quickFeedbackChips
                    }

                    Text(isDone
                         ? "反馈会留在这一单里，下次打开还看得到。"
                         : "送到后打开开关，顺手记一句反馈：放门口了、交给物业、没人在家。")
                        .formNote()
                } header: {
                    Text("送完了吗")
                }
                .paperRowFill()

                if delivery != nil {
                    Section {
                        Button("删除这单", role: .destructive) { confirmingDelete = true }
                    }
                    .paperRowFill()
                }
            }
            .confirmationDialog("删除这张配送单？", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    guard let delivery, !delivery.isDeleted else { return }
                    let snapshot = delivery.snapshot
                    let db = context
                    guard SaveHelper.transaction(db, "删除配送单", change: { db.delete(delivery) }) else { return }
                    deletionUndo = UndoBanner(message: "已删除配送单") { snapshot.restore(in: db) }
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(isPresented: $amountSheet) {
                NavigationStack {
                    ScrollView {
                        AmountReadout(text: amountDraft, pulse: 1).padding()
                        AmountKeypad { key in
                            amountDraft = AmountInput.next(amountDraft, key)
                            Haptics.tap()
                        }
                    }
                    .navigationTitle("配送金额")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") { amountSheet = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { amountText = amountDraft; amountSheet = false }
                        }
                    }
                }.presentationDetents([.medium, .large])
            }
            .navigationTitle(delivery == nil ? "新配送" : "这一单")
            .navigationBarTitleDisplayMode(.inline)
            .paperBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("记上") { save() }
                        .disabled(!canSave || !submitPhase.canStart)
                }
            }
            .onAppear {
                if delivery == nil { nameFocused = true }
            }
        }
    }

    private var quickFeedbackChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(quickFeedback, id: \.self) { text in
                    let used = feedback.contains(text)
                    Button {
                        appendFeedback(text)
                    } label: {
                        Text(text)
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .tint(used ? Brand.color : Color.secondary)
                    .accessibilityAddTraits(used ? .isSelected : [])
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func appendFeedback(_ text: String) {
        let trimmed = feedback.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            feedback = text
        } else if !trimmed.contains(text) {
            feedback = trimmed + "；" + text
        }
    }

    private func save() {
        guard canSave, submitPhase.canStart else { return }
        submitPhase = .working
        let guest = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let addr = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let itemText = items.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = feedback.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = amount

        guard SaveHelper.transaction(context, delivery == nil ? "这一单配送" : "这一单的改动", change: {
            if let delivery {
                delivery.guestName = guest
                delivery.phone = trimmedPhone
                delivery.address = addr
                delivery.items = itemText
                delivery.amount = value
                delivery.orderedAt = orderedAt
                delivery.expectedAt = hasExpected ? expectedAt : nil
                delivery.deliveredAt = isDone ? deliveredAt : nil
                delivery.feedback = note
            } else {
                let created = Delivery(
                    guestName: guest,
                    phone: trimmedPhone,
                    address: addr,
                    items: itemText,
                    amount: value,
                    orderedAt: orderedAt,
                    expectedAt: hasExpected ? expectedAt : nil,
                    deliveredAt: isDone ? deliveredAt : nil,
                    feedback: note
                )
                context.insert(created)
            }

            // 写不进去就留在编辑页：电话、地址、反馈都还在
        }) else { submitPhase = .failed; return }
        submitPhase = .succeeded
        Haptics.success()
        dismiss()
    }
}
