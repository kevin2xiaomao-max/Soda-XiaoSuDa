import Foundation
import SwiftData

/// 一位客户（户头）
@Model
final class Customer {
    var name: String
    /// 结算约定，例如「半月结」
    var term: String
    /// 联系电话：客户卡上的「打电话」用它。没记就填空的（轻量迁移：可选属性，旧库不需要预填）
    var phone: String?
    var createdAt: Date
    /// P4-1：客户固定身份（UUID 字符串）。备份 / 恢复按它挂账，不再只靠名字。
    /// 可选属性：旧库轻量迁移后先为空，启动时由 `CustomerMigration` 回填并落盘。
    var uid: String?

    // 删客户不删账：关系只做断开（nullify），名下的账保留下来转成散客
    @Relationship(deleteRule: .nullify, inverse: \LedgerEntry.customer)
    var entries: [LedgerEntry] = []

    init(
        name: String,
        term: String = "",
        phone: String? = nil,
        createdAt: Date = .now,
        uid: String? = nil
    ) {
        self.name = name
        self.term = term
        self.phone = phone
        self.createdAt = createdAt
        self.uid = uid ?? UUID().uuidString
    }

    /// 名下还没收到的钱
    var outstanding: [LedgerEntry] {
        entries.filter { !$0.isExpense && !$0.isSettled }
    }

    var debt: Double {
        outstanding.reduce(0) { $0 + $1.amount }
    }

    /// 最近一次往来
    var lastActivity: Date? {
        entries.map(\.date).max()
    }

    /// 逾期最久的那笔
    var worstOverdueDays: Int? {
        let days = outstanding.compactMap { $0.overdueDays }
        return days.max()
    }

    /// 户头名里常把地址和店名写在一起：
    /// 「奉贤区南桥镇老街四十七号 王家阿婆小卖部」，
    /// 或者「大连市甘井子区华北路 1288 号 老周烟酒糖茶批发部（二店）」。
    /// 规则：从头开始把“像地址的”分词收进地址，遇到店名标记就停；剩下的是名字。
    private var nameParts: (name: String, address: String?) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let tokens = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard tokens.count > 1 else { return (trimmed, nil) }

        var addressTokens: [String] = []
        var index = 0
        while index < tokens.count - 1, looksLikeAddress(tokens[index]) {
            addressTokens.append(tokens[index])
            index += 1
        }
        guard !addressTokens.isEmpty else { return (trimmed, nil) }

        let shop = tokens[index...].joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !shop.isEmpty else { return (trimmed, nil) }

        return (shop, addressTokens.joined(separator: " "))
    }

    /// 一个分词像不像地址的一部分（门牌号、路名、楼层这些）
    /// 只认强标记（区/县/镇/路/街/号/楼/室）：像「市」「道」「元」「园」这种
    /// 单个字在店名里也太常见（味道、田园、老元），当地址标记会把店名拆坏。
    private func looksLikeAddress(_ token: String) -> Bool {
        guard !token.isEmpty else { return false }
        if token.allSatisfy({ $0.isNumber }) { return true }

        // 带这些字的肯定已经是店名了，不能再当地址吞掉
        let shopMarks = ["店", "超市", "小卖部", "批发", "商行", "公司", "厂", "铺", "合作社", "馆", "坊", "庄"]
        if shopMarks.contains(where: { token.contains($0) }) { return false }

        let addressMarks = ["区", "县", "镇", "路", "街", "号", "楼", "室"]
        return addressMarks.contains(where: { token.contains($0) })
    }

    /// 列表第一行：店名（或户头名）
    var nameLine: String { nameParts.name }

    /// 列表第二行的灰色小字：地址；名字里没写地址就返回 nil
    var addressLine: String? { nameParts.address }
}

/// 一条待办（也承担日程：有 dueDate 就是日程）
@Model
final class TodoItem {
    var title: String
    var detail: String
    var isDone: Bool
    var dueDate: Date?
    var createdAt: Date
    /// 提醒时间（本地通知）
    var reminderDate: Date?
    /// 完成时间，用于「撤销」回执
    var completedAt: Date?

