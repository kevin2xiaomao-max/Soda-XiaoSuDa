import SwiftUI
import SwiftData

// MARK: - 今天页的待办这一块
//
// 从 TodayView 拆出来：小卡、放大详情里的待办行，以及放大详情共用的一行。
// 排版、文案、点一下勾掉的动作都原样。

/// 放大详情里的一行：内距 16 / 10，行间 0.5pt 发丝线（明细和待办共用）
struct TodayZoomRow<Content: View>: View {
    let showsDivider: Bool
    let content: Content

    init(showsDivider: Bool, @ViewBuilder content: () -> Content) {
        self.showsDivider = showsDivider
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            content
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)

            if showsDivider {
                Rectangle()
                    .fill(Paper.hairline)
                    .frame(height: 0.5)
                    .padding(.leading, 16)
            }
        }
    }
}

/// 「要做的事」小卡（点一下放大成详情）
struct TodayAgendaCard: View {
    let agenda: [TodoItem]
    let overdueCount: Int
    /// 正在被放大成详情（原卡先隐掉，回来时再显）
    let zoomed: Bool
    let namespace: Namespace.ID
    let onOpen: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sentence: String {
        guard let first = agenda.first else { return "今天没有要做的事。" }
        return "最近：\(first.title)"
    }

    var body: some View {
        BentoStatCard(
            label: "要做的事",
            value: agenda.isEmpty ? "没有" : "\(agenda.count) 件",
            sentence: sentence,
            icon: "checklist",
            status: overdueCount > 0
                ? StatusDescriptor(text: "逾期 \(overdueCount) 件", tone: .warning)
                : nil,
            expanded: zoomed
        ) {
            onOpen()
        }
        .opacity(zoomed ? 0 : 1)
        .modifier(ZoomGrow(id: ZoomID.agenda, namespace: namespace, isSource: !zoomed, reduceMotion: reduceMotion))
    }
}

/// 放大详情里的待办行：点一下勾掉，长按删除；超过 5 件给一行「全部展开」
struct TodayAgendaZoomRows: View {
    let agenda: [TodoItem]
    @Binding var showAll: Bool
    let onToggle: (TodoItem) -> Void
    let onDelete: (TodoItem) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let all = agenda
        let items = showAll ? all : Array(all.prefix(5))

        if items.isEmpty {
            TodayZoomRow(showsDivider: false) {
                Text("今天没有要做的事。")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
            }
        } else {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, todo in
                TodayZoomRow(showsDivider: index < items.count - 1 || all.count > items.count) {
                    ScheduleRow(todo: todo) { onToggle(todo) }
                        .contextMenu {
                            Button("删除这件事", systemImage: "trash", role: .destructive) {
                                onDelete(todo)
                            }
                        }
                }
            }

            // 超出 5 件的那几件：和待收一样只摆一行入口，点一下原地全部展开
            if all.count > items.count {
                TodayZoomRow(showsDivider: false) {
                    Button {
                        Haptics.tap()
                        withAnimation(Motion.rows(reduceMotion)) { showAll = true }
                    } label: {
                        HStack(spacing: 6) {
                            Text("还有 \(all.count - items.count) 件 · 全部展开")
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
                    .accessibilityLabel("还有 \(all.count - items.count) 件未完成，全部展开")
                }
            }
        }
    }
}
