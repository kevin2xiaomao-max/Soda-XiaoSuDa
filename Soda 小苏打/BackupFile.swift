import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// MARK: - 备份文件（读写）

/// 解析好的一份账本：还没写进 SwiftData，所以解析失败时现有数据一点都没动
struct BackupSnapshot {
    struct CustomerRow {
        var name: String
        var term: String
        var createdAt: Date
    }

    struct EntryRow {
        var amount: Double
        var isExpense: Bool
        var category: String
        var note: String
        var date: Date
        var isSettled: Bool
        var dueDate: Date?
        var customerName: String
        var channel: String
        var nature: String
        var isReconciled: Bool
        /// 周期规则生成的那一笔的唯一标识，恢复后仍然防重复
        var recurringKey: String? = nil
    }

    struct TodoRow {
        var title: String
        var detail: String
        var isDone: Bool
        var dueDate: Date?
        var reminderDate: Date?
        var completedAt: Date?
        var createdAt: Date
    }

    struct MemoRow {
        var title: String
        var content: String
        var isPinned: Bool
        var createdAt: Date
    }

    struct RuleRow {
        var title: String
        var amount: Double
        var isExpense: Bool
        var category: String
        var dayOfMonth: Int
        var lastRunKey: String
        var createdAt: Date
        /// 规则的固定身份：生成账目的唯一标识由它 + 月份拼出来
        var uid: String = ""
    }

    struct DeliveryRow {
        var guestName: String
        var phone: String
        var address: String
        var items: String
        var amount: Double
        var orderedAt: Date
        var expectedAt: Date?
        var deliveredAt: Date?
        var feedback: String
        var createdAt: Date
    }

    struct ExpiryRow {
        var name: String
        var expiresAt: Date
        var isHandled: Bool
        var handledAt: Date?
        var createdAt: Date
    }

    var entries: [EntryRow] = []
    var customers: [CustomerRow] = []
    var todos: [TodoRow] = []
    var memos: [MemoRow] = []
    var rules: [RuleRow] = []
    var deliveries: [DeliveryRow] = []
    /// v5 起才有：v4 及更早的备份里没有这一块，读出来就是空的
    var expiries: [ExpiryRow] = []
    /// 账目里写了客户名、但客户簿里没有这一位：恢复后会记成散客，成功回执里会说出来
    var orphanEntryCount: Int = 0

    var isEmpty: Bool {
        entries.isEmpty && customers.isEmpty && todos.isEmpty
            && memos.isEmpty && rules.isEmpty && deliveries.isEmpty && expiries.isEmpty
    }

    var summaryLine: String {
        "客户 \(customers.count) 位 · 账目 \(entries.count) 笔 · 待办 \(todos.count) 件"
            + " · 备忘 \(memos.count) 条 · 规则 \(rules.count) 条 · 配送 \(deliveries.count) 单"
            + " · 临期货 \(expiries.count) 件"
    }
}

enum BackupFile {
    /// 现在的备份格式。读到更新的版本直接拒绝，不拿旧代码硬猜。
    /// v5 加了「临期货」一块；v4 及更早的备份照原样读，只是没有这一块。
    static let currentVersion = 5

    /// 每一种坏法都说清楚是哪个区块、第几条、哪个字段——损坏的行绝不静默丢掉
    enum Failure: LocalizedError {
        case notBackup
        case tooNew(Int)
        case empty
        case badBlock(String)
        case badRow(String, Int)
        case missing(String, String, Int)
        case amount(String, Int, String)
        case badDate(String, String, Int)
        case badFlag(String, String, Int)
        case badField(String, String, Int)

        var errorDescription: String? {
            switch self {
            case .notBackup:
                return "这不是\(Soda.name)的备份文件，或者文件已经损坏。"
            case .tooNew(let version):
                return "这份备份是 v\(version) 格式，比现在的 App 还新；先更新 App 再恢复。"
            case .empty:
                return "备份文件里没有可恢复的内容。"
            case .badBlock(let block):
                return "备份里的「\(block)」不是一个列表，文件已经损坏。"
            case .badRow(let block, let index):
                return "备份里「\(block)」的第 \(index) 条不是一条记录，文件已经损坏。"
            case .missing(let field, let block, let index):
                return "备份里「\(block)」的第 \(index) 条缺少「\(field)」。"
            case .amount(let block, let index, let detail):
                return "备份里「\(block)」的第 \(index) 条金额不对：\(detail)。"
            case .badDate(let field, let block, let index):
                return "备份里「\(block)」的第 \(index) 条的「\(field)」不是有效日期。"
            case .badFlag(let field, let block, let index):
                return "备份里「\(block)」的第 \(index) 条的「\(field)」不是真假值。"
            case .badField(let field, let block, let index):
                return "备份里「\(block)」的第 \(index) 条的「\(field)」认不出来。"
            }
        }
    }

