import SwiftUI
import SwiftData
import UIKit

// MARK: - 三种分享样式

/// 分享卡片的三种样子：今日经营（深墨绿底白字）、今日待办（暖白底墨字）、
/// 下货提醒（暖白底 + 品牌绿点缀）。同一份数据，换的只是排版和配色。
enum ShareStyle: String, CaseIterable, Identifiable {
    case business, todo, delivery

    var id: String { rawValue }

    var title: String {
        switch self {
        case .business: "今日经营"
        case .todo: "今日待办"
        case .delivery: "下货提醒"
        }
    }

    /// 分段控件下面那一行说明
    var note: String {
        switch self {
        case .business: "墨绿光晕底白字：今天收了多少、花了多少、还有几笔没收。"
        case .todo: "暖白底墨字：今天要做的几件事和勾选状态。"
        case .delivery: "品牌绿点缀：今天要送的客户、货品、金额。"
        }
    }

    var icon: String {
        switch self {
        case .business: "chart.bar.fill"
        case .todo: "checklist"
        case .delivery: "shippingbox"
        }
    }
}

// MARK: - 卡片上的数据

/// 一张下货清单上的一行：只写客户称呼、货品、金额 —— 不带电话和地址。
struct DeliveryShareItem: Identifiable {
    let id = UUID()
    let name: String
    let items: String
    let amount: Double
    let status: String
    let tone: StatusTone
}

/// 三种卡片共用的一份数据，全部来自今天的账本 / 待办 / 配送
struct ShareStats {
    var date: Date = .now
    var income: Double = 0
    var expense: Double = 0
    var pendingCount: Int = 0
    var pendingAmount: Double = 0
    var todos: [TodoShareItem] = []
    var deliveries: [DeliveryShareItem] = []
}

// MARK: - 样式一：今日经营（墨绿光晕底白字）

/// 第 41 轮：从「深墨绿平铺」改成「墨绿光晕」——纯黑底 + 中央偏上一大团 #0E5A2E 的柔光，
/// 四边收成全黑，和壁纸里那张「墨绿光」是同一个调子。字仍是暖白，金额中性。
struct BusinessShareCard: View {
    let stats: ShareStats

    private let panel = Color.white.opacity(0.07)
    private let chalk = Color(rgb: 0xF2F7F3)
    private let quiet = Color(rgb: 0xB6CDC0)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("今日经营")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(chalk)

                Spacer(minLength: 16)

                Text(stats.date.fullDayText)
                    .font(.system(size: 17))
                    .foregroundStyle(quiet)
                    .monospacedDigit()
            }

            Text("今天收到")
                .font(.system(size: 18))
                .foregroundStyle(quiet)
                .padding(.top, 30)

            Text(Privacy.money(stats.income))
                .font(.system(size: 60, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(chalk)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.top, 6)

            HStack(spacing: 12) {
                column(title: "支出", value: Privacy.money(stats.expense), note: "今天付出去")
                column(title: "待收", value: "\(stats.pendingCount) 笔", note: Privacy.money(stats.pendingAmount) + " 没收")
            }
            .padding(.top, 28)

            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(height: 1)
                .padding(.top, 30)

            footer
                .padding(.top, 22)
        }
        .padding(.horizontal, 44)
        .padding(.vertical, 42)
        .frame(width: 700, alignment: .leading)
        .background { HaloBackdrop(rgb: 0x0E5A2E, alwaysDark: true) }
        .environment(\.colorScheme, .dark)
    }

    private func column(title: String, value: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(quiet)

            Text(value)
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(chalk)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Text(note)
                .font(.system(size: 14))
                .foregroundStyle(quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75)
        }
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "book.closed.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(rgb: 0x8FE3BB))

            Text(Soda.name)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(chalk)

            Spacer(minLength: 16)

            Text(stats.date.fileStamp.prefix(4) + "年" + stats.date.shortDay)
                .font(.system(size: 15))
                .foregroundStyle(quiet)
                .monospacedDigit()
        }
    }
}

// MARK: - 样式二：今日待办（暖白底墨字）

struct TodoShareCardStyle: View {
    let stats: ShareStats

