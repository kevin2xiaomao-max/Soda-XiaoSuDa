import SwiftUI
import SwiftData

// MARK: - 经营页：所选日期明细
//
// 从 BusinessView 拆出来（第 34 轮）：默认前 8 笔，点「还有 N 笔」全部展开。

/// 所选日期明细卡：一行一笔，点开改、长按删；前 8 笔之外给一行展开
struct BusinessDetailCard: View {
    let entries: [LedgerEntry]
    @Binding var showAll: Bool
    let onEdit: (LedgerEntry) -> Void
    let onDelete: (LedgerEntry) -> Void
    let onAdd: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        BentoPanel(
            title: "所选日期明细",
            note: entries.isEmpty ? nil : "\(entries.count) 笔"
        ) {
            if entries.isEmpty {
                CardLine(showsDivider: false) {
                    VStack(spacing: 12) {
                        Text("所选日期暂无记录")
                            .font(PaperType.headline)
                        Text("添加记录前，请核对日期与金额。")
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                            .multilineTextAlignment(.center)
                        Button("记一笔") { onAdd() }
                            .buttonStyle(InkSolidButtonStyle())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
            } else {
                let shown = showAll ? entries : Array(entries.prefix(8))
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, entry in
                    CardLine(showsDivider: index < shown.count - 1 || entries.count > shown.count) {
                        // 点一行就改这一笔
                        Button {
                            onEdit(entry)
                        } label: {
                            LedgerRowView(
                                title: entry.displayTitle,
                                detail: "\(entry.date.shortDay) · \(entry.category)"
                                    + (entry.isExpense ? (entry.isCost ? " · 成本" : " · 经营") : " · \(entry.channel)"),
                                status: StatusDescriptor.entry(entry),
                                amount: entry.amount,
                                isExpense: entry.isExpense
                            )
                        }
                        .buttonStyle(.pressScale)
                        .id(entry.persistentModelID)
                        .accessibilityHint("点开可以改这一笔")
                        .contextMenu {
                            Button("删除这笔", systemImage: "trash", role: .destructive) {
                                onDelete(entry)
                            }
                        }
                        .accessibilityAction(named: "删除这笔") {
                            onDelete(entry)
                        }
                    }
                }

                // 前 8 笔之外的钱之前根本不在页面上：给一行展开
                if entries.count > shown.count {
                    CardLine(showsDivider: false) {
                        Button {
                            Haptics.tap()
                            withAnimation(Motion.spring) { showAll = true }
                        } label: {
                            HStack(spacing: 6) {
                                Text("还有 \(entries.count - shown.count) 笔 · 全部展开")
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
                        .accessibilityLabel("还有 \(entries.count - shown.count) 笔，全部展开")
                    }
                } else if showAll && entries.count > 8 {
                    CardLine(showsDivider: false) {
                        Button {
                            Haptics.tap()
                            withAnimation(Motion.spring) { showAll = false }
                        } label: {
                            Text("收起")
                                .font(.subheadline)
                                .foregroundStyle(Ink.secondary)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
