import SwiftUI

/// 周一起始的 7 格周条带：今日标记、选中反白、状态点、上下周 ±7 天
struct WeekStrip: View {
    @Binding var selected: Date
    var isMarked: (Date) -> Bool = { _ in false }
    /// 传了金额就把小胶囊柱画在日期下面，否则画状态点
    var value: ((Date) -> Double)? = nil
    /// 传了每天待办的完成情况，就把小状态点换成完成进度环（今天那格加粗、高亮）
    var progress: ((Date) -> DayProgress?)? = nil
    /// 显示在条带上方的小标题（默认显示周区间）
    var caption: String? = nil
    /// 每一天那一格的最小高度：今天页把周条降权时用 50，默认 58（待办页保持原样）
    var dayHeight: CGFloat = 58

    /// 辅助功能字号里七格宽度不够同时放「周几 + 日号」，只留日号（周几在无障碍标签里）
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 选中黑块：全周条只有一颗，选中日变了它滑过去
    @Namespace private var dayPill

    private let calendar = Calendar.current

    private var compact: Bool { typeSize.isAccessibilitySize }

    private var days: [Date] { WeekMath.days(inWeekOf: selected, calendar: calendar) }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                Button {
                    shift(-7)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.footnote.weight(.semibold))
                        .frame(width: 44, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressScale)
                .foregroundStyle(Ink.secondary)
                .accessibilityLabel("上一周")

                Spacer(minLength: 0)

                Text(caption ?? WeekMath.weekTitle(selected))
                    .font(.caption)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(compact ? 0.45 : 0.7)
                    .foregroundStyle(Ink.secondary)

                Spacer(minLength: 0)

                Button {
                    shift(7)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .frame(width: 44, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressScale)
                .foregroundStyle(Ink.secondary)
                .accessibilityLabel("下一周")

                // 翻远了能一按回来：以前只能一周一周点回去
                if !calendar.isDateInToday(selected) {
                    Button {
                        Haptics.tap()
                        selected = calendar.startOfDay(for: .now)
                    } label: {
                        Text("今天")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 9)
                            .frame(height: 28)
                            .background(Capsule().fill(Color.primary.opacity(0.07)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.pressScale)
                    .foregroundStyle(Ink.secondary)
                    .accessibilityLabel("回到今天")
                }
            }

            HStack(spacing: 2) {
                ForEach(days, id: \.self) { day in
                    dayCell(day)
                }
            }
            // 日期数字、周几的颜色跟着选中块一起渐变
            .animation(Motion.slide(reduceMotion), value: selected)
        }
        .padding(.vertical, 4)
    }

    private func dayCell(_ day: Date) -> some View {
        let isSelected = WeekMath.sameDay(day, selected)
        let isToday = calendar.isDateInToday(day)

        return Button {
            selected = calendar.startOfDay(for: day)
        } label: {
            VStack(spacing: 4) {
                // 大字号下省掉周几，把整格的高度让给日号
                if !compact {
                    Text(WeekMath.weekdayLetter(day))
                        .font(.caption2)
                        .foregroundStyle(isSelected ? Color(.systemBackground) : Ink.secondary)
                }

                Text("\(calendar.component(.day, from: day))")
                    .font(.subheadline.monospacedDigit())
                    .fontWeight(isToday ? .semibold : .regular)
                    .foregroundStyle(isSelected ? Color(.systemBackground) : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                if let progress {
                    // 每天一颗小进度环：待办里做完的比例，今天那格加粗并用品牌绿
                    DayProgressRing(
                        done: progress(day)?.done ?? 0,
                        total: progress(day)?.total ?? 0,
                        selected: isSelected,
                        isToday: isToday
                    )
                    .frame(height: 12)
                } else if let value {
                    let weekMax = max(days.map(value).max() ?? 0, 1)
                    Capsule()
                        .fill(isSelected ? Color(.systemBackground) : Color.secondary.opacity(0.35))
                        .frame(width: 3, height: max(3, 11 * (value(day) / weekMax)))
                        .frame(height: 11, alignment: .bottom)
                        .opacity(value(day) > 0 ? 1 : 0.35)
                } else if isToday {
                    // 今天：一个小绿点（全 App 只这一处绿点；选中时反色，仍然是一个圆点）
                    Circle()
                        .fill(isSelected ? Color(.systemBackground) : Brand.color)
                        .frame(width: 4, height: 4)
                } else if isMarked(day) {
                    Circle()
                        .fill(isSelected ? Color(.systemBackground) : Color.secondary)
                        .frame(width: 4, height: 4)
                } else {
                    // 占位：有没有标记都不改变格高
                    Color.clear.frame(width: 4, height: 4)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: dayHeight)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                        .fill(Color.primary)
                        .matchedGeometryEffect(id: "week.day.pill", in: dayPill)
                }
            }
            .overlay {
                // 今天只用下面那个小圆点标识，不再额外套一圈绿框
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(accessibilityLabel(day, isSelected: isSelected, isToday: isToday))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func accessibilityLabel(_ day: Date, isSelected: Bool, isToday: Bool) -> String {
        var parts = [day.shortDay, "周" + WeekMath.weekdayLetter(day)]
        if isToday { parts.append("今天") }
        if isSelected { parts.append("已选中") }
        if let value, value(day) > 0 {
            parts.append("收款 " + Privacy.money(value(day)))
        } else if let progress, let p = progress(day), p.total > 0 {
            parts.append("完成 \(p.done) / \(p.total)")
        } else if isMarked(day) {
            parts.append("有安排")
        }
        return parts.joined(separator: "，")
    }

    private func shift(_ delta: Int) {
        guard let next = calendar.date(byAdding: .day, value: delta, to: selected) else { return }
        selected = calendar.startOfDay(for: next)
    }
}

/// 七根柱：本周每天的收入体量，选中日反色；带一条基线，避免看起来像漂浮的色块
struct WeekBars: View {
    @Binding var selected: Date
    /// 柱子最高多高：今天页降权时用 20，默认 30
    var barHeight: CGFloat = 30
    var value: (Date) -> Double

    private let calendar = Calendar.current

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var days: [Date] { WeekMath.days(inWeekOf: selected, calendar: calendar) }
    private var maxValue: Double { max(days.map(value).max() ?? 0, 1) }

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(days, id: \.self) { day in
                let amount = value(day)
                let isSelected = WeekMath.sameDay(day, selected)
                let ratio = amount / maxValue
                // 平方根缩放：本周最大额会比其他天大 5 倍，线性缩放会把小额压成看不见的细线
                let scaled = amount > 0 ? sqrt(ratio) : 0
                // 没进账的日子不画空心点：给一根 4pt 的浅灰柱，基线看着才连续
                let height: CGFloat = amount > 0 ? max(6, barHeight * scaled) : 4
                let fill: Color = amount > 0
                    ? (isSelected ? Color.primary : Color.secondary.opacity(0.30))
                    : Color.secondary.opacity(isSelected ? 0.45 : 0.22)

                Button {
                    selected = calendar.startOfDay(for: day)
                } label: {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Capsule()
                            .fill(fill)
                            .frame(width: 10, height: height)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: barHeight, alignment: .bottom)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel("周\(WeekMath.weekdayLetter(day))，\(amount > 0 ? Privacy.money(amount) : "没有收款")")
            }
        }
        .frame(height: barHeight)
        .padding(.top, 8)
        // 换周 / 换日时柱高和颜色逐根增减，不直接跳
        .animation(Motion.slide(reduceMotion), value: selected)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("本周收款柱状图")
    }
}

