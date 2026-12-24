import SwiftUI
import SwiftData

struct MemoListView: View {
    @Binding var showingCreate: Bool
    @Binding var query: String
    @Binding var undo: UndoBanner?

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query(sort: [SortDescriptor(\Memo.updatedAt, order: .reverse)])
    private var memos: [Memo]

    @State private var taskSource: Memo?
    @State private var showingAdd = false
    @State private var showingVoice = false
    /// V5-A：本页搜索（筛标题和内容；全局搜索仍在侧边栏那一处）

    private var keyword: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 本页结果：置顶的仍在前，组内顺序不变
    private var found: [Memo] {
        guard !keyword.isEmpty else { return memos }
        return memos.filter { memo in
            [memo.title, memo.content].contains { $0.localizedCaseInsensitiveContains(keyword) }
        }
    }

    private var pinned: [Memo] { found.filter(\.isPinned) }

    var body: some View {
        let matches = found
        let pinned = matches.filter(\.isPinned)
        let others = matches.filter { !$0.isPinned }
        List {
            // 搜索入口统一：列表头一格，筛本页这一份数据
            ModuleSearchField(prompt: "搜标题或内容", query: $query, label: "搜索备忘")

            if memos.isEmpty {
                // 空状态统一走 EmptyStateView，放在一张实色卡里（和客户簿、配送列表同一套）
                Section {
                    EmptyStateView(
                        icon: "note.text",
                        title: "还没有记下什么",
                        message: "记下进货价格、设备保修电话，或随手想到的事。"
                    ) {
                        Button("写第一条") { showingAdd = true }
                            .buttonStyle(InkSolidButtonStyle())
                    }
                    .cardRow()
                }
            } else if matches.isEmpty {
                Section {
                    ModuleSearchEmptyCard(
                        keyword: keyword,
                        hint: "换个词试试：标题和内容都会搜。"
                    ) {
                        query = ""
                    }
                }
            } else {
                if keyword.isEmpty {
                    Section {
                        BentoRow {
                            BentoStatCard(label: "全部备忘", value: "\(memos.count)", sentence: "随时记录", icon: "note.text", tone: .paper)
                            BentoStatCard(label: "置顶", value: "\(pinned.count)", sentence: "重要内容", icon: "pin")
                        }
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                }
                if !pinned.isEmpty {
                    Section {
                        rows(pinned)
                    } header: {
                        ModuleGroupHeader(title: "置顶", count: pinned.count, unit: "条")
                    }
                }

                if !others.isEmpty {
                    Section {
                        rows(others)
                    } header: {
                        ModuleGroupHeader(
                            title: "全部备忘",
                            count: others.count,
                            unit: "条",
                            emphasized: true
                        )
                    }
                }

                Section {
                    Text(overviewNote)
                        .sectionNote()
                }
            }
        }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Radius.gap)
            .paperBackground()
            // 菜单文字一律墨色，不用品牌绿
            .tint(.primary)
            .confirmationDialog("新建备忘", isPresented: $showingCreate, titleVisibility: .hidden) {
                Button("写一条", systemImage: "square.and.pencil") { showingAdd = true }
                Button("语音备忘", systemImage: "mic") { showingVoice = true }
                Button("取消", role: .cancel) {}
            }
            .sheet(item: $taskSource) { memo in
                TodoEditorView(seedTitle: memo.title.isEmpty ? String(memo.content.prefix(32)) : memo.title, seedDetail: memo.content)
            }
            .sheet(isPresented: $showingAdd) {
                AddMemoView()
            }
            .sheet(isPresented: $showingVoice) {
                VoiceSheet(
                    title: "语音备忘",
                    placeholder: "说出想记下的事",
                    confirmTitle: "记上"
                ) { text in
                    add(text)
                }
            }
            // NAV-02：本页 sheet / 新建菜单确认框汇总上报
            .presentationBlocker("memos", active: taskSource != nil || showingAdd || showingVoice || showingCreate)
    }

    // MARK: V5-A 分组行

