import SwiftUI

// MARK: - Today 纵向节奏（V1 统一）

/// 今天页统一的页面内距、卡片内距和卡间距：首屏两个焦点与下沉卡片共用一套数值。
enum TodayLayout {
    /// 卡片与卡片之间（= 全 App 统一的 Radius.gap 12）
    static let gap: CGFloat = Radius.gap
    /// 卡片左右内距
    static let paddingH: CGFloat = 16
    /// 单块卡片的上下内距
    static let paddingV: CGFloat = 14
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    /// 拖拽过程中那一瞬的折角进度；松手后回到「藏 = 折起 / 显 = 摊平」
    @State private var dragFold: CGFloat?

    /// 藏着的卡就是折起来的卡：眼睛点一下、或把角拖过一半，都是同一个状态
    private var foldProgress: CGFloat {
        dragFold ?? (amountHidden ? 1 : 0)
    }

    /// 拖角那一下：省电档不插值，减弱动效只淡入
    private var dragAnimation: Animation? {
        reduceMotion || !quality.animates ? Motion.fade : Motion.snappy
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(isToday ? "今日收款" : "当日收款")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)

                // 金额和 •••• 上下叠着滚（宽度不跳）；眼睛就在金额右边，
                // 不再浮在卡片右上角（折角还能拖，两个入口同一个开关）
                HStack(alignment: .center, spacing: 4) {
                    PrivacyAmountText(value: income, font: .largeTitle.weight(.semibold))

                    Spacer(minLength: 4)

                    PrivacyEyeButton()
                }

                // 卡里那一小颗「本月增减」胶囊：中性底，方向只靠箭头，不染绿也不上红
                MonthDeltaPill(text: monthCaption)

                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .contain)

            Rectangle()
                .fill(Paper.hairline)
                .frame(height: 0.5)

            HStack(alignment: .firstTextBaseline) {
                Text("当日支出")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                Spacer(minLength: 8)
                PrivacyAmountText(
                    value: expense,
                    isExpense: true,
                    font: .subheadline,
                    weight: .medium,
                    muted: true
                )
            }
        }
        .padding(.horizontal, 16)
        // 收起卡角时把内容往下让一点：折过来的纸角不压在「今日收款」这几个字上
        .padding(.top, 14 + 22 * min(max(foldProgress, 0), 1))
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        // 强玻璃 + 陀螺仪高光（高光在玻璃之上、内容之下；精简/省电档自动关掉）
        .heroCard()
        // 折角只在卡片自己的圆角里翻，不甩到卡外
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(alignment: .topLeading) {
            FoldCorner(progress: foldProgress)
                .animation(reduceMotion ? Motion.fade : Motion.snappy, value: foldProgress)
        }
        // 左上角这一小块专门接拖拽：往下右拖折角、往左上拖摊平
        .overlay(alignment: .topLeading) {
            Color.clear
                .frame(width: 58, height: 58)
                .contentShape(Rectangle())
                .highPriorityGesture(foldGesture)
                .accessibilityHidden(true)
        }
        .accessibilityAction(named: amountHidden ? "显示收款金额" : "隐藏收款金额") {
            Haptics.tap()
            withAnimation(reduceMotion ? Motion.fade : Motion.snappy) {
                onSetHidden(!amountHidden)
            }
        }
    }

    private var foldGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let base = dragFold ?? (amountHidden ? 1 : 0)
                let travel = (value.translation.width + value.translation.height) / 2
                dragFold = min(max(base + travel / 52, 0), 1)
            }
            .onEnded { _ in
                let shouldFold = (dragFold ?? 0) > 0.5
                withAnimation(dragAnimation) {
                    dragFold = nil
                    onSetHidden(shouldFold)
                }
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
        .background(Color.primary.opacity(0.06), in: Capsule(style: .continuous))
        .overlay(Capsule(style: .continuous).strokeBorder(Paper.hairline, lineWidth: 0.75))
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
        HStack(spacing: 10) {
            Button {
                Haptics.tap()
                onIncome()
            } label: {
                Label("记收入", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassCapsule(tint: Brand.color, fullWidth: true))
            .accessibilityHint("开一张新的收款单")

            Button {
                Haptics.tap()
                onExpense()
            } label: {
                Label("记支出", systemImage: "minus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassCapsule(fullWidth: true))
            .accessibilityHint("开一张新的支出单")
        }
    }
}