    init(
        title: String,
        detail: String = "",
        isDone: Bool = false,
        dueDate: Date? = nil,
        createdAt: Date = .now,
        reminderDate: Date? = nil,
        completedAt: Date? = nil
    ) {
        self.title = title
        self.detail = detail
        self.isDone = isDone
        self.dueDate = dueDate
        self.createdAt = createdAt
        self.reminderDate = reminderDate
        self.completedAt = completedAt
    }

    var overdueDays: Int? {
        guard let dueDate, !isDone else { return nil }
        let days = dueDate.overdueDays
        return days > 0 ? days : nil
    }
}

/// 一条备忘
@Model
final class Memo {
    var title: String
    var content: String
    var isPinned: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        title: String,
        content: String = "",
        isPinned: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date? = nil
    ) {
        self.title = title
        self.content = content
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let firstLine = content
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first
            .map(String.init) ?? ""
        return firstLine.isEmpty ? "无标题备忘" : String(firstLine.prefix(24))
    }

    var snippet: String {
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "只有标题" : text.replacingOccurrences(of: "\n", with: " ")
    }
}

/// 一笔往来（一页账）
@Model
final class LedgerEntry {
    var amount: Double
    var isExpense: Bool
    var category: String
    var note: String
    var date: Date
    /// 钱是否已经收到（支出时为已付）
    var isSettled: Bool = true
    /// 约定收款日
    var dueDate: Date?
    var customer: Customer?
    /// 收款渠道：现金 / 微信 / 支付宝
    var channel: String = "微信"
    /// 支出性质：成本 / 经营（收入留空）
    var nature: String = ""
    /// 是否已经对过账
    var isReconciled: Bool = false
    /// 周期规则生成的那一笔的唯一标识（「规则.月份」）：同一条规则同一个月只会有一笔。
    /// 可选属性，旧库不需要预填；也进备份，恢复后仍然防重复。
    var recurringKey: String?

    init(
        amount: Double,
        isExpense: Bool,
        category: String,
        note: String = "",
        date: Date = .now,
        isSettled: Bool = true,
        dueDate: Date? = nil,
        customer: Customer? = nil,
        channel: String = "微信",
        nature: String = "",
        isReconciled: Bool = false,
        recurringKey: String? = nil
    ) {
        self.amount = amount
        self.isExpense = isExpense
        self.category = category
        self.note = note
        self.date = date
        self.isSettled = isSettled
        self.dueDate = dueDate
        self.customer = customer
        self.channel = channel
        self.nature = nature
        self.isReconciled = isReconciled
        self.recurringKey = recurringKey
    }

    var displayTitle: String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? category : trimmed
    }

    /// 未收且过了约定日，返回逾期天数
    var overdueDays: Int? {
        guard !isExpense, !isSettled, let dueDate else { return nil }
        let days = dueDate.overdueDays
        return days > 0 ? days : nil
    }

    var counterpart: String {
        customer?.name ?? "散客"
    }

    /// 成本类支出才能进「毛利」口径 B
    var isCost: Bool {
        if !isExpense { return false }
        if nature == "成本" { return true }
        if nature == "经营" { return false }
        return Business.costCategories.contains(category)
    }
}

/// 周期记账规则：同一个月只生成一次，避免重复入账
@Model
final class RecurringRule {
    var title: String
    var amount: Double
    var isExpense: Bool
    var category: String
    var dayOfMonth: Int
    /// 上次生成的月份键，例如 2026-12
    var lastRunKey: String
    /// 规则的固定身份（UUID 字符串）：生成账目的唯一标识读它，不靠标题/金额去猜
    var uid: String?
    var createdAt: Date

    init(
        title: String,
        amount: Double,
        isExpense: Bool = true,
        category: String = "房租",
        dayOfMonth: Int = 1,
        lastRunKey: String = "",
        createdAt: Date = .now,
        uid: String? = nil
    ) {
        self.title = title
        self.amount = amount
        self.isExpense = isExpense
        self.category = category
        self.dayOfMonth = dayOfMonth
        self.lastRunKey = lastRunKey
        self.createdAt = createdAt
        self.uid = uid
    }
}

