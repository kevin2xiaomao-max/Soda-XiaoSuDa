import SwiftUI
import SwiftData

// MARK: - 今天页的待办这一块
//
// 从 TodayView 拆出来：小卡、放大详情里的待办行，以及放大详情共用的一行。
// 小卡采用紧凑标题和独立勾选区，保留原完成动作。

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
            if agenda.isEmpty {
                Text(emptyLine).font(.subheadline).foregroundStyle(.secondary)
                    .padding(.horizontal, TodayLayout.paddingH).padding(.bottom, 16)
            } else {
                VStack(spacing: 12) {
                    ForEach(preview) { todo in
                        TodayAgendaFocusRow(todo: todo, onEdit: onOpen) { onToggle(todo) }
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, restCount > 0 ? 8 : 16)

                if restCount > 0 {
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
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(agenda.isEmpty ? title : "\(title) · \(agenda.count)")
                    .font(.headline).foregroundStyle(.primary)
                if overdueCount > 0 {
                    Text("逾期 \(overdueCount) 件").font(.caption.weight(.medium)).foregroundStyle(Warning.ink)
                }
            }
            Spacer(minLength: 4)
            Button {
                Haptics.tap()
                onOpen()
            } label: {
                HStack(spacing: 4) {
                    Text("查看全部").font(.subheadline)
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                }.fixedSize(horizontal: true, vertical: false).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.pressScale).accessibilityLabel("查看全部待办")
        }
        .padding(.horizontal, TodayLayout.paddingH)
        .padding(.top, 10)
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
                VStack(alignment: .leading, spacing: 5) {
                    Text(todo.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(todo.isDone ? Ink.secondary : Color.primary)
                        .strikethrough(todo.isDone, color: Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)

                    if let due = todo.dueDate {
                        Text(due.dayTitle + due.timeSuffix)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(due < Calendar.current.startOfDay(for: .now) && !todo.isDone ? Warning.ink : Ink.secondary)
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
