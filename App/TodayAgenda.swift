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
                .padding(.vertical, 12)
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

/// 「今日待办」主卡（V1 第二焦点）：整行一张普通卡片，直接列出最近 3 件可勾的待办；
/// 抬头的查看按钮和底部「还有 N 件 · 查看全部」都打开原来的放大详情，
/// 完成、查看、全部展开、长按删除的能力与原小卡/详情完全一致。
struct TodayAgendaCard: View {
    let agenda: [TodoItem]
    let overdueCount: Int
    /// 抬头标题：「今日待办」（今天）/「这天待办」（翻到别的日子）
    let title: String
    /// 没有待办时的那一句
    let emptyLine: String
    /// 正在被放大成详情（原卡先隐掉，回来时再显）
    let zoomed: Bool
    let namespace: Namespace.ID
    let onOpen: () -> Void
    let onToggle: (TodoItem) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 卡里最多直接摆几件：其余去详情里看
    private static let previewCount = 3

    private var preview: [TodoItem] { Array(agenda.prefix(Self.previewCount)) }
    private var restCount: Int { max(agenda.count - Self.previewCount, 0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            summary

            if !agenda.isEmpty {
                Rectangle()
                    .fill(Paper.hairline)
                    .frame(height: 0.5)
                    .padding(.horizontal, TodayLayout.paddingH)

                VStack(spacing: 0) {
                    ForEach(Array(preview.enumerated()), id: \.element.id) { index, todo in
                        TodayAgendaFocusRow(todo: todo, onEdit: onOpen) { onToggle(todo) }

                        if index < preview.count - 1 {
                            Rectangle()
                                .fill(Paper.hairline.opacity(0.7))
                                .frame(height: 0.5)
                                .padding(.leading, TodayLayout.paddingH + 31)
                                .padding(.trailing, TodayLayout.paddingH)
                        }
                    }
                }

                if restCount > 0 {
                    Rectangle()
                        .fill(Paper.hairline)
                        .frame(height: 0.5)
                        .padding(.horizontal, TodayLayout.paddingH)

                    Button {
                        Haptics.tap()
                        onOpen()
                    } label: {
                        HStack(spacing: 6) {
                            Text("还有 \(restCount) 件 · 查看全部")
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                            Spacer(minLength: 0)
                        }
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                        .padding(.horizontal, TodayLayout.paddingH)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("还有 \(restCount) 件待办，查看全部")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // 第二焦点：一张普通卡片材质（液态自动降毛玻璃，三材质走统一入口）
        .glassCard(.light)
        .opacity(zoomed ? 0 : 1)
        .modifier(ZoomGrow(id: ZoomID.agenda, namespace: namespace, isSource: !zoomed, reduceMotion: reduceMotion))
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 6) {
            Image(systemName: "checklist")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Ink.secondary)
                .accessibilityHidden(true)

            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Ink.tertiary)

            Spacer(minLength: 6)

            if overdueCount > 0 {
                StatusPill(
                    StatusDescriptor(text: "逾期 \(overdueCount) 件", tone: .warning),
                    small: true
                )
            }

            Button {
                Haptics.tap()
                onOpen()
            } label: {
                HStack(spacing: 2) {
                    Text("查看全部")
                        .font(.subheadline)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Brand.color)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("查看全部待办")
            .accessibilityHint("打开今天待办的完整列表，可以逐件勾掉或长按删除")
        }
        .padding(.leading, TodayLayout.paddingH)
        .padding(.trailing, TodayLayout.paddingH - 8)
        .padding(.top, 6)
    }

    private var summary: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(agenda.isEmpty ? "没有" : "\(agenda.count) 件")
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .accessibilityLabel(agenda.isEmpty ? "没有待办" : "\(agenda.count) 件待办")

            Spacer(minLength: 8)

            if agenda.isEmpty {
                Text(emptyLine)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("点一下勾掉")
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
            }
        }
        .padding(.horizontal, TodayLayout.paddingH)
        .padding(.bottom, agenda.isEmpty ? TodayLayout.paddingV : 10)
    }
}

/// 今日待办卡里的一行：点一下勾掉（和待办页同一颗 CheckCircle、同一套完成动效）。
private struct TodayAgendaFocusRow: View {
    let todo: TodoItem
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
                VStack(alignment: .leading, spacing: 2) {
                    Text(todo.title)
                        .font(.body)
                        .foregroundStyle(todo.isDone ? Ink.secondary : Color.primary)
                        .strikethrough(todo.isDone, color: Ink.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if let due = todo.dueDate {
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
        .padding(.horizontal, TodayLayout.paddingH)
    }
}

/// 放大详情里的待办行：点一下勾掉，长按删除；超过 5 件给一行「全部展开」
struct TodayAgendaZoomRows: View {
    @State private var editTarget: TodoItem?
    let agenda: [TodoItem]
    @Binding var showAll: Bool
    let onToggle: (TodoItem) -> Void
    let onDelete: (TodoItem) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) { rows }.sheet(item: $editTarget) { TodoEditorView(todo: $0) }
            .presentationBlocker("agendaEdit", active: editTarget != nil)
    }

    @ViewBuilder private var rows: some View {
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
                    ScheduleRow(todo: todo, onEdit: { editTarget = todo }) { onToggle(todo) }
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
