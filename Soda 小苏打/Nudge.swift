import SwiftUI
import SwiftData

// MARK: - 待收：横幅 → 卡片 sheet（Kites 式展开）

/// 今天页「待收」用的几只常量 + 欠款天数算法。
/// 横幅和卡片 sheet 是同一个 matchedGeometry 组里的两个视图：
/// 横幅留在原地（透明占位），点「查看」时卡片 sheet 从横幅的框里长出来。
enum Nudge {
    static let hero = "receivable.hero"

    /// 欠了几天：有约定日按约定日算，没有就按记账那天算，最少 0
    static func owedDays(for entry: LedgerEntry) -> Int {
        let calendar = Calendar.current
        let base = entry.dueDate ?? entry.date
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: base),
            to: calendar.startOfDay(for: .now)
        ).day ?? 0
        return max(0, days)
    }

    static func dayText(_ entry: LedgerEntry) -> String {
        let days = owedDays(for: entry)
        return days == 0 ? "今天记的" : "欠了 \(days) 天"
    }
}

/// 「全部已催」那段回执：今天页多出来的那行记录，也决定横幅换成「已催款」
struct NudgeLog: Equatable {
    var count: Int
    var total: Double
    var at: Date
}

/// 卡片 sheet 的阶段：摊开 → 一行行打勾 → 全部催完（按钮变绿）
enum NudgePhase: Equatable {
    case open
    case nudging
    case done
}

/// 横幅和卡片共用的一层：整套展开就是这一下 matchedGeometryEffect。
/// 减弱动效时干脆不加，交给默认的淡入淡出。
struct NudgeGrowEffect: ViewModifier {
    let reduceMotion: Bool
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.matchedGeometryEffect(id: Nudge.hero, in: namespace)
        }
    }
}

// MARK: - 横幅

/// 今天页的待收横幅：一句话说清「几笔 / 多少钱 / 最久欠几天」，右边一颗「查看」。
/// 有待收才可点（点开就是催款卡片）；一分不欠时只留一句「已收齐」，不给按钮。
struct ReceivableBanner: View {
    let entries: [LedgerEntry]
    let overdueCount: Int
    let log: NudgeLog?
    let isOpen: Bool
    let namespace: Namespace.ID
    let reduceMotion: Bool
    let action: () -> Void

    private var total: Double { entries.reduce(0) { $0 + $1.amount } }
    private var oldest: Int { entries.map { Nudge.owedDays(for: $0) }.max() ?? 0 }

    private var summary: String {
        let base = "\(entries.count) 笔待收 · \(Privacy.money(total))"
        // 都还没到约定日时不说「最久 0 天」，那听着像今天刚逾期
        return overdueCount > 0 ? base + " · 最久 \(oldest) 天" : base + " · 都还没到期"
    }

    var body: some View {
        Group {
            if entries.isEmpty {
                emptyCard
            } else {
                Button(action: action) { card }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(summary)，查看")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("展开待收账目，可以一次催完")
            }
        }
        // 摊开时横幅让位给卡片（保留占位，matchedGeometry 才有起点）
        .opacity(isOpen ? 0 : 1)
        .allowsHitTesting(!isOpen)
        .modifier(NudgeGrowEffect(reduceMotion: reduceMotion, namespace: namespace))
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: log == nil ? "banknote" : "checkmark.seal.fill")
                    .font(.caption2.weight(.semibold))
                Text(log == nil ? "待收" : "已催款")
                    .font(.caption.weight(.semibold))
                Spacer(minLength: 6)
                if overdueCount > 0 {
                    StatusPill(StatusDescriptor.overdue(days: oldest), small: true)
                }
            }
            .foregroundStyle(log == nil ? Ink.tertiary : Brand.color)

            HStack(alignment: .center, spacing: 10) {
                Text(summary)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .layoutPriority(1)

                Spacer(minLength: 6)

                viewCapsule
            }

            Text(footline)
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .glassCard(.light)
    }

    private var footline: String {
        if let log {
            return "\(log.at.clockText) 催了 \(log.count) 家，等回款"
        }
        return overdueCount > 0
            ? "有 \(overdueCount) 笔已经过约定日，点开逐家催一遍"
            : "点开逐家催一遍，催完这里会变成「已催款」"
    }

    private var viewCapsule: some View {
        HStack(spacing: 3) {
            Text("查看")
                .font(.footnote.weight(.semibold))
            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .bold))
        }
        .foregroundStyle(Color.primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .frame(minHeight: 34)
        .background(Color.primary.opacity(0.08), in: Capsule(style: .continuous))
        .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75))
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "checkmark.seal")
                    .font(.caption2.weight(.semibold))
                Text("待收")
                    .font(.caption.weight(.semibold))
                Spacer(minLength: 6)
                StatusPill(text: "已收齐", tone: .success, icon: "checkmark", small: true)
            }
            .foregroundStyle(Ink.tertiary)

            Text("没有还没收回来的钱。")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            Text("有欠款时会在这里列出笔数、金额和最久欠了多少天。")
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 卡片 sheet

