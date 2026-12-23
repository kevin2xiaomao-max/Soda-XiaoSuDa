import SwiftUI

// MARK: - 记账节奏：16 周 × 7 天热力图

/// 最近 16 周（每周一列、周一到周日一行）每天记了几笔。
/// 顺序就是阅读顺序：左上最早、右下是本周，最后一列的下排是今天。
/// 颜色深浅只表示当天笔数（0 / 1 / 2 / 3 / 4+ 五档品牌绿），不做第二种色相。
struct HabitMarks {
    /// 112 个日子，按列（周）优先排：index = 周 * 7 + 星期（0 = 周一）
    var days: [Date] = []
    /// 每天记了几笔
    var counts: [Int] = []
    /// 这一天是不是还没到（本周今天之后的那几天）
    var future: [Bool] = []
    /// 最近一次连着记账的天数（今天还没记就从昨天往回数）
    var streak: Int = 0
    var recordedCount: Int = 0
    /// 单日最多几笔（图例、无障碍都用它）
    var peak: Int = 0

    static let weeks = 16
    static let weekdays = 7
    /// 颜色分五档：0 笔是浅浅一层底，4 笔以上到满绿
    static let levels = 5

    /// 最新一颗点亮的格子（今天记了就是最后一列的今天，否则是前面最近的一次）
    var latestRecorded: Int? { counts.lastIndex(where: { $0 > 0 }) }

    /// 一笔都没有的那一档：和空的格子区分开，但都很淡
    static func level(_ count: Int) -> Int {
        switch count {
        case 0: return 0
        case 1: return 1
        case 2: return 2
        case 3: return 3
        default: return 4
        }
    }

    static func build(
        entries: [LedgerEntry],
        today: Date = .now,
        calendar: Calendar = .current
    ) -> HabitMarks {
        let end = calendar.startOfDay(for: today)
        // 本周周一；往前推 15 周，正好 16 列
        let thisMonday = WeekMath.monday(of: end, calendar: calendar)
        let start = calendar.date(byAdding: .day, value: -(weeks - 1) * 7, to: thisMonday) ?? thisMonday

        // 只数窗口内 112 天：窗口外的日子 counts 永远用不到，不必全表建字典（P1-03）
        let windowEnd = calendar.date(byAdding: .day, value: weeks * weekdays, to: start) ?? start
        var byDay: [Date: Int] = [:]
        for entry in entries where entry.date >= start && entry.date < windowEnd {
            let day = calendar.startOfDay(for: entry.date)
            byDay[day, default: 0] += 1
        }

        var days: [Date] = []
        var counts: [Int] = []
        var future: [Bool] = []
        days.reserveCapacity(weeks * weekdays)
        counts.reserveCapacity(weeks * weekdays)
        future.reserveCapacity(weeks * weekdays)

        for offset in 0..<(weeks * weekdays) {
            let day = calendar.date(byAdding: .day, value: offset, to: start) ?? start
            days.append(day)
            counts.append(byDay[day] ?? 0)
            future.append(calendar.startOfDay(for: day) > end)
        }

        // 连续天数：从今天往回数；今天还没记就从昨天起算
        var streak = 0
        var cursor = days.count - 1
        if cursor >= 0, counts[cursor] == 0 { cursor -= 1 }
        while cursor >= 0, counts[cursor] > 0 {
            streak += 1
            cursor -= 1
        }

        return HabitMarks(
            days: days,
            counts: counts,
            future: future,
            streak: streak,
            recordedCount: counts.filter { $0 > 0 }.count,
            peak: counts.max() ?? 0
        )
    }
}

// MARK: - 卡片

/// 经营页的「连续记账」卡：上面一句连续天数，下面是 16 周热力图。
/// 进入页面后按列级联淡入（每列 20ms）；减弱动效 / 省电档整片一次淡入，不位移。
struct HabitCard: View {
    let marks: HabitMarks

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("连续记账")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Ink.tertiary)

                Spacer(minLength: 8)

                Text("近 16 周 · \(marks.recordedCount) 天")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(Ink.tertiary)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(marks.streak) 天")
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(sentence)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }

            HabitHeatGrid(marks: marks)

            legend
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "连续记账 \(marks.streak) 天，最近 16 周有 \(marks.recordedCount) 天记了账，最多的一天记了 \(marks.peak) 笔"
        )
    }

    private var sentence: String {
        if marks.recordedCount == 0 { return "还没开始，记一笔就点亮今天。" }
        let todayLit = marks.counts.last.map { $0 > 0 } ?? false
        return todayLit ? "今天已记上，别断。" : "今天还没记，差一笔。"
    }

    private var legend: some View {
        HStack(spacing: 4) {
            Text("少")
                .font(.system(size: 10))
                .foregroundStyle(Ink.tertiary)

            ForEach(0..<HabitMarks.levels, id: \.self) { level in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(HabitHeatGrid.fill(level: level))
                    .frame(width: 9, height: 9)
            }

            Text("多")
                .font(.system(size: 10))
                .foregroundStyle(Ink.tertiary)

            Spacer(minLength: 0)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 热力方格

/// 16 列 × 7 行：一列一周、一行一天，格子是方角很小的小方块。
/// 深浅 = 当天笔数，用品牌绿的透明度阶梯；还没到的日子只留一道很淡的边。
struct HabitHeatGrid: View {
    let marks: HabitMarks
    var gap: CGFloat = 3

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    @State private var shown = false
    @State private var started = false

    private var still: Bool { reduceMotion || !quality.animates }

    /// 五档品牌绿：0 笔几乎透明，4 笔以上满绿
    static func fill(level: Int, future: Bool = false) -> Color {
        if future { return Brand.color.opacity(0.05) }
        switch level {
        case 0: return Brand.color.opacity(0.10)
        case 1: return Brand.color.opacity(0.30)
        case 2: return Brand.color.opacity(0.52)
        case 3: return Brand.color.opacity(0.74)
        default: return Brand.color
        }
    }

    var body: some View {
        HStack(spacing: gap) {
            ForEach(0..<HabitMarks.weeks, id: \.self) { week in
                VStack(spacing: gap) {
                    ForEach(0..<HabitMarks.weekdays, id: \.self) { weekday in
                        cell(week * HabitMarks.weekdays + weekday, week: week)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear(perform: start)
        .accessibilityHidden(true)
    }

    private func cell(_ index: Int, week: Int) -> some View {
        let count = index < marks.counts.count ? marks.counts[index] : 0
        let future = index < marks.future.count ? marks.future[index] : false
        let isToday = index == marks.days.count - 1

        return RoundedRectangle(cornerRadius: 2.5, style: .continuous)
            .fill(Self.fill(level: HabitMarks.level(count), future: future))
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if isToday {
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.55), lineWidth: 1)
                }
            }
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown || still ? 1 : 0.6)
            .animation(
                still
                    ? Motion.fade
                    : Motion.snappy.delay(Double(week) * 0.02),
                value: shown
            )
    }

    private func start() {
        guard !started else { return }
        started = true
        if still {
            shown = true
        } else {
            shown = true
        }
    }
}
