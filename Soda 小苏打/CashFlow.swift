import SwiftUI
import SwiftData

// MARK: - 现金流预测（本地算）
//
// 口径写在卡片脚注里，也写在代码里，改的时候别改口径：
// 1. 日均净流入 = 近 90 天（不含今天以后）的已收收款 − 全部支出，**排除周期规则自动生成的那些**
//    （周期账单下面单独按规则排，不然同一条房租会在日均和周期里各算一遍）。
// 2. 周期账单 = 每条规则按「每月 N 日」排进未来 90 天；今天那一笔账本里已经有了，从明天开始排。
// 3. 待收折算：逾期按 5 折、约定日还没到按 8 折、没写约定日的按 6 折，落在约定日那天。
// 4. 起点记 0：这里算的是「往后净流入多少」，不是账上还剩多少现金。
struct CashForecast {
    struct DayPoint: Identifiable {
        let date: Date
        let balance: Double
        var id: Date { date }
    }

    struct Horizon: Identifiable {
        let days: Int
        /// 这个窗口最后一天的预计结余
        let balance: Double
        /// 现金最紧的一天：会亏穿零时是余额最低那天；全程为正时是当天流出最大的一天（房租、发工资）
        let tightDate: Date
        let tightBalance: Double
        /// 窗口里有没有某一天余额为负
        let dips: Bool
        let inflow: Double
        let outflow: Double
        /// 逐日曲线（含第 0 天）
        let points: [DayPoint]
        var id: Int { days }
    }

    static let options = [30, 60, 90]
    static let maxHorizon = 90
    static let baselineDays = 90

    var dailyNet: Double = 0
    var recurringCount: Int = 0
    var recurringNet: Double = 0
    var receivableGross: Double = 0
    var receivableWeighted: Double = 0
    var spans: [Horizon] = []
    var hasData = false

    func horizon(_ days: Int) -> Horizon? {
        spans.first { $0.days == days }
    }

    /// 估算只报到元：小数位会让人以为是账上的真数
    static func approx(_ value: Double) -> String {
        let rounded = value.rounded()
        let body = whole.string(from: NSNumber(value: abs(rounded)))
            ?? String(format: "%.0f", abs(rounded))
        return (rounded < 0 ? "−" : "") + "¥" + body
    }

