import SwiftUI

// MARK: - Today 纵向节奏（V1 统一）

/// 今天页统一的页面内距、卡片内距和卡间距：首屏两个焦点与下沉卡片共用一套数值。
enum TodayLayout {
    /// 卡片与卡片之间（模块间距）
    static let gap: CGFloat = SodaSpacing.module
    /// 卡片左右内距
    static let paddingH: CGFloat = SodaSpacing.cardPadding
    /// 单块卡片的上下内距
    static let paddingV: CGFloat = SodaSpacing.cardPadding
}

// MARK: - 今天页上半截
//
// 从 TodayView 拆出来：周条卡、日期那一行、收款大卡、晨报小卡。
// 版式、留白、折角手势、无障碍动作全部原样，只把「读哪份数据」换成参数。

/// 周条卡（七格周条 + 七根收入柱）。
/// V1：保留全部功能（换周 / 选日 / 收款柱），但不再套玻璃卡，直接落在页面底上，
/// 柱子高度和格高各收一档——把首屏的视觉重量让给收款主卡和今日待办。
struct TodayWeekCard: View {
    @Binding var selected: Date
    let isMarked: (Date) -> Bool
    let income: (Date) -> Double

    var body: some View {
        VStack(spacing: 0) {
            WeekStrip(selected: $selected, isMarked: isMarked, dayHeight: 50)
            WeekBars(selected: $selected, barHeight: 20) { income($0) }
        }
        .frame(maxWidth: .infinity)
    }
}

/// 周条下面那行日期（12月13日 · 周日）
struct TodayDayCaption: View {
    let date: Date

    var body: some View {
        Text(date.fullDayText)
            .font(.caption.weight(.medium))
            .foregroundStyle(Ink.secondary)
            .padding(.horizontal, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - 收款大卡

/// 收款大卡：今日收款、藏金额的折角、当日支出。
/// 藏/显金额由外面（`Privacy`）持有，这里只把动作转出去，状态还是同一个开关。
struct TodayHeroCard: View {
    let income: Double
    let expense: Double
    let isToday: Bool
    let amountHidden: Bool
    /// 已经算好的那句副文（涨跌 / 空说明 / 藏金额提示）
    let subtitle: String
    /// 本月收款与上月的比较（在 TodayView 里排好的一句话；藏金额时只说幅度）
    let monthCaption: String
    let onSetHidden: (Bool) -> Void
    @Binding var selected: Date
    let isMarked: (Date) -> Bool
    let weeklyIncome: (Date) -> Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(Color(rgb: ThemeAccent.shared.hexes.dark)).frame(width: 7, height: 7).accessibilityHidden(true)
                Text(isToday ? "今日实收" : "当日实收")
                    .font(.subheadline.weight(.medium))
                Spacer(minLength: 4)
                PrivacyEyeButton(inkOverride: .white.opacity(0.76))
            }
            .foregroundStyle(Color.white.opacity(0.74))
            PrivacyAmountText(value: income, font: PaperType.number, inkOverride: .white)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 28) { cashBreakdown }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) { cashBreakdown }
            }
            .padding(.vertical, 6)
            // Keep useful comparisons; don't repeat the zero directly below the amount.
            if amountHidden || income > 0 {
                Text(subtitle).font(.caption).foregroundStyle(Color.white.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !amountHidden && monthCaption.hasPrefix("本月比上月") {
                Text(monthCaption).font(.caption).foregroundStyle(Color.white.opacity(0.72))
            }

            PaperWeekSelector(selected: $selected, isMarked: isMarked, income: weeklyIncome)
        }
        .padding(.horizontal, SodaSpacing.pageMargin).padding(.vertical, SodaSpacing.keyCardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroCard()
        .accessibilityAction(named: amountHidden ? "显示收款金额" : "隐藏收款金额") {
            Haptics.tap()
            onSetHidden(!amountHidden)
        }
    }

    @ViewBuilder private var cashBreakdown: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("支出").font(.caption).foregroundStyle(Color.white.opacity(0.72))
            PrivacyAmountText(value: expense, font: .subheadline, weight: .medium, inkOverride: .white)
        }
        VStack(alignment: .leading, spacing: 4) {
            Text("结余").font(.caption).foregroundStyle(Color.white.opacity(0.72))
            PrivacyAmountText(value: income - expense, font: .subheadline, weight: .semibold, inkOverride: .white)
        }
    }
}

// MARK: - 晨报小卡