    private let paper = Color(rgb: 0xFBF7EF)
    private let ink = Color(rgb: 0x1A1A1C)
    private let quiet = Color(rgb: 0x6B6558)
    private let line = Color(rgb: 0xE4DCCC)

    private let maxItems = 12
    private var items: [TodoShareItem] { Array(stats.todos.prefix(maxItems)) }
    private var doneCount: Int { stats.todos.filter { $0.isDone }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("今日待办")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(ink)

                Spacer(minLength: 16)

                Text(stats.date.shortDay)
                    .font(.system(size: 17))
                    .foregroundStyle(quiet)
                    .monospacedDigit()
            }

            Text(progressLine)
                .font(.system(size: 17))
                .foregroundStyle(quiet)
                .monospacedDigit()
                .padding(.top, 8)

            Rectangle()
                .fill(line)
                .frame(height: 1)
                .padding(.top, 22)

            VStack(spacing: 0) {
                if items.isEmpty {
                    Text("今天没有待办，清清爽爽。")
                        .font(.system(size: 20))
                        .foregroundStyle(quiet)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 26)
                }

                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 22))
                            .foregroundStyle(item.isDone ? Brand.light : quiet)
                            .padding(.top, 1)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title)
                                .font(.system(size: 22))
                                .foregroundStyle(item.isDone ? quiet : ink)
                                .strikethrough(item.isDone, color: quiet)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)

                            if let days = item.overdueDays {
                                Text("逾期 \(days) 天")
                                    .font(.system(size: 14))
                                    .foregroundStyle(quiet)
                            }
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 15)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(line).frame(height: 1)
                    }
                }

                if stats.todos.count > maxItems {
                    Text("… 还有 \(stats.todos.count - maxItems) 件")
                        .font(.system(size: 16))
                        .foregroundStyle(quiet)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 14)
                }
            }
            .padding(.top, 2)

            footer
                .padding(.top, 24)
        }
        .padding(.horizontal, 44)
        .padding(.vertical, 42)
        .frame(width: 700, alignment: .leading)
        .background(paper)
        .environment(\.colorScheme, .light)
    }

    private var progressLine: String {
        guard !stats.todos.isEmpty else { return "今天的清单" }
        return "完成 \(doneCount) / \(stats.todos.count) 件"
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "book.closed.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Brand.light)

            Text(Soda.name)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(ink)

            Spacer(minLength: 16)

            Text(stats.date.shortDay + " " + stats.date.weekdayShort)
                .font(.system(size: 15))
                .foregroundStyle(quiet)
                .monospacedDigit()
        }
    }
}

// MARK: - 样式三：下货提醒（品牌绿点缀）

struct DeliveryShareCard: View {
    let stats: ShareStats

    private let paper = Color(rgb: 0xFDFDFA)
    private let ink = Color(rgb: 0x1A1A1C)
    private let quiet = Color(rgb: 0x6B6558)
    private let line = Color(rgb: 0xE6EADF)

    private let maxItems = 10
    private var items: [DeliveryShareItem] { Array(stats.deliveries.prefix(maxItems)) }
    private var total: Double { stats.deliveries.reduce(0) { $0 + $1.amount } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 顶上一条绿：整张卡片的点缀色只出现在这里和图标、对勾上
            Rectangle()
                .fill(Brand.light)
                .frame(height: 6)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Brand.light)
                        .frame(width: 44, height: 44)
                        .background(Color(rgb: 0xE7F2EC), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("下货提醒")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(ink)

                        Text(stats.date.fullDayText + " · \(stats.deliveries.count) 单")
                            .font(.system(size: 15))
                            .foregroundStyle(quiet)
                            .monospacedDigit()
                    }

                    Spacer(minLength: 8)