    private static let whole: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        f.groupingSeparator = ","
        f.groupingSize = 3
        f.locale = AppLocale.zh
        return f
    }()

    // MARK: 算

    static func build(
        entries: [LedgerEntry],
        rules: [RecurringRule],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> CashForecast {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -(baselineDays - 1), to: today) ?? today
        let windowEnd = calendar.date(byAdding: .day, value: 1, to: today) ?? today

        var result = CashForecast()
        result.hasData = !entries.isEmpty || !rules.isEmpty

        // 1) 日均净流入
        var settledIn = 0.0
        var spent = 0.0
        for entry in entries where entry.date >= windowStart && entry.date < windowEnd {
            if let key = entry.recurringKey, !key.isEmpty { continue }
            if entry.isExpense {
                spent += entry.amount
            } else if entry.isSettled {
                settledIn += entry.amount
            }
        }
        result.dailyNet = (settledIn - spent) / Double(baselineDays)

        var flowIn: [Int: Double] = [:]
        var flowOut: [Int: Double] = [:]

        // 2) 待收折算：逾期 5 折、没到期 8 折、没写约定日 6 折
        for entry in entries where !entry.isExpense && !entry.isSettled {
            let offset: Int
            let weight: Double
            if let due = entry.dueDate {
                let gap = calendar.dateComponents(
                    [.day],
                    from: today,
                    to: calendar.startOfDay(for: due)
                ).day ?? 0
                offset = min(max(gap, 0), maxHorizon)
                weight = gap < 0 ? 0.5 : 0.8
            } else {
                offset = 7
                weight = 0.6
            }
            flowIn[offset, default: 0] += entry.amount * weight
            result.receivableGross += entry.amount
            result.receivableWeighted += entry.amount * weight
        }

        // 3) 周期账单（今天那笔已经在账本里，从明天开始排）
        result.recurringCount = rules.count
        for offset in 1...maxHorizon {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let dayOfMonth = calendar.component(.day, from: day)
            let daysInMonth = calendar.range(of: .day, in: .month, for: day)?.count ?? 31
            for rule in rules {
                guard dayOfMonth == min(rule.dayOfMonth, daysInMonth) else { continue }
                if rule.isExpense {
                    flowOut[offset, default: 0] += rule.amount
                    result.recurringNet -= rule.amount
                } else {
                    flowIn[offset, default: 0] += rule.amount
                    result.recurringNet += rule.amount
                }
            }
        }

        // 4) 逐日累计
        var running = (flowIn[0] ?? 0) - (flowOut[0] ?? 0)
        var points: [DayPoint] = [DayPoint(date: today, balance: running)]
        for offset in 1...maxHorizon {
            running += result.dailyNet
            running += flowIn[offset] ?? 0
            running -= flowOut[offset] ?? 0
            let date = calendar.date(byAdding: .day, value: offset, to: today) ?? today
            points.append(DayPoint(date: date, balance: running))
        }

        // 5) 三个窗口
        for span in options {
            let slice = Array(points.prefix(span + 1))
            // 第 0 天是「起点 0」，不是判断最紧的那一天
            let lowest = slice.dropFirst().min { $0.balance < $1.balance }
                ?? slice.last
                ?? DayPoint(date: today, balance: 0)
            let dips = lowest.balance < 0

            // 全程为正时，「余额最低那天」永远都是明天，没意义；
            // 这种情形下改标「当天流出最大的一天」——房租、发工资那种日子才是真紧
            var tight = lowest
            if !dips {
                var worst = Double.greatestFiniteMagnitude
                var candidate: DayPoint?
                for offset in 1...span {
                    let delta = result.dailyNet
                        + (flowIn[offset] ?? 0)
                        - (flowOut[offset] ?? 0)
                    if delta < worst {
                        worst = delta
                        candidate = points[offset]
                    }
                }
                if worst < 0, let candidate { tight = candidate }
            }

            let inSum = (0...span).reduce(0.0) { $0 + (flowIn[$1] ?? 0) }
                + (result.dailyNet > 0 ? result.dailyNet * Double(span) : 0)
            let outSum = (0...span).reduce(0.0) { $0 + (flowOut[$1] ?? 0) }
                + (result.dailyNet < 0 ? -result.dailyNet * Double(span) : 0)

            result.spans.append(
                Horizon(
                    days: span,
                    balance: slice.last?.balance ?? 0,
                    tightDate: tight.date,
                    tightBalance: tight.balance,
                    dips: dips,
                    inflow: inSum,
                    outflow: outSum,
                    points: slice
                )
            )
        }

        return result
    }

    // MARK: 发出去的那段（脱敏：只有数字和日期）

    var prompt: String {
        var lines: [String] = []
        lines.append("未来现金流估算（不是账上余额，是按近 90 天账本推算的，单位元）")
        lines.append("- 近 90 天日均净流入：\(Self.approx(dailyNet))")
        if recurringCount > 0 {
            lines.append("- 周期账单 \(recurringCount) 条，90 天内合计 \(Self.approx(recurringNet))")
        } else {
            lines.append("- 没有周期账单规则")
        }
        if receivableGross > 0 {
            lines.append("- 待收 \(Self.approx(receivableGross))，按成数折算后预计回款 \(Self.approx(receivableWeighted))")
        } else {
            lines.append("- 没有待收的钱")
        }
        for span in spans {
            let tone = span.dips ? "期间会短暂为负" : "全程为正"
            lines.append(
                "- 未来 \(span.days) 天：预计结余 \(Self.approx(span.balance))，"
                    + "最紧的一天是 \(span.tightDate.shortDay)（\(Self.approx(span.tightBalance))，\(tone)）"
            )
        }
        return lines.joined(separator: "\n")
    }

    /// 没配 AI、或 AI 没回来时的那句（本地规则，一个 token 都不花）
    func localLine(for days: Int) -> String {
        guard hasData else { return "账本还是空的，记几笔收支就能开始估。" }
        guard let span = horizon(days) else { return "" }
        if span.dips {
            return "\(span.tightDate.shortDay) 最紧，预计差 \(Self.approx(abs(span.tightBalance)))；"
                + "这段日子先盯住待收的 \(Self.approx(receivableGross))。"
        }
        return "\(span.tightDate.shortDay) 这天的账最重，扣完还剩 \(Self.approx(span.tightBalance))，这段日子不缺钱。"
    }
}

// MARK: - 经营页：现金流预测卡

struct BusinessForecastCard: View {
    let entries: [LedgerEntry]
    let rules: [RecurringRule]

