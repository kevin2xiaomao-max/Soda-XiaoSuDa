import Foundation
import SwiftUI
import UserNotifications

// MARK: - 本地提醒（只存这台手机）

/// 一条日常助手定的提醒。不进 SwiftData（记账数据模型一个字段都不动），
/// 存在 UserDefaults 里 + 系统本地通知；不联、不上传。v7 起进备份（旧备份缺失时保留现有）。
struct AssistantReminder: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var fireAt: Date
    var createdAt: Date

    var timeText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: fireAt)
    }

    /// 读给人听：12月14日 08:00
    var spokenTime: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH点mm分"
        return formatter.string(from: fireAt)
    }

    var isPast: Bool { fireAt <= .now }
}

enum AssistantReminderStore {
    private static let key = "assistant.reminders.v1"

    /// 存量提醒读坏了：原值还留在 UserDefaults 里，**禁止保存覆盖**，
    /// 免得 add/delete 拿空列表把全部提醒误清掉（P0 数据安全）。
    private static var loadFailed = false

    static func load() -> [AssistantReminder] {
        // 没存过 = 首次使用；存过但解不出来 = 损坏，必须可见且不许覆盖
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        do {
            let list = try JSONDecoder().decode([AssistantReminder].self, from: data)
            return list.sorted { $0.fireAt < $1.fireAt }
        } catch {
            loadFailed = true
            AlertPresenter.present(
                title: "提醒读不出来",
                message: "提醒数据损坏或读取失败：\(error.localizedDescription)\n原数据没有被覆盖；为保护原数据，提醒的保存已暂停。"
            )
            return []
        }
    }

    static func save(_ list: [AssistantReminder]) {
        guard !loadFailed else {
            AlertPresenter.present(
                title: "没能保存",
                message: "提醒原数据已损坏，为保护原数据没有覆盖写入。刚才的改动只在本次打开期间有效。"
            )
            return
        }
        do {
            let data = try JSONEncoder().encode(list)
            UserDefaults.standard.set(data, forKey: key)
        } catch {
            SaveHelper.report(what: "提醒", error: error)
        }
    }

    @discardableResult
    static func add(_ reminder: AssistantReminder) -> [AssistantReminder] {
        var list = load()
        list.removeAll { $0.id == reminder.id }
        list.append(reminder)
        list.sort { $0.fireAt < $1.fireAt }
        save(list)
        return list
    }

    /// 备份恢复整块替换：预编码 → 写入 → 读回核对；成功才解除损坏保护。
    /// 随后核对通知调度：先撤全部 assist- 前缀旧请求，再按新列表排未来提醒，防重复/遗留。
    @discardableResult
    static func replaceForRestore(_ list: [AssistantReminder]) -> Bool {
        let sorted = list.sorted { $0.fireAt < $1.fireAt }
        guard let data = try? JSONEncoder().encode(sorted) else { return false }
        UserDefaults.standard.set(data, forKey: key)
        guard UserDefaults.standard.data(forKey: key) == data else { return false }
        loadFailed = false
        AssistantReminders.rescheduleAll(sorted)
        return true
    }

    @discardableResult
    static func delete(_ id: UUID) -> [AssistantReminder] {
        let list = load().filter { $0.id != id }
        save(list)
        return list
    }
}

enum ReminderSchedule {
    case scheduled
    case failed(String)
}

/// 排本地通知：和待办提醒用同一套权限，但 id 前缀分开（`assist-`），互不打扰。
enum AssistantReminders {
    static let prefix = "assist-"

    static func identifier(_ reminder: AssistantReminder) -> String {
        prefix + reminder.id.uuidString
    }

    static func schedule(_ reminder: AssistantReminder) async -> ReminderSchedule {
        guard reminder.fireAt > .now else {
            return .failed("这个时间已经过了，换个晚一点的。")
        }

        let center = UNUserNotificationCenter.current()
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            let granted = await Reminders.authorize()
            status = granted ? .authorized : .denied
        }
        switch status {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            return .failed("通知没打开（设置 → 通知 → \(Soda.name)），到点不会响。提醒本身已经存下了。")
        }

