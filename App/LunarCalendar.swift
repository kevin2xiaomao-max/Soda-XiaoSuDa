import SwiftUI

// MARK: - 农历 / 节气 / 宜忌

/// 中华日历的算法都在这里：农历月日、干支年、生肖、二十四节气、宜忌简版。
///
/// 农历走系统的 `Calendar(identifier: .chinese)`（不受时区/DST 影响，闰月自带标记）；
/// 节气用 21 世纪的寿星公式（Y×0.2422 + C − 闰年数），再补上几个已知的修正日。
/// 宜忌是**简版**：按日轮值十二神，各带三宜三忌，看着玩，不当择日依据。
enum Almanac {
    // MARK: 名字表

    static let monthNames = ["正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "冬月", "腊月"]

    static let dayNames: [String] = {
        func unit(_ value: Int) -> String {
            ["", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十"][value]
        }
        return (1...30).map { day in
            switch day {
            case 1...10: "初" + unit(day)
            case 11...19: "十" + unit(day - 10)
            case 20: "二十"
            case 21...29: "廿" + unit(day - 20)
            default: "三十"
            }
        }
    }()

    private static let stems = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
    private static let branches = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
    private static let zodiacs = ["鼠", "牛", "虎", "兔", "龙", "蛇", "马", "羊", "猴", "鸡", "狗", "猪"]

    private static var lunar: Calendar {
        var calendar = Calendar(identifier: .chinese)
        calendar.timeZone = .current
        return calendar
    }

    // MARK: 农历

    /// 一个公历年份的春节（正月初一）
    static func springFestival(of year: Int) -> Date? {
        let gregorian = Calendar.current
        for day in 10...60 {
            var comps = DateComponents()
            comps.year = year
            comps.month = 1
            comps.day = day
            guard let date = gregorian.date(from: comps) else { continue }
            let lunarComps = lunar.dateComponents([.month, .day], from: date)
            if lunarComps.month == 1, lunarComps.day == 1, lunarComps.isLeapMonth != true {
                return gregorian.startOfDay(for: date)
            }
        }
        return nil
    }

    /// 这一天属于哪个农历年（按春节分界）
    static func lunarYear(of date: Date) -> Int {
        let gregorian = Calendar.current
        let year = gregorian.component(.year, from: date)
        guard let spring = springFestival(of: year) else { return year }
        return date < spring ? year - 1 : year
    }

    static func ganzhi(ofLunarYear year: Int) -> String {
        let stem = stems[((year - 4) % 10 + 10) % 10]
        let branch = branches[((year - 4) % 12 + 12) % 12]
        return stem + branch
    }

    static func zodiac(ofLunarYear year: Int) -> String {
        zodiacs[((year - 4) % 12 + 12) % 12]
    }

    struct LunarInfo {
        let monthText: String
        let dayText: String
        let yearText: String
        let zodiac: String
        /// 今天要是节气，就是它的名字
        let term: String?

        /// 六月初八
        var shortText: String { monthText + dayText }
    }

    static func lunarInfo(of date: Date) -> LunarInfo {
        let comps = lunar.dateComponents([.month, .day], from: date)
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        let leap = comps.isLeapMonth == true

        let monthText = (leap ? "闰" : "") + monthNames[(month - 1 + 12) % 12]
        let dayText = dayNames[(day - 1 + 30) % 30]
        let year = lunarYear(of: date)

        return LunarInfo(
            monthText: monthText,
            dayText: dayText,
            yearText: "\(ganzhi(ofLunarYear: year))年",
            zodiac: zodiac(ofLunarYear: year),
            term: termName(on: date)
        )
    }

    // MARK: 二十四节气

    /// 21 世纪的 C 值（小寒起，每个公历月两个）
    private static let terms: [(name: String, c: Double)] = [
        ("小寒", 5.4055), ("大寒", 20.12),
        ("立春", 3.87), ("雨水", 18.73),
        ("惊蛰", 5.63), ("春分", 20.646),
        ("清明", 4.81), ("谷雨", 20.1),
        ("立夏", 5.52), ("小满", 21.04),
        ("芒种", 5.678), ("夏至", 21.37),
        ("小暑", 7.108), ("大暑", 22.83),
        ("立秋", 7.5), ("处暑", 23.13),
        ("白露", 7.646), ("秋分", 23.042),
        ("寒露", 8.318), ("霜降", 23.438),
        ("立冬", 7.438), ("小雪", 22.36),
        ("大雪", 7.18), ("冬至", 21.94)
    ]

    /// 寿星公式算出来偏一天的那几个（公开年历里列出的例外）
    private static let corrections: [String: Int] = [
        "小寒-2019": -1,
        "雨水-2026": -1,
        "清明-2008": -1,
        "谷雨-2008": -1,
        "冬至-2021": -1
    ]

    /// 第 index 个节气（0 = 小寒）在某一年的哪一天
    static func termDate(index: Int, year: Int) -> Date? {
        guard index >= 0, index < terms.count else { return nil }
        let short = Double(((year % 100) + 100) % 100)
        let base = short * 0.2422 + terms[index].c
        let leapYears = Int((short - 1) / 4)
        var day = Int(base) - leapYears
        day += corrections["\(terms[index].name)-\(year)"] ?? 0

        var comps = DateComponents()
        comps.year = year
        comps.month = index / 2 + 1
        comps.day = day
        return Calendar.current.date(from: comps).map { Calendar.current.startOfDay(for: $0) }
    }

    /// 一年里的二十四个节气（按日子排好）
    static func terms(inYear year: Int) -> [(name: String, date: Date)] {
        (0..<terms.count).compactMap { index in
            guard let date = termDate(index: index, year: year) else { return nil }
            return (terms[index].name, date)
        }
        .sorted { $0.date < $1.date }
    }

    /// 某个月里的节气（公历月通常两个）
    static func terms(inMonthOf date: Date) -> [(name: String, date: Date)] {
        let gregorian = Calendar.current
        let year = gregorian.component(.year, from: date)
        let month = gregorian.component(.month, from: date)
        let all = terms(inYear: year) + terms(inYear: year + 1)
        return all.filter { gregorian.component(.month, from: $0.date) == month
            && gregorian.component(.year, from: $0.date) == year }
    }

    static func termName(on date: Date) -> String? {
        let gregorian = Calendar.current
        let year = gregorian.component(.year, from: date)
        let today = gregorian.startOfDay(for: date)
        return terms(inYear: year).first { $0.date == today }?.name
    }

    /// 往后最近的节气（今天就是节气时返回今天这个）
    static func nextTerm(after date: Date) -> (name: String, date: Date)? {
        let gregorian = Calendar.current
        let today = gregorian.startOfDay(for: date)
        let year = gregorian.component(.year, from: date)
        return (terms(inYear: year) + terms(inYear: year + 1))
            .first { $0.date >= today }
    }

    // MARK: 宜忌（简版：按日轮值十二神）

    struct Advice {
        let spirit: String
        let good: [String]
        let bad: [String]
    }

    private static let spirits: [(name: String, good: [String], bad: [String])] = [
        ("建", ["开门", "出行", "上任"], ["动土", "搬迁", "伐木"]),
        ("除", ["打扫", "除旧", "理发"], ["签约", "远行", "开仓"]),
        ("满", ["宴客", "收货", "纳财"], ["服药", "动土", "诉讼"]),
        ("平", ["修整", "平账", "修补"], ["开仓", "远行", "嫁娶"]),
        ("定", ["签约", "定货", "安床"], ["诉讼", "出行", "搬迁"]),
        ("执", ["催账", "执行", "清点"], ["开市", "搬家", "远行"]),
        ("破", ["拆旧", "清扫", "止损"], ["开张", "签约", "嫁娶"]),
        ("危", ["守成", "盘点", "静养"], ["远行", "冒险", "动土"]),
        ("成", ["开张", "成交", "收款"], ["诉讼", "伐木", "搬迁"]),
        ("收", ["收账", "入库", "结算"], ["出货", "远行", "开市"]),
        ("开", ["开市", "签单", "纳财"], ["安葬", "动土", "诉讼"]),
        ("闭", ["盘账", "修整", "休整"], ["开市", "出行", "动土"])
    ]

    static func advice(for date: Date) -> Advice {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: date)
        let days = Int(today.timeIntervalSince1970 / 86_400)
        let index = ((days % 12) + 12) % 12
        let spirit = spirits[index]
        return Advice(spirit: spirit.name, good: spirit.good, bad: spirit.bad)
    }
}

// MARK: - 工具页

struct LunarCalendarTool: View {
    let onBack: () -> Void