/// 「今日晨报」小卡：一句话说清今天，点开就是助手。
/// 播报入口已经搬到侧边栏（小工具那一组下面一行），这张卡恢复成原样、不留空位。
struct TodayMorningCard: View {
    let isToday: Bool
    let line: String
    let onOpen: () -> Void

    var body: some View {
        BentoStatCard(
            label: isToday ? "今日晨报" : "这天的情况",
            sentence: line,
            icon: "sun.horizon",
            accessory: "sparkles"
        ) {
            Haptics.tap()
            onOpen()
        }
    }
}

// MARK: - 本月增减小胶囊

/// 收款大卡里那一小颗「本月比上月 ↑ 12%」。
/// 中性底 + 中性字：金额和涨跌都用颜色说话的话，一张卡会同时出现绿、橙、黑三种语气；
/// 这里只让箭头交代方向，数字用等宽。
struct MonthDeltaPill: View {
    let text: String

    private var icon: String {
        if text.contains("↑") { return "arrow.up.right" }
        if text.contains("↓") { return "arrow.down.right" }
        return "equal"
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .accessibilityHidden(true)

            Text(text)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .foregroundStyle(Ink.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color(uiColor: .tertiarySystemFill), in: Capsule(style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

// MARK: - 卡下双胶囊（记收入 / 记支出）

/// 收款大卡下面的两个动作。主操作是「记收入」，用品牌绿玻璃胶囊；
/// 「记支出」同尺寸中性玻璃胶囊，不做第二颗绿。
struct TodayHeroActions: View {
    let onIncome: () -> Void
    let onExpense: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.tap()
                onIncome()
            } label: {
                Label("记收入", systemImage: "plus")
                    .font(PaperType.action)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassCapsule(tint: Brand.color, fullWidth: true))
            .accessibilityHint("开一张新的收款单")

            Button {
                Haptics.tap()
                onExpense()
            } label: {
                Label("记支出", systemImage: "minus")
                    .font(PaperType.action)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassCapsule(fullWidth: true))
            .accessibilityHint("开一张新的支出单")
        }
    }
}


// MARK: Paper weekly chart — a single accessible date selector
private struct PaperWeekSelector: View {
    @Binding var selected: Date
    let isMarked: (Date) -> Bool
    let income: (Date) -> Double
    @Environment(\.dynamicTypeSize) private var typeSize
    private let calendar = Calendar.current
    private var accent: Color { Color(rgb: ThemeAccent.shared.hexes.dark) }
    private var days: [Date] { WeekMath.days(inWeekOf: selected, calendar: calendar) }
    private func shift(_ delta: Int) {
        if let date = calendar.date(byAdding: .day, value: delta, to: selected) { selected = calendar.startOfDay(for: date) }
    }
    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Button { shift(-7) } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel("上一周")
                Spacer(minLength: 0)
                Text(WeekMath.weekTitle(selected)).font(.caption).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Button { shift(7) } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel("下一周")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.white.opacity(0.78))
            let peak = max(days.map(income).filter { $0.isFinite }.max() ?? 0, 1)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(days, id: \.self) { day in
                    let isSelected = calendar.isDate(day, inSameDayAs: selected)
                    let amount = income(day)
                    let hidden = Privacy.isHidden
                    let height: CGFloat = hidden ? 12 : (amount.isFinite && amount > 0 ? max(5, 34 * CGFloat(min(amount / peak, 1))) : 4)
                    Button {
                        selected = calendar.startOfDay(for: day)
                    } label: {
                        VStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 7).fill(isSelected ? accent : Color.white.opacity(0.18))
                                .frame(height: height)
                                .frame(maxWidth: 32)
                                .frame(height: 34, alignment: .bottom)
                            if !typeSize.isAccessibilitySize {
                                Text(WeekMath.weekdayLetter(day)).font(.caption2)
                            }
                            Text("\(calendar.component(.day, from: day))").font(.caption.weight(isSelected ? .bold : .regular))
                                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                            Circle().fill(isMarked(day) ? (isSelected ? accent : Color.white.opacity(0.65)) : Color.clear)
                                .frame(width: 4, height: 4)
                        }
                        .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.72))
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(day.shortDay)，周\(WeekMath.weekdayLetter(day))，\(hidden ? "金额已隐藏" : Privacy.money(amount))")
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
            if !calendar.isDateInToday(selected) {
                Button("回到今天") { selected = calendar.startOfDay(for: .now) }
                    .font(.caption.weight(.semibold)).foregroundStyle(accent)
                    .frame(minHeight: 44)
                    .buttonStyle(.plain)
            }
        }
    }
}
