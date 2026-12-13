import Foundation
import UserNotifications

// MARK: - 晨报文案

enum MorningLine {
    /// 今天页那张卡：说的是「屏幕上这天」的情况。
    /// 卡片是活的，每次渲染都按当前数据重算，所以这里可以有具体数字。
    static func make(
        entries: [LedgerEntry],
        todos: [TodoItem],
        pendingDeliveries: Int = 0,
        selected: Date = .now,
        calendar: Calendar = .current
    ) -> String {
        let receivables = entries.filter { !$0.isExpense && !$0.isSettled }
        let total = receivables.reduce(0) { $0 + $1.amount }
        let overdue = receivables.filter { $0.overdueDays != nil }.count
        let openTodos = todos.filter { !$0.isDone }.count
        // 只算已经收到的钱：没收回来的只进「待收」，不算当天进账
        let dayIncome = entries
            .filter { calendar.isDate($0.date, inSameDayAs: selected) && !$0.isExpense && $0.isSettled }
            .reduce(0) { $0 + $1.amount }

        var parts: [String] = []
        if !receivables.isEmpty {
            parts.append("待收 \(receivables.count) 笔 \(Money.text(total))")
        }
        if overdue > 0 {
            parts.append("其中 \(overdue) 笔逾期")
        }
        if openTodos > 0 {
            parts.append("\(openTodos) 件没做完")
        }
        if pendingDeliveries > 0 {
            parts.append("\(pendingDeliveries) 单外卖没送")
        }
        if calendar.isDateInToday(selected) && dayIncome == 0 {
            parts.append("今天还没有进账")
        }
        return parts.isEmpty ? "今天没有待办，也没有欠款。" : parts.joined(separator: "，") + "。"
    }

    /// 每日通知正文：只报笔数，一个金额、一个客户名都不写。
    ///
    /// 这条请求在系统里每天重复，正文在「排它的那一刻」就写死了；
    /// 所以 `MorningBrief.sync` 会在每次回前台、账本笔数变化、改时间或开关时重排一遍，
    /// 数字始终是最近一次打开 App 时的账本。
    /// 待收只报笔数不报钱：这条会留在锁屏上，金额不该躺在那儿。
    static func daily(
        entries: [LedgerEntry],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> String {
        let today = entries.filter { calendar.isDate($0.date, inSameDayAs: now) }.count
        let open = entries.filter { !$0.isExpense && !$0.isSettled }
        let overdue = open.filter { $0.overdueDays != nil }.count

        if today == 0 && open.isEmpty {
            return "今天还没记账，也没有待收的钱。"
        }

        var parts = [today == 0 ? "今天还没记账" : "今天记了 \(today) 笔"]
        if open.isEmpty {
            parts.append("没有待收的钱")
        } else {
            parts.append("还有 \(open.count) 笔没收")
            if overdue > 0 { parts.append("其中 \(overdue) 笔逾期") }
        }
        return parts.joined(separator: "，") + "。点开看明细。"
    }
}

// MARK: - 前台也显示横幅

/// 这一条本来就是静默的（无声、不弹横幅），前台收到时也只进通知中心，不打扰正在记账的人
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.list]
    }
}

// MARK: - 每天一条（纯本地通知）

/// 只挂**一条**每天重复的请求（id 固定为 `morning-brief-daily`）：
/// - 同一个 id 再 add 一次就是覆盖，所以不管 sync 调多少次，系统里永远只有这一条，
///   不会跟今天页的「今日晨报」卡或别的提醒叠成两条推。
/// - 时间由用户在设置里选（默认 8:00）；开关关着时这里只负责清干净。
/// - 静默：无声、不弹横幅，只在通知中心和锁屏上留一条摘要。
enum MorningBrief {
    static let defaultHour = 8
    static let defaultMinute = 0

    static let enabledKey = "morningBriefEnabled"
    static let hourKey = "morningBriefHour"
    static let minuteKey = "morningBriefMinute"
    static let dailyID = "morning-brief-daily"

    private static let prefix = "morning-brief-"

    private static var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    static func setEnabled(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: enabledKey)
        if !on { cancelAll() }
    }

    /// 存的是 0…23 / 0…59 两个整数；没存过就是 8:00，存坏了也能拉回合法区间
    static var hour: Int {
        let stored = UserDefaults.standard.object(forKey: hourKey) as? Int ?? defaultHour
        return min(max(stored, 0), 23)
    }

    static var minute: Int {
        let stored = UserDefaults.standard.object(forKey: minuteKey) as? Int ?? defaultMinute
        return min(max(stored, 0), 59)
    }

    /// 「8:00」这种写法：设置页行尾和说明文字共用
    static var timeText: String { String(format: "%d:%02d", hour, minute) }

    /// 选时间那一行用的 Date（日期部分没意义，只取时分）
    static func timeDate(now: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
    }

    static func setTime(_ date: Date, calendar: Calendar = .current) {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        UserDefaults.standard.set(comps.hour ?? defaultHour, forKey: hourKey)
        UserDefaults.standard.set(comps.minute ?? defaultMinute, forKey: minuteKey)
    }

    /// 已经允许就返回 true；没问过就弹系统询问；明确拒绝过就返回 false
    static func requestPermission() async -> Bool {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        @unknown default:
            return false
        }
    }

    /// 开关关着就清掉；开着就按当前账本重算正文，再（重新）挂上每天那一条。
    /// 启动、回前台、账本笔数变化、改开关/改时间都会调到这里。
    static func sync(entries: [LedgerEntry]) {
        guard isEnabled else {
            cancelAll()
            return
        }
        schedule(body: MorningLine.daily(entries: entries) + WeatherCache.rainSentence)
    }

    /// 一条每天重复的请求；同 id 再 add 一次就是覆盖，不会叠出两条
    private static func schedule(body: String) {
        let content = UNMutableNotificationContent()
        content.title = Soda.name
        content.body = body
        // 静默：不出声，也不弹横幅（只在通知中心和锁屏上等你）
        content.sound = nil
        content.interruptionLevel = .passive

        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)

        let request = UNNotificationRequest(
            identifier: dailyID,
            content: content,
            trigger: trigger
        )
        center.add(request, withCompletionHandler: nil)
    }

    static func cancelAll() {
        center.removePendingNotificationRequests(withIdentifiers: [dailyID])
        center.removeDeliveredNotifications(withIdentifiers: [dailyID])

        // 旧版本按天排过 morning-brief-yyyyMMdd，升级后扫一遍清掉，免得和这条叠着弹。
        // 注意排除 dailyID 本身：它的前缀也是 morning-brief-，否则会把刚挂上的那条误删。
        center.getPendingNotificationRequests { requests in
            let stale = requests.map(\.identifier).filter { $0.hasPrefix(prefix) && $0 != dailyID }
            guard !stale.isEmpty else { return }
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }
    }
}

