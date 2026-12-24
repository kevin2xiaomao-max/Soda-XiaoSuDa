import SwiftUI

// MARK: - 数据

/// 一个月的收入（只算已收到的钱：和今日收款、毛利、对账同一套口径）
struct TrendPoint: Identifiable, Equatable {
    let key: String
    let month: Date
    let amount: Double

    var id: String { key }

    var label: String {
        "\(Calendar.current.component(.month, from: month))月"
    }

    /// 12 个月时列太窄，标签只留数字
    var shortLabel: String {
        "\(Calendar.current.component(.month, from: month))"
    }
}

/// 周期：近 6 月 / 近 12 月
enum TrendPeriod: String, CaseIterable, Identifiable {
    case six = "近6月"
    case twelve = "近12月"

    var id: String { rawValue }

    var months: Int { self == .six ? 6 : 12 }

    var caption: String { self == .six ? "近 6 个月" : "近 12 个月" }
}

enum TrendMath {
    /// 展开用的 matchedGeometryEffect 标识
    static let morphID = "income-trend"

    static func points(
        entries: [LedgerEntry],
        months: Int,
        anchor: Date = .now,
        calendar: Calendar = .current
    ) -> [TrendPoint] {
        guard let start = calendar.dateInterval(of: .month, for: anchor)?.start else { return [] }

        var buckets: [String: Double] = [:]
        for entry in entries where !entry.isExpense && entry.isSettled {
            buckets[Business.monthKey(entry.date, calendar: calendar), default: 0] += entry.amount
        }

        var result: [TrendPoint] = []
        result.reserveCapacity(months)
        for offset in stride(from: months - 1, through: 0, by: -1) {
            guard let month = calendar.date(byAdding: .month, value: -offset, to: start) else { continue }
            let key = Business.monthKey(month, calendar: calendar)
            result.append(TrendPoint(key: key, month: month, amount: buckets[key] ?? 0))
        }
        return result
    }
}

/// 金额拆成「整数部分 + 小数部分」：大数字的小数位用 40% 透明退一档
struct SplitMoney {
    var whole: String
    var fraction: String

    init(_ value: Double) {
        let text = Privacy.money(value)
        if let dot = text.lastIndex(of: ".") {
            whole = String(text[text.startIndex...dot])
            fraction = String(text[text.index(after: dot)...])
        } else {
            whole = text
            fraction = ""
        }
    }
}

// MARK: - 收入趋势（点收入大卡展开的整屏详情）

/// 参考 Kites 简报的展开：收入大卡点按 → matchedGeometryEffect 长成整屏，
/// 柱状图从 0 错峰升起，横滑看每个月。
struct IncomeTrendDetail: View {
    let entries: [LedgerEntry]
    let namespace: Namespace.ID
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    @State private var period: TrendPeriod = .six
    @State private var selected: Int?
    @State private var rise: CGFloat = 0
    @State private var riseToken = 0
    @State private var releaseToken = 0
    @State private var pull: CGFloat = 0

    private var still: Bool { reduceMotion || !quality.animates }

    private var points: [TrendPoint] {
        TrendMath.points(entries: entries, months: period.months)
    }

    private var total: Double { points.reduce(0) { $0 + $1.amount } }

    private var focused: TrendPoint? {
        guard let selected, points.indices.contains(selected) else { return nil }
        return points[selected]
    }

    private var headline: Double { focused?.amount ?? total }

    private var headlineLabel: String {
        if let focused { return "\(focused.label)收入" }
        return "\(period.caption)合计"
    }

    /// 减弱动效时不参与匹配：只做一次淡入，不做「从卡片长成整屏」的位移
    private var morphKey: String {
        reduceMotion ? TrendMath.morphID + "-fade" : TrendMath.morphID
    }

