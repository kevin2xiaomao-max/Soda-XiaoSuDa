import Foundation
import SwiftData
import UIKit
import UserNotifications

// MARK: - 周条带用的日期算术（周一起始）

enum WeekMath {
    /// 给定日期所在周的周一
    static func monday(of date: Date, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: day) // 1 = 周日
        let offset = (weekday + 5) % 7                       // 周一 = 0
        return calendar.date(byAdding: .day, value: -offset, to: day) ?? day
    }

    static func days(inWeekOf date: Date, calendar: Calendar = .current) -> [Date] {
        let start = monday(of: date, calendar: calendar)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    static func sameDay(_ a: Date, _ b: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(a, inSameDayAs: b)
    }

    static func weekTitle(_ date: Date) -> String {
        let days = days(inWeekOf: date)
        guard let first = days.first, let last = days.last else { return "" }
        return "\(first.shortDay) — \(last.shortDay)"
    }

    /// 一、二、三…
    static func weekdayLetter(_ date: Date) -> String {
        let index = Calendar.current.component(.weekday, from: date)
        let letters = ["日", "一", "二", "三", "四", "五", "六"]
        return letters[(index - 1 + 7) % 7]
    }
}

// MARK: - 经营口径（B）：毛利 = 收入 − 成本类支出

enum Business {
    /// 计入「成本」的分类，其余支出算经营费用
    static let costCategories: Set<String> = ["进货", "运费", "房租", "水电", "人工"]
    static let channels = ["现金", "微信", "支付宝"]

    static func nature(for category: String) -> String {
        costCategories.contains(category) ? "成本" : "经营"
    }

    static func monthKey(_ date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", comps.year ?? 0, comps.month ?? 0)
    }

    /// 2026年3月（固定中文，不跟系统语言）
    static func monthTitle(_ date: Date) -> String {
        date.formatted(.dateTime.year().month().locale(AppLocale.zh))
    }

    static func daysInMonth(_ date: Date, calendar: Calendar = .current) -> Int {
        calendar.range(of: .day, in: .month, for: date)?.count ?? 30
    }

    static func dayOfMonth(_ date: Date, calendar: Calendar = .current) -> Int {
        calendar.component(.day, from: date)
    }

    static func isSameMonth(_ a: Date, _ b: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(a, equalTo: b, toGranularity: .month)
    }

    struct Summary {
        var income: Double = 0
        /// 成本类支出
        var cost: Double = 0
        /// 经营类支出
        var operating: Double = 0

        /// 口径 B：毛利 = 收入 − 成本类支出
        var grossProfit: Double { income - cost }
        /// 经营净额 = 收入 − 全部支出
        var net: Double { income - cost - operating }
        var expense: Double { cost + operating }
    }

    /// 收入只算已经收到的钱（和今日收款、周柱状图、对账同一套口径），
    /// 没收回来的一律只进「待收」，不进收入、不进毛利。
    static func summary(of entries: [LedgerEntry]) -> Summary {
        var result = Summary()
        for entry in entries {
            if entry.isExpense {
                if entry.isCost { result.cost += entry.amount } else { result.operating += entry.amount }
            } else if entry.isSettled {
                result.income += entry.amount
            }
        }
        return result
    }

    /// 按渠道汇总当月收款（只算已收）
    static func channelTotals(of entries: [LedgerEntry]) -> [(channel: String, total: Double, count: Int)] {
        channels.map { channel in
            let matched = entries.filter { !$0.isExpense && $0.isSettled && $0.channel == channel }
            return (channel, matched.reduce(0) { $0 + $1.amount }, matched.count)
        }
    }
}

// MARK: - 周期记账：同一个月只生成一次（启动时补齐漏掉的月份）

enum RecurringRunner {
    private struct PendingEdit: LocalizedError {
        var errorDescription: String? { "还有未保存的修改" }
    }
    /// 一次最多往前补多少个月：到了就停，但会告诉用户（以前是静默截断）
    static let maxMonthsPerRun = 36

    /// 一次补记的结果：生成了几笔、跳过几笔重复、哪几条规则被截断、写盘有没有出错
    struct Outcome {
        var created = 0
        /// 已经有同一标识的账目：跳过，不重复入账
        var skipped = 0
        /// 一次要补的月份超过上限的规则名
        var truncated: [String] = []
        var failure: Error?
    }

    /// 启动 / 回前台时调：自己取规则，不用页面上先有 @Query
    @MainActor
    @discardableResult
    static func runAll(context: ModelContext) -> Outcome {
        do {
            return run(context: context, rules: try context.fetch(FetchDescriptor<RecurringRule>()))
        } catch {
            var outcome = Outcome()
            outcome.failure = error
            return outcome
        }
    }

