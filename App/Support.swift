import SwiftUI

/// 全 App 只认中文：日期和金额不跟系统语言变。
/// 以前 `.formatted(.dateTime…)` 跟着系统走，英文系统下正文里会冒出「Mar 12 Wed」，
/// NumberFormatter 没钉 locale 时金额还可能变成「¥1.234,56」。
enum AppLocale {
    static let zh = Locale(identifier: "zh_CN")
}

enum Money {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.groupingSeparator = ","
        f.groupingSize = 3
        f.locale = AppLocale.zh
        return f
    }()

    static func text(_ value: Double) -> String {
        let body = formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
        return "¥" + body
    }

    /// 不带符号的差额文本
    static func delta(_ value: Double) -> String {
        text(abs(value))
    }
}

enum Categories {
    static let expense = ["进货", "房租", "水电", "运费", "人工", "餐饮", "交通", "购物", "其他"]
    static let income = ["货款", "工资", "奖金", "红包", "其他"]

    static func list(isExpense: Bool) -> [String] {
        isExpense ? expense : income
    }

    static func name(isExpense: Bool) -> String {
        isExpense ? "支出" : "收款"
    }
}

extension Date {
    /// 今天 / 昨天 / 明天 / 3月12日 周三
    var dayTitle: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(self) { return "今天" }
        if calendar.isDateInYesterday(self) { return "昨天" }
        if calendar.isDateInTomorrow(self) { return "明天" }
        return shortDay + " " + weekdayShort
    }

    /// 3月12日（固定中文，不跟系统语言）
    var shortDay: String {
        formatted(.dateTime.month().day().locale(AppLocale.zh))
    }

    /// 周三
    var weekdayShort: String {
        formatted(.dateTime.weekday(.abbreviated).locale(AppLocale.zh))
    }

    /// 3月14日 · 周四
    var fullDayText: String {
        shortDay + " · " + weekdayShort
    }

    /// 20:49（固定 24 小时制，不跟系统语言变成「晚上8:49」）
    ///
    /// 之前用 hour(.defaultDigits(amPM: .omitted))：晚上 20:49 会显示成「8:49」，
    /// 到了「说好几点送到」这种地方会直接误导人；改成时间格式又会带上「晚上」。
    /// 全 App 统一用 24 小时，一眼就能对上钟。
    var clockText: String {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: self)
        return String(format: "%02d:%02d", comps.hour ?? 0, comps.minute ?? 0)
    }

    /// 只有具体时刻才带上时间，全天任务不显示 0:00
    var timeSuffix: String {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: self)
        if (comps.hour ?? 0) == 0 && (comps.minute ?? 0) == 0 { return "" }
        return " " + clockText
    }

    /// 相对今天的天数差（正数表示已经过去多少天）
    var overdueDays: Int {
        let calendar = Calendar.current
        let from = calendar.startOfDay(for: self)
        let to = calendar.startOfDay(for: .now)
        return calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }

    /// 20260312：导出文件名用，不跟系统语言
    var fileStamp: String {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: self)
        return String(format: "%04d%02d%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    /// 两位数的日，用于页码
    var pageDay: String {
        String(format: "%02d", Calendar.current.component(.day, from: self))
    }
}

extension Double {
    /// 两位小数的金额文本，用于输入框回填
    var plainAmount: String {
        let rounded = (self * 100).rounded() / 100
        if rounded == rounded.rounded() {
            return String(format: "%.0f", rounded)
        }
        return String(format: "%.2f", rounded)
    }
}

/// 把「王家阿婆送货一千二，还没收钱」这类口语拆成金额、类型、分类和收款状态
enum VoiceEntryParser {
    struct Parsed {
        let amount: Double
        let isExpense: Bool
        let category: String
        let note: String
        let isSettled: Bool
        /// 「先付 86，剩下的欠着」里已经到手的那 86。
        let paid: Double?
    }

    private static let expenseRules: [(String, String)] = [
        ("进货", "进货"), ("拿货", "进货"), ("批发", "进货"), ("补货", "进货"),
        ("房租", "房租"), ("租金", "房租"),
        ("水费", "水电"), ("电费", "水电"), ("燃气", "水电"), ("物业", "水电"),
        ("运费", "运费"), ("快递", "运费"), ("油钱", "运费"),
        ("工资", "人工"), ("工钱", "人工"), ("人工", "人工"),
        ("早餐", "餐饮"), ("午餐", "餐饮"), ("晚餐", "餐饮"),
        ("外卖", "餐饮"), ("咖啡", "餐饮"), ("奶茶", "餐饮"), ("吃饭", "餐饮"),
        ("打车", "交通"), ("地铁", "交通"), ("加油", "交通"), ("停车", "交通"),
        ("买", "购物"), ("衣服", "购物"), ("购物", "购物")
    ]