/// 点「查看」长出来的卡片：抬头「待收账目」，一行一位客户（名字 / 欠了几天 / 金额），
/// 底部一颗墨色「标记全部已催」——按下去压缩、变绿打勾「已催 N 家」，
/// 每行的小勾按 60ms 错峰亮起，全部亮完来一下成功震动。
struct ReceivableNudgeSheet: View {
    let entries: [LedgerEntry]
    let overdueCount: Int
    let phase: NudgePhase
    let checked: Set<Int>
    let namespace: Namespace.ID
    let reduceMotion: Bool
    let onClose: () -> Void
    let onNudge: () -> Void
    let onDetail: () -> Void

    private var total: Double { entries.reduce(0) { $0 + $1.amount } }
    private var nudged: Bool { phase != .open }

    var body: some View {
        VStack(spacing: 0) {
            header

            Rectangle()
                .fill(Paper.hairline)
                .frame(height: 0.5)

            list

            footer
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        // 弹层一律实色：玻璃卡会把今天页的字透上来，和这里的客户名叠成一片
        .solidPanel(radius: Radius.sheet)
        .modifier(NudgeGrowEffect(reduceMotion: reduceMotion, namespace: namespace))
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("待收账目")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)

                Text(subline)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Ink.secondary)
            }

            Spacer(minLength: 8)

            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.primary)
                    .frame(width: 30, height: 30)
                    .background(Color.primary.opacity(0.08), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("收起待收账目")
        }
        .padding(.bottom, 12)
    }

    private var subline: String {
        var parts = ["\(entries.count) 笔 · \(Privacy.money(total))"]
        if overdueCount > 0 { parts.append("逾期 \(overdueCount) 笔") }
        return parts.joined(separator: " · ")
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    row(entry, index: index)

                    if index < entries.count - 1 {
                        Rectangle()
                            .fill(Paper.hairline.opacity(0.6))
                            .frame(height: 0.5)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .frame(maxHeight: 292)
        .padding(.vertical, 2)
    }

    private func row(_ entry: LedgerEntry, index: Int) -> some View {
        let isChecked = checked.contains(index)
        let name = entry.customer?.nameLine ?? entry.displayTitle

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(Nudge.dayText(entry))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(entry.overdueDays != nil ? Warning.color : Ink.secondary)
            }

            Spacer(minLength: 8)

            Text(Privacy.money(entry.amount))
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Ink.secondary)
                .fixedSize()

            check(isChecked)
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name)，\(Nudge.dayText(entry))，\(Privacy.money(entry.amount))\(isChecked ? "，已催" : "")")
    }

    private func check(_ on: Bool) -> some View {
        ZStack {
            Circle()
                .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.75)
                .frame(width: 18, height: 18)

            Circle()
                .fill(Brand.color)
                .frame(width: 18, height: 18)
                .overlay {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                }
                .opacity(on ? 1 : 0)
                .scaleEffect(on ? 1 : 0.5)
        }
        .animation(Motion.snappy(reduceMotion), value: on)
        .accessibilityHidden(true)
    }

    private var footer: some View {
        VStack(spacing: 2) {
            Button(action: onNudge) {
                HStack(spacing: 8) {
                    if nudged {
                        Image(systemName: "checkmark")
                            .font(.footnote.weight(.bold))
                            .transition(.scale.combined(with: .opacity))
                    }

                    Text(nudged ? "已催 \(entries.count) 家" : "标记全部已催")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                .foregroundStyle(nudged ? Color.white : Color(uiColor: .systemBackground))
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(
                    nudged ? Brand.color : Color.primary,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.snappyPress)
            .disabled(nudged)
            .animation(Motion.snappy(reduceMotion), value: nudged)
            .accessibilityLabel(nudged ? "已催 \(entries.count) 家" : "标记全部已催")
            .accessibilityHint("一次把这 \(entries.count) 笔都标成已催")

            Button(action: onDetail) {
                Text("逐笔标记已收")
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("收起这张卡，展开每一笔的「标记已收」按钮")
        }
        .padding(.top, 12)
    }
}
