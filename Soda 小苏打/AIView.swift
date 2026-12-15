import SwiftUI
import SwiftData
import PhotosUI

enum AIMode {
    case assistant
    case morning
}

/// 这次解析走的是哪条路：规则认得准 / 真问了 AI / AI 没生效退回规则
enum ParseChannel: Equatable {
    case idle
    case rules
    case ai(String)
    case localFallback(String)

    var icon: String {
        switch self {
        case .idle, .rules: "wand.and.stars"
        case .ai: "sparkles"
        case .localFallback: "wifi.exclamationmark"
        }
    }

    /// 只有真用上 AI 时才上主色；退回规则一律中性墨色
    var usesAI: Bool {
        if case .ai = self { return true }
        return false
    }

    var tint: Color { usesAI ? Brand.color : Ink.secondary }

    var title: String {
        switch self {
        case .idle: "还没解析"
        case .rules: "本地规则认得准"
        case .ai(let model): "AI 解析 · \(model)"
        case .localFallback: "本地规则 · AI 这次没用上"
        }
    }

    var detail: String {
        switch self {
        case .idle:
            ""
        case .rules:
            "这句规则自己就能认，没花 token。结果照样要你在卡上确认。"
        case .ai:
            "只把这一句原话和客户名单里的名字发了出去，账本内容一概不上传。卡上的金额、分类、客户仍可逐项改。"
        case .localFallback(let reason):
            "\(reason)。已退回本地规则，结果一样要你确认。"
        }
    }
}

/// 打开助手时携带的请求（用 sheet(item:) 传，避免 seed 与 isPresented 同批更新时丢值）
struct AIRequest: Identifiable {
    let id = UUID()
    let seed: String?
    /// 别的入口（例：计算器）带来的现成确认卡：打开就把卡摆好，不经过解析
    var preset: [AICard] = []
}