                    VStack(alignment: .trailing, spacing: 3) {
                        Text("合计")
                            .font(.system(size: 13))
                            .foregroundStyle(quiet)

                        Text(Privacy.money(total))
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ink)
                    }
                }

                Rectangle()
                    .fill(line)
                    .frame(height: 1)
                    .padding(.top, 20)

                VStack(spacing: 0) {
                    if items.isEmpty {
                        Text("今天没有要送的货。")
                            .font(.system(size: 20))
                            .foregroundStyle(quiet)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 26)
                    }

                    ForEach(items) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.name)
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)

                                Text(item.items.isEmpty ? "货品没写" : item.items)
                                    .font(.system(size: 16))
                                    .foregroundStyle(quiet)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.leading)
                            }

                            Spacer(minLength: 12)

                            VStack(alignment: .trailing, spacing: 5) {
                                Text(Privacy.money(item.amount))
                                    .font(.system(size: 19, weight: .medium, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(ink)

                                Text(item.status)
                                    .font(.system(size: 13))
                                    .foregroundStyle(item.tone.ink)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(item.tone.fill, in: Capsule())
                            }
                        }
                        .padding(.vertical, 15)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(line).frame(height: 1)
                        }
                    }

                    if stats.deliveries.count > maxItems {
                        Text("… 还有 \(stats.deliveries.count - maxItems) 单")
                            .font(.system(size: 16))
                            .foregroundStyle(quiet)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 14)
                    }
                }
                .padding(.top, 2)

                footer
                    .padding(.top, 24)
            }
            .padding(.horizontal, 44)
            .padding(.top, 32)
            .padding(.bottom, 40)
        }
        .frame(width: 700, alignment: .leading)
        .background(paper)
        .environment(\.colorScheme, .light)
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "book.closed.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Brand.light)

            Text(Soda.name)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(ink)

            Spacer(minLength: 16)

            Text(stats.date.shortDay)
                .font(.system(size: 14))
                .foregroundStyle(quiet)
                .monospacedDigit()
        }
    }
}

// MARK: - 分享卡片页

/// 小工具里的「分享卡片」：三种样式挑一种，左边看真图，按按钮走系统分享。
/// 图片就是 `ImageRenderer` 渲出来的那张，预览和分享出去的一模一样。
struct ShareStudioTool: View {
    let onBack: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    @Query(sort: [SortDescriptor(\LedgerEntry.date, order: .reverse)]) private var entries: [LedgerEntry]
    @Query(sort: [SortDescriptor(\TodoItem.dueDate)]) private var todos: [TodoItem]
    @Query(sort: [SortDescriptor(\Delivery.orderedAt, order: .reverse)]) private var deliveries: [Delivery]

    @State private var style: ShareStyle = .business
    @State private var preview: UIImage?
    @State private var sharing: SharePayload?
    @State private var rendering = false

    private var stats: ShareStats { buildStats() }

    var body: some View {
        ToolPage(title: "分享卡片", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    stylePicker

                    previewCard

                    actionButtons

                    Text("卡片底下都带「\(Soda.name)」字标和日期，三张都不写客户电话和地址。图只在这台手机上生成，点分享才交给你选的 App。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(item: $sharing) { payload in
            ActivityShareSheet(items: [payload.image])
        }
        .task(id: style) {
            await regenerate()
        }
        .onChange(of: stats.signature) { _, _ in
            Task { await regenerate() }
        }
        // P1：藏/显金额一变就重出图，预览、导出、分享出去的都是同一张（不会留着旧明文）
        .onChange(of: Privacy.isHidden) { _, _ in
            Task { await regenerate() }
        }
    }

    // MARK: 样式选择

    private var stylePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("样式", selection: $style) {
                ForEach(ShareStyle.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("分享卡片样式")

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: style.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Brand.color)
                    .padding(.top, 2)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                Text(style.note)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light, radius: Radius.card)
    }

    // MARK: 真图预览