    private enum Idea: Equatable {
        case idle
        case loading
        case ready(String)
        case failed(String)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var days = 30
    @State private var idea: Idea = .idle
    @State private var asked = false

    private var forecast: CashForecast { CashForecast.build(entries: entries, rules: rules) }

    private var current: CashForecast.Horizon? { forecast.horizon(days) }

    var body: some View {
        let data = forecast

        return BentoPanel(
            title: "现金流预测",
            note: data.hasData ? "估算" : nil,
            footnote: data.hasData ? footnote : nil
        ) {
            if !data.hasData {
                CardLine(showsDivider: false) {
                    HStack(spacing: 10) {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 18))
                            .foregroundStyle(Ink.tertiary)
                            .accessibilityHidden(true)

                        Text("还没有账。记几笔收支，这里就能按近 90 天估往后 30/60/90 天的现金。")
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else if let current {
                CardLine {
                    VStack(alignment: .leading, spacing: 12) {
                        switcher

                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(Privacy.text(CashForecast.approx(current.balance)))
                                .font(.title2.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(current.balance < 0 ? Warning.color : Color.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)

                            Text("预计结余")
                                .font(.caption)
                                .foregroundStyle(Ink.tertiary)

                            Spacer(minLength: 8)

                            if current.dips {
                                StatusPill(text: "会缺钱", tone: .warning, small: true)
                            } else {
                                StatusPill(text: "够用", tone: .neutral, small: true)
                            }
                        }

                        ForecastCurve(points: current.points, low: current.tightDate)
                            .frame(height: 46)
                            .accessibilityHidden(true)
                    }
                }

                CardLine(showsDivider: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top, spacing: 16) {
                            stat(
                                label: "最紧的一天",
                                value: current.tightDate.shortDay,
                                tint: current.dips ? Warning.color : Color.primary
                            )
                            stat(
                                label: "那天预计",
                                value: Privacy.text(CashForecast.approx(current.tightBalance)),
                                tint: current.dips ? Warning.color : Color.primary
                            )
                            stat(
                                label: "日均净流入",
                                value: Privacy.text(CashForecast.approx(data.dailyNet)),
                                tint: Color.primary
                            )
                        }

                        aiBlock(data)
                    }
                }
            }
        }
        .task {
            guard !asked else { return }
            asked = true
            await ask(force: false)
        }
    }

    // MARK: 零件

    private var switcher: some View {
        Picker("看多少天", selection: $days) {
            ForEach(CashForecast.options, id: \.self) { value in
                Text("\(value) 天").tag(value)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("预测窗口")
    }

    private func stat(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(Ink.tertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func aiBlock(_ forecast: CashForecast) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.caption)
                    .foregroundStyle(Brand.color)
                    .padding(.top, 2)
                    .accessibilityHidden(true)

                Group {
                    switch idea {
                    case .idle:
                        Text(Privacy.text(forecast.localLine(for: days)))
                            .foregroundStyle(Ink.secondary)
                    case .loading:
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.mini)
                            Text("AI 正在看这份估算…")
                                .foregroundStyle(Ink.secondary)
                        }
                    case .ready(let text):
                        Text(Privacy.text(text))
                            .foregroundStyle(.primary)
                    case .failed:
                        Text(Privacy.text(forecast.localLine(for: days)))
                            .foregroundStyle(Ink.secondary)
                    }
                }
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 6)

                Button {
                    Task { await ask(force: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Ink.secondary)
                        .frame(width: 30, height: 30)
                        .contentShape(Circle())
                }
                .buttonStyle(.pressScale)
                .disabled(idea == .loading)
                .accessibilityLabel("再让 AI 说一句")
            }