/// Soda 小苏打助手：本地规则先认，拿不准的句子再交给设置里配的 AI
///
/// A-2 布局重组：三区结构（解析 / 脱敏 / OCR / 语音识别 / 保存链原样未动）
/// 1. 顶部状态区：服务商 / 模型 / 连接状态（已连接或未填 Key），余额默认隐藏、点开才显；
/// 2. 中间对话区：你说的 → AI 结果 → 确认卡 → 日常助手 / 问经营，仍在同一个 Form 里滚动；
/// 3. 底部统一输入栏：文字输入 + 语音（VoiceFill）+ 图片（PhotosPicker → Vision OCR）同一个 dock。
struct AIView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @Query(sort: [SortDescriptor(\Customer.createdAt)])
    private var customers: [Customer]

    /// 晨报拆解要用到当前未完成的待办和还没收到的钱
    @Query(filter: #Predicate<TodoItem> { $0.isDone == false })
    private var openTodos: [TodoItem]

    @Query(filter: #Predicate<LedgerEntry> { $0.isSettled == false && $0.isExpense == false })
    private var openReceivables: [LedgerEntry]

    /// 问经营问题要用到最近 30 天的账（汇总只取算出来的数字，不发原文）
    @Query(sort: [SortDescriptor(\LedgerEntry.date, order: .reverse)])
    private var allEntries: [LedgerEntry]

    let mode: AIMode
    let seed: String?
    /// 现成的确认卡（计算器这种「算好了，只差确认」的入口带进来）
    var preset: [AICard] = []

    @State private var input: String = ""
    /// 日常助手（查一下 / 天气 / 翻译 / 提醒）：和记账解析互不干扰
    @State private var assistant = AssistantModel()
    @State private var cards: [AICard] = []
    @State private var parsedOnce = false
    @State private var started = false
    /// 用户自己点了「都不要」：此时不该再显示「没拆出可记的内容」
    @State private var clearedByUser = false
    /// 这次是本地规则还是 AI 读的（只影响标注与提示，不影响落账）
    @State private var channel: ParseChannel = .idle
    @State private var parsing = false
    /// 这句话是用户这次让 Soda 读的原文：只用于对话区顶部那条「你说的」气泡
    @State private var lastAsked = ""

    /// 图片：选一张 → 本地 OCR 认出字 → 原文上屏（可对照）→ 再走同一条解析
    /// 改账：一句话定位到某一笔，摆出改前改后，确认才动
    @State private var editProposal: EditProposal?
    @State private var editBusy = false
    @State private var editNote: String?
    @State private var undo: UndoBanner?

    @State private var photoItem: PhotosPickerItem?
    @State private var ocrText: String?
    @State private var ocrBusy = false
    @State private var ocrNote: String?
    @State private var showFullOCR = true
    @State private var copyNote: String?
    /// DeepSeek 余额：状态区默认隐藏，点「查看余额」才露出来
    @State private var wallet = AIWallet.shared
    @State private var revealBalance = false
    /// 顶部状态区：服务商 / 模型名 / 有没有 Key（只读配置，不改配置）
    @State private var aiStatus = AISettingsSnapshot.load()

    var body: some View {
        NavigationStack {
            Form {
                if let seed {
                    Section {
                        Text(seed)
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                        if !cards.isEmpty {
                            Text("下面是按今天的账和待办排出来的顺序，点确认才会写进账本。")
                                .font(.caption)
                                .foregroundStyle(Ink.tertiary)
                        }

                        Text(cards.isEmpty
                             ? "晨报正文不进输入框（里面有笔数和金额，会被解析成一笔假账）。想记哪一条，在下面重新写一句。"
                             : "晨报正文不进输入框（里面有笔数和金额，会被解析成一笔假账）。已按急缓拆成 \(cards.count) 件，往下看逐条确认。")
                            .formNote()
                    } header: {
                        Text("晨报")
                    }
                }

                // 对话区 · 用户输入：这次让 Soda 读的那句话（只在已经读过之后摆出来）
                if !lastAsked.isEmpty {
                    Section {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "text.bubble")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Ink.secondary)
                                .padding(.top, 1)
                                .accessibilityHidden(true)

                            Text(lastAsked)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("你说的：\(lastAsked)")
                    } header: {
                        Text("你说的")
                    }
                }

                if editBusy {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView().controlSize(.small)
                            Text("正在账本里找那一笔…")
                                .font(.subheadline)
                                .foregroundStyle(Ink.secondary)
                        }
                    }
                }

                if let editProposal {
                    editSection(editProposal)
                }

                if let note = editNote {
                    Section {
                        Label(note, systemImage: "questionmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Button("还是记成一笔新的") {
                            editNote = nil
                            Task { await runParse(trimmedInput) }
                        }
                        .font(.subheadline)
                    } header: {
                        Text("没改成")
                    }
                }

                // 对话区 · AI 结果：这次是谁读的（本地规则 / AI / 退回规则）
                if channel != .idle {
                    Section {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: channel.icon)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(channel.tint)
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(channel.title)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                Text(channel.detail)
                                    .formNote()
                            }
                        }
                        .accessibilityElement(children: .combine)

                        // 这段解释也是「一条回复」：读出来比一行长字好懂
                        SpeakButton(
                            text: channel.title + "。" + channel.detail,
                            id: "ai-channel",
                            title: "朗读这段说明",
                            style: .row
                        )
                    } header: {
                        Text("AI 结果")
                    }
                }

                if let ocrText, !ocrText.isEmpty {
                    Section {
                        Text(ocrText)
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(Ink.secondary)
                            .textSelection(.enabled)
                            .lineLimit(showFullOCR ? nil : 3)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        HStack(spacing: 12) {
                            Button(showFullOCR ? "收起原文" : "展开原文") {
                                withAnimation(Motion.rows(reduceMotion)) { showFullOCR.toggle() }
                            }
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)

                            Spacer(minLength: 8)

                            Button {
                                UIPasteboard.general.string = ocrText
                                copyNote = "原文已复制。"
                                Haptics.tap()
                            } label: {
                                Label("复制原文", systemImage: "doc.on.doc")
                                    .font(.subheadline)
                                    .foregroundStyle(Ink.secondary)
                            }
                            .accessibilityLabel("复制识别到的原文")
                        }
                        .frame(minHeight: 44)

                        if let copyNote {
                            Text(copyNote)
                                .formNote()
                        }

                        Text("这段字是在这台手机上认的（Vision），原图没上传；发给 AI 的也只有这段字。逐条核对卡上的金额再落账。")
                            .formNote()
                    } header: {
                        Text("识别到的原文")
                    }
                }

                // 对话区 · 确认卡：确认才写入，取消零写入
                if !cards.isEmpty {
                    ForEach($cards) { $card in
                        cardSection($card)
                            // 确认卡从底部滑入 + 淡入，不直接出现
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .move(edge: .bottom).combined(with: .opacity)
                            )
                    }

                    Section {
                        Button("全部记进账本") { saveAll() }
                            .disabled(cards.isEmpty || !invalidCardIDs.isEmpty)
                        Button("都不要", role: .destructive) {
                            clearedByUser = true
                            withAnimation(Motion.slide(reduceMotion)) {
                                cards.removeAll()
                            }
                        }

                        if !invalidCardIDs.isEmpty {
                            Text("有 \(invalidCardIDs.count) 张卡的金额或已付填得不对，补好才能记账。")
                                .formNote()
                        }
                    }
                } else if parsedOnce && !clearedByUser {
                    Section {
                        // 空状态统一走 EmptyStateView（和今天/待办/经营同一套字号与呼吸图标）
                        EmptyStateView(
                            icon: "questionmark.circle",
                            title: "没拆出可记的内容",
                            message: "试着带上钱数，例如「进货 320」。"
                        )
                    }
                }

                // 还没读过任何东西时的引导（原来输入区那段说明搬进对话区，三区各自清楚）
                if !parsedOnce && cards.isEmpty && editProposal == nil && editNote == nil
                    && !editBusy && ocrText == nil && channel == .idle {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("说一句、说一段，或发张单据", systemImage: "sparkles")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)

                            Text("规则先认；拿不准的句子（一句多事、分类不明）才发给设置里配的 AI。图片先用 Vision 在本机认得字，只把认出来的文字发出去。两种读法都只是「填好卡」，确认后才落账。")
                                .font(.footnote)
                                .foregroundStyle(Ink.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                    }
                }

                AssistantSection(assistant: assistant)

                BusinessAskSection(entries: allEntries)
            }
            .navigationTitle("记点什么？")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .paperBackground()
            // 顶部状态区（紧凑，不随对话滚动）：服务商 / 模型 / 连接状态 + 余额按需展开
            .safeAreaInset(edge: .top, spacing: 0) { statusBar }
            .undoInset($undo)
            // 底部统一输入栏：文字 / 语音 / 图片三个入口同一个 dock
            .safeAreaInset(edge: .bottom, spacing: 0) { inputDock }
            // 卡片的进出都走同一个 spring
            .animation(Motion.slide(reduceMotion), value: cards.count)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .onAppear {
                aiStatus = AISettingsSnapshot.load()
                handleFirstAppear()
            }
            .onChange(of: scenePhase) { _, phase in
                // 从设置（A-3 配置页）回来时刷新状态区，只读配置
                guard phase == .active else { return }
                aiStatus = AISettingsSnapshot.load()
            }
            // 切走（关页、又弹了别的页）就停下：读一半跑掉比不读还恼人
            .onDisappear { VoiceReader.shared.stop() }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task { await runOCR(item) }
            }
            // 打开这页就刷一次余额；AI 调用后各服务会再刷一次
            .task { await wallet.refresh() }
            .alert("AI 余额不足 1 元", isPresented: topUpPrompt) {
                Button("去充值") {
                    Haptics.tap()
                    openURL(AIWalletAPI.topUpURL)
                }
                Button("先不用", role: .cancel) {}
            } message: {
                Text("DeepSeek 余额 \(wallet.snapshot?.totalText ?? "不足 1 元")。充值地址 platform.deepseek.com（top_up），充完回来点顶部那行余额就会刷新；这个提示每次余额掉到 1 元以下只弹一次。")
            }
        }
    }

    // MARK: - 顶部状态区（服务商 / 模型 / 连接状态；余额默认隐藏）

    private var statusReady: Bool { aiStatus.missing == nil }

    private var statusTitle: String {
        let provider = aiStatus.provider.title
        let model = aiStatus.model.isEmpty ? "未填模型" : aiStatus.model
        return "\(provider) · \(model)"
    }

    private var statusLine: String {
        guard let missing = aiStatus.missing else { return "已连接" }
        if missing == "没填 API Key" { return "未填 Key · 设置 → AI 接入" }
        return "\(missing) · 设置 → AI 接入"
    }

    private var statusBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: statusReady ? "sparkles" : "key.slash")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(statusReady ? Brand.color : Ink.secondary)
                    .frame(width: 30, height: 30)
                    .background(
                        (statusReady ? Brand.color : Ink.secondary).opacity(0.10),
                        in: Circle()
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    HStack(spacing: 5) {
                        Circle()
                            .fill(statusReady ? Brand.color : Ink.tertiary)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)

                        Text(statusLine)
                            .font(.caption2)
                            .foregroundStyle(Ink.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("AI 服务 \(aiStatus.provider.title)，模型 \(aiStatus.model.isEmpty ? "未填" : aiStatus.model)，\(statusLine)")

                Spacer(minLength: 8)

                Button {
                    Haptics.tap()
                    withAnimation(Motion.rows(reduceMotion)) { revealBalance.toggle() }
                    if revealBalance {
                        Task { await wallet.refresh(force: true) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: revealBalance ? "eye.slash" : "creditcard")
                            .font(.system(size: 11, weight: .semibold))
                        Text(revealBalance ? "收起" : "查看余额")
                            .font(.caption2.weight(.medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(Ink.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.05), in: Capsule(style: .continuous))
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(Paper.hairline, lineWidth: 0.75)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel(revealBalance ? "收起 AI 余额" : "查看 AI 余额")
            }

            if revealBalance {
                Rectangle()
                    .fill(Paper.hairline)
                    .frame(height: 0.5)

                AIWalletLine()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        // 状态卡属于普通卡片：液态降毛玻璃、毛玻璃 / 实色各按矩阵走；列表行不套玻璃
        .themeSurface(RoundedRectangle(cornerRadius: Radius.base, style: .continuous), role: .normalCard)
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        // 状态区底下垫整张页面令牌底，向上盖住导航栏那一段：滚动时正文不会从顶上透出来
        .background { PageBackgroundFill().ignoresSafeArea(edges: .top) }
    }

    // MARK: - 底部统一输入栏（文字 + 语音 + 图片）

    private var inputDock: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 常用说法 / 日常助手入口：点一句就填进输入框（不直接落账）
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    // 日常助手的四个入口：点一下就切到对应动作，不直接花钱
                    ForEach(AssistantModel.Mode.allCases) { option in
                        Button {
                            Haptics.tap()
                            withAnimation(Motion.rows(reduceMotion)) {
                                assistant.select(option)
                            }
                        } label: {
                            AISuggestionChip(
                                icon: option.icon,
                                text: option.chip,
                                tint: Brand.color,
                                isSelected: assistant.mode == option
                            )
                        }
                        .buttonStyle(.pressScale)
                        .accessibilityLabel("日常助手：\(option.chip)")
                    }

                    ForEach(suggestions, id: \.self) { line in
                        Button {
                            Haptics.tap()
                            input = line
                        } label: {
                            Text(line)
                                .font(.footnote)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .frame(minHeight: 36)
                                .background(Color.primary.opacity(0.06), in: Capsule(style: .continuous))
                                .overlay {
                                    Capsule(style: .continuous)
                                        .strokeBorder(Paper.hairline, lineWidth: 0.75)
                                }
                                .contentShape(Capsule(style: .continuous))
                        }
                        .buttonStyle(.pressScale)
                        .accessibilityLabel("填一句：\(line)")
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)

            // 文字输入 + 发送解析
            HStack(alignment: .bottom, spacing: 10) {
                TextField(
                    "说一句话，或把单据内容打进来。例：进货 320，还买了胶带 12",
                    text: $input,
                    axis: .vertical
                )
                .lineLimit(1...4)
                .font(.body)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    Color.primary.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                        .strokeBorder(Paper.hairline, lineWidth: 0.75)
                }

                Button {
                    parse()
                } label: {
                    Group {
                        if parsing {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "sparkles")
                                .font(.system(size: 16, weight: .semibold))
                        }
                    }
                }
                .buttonStyle(.solidCapsule(compact: true))
                .disabled(trimmedInput.isEmpty || parsing)
                .opacity(trimmedInput.isEmpty || parsing ? 0.4 : 1)
                .accessibilityLabel(parsing ? "正在让 AI 读" : "看看能记成什么")
            }

            // 语音入口 + 图片入口（底层 VoiceFlow / Vision OCR 链原样）
            HStack(alignment: .top, spacing: 12) {
                VoiceFill(text: $input, buttonTitle: "语音说")

                Spacer(minLength: 8)

                // 发图片：只手选照片，不问相册权限
                PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                    HStack(spacing: 6) {
                        if ocrBusy {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "text.viewfinder")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Brand.color)
                        }

                        Text(ocrBusy ? "正在认字…" : "图片")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Color.primary.opacity(0.06), in: Capsule(style: .continuous))
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(Paper.hairline, lineWidth: 0.75)
                    }
                    .contentShape(Capsule(style: .continuous))
                }
                .disabled(ocrBusy)
                .accessibilityLabel("选一张单据图片，在本机识字后再记账")
            }

            if let ocrNote {
                Text(ocrNote)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        // 输入栏是浮在页面底上的控件：液态 / 毛玻璃 / 实色三档按 themeSurface 矩阵走
        .themeSurface(RoundedRectangle(cornerRadius: Radius.card, style: .continuous), role: .floatingCapsule)
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { PageBackgroundFill().ignoresSafeArea(edges: .bottom) }
        .tint(.primary)
    }

    private var trimmedInput: String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 充值提示的开关：余额跌破 1 元时由 AIWallet 打开
    private var topUpPrompt: Binding<Bool> {
        Binding(
            get: { wallet.topUpPrompt },
            set: { wallet.topUpPrompt = $0 }
        )
    }

    /// 输入卡下面那排常用说法：跟着页面用法给（晨报拆解 / 平时记账）
    private var suggestions: [String] {
        if mode == .morning {
            return ["进货 320", "老周还欠 500", "今天收 860 现金", "买了两箱水 96"]
        }
        return ["进货 320", "收 860", "老周欠 500", "打车 18", "胶带 12 和打印纸 40"]
    }

    // MARK: 首次出现：从晨报拆出今日顺序

    /// 只执行一次；且只在带 seed（晨报入口）时清空输入框
    private func handleFirstAppear() {
        guard !started else { return }
        started = true
        clearedByUser = false
        guard seed != nil else {
            if !preset.isEmpty {
                withAnimation(Motion.slide(reduceMotion)) { cards = preset }
                parsedOnce = true
            }
            return
        }
        input = ""
        let plan = morningPlan()
        if !plan.isEmpty {
            withAnimation(Motion.slide(reduceMotion)) {
                cards = plan
            }
            parsedOnce = true
        }
    }

    /// 把「晨报」背后的真实待办与欠款排成一份顺序，生成可确认的待办卡
    private func morningPlan() -> [AICard] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        let overdue = openTodos
            .filter { todo in
                guard let due = todo.dueDate else { return false }
                return calendar.startOfDay(for: due) < today
            }
            .sorted { ($0.dueDate ?? .now) < ($1.dueDate ?? .now) }

        let dueToday = openTodos
            .filter { todo in
                guard let due = todo.dueDate else { return false }
                return calendar.isDate(due, inSameDayAs: today)
            }
            .sorted { ($0.dueDate ?? .now) < ($1.dueDate ?? .now) }

        // 没定日子的待办也要排进来：按录入时间先来后到
        let undated = openTodos
            .filter { $0.dueDate == nil }
            .sorted { $0.createdAt < $1.createdAt }

        // 兜底：日子在将来的待办也要能出现在计划里，否则晨报报了件数、卡却是空的
        let future = openTodos
            .filter { todo in
                guard let due = todo.dueDate else { return false }
                return calendar.startOfDay(for: due) > today
            }
            .sorted { a, b in
                let da = a.dueDate ?? .now
                let db = b.dueDate ?? .now
                if da != db { return da < db }
                return a.createdAt < b.createdAt
            }

        let overdueMoney = openReceivables
            .filter { $0.overdueDays != nil }
            .sorted { ($0.dueDate ?? $0.date) < ($1.dueDate ?? $1.date) }

        // 四组分别做成卡
        var overdueCards: [AICard] = []
        for todo in overdue {
            var card = AICard(kind: .todo, note: todo.title)
            card.planReason = "逾期 \(todo.overdueDays ?? 0) 天，排在前面"
            card.linkedTodoID = todo.id
            overdueCards.append(card)
        }

        var moneyCards: [AICard] = []
        for entry in overdueMoney {
            var card = AICard(
                kind: .todo,
                note: "催一下\(entry.customer?.name ?? "散客")的欠款 \(Money.text(entry.amount))"
            )
            card.planReason = "逾期 \(entry.overdueDays ?? 0) 天，钱还没到"
            moneyCards.append(card)
        }

        var todayCards: [AICard] = []
        for todo in dueToday {
            var card = AICard(kind: .todo, note: todo.title)
            card.planReason = "今天到期"
            card.linkedTodoID = todo.id
            todayCards.append(card)
        }

        var undatedCards: [AICard] = []
        for todo in undated {
            var card = AICard(kind: .todo, note: todo.title)
            card.planReason = "还没定日子，顺手排到今天"
            card.linkedTodoID = todo.id
            undatedCards.append(card)
        }

        var futureCards: [AICard] = []
        for todo in future {
            var card = AICard(kind: .todo, note: todo.title)
            if let due = todo.dueDate {
                card.planReason = "原定 \(due.shortDay)，也可以提前做"
            } else {
                card.planReason = "日子还没定"
            }
            card.linkedTodoID = todo.id
            futureCards.append(card)
        }

        // 轮流取：先每组各取一张（保证「今天到期」不会被逾期项挤掉），再补齐到 5 张
        let groups = [overdueCards, todayCards, moneyCards, undatedCards, futureCards]
        var plan: [AICard] = []
        let limit = 5
        var index = 0
        while plan.count < limit {
            var tookSomething = false
            for group in groups {
                guard plan.count < limit else { break }
                if index < group.count {
                    plan.append(group[index])
                    tookSomething = true
                }
            }
            if !tookSomething { break }
            index += 1
        }

        return plan
    }

    /// 这张待办卡对应的已有未完成待办（先按 id，再按标题）
    private func matchingTodo(for card: AICard) -> TodoItem? {
        guard card.kind == .todo else { return nil }
        if let id = card.linkedTodoID, let linked = openTodos.first(where: { $0.id == id }) {
            return linked
        }
        let title = card.note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        return openTodos.first { $0.title == title }
    }

    /// 金额没填 / 为 0，或者「已付」写了个不是数、比 0 还小的东西
    private func invalidAmount(_ card: AICard) -> Bool {
        guard card.kind == .entry else { return false }
        return card.amountValue <= 0 || card.paidIsInvalid
    }

    private var invalidCardIDs: Set<UUID> {
        Set(cards.filter(invalidAmount).map(\.id))
    }

    // MARK: 确认卡

    private func cardSection(_ card: Binding<AICard>) -> some View {
        Section {
            if card.wrappedValue.kind == .entry {
                // 分段确认卡：金额 / 分类 / 客户 / 已付待收 / 备注，一段一块
                entrySegments(card)
                    .listRowInsets(EdgeInsets())
            } else {
                TextField("要做什么", text: card.note, axis: .vertical)
                    .lineLimit(1...3)

                if let reason = card.wrappedValue.planReason {
                    Label(reason, systemImage: "arrow.up.arrow.down")
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                }
            }

            if card.wrappedValue.origin == .ai {
                Label("AI 读出来的，逐项核对后再落账", systemImage: "sparkles")
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
            }

            HStack {
                Text(card.wrappedValue.kind == .entry ? "记成一笔账" : "记成待办")
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)

                Spacer(minLength: 8)

                // 这一张卡自己就是一个「回复」：点一下当场读出来，再点停
                SpeakButton(
                    text: cardSpeech(card.wrappedValue),
                    id: "ai-card-\(card.wrappedValue.id.uuidString)",
                    title: "朗读这张卡"
                )

                Button("不要") {
                    withAnimation(Motion.rows(reduceMotion)) {
                        cards.removeAll { $0.id == card.wrappedValue.id }
                    }
                }
                .font(.caption)
                .foregroundStyle(Ink.secondary)
            }

            Text(cardFooter(card.wrappedValue))
                .formNote()
        } header: {
            Text(card.wrappedValue.kind == .entry
                 ? (invalidAmount(card.wrappedValue) ? "确认卡 · 账目 · 金额待补" : "确认卡 · 账目")
                 : "确认卡 · 待办")
        }
    }

    /// 一张确认卡说给人听的样子：类型 → 金额 → 分类 → 客户 → 已付/待收 → 备注。
    /// 只读卡上的字，不动账本。
    private func cardSpeech(_ card: AICard) -> String {
        if card.kind == .todo {
            var line = "待办：" + card.note
            if let reason = card.planReason { line += "，" + reason }
            return line
        }

        var parts: [String] = []
        parts.append(card.isExpense ? "支出" : "收款")
        parts.append(VoiceText.money(card.amountValue))
        parts.append("分类" + card.category)
        parts.append("客户" + (card.customerName ?? "散客"))

        if !card.isExpense {
            if card.paidIsInvalid {
                parts.append("已付金额还没填对")
            } else if card.paidValue >= card.amountValue, card.amountValue > 0 {
                parts.append("已收齐")
            } else if card.paidValue > 0 {
                parts.append("已付" + VoiceText.money(card.paidValue))
                parts.append("余款" + VoiceText.money(card.amountValue - card.paidValue) + "记待收")
            } else if card.isSettled {
                parts.append("已收齐")
            } else {
                parts.append("还没收到钱")
            }
        }

        let note = card.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty, note != card.category {
            parts.append("备注" + note)
        }
        return parts.joined(separator: "，")
    }

    /// 这一张确认卡的脚注：金额能改、已在待办里不新增、否则就是加进今天
    private func cardFooter(_ card: AICard) -> String {
        if card.kind == .entry {
            return "金额、分类、客户都可以在这里改，确认后才落账。"
        }
        if card.linkedTodoID != nil {
            return "这条已经在你待办里了，确认后会把日子定到今天，不新增一条。"
        }
        if matchingTodo(for: card) != nil {
            return "已有同样的待办，确认后会把日子定到今天，不新增一条。"
        }
        return "确认后会加进今天的待办。"
    }

    // MARK: 分段确认卡（账目）

    /// 账目确认卡拆成独立几段：金额 / 分类 / 客户 / 已付待收 / 备注。
    /// 每段一块、中间一道细线，不再是一堆 Picker 挤在一起；金额一段最大。
    private func entrySegments(_ card: Binding<AICard>) -> some View {
        VStack(spacing: 0) {
            cardSegment("金额") {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("¥")
                        .font(.title3)
                        .foregroundStyle(Ink.secondary)

                    TextField("0.00", text: card.amountText)
                        .keyboardType(.decimalPad)
                        .monospacedDigit()
                        .font(.title2.weight(.semibold))
                }

                if invalidAmount(card.wrappedValue) {
                    Text("金额要大于 0；「已付」只能填数字。")
                        .font(.caption)
                        .foregroundStyle(Warning.ink)
                }
            }

            segmentDivider

            cardSegment("分类") {
                Picker("类型", selection: card.isExpense) {
                    Text("收款").tag(false)
                    Text("支出").tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: card.wrappedValue.isExpense) { _, newValue in
                    let options = Categories.list(isExpense: newValue)
                    if !options.contains(card.wrappedValue.category) {
                        card.wrappedValue.category = options.first ?? card.wrappedValue.category
                    }
                    // 支出没有「未收」这个说法
                    if newValue { card.wrappedValue.isSettled = true }
                }

                Picker("分类", selection: card.category) {
                    ForEach(Categories.list(isExpense: card.wrappedValue.isExpense), id: \.self) { name in
                        Text(name).tag(name)
                    }
                }
                .pickerStyle(.menu)
            }

            segmentDivider

            cardSegment("客户") {
                Picker("客户", selection: card.customerName) {
                    Text("散客（不记名）").tag(String?.none)
                    ForEach(customers) { customer in
                        Text(customer.name).tag(Optional(customer.name))
                    }
                }
                .pickerStyle(.menu)
            }

            if !card.wrappedValue.isExpense {
                segmentDivider

                cardSegment("已付 / 待收") {
                    // 「已付」：客户当场掏了多少，剩下的自动记成待收
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("已付")
                            .foregroundStyle(Ink.secondary)
                        Spacer(minLength: 8)
                        Text("¥").foregroundStyle(Ink.secondary)
                        TextField("0", text: card.paidText)
                            .keyboardType(.decimalPad)
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 120)
                            .accessibilityLabel("已付金额")
                    }

                    if let split = card.wrappedValue.splitPreview {
                        Text("会记两笔：已收 \(Money.text(split.paid))，余款 \(Money.text(split.unpaid)) 记成待收（7 天后到期）。")
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if card.wrappedValue.paidValue > 0 {
                        Text("已付不小于总额，按收齐一笔记。")
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                    } else {
                        // 语音说「还没收钱」就得留成未收，不能默认已收
                        Toggle("还没收到钱", isOn: Binding(
                            get: { !card.wrappedValue.isSettled },
                            set: { card.wrappedValue.isSettled = !$0 }
                        ))
                    }
                }
            }

            segmentDivider

            cardSegment("备注") {
                TextField("备注（可选）", text: card.note, axis: .vertical)
                    .lineLimit(1...2)
            }
        }
    }

    /// 分段卡里的一段：小标题 + 内容，16 内距，段与段之间一道细线
    private func cardSegment<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Ink.tertiary)

            content()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var segmentDivider: some View {
        Rectangle()
            .fill(Paper.hairline)
            .frame(height: 0.5)
            .padding(.leading, 16)
    }

    // MARK: 解析（规则优先，拿不准才问 AI）

    private func parse() {
        let text = trimmedInput
        guard !text.isEmpty, !parsing, !editBusy else { return }
        parsedOnce = true
        clearedByUser = false
        copyNote = nil
        // 只用于对话区顶部「你说的」气泡展示，不参与解析
        lastAsked = text

        // 「刚才那笔改成 86」不是记新账，是改旧账
        if EditDetector.wantsEdit(text) {
            withAnimation(Motion.rows(reduceMotion)) { editProposal = nil }
            editNote = nil
            Task { await runEdit(text) }
            return
        }

        withAnimation(Motion.rows(reduceMotion)) { editProposal = nil }
        editNote = nil
        Task { await runParse(text) }
    }

    // MARK: 改账（定位 → 对比 → 确认 → 可撤销）

    /// 先拿本地规则找一份，再（配了 Key 的话）让 AI 核认一次；AI 不行就退本地的
    @MainActor
    private func runEdit(_ text: String) async {
        editBusy = true
        defer { editBusy = false }

        let recent = Array(allEntries.prefix(20))
        let local = EditRules.propose(text: text, entries: recent, customers: customers)
        let config = AISettingsSnapshot.load()

        if config.missing == nil {
            switch await AIEditService.propose(text: text, entries: recent, customers: customers, config: config) {
            case .success(let proposal):
                withAnimation(Motion.slide(reduceMotion)) {
                    cards.removeAll()
                    editProposal = proposal
                }
                Haptics.tap()
                return
            case .failure(let reason):
                if local == nil {
                    editNote = reason.message + "。换个说法：「刚才那笔改成 86」。"
                    return
                }
            }
        }

        guard let local else {
            editNote = "账本里没找到你说的那一笔。再具体一点：带上日子、客户，或者原来的金额。"
            return
        }
        withAnimation(Motion.slide(reduceMotion)) {
            cards.removeAll()
            editProposal = local
        }
        Haptics.tap()
    }

    /// 改前 → 改后 的确认卡
    private func editSection(_ proposal: EditProposal) -> some View {
        Section {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Brand.color)
                    .accessibilityHidden(true)
                Text(proposal.headline)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("要改的一笔，" + proposal.headline)

            ForEach(proposal.changed) { change in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(change.label)
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                        .frame(width: 64, alignment: .leading)

                    Text(change.before)
                        .font(.subheadline)
                        .foregroundStyle(Ink.tertiary)
                        .strikethrough(true, color: Ink.tertiary)

                    Image(systemName: "arrow.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Ink.tertiary)
                        .accessibilityHidden(true)

                    Text(change.after)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(change.label)，从 \(change.before) 改成 \(change.after)")
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: proposal.origin.usesAI ? "sparkles" : "text.magnifyingglass")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(proposal.origin.usesAI ? Brand.color : Ink.secondary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(proposal.origin.title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Ink.secondary)
                    Text(proposal.reason)
                        .formNote()
                    if proposal.origin.usesAI {
                        Text(proposal.origin.note)
                            .formNote()
                    }
                }
            }
            .accessibilityElement(children: .combine)

            Button {
                applyEdit(proposal)
            } label: {
                Label("就改这一笔", systemImage: "checkmark")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.subheadline.weight(.semibold))
            .disabled(proposal.isNoop)

            Button("不是这笔", role: .cancel) {
                withAnimation(Motion.slide(reduceMotion)) { editProposal = nil }
            }
            .font(.subheadline)

            Text("只有点了「就改这一笔」才会写进账本；改完底部有撤销，4 秒内能改回去。日期、客户、对账状态都不动。")
                .formNote()

            SpeakButton(
                text: proposalSpeech(proposal),
                id: "ai-edit",
                title: "朗读这次改动",
                style: .row
            )
        } header: {
            Text("确认卡 · 改账")
        }
    }

    /// 改账卡说给人听：要改哪一笔 + 每一项从什么改成什么
    private func proposalSpeech(_ proposal: EditProposal) -> String {
        var parts: [String] = ["要改的一笔：" + proposal.headline]
        for change in proposal.changed {
            parts.append("\(change.label)从 \(change.before) 改成 \(change.after)")
        }
        if !proposal.reason.isEmpty {
            parts.append(proposal.reason)
        }
        return parts.joined(separator: "，")
    }

    @MainActor
    private func applyEdit(_ proposal: EditProposal) {
        guard let entry = context.model(for: proposal.entryID) as? LedgerEntry else {
            withAnimation(Motion.slide(reduceMotion)) { editProposal = nil }
            editNote = "这一笔已经不在了，可能刚被删掉。"
            return
        }

        let before = EditApplier.snapshot(of: entry)
        EditApplier.apply(proposal, to: entry)
        guard SaveHelper.save(context, "改这一笔") else {
            EditApplier.restore(before, to: entry)
            editNote = "没写进账本，改动没生效。"
            return
        }

        Feedback.play(.saved)
        let summary = proposal.changed.map { "\($0.label)改成 \($0.after)" }.joined(separator: "，")
        withAnimation(Motion.slide(reduceMotion)) { editProposal = nil }
        undo = UndoBanner(message: "已改：\(summary)") {
            EditApplier.restore(before, to: entry)
            _ = SaveHelper.save(context, "撤销改动")
        }
    }

    // MARK: 图片 → 文字 → 解析

    /// 选完图：本地 OCR（Vision），原文上屏后直接走同一条解析管线
    @MainActor
    private func runOCR(_ item: PhotosPickerItem) async {
        guard !ocrBusy else { return }
        ocrBusy = true
        ocrNote = nil
        copyNote = nil
        defer { ocrBusy = false }

        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data)
        else {
            ocrNote = "这张图读不出来，换一张试试。"
            Haptics.warning()
            return
        }

        do {
            let result = try await ImageText.recognize(image: image)
            let tidy = OCRText.tidy(result.joined)
            guard !tidy.isEmpty else {
                ocrNote = "图里没认出字：太糊、太暗，或者只有画面没有文字。"
                Haptics.warning()
                return
            }

            ocrText = tidy
            input = tidy
            // 只用于对话区顶部「你说的」气泡展示，不参与解析
            lastAsked = tidy
            showFullOCR = false
            parsedOnce = true
            clearedByUser = false
            ocrNote = "认出 \(result.lines.count) 行，用了 \(result.milliseconds) 毫秒。"
            Haptics.success()

            await runParse(tidy, fromImage: true)
        } catch {
            ocrNote = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            Haptics.warning()
        }
    }

    /// 图片的本地兜底：一行一笔，只收认得出钱数的行。
    /// 商品名、合计、找零这些既不当账，也不能被当成待办（否则一张货单会冒出十条待办）。
    private func imageCards(for text: String) -> [AICard] {
        var result: [AICard] = []
        for line in OCRText.entryLines(text) {
            guard let parsed = VoiceEntryParser.parse(line) else { continue }
            result.append(
                AICard(
                    kind: .entry,
                    amountText: parsed.amount.plainAmount,
                    paidText: parsed.paid.map { $0.plainAmount } ?? "",
                    isExpense: parsed.isExpense,
                    category: parsed.category,
                    note: line,
                    customerName: CustomerMatcher.match(line, in: customers)?.name,
                    isSettled: parsed.isSettled
                )
            )
        }
        return result
    }

    /// 先算一份本地结果：万一 AI 没配置/超时/听不懂，直接拿它上屏，不用等
    @MainActor
    private func runParse(_ text: String, fromImage: Bool = false) async {
        let localCards = fromImage
            ? imageCards(for: text)
            : AICardFactory.cards(for: text, customers: customers)

        // 规则认得准：一个 token 都不花
        guard let gap = AIGate.gap(in: text) else {
            channel = .rules
            withAnimation(Motion.slide(reduceMotion)) { cards = localCards }
            return
        }

        let config = AISettingsSnapshot.load()
        if let missing = config.missing {
            channel = .localFallback(missing)
            withAnimation(Motion.slide(reduceMotion)) { cards = localCards }
            return
        }

        parsing = true
        let roster = customers.map(\.name)
        let outcome = await AIEntryService.parse(text: text, roster: roster, gap: gap, config: config)
        parsing = false

        switch outcome {
        case .ready(let items, let model):
            channel = .ai(model)
            withAnimation(Motion.slide(reduceMotion)) {
                cards = AIEntryFactory.cards(items: items, customers: customers, keep: localCards)
            }
        case .unusable(let reason):
            channel = .localFallback(reason)
            withAnimation(Motion.slide(reduceMotion)) { cards = localCards }
        }
    }

    private func saveAll() {
        guard invalidCardIDs.isEmpty else { return }
        for card in cards {
            if card.kind == .entry {
                let customer = customers.first { $0.name == card.customerName }
                // 拆不拆由卡自己算：已付 0 或已付满额都是一笔，中间那段才拆成已收 + 待收
                for part in card.ledgerParts() {
                    context.insert(
                        LedgerEntry(
                            amount: part.amount,
                            isExpense: card.isExpense,
                            category: card.category,
                            note: part.note,
                            date: .now,
                            isSettled: part.isSettled,
                            dueDate: part.isSettled
                                ? nil
                                : Calendar.current.date(byAdding: .day, value: 7, to: .now),
                            customer: customer,
                            nature: card.isExpense ? Business.nature(for: card.category) : ""
                        )
                    )
                }
            } else {
                let title = card.note.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { continue }
                // 已在待办里：把日子挪到今天（不新增），但保留原来的时刻
                if let existing = matchingTodo(for: card) {
                    if existing.title != title { existing.title = title }
                    let calendar = Calendar.current
                    let today = calendar.startOfDay(for: .now)
                    if let due = existing.dueDate {
                        // 本来就是今天：不动日子，免得把 14:30 这样的时刻抹成全天
                        if !calendar.isDate(due, inSameDayAs: today) {
                            let time = calendar.dateComponents([.hour, .minute], from: due)
                            existing.dueDate = calendar.date(
                                bySettingHour: time.hour ?? 0,
                                minute: time.minute ?? 0,
                                second: 0,
                                of: today
                            ) ?? today
                        }
                    } else {
                        existing.dueDate = today
                    }
                } else {
                    context.insert(
                        TodoItem(title: title, dueDate: Calendar.current.startOfDay(for: .now))
                    )
                }
            }
        }
        // 写不进去就留着这叠卡：确认过的内容不白丢
        guard SaveHelper.save(context, "这些确认卡") else { return }
        Feedback.play(.saved)
        withAnimation(Motion.slide(reduceMotion)) {
            cards.removeAll()
        }
        dismiss()
    }
}

