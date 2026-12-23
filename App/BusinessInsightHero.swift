import SwiftUI

// MARK: - 经营页：洞察卡（整卡深墨绿渐变，唯一允许铺一块绿的地方）
//
// 这张卡是「第 3 件」的例外：整卡深墨绿渐变、白字，不跟玻璃卡一个长相。
// 里面的数字全是白的（金额中性那条规则在深色底上换成统一的墨绿白），
// 柱子、进度条、胶囊都只用白色透明度分层，不掺金、不掺第二种色相。
// 减弱动效 / 省电档：柱子不做生长动画，直接摆到位。

struct BusinessInsightHero: View {
    let entries: [LedgerEntry]
    /// 看的是哪个月（预算与环比都按这个月算）
    let monthAnchor: Date
    let budget: Double
    /// 这个月已经花出去的（和预算卡同一口径）
    let monthExpense: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality
    @Environment(\.colorScheme) private var scheme

    /// 柱子是否已经长到该有的高度
    @State private var grown = false

    private var still: Bool { reduceMotion || !quality.animates }
    private let calendar = Calendar.current

    // MARK: 近 7 天

    private struct DayBar: Identifiable {
        let id: Int
        let label: String
        let value: Double
        let isToday: Bool
    }

    /// 一次渲染只扫一遍账目：近 7 天分桶 + 本月/上月已收同遍算完（P1-03）。
    /// 口径与原来逐日 filter 完全一致：只算已收到的钱；本月到「现在」为止。
    private struct Snapshot {
        var week: [DayBar]
        var weekTotal: Double
        var peak: Double
        var ratioText: String
    }

    private var snapshot: Snapshot {
        let now = Date.now
        let today = calendar.startOfDay(for: now)
        let days: [Date] = (0..<7).reversed().map { offset in
            calendar.date(byAdding: .day, value: -offset, to: today) ?? today
        }
        var values = [Double](repeating: 0, count: 7)
        let thisStart = calendar.dateInterval(of: .month, for: monthAnchor)?.start
        let lastStart = thisStart.flatMap { calendar.date(byAdding: .month, value: -1, to: $0) }
        var thisMonth = 0.0
        var lastMonth = 0.0
        let weekStart = days.first ?? today
        let weekEnd = calendar.date(byAdding: .day, value: 1, to: today) ?? today

        for entry in entries where !entry.isExpense && entry.isSettled {
            if entry.date >= weekStart && entry.date < weekEnd {
                let day = calendar.startOfDay(for: entry.date)
                if let index = days.firstIndex(of: day) {
                    values[index] += entry.amount
                }
            }
            if let thisStart, let lastStart {
                if entry.date >= thisStart && entry.date < now {
                    thisMonth += entry.amount
                } else if entry.date >= lastStart && entry.date < thisStart {
                    lastMonth += entry.amount
                }
            }
        }

        let week = days.enumerated().map { index, day in
            DayBar(
                id: index,
                label: WeekMath.weekdayLetter(day),
                value: values[index],
                isToday: calendar.isDateInToday(day)
            )
        }
        let ratioText: String
        if lastMonth > 0 {
            let ratio = (thisMonth - lastMonth) / lastMonth
            let percent = Int((abs(ratio) * 100).rounded())
            ratioText = percent > 0 ? "比上月 \(ratio > 0 ? "↑" : "↓") \(percent)%" : "比上月 —"
        } else {
            ratioText = "比上月 —"
        }
        return Snapshot(
            week: week,
            weekTotal: values.reduce(0, +),
            peak: max(values.max() ?? 0, 1),
            ratioText: ratioText
        )
    }

    // MARK: 预算

    private var usedRatio: Double {
        guard budget > 0 else { return 0 }
        return min(max(monthExpense / budget, 0), 1)
    }

    private var remaining: Double { max(budget - monthExpense, 0) }
    private var overspent: Double { max(monthExpense - budget, 0) }

    private var budgetLine: String {
        guard budget > 0 else { return "还没设预算" }
        return overspent > 0 ? "已超 \(Privacy.money(overspent))" : "还剩 \(Privacy.money(remaining))"
    }

    // MARK: 视图

    var body: some View {
        let snapshot = snapshot
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("近 7 天")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.78))

                Spacer(minLength: 8)

                // 环比胶囊：白 16% 底 + 白字，方向只靠箭头
                HStack(spacing: 4) {
                    Text(snapshot.ratioText)
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.16), in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75))
            }

            bars(snapshot)

            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(height: 0.75)

            budgetBlock(snapshot)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(Paper.ink(for: scheme))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                }
                .shadow(color: .black.opacity(0.20), radius: 14, y: 8)
        }

        .onAppear {
            if still {
                grown = true
            } else {
                withAnimation(Motion.snappy.delay(0.08)) { grown = true }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(snapshot))
    }

    /// 柱子：没到今天的是半透明白，今天实色白；高度按 7 天里最大的一笔等比。
    /// 不画满高的底槽：底槽一满，七根柱子看着就像一样高了。
    private func bars(_ snapshot: Snapshot) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(snapshot.week) { bar in
                    VStack(spacing: 6) {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)

                            Capsule(style: .continuous)
                                .fill(bar.isToday ? Color(rgb: ThemeAccent.shared.hexes.dark) : Color.white.opacity(0.24))
                                .frame(height: barHeight(bar, peak: snapshot.peak))
                                .opacity(grown ? 1 : 0.15)
                        }
                        .frame(height: 74)

                        Text(bar.label)
                            .font(.caption2.weight(bar.isToday ? .semibold : .regular))
                            .foregroundStyle(.white.opacity(bar.isToday ? 1 : 0.62))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                }
            }
            .frame(height: 96)

            // 一条很淡的基线：零收款的那天就只剩底下一小段
            Rectangle()
                .fill(Color.white.opacity(0.16))
                .frame(height: 0.75)
                .padding(.bottom, 4)
        }
    }

    private func barHeight(_ bar: DayBar, peak: Double) -> CGFloat {
        if Privacy.isHidden { return 16 }
        let base: CGFloat = bar.value > 0 ? 8 : 3
        let scaled = 8 + 66 * CGFloat(bar.value / peak)
        return bar.value > 0 ? min(scaled, 74) : base
    }

    /// 本月预算：一根白进度条 + 剩余金额（超了就说「已超」，不拿颜色说话）
    private func budgetBlock(_ snapshot: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("本月预算")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.72))

                Spacer(minLength: 8)

                Text(budgetLine)
                    .font(PaperType.action)
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.18))

                    if budget > 0 && !Privacy.isHidden {
                        Capsule(style: .continuous)
                            .fill(Color.white)
                            .frame(width: max(grown ? geo.size.width * usedRatio : 0, 3))
                    }
                }
            }
            .frame(height: 7)
            .animation(still ? nil : Motion.snappy, value: grown)

            Text(
                budget > 0
                    ? "已用 \(Privacy.money(monthExpense)) / \(Privacy.money(budget))"
                    : "设一个数，这条线才有意义；近 7 天收了 \(Privacy.money(snapshot.weekTotal))。"
            )
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.62))
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func accessibilityText(_ snapshot: Snapshot) -> String {
        let bars = snapshot.week.map { "\($0.label) \(Privacy.money($0.value))" }.joined(separator: "、")
        let budgetPart = budget > 0
            ? "本月预算 \(Privacy.money(budget))，\(budgetLine)。"
            : "还没设预算，近 7 天收了 \(Privacy.money(snapshot.weekTotal))。"
        return "近 7 天收款柱状图：\(bars)。\(snapshot.ratioText)。\(budgetPart)"
    }
}