/// 一单外卖配送：送到谁手上、电话、地址，送完记一句反馈
@Model
final class Delivery {
    /// 客人怎么称呼
    var guestName: String
    var phone: String
    var address: String
    /// 点了什么 / 几件
    var items: String
    /// 金额，0 表示没填
    var amount: Double
    var orderedAt: Date
    /// 说好几点送到；没填就只看下单那天
    var expectedAt: Date?
    /// 送达时间，有值就是已送达
    var deliveredAt: Date?
    /// 送完反馈：放门口了 / 客人签收 / 没人在家
    var feedback: String
    var createdAt: Date

    init(
        guestName: String,
        phone: String = "",
        address: String = "",
        items: String = "",
        amount: Double = 0,
        orderedAt: Date = .now,
        expectedAt: Date? = nil,
        deliveredAt: Date? = nil,
        feedback: String = "",
        createdAt: Date = .now
    ) {
        self.guestName = guestName
        self.phone = phone
        self.address = address
        self.items = items
        self.amount = amount
        self.orderedAt = orderedAt
        self.expectedAt = expectedAt
        self.deliveredAt = deliveredAt
        self.feedback = feedback
        self.createdAt = createdAt
    }

    var isDone: Bool { deliveredAt != nil }

    /// 没写称呼也不能空着一行
    var displayName: String {
        let trimmed = guestName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "没写名字" : trimmed
    }

    /// 能拨的号码：只留数字
    var dialNumber: String {
        phone.filter { $0.isNumber }
    }

    /// 迟到多少分钟；5 分钟以内不拿出来说，已送达的不算
    var lateMinutes: Int? {
        guard deliveredAt == nil, let expectedAt else { return nil }
        let minutes = Int(Date.now.timeIntervalSince(expectedAt) / 60)
        return minutes >= 5 ? minutes : nil
    }

    /// 状态行：待送 12:30 / 待送 · 晚了 20 分钟 / 已送达 12:45
    var statusText: String {
        let calendar = Calendar.current

        if let deliveredAt {
            let day = calendar.isDateInToday(deliveredAt) ? "" : deliveredAt.dayTitle + " "
            return "已送达 " + day + deliveredAt.clockText
        }

        if let late = lateMinutes {
            if late >= 60 {
                return "待送 · 晚了 \(late / 60) 小时"
            }
            return "待送 · 晚了 \(late) 分钟"
        }

        if let expectedAt {
            let day = calendar.isDateInToday(expectedAt) ? "" : expectedAt.dayTitle + " "
            return "待送 · 说好 " + day + expectedAt.clockText
        }

        return "待送"
    }

    /// 胶囊上只写状态：已送达、迟到用完整句，没晚的只写「待送」
    /// （说好的时间退成胶囊右边的灰字，不把胶囊撞长）
    var pillText: String {
        if isDone || lateMinutes != nil { return statusText }
        return "待送"
    }

    /// 胶囊语气：完成绿、迟到橙、其余中性。今天页、配送列表、搜索结果共用
    var statusTone: StatusTone {
        if isDone { return .success }
        return lateMinutes == nil ? .neutral : .warning
    }

    /// VoiceOver 读法：把「·」读成停顿，不念符号
    var statusSpoken: String {
        pillText.replacingOccurrences(of: " · ", with: "，")
    }

    /// VoiceOver 一次读完整一单
    var accessibilityLine: String {
        var parts: [String] = [displayName, statusSpoken]
        if !items.isEmpty { parts.append(items) }
        if !address.isEmpty { parts.append("地址 " + address) }
        if !phone.isEmpty { parts.append("电话 " + phone) }
        if amount > 0 { parts.append("金额 " + Privacy.money(amount)) }
        if !feedback.isEmpty { parts.append("反馈 " + feedback) }
        return parts.joined(separator: "，")
    }
}