/// 输入卡下面那排小胶囊（AI 入口 / 常用说法共用一个外形）
private struct AISuggestionChip: View {
    let icon: String?
    let text: String
    let tint: Color
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
            }

            Text(text)
                .font(.footnote)
                .lineLimit(1)
        }
        .foregroundStyle(isSelected ? tint : Color.primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 36)
        .background(Color.primary.opacity(0.06), in: Capsule(style: .continuous))
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(isSelected ? tint.opacity(0.55) : Paper.hairline, lineWidth: 0.75)
        }
        .contentShape(Capsule(style: .continuous))
    }
}

struct AICard: Identifiable {
    enum Kind {
        case entry
        case todo
    }

    let id = UUID()
    var kind: Kind
    var amountText: String = ""
    /// 客户当场已经掏出来的钱（「先付 86」）：0 或不填就是一分没付
    var paidText: String = ""
    var isExpense: Bool = true
    var category: String = "进货"
    var note: String = ""
    var customerName: String?
    /// 收款是不是已经收到：语音说「还没收钱」时不能默认已收
    var isSettled: Bool = true
    /// 从晨报拆出来时的排单理由（例如「逾期 6 天，排在前面」）
    var planReason: String?
    /// 从已有待办拆出来的卡：保存时改这条待办，而不是新增
    var linkedTodoID: PersistentIdentifier?
    /// 这张卡是本地规则读的还是 AI 读的：只用来在卡上标注，不影响落账
    var origin: AICardOrigin = .local
}

