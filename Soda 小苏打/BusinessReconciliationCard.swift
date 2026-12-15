import SwiftUI
import SwiftData

// MARK: - 经营页：收款对账
//
// 从 BusinessView 拆出来（第 34 轮）：小卡 + 点开的整行卡（渠道合计 + 逐笔标记）。

/// 收款对账小卡
struct BusinessReconciliationCard: View {
    let pendingCount: Int
    let pendingTotal: Double
    let expanded: Bool
    let onToggle: () -> Void

    var body: some View {
        BentoStatCard(
            label: "收款对账",
            value: pendingCount == 0 ? "都对上了" : "\(pendingCount) 笔",
            sentence: pendingCount == 0
                ? "三渠道都核过一遍。"
                : "还没核，合计 \(Privacy.money(pendingTotal))",
            icon: "checkmark.circle",
            expanded: expanded
        ) {
            onToggle()
        }
    }
}

/// 点开对账小卡后长出来的整行卡：渠道合计 + 每一笔未核的点一下就核掉
struct BusinessReconciliationPanel: View {
    /// 本月所有账（算渠道合计）
    let monthEntries: [LedgerEntry]
    /// 还没核的（每一笔都要能点掉，所以不截前 5）
    let pending: [LedgerEntry]
    let onMark: (LedgerEntry) -> Void

    var body: some View {
        let channels = Business.channelTotals(of: monthEntries)

        return BentoPanel(
            title: "收款对账",
            note: pending.isEmpty ? nil : "未核 \(pending.count) 笔",
            footnote: footer
        ) {
            ForEach(Array(channels.enumerated()), id: \.element.channel) { index, item in
                CardLine(showsDivider: true) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.channel)
                        Spacer(minLength: 8)
                        Text(Privacy.money(item.total) + " · \(item.count) 笔")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(Ink.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                .accessibilityValue("第 \(index + 1) 个渠道")
            }

            if pending.isEmpty {
                CardLine(showsDivider: false) {
                    Label("这个月都核对过了", systemImage: "checkmark.seal")
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                }
            } else {
                ForEach(Array(pending.enumerated()), id: \.element.id) { index, entry in
                    CardLine(showsDivider: index < pending.count - 1) {
                        Button {
                            onMark(entry)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "circle")
                                    .foregroundStyle(Ink.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.displayTitle)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("\(entry.channel) · \(entry.date.shortDay)")
                                        .font(.caption)
                                        .foregroundStyle(Ink.secondary)
                                }
                                Spacer(minLength: 8)
                                AmountText(value: entry.amount, font: .subheadline, weight: .medium, muted: true)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("把 \(entry.displayTitle) 标为已对账")
                    }
                }
            }
        }
    }

    private var footer: String {
        pending.isEmpty
            ? "三渠道都核过一遍，月底不用再翻记录。"
            : "点一行就算对上了，剩下的 \(pending.count) 笔还没核。"
    }
}