    /// 从上次生成的月份往后一月一月走到本月：中间没开 App 的月份一次补齐，
    /// 当月还没到日子就先不生成（留到那天以后再补）。
    ///
    /// 幂等：每一笔同时写一个 `recurringKey`（「规则 uid｜月份」），
    /// 生成前先拿全部已有标识比对，同一条规则同一个月永远只会有一笔。
    /// 账目生成与规则更新（lastRunKey）在**同一个事务**里：要么一起进去，要么一起不动。
    @MainActor
    @discardableResult
    static func run(context: ModelContext, rules: [RecurringRule]) -> Outcome {
        var outcome = Outcome()
        guard !rules.isEmpty else { return outcome }
        // Shared context may still hold an edit from another screen.
        guard !context.hasChanges else {
            outcome.failure = PendingEdit()
            AlertPresenter.present(title: "周期记账已暂停", message: "还有未保存的修改，请完成后再补记。")
            return outcome
        }

        let calendar = Calendar.current
        let now = Date.now
        let currentKey = Business.monthKey(now)
        let currentDay = Business.dayOfMonth(now)

        // 自己写盘：关掉自动保存，不让别的时机插到这一批中间
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }

        var dirty = false

        do {
            // 已经生成过的月份一次取全
            var existing = Set<String>()
            for entry in try context.fetch(FetchDescriptor<LedgerEntry>()) {
                if let key = entry.recurringKey, !key.isEmpty { existing.insert(key) }
            }

            for rule in rules {
                if rule.uid?.isEmpty ?? true { rule.uid = UUID().uuidString; dirty = true }
                let uid = rule.uid ?? ""

                let createdMonth = monthStart(of: rule.createdAt, calendar: calendar)
                var cursor: Date
                if let last = month(fromKey: rule.lastRunKey, calendar: calendar),
                   let next = calendar.date(byAdding: .month, value: 1, to: last) {
                    cursor = next
                } else {
                    cursor = createdMonth
                }
                // 再早也不能早于规则创建的那个月
                if cursor < createdMonth { cursor = createdMonth }

                var lastKey = rule.lastRunKey
                var months = 0

                while true {
                    let monthKey = Business.monthKey(cursor, calendar: calendar)
                    if monthKey > currentKey { break }

                    let day = min(rule.dayOfMonth, Business.daysInMonth(cursor, calendar: calendar))
                    // 本月还没到日子：先停，到了那天启动时会补上
                    if monthKey == currentKey && day > currentDay { break }

                    // 还有月份没补，但已经到上限：报给用户，剩下的下次接着补
                    if months >= maxMonthsPerRun {
                        outcome.truncated.append(rule.title)
                        break
                    }

                    let start = monthStart(of: cursor, calendar: calendar)
                    guard let date = calendar.date(byAdding: .day, value: day - 1, to: start) else { break }

                    let key = uid + "|" + monthKey
                    if existing.contains(key) {
                        // 这一笔已经在了（上次写过、或从备份恢复的）：跳过，不再插一遍
                        outcome.skipped += 1
                    } else {
                        context.insert(
                            LedgerEntry(
                                amount: rule.amount,
                                isExpense: rule.isExpense,
                                category: rule.category,
                                note: rule.title,
                                date: date,
                                nature: rule.isExpense ? Business.nature(for: rule.category) : "",
                                recurringKey: key
                            )
                        )
                        existing.insert(key)
                        outcome.created += 1
                        dirty = true
                    }

                    lastKey = monthKey
                    months += 1

                    guard let next = calendar.date(byAdding: .month, value: 1, to: cursor) else { break }
                    cursor = next
                }

                if lastKey != rule.lastRunKey {
                    rule.lastRunKey = lastKey
                    dirty = true
                }
            }

            // 账目与规则更新一起落盘
            if dirty { try context.save() }
        } catch {
            context.rollback()
            outcome.created = 0
            outcome.skipped = 0
            outcome.failure = error
        }

        if let failure = outcome.failure {
            AlertPresenter.present(
                title: "周期记账没写成",
                message: "这次一笔都没生成，账本保持原样：\(failure.localizedDescription)\n下次打开 App 会再试一次。"
            )
        } else if !outcome.truncated.isEmpty {
            let names = outcome.truncated.prefix(3).joined(separator: "、")
            let suffix = outcome.truncated.count > 3 ? " 等 \(outcome.truncated.count) 条规则" : ""
            AlertPresenter.present(
                title: "周期记账没补完",
                message: "「\(names)」\(suffix)一次要补的月份超过 \(maxMonthsPerRun) 个。"
                    + "这次每条先补到 \(maxMonthsPerRun) 个月，剩下的下次打开 App 接着补——不会漏，也不会重复。"
            )
        }