enum AICardOrigin {
    case local
    case ai
}

extension AICard {
    /// 落账的一笔：拆账时一张卡会变成两笔
    struct LedgerPart {
        let amount: Double
        let isSettled: Bool
        let note: String
    }

    private static func number(_ text: String) -> Double {
        Double(text.replacingOccurrences(of: ",", with: "")) ?? 0
    }

    var amountValue: Double { Self.number(amountText) }
    var paidValue: Double { Self.number(paidText) }

    /// 「已付」写了个不是数、或者负数——这种不能自己当 0 算，得让人改
    var paidIsInvalid: Bool {
        let trimmed = paidText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        guard let value = Double(trimmed.replacingOccurrences(of: ",", with: "")) else { return true }
        return value < 0
    }

    /// 要拆的话给出两笔的金额（已收 / 待收）；不需要拆就是 nil
    var splitPreview: (paid: Double, unpaid: Double)? {
        guard kind == .entry, !isExpense, !paidIsInvalid else { return nil }
        let total = amountValue
        let paid = paidValue
        guard total > 0, paid > 0, paid < total else { return nil }
        return (paid, total - paid)
    }

    /// 这张卡落账后的形态：
    /// - 已付 0：一笔，收没收看「还没收到钱」那个开关；
    /// - 已付满额（或多付）：一笔，按收齐算；
    /// - 中间的才拆成「已收 paid」+「待收 余款」两笔。
    func ledgerParts() -> [LedgerPart] {
        let total = amountValue
        guard kind == .entry, !paidIsInvalid, total > 0 else { return [] }

        if let split = splitPreview {
            let base = note.trimmingCharacters(in: .whitespacesAndNewlines)
            return [
                LedgerPart(amount: split.paid, isSettled: true, note: base),
                LedgerPart(
                    amount: split.unpaid,
                    isSettled: false,
                    note: base.isEmpty ? "余款" : base + " · 余款"
                )
            ]
        }

        let settled = isExpense ? true : (paidValue >= total ? true : isSettled)
        return [LedgerPart(amount: total, isSettled: settled, note: note)]
    }
}