    private static let incomeRules: [(String, String)] = [
        ("货款", "货款"), ("送货", "货款"), ("结账", "货款"), ("收钱", "货款"),
        ("工资", "工资"), ("薪水", "工资"),
        ("奖金", "奖金"), ("年终奖", "奖金"),
        ("红包", "红包")
    ]

    /// 支出动词：出现就按支出算，并且压过「工资、货款」这类收入词
    ///（「付了工资 3000」是发工资，不是收工资）
    private static let spendWords = [
        "交", "付", "花了", "花", "进货", "买", "支出", "还了", "还款", "打款"
    ]

    static func parse(_ text: String) -> Parsed? {
        let allHits = amountHits(in: text)
        let payment = paymentSlot(in: text, hits: allHits)

        if payment != nil && allHits.count == 1 { return nil }

        // 「先付 86」那笔已经到手的钱不算进总额：剩下的 96 才是这一笔的账
        var moneyHits = allHits
        if let payment, allHits.count > 1 { moneyHits.remove(at: payment.index) }
        guard let amount = firstAmount(in: moneyHits), amount > 0 else { return nil }

        // 「先付」里的「付」是客户掏的钱，不是本店在花钱：判支出前先把这个词去掉。
        // 不去掉的话「张三拿货 96 元，先付 86，剩下的欠着」会被当成一笔支出，
        // 而且支出强制已收，欠款直接记成收齐了。
        let spendText = (payment == nil ? text : removingPayMarks(from: text))
            .replacingOccurrences(of: "支付宝", with: "")
        let isExpense = spendWords.contains { spendText.contains($0) }
        let incomeHit = incomeRules.first { text.contains($0.0) }?.1

        let category: String
        if isExpense {
            category = expenseRules.first { text.contains($0.0) }?.1 ?? "其他"
        } else {
            category = incomeHit ?? "货款"
        }

        // 「还没收钱」「先欠着」这类话必须原样保留：语音和助手都不许默认已收
        let unpaidWords = [
            "还没收", "没收钱", "没收款", "未收", "先欠", "赊", "记账上", "过几天给",
            "还没给", "没给钱", "还没结", "没结账", "欠着"
        ]
        let isSettled = !unpaidWords.contains { text.contains($0) }

        return Parsed(
            amount: amount,
            isExpense: isExpense,
            category: category,
            note: text.trimmingCharacters(in: .whitespacesAndNewlines),
            isSettled: isExpense ? true : isSettled,
            paid: payment?.value
        )
    }

    // MARK: 金额

    /// 一句话里的金额：
    /// - 有紧跟「元 / 块」的数就取那一个（「送 2 箱水 96 元」里 96 才是钱）；
    /// - 没有就取最后出现的那个（「送货一千二」取 1200）。
    static func firstAmount(in text: String) -> Double? {
        firstAmount(in: amountHits(in: text))
    }

    private static func firstAmount(in hits: [AmountHit]) -> Double? {
        if let marked = hits.last(where: { $0.marked }) { return marked.value }
        return hits.last?.value
    }

    struct AmountHit {
        let value: Double
        /// 后面紧跟「元 / 块」——数量里的数字不会带这个
        let marked: Bool
        /// 它就在原文里的哪几个字（判断是不是跟在「先付」后面要用）
        let range: Range<Int>
    }

    private static let moneyMarks: Set<Character> = ["元", "块", "圆"]