        let content = UNMutableNotificationContent()
        content.title = Soda.name
        content.body = "有一条提醒到时间了。"
        content.sound = .default

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute], from: reminder.fireAt
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(
            identifier: identifier(reminder), content: content, trigger: trigger
        )

        do {
            try await center.add(request)
            return .scheduled
        } catch {
            return .failed("通知排不上：\(error.localizedDescription)")
        }
    }

    /// 恢复后核对：撤掉全部旧 assist- 请求，再排新列表里还没到的。
    /// 同 id 的 add 本身是覆盖，先撤旧的保证已删提醒不遗留。
    static func rescheduleAll(_ list: [AssistantReminder]) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let stale = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
            if !stale.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: stale)
            }
            let upcoming = list.filter { $0.fireAt > .now }
            guard !upcoming.isEmpty else { return }
            Task {
                // 恢复不是弹权限询问的时机（与待办重排同一口径）：已允许才排
                let status = await center.notificationSettings().authorizationStatus
                guard status == .authorized || status == .provisional || status == .ephemeral else { return }
                for reminder in upcoming {
                    _ = await schedule(reminder)
                }
            }
        }
    }

    static func cancel(_ reminder: AssistantReminder) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [identifier(reminder)])
    }
}

// MARK: - 一句话 → 提醒

enum ReminderOutcome {
    case parsed(ReminderParser.Parsed)
    case failed(String)
}

/// 只认日期时间，不碰账本：
/// 「明早 8 点提醒进货」「后天下午三点提醒交房租」「半小时后提醒关火」「周五 9:30 提醒对账」。
enum ReminderParser {
    struct Parsed: Equatable {
        var title: String
        var fireAt: Date
        var timeText: String
    }

    /// 词 → 偏移天数。长的放前面（大后天 要在 后天 之前认）
    private static let dayWords: [(String, Int)] = [
        ("大后天", 3), ("后天", 2),
        ("明早", 1), ("明晚", 1), ("明天", 1), ("明日", 1),
        ("今早", 0), ("今晚", 0), ("今天", 0), ("今日", 0)
    ]

    private static let periodWords = ["凌晨", "早上", "上午", "中午", "下午", "傍晚", "晚上", "夜里", "夜晚"]