        return outcome
    }

    /// 2026-12 → 那个月的 1 号
    private static func month(fromKey key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-")
        guard parts.count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]) else { return nil }
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = 1
        return calendar.date(from: comps)
    }

    private static func monthStart(of date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
    }
}

// MARK: - 本地提醒（待办）

/// 提醒后端：默认走系统 `UNUserNotificationCenter`；自检时注入隔离桩，不碰真实通知中心。
protocol ReminderBackend: Sendable {
    func pendingIdentifiers(_ completion: @escaping ([String]) -> Void)
    func removePending(identifiers: [String])
    func authorizationStatus() async -> UNAuthorizationStatus
    func add(_ request: UNNotificationRequest) async
}

struct SystemReminderBackend: ReminderBackend, @unchecked Sendable {
    private let center = UNUserNotificationCenter.current()

    func pendingIdentifiers(_ completion: @escaping ([String]) -> Void) {
        center.getPendingNotificationRequests { requests in
            completion(requests.map(\.identifier))
        }
    }

    func removePending(identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func add(_ request: UNNotificationRequest) async {
        try? await center.add(request)
    }
}

enum Reminders {
    /// 系统通知权限被拒的标记：待办行据此把「已设提醒」改成「提醒没打开」
    static let deniedKey = "reminders.permissionDenied"

    /// 待办提醒的 id 前缀：恢复备份时要靠它把旧请求一次扫干净
    static let prefix = "todo-"

    static func identifier(for todo: TodoItem) -> String {
        "todo-\(todo.createdAt.timeIntervalSince1970)"
    }

    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// 申请权限并把结果记下来（被拒时提醒照样存着，只是到时候不会响）
    @discardableResult
    static func authorize() async -> Bool {
        let granted = await requestPermission()
        UserDefaults.standard.set(!granted, forKey: deniedKey)
        return granted
    }

    /// 启动 / 回前台时看一眼系统里的权限状态：用户在设置里关掉或打开，界面跟着改
    static func refreshPermission() {
        Task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            let denied = settings.authorizationStatus == .denied
            UserDefaults.standard.set(denied, forKey: deniedKey)
        }
    }

    static func schedule(for todo: TodoItem) {
        cancel(for: todo)
        guard let request = request(for: todo) else { return }

        Task {
            guard await authorize() else { return }
            try? await UNUserNotificationCenter.current().add(request)
        }
    }

    /// 恢复备份之后：系统里那些请求还指着刚被删掉的旧待办，得先清、再按恢复出的待办重排。
    ///
    /// 顺序不能反：restore 出来的待办可能和旧的撞 id，不先扫一遍就会把刚排上的那条也取消掉。
    /// 这里**不弹系统权限询问**：恢复不是「用户刚设了个提醒」的时机；
    /// 没问过就先不排（行上的铃铛在下次点保存时再问一次），已允许就全部重排。
    static func rescheduleAll(
        _ todos: [TodoItem],
        backend: ReminderBackend = SystemReminderBackend()
    ) {
        let upcoming = todos
            .filter { !$0.isDone }
            .compactMap { todo -> UNNotificationRequest? in request(for: todo) }

        backend.pendingIdentifiers { identifiers in
            let stale = identifiers.filter { $0.hasPrefix(prefix) }
            if !stale.isEmpty {
                backend.removePending(identifiers: stale)
            }
            guard !upcoming.isEmpty else { return }

            Task {
                let status = await backend.authorizationStatus()
                switch status {
                case .authorized, .provisional, .ephemeral:
                    for request in upcoming {
                        await backend.add(request)
                    }
                case .denied, .notDetermined:
                    // 没允许就不排：挂上去也不会响，还会把「提醒没打开」这句话变成谎
                    break
                @unknown default:
                    break
                }
            }
        }
    }

    /// 一条待办提醒长什么样：内容 + 那一天那个时刻的触发器。到点已过就不排。
    private static func request(for todo: TodoItem) -> UNNotificationRequest? {
        guard let fireDate = todo.reminderDate, fireDate > .now else { return nil }

        let content = UNMutableNotificationContent()
        content.title = Soda.name
        content.body = "有一项待办到时间了。"
        content.sound = .default

        let comps = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute], from: fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        return UNNotificationRequest(
            identifier: identifier(for: todo), content: content, trigger: trigger
        )
    }

    static func cancel(for todo: TodoItem) {
        cancel(identifier: identifier(for: todo))
    }

    static func cancel(identifier: String) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}

