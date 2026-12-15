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

    /// 只算已经收到的钱（和今日收款、周条、经营收入同一套口径）
    private var week: [DayBar] {
        let today = calendar.startOfDay(for: .now)
        return (0..<7).reversed().map { offset in
            let day = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            let value = entries
                .filter { !$0.isExpense && $0.isSettled && calendar.isDate($0.date, inSameDayAs: day) }
                .reduce(0) { $0 + $1.amount }
            return DayBar(
                id: 6 - offset,
                label: WeekMath.weekdayLetter(day),
                value: value,
                isToday: calendar.isDateInToday(day)
            )
        }
    }

    private var weekTotal: Double { week.reduce(0) { $0 + $1.value } }

    private var peak: Double { max(week.map(\.value).max() ?? 0, 1) }

    // MARK: 环比（本月 vs 上月，已收）

    private var monthRatio: (up: Bool, percent: Int)? {
        guard let thisStart = calendar.dateInterval(of: .month, for: monthAnchor)?.start,
              let lastStart = calendar.date(byAdding: .month, value: -1, to: thisStart) else {
            return nil
        }
        func settled(from: Date, to: Date) -> Double {
            entries
                .filter { !$0.isExpense && $0.isSettled && $0.date >= from && $0.date < to }
                .reduce(0) { $0 + $1.amount }
        }
        let thisMonth = settled(from: thisStart, to: .now)
        let lastMonth = settled(from: lastStart, to: thisStart)
        guard lastMonth > 0 else { return nil }
        let ratio = (thisMonth - lastMonth) / lastMonth
        let percent = Int((abs(ratio) * 100).rounded())
        guard percent > 0 else { return nil }
        return (ratio > 0, percent)
    }

    private var ratioText: String {
        guard let monthRatio else { return "比上月 —" }
        return "比上月 \(monthRatio.up ? "↑" : "↓") \(monthRatio.percent)%"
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
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("近 7 天")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.78))

                Spacer(minLength: 8)

                // 环比胶囊：白 16% 底 + 白字，方向只靠箭头
                HStack(spacing: 4) {
                    Text(ratioText)
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.16), in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75))
            }

            bars

            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(height: 0.75)

            budgetBlock
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(rgb: 0x0F5F3A), Color(rgb: 0x08301F)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                }
                .shadow(color: .black.opacity(0.20), radius: 14, y: 8)
        }
        .overlay(alignment: .topTrailing) {
            // 一圈很淡的高光，深墨绿上才有玻璃那种「光擦过」的感觉
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.10), .clear],
                        startPoint: .topLeading,
                        endPoint: .center
                    )
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .onAppear {
            if still {
                grown = true
            } else {
                withAnimation(Motion.snappy.delay(0.08)) { grown = true }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// 柱子：没到今天的是半透明白，今天实色白；高度按 7 天里最大的一笔等比。
    /// 不画满高的底槽：底槽一满，七根柱子看着就像一样高了。
    private var bars: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(week) { bar in
                    VStack(spacing: 6) {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)

                            Capsule(style: .continuous)
                                .fill(bar.isToday ? Color.white : Color.white.opacity(0.42))
                                .frame(height: barHeight(bar))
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

    private func barHeight(_ bar: DayBar) -> CGFloat {
        let base: CGFloat = bar.value > 0 ? 8 : 3
        let scaled = 8 + 66 * CGFloat(bar.value / peak)
        return bar.value > 0 ? min(scaled, 74) : base
    }

    /// 本月预算：一根白进度条 + 剩余金额（超了就说「已超」，不拿颜色说话）
    private var budgetBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("本月预算")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.72))

                Spacer(minLength: 8)

                Text(budgetLine)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.18))

                    if budget > 0 {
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
                    : "设一个数，这条线才有意义；近 7 天收了 \(Privacy.money(weekTotal))。"
            )
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.62))
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var accessibilityText: String {
        let bars = week.map { "\($0.label) \(Privacy.money($0.value))" }.joined(separator: "、")
        let budgetPart = budget > 0
            ? "本月预算 \(Privacy.money(budget))，\(budgetLine)。"
            : "还没设预算，近 7 天收了 \(Privacy.money(weekTotal))。"
        return "近 7 天收款柱状图：\(bars)。\(ratioText)。\(budgetPart)"
    }
}
