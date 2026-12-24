import SwiftUI

/// 周一起始的 7 格周条带：今日标记、选中反白、状态点、上下周 ±7 天
struct WeekStrip: View {
    @Environment(\.limber) private var limber
    @Namespace private var activeDay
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
    var allowReselect = false

    /// 辅助功能字号里七格宽度不够同时放「周几 + 日号」，只留日号（周几在无障碍标签里）
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 选中黑块：全周条只有一颗，选中日变了它滑过去
    @Environment(\.colorScheme) private var scheme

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
                        .frame(width: 44, height: 44)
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
                        .frame(width: 44, height: 44)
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
                            .padding(.horizontal, 8)
                            .frame(height: 28)
                            .background(Capsule().fill(Color.primary.opacity(0.07)))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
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
            .animation(reduceMotion ? nil : limber.selection, value: selected)
        }
        .padding(.vertical, 4)
    }

    private func dayCell(_ day: Date) -> some View {
        let isSelected = WeekMath.sameDay(day, selected)
        let isToday = calendar.isDateInToday(day)

        return Button {
            guard !isSelected || allowReselect else { return }
            Haptics.tap()
            selected = calendar.startOfDay(for: day)
        } label: {
            VStack(spacing: 4) {
                // 大字号下省掉周几，把整格的高度让给日号
                if !compact {
                    Text(WeekMath.weekdayLetter(day))
                        .font(.caption2)
                        .foregroundStyle(isSelected ? Brand.foreground(for: scheme) : Ink.secondary)
                }

                Text("\(calendar.component(.day, from: day))")
                    .font(.subheadline.monospacedDigit())
                    .fontWeight(isToday ? .semibold : .regular)
                    .foregroundStyle(isSelected ? Brand.foreground(for: scheme) : ThemePalette.of(scheme).textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                if let progress {
                    if let state = progress(day), state.total > 0 {
                        DayProgressRing(done: state.done, total: state.total, selected: isSelected, isToday: isToday)
                            .frame(height: 16)
                    } else {
                        Color.clear.frame(height: 16)
                    }
                } else if value != nil && Privacy.isHidden {
                    Capsule().fill(Color.secondary.opacity(0.35)).frame(width: 3, height: 6)
                        .frame(height: 11, alignment: .bottom)
                } else if let value {
                    let weekMax = max(days.map(value).max() ?? 0, 1)
                    Capsule()
                        .fill(isSelected ? Brand.foreground(for: scheme) : Color.secondary.opacity(0.35))
                        .frame(width: 3, height: max(3, 11 * (value(day) / weekMax)))
                        .frame(height: 11, alignment: .bottom)
                        .opacity(value(day) > 0 ? 1 : 0.35)
                } else if isToday {
                    // 今天：一个小绿点（全 App 只这一处绿点；选中时反色，仍然是一个圆点）
                    Circle()
                        .fill(isSelected ? Brand.foreground(for: scheme) : Brand.tint(for: scheme))
                        .frame(width: 4, height: 4)
                } else if isMarked(day) {
                    Circle()
                        .fill(isSelected ? Brand.foreground(for: scheme) : Color.secondary)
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
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Brand.tint(for: scheme))
                        .matchedGeometryEffect(id: "week-selection", in: activeDay)
                        .allowsHitTesting(false)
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
        if value != nil && Privacy.isHidden {
            parts.append("金额已隐藏")
        } else if let value, value(day) > 0 {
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
        Haptics.tap()
        selected = calendar.startOfDay(for: next)
    }
}

/// 七根柱：本周每天的收入体量，选中日反色；带一条基线，避免看起来像漂浮的色块
struct WeekBars: View {
    @Environment(\.limber) private var limber
    @Binding var selected: Date
    /// 柱子最高多高：今天页降权时用 20，默认 30
    var barHeight: CGFloat = 30
    var paperHero = false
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
                let height: CGFloat = Privacy.isHidden ? barHeight * 0.28 : (amount > 0 && scaled.isFinite ? max(6, barHeight * scaled) : 4)
                let fill: Color = paperHero
                    ? (isSelected ? Brand.color : Color.white.opacity(0.19))
                    : (isSelected ? Brand.color : Color.secondary.opacity(0.30))

                Button {
                    selected = calendar.startOfDay(for: day)
                } label: {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Capsule()
                            .fill(fill)
                            .frame(width: paperHero ? 24 : 10, height: height)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: barHeight, alignment: .bottom)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel("周\(WeekMath.weekdayLetter(day))，\(Privacy.isHidden ? "金额已隐藏" : (amount > 0 ? Privacy.money(amount) : "没有收款"))")
            }
        }
        .frame(height: barHeight)
        .padding(.top, 8)
        // 换周 / 换日时柱高和颜色逐根增减，不直接跳
        .animation(reduceMotion ? nil : limber.selection, value: selected)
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
        if selected { return Brand.onColor.opacity(0.38) }
        return isToday ? Brand.color.opacity(0.24) : Color.secondary.opacity(0.20)
    }

    private var fillColor: Color {
        selected ? Brand.onColor : Brand.color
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
    var showDate = true
    var onEdit: (() -> Void)? = nil
    let onToggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            Button(action: onToggle) {
                CheckCircle(isDone: todo.isDone, tone: todo.checkTone, size: 21)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text((todo.isDone ? "标为未完成，" : "完成，") + todo.title))
            Button { onEdit?() } label: {
                HStack {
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

                    if showDate, let due = todo.dueDate {
                        Text(due.dayTitle + due.timeSuffix)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(Ink.secondary)
                    }
                }

                Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .multilineTextAlignment(.leading)
                .contentShape(Rectangle())
                .opacity(todo.isDone ? 0.6 : 1)
            }
            .buttonStyle(.plain)
            .disabled(onEdit == nil)
        }
        .animation(Motion.rows(reduceMotion), value: todo.isDone)
    }
}