// MARK: - 剪贴板（导出预览复制 / 自检共用）

/// 剪贴板后端：生产实现仍写系统 `UIPasteboard.general`；
/// 自检注入隔离桩，全程不读取、不覆盖、不清空用户真实剪贴板。
@MainActor
protocol PasteboardBackend {
    func write(_ text: String)
    func read() -> String?
}

/// 生产实现：原来的 `UIPasteboard.general`，预览页复制行为不变。
@MainActor
struct SystemPasteboardBackend: PasteboardBackend {
    func write(_ text: String) {
        UIPasteboard.general.string = text
    }

    func read() -> String? {
        UIPasteboard.general.string
    }
}

// MARK: - 导出与备份

enum Backup {
    /// CSV：含支出性质列，方便在表格里再做统计。
    /// 金额隐藏开启时，预览 / 复制 / 存文件共用这一份文本：金额列与文字里的 ¥ 金额全部遮罩，不绕过隐私开关。
    /// `maskAmounts` 默认 nil = 读全局开关；自检时可显式指定而不改全局设置。
    static func csv(entries: [LedgerEntry], maskAmounts: Bool? = nil) -> String {
        let hidden = maskAmounts ?? Privacy.isHidden
        func scrub(_ value: String) -> String { Privacy.scrubbed(value, when: hidden) }

        var rows = ["日期,类型,金额,分类,支出性质,客户,渠道,已收/已付,备注"]
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"

        for entry in entries.sorted(by: { $0.date < $1.date }) {
            let fields = [
                formatter.string(from: entry.date),
                entry.isExpense ? "支出" : "收款",
                hidden ? Privacy.mask : String(format: "%.2f", entry.amount),
                scrub(entry.category),
                entry.isExpense ? (entry.isCost ? "成本" : "经营") : "",
                scrub(entry.counterpart),
                entry.isExpense ? "" : entry.channel,
                entry.isSettled ? "是" : "否",
                scrub(entry.note)
            ]
            rows.append(fields.map(quote).joined(separator: ","))
        }
        return rows.joined(separator: "\n")
    }