    var body: some View {
        ZStack {
            PageBackgroundFill()

            LinearGradient(
                colors: [Brand.color.opacity(0.10), .clear],
                startPoint: .top,
                endPoint: .center
            )
            .allowsHitTesting(false)

            content
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Paper.hairline, lineWidth: 0.75)
        }
        .shadow(color: .black.opacity(0.16), radius: 22, y: 8)
        // 整张详情就是那张卡片本人：从卡片的位置/尺寸长到整屏
        .matchedGeometryEffect(id: morphKey, in: namespace)
        .offset(y: pull)
        .simultaneousGesture(pullDown)
        .onAppear(perform: enter)
        .accessibilityElement(children: .contain)
    }

    // MARK: 内容

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule()
                .fill(Ink.secondary.opacity(0.28))
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
                .accessibilityHidden(true)

            HStack(alignment: .center, spacing: 8) {
                Text("收入趋势")
                    .font(.system(.title, design: .default, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 8)

                Button {
                    Haptics.tap()
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.primary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.primary.opacity(0.07)))
                        .contentShape(Circle())
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel("收起收入趋势")
            }
            .padding(.top, 8)

            periodSwitch
                .padding(.top, 16)

            VStack(alignment: .leading, spacing: 5) {
                Text(headlineLabel)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)

                TrendAmount(value: headline, still: still)

                deltaLine
                    .padding(.top, 2)
            }
            .padding(.top, 20)

            TrendBarChart(
                points: points,
                selected: selected,
                rise: rise,
                still: still,
                onPick: pick
            )
            .frame(minHeight: 240, maxHeight: .infinity)
            .padding(.top, 20)

            Text("按住图表横滑看每个月，往下拖收起。")
                .font(.caption)
                .foregroundStyle(Ink.tertiary)
                .padding(.top, 12)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var periodSwitch: some View {
        HStack(spacing: 4) {
            ForEach(TrendPeriod.allCases) { item in
                Button {
                    select(item)
                } label: {
                    Text(item.rawValue)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(
                            period == item ? Color(uiColor: .systemBackground) : Ink.secondary
                        )
                        .padding(.horizontal, 16)
                        .frame(height: 32)
                        .background {
                            if period == item {
                                Capsule()
                                    .fill(Color.primary)
                                    .matchedGeometryEffect(id: "trend.period", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(period == item ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var deltaLine: some View {
        HStack(spacing: 5) {
            if let delta {
                Image(systemName: delta.up ? "arrow.up.right" : "arrow.down.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(delta.up ? Brand.color : Ink.secondary)

                Text(delta.text)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("上个月没有收入记录，比不了。")
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct Delta {
        var up: Bool
        var text: String
    }

    /// 涨跌：比的是「正在看的那柱」和它前一个月；没选时比最近两个月
    private var delta: Delta? {
        let index = selected ?? points.count - 1
        guard points.indices.contains(index), index > 0 else { return nil }
        let current = points[index]
        let previous = points[index - 1]
        guard previous.amount > 0.005 else { return nil }

        let change = current.amount - previous.amount
        if abs(change) < 0.005 {
            return Delta(up: true, text: "和\(previous.label)持平")
        }
        let percent = abs(change) / previous.amount * 100
        let percentText = percent >= 100
            ? "\(Int(percent.rounded()))%"
            : String(format: "%.1f%%", percent)
        let text = "比\(previous.label)\(change > 0 ? "多" : "少") "
            + Privacy.money(abs(change)) + " · " + (change > 0 ? "涨 " : "降 ") + percentText
        return Delta(up: change > 0, text: text)
    }

    // MARK: 手势

    /// 横滑选月份：每过一柱轻震一下。
    /// 松手不立刻跳回合计：先留着这一柱 1.4 秒让人看清（Apple Health 那种手感），再淡回合计。
    private func pick(_ index: Int?) {
        guard let index else {
            releaseToken += 1
            let mine = releaseToken
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1400))
                guard mine == releaseToken else { return }
                withAnimation(Motion.snappy(reduceMotion)) { selected = nil }
            }
            return
        }

        // 手指还按着：本次拖动作废上一次的回落
        releaseToken += 1
        guard index != selected else { return }
        Haptics.tap()
        withAnimation(Motion.snappy(reduceMotion)) { selected = index }
    }

    /// 下滑收回：纵向为主、拖得够远或甩得够快才收
    private var pullDown: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard value.translation.height > 0,
                      value.translation.height > abs(value.translation.width) * 1.2 else { return }
                pull = value.translation.height
            }
            .onEnded { value in
                let far = value.translation.height > 110
                let fling = value.predictedEndTranslation.height > 220
                    && value.translation.height > 40
                if far || fling {
                    onClose()
                } else {
                    withAnimation(Motion.snappy(reduceMotion)) { pull = 0 }
                }
            }
    }

    // MARK: 动画

    private func enter() {
        replayRise()
    }

    /// 柱子从 0 升起：先无声归零（不插值），再让每根柱按自己的 40ms 错峰升上去
    private func replayRise() {
        if still {
            rise = 1
            return
        }
        riseToken += 1
        let mine = riseToken
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { rise = 0 }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(40))
            guard mine == riseToken else { return }
            rise = 1
        }
    }

    private func select(_ new: TrendPeriod) {
        guard new != period else { return }
        Haptics.tap()
        withAnimation(Motion.snappy(reduceMotion)) {
            period = new
            selected = nil
        }
        replayRise()
    }
}

// MARK: - 顶部大数字（小数位 40% 透明）

private struct TrendAmount: View {
    let value: Double
    let still: Bool

    var body: some View {
        let parts = SplitMoney(value)

        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(parts.whole)
            Text(parts.fraction)
                .opacity(0.4)
        }
        .font(.system(size: 40, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(Color.primary)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .contentTransition(still ? .identity : .numericText(value: value))
        .animation(still ? nil : Motion.spring, value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Privacy.money(value))
    }
}

// MARK: - 柱状图

/// 按月收入的柱子：从 0 升起（每根晚 40ms），手指横滑时当前柱全亮、其他淡 30%，
/// 柱顶浮一个气泡写明月份和金额。减弱动效时柱子直接到位、选中也不淡出。
struct TrendBarChart: View {
    let points: [TrendPoint]
    let selected: Int?
    let rise: CGFloat
    let still: Bool
    let onPick: (Int?) -> Void

    private var count: Int { max(points.count, 1) }
    private var compact: Bool { points.count > 6 }

    private let labelHeight: CGFloat = 18
    private let labelGap: CGFloat = 6

    private var reserved: CGFloat { labelHeight + labelGap }

    var body: some View {
        GeometryReader { geo in
            let gap: CGFloat = compact ? 5 : 12
            let column = max(0, (geo.size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            let maxValue = max(points.map(\.amount).max() ?? 0, 1)
            let chartHeight = max(24, geo.size.height - reserved)

            ZStack(alignment: .bottomLeading) {
                Rectangle()
                    .fill(Paper.hairline)
                    .frame(height: 0.5)
                    .padding(.bottom, reserved)

                HStack(alignment: .bottom, spacing: gap) {
                    ForEach(Array(points.enumerated()), id: \.element.id) { index, point in
                        columnView(
                            index: index,
                            point: point,
                            column: column,
                            maxValue: maxValue,
                            chartHeight: chartHeight
                        )
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)

                if let selected, points.indices.contains(selected) {
                    bubble(
                        point: points[selected],
                        index: selected,
                        column: column,
                        gap: gap,
                        maxValue: maxValue,
                        chartHeight: chartHeight,
                        size: geo.size
                    )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottomLeading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        // 竖着拖（要收回卡片）时不抢选中
                        guard abs(value.translation.width) + 3 >= abs(value.translation.height) else {
                            return
                        }
                        let step = column + gap
                        guard step > 0, !points.isEmpty else { return }
                        let raw = Int((value.location.x / step).rounded(.down))
                        onPick(min(max(raw, 0), points.count - 1))
                    }
                    .onEnded { _ in onPick(nil) }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "\(points.count) 个月的收入柱状图，最高 \(Privacy.money(points.map(\.amount).max() ?? 0))"
            )
        }
    }

    private func barHeight(_ amount: Double, maxValue: Double, chartHeight: CGFloat) -> CGFloat {
        let ratio = max(0, amount / maxValue)
        return max(3, chartHeight * ratio * (still ? 1 : rise))
    }

    private func columnView(
        index: Int,
        point: TrendPoint,
        column: CGFloat,
        maxValue: Double,
        chartHeight: CGFloat
    ) -> some View {
        let lit = selected == nil || selected == index
        let highlighted = selected == index

        return VStack(spacing: 0) {
            Spacer(minLength: 0)

            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Brand.color.opacity(lit ? 1 : 0.7))
                .frame(width: column, height: barHeight(point.amount, maxValue: maxValue, chartHeight: chartHeight))
                .animation(still ? nil : Motion.snappy.delay(Double(index) * 0.04), value: rise)
                .animation(still ? nil : Motion.morph, value: lit)

            Text(compact ? point.shortLabel : point.label)
                .font(.caption2.weight(highlighted ? .semibold : .medium))
                .monospacedDigit()
                .foregroundStyle(highlighted ? Color.primary : Ink.tertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, labelGap)
                .frame(height: reserved, alignment: .top)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private func bubble(
        point: TrendPoint,
        index: Int,
        column: CGFloat,
        gap: CGFloat,
        maxValue: Double,
        chartHeight: CGFloat,
        size: CGSize
    ) -> some View {
        let barHeight = barHeight(point.amount, maxValue: maxValue, chartHeight: chartHeight)
        let centerX = (column + gap) * CGFloat(index) + column / 2
        let topY = size.height - reserved - barHeight

        return VStack(spacing: 1) {
            Text(point.label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color(uiColor: .systemBackground).opacity(0.7))
            Text(Privacy.money(point.amount))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Color(uiColor: .systemBackground))
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.primary, in: Capsule())
        .position(x: min(max(centerX, 52), size.width - 52), y: max(topY - 26, 22))
        .animation(still ? nil : Motion.snappy, value: selected)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