            Text(sourceNote)
                .font(.caption2)
                .foregroundStyle(Ink.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    private var sourceNote: String {
        switch idea {
        case .ready:
            "AI 按上面这组数字说的一句话，推算值不是账上余额；只发了金额和日期，没发客户名。"
        case .loading:
            "正在问 AI；没回也没关系，下面会退回本地那句。"
        case .failed(let reason):
            "\(reason)，先看本地这句。"
        case .idle:
            "没配 AI 时就是本地规则算的这一句。"
        }
    }

    private var footnote: String {
        "估算是推算，不是余额：近 90 天日均净流入（已排除周期账单）+ 周期账单按规则排进来 + 待收按逾期 5 折、未到期 8 折、无约定日 6 折折算。最紧那天：会亏穿时取余额最低的一天，全程为正时取当天流出最大的一天（房租、发工资）。"
    }

    // MARK: AI 那一句

    private func ask(force: Bool) async {
        guard forecast.hasData else {
            idea = .idle
            return
        }
        let config = AISettingsSnapshot.load()
        guard config.ready else {
            idea = .failed("没配 AI")
            return
        }
        if case .loading = idea { return }
        if !force, case .ready = idea { return }

        let prompt = forecast.prompt
        // 滚出屏幕再回来、切到别的页再回来，都不再花一次钱：
        // 6 小时内、估算数字完全没变，就直接用上次那句
        if !force, let cached = ForecastIdeaCache.read(prompt: prompt) {
            idea = .ready(cached)
            return
        }

        idea = .loading

        let system = """
        你是「\(Soda.name)」里帮小店老板看现金的伙计。用户给你一份未来 30/60/90 天现金流的本地估算（已脱敏，只有金额和日期）。
        只根据这份估算说一句话：
        1. 中文口语，像跟老板当面说，不超过 45 字。
        2. 说最该注意的那一件事：哪一天最紧、要不要先催欠款、要不要压支出。
        3. 数字照抄估算里的，不许自己加减，不许叫它「余额」，不许编行业和事件。
        4. 固定账单（房租、工资、水电）不是能省的钱，别建议拖着不交或扣下；要说压支出就说进货这类。
        5. 只输出这一句，不要解释、不要代码块、不要引号。
        """

        switch await AIChat.complete(
            system: system,
            user: forecast.prompt,
            config: config,
            jsonMode: false
        ) {
        case .success(let text):
            let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty {
                idea = .failed("AI 回了空内容")
            } else {
                idea = .ready(line)
                ForecastIdeaCache.write(prompt: prompt, idea: line)
            }
        case .failure(let failure):
            idea = .failed(failure.message)
        }
    }
}

/// 上一条 AI 解读（只存在本机 UserDefaults，算出来的东西不回传）：
/// 估算的数字一个都没变、又在 6 小时内，就直接用上次那句，不重复花 token。
enum ForecastIdeaCache {
    private static let textKey = "cashForecastIdea"
    private static let promptKey = "cashForecastIdeaPrompt"
    private static let stampKey = "cashForecastIdeaAt"
    private static let lifetime: TimeInterval = 6 * 3600

    static func read(
        prompt: String,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> String? {
        guard let stamp = defaults.object(forKey: stampKey) as? Date,
              now.timeIntervalSince(stamp) < lifetime,
              defaults.string(forKey: promptKey) == prompt,
              let text = defaults.string(forKey: textKey),
              !text.isEmpty
        else { return nil }
        return text
    }

    static func write(
        prompt: String,
        idea: String,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) {
        defaults.set(prompt, forKey: promptKey)
        defaults.set(idea, forKey: textKey)
        defaults.set(now, forKey: stampKey)
    }
}

// MARK: - 曲线
/// 一条净流出的累计线：越低越紧；亏穿零线时用橙色，并标出最低那一天。
private struct ForecastCurve: View {
    let points: [CashForecast.DayPoint]
    let low: Date

    private var values: [Double] { points.map(\.balance) }

    private var tint: Color {
        (values.min() ?? 0) < 0 ? Warning.color : Brand.color
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let top = values.max() ?? 0
            let bottom = min(values.min() ?? 0, 0)
            let span = max(top - bottom, 1)
            let last = max(points.count - 1, 1)

            let x: (Int) -> CGFloat = { index in width * CGFloat(index) / CGFloat(last) }
            let y: (Double) -> CGFloat = { value in
                height - CGFloat((value - bottom) / span) * height
            }

            ZStack {
                // 零线：亏穿它才用橙
                if bottom < 0, top > 0 {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: y(0)))
                        path.addLine(to: CGPoint(x: width, y: y(0)))
                    }
                    .stroke(Paper.hairline, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }

                Path { path in
                    for (index, point) in points.enumerated() {
                        let spot = CGPoint(x: x(index), y: y(point.balance))
                        if index == 0 { path.move(to: spot) } else { path.addLine(to: spot) }
                    }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                if let index = points.firstIndex(where: { Calendar.current.isDate($0.date, inSameDayAs: low) }) {
                    Circle()
                        .fill(tint)
                        .frame(width: 5, height: 5)
                        .position(x: x(index), y: y(points[index].balance))
                }
            }
        }
    }
}