    private static func quote(_ value: String) -> String {
        guard value.contains(",") || value.contains("\"") || value.contains("\n") else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: 导出预览的「复制」「存成文件」（预览页与自检共用同一条路径）

    /// 复制当前文本到剪贴板（隐藏时传进来的已是遮罩文本）。
    /// 默认走系统剪贴板（生产行为不变）；自检传隔离桩后端，不读写用户真实剪贴板。
    @MainActor
    static func copyToPasteboard(
        _ text: String,
        backend: PasteboardBackend? = nil
    ) {
        (backend ?? SystemPasteboardBackend()).write(text)
    }

    /// 把当前文本写到临时目录的固定路径（CSV 带 BOM，Excel 打开中文不乱码）。
    /// 同一路径原子覆盖写：隐藏开关切换后重写就是同一份遮罩文本，不会留下旧明文文件。
    static func writePreviewFile(text: String, named name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let body = name.hasSuffix(".csv") ? "\u{FEFF}" + text : text
        do {
            try Data(body.utf8).write(to: url, options: [.atomic, .completeFileProtection])
            return url
        } catch {
            return nil
        }
    }

    /// JSON 全量备份。拼不出合法 JSON 就返回 nil：
    /// 绝不返回一个 `{}` 去冒充备份——那会生成一个空文件，界面还会报「已生成」。
    static func json(
        entries: [LedgerEntry],
        customers: [Customer],
        todos: [TodoItem],
        memos: [Memo],
        rules: [RecurringRule],
        deliveries: [Delivery],
        expiries: [ExpiryItem],
        assistantReminders: [BackupSnapshot.ReminderRow],
        countdowns: [BackupSnapshot.CountdownRow]
    ) -> String? {
        let iso: ISO8601DateFormatter = {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return formatter
        }()

        let entryList: [[String: Any]] = entries.map { entry in
            [
                "date": iso.string(from: entry.date),
                "amount": entry.amount,
                "type": entry.isExpense ? "expense" : "income",
                "category": entry.category,
                "nature": entry.nature,
                "channel": entry.channel,
                "settled": entry.isSettled,
                "reconciled": entry.isReconciled,
                "note": entry.note,
                "customer": entry.customer?.name ?? "",
                // v6：按客户 UUID 挂账（同名客户也能分清）；旧版只写名字
                "customerID": entry.customer?.uid ?? "",
                // 约定收款日也要进备份，恢复时原样回来
                "dueDate": entry.dueDate.map { iso.string(from: $0) } ?? "",
                // 周期规则生成的唯一标识：恢复后不会因为重启又生成一遍
                "recurringKey": entry.recurringKey ?? ""
            ]
        }
        let customerList: [[String: Any]] = customers.map { customer in
            [
                "name": customer.name,
                "term": customer.term,
                // v6：持久化 UUID + 电话（全链：建档 / 拨号 / 搜索 / 备份 / 恢复）
                "uid": customer.uid ?? "",
                "phone": customer.phone ?? "",
                "createdAt": iso.string(from: customer.createdAt)
            ]
        }
        let todoList: [[String: Any]] = todos.map { todo in
            [
                "title": todo.title,
                "detail": todo.detail,
                "done": todo.isDone,
                "due": todo.dueDate.map { iso.string(from: $0) } ?? "",
                "reminder": todo.reminderDate.map { iso.string(from: $0) } ?? "",
                "completedAt": todo.completedAt.map { iso.string(from: $0) } ?? "",
                "createdAt": iso.string(from: todo.createdAt)
            ]
        }
        let memoList: [[String: Any]] = memos.map { memo in
            [
                "title": memo.title,
                "content": memo.content,
                "pinned": memo.isPinned,
                "createdAt": iso.string(from: memo.createdAt),
                // v6：最后修改时间跟着备份走，恢复后排序不变
                "updatedAt": iso.string(from: memo.updatedAt)
            ]
        }
        let ruleList: [[String: Any]] = rules.map { rule in
            [
                "title": rule.title,
                "amount": rule.amount,
                "type": rule.isExpense ? "expense" : "income",
                "category": rule.category,
                "dayOfMonth": rule.dayOfMonth,
                "lastRunKey": rule.lastRunKey,
                "uid": rule.uid ?? "",
                "createdAt": iso.string(from: rule.createdAt)
            ]
        }
        let deliveryList: [[String: Any]] = deliveries.map { delivery in
            [
                "guest": delivery.guestName,
                "phone": delivery.phone,
                "address": delivery.address,
                "items": delivery.items,
                "amount": delivery.amount,
                "orderedAt": iso.string(from: delivery.orderedAt),
                "expectedAt": delivery.expectedAt.map { iso.string(from: $0) } ?? "",
                "deliveredAt": delivery.deliveredAt.map { iso.string(from: $0) } ?? "",
                "feedback": delivery.feedback,
                "createdAt": iso.string(from: delivery.createdAt)
            ]
        }
        // 临期货也是一份账本：扔了没扔、到期日、处理时间都要带得回来
        let expiryList: [[String: Any]] = expiries.map { item in
            [
                "name": item.name,
                "expiresAt": iso.string(from: item.expiresAt),
                "handled": item.isHandled,
                "handledAt": item.handledAt.map { iso.string(from: $0) } ?? "",
                "createdAt": iso.string(from: item.createdAt)
            ]
        }

        // v7：助手提醒 + 倒数日也进备份（旧版没有这两块，恢复旧备份时保留现有）
        let reminderList: [[String: Any]] = assistantReminders.map { row in
            [
                "id": row.id,
                "title": row.title,
                "fireAt": iso.string(from: row.fireAt),
                "createdAt": iso.string(from: row.createdAt)
            ]
        }
        let countdownList: [[String: Any]] = countdowns.map { row in
            [
                "id": row.id,
                "title": row.title,
                "date": iso.string(from: row.date),
                "repeatYearly": row.repeatYearly,
                "remind": row.remind
            ]
        }

        let payload: [String: Any] = [
            "app": Soda.name,
            // 版本唯一常量：导出写的和读取校验的是同一个值
            "version": BackupFile.currentVersion,
            "counts": ["entries": entryList.count, "customers": customerList.count,
                "todos": todoList.count, "memos": memoList.count, "recurringRules": ruleList.count,
                "deliveries": deliveryList.count, "expiries": expiryList.count,
                "assistantReminders": reminderList.count, "countdowns": countdownList.count],
            "exportedAt": iso.string(from: .now),
            "entries": entryList,
            "customers": customerList,
            "todos": todoList,
            "memos": memoList,
            "recurringRules": ruleList,
            "deliveries": deliveryList,
            "expiries": expiryList,
            "assistantReminders": reminderList,
            "countdowns": countdownList
        ]

        guard JSONSerialization.isValidJSONObject(payload),
              let data = try? JSONSerialization.data(
                withJSONObject: payload,
                options: [.prettyPrinted, .withoutEscapingSlashes]
              ),
              let text = String(data: data, encoding: .utf8) else {
            return nil
        }
        return text
    }
}