    /// 一组的行：第一行圆上角、最后一行圆下角；右滑置顶，左滑删（4.5 秒撤销），点开就改
    @ViewBuilder
    private func rows(_ items: [Memo]) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, memo in
            NavigationLink {
                MemoEditorView(memo: memo)
            } label: {
                MemoRowView(memo: memo)
            }
            .cardRow(top: index == 0, bottom: index == items.count - 1)
            .contextMenu {
                Button("复制为待办", systemImage: "checkmark.circle") { taskSource = memo }
            }
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                Button("转待办", systemImage: "checkmark.circle") { taskSource = memo }
                    .tint(Brand.color).accessibilityHint("打开待办草稿，保留原备忘")
                Button(
                    memo.isPinned ? "取消置顶" : "置顶",
                    systemImage: memo.isPinned ? "pin.slash" : "pin"
                ) {
                    guard SaveHelper.transaction(context, "修改置顶", change: { memo.isPinned.toggle() }) else { return }
                    Haptics.tap()
                }
                .tint(Brand.color)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("删除", systemImage: "trash", role: .destructive) {
                    delete(memo)
                }
            }
        }
    }

    /// 卡片下面一句脚注：和待办页、配送列表同一个脚注样式
    private var overviewNote: String {
        if !keyword.isEmpty {
            return "在本页 \(memos.count) 条备忘里筛出 \(found.count) 条。"
        }
        var parts = ["共 \(memos.count) 条"]
        if !pinned.isEmpty { parts.append("置顶 \(pinned.count) 条") }
        parts.append("右滑置顶，左滑删除")
        return parts.joined(separator: " · ")
    }

    private func add(_ text: String) {
        let lines = text.split(separator: "\n", maxSplits: 1).map(String.init)
        let first = lines.first ?? text
        let rest = lines.count > 1 ? lines[1] : ""
        let isShortTitle = first.count <= 18
        let memo = Memo(
            title: isShortTitle ? first : "",
            content: isShortTitle && rest.isEmpty ? "" : (isShortTitle ? rest : text)
        )
        context.insert(memo)
        guard SaveHelper.save(context, "这条备忘") else { context.delete(memo); return }
        Haptics.success()
    }

    private func delete(_ memo: Memo) {
        // 先抄一份：撤销时按原样重建（id 会变，内容不变）
        let snapshot = memo.snapshot
        guard SaveHelper.transaction(context, "删除备忘", change: { context.delete(memo) }) else { return }
        Feedback.play(.deleted)
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "已删除备忘「\(snapshot.title.isEmpty ? "无标题" : snapshot.title)」") {
                snapshot.restore(in: context)
            }
        }
    }
}

// MARK: - 一行备忘

/// 三级层次：标题（粗黑，两行）→ 摘要（次要墨，两行）→ 时间（再轻一档，等宽数字）
struct MemoRowView: View {
    let memo: Memo

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(memo.displayTitle)
                    .font(.body.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if memo.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        // 置顶只是结构信息，不当强调：墨色，不抢品牌绿
                        .foregroundStyle(.primary)
                        .accessibilityLabel("已置顶")
                }
            }

            Text(memo.snippet)
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Text(memo.updatedAt.shortDay + " " + memo.updatedAt.clockText)
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(Ink.tertiary)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 编辑备忘

struct MemoEditorView: View {
    let memo: Memo
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var content: String
    @State private var confirmDiscard = false

    init(memo: Memo) {
        self.memo = memo
        _title = State(initialValue: memo.title)
        _content = State(initialValue: memo.content)
    }

    private var dirty: Bool { title != memo.title || content != memo.content }

    var body: some View {
        Form {
            Section {
                TextField("标题（可选）", text: $title, axis: .vertical)
                    .lineLimit(1...3)
                    .font(PaperType.headline)
            }
            .paperRowFill()
            Section("内容") {
                TextField("写点什么…", text: $content, axis: .vertical)
                    .lineLimit(8...)
                    .frame(minHeight: 180, alignment: .topLeading)
                VoiceFill(text: $content)
            }
            .paperRowFill()
        }
        .navigationTitle("备忘")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .navigationBarBackButtonHidden(dirty)
        .toolbar {
            if dirty {
                ToolbarItem(placement: .topBarLeading) {
                    Button("返回") { confirmDiscard = true }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    guard SaveHelper.transaction(context, "修改置顶", change: { memo.isPinned.toggle() }) else { return }
                    Haptics.tap()
                } label: {
                    Label(memo.isPinned ? "取消置顶" : "置顶", systemImage: memo.isPinned ? "pin.slash" : "pin")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }.disabled(!dirty)
            }
        }
        .confirmationDialog("有未保存的修改", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("保存并返回") { if save() { dismiss() } }
            Button("放弃修改", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        }
        .paperBackground()
    }

    @discardableResult
    private func save() -> Bool {
        guard SaveHelper.transaction(context, "保存备忘", change: {
            memo.title = title
            memo.content = content
            memo.updatedAt = .now
        }) else { return false }
        Haptics.success()
        return true
    }
}

// MARK: - 新建备忘

struct AddMemoView: View {
    init(seedTitle: String = "", seedContent: String = "") {
        _title = State(initialValue: seedTitle)
        _content = State(initialValue: seedContent)
    }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var title = ""
    @State private var content = ""
    @FocusState private var titleFocused: Bool

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("标题（可选）", text: $title)
                        .focused($titleFocused)
                    TextField("内容", text: $content, axis: .vertical)
                        .lineLimit(6...)
                        .frame(minHeight: 140, alignment: .topLeading)
                    VoiceFill(text: $content)

                    Text("保存后点开还能改，左滑可以置顶或删掉。")
                        .formNote()
                }
                .paperRowFill()
            }
            .paperBackground()
            .navigationTitle("新备忘")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("记上") { save() }
                        .disabled(!canSave)
                }
            }
            .onAppear { titleFocused = true }
        }
    }

    private func save() {
        let memo = Memo(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            content: content.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        context.insert(memo)
        // 写不进去就别关页：字还在输入框里，重试就行
        guard SaveHelper.save(context, "这条备忘") else { context.delete(memo); return }
        Haptics.success()
        dismiss()
    }
}