/// 一天待办的完成情况（周条小环用）
struct DayProgress: Equatable {
    var done: Int
    var total: Int

    var ratio: Double {
        total > 0 ? min(1, max(0, Double(done) / Double(total))) : 0
    }
}

/// 周条里那颗小进度环：底圈 + 从 12 点顺时针补满的品牌绿。
/// 今天那格大一号、线也粗一档；选中（黑胶囊）时反成底色，和日期数字一起反色。
/// 勾完一件待办，这里的比例跟着同一个弹簧填上去。
struct DayProgressRing: View {
    var done: Int
    var total: Int
    var selected: Bool
    var isToday: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var ratio: Double {
        total > 0 ? min(1, max(0, Double(done) / Double(total))) : 0
    }

    private var size: CGFloat { isToday ? 16 : 14 }
    private var line: CGFloat { isToday ? 2.5 : 2 }

    private var trackColor: Color {
        if selected { return Color(.systemBackground).opacity(0.30) }
        return isToday ? Brand.color.opacity(0.24) : Color.secondary.opacity(0.20)
    }

    private var fillColor: Color {
        selected ? Color(.systemBackground) : Brand.color
    }

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(trackColor, lineWidth: line)

            if ratio > 0 {
                Circle()
                    .inset(by: line / 2)
                    .trim(from: 0, to: ratio)
                    .stroke(fillColor, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: size, height: size)
        .animation(Motion.snappy(reduceMotion), value: ratio)
        .accessibilityHidden(true)
    }
}

/// 一条日程/待办的紧凑标记，用在日历页
struct ScheduleRow: View {
    let todo: TodoItem
    let onToggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: 12) {
                CheckCircle(isDone: todo.isDone, tone: todo.checkTone, size: 21)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 3) {
                    Text(todo.title)
                        .font(.body)
                        .foregroundStyle(todo.isDone ? Ink.secondary : Color.primary)
                        .strikethrough(todo.isDone, color: Ink.secondary)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)

                    if !todo.detail.isEmpty {
                        Text(todo.detail)
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                    }

                    if let due = todo.dueDate {
                        Text(due.dayTitle + due.timeSuffix)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(Ink.secondary)
                    }
                }

                Spacer(minLength: 0)
            }
            // 完成的行沉到 50%，和待办页同一口径
            .opacity(todo.isDone ? 0.5 : 1)
            .animation(Motion.snappy(reduceMotion), value: todo.isDone)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressScale)
        .accessibilityElement(children: .combine)
        .accessibilityValue(todo.isDone ? "已完成" : "未完成")
        .accessibilityHint("双击切换完成状态")
    }
}