/// 把一句话变成确认卡：解析 → 客户名匹配 → 一张卡一张卡地摆出来
/// （抽成工厂是为了让语料回归能跑同一条管线，而不是另写一份）
enum AICardFactory {
    static func cards(for input: String, customers: [Customer]) -> [AICard] {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        var result: [AICard] = []

        for clause in AIEngine.split(trimmed) {
            if let parsed = VoiceEntryParser.parse(clause) {
                result.append(
                    AICard(
                        kind: .entry,
                        amountText: parsed.amount.plainAmount,
                        paidText: parsed.paid.map { $0.plainAmount } ?? "",
                        isExpense: parsed.isExpense,
                        category: parsed.category,
                        note: clause,
                        customerName: CustomerMatcher.match(clause, in: customers)?.name,
                        isSettled: parsed.isSettled
                    )
                )
            } else if clause.count >= 2 {
                result.append(AICard(kind: .todo, note: clause))
            }
        }

        if result.isEmpty {
            result = [AICard(kind: .todo, note: trimmed)]
        }
        return result
    }
}

enum AIEngine {
    /// 复合意图：一句话里可能有多件事
    static func split(_ text: String) -> [String] {
        let separators = ["。", "；", ";", "\n", "，还有", "，然后", "，另外", "，顺便", "，还", "，又"]
        var parts = [text]
        for separator in separators {
            parts = parts.flatMap { $0.components(separatedBy: separator) }
        }
        return parts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