    static func parse(
        _ raw: String,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> ReminderOutcome {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failed("先说一句要提醒什么：明早 8 点提醒进货。")
        }

        let source = normalizeHours(trimmed)
        var rest = normalizeRelative(source)

        // 1. 相对时间：N 分钟 / N 小时 之后
        if let hit = captures("(\\d{1,3})\\s*个?\\s*(分钟|分|小时|钟头)\\s*(?:之?后)", in: rest).first,
           let count = Int(hit[1]) {
            let unit = hit[2]
            let seconds = (unit.contains("小时") || unit.contains("钟头")) ? count * 3600 : count * 60
            rest = rest.replacingOccurrences(of: hit[0], with: " ")
            let fire = now.addingTimeInterval(TimeInterval(seconds))
            return .parsed(Parsed(title: title(from: rest), fireAt: fire, timeText: timeText(fire)))
        }

        // 2. 哪一天
        var dayOffset: Int?
        for (word, offset) in dayWords where rest.contains(word) {
            dayOffset = offset
            rest = rest.replacingOccurrences(of: word, with: " ")
            break
        }

        var weekday: Int?
        var nextWeek = false
        if let hit = captures("([下本]?)(周|星期|礼拜)([一二三四五六日天])", in: rest).first,
           let index = weekdayIndex(String(hit[3].prefix(1))) {
            weekday = index
            nextWeek = hit[1] == "下"
            rest = rest.replacingOccurrences(of: hit[0], with: " ")
        }

        // 3. 几点
        var hour: Int?
        var minute = 0

        if let hit = captures("(\\d{1,2})\\s*[:：]\\s*(\\d{2})", in: rest).first,
           let value = Int(hit[1]), let mins = Int(hit[2]) {
            hour = value
            minute = mins
            rest = rest.replacingOccurrences(of: hit[0], with: " ")
        } else if let hit = captures("(\\d{1,2})\\s*[点時时]\\s*(半|(\\d{1,2})\\s*分?)?", in: rest).first,
                  let value = Int(hit[1]) {
            hour = value
            if hit[2].contains("半") {
                minute = 30
            } else if let mins = Int(hit[3]) {
                minute = mins
            }
            rest = rest.replacingOccurrences(of: hit[0], with: " ")
        }

        // 4. 上午/下午这些词只用来校正钟点，顺便从标题里去掉
        let hasMorning = source.contains("早") || source.contains("上午")
        let hasNoon = source.contains("中午")
        let hasAfternoon = source.contains("下午") || source.contains("傍晚")
        let hasEvening = source.contains("晚") || source.contains("夜里") || source.contains("夜晚")

        for word in periodWords { rest = rest.replacingOccurrences(of: word, with: " ") }
        rest = rest.replacingOccurrences(of: "早", with: " ")
        rest = rest.replacingOccurrences(of: "晚", with: " ")

        if let value = hour {
            if (hasAfternoon || hasEvening) && value < 12 {
                hour = value + 12
            } else if hasNoon && value < 11 {
                hour = value + 12
            } else if hasMorning && value == 12 {
                hour = 0
            }
        } else if hasEvening {
            hour = 20
        } else if hasNoon {
            hour = 12
        } else if hasAfternoon {
            hour = 15
        } else if hasMorning {
            hour = 8
        } else if dayOffset != nil || weekday != nil {
            hour = 9
        } else {
            return .failed("没看出要几点提醒。说成「明早 8 点提醒进货」这样。")
        }

        guard let finalHour = hour, (0...23).contains(finalHour), (0...59).contains(minute) else {
            return .failed("钟点读不懂，说成「8 点」「下午 3 点」「8:30」这样。")
        }

        // 5. 拼日期
        let today = calendar.startOfDay(for: now)
        var base = today

        if let weekday {
            let current = calendar.component(.weekday, from: today)
            let delta = (weekday - current + 7) % 7
            base = calendar.date(byAdding: .day, value: delta, to: today) ?? today
            if nextWeek { base = calendar.date(byAdding: .day, value: 7, to: base) ?? base }
        } else if let dayOffset {
            base = calendar.date(byAdding: .day, value: dayOffset, to: today) ?? today
        }

        guard var fire = calendar.date(
            bySettingHour: finalHour, minute: minute, second: 0, of: base
        ) else {
            return .failed("这个日子算不出来，换个说法。")
        }

        if fire <= now {
            if weekday != nil {
                fire = calendar.date(byAdding: .day, value: 7, to: fire) ?? fire
            } else {
                return .failed("今天 \(pad(finalHour)):\(pad(minute)) 已经过了，说个晚一点的。")
            }
        }

        return .parsed(Parsed(title: title(from: rest), fireAt: fire, timeText: timeText(fire)))
    }

    // MARK: 小件