    private static let iso = ISO8601DateFormatter()
    private static let isoFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let plainDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    // MARK: 写文件

    /// 把 JSON 文本落到临时目录，交给 ShareLink 当文件分享
    static func writeFile(text: String) -> URL? {
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMdd-HHmm"
        let name = "\(Soda.filePrefix)备份-\(stamp.string(from: .now)).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try Data(text.utf8).write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: 读文件

    /// 整份读完才返回：先校验版本、类型、金额、日期、必填字段，任何一行不对都报错。
    /// 绝不半路清账，也绝不静默丢行——损坏的那一条会指名道姓报出来。
    static func snapshot(from data: Data) throws -> BackupSnapshot {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any] else { throw Failure.notBackup }

        // 版本：没写版本号的是最早那批，当 v1 读；比 App 新的直接拒绝
        let version: Int
        if let raw = root["version"] {
            guard let number = number(raw), number.isFinite, number >= 1, number <= 999 else {
                throw Failure.notBackup
            }
            version = Int(number)
        } else {
            version = 1
        }
        guard version <= currentVersion else { throw Failure.tooNew(version) }

        let keys = [
            "entries", "customers", "todos", "memos", "recurringRules", "deliveries", "expiries"
        ]
        guard keys.contains(where: { root[$0] != nil }) else { throw Failure.notBackup }

        var snapshot = BackupSnapshot()

        snapshot.customers = try rows(root["customers"], "客户").enumerated().map { index, row in
            let n = index + 1
            return BackupSnapshot.CustomerRow(
                name: try requiredText(row, "name", "客户", n),
                term: text(row["term"]),
                createdAt: try optionalDate(row, "createdAt", "客户", n) ?? .now
            )
        }

        snapshot.entries = try rows(root["entries"], "账目").enumerated().map { index, row in
            let n = index + 1
            let type = text(row["type"]).lowercased()
            let isExpense: Bool
            switch type {
            case "expense", "支出": isExpense = true
            case "income", "收款", "": isExpense = false
            default: throw Failure.badField("type（只能是 income 或 expense）", "账目", n)
            }

            let recurring = text(row["recurringKey"])
            return BackupSnapshot.EntryRow(
                amount: try positiveAmount(row, "账目", n),
                isExpense: isExpense,
                category: text(row["category"]),
                note: text(row["note"]),
                date: try requiredDate(row, "date", "账目", n),
                isSettled: try strictFlag(row, "settled", fallback: true, "账目", n),
                dueDate: try optionalDate(row, "dueDate", "账目", n),
                customerName: text(row["customer"]),
                channel: text(row["channel"]).isEmpty ? "微信" : text(row["channel"]),
                nature: text(row["nature"]),
                isReconciled: try strictFlag(row, "reconciled", fallback: false, "账目", n),
                recurringKey: recurring.isEmpty ? nil : recurring
            )
        }

        snapshot.todos = try rows(root["todos"], "待办").enumerated().map { index, row in
            let n = index + 1
            return BackupSnapshot.TodoRow(
                title: try requiredText(row, "title", "待办", n),
                detail: text(row["detail"]),
                isDone: try strictFlag(row, "done", fallback: false, "待办", n),
                dueDate: try optionalDate(row, "due", "待办", n),
                reminderDate: try optionalDate(row, "reminder", "待办", n),
                completedAt: try optionalDate(row, "completedAt", "待办", n),
                createdAt: try optionalDate(row, "createdAt", "待办", n) ?? .now
            )
        }

        snapshot.memos = try rows(root["memos"], "备忘").enumerated().map { index, row in
            let n = index + 1
            // 备忘标题可以空（正文首行当标题），不拦
            return BackupSnapshot.MemoRow(
                title: text(row["title"]),
                content: text(row["content"]),
                isPinned: try strictFlag(row, "pinned", fallback: false, "备忘", n),
                createdAt: try optionalDate(row, "createdAt", "备忘", n) ?? .now
            )
        }

        snapshot.rules = try rows(root["recurringRules"], "周期规则").enumerated().map { index, row in
            let n = index + 1
            let amount = try positiveAmount(row, "周期规则", n)
            let type = text(row["type"]).lowercased()
            let dayOfMonth = Int(number(row["dayOfMonth"]) ?? 1)
            guard (1...31).contains(dayOfMonth) else {
                throw Failure.badField("dayOfMonth（1–31）", "周期规则", n)
            }
            return BackupSnapshot.RuleRow(
                title: try requiredText(row, "title", "周期规则", n),
                amount: amount,
                isExpense: type.isEmpty ? true : type == "expense",
                category: text(row["category"]).isEmpty ? "其他" : text(row["category"]),
                dayOfMonth: dayOfMonth,
                lastRunKey: text(row["lastRunKey"]),
                createdAt: try optionalDate(row, "createdAt", "周期规则", n) ?? .now,
                uid: text(row["uid"])
            )
        }

        snapshot.deliveries = try rows(root["deliveries"], "配送").enumerated().map { index, row in
            let n = index + 1
            return BackupSnapshot.DeliveryRow(
                guestName: text(row["guest"]),
                phone: text(row["phone"]),
                address: text(row["address"]),
                items: text(row["items"]),
                amount: try amountOrZero(row, "配送", n),
                orderedAt: try requiredDate(row, "orderedAt", "配送", n),
                expectedAt: try optionalDate(row, "expectedAt", "配送", n),
                deliveredAt: try optionalDate(row, "deliveredAt", "配送", n),
                feedback: text(row["feedback"]),
                createdAt: try optionalDate(row, "createdAt", "配送", n) ?? .now
            )
        }

        snapshot.expiries = try rows(root["expiries"], "临期货").enumerated().map { index, row in
            let n = index + 1
            return BackupSnapshot.ExpiryRow(
                name: try requiredText(row, "name", "临期货", n),
                expiresAt: try requiredDate(row, "expiresAt", "临期货", n),
                isHandled: try strictFlag(row, "handled", fallback: false, "临期货", n),
                handledAt: try optionalDate(row, "handledAt", "临期货", n),
                createdAt: try optionalDate(row, "createdAt", "临期货", n) ?? .now
            )
        }

        guard !snapshot.isEmpty else { throw Failure.empty }

        // 账目里提到的客户，备份里必须有：没有就记成散客，但要数出来
        let names = Set(snapshot.customers.map(\.name))
        snapshot.orphanEntryCount = snapshot.entries.filter {
            !$0.customerName.isEmpty && !names.contains($0.customerName)
        }.count

        return snapshot
    }

