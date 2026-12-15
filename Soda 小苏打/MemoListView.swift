import SwiftUI
import SwiftData

struct MemoListView: View {
    /// 从侧边栏（或待办页尾部那张卡）整屏打开时走页眉制：App 自己的大标题 + 新建 + 关闭
    var asPage: Bool = false

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    @Query(sort: [SortDescriptor(\Memo.updatedAt, order: .reverse)])
    private var memos: [Memo]

    @State private var showingAdd = false
    @State private var showingVoice = false
    @State private var showingCreate = false
    /// V5-A：本页搜索（筛标题和内容；全局搜索仍在侧边栏那一处）
    @State private var query = ""
    /// 删掉的备忘：4.5 秒内抽得回来
    @State private var undo: UndoBanner?

    /// 置顶的在前，其余按最近修改排
    private var orderedMemos: [Memo] {
        memos.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    private var keyword: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 本页结果：置顶的仍在前，组内顺序不变
    private var found: [Memo] {
        guard !keyword.isEmpty else { return orderedMemos }
        return orderedMemos.filter { memo in
            [memo.title, memo.content].contains { $0.localizedCaseInsensitiveContains(keyword) }
        }
    }

    private var pinned: [Memo] { found.filter(\.isPinned) }
    private var others: [Memo] { found.filter { !$0.isPinned } }

    var body: some View {
        List {
            // 搜索入口统一：列表头一格，筛本页这一份数据
            ModuleSearchField(prompt: "搜标题或内容", query: $query, label: "搜索备忘")

            if memos.isEmpty {
                // 空状态统一走 EmptyStateView，放在一张实色卡里（和客户簿、配送列表同一套）
                Section {
                    EmptyStateView(
                        icon: "note.text",
                        title: "还没有记下什么",
                        message: "老周爱走微信、冰柜保修电话、下批货的价——先写在这里，别靠记性。"
                    ) {
                        Button("写第一条") { showingAdd = true }
                            .buttonStyle(InkSolidButtonStyle())
                    }
                    .cardRow()
                }
            } else if found.isEmpty {
                Section {
                    ModuleSearchEmptyCard(
                        keyword: keyword,
                        hint: "换个词试试：标题和内容都会搜。"
                    ) {
                        query = ""
                    }
                }
            } else {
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
            .listStyle(.inset)
            .listSectionSpacing(Radius.gap)
            .paperBackground()
            .undoInset($undo)
            .navigationTitle(asPage ? "" : "备忘")
            // 四个 Tab 页 / 侧边栏的页都收起了系统导航栏；推入的编辑页自己再要回来
            .toolbar(asPage ? .hidden : .visible, for: .navigationBar)
            // 从侧边栏整屏打开：壁纸一通到底，页眉用 App 自己的
            .pageChrome("备忘", enabled: asPage) {
                PageActionButton(icon: "plus", label: "新建备忘") {
                    showingCreate = true
                }
                PageCloseButton(label: "关闭备忘") { dismiss() }
            }
            .toolbar {
                if !asPage {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showingCreate = true
                        } label: {
                            RoundIconLabel(icon: "plus")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("新建备忘")
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
            // 菜单文字一律墨色，不用品牌绿
            .tint(.primary)
            .confirmationDialog("新建备忘", isPresented: $showingCreate, titleVisibility: .hidden) {
                Button("写一条", systemImage: "square.and.pencil") { showingAdd = true }
                Button("语音备忘", systemImage: "mic") { showingVoice = true }
                Button("取消", role: .cancel) {}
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
            .presentationBlocker("memos", active: showingAdd || showingVoice || showingCreate)
    }

    // MARK: V5-A 分组行

    /// 一组的行：第一行圆上角、最后一行圆下角；左滑置顶，右滑删（4.5 秒撤销），点开就改
    @ViewBuilder
    private func rows(_ items: [Memo]) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, memo in
            NavigationLink {
                MemoEditorView(memo: memo)
            } label: {
                MemoRowView(memo: memo)
            }
            .cardRow(top: index == 0, bottom: index == items.count - 1)
            .swipeActions(edge: .leading) {
                Button(
                    memo.isPinned ? "取消置顶" : "置顶",
                    systemImage: memo.isPinned ? "pin.slash" : "pin"
                ) {
                    Haptics.tap()
                    memo.isPinned.toggle()
                    SaveHelper.save(context, "置顶备忘")
                }
                .tint(Brand.color)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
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
        parts.append("左滑置顶，右滑删除")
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
        SaveHelper.save(context, "这条备忘")
        Haptics.success()
    }

    private func delete(_ memo: Memo) {
        Feedback.play(.deleted)
        // 先抄一份：撤销时按原样重建（id 会变，内容不变）
        let snapshot = memo.snapshot
        context.delete(memo)
        SaveHelper.save(context, "删除备忘")
        withAnimation(Motion.slide(reduceMotion)) {
            undo = UndoBanner(message: "已删除备忘「\(snapshot.title.isEmpty ? "无标题" : snapshot.title)」") {
                snapshot.restore(in: context)
            }
        }
    }
}

// MARK: - 侧边栏打开的独立页

/// 备忘作为「一页」打开：整屏、页眉自带关闭（点条目推入编辑页）。
/// 侧边栏那一条走这里，待办页尾部那张小卡也走这里——一处备忘页，不再套两层弹窗。
struct MemoPageView: View {
    var body: some View {
        NavigationStack {
            MemoListView(asPage: true)
        }
        .pageBackground()
    }
}

// MARK: - 一行备忘

/// 三级层次：标题（粗黑，两行）→ 摘要（次要墨，两行）→ 时间（再轻一档，等宽数字）
struct MemoRowView: View {
    let memo: Memo

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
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
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 编辑备忘

struct MemoEditorView: View {
    @Bindable var memo: Memo

    var body: some View {
        Form {
            Section {
                TextField("标题（可选）", text: $memo.title, axis: .vertical)
                    .lineLimit(1...3)
                    .font(.headline)
            }

            Section("内容") {
                TextField("写点什么…", text: $memo.content, axis: .vertical)
                    .lineLimit(8...)
                    .frame(minHeight: 180, alignment: .topLeading)
                VoiceFill(text: $memo.content)
            }
        }
        .navigationTitle("备忘")
        .navigationBarTitleDisplayMode(.inline)
        // 从备忘页 / 全局搜索推入：和客户详情同款，显式把导航栏返回按钮要回来
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    memo.isPinned.toggle()
                } label: {
                    Label(
                        memo.isPinned ? "取消置顶" : "置顶",
                        systemImage: memo.isPinned ? "pin.slash" : "pin"
                    )
                }
            }
        }
        .onChange(of: memo.title) { _, _ in memo.updatedAt = .now }
        .onChange(of: memo.content) { _, _ in memo.updatedAt = .now }
        .paperBackground()
    }
}

// MARK: - 新建备忘

struct AddMemoView: View {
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
        guard SaveHelper.save(context, "这条备忘") else { return }
        Haptics.success()
        dismiss()
    }
}
