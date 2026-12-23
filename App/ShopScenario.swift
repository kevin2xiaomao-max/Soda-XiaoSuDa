import Foundation

/// All calculations use cents and basis points. No I/O, no ledger mutations.
struct ShopScenario: Equatable {
    let dailyMinor: Int64
    let days: Int
    let marginBps: Int64
    static let maximumMinor = Int64(AIEntryService.maxAmount) * 100
    init?(dailyMinor: Int64, days: Int, marginBps: Int64) {
        guard (0...Self.maximumMinor).contains(dailyMinor), (1...31).contains(days),
              (0...10_000).contains(marginBps) else { return nil }
        self.dailyMinor = dailyMinor
        self.days = days
        self.marginBps = marginBps
    }

    static func hundredths(_ source: String) -> Int64? {
        let s = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, s.utf8.count <= 12,
              s.utf8.allSatisfy({ (48...57).contains($0) || $0 == 46 }) else { return nil }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, let first = parts.first, let integer = Int64(first) else { return nil }
        if parts.count == 1 { return integer * 100 }
        guard !parts[1].isEmpty, parts[1].count <= 2, let tail = Int64(parts[1]) else { return nil }
        return integer * 100 + tail * (parts[1].count == 1 ? 10 : 1)
    }

    var sales: Int64 { dailyMinor * Int64(days) }
    var gross: Int64 { (sales * marginBps + 5_000) / 10_000 }
}

/// Only a validated component vocabulary can select a view. No remote code or actions.
struct ShopQuestion: Identifiable {
    enum Kind { case review, estimate }
    let id = UUID()
    let kind: Kind
    let period: ReportPeriod
    let growth: Int?
    let question: String
    var assumption: ShopScenario? = nil

    static func intent(_ question: String) -> ShopQuestion? {
        let s = question.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "％", with: "%")
        func any(_ words: [String]) -> Bool { words.contains { s.contains($0) } }
        guard !any(["记一笔", "帮我记", "录入", "记账", "撤销", "删除", "上月", "上周", "去年", "昨天", "近30天", "最近30天"]) else { return nil }
        let trial = any(["试算", "模拟增收", "增收测算"]) ||
            (any(["如果", "假如", "假设"]) && any(["收入", "销售额", "营业额", "增收", "毛利", "多赚"]))
        let review = any(["生意怎么样", "经营情况", "经营如何", "查账", "查看收支", "收支情况", "经营概况", "看看账", "营业情况"]) ||
            (any(["本月", "这个月", "本周", "这周", "今日", "今天"]) &&
                any(["多少", "如何", "怎么样", "趋势", "分析"]) &&
                any(["营收", "销售额", "营业额", "收入", "支出", "实收", "收支", "结余", "毛利", "经营"]))
        guard trial || review else { return nil }
        let period: ReportPeriod = any(["今天", "今日"]) ? .today : (any(["本周", "这周"]) ? .week : .month)
        var growth: Int?
        if trial, let range = s.range(of: #"(?:提高|增加|增长|提升|多卖)[0-9]{1,3}%"#, options: .regularExpression),
           let value = Int(s[range].filter { $0.isNumber }), (0...100).contains(value) { growth = value }
        return ShopQuestion(kind: trial ? .estimate : .review, period: period, growth: growth, question: question)
    }
}

struct ShopQuote: Equatable {
    let owner: UUID
    let label: String
    let detail: String
}

/// A completed optional line can suggest a chart or a hypothetical scenario.
/// This v1 vocabulary has no write, navigation, network, file or URL operations.
enum ShopCardEnvelope {
    static let marker = "[SODA_CARD]"
    private struct Payload: Decodable {
        enum Block: String, Decodable { case metrics, incomeTrend, simulationLink, quote, estimateTotal, parameters, compare }
        let v: Int
        let kind: String
        let period: String?
        let blocks: [Block]
        let dailyMinor: Int64?
        let days: Int?
        let marginBps: Int64?
    }
    static func preview(_ text: String) -> String {
        if let index = text.range(of: marker)?.lowerBound { return String(text[..<index]) }
        if let last = text.lastIndex(of: "["), marker.hasPrefix(String(text[last...])) { return String(text[..<last]) }
        return text
    }

    static func decode(_ text: String, question: String) -> ShopQuestion? {
        guard let range = text.range(of: marker) else { return nil }
        let suffix = text[range.upperBound...]
        guard suffix.utf8.count <= 1024 else { return nil }
        let data = Data(suffix.utf8)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = try? JSONDecoder().decode(Payload.self, from: data), payload.v == 1 else { return nil }
        let keys = Set(obj.keys)
        switch payload.kind {
        case "review":
            guard keys == ["v","kind","blocks","period"],
                  payload.blocks == [.metrics,.incomeTrend,.simulationLink,.quote] else { return nil }
            let period: ReportPeriod
            switch payload.period {
            case "today": period = .today
            case "week": period = .week
            case "month": period = .month
            default: return nil
            }
            return ShopQuestion(kind: .review, period: period, growth: nil, question: question)
        case "estimate":
            guard payload.blocks == [.estimateTotal,.parameters,.compare,.quote] else { return nil }
            var result = ShopQuestion(kind: .estimate, period: .month, growth: nil, question: question)
            if keys == ["v","kind","blocks"] { return result }
            guard keys == ["v","kind","blocks","dailyMinor","marginBps","days"],
                  let cents = payload.dailyMinor, let rate = payload.marginBps, let count = payload.days,
                  let assumption = ShopScenario(dailyMinor: cents, days: count, marginBps: rate) else { return nil }
            result.assumption = assumption
            return result
        default: return nil
        }
    }
}