    // MARK: 覆盖写入

    /// 清空 + 写入是**一个事务**：任何一步失败都回滚，原账本一笔不少。
    /// 调用前 snapshot 已经整份校验过，所以进到这里只剩写盘本身可能失败。
    @MainActor
    static func apply(_ snapshot: BackupSnapshot, context: ModelContext) throws {
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }

        do {
            try deleteAll(context: context)
            insert(snapshot, context: context)
            try context.save()
        } catch {
            // 删掉的、插进去的全退回去：原账本完好
            context.rollback()
            throw error
        }

        // 提醒不跟着备份走：系统里那几条请求还指着刚删掉的旧待办（以及旧 id），
        // 写盘成功以后按恢复出来的待办重排一遍，行上的小铃铛才不是哑的。
        // 放在事务外面：通知出问题不能被报成「恢复失败」。
        if let restored = try? context.fetch(FetchDescriptor<TodoItem>()) {
            Reminders.rescheduleAll(restored)
        }
    }

    /// 只清空、不写入（设置里的「清空全部数据」）：同样是一个事务
    @MainActor
    static func wipe(context: ModelContext) throws {
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }

        do {
            try deleteAll(context: context)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// 把一份已经校验过的备份写进上下文（不 save）
    @MainActor
    private static func insert(_ snapshot: BackupSnapshot, context: ModelContext) {

        var customers: [String: Customer] = [:]
        for row in snapshot.customers {
            let customer = Customer(name: row.name, term: row.term, createdAt: row.createdAt)
            context.insert(customer)
            customers[row.name] = customer
        }

        for row in snapshot.entries {
            let entry = LedgerEntry(
                amount: row.amount,
                isExpense: row.isExpense,
                category: row.category.isEmpty ? "其他" : row.category,
                note: row.note,
                date: row.date,
                isSettled: row.isSettled,
                dueDate: row.dueDate,
                customer: customers[row.customerName],
                channel: row.channel,
                nature: row.nature,
                isReconciled: row.isReconciled,
                recurringKey: row.recurringKey
            )
            context.insert(entry)
        }

        for row in snapshot.todos {
            context.insert(
                TodoItem(
                    title: row.title,
                    detail: row.detail,
                    isDone: row.isDone,
                    dueDate: row.dueDate,
                    createdAt: row.createdAt,
                    reminderDate: row.reminderDate,
                    completedAt: row.completedAt
                )
            )
        }

        for row in snapshot.memos {
            context.insert(
                Memo(title: row.title, content: row.content, isPinned: row.isPinned, createdAt: row.createdAt)
            )
        }

        for row in snapshot.rules {
            context.insert(
                RecurringRule(
                    title: row.title,
                    amount: row.amount,
                    isExpense: row.isExpense,
                    category: row.category,
                    dayOfMonth: row.dayOfMonth,
                    lastRunKey: row.lastRunKey,
                    createdAt: row.createdAt,
                    uid: row.uid.isEmpty ? nil : row.uid
                )
            )
        }

        for row in snapshot.deliveries {
            context.insert(
                Delivery(
                    guestName: row.guestName,
                    phone: row.phone,
                    address: row.address,
                    items: row.items,
                    amount: row.amount,
                    orderedAt: row.orderedAt,
                    expectedAt: row.expectedAt,
                    deliveredAt: row.deliveredAt,
                    feedback: row.feedback,
                    createdAt: row.createdAt
                )
            )
        }

        for row in snapshot.expiries {
            context.insert(
                ExpiryItem(
                    name: row.name,
                    expiresAt: row.expiresAt,
                    isHandled: row.isHandled,
                    handledAt: row.handledAt,
                    createdAt: row.createdAt
                )
            )
        }
    }

    /// 只删对象、不 save：清空与写入共用同一个事务
    @MainActor
    private static func deleteAll(context: ModelContext) throws {
        try context.fetch(FetchDescriptor<LedgerEntry>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<TodoItem>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<Memo>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<RecurringRule>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<Delivery>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<ExpiryItem>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<Customer>()).forEach { context.delete($0) }
    }

    // MARK: 取值（严格：坏了就报，不猜）

    private static func rows(_ value: Any?, _ block: String) throws -> [[String: Any]] {
        guard let value, !(value is NSNull) else { return [] }
        guard let array = value as? [Any] else { throw Failure.badBlock(block) }
        var result: [[String: Any]] = []
        for (index, item) in array.enumerated() {
            guard let row = item as? [String: Any] else { throw Failure.badRow(block, index + 1) }
            result.append(row)
        }
        return result
    }

    private static func requiredText(
        _ row: [String: Any], _ key: String, _ block: String, _ index: Int
    ) throws -> String {
        guard let raw = row[key], !(raw is NSNull) else {
            throw Failure.missing(label(key), block, index)
        }
        let value = text(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { throw Failure.missing(label(key), block, index) }
        return value
    }

    private static func requiredDate(
        _ row: [String: Any], _ key: String, _ block: String, _ index: Int
    ) throws -> Date {
        guard let raw = row[key], !(raw is NSNull), let value = date(raw) else {
            throw Failure.badDate(label(key), block, index)
        }
        return value
    }

    private static func optionalDate(
        _ row: [String: Any], _ key: String, _ block: String, _ index: Int
    ) throws -> Date? {
        guard let raw = row[key], !(raw is NSNull) else { return nil }
        if let string = raw as? String, string.trimmingCharacters(in: .whitespaces).isEmpty {
            return nil
        }
        guard let value = date(raw) else { throw Failure.badDate(label(key), block, index) }
        return value
    }

    private static func positiveAmount(
        _ row: [String: Any], _ block: String, _ index: Int
    ) throws -> Double {
        guard let raw = row["amount"] else { throw Failure.amount(block, index, "没写金额") }
        guard let value = number(raw), value.isFinite else {
            throw Failure.amount(block, index, "不是数字")
        }
        guard value > 0 else {
            throw Failure.amount(block, index, "金额要大于 0（现在是 \(text(raw))）")
        }
        guard value < 1_000_000_000 else {
            throw Failure.amount(block, index, "金额大得不正常（\(text(raw))）")
        }
        return value
    }

    /// 配送单的钱可以不填（0），但不能是负数或乱码
    private static func amountOrZero(
        _ row: [String: Any], _ block: String, _ index: Int
    ) throws -> Double {
        guard let raw = row["amount"], !(raw is NSNull) else { return 0 }
        guard let value = number(raw), value.isFinite, value >= 0, value < 1_000_000_000 else {
            throw Failure.amount(block, index, "不能是负数或乱码（\(text(raw))）")
        }
        return value
    }

    private static func strictFlag(
        _ row: [String: Any], _ key: String, fallback: Bool, _ block: String, _ index: Int
    ) throws -> Bool {
        guard let raw = row[key], !(raw is NSNull) else { return fallback }
        if let bool = raw as? Bool { return bool }
        if let number = raw as? NSNumber { return number.boolValue }
        if let string = raw as? String {
            let lowered = string.lowercased()
            if ["true", "1", "yes", "是"].contains(lowered) { return true }
            if ["false", "0", "no", "否", ""].contains(lowered) { return false }
        }
        throw Failure.badFlag(label(key), block, index)
    }

    /// 报错时用的人话字段名
    private static func label(_ key: String) -> String {
        switch key {
        case "name": "name（名字）"
        case "title": "title（标题）"
        case "date": "date（日期）"
        case "dueDate": "dueDate（约定收款日）"
        case "due": "due（日子）"
        case "reminder": "reminder（提醒时间）"
        case "completedAt": "completedAt（完成时间）"
        case "createdAt": "createdAt（创建时间）"
        case "orderedAt": "orderedAt（下单时间）"
        case "expectedAt": "expectedAt（说好的时间）"
        case "deliveredAt": "deliveredAt（送达时间）"
        case "expiresAt": "expiresAt（到期日）"
        case "handledAt": "handledAt（处理时间）"
        case "handled": "handled（处理没处理）"
        case "settled": "settled（收没收）"
        case "reconciled": "reconciled（对不对过账）"
        case "done": "done（做没做完）"
        case "pinned": "pinned（置不置顶）"
        default: key
        }
    }

    private static func text(_ value: Any?) -> String {
        if let string = value as? String { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return ""
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String, let value = Double(string) { return value }
        return nil
    }

    private static func date(_ value: Any?) -> Date? {
        if let string = value as? String {
            guard !string.isEmpty else { return nil }
            if let date = iso.date(from: string) { return date }
            if let date = isoFractional.date(from: string) { return date }
            if let date = plainDate.date(from: string) { return date }
            return nil
        }
        if let number = value as? NSNumber { return Date(timeIntervalSince1970: number.doubleValue) }
        return nil
    }
}

// MARK: - 备份 / 恢复界面

/// 备份 JSON 是一「页」不是弹窗：整屏打开，页眉用 App 自己的大标题 + 关闭圆钮，
/// 不再套系统弹窗的毛玻璃导航条——那层玻璃会把壁纸糊成一条白霂、把标题洗得发灰，
/// 三个分区标题带也会因为弹窗窗口的坐标系和整屏对不上，显出三条不贴壁纸的灰条。
struct BackupPageView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query private var entries: [LedgerEntry]
    @Query private var customers: [Customer]
    @Query private var todos: [TodoItem]
    @Query private var memos: [Memo]
    @Query private var rules: [RecurringRule]
    @Query private var deliveries: [Delivery]
    @Query private var expiries: [ExpiryItem]

    @State private var exportedURL: URL?
    @State private var showingImporter = false
    @State private var pendingSnapshot: BackupSnapshot?
    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var showingAlert = false
    @State private var note: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var dueCount: Int {
        entries.filter { $0.dueDate != nil }.count
    }

    private var localSummary: String {
        "客户 \(customers.count) 位 · 账目 \(entries.count) 笔 · 待办 \(todos.count) 件"
            + " · 备忘 \(memos.count) 条 · 规则 \(rules.count) 条 · 配送 \(deliveries.count) 单"
            + " · 临期货 \(expiries.count) 件"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("客户", value: "\(customers.count) 位")
                        .cardRow(top: true)
                    LabeledContent("账目", value: "\(entries.count) 笔")
                        .cardRow()
                    LabeledContent("待办", value: "\(todos.count) 件")
                        .cardRow()
                    LabeledContent("备忘", value: "\(memos.count) 条")
                        .cardRow()
                    LabeledContent("周期规则", value: "\(rules.count) 条")
                        .cardRow()
                    LabeledContent("配送单", value: "\(deliveries.count) 单")
                        .cardRow()
                    LabeledContent("临期货", value: "\(expiries.count) 件")
                        .cardRow(bottom: true)

                    Text("其中 \(dueCount) 笔账带着约定收款日，导出的 JSON 会一起带上。")
                        .sectionNote()
                } header: {
                    Text("现在这份账本").pinnedHeader()
                }

                Section {
                    if let exportedURL {
                        ShareLink(item: exportedURL) {
                            Label("导出备份文件", systemImage: "square.and.arrow.up")
                                .foregroundStyle(.primary)
                        }
                        .cardRow(top: true)

                        Button("重新生成备份文件") { makeExport() }
                            .foregroundStyle(.primary)
                            .cardRow()

                        Text(exportedURL.lastPathComponent)
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                            .cardRow(bottom: true)
                    } else {
                        Button("导出备份文件") { makeExport() }
                            .foregroundStyle(.primary)
                            .cardRow()
                    }

                    Text("是真正的 .json 文件：分享到「文件」、发给自己都行。里面有客户、账目、待办、备忘、周期规则、配送单和临期货。")
                        .sectionNote()
                } header: {
                    Text("导出").pinnedHeader()
                }

                Section {
                    // 行的上下封口按同一个计数算：以前几个 if 各自推 bottom，
                    // 多一行就会有卡没封口、文字压到按钮上
                    let hasRestore = exportedURL != nil
                    let lastRow = note != nil ? 2 : (hasRestore ? 1 : 0)

                    Button("从文件导入…") { showingImporter = true }
                        .foregroundStyle(.primary)
                        .cardRow(top: true, bottom: lastRow == 0)

                    if hasRestore {
                        Button("用刚导出的文件恢复") { restoreExportedFile() }
                            .foregroundStyle(.primary)
                            .cardRow(bottom: lastRow == 1)
                    }

                    if let note {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(Ink.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .cardRow(bottom: true)
                    }

                    Text("导入前逐条校验（版本、类型、金额、日期、必填）：任何一条不对就整份不导入、并指名说是哪一条；覆盖那一一步是一个事务，写盘失败会整份回滚，现有数据一点都不会动。")
                        .sectionNote()
                } header: {
                    Text("恢复").pinnedHeader()
                }
            }
            .listStyle(.inset)
            .listSectionSpacing(Radius.gap)
            // 不用系统导航条（`.toolbar(.hidden)`）：
            // 1) 导航条那层无色玻璃会在壁纸上方叠出一条硬边的白霂，上下断成两截；
            // 2) 分区标题带要按整屏坐标取色，才和壁纸接得上。
            // 页眉改用 App 自己的 PageHeader：34pt 墨色大标题 + 关闭圆钮，一眼看得清。
            .scrollContentBackground(.hidden)
            .background(WallpaperBackground())
            // 顶部硬边界、底部交给自己的玻璃：和今天/待办/日历/经营同一口径
            .scrollEdgeEffectStyle(.hard, for: .top)
            .scrollEdgeEffectHidden(true, for: .bottom)
            // 最后一行不贴屏幕底边：脚注贴在边上会被裁掉半行
            .contentMargins(.bottom, 28, for: .scrollContent)
            .safeAreaInset(edge: .top, spacing: 0) {
                PageHeader(title: "备份 JSON") {
                    Button {
                        dismiss()
                    } label: {
                        HeaderActionIcon(icon: "xmark")
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("关闭备份")
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            // 工具栏/按钮一律墨色，绿只留给页面里的强调
            .tint(.primary)
            // 覆盖恢复的最后一道：墨色滑块拖到最右才动手（减弱动效时换成普通按钮）。
            // 放在页眉之后：遮罩连页眉一起压暗，不留一条亮边
            .overlay { restoreConfirmOverlay }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.json]
            ) { result in
                switch result {
                case .success(let url):
                    importFile(at: url)
                case .failure:
                    present(title: "没能打开文件", message: "可以再选一次。现有数据没动。")
                }
            }
            .alert(alertTitle, isPresented: $showingAlert) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
        }
    }

    // MARK: 覆盖恢复的确认卡

    @ViewBuilder
    private var restoreConfirmOverlay: some View {
        if let snapshot = pendingSnapshot {
            ZStack {
                Color.black
                    .opacity(0.32)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { pendingSnapshot = nil }
                    .accessibilityLabel("取消恢复")
                    .accessibilityAddTraits(.isButton)

                RestoreConfirmCard(
                    localSummary: localSummary,
                    snapshot: snapshot,
                    reduceMotion: reduceMotion,
                    onCancel: { pendingSnapshot = nil },
                    onConfirm: { apply(snapshot) }
                )
                .padding(.horizontal, 16)
            }
            .transition(.opacity)
        }
    }

    private func apply(_ snapshot: BackupSnapshot) {
        do {
            try BackupFile.apply(snapshot, context: context)
            // 写进去了才报成功：失败时这一页不会说「已恢复」
            note = restoreNote(snapshot)
            pendingSnapshot = nil
            Haptics.success()
        } catch {
            pendingSnapshot = nil
            AlertPresenter.present(
                title: "恢复没成功，原账本没动",
                message: "\(error.localizedDescription)\n写盘时出错了，已经把那一步整份回滚，现在的账本还是原来那些。"
            )
        }
    }

    /// 成功回执：倒了什么、多少；有客户对不上的就顺带说一声
    private func restoreNote(_ snapshot: BackupSnapshot) -> String {
        var line = "已恢复：\(snapshot.summaryLine)"
        if snapshot.orphanEntryCount > 0 {
            line += "。其中 \(snapshot.orphanEntryCount) 笔的客户名不在客户簿里，记成了散客。"
        }
        return line
    }

    // MARK: 动作

    private func makeExport() {
        let text = Backup.json(
            entries: entries,
            customers: customers,
            todos: todos,
            memos: memos,
            rules: rules,
            deliveries: deliveries,
            expiries: expiries
        )
        // 拼不出来就直说：以前这里会写下一个空的 `{}` 文件、还报「已生成」，
        // 那种备份拿到手才发现是空的，比失败更坑
        guard let text else {
            present(
                title: "没能生成备份",
                message: "这次的数据没拼成 JSON（账本本身没动）。稍后再试一次；如果一直不行，先把账本留着，别清空。"
            )
            Haptics.error()
            return
        }
        guard let url = BackupFile.writeFile(text: text) else {
            present(title: "没能生成备份", message: "手机上暂时写不了临时文件，稍后再试。")
            return
        }
        exportedURL = url
        note = "已生成 \(url.lastPathComponent)"
    }

    private func restoreExportedFile() {
        guard let url = exportedURL else { return }
        do {
            let data = try Data(contentsOf: url)
            let snapshot = try BackupFile.snapshot(from: data)
            withAnimation(Motion.snappy(reduceMotion)) { pendingSnapshot = snapshot }
        } catch {
            present(title: "导入失败", message: "\(error.localizedDescription) 现有数据没动。")
        }
    }

    private func importFile(at url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let snapshot = try BackupFile.snapshot(from: data)
            withAnimation(Motion.snappy(reduceMotion)) { pendingSnapshot = snapshot }
        } catch {
            present(title: "导入失败", message: "\(error.localizedDescription) 现有数据没动。")
        }
    }

    private func present(title: String, message: String) {
        alertTitle = title
        alertMessage = message
        showingAlert = true
    }
}