    @State private var day = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var info: Almanac.LunarInfo { Almanac.lunarInfo(of: day) }
    private var monthTerms: [(name: String, date: Date)] { Almanac.terms(inMonthOf: day) }
    private var advice: Almanac.Advice { Almanac.advice(for: day) }

    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    var body: some View {
        ToolPage(title: "中华日历", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    todayCard
                    termCard
                    adviceCard
                    dayPicker

                    Text("农历走系统自带的农历（闰月、大小月都按它来）；节气用寿星公式算，年历里列出的偏差日已经补上。宜忌是**简版**：按日轮值十二神，各带三宜三忌，看着图个心安，不当择日依据。全程不联网。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: 大卡

    private var todayCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(isToday ? "今天" : day.fullDayText)
                    .font(.caption.weight(.semibold))
                    .tracking(1.4)
                    .foregroundStyle(Ink.tertiary)

                Spacer(minLength: 8)

                if let term = info.term {
                    StatusPill(text: "今日\(term)", tone: .success)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(info.shortText)
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(.primary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)

                Text(info.yearText)
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
            }

            Text("\(day.fullDayText) · 属\(info.zodiac)年 · 农历\(info.yearText)\(info.shortText)")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(info.shortText)，\(info.yearText)，属\(info.zodiac)")
        .animation(reduceMotion ? nil : Motion.morph, value: day)
    }

    // MARK: 节气

    private var termCard: some View {
        BentoPanel(title: "本月节气", note: monthTitle) {
            if monthTerms.isEmpty {
                CardLine(showsDivider: false) {
                    Text("这个月没有节气。")
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                }
            } else {
                ForEach(Array(monthTerms.enumerated()), id: \.element.name) { index, term in
                    CardLine(showsDivider: index < monthTerms.count - 1) {
                        termRow(term)
                    }
                }
            }

            CardLine(showsDivider: false) {
                Text(nextTermLine)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var monthTitle: String {
        let comps = Calendar.current.dateComponents([.year, .month], from: day)
        return "\(comps.year ?? 0) 年 \(comps.month ?? 0) 月"
    }

    private var nextTermLine: String {
        guard let next = Almanac.nextTerm(after: day) else { return "" }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: day)
        let days = calendar.dateComponents([.day], from: today, to: next.date).day ?? 0
        if days == 0 { return "今天就是\(next.name)，往后是「\(next.name)」这一段。" }
        return "再 \(days) 天到\(next.name)（\(next.date.shortDay)）。"
    }

    private func termRow(_ term: (name: String, date: Date)) -> some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: day)
        let days = calendar.dateComponents([.day], from: today, to: term.date).day ?? 0
        let isNow = days == 0
        let passed = days < 0

        return HStack(spacing: 12) {
            Image(systemName: isNow ? "sparkles" : "leaf")
                .font(.system(size: 17))
                .foregroundStyle(isNow ? Brand.color : Ink.tertiary)
                .frame(width: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(term.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(passed ? Ink.secondary : .primary)

                Text(term.date.fullDayText)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
            }

            Spacer(minLength: 8)

            Text(isNow ? "就是今天" : (passed ? "已经过了" : "还有 \(days) 天"))
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(isNow ? Brand.color : Ink.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    // MARK: 宜忌

    private var adviceCard: some View {
        BentoPanel(title: "宜忌简版", note: "值日：\(advice.spirit)") {
            CardLine {
                HStack(alignment: .top, spacing: 10) {
                    Text("宜")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Brand.color)
                        .frame(width: 20, alignment: .leading)
                        .padding(.top, 3)

                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(advice.good, id: \.self) { item in
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(Brand.color)
                                    .frame(width: 5, height: 5)
                                    .accessibilityHidden(true)
                                Text(item)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                            }
                        }
                    }

                    Spacer(minLength: 0)
                }
            }

            CardLine(showsDivider: false) {
                HStack(alignment: .top, spacing: 10) {
                    Text("忌")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Warning.color)
                        .frame(width: 20, alignment: .leading)
                        .padding(.top, 3)

                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(advice.bad, id: \.self) { item in
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(Warning.color)
                                    .frame(width: 5, height: 5)
                                    .accessibilityHidden(true)
                                Text(item)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                            }
                        }
                    }

                    Spacer(minLength: 0)
                }
            }
        }
    }

    // MARK: 换一天看

    private var dayPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            DatePicker(
                "看别的日子",
                selection: $day,
                displayedComponents: .date
            )
            .font(.subheadline)

            HStack(spacing: 10) {
                pill("今天") { day = .now }
                pill("明天") { day = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now }
                pill("春节") {
                    if let spring = Almanac.springFestival(of: Calendar.current.component(.year, from: .now)) {
                        day = spring
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light)
    }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            withAnimation(reduceMotion ? nil : Motion.morph) { action() }
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 36)
                .background(Color.primary.opacity(0.08), in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75))
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.pressScale)
    }
}
