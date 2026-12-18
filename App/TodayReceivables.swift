import SwiftUI
import SwiftData

// MARK: - 今天页的待收这一块
//
// 从 TodayView 拆出来：横幅、催款卡片（压在整页上的那层）、逐笔明细卡、一行待收。
// 位置、间距、文案、胶囊尺寸都没动，只把动作换成闭包。

// MARK: 横幅

/// 待收横幅：一句话说清笔数 / 金额 / 最久欠几天，右边一颗「查看」
struct TodayReceivableBanner: View {
    let entries: [LedgerEntry]
    let overdueCount: Int
    let log: NudgeLog?
    let isOpen: Bool
    let namespace: Namespace.ID
    let reduceMotion: Bool
    let onOpen: () -> Void

    var body: some View {
        ReceivableBanner(
            entries: entries,
            overdueCount: overdueCount,
            log: log,
            isOpen: isOpen,
            namespace: namespace,
            reduceMotion: reduceMotion,
            action: onOpen
        )
    }
}

// MARK: 催款卡片

/// 横幅展开出来的那层：背景变暗 + 卡片 sheet（连页眉一起盖住）
struct TodayNudgeOverlay: View {
    let isOpen: Bool
    let entries: [LedgerEntry]
    let overdueCount: Int
    let phase: NudgePhase
    let checked: Set<Int>
    let namespace: Namespace.ID
    let reduceMotion: Bool
    let onClose: () -> Void
    let onNudge: () -> Void
    let onDetail: () -> Void

    var body: some View {
        if isOpen {
            ZStack {
                Color.black
                    // 压暗要够：弹层是实色卡，底下的字不能再抢成第二层正文
                    .opacity(0.42)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { onClose() }
                    .accessibilityLabel("收起待收账目")
                    .accessibilityAddTraits(.isButton)

                ReceivableNudgeSheet(
                    entries: entries,
                    overdueCount: overdueCount,
                    phase: phase,
                    checked: checked,
                    namespace: namespace,
                    reduceMotion: reduceMotion,
                    onClose: onClose,
                    onNudge: onNudge,
                    onDetail: onDetail
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .transition(.opacity)
        }
    }
}

// MARK: 逐笔明细

/// 点开待收小卡后长出来的整行卡：前 4 笔 + 催款话术 + 「全部展开」
struct TodayReceivablesPanel: View {
    /// 屏幕上要摆的那几笔（含刚点完「已收」正在过渡的）
    let entries: [LedgerEntry]
    /// 真正还没收的那几笔（催款话术按这一组写）
    let outstanding: [LedgerEntry]
    @Binding var showAll: Bool
    let onSettle: (LedgerEntry) -> Void
    let onDunning: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let all = entries
        let items = showAll ? all : Array(all.prefix(4))

        return BentoPanel(
            title: "待收明细",
            note: all.isEmpty ? nil : Privacy.money(all.reduce(0) { $0 + $1.amount }),
            footnote: all.isEmpty ? nil : "点「标记已收」就把这笔记成收到了。"
        ) {
            if items.isEmpty {
                CardLine(showsDivider: false) {
                    Text("没有还没收回来的钱。")
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                }
            } else {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, entry in
                    CardLine(showsDivider: index < items.count - 1 || all.count > items.count) {
                        TodayReceivableRow(entry: entry) {
                            onSettle(entry)
                        }
                    }
                }

                if !outstanding.isEmpty {
                    CardLine(showsDivider: all.count > items.count) {
                        Button {
                            Haptics.tap()
                            onDunning()
                        } label: {
                            HStack(spacing: 8) {
                                Label("生成催款话术", systemImage: "text.quote")
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                Spacer(minLength: 0)
                                Text("可复制")
                                    .font(.caption)
                                    .foregroundStyle(Ink.tertiary)
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Ink.tertiary)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("生成催款话术，可一键复制")
                    }
                }

                if all.count > items.count {
                    CardLine(showsDivider: false) {
                        Button {
                            Haptics.tap()
                            withAnimation(Motion.rows(reduceMotion)) { showAll = true }
                        } label: {
                            HStack(spacing: 6) {
                                Text("还有 \(all.count - items.count) 笔待收 · 全部展开")
                                Image(systemName: "chevron.down")
                                    .font(.caption2.weight(.semibold))
                                Spacer(minLength: 0)
                            }
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("还有 \(all.count - items.count) 笔待收，全部展开")
                    }
                }
            }
        }
    }
}

// MARK: 一行待收

/// 一行待收：名字粗黑 → 状态胶囊（待收 / 逾期 N 天）→ 地址与日子，
/// 右边金额（中黑中性色）+ 一颗「标记已收」胶囊按钮。
/// 点完不马上抽走：胶囊先变灰玻璃「已收」且不可点，一秒后整行才离开。
struct TodayReceivableRow: View {
    let entry: LedgerEntry
    let onSettle: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    /// 超大字号下横排会把名字和金额互相挤扁，改成上下堆叠
    private var stacks: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        let status = StatusDescriptor.entry(entry)

        if stacks {
            VStack(alignment: .leading, spacing: 8) {
                title(status: status)
                HStack(alignment: .center, spacing: 10) {
                    AmountText(value: entry.amount, font: .subheadline, weight: .medium, muted: true)
                    Spacer(minLength: 8)
                    settleControl
                }
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                title(status: status)

                Spacer(minLength: 6)

                VStack(alignment: .trailing, spacing: 6) {
                    AmountText(value: entry.amount, font: .subheadline, weight: .medium, muted: true)
                        .fixedSize()

                    settleControl
                }
            }
        }
    }

    @ViewBuilder
    private func title(status: StatusDescriptor?) -> some View {
        let name = entry.customer?.nameLine ?? entry.displayTitle
        let subtitle = subtitle(address: entry.customer?.addressLine)

        let content = VStack(alignment: .leading, spacing: 4) {
            Text(name)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(stacks ? nil : 1)
                .truncationMode(.tail)

            if let status {
                StatusPill(status)
            }

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .lineLimit(stacks ? nil : 2)
                .truncationMode(.tail)
                .multilineTextAlignment(.leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name)，\(status?.spoken ?? "待收")，\(subtitle)")

        if let customer = entry.customer {
            NavigationLink {
                CustomerDetailView(customer: customer)
            } label: {
                content
            }
        } else {
            content
        }
    }

    @ViewBuilder
    private var settleControl: some View {
        if entry.isSettled {
            // 点完：同一颗胶囊改成中性灰，不再有交互，等行自己滑走
            SettleActionCapsule(text: "已收", settled: true)
                .accessibilityLabel("已收到")
        } else {
            Button {
                onSettle()
            } label: {
                // 卡内用实色胶囊（禁玻璃叠玻璃）；命中区仍补到 44
                SettleActionCapsule(text: "标记已收")
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("标记已收")
            .accessibilityHint("把 \(Privacy.money(entry.amount)) 记成已收到")
        }
    }

    /// 第二行只留地址和日子：待收/逾期已经由胶囊说清楚，不再重复「未收」
    private func subtitle(address: String?) -> String {
        var parts: [String] = []
        if let address, !address.isEmpty { parts.append(address) }
        if let due = entry.dueDate {
            parts.append("约定 " + due.shortDay)
        } else {
            parts.append(entry.date.shortDay + " 记的")
        }
        return parts.joined(separator: " · ")
    }
}