    private static func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 EEEE HH:mm"
        return formatter.string(from: date)
    }

    private static func pad(_ value: Int) -> String {
        String(format: "%02d", value)
    }

    private static func weekdayIndex(_ text: String) -> Int? {
        switch text {
        case "日", "天": return 1
        case "一": return 2
        case "二": return 3
        case "三": return 4
        case "四": return 5
        case "五": return 6
        case "六": return 7
        default: return nil
        }
    }

    /// 标题：把时间和「提醒」这类词都摘掉，剩下的就是这件事
    private static func title(from rest: String) -> String {
        var text = rest
        let fillers = [
            "提醒我一下", "提醒一下", "提醒我", "提醒", "记得", "帮我记着",
            "帮我记住", "帮我", "记着", "别忘了", "别忘", "忘了", "到时候",
            "的时候", "时候", "一下"
        ]
        for filler in fillers {
            text = text.replacingOccurrences(of: filler, with: " ")
        }
        for mark in ["，", "。", "、", "；", "！", "？", "!", "?", "：", ":", "的"] {
            text = text.replacingOccurrences(of: mark, with: " ")
        }
        let parts = text.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" })
        let joined = String(parts.joined())
        return joined.isEmpty ? "到点了" : String(joined.prefix(28))
    }

    /// 中文小数目（一 ~ 九十九）用的字；「两」也算 2
    private static let digits: [Character: Int] = [
        "一": 1, "二": 2, "两": 2, "三": 3, "四": 4,
        "五": 5, "六": 6, "七": 7, "八": 8, "九": 9
    ]

    /// 「半小时 / 两小时 / 一刻钟 / 一个半小时」→「30分钟 / 2小时 / 15分钟 / 90分钟」
    ///
    /// 相对时间那一步的正则只认阿拉伯数字，中文说法得先换掉；
    /// 否则「半小时后提醒关火」会一路掉到「没看出要几点提醒」。
    private static func normalizeRelative(_ text: String) -> String {
        var out = text
        // 长的先换：「半个小时」不能被「半小时」抢先
        out = out.replacingOccurrences(of: "一刻钟", with: "15分钟")
        out = out.replacingOccurrences(of: "半个钟头", with: "30分钟")
        out = out.replacingOccurrences(of: "半个小时", with: "30分钟")
        out = out.replacingOccurrences(of: "半小时", with: "30分钟")

        // 「一个半小时 / 两小时半 / 1个半钟头」→ 若干分钟
        out = replacing("([一二两三四五六七八九十\\d]{1,3})\\s*个?半\\s*(?:小时|钟头)", in: out) { groups in
            guard let count = number(groups[1]) else { return groups[0] }
            return "\(count * 60 + 30)分钟"
        }

        // 「两小时 / 三十分钟 / 二个钟头」→ 数字 + 单位
        out = replacing("([一二两三四五六七八九十]{1,3})\\s*个?\\s*(分钟|分|小时|钟头)", in: out) { groups in
            guard let count = number(groups[1]) else { return groups[0] }
            return "\(count)\(groups[2])"
        }
        return out
    }

    /// 「八点」→「8点」：中文数字的钟点也认
    private static func normalizeHours(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: "([一二两三四五六七八九十]{1,3})\\s*点"
        ) else { return text }

        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }

        var result = ""
        var cursor = 0
        for match in matches {
            result += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let word = ns.substring(with: match.range(at: 1))
            if let value = hourValue(word, digits: digits) {
                result += "\(value)点"
            } else {
                result += ns.substring(with: match.range)
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length { result += ns.substring(from: cursor) }
        return result
    }

    /// 中文数目 → 整数：纯数字原样，一 ~ 九十九按「十」拆两段
    private static func number(_ word: String) -> Int? {
        let trimmed = word.trimmingCharacters(in: .whitespaces)
        if let value = Int(trimmed) { return value }
        guard !trimmed.isEmpty else { return nil }
        return hourValue(trimmed, digits: digits)
    }

    /// 按正则挨个换掉：每处匹配交给调用方拼回一段文字
    private static func replacing(
        _ pattern: String,
        in text: String,
        _ transform: ([String]) -> String
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }

        var result = ""
        var cursor = 0
        for match in matches {
            result += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let groups = (0..<match.numberOfRanges).map { index -> String in
                let range = match.range(at: index)
                return range.location == NSNotFound ? "" : ns.substring(with: range)
            }
            result += transform(groups)
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length { result += ns.substring(from: cursor) }
        return result
    }

    private static func hourValue(_ word: String, digits: [Character: Int]) -> Int? {
        if word.contains("十") {
            let parts = word.split(separator: "十", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count <= 2 else { return nil }
            let head = parts[0].first.flatMap { digits[$0] } ?? 1
            let tail = parts.count > 1 ? (parts[1].first.flatMap { digits[$0] } ?? 0) : 0
            return head * 10 + tail
        }
        guard word.count == 1, let first = word.first, let value = digits[first] else { return nil }
        return value
    }

    /// 每个正则的全部捕获组（[0] 是整段匹配）
    private static func captures(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        let results = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        return results.map { result in
            (0..<result.numberOfRanges).map { index in
                let range = result.range(at: index)
                return range.location == NSNotFound ? "" : ns.substring(with: range)
            }
        }
    }
}

// MARK: - 天气：直接读现有天气工具的数据

enum WeatherAnswer {
    case text(String)
    case failed(String)
}

/// 问天气不走搜索、也不问 AI：读天气工具那张缓存，缓存过期就按上次的城市/坐标再抓一次。
/// 和在「小工具 → 天气」里看到的是同一份数据、同一个口径。
enum WeatherQuick {
    static let hereName = "当前位置"

    static func answer() async -> WeatherAnswer {
        if let cached = WeatherCache.snapshot,
           Date.now.timeIntervalSince(cached.updatedAt) < 15 * 60 {
            return .text(text(cached, stale: false))
        }

        if let name = WeatherCache.cityName, name != hereName, let known = WeatherCity.named(name) {
            return await fetch(latitude: known.latitude, longitude: known.longitude, city: known.name)
        }

        if let coordinate = WeatherCache.locatedCoordinate {
            return await fetch(
                latitude: coordinate.latitude,
                longitude: coordinate.longitude,
                city: hereName
            )
        }

        if let cached = WeatherCache.snapshot {
            return .text(text(cached, stale: true))
        }

        return .failed("还没选过城市：到「小工具 → 天气」里点「手动选城市」，之后这里就能直接报天气。")
    }

    private static func fetch(latitude: Double, longitude: Double, city: String) async -> WeatherAnswer {
        do {
            let snapshot = try await WeatherService.fetch(
                latitude: latitude, longitude: longitude, city: city
            )
            WeatherCache.save(snapshot)
            return .text(text(snapshot, stale: false))
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            if let cached = WeatherCache.snapshot {
                return .text(text(cached, stale: true) + "\n（这次没连上：\(message)）")
            }
            return .failed(message)
        }
    }

    static func text(_ snapshot: WeatherSnapshot, stale: Bool) -> String {
        var lines: [String] = []
        lines.append("\(snapshot.city)：\(WeatherCode.text(snapshot.code))，\(Int(snapshot.temp.rounded()))°")

        if let today = snapshot.today {
            var line = "今天 \(Int(today.low.rounded()))° ~ \(Int(today.high.rounded()))°"
            if let chance = today.rainChance { line += "，降水 \(chance)%" }
            lines.append(line)
        }

        for day in snapshot.days.dropFirst().prefix(2) {
            var line = "\(day.dayName) \(WeatherCode.text(day.code)) \(Int(day.low.rounded()))° ~ \(Int(day.high.rounded()))°"
            if (day.rainChance ?? 0) >= 40 { line += "，记得带伞" }
            lines.append(line)
        }

        if stale { lines.append("（这是上次抓的，可能有点旧）") }
        return lines.joined(separator: "\n")
    }
}

// MARK: - 日常助手

/// AI 页那四件事：查一下 / 今天天气 / 翻译改文 / 提醒我。
/// 一个对象同时管输入、流式结果、来源和提醒列表，界面只读它。
@Observable
final class AssistantModel {

    enum Mode: String, CaseIterable, Identifiable {
        case search
        case weather
        case translate
        case remind

        var id: String { rawValue }

        /// 顶部那排「常用说法」里的短标签：四个要一屏排得下（连图标一起算过宽度）
        var chip: String {
            switch self {
            case .search: "查一下"
            case .weather: "天气"
            case .translate: "翻译"
            case .remind: "提醒"
            }
        }

        /// 中文标签（和输入卡上的说法一致）
        var title: String {
            switch self {
            case .search: "查一下"
            case .weather: "今天天气"
            case .translate: "翻译改文"
            case .remind: "提醒我"
            }
        }

        var icon: String {
            switch self {
            case .search: "sparkle.magnifyingglass"
            case .weather: "cloud.sun"
            case .translate: "character.book.closed"
            case .remind: "bell.badge"
            }
        }

        var placeholder: String {
            switch self {
            case .search: "要查什么？例如：今年春节是几月几号"
            case .weather: "不用打字：点「查天气」就行"
            case .translate: "把要翻译 / 润色 / 缩写的文字粘进来"
            case .remind: "说的是时间 + 事，例如：明早 8 点提醒进货"
            }
        }

        var actionTitle: String {
            switch self {
            case .search: "搜一下"
            case .weather: "查天气"
            case .translate: "改这段"
            case .remind: "看看定的什么时候"
            }
        }

        var hint: String {
            switch self {
            case .search:
                "先联网搜，再让 AI 只照着搜到的说，回答下面附来源链接。搜不到就说搜不到，不自己编。搜索词里会先抹掉电话和地址。"
            case .weather:
                "走「小工具 → 天气」同一份数据（open-meteo），只发城市坐标；缓存旧了会顺手刷新。"
            case .translate:
                "只把这一段文字发给设置里配的 AI，账本内容一概不上传。译完一键复制。"
            case .remind:
                "只认时间和事情，生成的是这台手机上的本地通知（不经服务器），随时可以删。"
            }
        }
    }

    enum Rewrite: String, CaseIterable, Identifiable {
        case translate
        case polish
        case shorten

        var id: String { rawValue }

        var title: String {
            switch self {
            case .translate: "翻译"
            case .polish: "润色"
            case .shorten: "缩写"
            }
        }
    }

    // 输入
    var mode: Mode?
    var text: String = ""
    var rewrite: Rewrite = .translate

    // 结果
    var answer: String = ""
    var status: String = ""
    var failure: String?
    var note: String?
    var sources: [WebHit] = []
    var running = false
    var copied = false

    // 提醒
    var preview: ReminderParser.Parsed?
    var reminders: [AssistantReminder] = AssistantReminderStore.load()
    var reminderNote: String?

    @ObservationIgnored private var task: Task<Void, Never>?

    // MARK: 入口

    func select(_ mode: Mode) {
        guard self.mode != mode else { return }
        self.mode = mode
        answer = ""
        status = ""
        failure = nil
        note = nil
        sources = []
        copied = false
        preview = nil
        reminderNote = nil
        VoiceReader.shared.stop()
    }

    /// 没选入口时自己认：问天气 / 要提醒 / 要翻译 / 其余都算「查一下」
    func resolvedMode(for input: String) -> Mode {
        if let mode { return mode }
        let trimmed = input
        if trimmed.contains("天气") || trimmed.contains("下雨") || trimmed.contains("气温") || trimmed.contains("几度") {
            return .weather
        }
        if trimmed.contains("翻译") || trimmed.contains("译成") || trimmed.contains("润色")
            || trimmed.contains("缩写") || trimmed.contains("改写") {
            return .translate
        }
        if trimmed.contains("提醒") || trimmed.contains("记得") || trimmed.contains("叫我") {
            return .remind
        }
        return .search
    }

    var canRun: Bool {
        if running { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // 天气不用打字（也可以顺口问一句「今天天气」）
        if mode == .weather || resolvedMode(for: trimmed) == .weather { return true }
        return !trimmed.isEmpty
    }

    func run() {
        guard !running else { return }
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = resolvedMode(for: input)
        guard resolved == .weather || !input.isEmpty else { return }

        answer = ""
        status = ""
        failure = nil
        note = nil
        sources = []
        copied = false
        preview = nil
        reminderNote = nil
        running = true

        task = Task { @MainActor in
            await perform(resolved, input: input)
            running = false
            status = ""
            task = nil
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        running = false
        status = ""
        if answer.isEmpty {
            note = "已取消，这次没有结果。"
        } else {
            note = "已取消，上面是停下前写到的部分。"
        }
        Haptics.tap()
    }

    @MainActor
    private func perform(_ mode: Mode, input: String) async {
        switch mode {
        case .search:
            await runSearch(input: input, news: isNewsQuestion(input))
        case .weather:
            await runWeather()
        case .translate:
            await runRewrite(input: input)
        case .remind:
            runReminder(input: input)
        }
    }

    private func isNewsQuestion(_ input: String) -> Bool {
        ["新闻", "热点", "今天发生", "最近发生", "头条", "时政", "大事"].contains { input.contains($0) }
    }

    // MARK: 联网搜索

    @MainActor
    private func runSearch(input: String, news: Bool) async {
        let scrubbed = SearchPrivacy.scrub(input)
        // 说「今天新闻」却一个词都没打：直接按当日热点搜
        let query = scrubbed.isEmpty && news ? "今日新闻热点" : scrubbed
        guard !query.isEmpty else {
            failure = "这句里只有电话和地址，抹掉之后没剩下能搜的内容。"
            Haptics.warning()
            return
        }

        status = "正在搜索…"
        defer { status = "" }

        do {
            let hits = news ? try await WebSearch.news(query) : try await WebSearch.search(query)
            guard !Task.isCancelled else { return }
            sources = hits
            status = "搜到 \(hits.count) 条，正在整理…"

            let config = AISettingsSnapshot.load()
            if let missing = config.missing {
                answer = ""
                note = "没配 AI（\(missing)）。下面是刚搜到的 \(hits.count) 条原始结果，点开自己看。"
                return
            }

            try await stream(
                system: searchSystem(news: news),
                user: searchPrompt(query: query, hits: hits),
                config: config
            )
            guard !Task.isCancelled else { return }
            note = "回答只依据下面这 \(hits.count) 条搜索结果；搜不到的不会编。"
            Haptics.success()
        } catch {
            if Task.isCancelled {
                note = "已取消，这次不生成结果。"
                return
            }
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            failure = message
            answer = ""
            sources = []
            Haptics.warning()
        }
    }

    // MARK: 天气

    @MainActor
    private func runWeather() async {
        status = "正在查天气…"
        defer { status = "" }

        switch await WeatherQuick.answer() {
        case .text(let text):
            answer = text
            note = "来自 open-meteo（和「小工具 → 天气」同一份数据），只发了城市坐标。"
            Haptics.success()
        case .failed(let message):
            failure = message
            Haptics.warning()
        }
    }

    // MARK: 翻译 / 润色 / 缩写

    @MainActor
    private func runRewrite(input: String) async {
        let config = AISettingsSnapshot.load()
        if let missing = config.missing {
            failure = "\(missing)。翻译和润色都要用 AI，去设置页填好再来。"
            Haptics.warning()
            return
        }

        do {
            try await stream(system: rewriteSystem, user: input, config: config)
            note = "AI · \(config.model)。只有这段文字发出去了，账本内容没动。"
            Haptics.success()
        } catch {
            if Task.isCancelled {
                note = "已取消，上面是停下前写到的部分。"
                return
            }
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            failure = message
            Haptics.warning()
        }
    }

    // MARK: 提醒（这一条不联网）

    private func runReminder(input: String) {
        switch ReminderParser.parse(input) {
        case .parsed(let parsed):
            preview = parsed
            note = "时间是从这句话里认的。确认之后才排通知；改主意可以重说一句。"
            Haptics.tap()
        case .failed(let reason):
            preview = nil
            failure = reason
            Haptics.warning()
        }
    }

    @MainActor
    func commitReminder() async {
        guard let preview else { return }
        let reminder = AssistantReminder(
            id: UUID(), title: preview.title, fireAt: preview.fireAt, createdAt: .now
        )
        reminders = AssistantReminderStore.add(reminder)

        switch await AssistantReminders.schedule(reminder) {
        case .scheduled:
            reminderNote = "定好了：\(preview.timeText) 提醒「\(preview.title)」。通知只在这台手机上排。"
            Haptics.success()
        case .failed(let message):
            reminderNote = message
            Haptics.warning()
        }
        self.preview = nil
    }

    func deleteReminder(_ reminder: AssistantReminder) {
        AssistantReminders.cancel(reminder)
        reminders = AssistantReminderStore.delete(reminder.id)
        reminderNote = "删掉了「\(reminder.title)」，到点也不会响。"
        Haptics.tap()
    }

    // MARK: 复制

    func copyAnswer() {
        guard !Privacy.isHidden else { return }
        guard !answer.isEmpty else { return }
        UIPasteboard.general.string = answer
        copied = true
        Haptics.success()
    }

    func pasteFromClipboard() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else {
            failure = "剪贴板里没有文字。"
            return
        }
        self.text = text
        failure = nil
        Haptics.tap()
    }

    // MARK: 流式请求

    @MainActor
    func stream(system: String, user: String, config: AISettingsSnapshot) async throws {
        guard let key = config.key, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIFailure("没填 API Key")
        }
        guard let url = AIConnection.endpoint(base: config.base, path: "chat/completions") else {
            throw AIFailure("接口地址不像一个网址，去设置页核一下。")
        }

        guard let outbound = await PrivateTransport.prepare(user, to: url, purpose: "AI 助手", credential: key) else {
            throw AIFailure(SodaCopy.localOnly)
        }
        let body: [String: Any] = [
            "model": config.model,
            "temperature": 0.2,
            "stream": true,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": outbound]
            ]
        ]

        var request = URLRequest(url: url, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await PrivateTransport.session.bytes(for: request)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw AIFailure(AIChat.urlMessage(error))
        }

        guard let http = response as? HTTPURLResponse else {
            throw AIFailure("对方返回的不是 HTTP 响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AIFailure(statusText(http.statusCode))
        }

        // 花了一次 token：顺手让余额那行数字跟着变
        AIUsage.note()

        answer = ""
        do {
            for try await line in bytes.lines {
                if Task.isCancelled { throw CancellationError() }
                guard line.hasPrefix("data:") else { continue }
                let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if payload == "[DONE]" { break }
                guard let data = payload.data(using: .utf8),
                      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let choices = root["choices"] as? [[String: Any]],
                      let delta = choices.first?["delta"] as? [String: Any],
                      let piece = delta["content"] as? String,
                      !piece.isEmpty else { continue }
                answer += piece
            }
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw AIFailure(AIChat.urlMessage(error))
        }

        if answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw AIFailure("AI 回了空内容")
        }
    }

    private func statusText(_ status: Int) -> String {
        switch status {
        case 400: return "HTTP 400：模型名或请求格式不对"
        case 401, 403: return "HTTP \(status)：Key 没被认，去设置页核一下"
        case 402: return "HTTP 402：这个 Key 余额不够了"
        case 404: return "HTTP 404：接口地址上没有这个接口，多半漏了 /v1"
        case 429: return "HTTP 429：被限流了，等一会儿再点"
        case 500..<600: return "HTTP \(status)：对方服务端出问题"
        default: return "HTTP \(status)：请求被拒"
        }
    }

    // MARK: 提示词

    private func searchSystem(news: Bool) -> String {
        let stance = """
        你只根据用户给你的搜索结果摘录说话：
        1. 摘录里没有的事一个字都不要加，不要补背景知识，不要替它算，不要猜日期或地点。
        2. 摘录之间打架时，直接说「搜到的说法不一致」。
        3. 摘录没回答到这个问题，就说「搜到的资料里没有这个」，不要自己给一个答案。
        4. 中文口语，最多 4 句、总长不超过 160 字，不要列 Markdown、不要写链接（链接另外摆在下面）。
        5. 每条结论后面用 [编号] 标出处，编号就是摘录前面的序号。
        """
        if news {
            return """
            你是「\(Soda.name)」的伙计，帮小店老板说一句今天的热点。
            \(stance)
            开头先用一句话说今天最要紧的那件事，再挑 2～3 件各说一句。
            """
        }
        return """
        你是「\(Soda.name)」的伙计，帮小店老板查点事。
        \(stance)
        先直接给结论，再说一句依据。
        """
    }

    private func searchPrompt(query: String, hits: [WebHit]) -> String {
        var lines = ["搜索词：" + query, "刚搜到的网页摘录："]
        for (index, hit) in hits.enumerated() {
            lines.append("[\(index + 1)] \(hit.title)（\(hit.host)）\n摘要：\(hit.snippet)")
        }
        lines.append("问题：" + query)
        return lines.joined(separator: "\n")
    }

    private var rewriteSystem: String {
        switch rewrite {
        case .translate:
            return """
            你是翻译。用户给你一段文字：中文就译成英文，英文就译成中文，别的语言译成中文。
            只输出译文，不要解释、不要加引号、不要写「译文：」。
            人名、金额、日期、地址原样保留；看不懂的词按字面译，不要自己延伸。
            """
        case .polish:
            return """
            你是帮小店老板改文字的助手。把用户给的这段文字改得更通顺、更客气，长度和原来差不多。
            事实、金额、日期、名字一律不许改，不许加新内容，不许删掉原本要求的事。
            只输出改好的文字，不要解释、不要代码块。
            """
        case .shorten:
            return """
            你是帮小店老板缩写文字的助手。把用户给的这段文字压到原来的三分之一左右：
            只留事实、金额、时间、要做的事，删掉客套和重复。
            不许改变意思，不许加新内容。只输出缩写后的文字，不要解释。
            """
        }
    }
}