    private static func amountHits(in text: String) -> [AmountHit] {
        // 屏蔽日历和时钟数字，保留字符下标供部分付款匹配使用。
        var characters = Array(text)
        let pattern = #"(?<!\d)(?:(?:\d{4}[-/.年])?\d{1,2}[/月]\d{1,2}[日号]?|\d{4}[-.]\d{1,2}[-.]\d{1,2}|\d{1,2}[:：]\d{2}(?:[:：]\d{2})?)(?!\d)"#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            for m in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let r = Range(m.range, in: text) else { continue }
                let start = text.distance(from: text.startIndex, to: r.lowerBound)
                for i in start..<(start + text[r].count) { characters[i] = " " }
            }
        }
        var hits: [AmountHit] = []
        var index = 0

        while index < characters.count {
            let character = characters[index]

            if character.isASCII && character.isNumber {
                var end = index
                var token = ""
                // 一个数可以带千分位、小数点，还能接「万 / 千」和后面的零头：4万2800
                while end < characters.count {
                    let next = characters[end]
                    if next.isASCII && (next.isNumber || next == "," || next == ".") {
                        token.append(next)
                        end += 1
                    } else if next == "万" || next == "千" {
                        token.append(next)
                        end += 1
                    } else {
                        break
                    }
                }
                if let value = arabicValue(token), value > 0 {
                    let marked = isMoneyMark(characters, at: end)
                    // 「3 箱水」「5 件衣服」：不带钱单位又紧跟数量单位，是件数不是钱
                    if marked || !isQuantityUnit(characters, at: end) {
                        hits.append(AmountHit(value: value, marked: marked, range: index..<end))
                    }
                }
                index = max(end, index + 1)
            } else if isChineseNumeral(character) {
                var end = index
                var token = ""
                while end < characters.count, isChineseNumeral(characters[end]) {
                    token.append(characters[end])
                    end += 1
                }
                if let value = chineseValue(token), value > 0 {
                    let marked = isMoneyMark(characters, at: end)
                    // 单个「三」「五」多半是「张三」「周五」，不是钱；
                    // 带单位（千 / 百 / 十）或带钱单位才算
                    let looksLikeMoney = token.count >= 2 || marked || token.contains(where: { cnUnits[$0] != nil })
                    if looksLikeMoney {
                        hits.append(AmountHit(value: value, marked: marked, range: index..<end))
                    }
                }
                index = max(end, index + 1)
            } else {
                index += 1
            }
        }

        return hits
    }

    private static func isMoneyMark(_ characters: [Character], at index: Int) -> Bool {
        var cursor = index
        while cursor < characters.count, characters[cursor] == " " || characters[cursor] == "\t" {
            cursor += 1
        }
        guard cursor < characters.count else { return false }
        return moneyMarks.contains(characters[cursor])
    }

    /// 数量单位：跟着数字就是「几箱、几件」，不是钱（「周六送 3 箱水」不是 3 元）
    private static let quantityUnits: Set<Character> = [
        "箱", "件", "个", "斤", "袋", "瓶", "包", "条", "双", "台", "部", "份", "位",
        "张", "只", "盒", "桶", "吨", "米", "天", "人", "车", "次", "支", "罐", "捆",
        "点", "时", "串", "盘", "碗", "杯", "本", "页", "层", "楼", "号", "岁", "周", "年", "月", "日"
    ]

    private static func isQuantityUnit(_ characters: [Character], at index: Int) -> Bool {
        var cursor = index
        while cursor < characters.count, characters[cursor] == " " || characters[cursor] == "\t" {
            cursor += 1
        }
        guard cursor < characters.count else { return false }
        return quantityUnits.contains(characters[cursor])
    }

    // MARK: 先付 / 欠款

    /// 「先付」「已付」后面那个数，是客户已经掏出来的钱
    private static let payMarks = ["先付", "已付", "先给", "先交", "已经付", "已经给"]
    /// 只有整句在说欠账，「先付」才是部分付款（「付工资 3000」不是）
    private static let debtWords = ["欠", "还没收", "未收", "赊", "余款", "尾款", "剩下"]

    private struct PaymentSlot {
        let index: Int
        let value: Double
    }

    /// 一句「拿货 96，先付 86，剩下的欠着」里已经到手的钱
    static func paidAmount(in text: String) -> Double? {
        paymentSlot(in: text, hits: amountHits(in: text))?.value
    }

    private static func paymentSlot(in text: String, hits: [AmountHit]) -> PaymentSlot? {
        guard debtWords.contains(where: { text.contains($0) }) else { return nil }
        guard let marker = lastMarkerRange(payMarks, in: Array(text)) else { return nil }
        guard let index = hits.firstIndex(where: { $0.range.lowerBound >= marker.upperBound }) else { return nil }
        return PaymentSlot(index: index, value: hits[index].value)
    }

    private static func removingPayMarks(from text: String) -> String {
        var result = text
        for mark in payMarks {
            result = result.replacingOccurrences(of: mark, with: " ")
        }
        return result
    }

    /// 这几个词里最后出现的那一个的位置（按字算）
    private static func lastMarkerRange(_ marks: [String], in characters: [Character]) -> Range<Int>? {
        var best: Range<Int>?
        for mark in marks {
            let needle = Array(mark)
            guard !needle.isEmpty, needle.count <= characters.count else { continue }
            var index = characters.count - needle.count
            while index >= 0 {
                if Array(characters[index..<(index + needle.count)]) == needle {
                    let range = index..<(index + needle.count)
                    if range.lowerBound > (best?.lowerBound ?? -1) { best = range }
                    break
                }
                index -= 1
            }
        }
        return best
    }

    /// 阿拉伯数字：千分位、小数、以及「万 / 千」单位都认
    /// 4万2800 = 42800、1,200 = 1200、1万2 = 12000、4千 = 4000
    private static func arabicValue(_ token: String) -> Double? {
        var total = 0.0
        var current = ""
        var unit: Double = 0
        var hasUnit = false
        var tailDigits = 0

        for character in token {
            if character == "万" || character == "千" {
                let multiplier: Double = character == "万" ? 10_000 : 1_000
                let head = Double(current) ?? 0
                total += (current.isEmpty ? 1 : head) * multiplier
                hasUnit = true
                unit = multiplier
                current = ""
                tailDigits = 0
            } else if character == "," {
                continue
            } else {
                current.append(character)
                if character != "." { tailDigits += 1 }
            }
        }

        guard hasUnit else { return Double(current) }
        guard !current.isEmpty, let tail = Double(current) else {
            return total > 0 ? total : nil
        }
        // 口语里「4万2」「一千二」的最后一位是零头：按上一个单位的十倍算
        if tailDigits == 1 {
            return total + tail * (unit / 10)
        }
        return total + tail
    }

    private static let cnDigits: [Character: Int] = [
        "一": 1, "二": 2, "两": 2, "三": 3, "四": 4,
        "五": 5, "六": 6, "七": 7, "八": 8, "九": 9
    ]
    private static let cnUnits: [Character: Int] = ["十": 10, "百": 100, "千": 1000, "万": 10000]

    private static func isChineseNumeral(_ character: Character) -> Bool {
        character == "零" || cnDigits[character] != nil || cnUnits[character] != nil
    }

    /// 中文数字按位值算，省位的口语零头也认：
    /// 一千二 = 1200、三百二 = 320、一万二 = 12000、一百零八 = 108、十五 = 15
    private static func chineseValue(_ token: String) -> Double? {
        var total = 0
        var section = 0
        var number = 0
        var lastUnit = 0
        var sawZero = false
        var trailingDigit: Int?

        for character in token {
            if character == "零" {
                sawZero = true
                number = 0
                trailingDigit = nil
            } else if let digit = cnDigits[character] {
                number = digit
                trailingDigit = digit
            } else if let unit = cnUnits[character] {
                if unit == 10_000 {
                    section += number
                    if section == 0 { section = 1 }
                    total += section * unit
                    section = 0
                    number = 0
                } else {
                    section += (number == 0 ? 1 : number) * unit
                    number = 0
                }
                lastUnit = unit
                trailingDigit = nil
                sawZero = false
            }
        }

        var value = total + section
        if let digit = trailingDigit {
            if lastUnit == 0 || lastUnit == 10 || sawZero {
                value += digit
            } else {
                value += digit * (lastUnit / 10)
            }
        }
        return value > 0 ? Double(value) : nil
    }
}

/// 客户名模糊匹配：先说全名 / 店名，再按店名开头最长的几个字认人
///（「王家阿婆」→「王家阿婆小卖部」），都认不出来才当散客。
enum CustomerMatcher {
    static func match(_ text: String, in customers: [Customer]) -> Customer? {
        let spoken = squeeze(text)
        guard spoken.count >= 2 else { return nil }

        for customer in customers {
            let full = squeeze(customer.name)
            if full.count >= 2, spoken.contains(full) { return customer }
        }

        for customer in customers {
            let line = squeeze(customer.nameLine)
            if line.count >= 2, spoken.contains(line) { return customer }
        }

        var best: (customer: Customer, length: Int)?
        for customer in customers {
            let line = squeeze(customer.nameLine)
            guard line.count >= 2 else { continue }
            for length in stride(from: line.count, through: 2, by: -1) {
                if spoken.contains(String(line.prefix(length))) {
                    if length > (best?.length ?? 0) { best = (customer, length) }
                    break
                }
            }
        }
        return best?.customer
    }

    private static func squeeze(_ text: String) -> String {
        text
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "　", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
