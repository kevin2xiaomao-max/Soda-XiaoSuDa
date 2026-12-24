import Foundation

/// A date mentioned in a transaction belongs to the utterance, not to the save button.
struct LedgerHints {
    var date: Date
    var channel: String?
    var needsReview = false
    var dated = false

    init(_ source: String, now: Date = .now, calendar: Calendar = .current) {
        date = now
        let text = source.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "现金支付", with: "现金")
            .replacingOccurrences(of: "现款", with: "现金")
        let channels = ["现金","微信","支付宝"].filter { text.contains($0) }
        channel = channels.count == 1 ? channels.first : nil
        needsReview = channels.count > 1 || ["银行卡","刷卡","银行转账"].contains(where: { text.contains($0) })
        var dates: [Date] = []
        for (word, delta) in [("大前天",-3), ("前天",-2), ("昨天",-1), ("昨日",-1), ("今天",0), ("今日",0)] {
            if word == "前天" && text.contains("大前天") { continue }
            if text.contains(word), let value = calendar.date(byAdding: .day, value: delta, to: now) {
                dates.append(value)
            }
        }
        for (i, name) in ["一","二","三","四","五","六","日"].enumerated() {
            let normalized = text.replacingOccurrences(of: "星期", with: "周").replacingOccurrences(of: "周天", with: "周日")
            if normalized.contains("周" + name) {
                let today = (calendar.component(.weekday, from: now) + 5) % 7
                let offset = normalized.contains("上周" + name) ? -7 : 0
                if let value = calendar.date(byAdding: .day, value: i - today + offset, to: now) {
                    dates.append(value)
                }
            }
        }
        if let range = text.range(of: #"[0-9]{1,3}天前"#, options: .regularExpression),
           let delta = Int(text[range].dropLast(2)), let day = calendar.date(byAdding: .day, value: -delta, to: now) {
            dates.append(day)
        }
        let pattern = #"(?<!\d)(?:(\d{4})[年./-])?(\d{1,2})[月./-](\d{1,2})[日号]?(?!\d)"#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let ns = text as NSString
            for hit in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let raw = ns.substring(with: hit.range)
                if !raw.contains("月") && hit.range(at: 1).location == NSNotFound && !raw.contains("/") { continue }
                var c = calendar.dateComponents([.year,.hour,.minute,.second], from: now)
                if hit.range(at: 1).location != NSNotFound { c.year = Int(ns.substring(with: hit.range(at: 1))) }
                c.month = Int(ns.substring(with: hit.range(at: 2)))
                c.day = Int(ns.substring(with: hit.range(at: 3)))
                guard let d = calendar.date(from: c), calendar.component(.month, from: d) == c.month,
                      calendar.component(.day, from: d) == c.day else { needsReview = true; continue }
                dates.append(d)
            }
        }
        if let first = dates.first {
            dated = true
            date = first
            if dates.contains(where: { !calendar.isDate(first, inSameDayAs: $0) }) || first > now { needsReview = true }
        }
        if (text.contains("天前") && !dated) || ["上个月","上月","上上周","下周","明天","后天"].contains(where: { text.contains($0) }) { needsReview = true }
    }
}