    private var previewCard: some View {
        VStack(spacing: 0) {
            if let preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                    }
                    .shadow(color: .black.opacity(scheme == .dark ? 0.45 : 0.14), radius: 16, y: 8)
                    .padding(12)
                    .transition(.opacity)
                    .accessibilityLabel("\(style.title)分享卡片预览")
            } else {
                VStack(spacing: 10) {
                    ProgressView()
                    Text(rendering ? "正在生成图片…" : "还没有图片")
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 320)
            }
        }
        .frame(maxWidth: .infinity)
        .background(Color.primary.opacity(scheme == .dark ? 0.06 : 0.04), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .animation(reduceMotion ? nil : Motion.fade, value: preview == nil)
    }

    // MARK: 按钮

    private var actionButtons: some View {
        VStack(spacing: 10) {
            Button {
                share()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.up")
                    Text("生成图片并分享")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.solidCapsule)
            .disabled(preview == nil)
            .opacity(preview == nil ? 0.45 : 1)
            .accessibilityLabel("生成图片并分享")

            Button {
                Task { await regenerate() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .font(.footnote.weight(.semibold))
                    Text("换到现在的最新数据")
                        .font(.footnote.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassCapsule)
        }
    }

    // MARK: 出图

    @ViewBuilder
    private var cardView: some View {
        switch style {
        case .business: BusinessShareCard(stats: stats)
        case .todo: TodoShareCardStyle(stats: stats)
        case .delivery: DeliveryShareCard(stats: stats)
        }
    }

    @MainActor
    private func regenerate() async {
        rendering = true
        let image = ImageExport.render(cardView, scale: 2.5)
        withAnimation(reduceMotion ? nil : Motion.fade) {
            preview = image
        }
        rendering = false
    }

    private func share() {
        guard let preview else {
            Haptics.warning()
            return
        }
        Haptics.tap()
        sharing = SharePayload(image: preview)
    }

    // MARK: 数据

    private func buildStats() -> ShareStats {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        var stats = ShareStats(date: .now)

        let todayEntries = entries.filter { calendar.isDate($0.date, inSameDayAs: today) }
        stats.income = todayEntries.filter { !$0.isExpense }.reduce(0) { $0 + $1.amount }
        stats.expense = todayEntries.filter { $0.isExpense }.reduce(0) { $0 + $1.amount }

        let pending = entries.filter { !$0.isExpense && !$0.isSettled }
        stats.pendingCount = pending.count
        stats.pendingAmount = pending.reduce(0) { $0 + $1.amount }

        // 今日待办：今天到期的 + 没写日子还没勾的
        let todayTodos = todos.filter { todo in
            if todo.isDone && !(todo.dueDate.map { calendar.isDate($0, inSameDayAs: today) } ?? false) { return false }
            if let due = todo.dueDate { return calendar.isDate(due, inSameDayAs: today) }
            return !todo.isDone
        }
        stats.todos = todayTodos
            .sorted { lhs, rhs in
                if lhs.isDone != rhs.isDone { return !lhs.isDone }
                return (lhs.dueDate ?? lhs.createdAt) < (rhs.dueDate ?? rhs.createdAt)
            }
            .map { todo in
                TodoShareItem(
                    title: todo.title,
                    isDone: todo.isDone,
                    overdueDays: todo.overdueDays
                )
            }

        // 今日下货：今天下的单 + 今天说好要送、还没送掉的
        let todayDeliveries = deliveries.filter { delivery in
            if calendar.isDate(delivery.orderedAt, inSameDayAs: today) { return true }
            if let expected = delivery.expectedAt, calendar.isDate(expected, inSameDayAs: today) { return true }
            return false
        }
        stats.deliveries = todayDeliveries
            .sorted { lhs, rhs in
                if lhs.isDone != rhs.isDone { return !lhs.isDone }
                return (lhs.expectedAt ?? lhs.orderedAt) < (rhs.expectedAt ?? rhs.orderedAt)
            }
            .map { delivery in
                DeliveryShareItem(
                    name: delivery.displayName,
                    items: delivery.items,
                    amount: delivery.amount,
                    status: delivery.pillText,
                    tone: delivery.statusTone
                )
            }

        return stats
    }
}

// MARK: - 数据变了的「签名」

/// 只用来在账目 / 待办 / 配送变的时候重新出图：
/// 条数 + 金额 + 勾选状态就能说明白，不拿整对象去比。
extension ShareStats {
    var signature: String {
        let todoPart = todos.map { ($0.isDone ? "1" : "0") + $0.title }.joined(separator: "|")
        let deliveryPart = deliveries.map { $0.name + $0.items + String($0.amount) }.joined(separator: "|")
        return [
            String(income), String(expense), String(pendingCount), String(pendingAmount),
            todoPart, deliveryPart
        ].joined(separator: "#")
    }
}
