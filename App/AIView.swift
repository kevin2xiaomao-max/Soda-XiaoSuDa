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
            "已在本机识别，请核对后保存。"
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

/// 上一轮动作：轻量提醒上的「重试」按它再跑一遍（页面层记录，不碰解析链）
private enum AITurn {
    case parse(String)
    case edit(String)
    case assistant
    case businessAsk(String)
    case businessAnalysis
}

/// Soda 小苏打助手：本地规则先认，拿不准的句子再交给设置里配的 AI
///
/// A-2 结构化重构（第二版）：
/// 1. 顶部：标题「AI 助手」+ 副标题「你的经营小帮手」+ 右上角设置入口；服务商 / 模型 / 连接状态只占轻量一行；
/// 2. 中间对话区：欢迎与四个快捷建议（仅空白对话时）→ 用户气泡 → 处理状态 → AI 回复 → 确认卡（AIEdit / 记账 / 待办）；
/// 3. 底部统一输入栏：文字 + 图片（PhotosPicker → Vision OCR）+ 语音（SpeechDictation）+ 发送，一个 dock 收口；
/// 4. 底层链一律复用：AICard / AICardFactory / AIGate / AIEntryService / AIEdit / ImageText / AssistantModel /
///    BusinessAI / BusinessDigest / SaveHelper / SwiftData 写入逻辑与确认机制原样未动。
struct AIView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var paperScheme
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @Query(sort: [SortDescriptor(\Customer.createdAt)])
    private var customers: [Customer]

    /// 晨报拆解 / 「整理今天待办」要用到当前未完成的待办和还没收到的钱
    @Query(filter: #Predicate<TodoItem> { $0.isDone == false })
    private var openTodos: [TodoItem]

    @Query(filter: #Predicate<LedgerEntry> { $0.isSettled == false && $0.isExpense == false })
    private var openReceivables: [LedgerEntry]

    /// 问经营问题 / 分析 / 今天收入要用到最近 30 天的账（汇总只取算出来的数字，不发原文）
    @Query(sort: [SortDescriptor(\LedgerEntry.date, order: .reverse)])
    private var allEntries: [LedgerEntry]

    let mode: AIMode
    let seed: String?
    /// 现成的确认卡（计算器这种「算好了，只差确认」的入口带进来）
    var preset: [AICard] = []

    @State private var input: String = ""
    @State private var shopMessages: [ShopQuestion] = []
    @State private var shopQuote: ShopQuote?
    @State private var quoteExpanded = false
    @State private var sendingQuote = false
    /// 键盘焦点：发出去就把键盘收起，让对话和确认卡整屏可读
    @FocusState private var inputFocused: Bool
    /// 日常助手（查一下 / 天气 / 翻译 / 提醒）：和记账解析互不干扰
    @State private var assistant = AssistantModel()
    @State private var cards: [AICard] = []
    @State private var parsedOnce = false
    @State private var started = false
    /// 用户自己点了「都不要」：此时不该再显示「没拆出可记的内容」
    @State private var clearedByUser = false
    /// 这次是本地规则还是 AI 读的（只影响标注与提示，不影响落账）
    @State private var channel: ParseChannel = .idle
    @State private var preparingParse = false
    @State private var parsing = false
    /// 这句话是用户这次让 Soda 读的原文：只用于对话区用户气泡展示
    @State private var lastAsked = ""

    /// 图片：选一张 → 本地 OCR 认出字 → 原文上屏（可对照）→ 再走同一条解析
    /// 改账：一句话定位到某一笔，摆出改前改后，确认才动
    @State private var editProposal: EditProposal?
    @State private var editBusy = false
    @State private var editNote: String?
    @State private var undo: UndoBanner?

    @State private var checkRepeated = false
    private var possibleRepeat: Bool {
        var seen = Set<String>()
        for card in cards where card.kind == .entry {
            let key = "\(card.isExpense)|\(card.amountValue)|\(card.customerName ?? "")|\(card.category)"
            if !seen.insert(key).inserted { return true }
        }
        return false
    }
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var history = [ShopAnswer]()
    @State private var showingHistory = false
    @State private var draftReply = ""
    @State private var readSummary: BusinessDigest?
    @State private var followUp: String?
    @State private var photoProgress = ""
    @AppStorage("soda.ai.stream") private var streamAnswers = false
    private var awaitingDecision: Bool { !cards.isEmpty || editProposal != nil }
    @State private var showPhotoPicker = false
    @State private var ocrText: String?
    @State private var ocrBusy = false
    @State private var ocrNote: String?
    @State private var showFullOCR = true
    @State private var copyNote: String?

    /// 输入栏左侧的语音按钮：展开时把 MicControl 摆在输入栏上方（复用 SpeechDictation 原链）
    @State private var dictation = SpeechDictation()
    @State private var voiceExpanded = false
    @State private var voiceBase = ""

    /// 顶部状态行只读配置：服务商 / 模型 / 有没有 Key（余额与详细配置都在设置入口里）
    @State private var aiStatus = AISettingsSnapshot.load()
    @State private var showSettings = false
    @State private var showReminders = false

    /// 加号里选好的助手模式（查一下 / 翻译 / 提醒）：在输入栏上方挂一颗可取消的小胶囊
    @State private var armedMode: AssistantModel.Mode?

    /// 文本型回复（今天收入 / 经营问答 / 经营分析 / 今日待办为空）：对话区里的 AI 回复
    @State private var replyTitle: String?
    @State private var replyText: String?
    @State private var replyNote: String?
    @State private var replyBusy = false
    @State private var digestReady = false
    @State private var imageReady = false
    @State private var writePhase: SodaOperationPhase = .idle

    private var completedStages: [String] {
        if ocrBusy { return imageReady ? ["读取图片"] : [] }
        if sendingQuote { return [] }
        if replyBusy && digestReady && !parsing && !editBusy {
            return ["读取营业记录", "汇总近 30 天收支与待收"]
        }
        return []
    }

    /// DeepSeek 余额：只在设置入口里看；这里仅保留现有的低余额充值提示
    @State private var wallet = AIWallet.shared

    /// A-4 统一状态反馈：处理中任务句柄、轻量提醒、上一轮动作（重试用）
    @State private var notice: AINotice?
    @State private var parseTask: Task<Void, Never>?
    @State private var editTask: Task<Void, Never>?
    @State private var replyTask: Task<Void, Never>?
    @State private var ocrTask: Task<Void, Never>?
    @State private var generation = 0
    @State private var lastTurn: AITurn?

    var body: some View {
        mainPanel
            .onChange(of: replyText) { _, value in
                guard let value, !value.isEmpty, !lastAsked.isEmpty, !Privacy.isHidden else { return }
                history.insert(ShopAnswer(name: replyTitle ?? "问答", question: lastAsked, answer: value), at: 0)
                history = Array(history.prefix(20))
            }
            .onChange(of: Privacy.isHidden) { _, hidden in
                if hidden {
                    history.removeAll()
                    followUp = nil
                    shopQuote = nil
                    shopMessages.removeAll()
                    if isBusy { cancelCurrent() }
                }
            }
            .sheet(isPresented: $showingHistory) { ShopAnswerLog(items: $history) }
    }

    private var mainPanel: some View {
        ScrollView {
            conversation
        }
        .scrollDismissesKeyboard(.interactively)
        .paperBackground()
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .undoInset($undo)
        .safeAreaInset(edge: .bottom, spacing: 0) { inputDock }
        .animation(Motion.slide(reduceMotion), value: cards.count)
        .onChange(of: cards.isEmpty) { _, empty in
            if empty && writePhase == .failed { writePhase = .idle }
        }
        .photosPicker(
            isPresented: $showPhotoPicker,
            selection: $photoItems,
            maxSelectionCount: 5,
            selectionBehavior: .ordered,
            matching: .images,
            photoLibrary: .shared()
        )
        .sheet(isPresented: $showSettings) { AISettingsSheet().paperPresentation(inherited: paperScheme) }
        .sheet(isPresented: $showReminders) { AIRemindersSheet(assistant: assistant).paperPresentation(inherited: paperScheme) }
        .onAppear {
            aiStatus = AISettingsSnapshot.load()
            handleFirstAppear()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            aiStatus = AISettingsSnapshot.load()
        }
        .onChange(of: showSettings) { _, open in
            guard !open else { return }
            // 从设置回来刷新状态行与余额（只读配置）
            aiStatus = AISettingsSnapshot.load()
            if aiStatus.key == nil { wallet.invalidate() }
        }
        // 切走（关页、又弹了别的页）就停下：读一半跑掉比不读还恼人
        .onDisappear {
            if isBusy && !showSettings && !showingHistory && !showReminders && !showPhotoPicker { cancelCurrent() }
            VoiceReader.shared.stop()
            dictation.reset()
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            photoItems = []
            guard !isBusy, !awaitingDecision else { return }
            ocrTask?.cancel()
            let token = generation
            ocrTask = Task { @MainActor in
                guard token == generation, !Task.isCancelled else { return }
                await runOCR(items)
            }
        }
        .onChange(of: dictation.transcript) { _, newValue in
            guard voiceExpanded, !newValue.isEmpty else { return }
            input = TextJoin.append(voiceBase, newValue)
        }
        // 打开这页就刷一次余额；AI 调用后各服务会再刷一次（低余额提示逻辑原样）

    }

    // MARK: - 顶部：标题 / 副标题 / 设置入口 / 轻量状态行

    private var statusReady: Bool { aiStatus.missing == nil }

    private var statusSummary: String {
        let model = aiStatus.model.isEmpty ? "未填模型" : aiStatus.model
        let state = aiStatus.missing ?? "已配置"
        return "\(aiStatus.provider.title) · \(model) · \(state)"
    }

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text("AI 中心").font(PaperType.pageTitle).accessibilityAddTraits(.isHeader)
                Text(statusReady ? statusSummary : "在线服务待配置 · 可用本地功能")
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(2).truncationMode(.middle)
                    .accessibilityLabel(Text(statusSummary))
            }
            Spacer(minLength: 0)
            Button { showingHistory = true } label: { HeaderActionIcon(icon: "clock.arrow.circlepath") }
                .buttonStyle(.pressScale).accessibilityLabel("本次问答记录")
            Button {
                Haptics.tap()
                showSettings = true
            } label: {
                HeaderActionIcon(icon: "gearshape")
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("AI 服务设置")
            Button {
                Haptics.tap()
                dismiss()
            } label: {
                HeaderActionIcon(icon: "xmark")
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("关闭 AI 中心")
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background { PageBackgroundFill().ignoresSafeArea(edges: .top) }
    }

    // MARK: - 对话区

    private var conversation: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let seed {
                morningBanner(seed)
            }

            if !lastAsked.isEmpty {
                userBubble(Privacy.isHidden ? Privacy.mask : lastAsked)
            }

            // 余额不足 1 元：沿用 AIWallet 的一次性提示规则，改用轻量提醒，不拦弹窗
            if wallet.topUpPrompt {
                topUpNotice
            }

            if let notice {
                noticeView(notice)
            }

            if let busy = busyLabel {
                AIProcessingRow(text: busy, finished: completedStages).id(generation)
            }

            if let editProposal {
                if Privacy.isHidden { Text(SodaCopy.blocked) } else { editCard(editProposal) }
            }

            if let editNote {
                editNoteBlock(editNote)
            }

            if channel != .idle {
                channelReply
            }

            if let ocrText, !ocrText.isEmpty {
                if Privacy.isHidden { Text("已隐藏小票原文") } else { ocrBlock(ocrText) }
            }

            if !Privacy.isHidden { assistantReply }

            if let digest = readSummary {
                VStack(alignment: .leading, spacing: 12) {
                    Text("近 30 天 · 本机汇总").font(.headline)
                    LabeledContent("已收", value: Privacy.money(digest.settledIncome))
                    LabeledContent("支出", value: Privacy.money(digest.expense))
                    LabeledContent("待收", value: Privacy.money(digest.outstanding))
                    if digest.overdueCount > 0 { Text("其中 \(digest.overdueCount) 笔已逾期").font(.footnote) }
                }.padding(16).glassCard()
            }
            if replyBusy && !draftReply.isEmpty && !Privacy.isHidden {
                Text(draftReply).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let replyText {
                if Privacy.isHidden { Text("金额已隐藏，回复已收起。") }
                else {
                    replyBlock(title: replyTitle, text: replyText, note: replyNote)
                    if readSummary != nil && !isBusy && !awaitingDecision && followUp == nil {
                        Button("追问这条经营回复") {
                            shopQuote = nil
                            followUp = String(lastAsked.suffix(200))
                            armedMode = nil
                            inputFocused = true
                        }.buttonStyle(.bordered)
                    }
                }
            }

            if !cards.isEmpty {
                if Privacy.isHidden { Text(SodaCopy.blocked) } else { cardsBlock }
            }

            if showNothingFound {
                EmptyStateView(
                    icon: "questionmark.circle",
                    title: "没拆出可记的内容",
                    message: "试着带上钱数，例如「进货 320」。"
                )
            }

            if !Privacy.isHidden {
                ForEach(shopMessages) { message in
                    ShopQuestionCard(message: message, canQuote: !isBusy && !awaitingDecision,
                                     attached: shopQuote, quote: attachQuote) {
                        if shopQuote?.owner == message.id { shopQuote = nil }
                        shopMessages.removeAll { $0.id == message.id }
                        if message.question == lastAsked && replyText == nil {
                            lastAsked = shopMessages.first?.question ?? ""
                            if shopMessages.isEmpty { parsedOnce = false }
                        }
                    }
                }
            }

            if conversationEmpty {
                welcome
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 空白对话：欢迎语 + 一句用途提示 + 四个快捷建议（开始对话后自动隐藏）
    private var conversationEmpty: Bool {
        guard seed == nil else { return false }
        return shopMessages.isEmpty && lastAsked.isEmpty
            && !parsedOnce
            && cards.isEmpty
            && editProposal == nil
            && editNote == nil
            && ocrText == nil
            && channel == .idle
            && replyText == nil
            && assistant.answer.isEmpty
            && assistant.failure == nil
            && assistant.preview == nil
            && assistant.sources.isEmpty
            && !assistant.running
            && !replyBusy
            && !parsing
            && !editBusy
            && !ocrBusy
            && notice == nil
            && !wallet.topUpPrompt
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: SodaSpacing.module) {
            Button {
                Haptics.tap()
                startBusinessAnalysis(said: "分析经营情况")
            } label: {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Image(systemName: "chart.bar.xaxis").font(.title2).accessibilityHidden(true)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.headline).foregroundStyle(Brand.foreground(for: paperScheme))
                            .frame(width: 38, height: 38)
                            .background(Brand.tint(for: paperScheme), in: Circle())
                            .accessibilityHidden(true)
                    }
                    Text("分析最近 30 天的经营").font(PaperType.pageTitle)
                    Text(statusReady ? "发送脱敏汇总给 AI，分析收入、支出和待收款。" : "用本地规则汇总收入、支出和待收款。")
                        .font(.subheadline).foregroundStyle(Paper.onInkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading).foregroundStyle(Paper.onInk)
                .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .background(Paper.ink(for: paperScheme), in: RoundedRectangle(cornerRadius: Radius.card))
                .contentShape(Rectangle())
            }.buttonStyle(.pressScale)
            if !Privacy.isHidden {
                HStack(spacing: 12) {
                    Button { openShop("本月经营情况") } label: {
                        Label("本机查账", systemImage: "chart.xyaxis.line").frame(maxWidth: .infinity, minHeight: 44)
                    }
                    Button { openShop("增收试算") } label: {
                        Label("增收试算", systemImage: "slider.horizontal.3").frame(maxWidth: .infinity, minHeight: 44)
                    }
                }.buttonStyle(.bordered)
            }
            Text("常用操作").font(PaperType.headline).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                quickSuggestion(icon: "yensign.circle", title: "查看今天收入") {
                    runTodayIncome()
                }
                Divider().padding(.leading, 50)
                quickSuggestion(icon: "checklist", title: "整理今天待办") {
                    runTodayTodos(said: "整理今天待办")
                }
                Divider().padding(.leading, 50)
                quickSuggestion(icon: "text.viewfinder", title: "识别小票") {
                    showPhotoPicker = true
                }
            }
            .background(Paper.card, in: RoundedRectangle(cornerRadius: Radius.card))
            Label("记账前会先显示确认卡。核对金额和日期后，再保存到账本。", systemImage: "checkmark.shield")
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
    }

    private func quickSuggestion(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.headline).frame(width: 24).accessibilityHidden(true)
                Text(title).font(.body.weight(.medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .contentShape(Rectangle())
        }.buttonStyle(.pressScale).foregroundStyle(Color.primary)
    }

    private func morningBanner(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("晨报")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Ink.tertiary)

            // P1：晨报原文里带金额，藏金额时按同一份开关遮住（只改显示，不影响下面的拆解）
            Text(Privacy.text(text))
                .font(.subheadline)
                .foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)

            if !cards.isEmpty {
                Text("下面是按今天的账和待办排出来的顺序，点确认才会写进账本。")
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(cards.isEmpty
                 ? "晨报正文不进输入框（里面有笔数和金额，会被解析成一笔假账）。想记哪一条，在下面重新写一句。"
                 : "晨报正文不进输入框（里面有笔数和金额，会被解析成一笔假账）。已按急缓拆成 \(cards.count) 件，往下看逐条确认。")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func userBubble(_ text: String) -> some View {
        HStack(alignment: .top) {
            Spacer(minLength: 48)

            Text(text)
                .font(.body)
                .foregroundStyle(Color.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Color.primary.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                        .strokeBorder(Paper.hairline, lineWidth: 0.75)
                }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("你说的：\(text)")
    }

    /// 状态 C：AI 处理中，自然融进对话（一个小转圈 + 一句人话）
    private var busyLabel: String? {
        if ocrBusy { return photoProgress + (imageReady ? " 正在本机识字…" : " 正在读取图片…") }
        if editBusy { return "正在账本里找那一笔…" }
        if parsing { return "正在让 AI 读这句…" }
        if preparingParse { return "正在核对输入…" }
        if replyBusy {
            if sendingQuote { return "正在处理引用追问…" }
            guard digestReady else { return "正在汇总营业记录…" }
            return replyTitle == "经营分析" ? "正在生成经营分析…" : "正在生成经营回答…"
        }
        if assistant.running { return assistant.status.isEmpty ? "正在处理…" : assistant.status }
        return nil
    }

    // MARK: - A-4 统一状态反馈（轻量提醒 / 取消 / 重试）

    private var topUpNotice: some View {
        AIInlineNotice(
            kind: .balance,
            message: "AI 余额不足 1 元，AI 调用随时会被挡。",
            detail: "具体数字不在这里显示：到设置 → AI 服务 → 余额里点开查看。低于 5 元橙色提醒，低于 1 元提示充值；每次跌破 1 元只提醒一次。",
            primaryTitle: "去充值",
            primaryAction: {
                Haptics.tap()
                wallet.topUpPrompt = false
                openURL(AIWalletAPI.topUpURL)
            },
            secondaryTitle: "先不用",
            secondaryAction: { wallet.topUpPrompt = false }
        )
    }

    private func noticeView(_ item: AINotice) -> some View {
        AIInlineNotice(
            kind: item.kind,
            message: item.message,
            detail: item.detail,
            primaryTitle: noticeActionTitle(item.primary),
            primaryAction: item.primary.map { action in { handle(notice: action) } },
            secondaryTitle: noticeActionTitle(item.secondary),
            secondaryAction: item.secondary.map { action in { handle(notice: action) } }
        )
    }

    private func noticeActionTitle(_ action: AINotice.Action?) -> String? {
        switch action {
        case .retry: "重试"
        case .settings: "去设置"
        case .topUp: "去充值"
        case .pickPhoto: "重选图片"
        case .dismiss: "知道了"
        case nil: nil
        }
    }

    private func handle(notice action: AINotice.Action) {
        Haptics.tap()
        switch action {
        case .dismiss:
            notice = nil
        case .settings:
            notice = nil
            showSettings = true
        case .topUp:
            notice = nil
            if AIWalletAPI.isDeepSeek(base: AISettingsSnapshot.load().base) {
                openURL(AIWalletAPI.topUpURL)
            } else {
                showSettings = true
            }
        case .pickPhoto:
            guard !isBusy, !awaitingDecision else { return }
            notice = nil
            showPhotoPicker = true
        case .retry:
            notice = nil
            retryLastTurn()
        }
    }

    private func retryLastTurn() {
        guard let lastTurn, !isBusy, !awaitingDecision else { return }
        switch lastTurn {
        case .parse(let text):
            generation += 1
            parseTask?.cancel()
            scheduleParse(text, fromImage: ocrText == text)
        case .edit(let text):
            generation += 1
            editTask?.cancel()
            scheduleEdit(text)
        case .assistant:
            assistant.run()
        case .businessAsk(let question):
            askBusiness(question)
        case .businessAnalysis:
            startBusinessAnalysis(said: "分析经营情况")
        }
    }

    /// 取消当前处理：只作废页面层的异步结果（generation 加一），不碰任何解析 / OCR / 存储链；
    /// 取消后零写入，上一轮的确认卡原样保留。
    private func cancelCurrent() {
        Haptics.tap()
        draftReply = ""
        photoProgress = ""
        let wasAssistant = assistant.running
        generation += 1
        parseTask?.cancel(); parseTask = nil
        editTask?.cancel(); editTask = nil
        replyTask?.cancel(); replyTask = nil
        ocrTask?.cancel(); ocrTask = nil
        if wasAssistant { assistant.cancel() }
        preparingParse = false
        parsing = false
        editBusy = false
        replyBusy = false
        sendingQuote = false
        ocrBusy = false
        if !wasAssistant {
            notice = AINotice(
                kind: .info,
                message: "已取消这次处理，没有写入任何内容。",
                secondary: .dismiss
            )
        }
    }

    /// 失败类提醒统一补一句怎么办（只读，不改链）
    private func resolutionNote(_ kind: AINoticeKind) -> String? {
        switch kind {
        case .config: "到 AI 设置里填好服务商、API Key 和模型再来。"
        case .balance: "余额不够了，充值后再试。"
        case .network: "检查网络后再试一次。"
        case .ocr: "换一张更清楚的图片再试。"
        case .failed: "这次没拿到结果，可以重试或检查 AI 设置。"
        case .info, .success: nil
        }
    }

    private func aiAvatar(_ icon: String, tint: Color) -> some View {
        Image(systemName: icon)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 26, height: 26)
            .background(tint.opacity(0.10), in: Circle())
            .accessibilityHidden(true)
    }

    /// AI 解析通道说明（本地规则 / AI / 退回规则）
    private var channelReply: some View {
        HStack(alignment: .top, spacing: 12) {
            aiAvatar(channel.icon, tint: channel.tint)

            VStack(alignment: .leading, spacing: 4) {
                Text(channel.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.primary)

                Text(channel.detail)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                SpeakButton(
                    text: channel.title + "。" + channel.detail,
                    id: "ai-channel",
                    title: "朗读这段说明",
                    style: .row
                )
            }
        }
    }

    private func ocrBlock(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: SodaSpacing.group) {
            HStack(spacing: 8) {
                Image(systemName: "text.viewfinder")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Ink.secondary)
                    .accessibilityHidden(true)

                Text("识别到的原文")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Ink.secondary)
            }

            Text(text)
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
                    UIPasteboard.general.string = text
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
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
            }

            Text("这段字是在这台手机上认的（Vision），原图没上传；发给 AI 的也只有这段字。逐条核对卡上的金额再落账。")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeSurface(RoundedRectangle(cornerRadius: Radius.card, style: .continuous), role: .listRow)
    }

    private func replyBlock(title: String?, text: String, note: String?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            aiAvatar("sparkles", tint: Brand.color)

            VStack(alignment: .leading, spacing: 6) {
                if let title, !title.isEmpty {
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Ink.secondary)
                }

                Text(Privacy.text(text))
                    .font(.body)
                    .foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                if let note, !note.isEmpty {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SpeakButton(
                    text: text + (note.map { "。" + $0 } ?? ""),
                    id: "ai-reply",
                    title: "朗读这段回复",
                    style: .row
                )
            }
        }
    }

    // MARK: 日常助手（查一下 / 天气 / 翻译改文 / 提醒）——输入统一来自底部输入栏

    @ViewBuilder
    private var assistantReply: some View {
        if let failure = assistant.failure {
            let kind = AINoticeKind.classify(failure)
            let resolved = assistant.resolvedMode(for: assistant.text)
            let extra: String? = (resolved == .search || resolved == .translate)
                ? "这次没有结果，也没拿 AI 的记忆凑一个答案。"
                : nil
            AIInlineNotice(
                kind: kind,
                message: failure,
                detail: [resolutionNote(kind), extra].compactMap { $0 }.joined(separator: " "),
                primaryTitle: kind == .config ? "去设置" : "重试",
                primaryAction: {
                    Haptics.tap()
                    if kind == .config {
                        showSettings = true
                    } else {
                        assistant.run()
                    }
                },
                secondaryTitle: kind == .config ? nil : "去设置",
                secondaryAction: kind == .config ? nil : {
                    Haptics.tap()
                    showSettings = true
                }
            )
        }

        if let preview = assistant.preview {
            reminderPreview(preview)
        }

        if !assistant.answer.isEmpty {
            assistantAnswerBlock
        }

        ForEach(assistant.sources) { hit in
            sourceRow(hit)
        }

        if let note = assistant.note {
            Text(note)
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        if let reminderNote = assistant.reminderNote {
            Text(reminderNote)
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        if !assistant.sources.isEmpty || !assistant.answer.isEmpty {
            Button("清掉这次的结果") {
                withAnimation(Motion.rows(reduceMotion)) {
                    assistant.answer = ""
                    assistant.sources = []
                    assistant.note = nil
                    assistant.failure = nil
                    assistant.copied = false
                }
            }
            .font(.footnote)
            .foregroundStyle(Ink.secondary)
            .frame(minHeight: 36)
            .accessibilityLabel("清掉这次的结果")
        }
    }

    private var assistantAnswerBlock: some View {
        HStack(alignment: .top, spacing: 12) {
            aiAvatar("sparkles", tint: Brand.color)

            VStack(alignment: .leading, spacing: SodaSpacing.group) {
                Text(Privacy.text(assistant.answer))
                    .font(.body)
                    .foregroundStyle(Color.primary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 16) {
                    Button {
                        assistant.copyAnswer()
                    } label: {
                        Label(
                            assistant.copied ? "已复制" : "复制",
                            systemImage: assistant.copied ? "checkmark" : "doc.on.doc"
                        )
                        .font(.footnote)
                        .foregroundStyle(assistant.copied ? Brand.color : Ink.secondary)
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: 36)
                    .accessibilityLabel(assistant.copied ? "已复制" : "复制这段回答")

                    Spacer(minLength: 0)
                }

                SpeakButton(
                    text: assistant.answer,
                    id: "assistant-answer",
                    title: "朗读回答",
                    style: .row
                )
            }
        }
    }

    private func reminderPreview(_ preview: ReminderParser.Parsed) -> some View {
        HStack(alignment: .top, spacing: 12) {
            aiAvatar("bell.badge", tint: Brand.color)

            VStack(alignment: .leading, spacing: SodaSpacing.group) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(preview.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.primary)

                    Spacer(minLength: 8)

                    Text(preview.timeText)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(Ink.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("会提醒：\(preview.title)，\(preview.timeText)")

                Button {
                    Task { await assistant.commitReminder() }
                } label: {
                    Label("就这么定", systemImage: "bell.badge")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.solidCapsule)
                .accessibilityLabel("就这么定这条提醒")

                Text("确认后才排通知；时间认错了就改一句话重说。")
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
            }
        }
    }

    private func sourceRow(_ hit: WebHit) -> some View {
        Group {
            if let url = hit.url {
                Link(destination: url) {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "link")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Ink.tertiary)
                            .padding(.top, 2)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(hit.title)
                                .font(.footnote)
                                .foregroundStyle(Ink.link)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text(hit.host)
                                .font(.caption2)
                                .foregroundStyle(Ink.tertiary)
                        }

                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 36)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("来源：\(hit.title)，\(hit.host)")
            } else {
                Text(hit.title)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
            }
        }
    }

    // MARK: 改账确认卡（AIEdit）

    private func editNoteBlock(_ note: String) -> some View {
        AIInlineNotice(
            kind: .info,
            message: note,
            primaryTitle: lastAsked.isEmpty ? nil : "还是记成一笔新的",
            primaryAction: lastAsked.isEmpty ? nil : {
                Haptics.tap()
                let text = lastAsked
                editNote = nil
                guard !text.isEmpty else { return }
                lastTurn = .parse(text)
                generation += 1
                parseTask?.cancel()
                scheduleParse(text)
            },
            secondaryTitle: "知道了",
            secondaryAction: { editNote = nil }
        )
    }

    /// 改前 → 改后 的确认卡（内容与原来逐字一致，只换成对话卡容器）
    private func editCard(_ proposal: EditProposal) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("确认卡 · 改账")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Ink.tertiary)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Brand.color)
                    .accessibilityHidden(true)
                Text(proposal.headline)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.primary)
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
                        .font(PaperType.action)
                        .foregroundStyle(Color.primary)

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
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if proposal.origin.usesAI {
                        Text(proposal.origin.note)
                            .font(.footnote)
                            .foregroundStyle(Ink.secondary)
                            .fixedSize(horizontal: false, vertical: true)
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
            .buttonStyle(.solidCapsule)
            .disabled(proposal.isNoop)
            .opacity(proposal.isNoop ? 0.4 : 1)

            Button("不是这笔", role: .cancel) {
                withAnimation(Motion.slide(reduceMotion)) { editProposal = nil }
            }
            .font(.subheadline)
            .foregroundStyle(Ink.secondary)
            .frame(minHeight: 36)

            Text("只有点了「就改这一笔」才会写进账本；改完底部有撤销，4 秒内能改回去。日期、客户、对账状态都不动。")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)

            SpeakButton(
                text: proposalSpeech(proposal),
                id: "ai-edit",
                title: "朗读这次改动",
                style: .row
            )
        }
        .padding(16)
        .aiConfirmCardSurface()
    }

    // MARK: 确认卡（记账 / 待办）——确认才写入，取消零写入

    @ViewBuilder
    private var cardsBlock: some View {
        ForEach($cards) { card in
            confirmationCard(card)
                // 确认卡从底部滑入 + 淡入，不直接出现
                .transition(
                    reduceMotion
                        ? .opacity
                        : .move(edge: .bottom).combined(with: .opacity)
                )
        }

        VStack(spacing: 12) {
            Button {
                if possibleRepeat { checkRepeated = true } else { saveAll() }
            } label: {
                Text(writePhase == .working ? "正在保存…" : (writePhase == .failed ? "重试保存" : "全部记进账本"))
                    .font(PaperType.action)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.solidCapsule)
            .confirmationDialog("有金额、类别和客户相同的记录，请核对是否重复。", isPresented: $checkRepeated, titleVisibility: .visible) {
                Button("确认均为独立记录") { saveAll() }
                Button("返回核对", role: .cancel) {}
            }
            .disabled(!writePhase.canStart || isBusy || cards.isEmpty || !invalidCardIDs.isEmpty)
            .opacity(cards.isEmpty || !invalidCardIDs.isEmpty ? 0.4 : 1)

            if !invalidCardIDs.isEmpty {
                Text("有 \(invalidCardIDs.count) 张卡有空白待办或无效金额，请补好再确认。")
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button("都不要", role: .destructive) {
                clearedByUser = true
                withAnimation(Motion.slide(reduceMotion)) {
                    cards.removeAll()
                }
            }
            .font(.subheadline)
            .frame(minHeight: 36)
        }
        .padding(.top, 2)
    }

    private var showNothingFound: Bool {
        parsedOnce
            && !clearedByUser
            && cards.isEmpty
            && channel != .idle
            && editProposal == nil
            && editNote == nil
            && replyText == nil
            && assistant.answer.isEmpty
            && assistant.failure == nil
            && assistant.preview == nil
            && !assistant.running
            && !replyBusy
            && !parsing
            && !editBusy
            && ocrBusy == false
    }

    private func confirmationCard(_ card: Binding<AICard>) -> some View {
        let value = card.wrappedValue

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Text(confirmationHeader(value))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Ink.tertiary)

                Spacer(minLength: 8)

                SpeakButton(
                    text: cardSpeech(value),
                    id: "ai-card-\(value.id.uuidString)",
                    title: "朗读这张卡"
                )

                Button("不要") {
                    withAnimation(Motion.rows(reduceMotion)) {
                        cards.removeAll { $0.id == value.id }
                    }
                }
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 2)

            if value.kind == .entry {
                // 分段确认卡：金额 / 分类 / 客户 / 已付待收 / 备注，一段一块
                entrySegments(card)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("要做什么", text: card.note, axis: .vertical)
                        .lineLimit(1...3)

                    if let reason = value.planReason {
                        Label(reason, systemImage: "arrow.up.arrow.down")
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }

            if value.origin == .ai {
                Label("AI 读出来的，逐项核对后再落账", systemImage: "sparkles")
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }

            Text(value.kind == .entry ? "记成一笔账" : "记成待办")
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .padding(.horizontal, 16)
                .padding(.top, 12)

            Text(cardFooter(value))
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 12)
        }
        // 确认卡统一容器：普通卡片档（液态降毛玻璃 / 毛玻璃 / 实色），浅深都跟令牌走
        .aiConfirmCardSurface()
    }

    private func confirmationHeader(_ card: AICard) -> String {
        if card.kind == .entry {
            return invalidAmount(card) ? "确认卡 · 账目 · 金额待补" : "确认卡 · 账目"
        }
        return "确认卡 · 待办"
    }

    // MARK: - 底部统一输入栏（加号 / 麦克风 / 图片 · 文字 · 发送）

    private var trimmedInput: String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isBusy: Bool {
        preparingParse || parsing || editBusy || replyBusy || ocrBusy || assistant.running
    }

    private var canSend: Bool {
        !trimmedInput.isEmpty && !isBusy && !awaitingDecision
    }

    @AppStorage("soda.studio.v1.input") private var inputChoice = "inherit"
    @Environment(\.studioLocked) private var inputLocked
    @Environment(\.studioBase) private var inputBase
    private var dockMaterial: ThemeMaterial {
        inputLocked ? .solid : (ThemeMaterial(rawValue: inputChoice) ?? inputBase)
    }
    private var inputDock: some View {
        VStack(alignment: .leading, spacing: SodaSpacing.group) {
            if awaitingDecision {
                Text("请先确认或取消上方草稿，再开始下一次操作。").font(.footnote).padding(.horizontal)
            } else if let item = shopQuote, !Privacy.isHidden {
                HStack {
                    Button { quoteExpanded.toggle() } label: {
                        Label(item.label, systemImage: "text.quote").font(.footnote)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    Button { shopQuote = nil } label: {
                        Image(systemName: "xmark.circle").frame(width: 44, height: 44)
                    }.accessibilityLabel("移除引用并保留草稿")
                }.disabled(sendingQuote)
                if quoteExpanded {
                    Text(item.detail).font(.caption).foregroundStyle(.secondary).privacySensitive()
                }
            } else if let followUp {
                Button { self.followUp = nil } label: {
                    Label("追问将附上上一问题「\(followUp)」· 取消", systemImage: "xmark.circle")
                        .font(.footnote).lineLimit(2).padding(.horizontal)
                }
            }
            if voiceExpanded {
                MicControl(dictation: dictation) {
                    if dictation.isActive {
                        dictation.stop()
                        voiceBase = input
                    } else {
                        voiceBase = input
                        dictation.start()
                    }
                }
                .padding(.vertical, 2)
            }

            if let armed = armedMode {
                HStack(spacing: 8) {
                    armedChip(armed)
                    Text("这句按「\(armed.title)」处理")
                        .font(.caption2)
                        .foregroundStyle(Ink.tertiary)
                    Spacer(minLength: 0)
                }
            }

            if let ocrNote {
                Text(ocrNote)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            TextField("问问 Soda，或说一笔收支", text: $input, axis: .vertical)
                .focused($inputFocused)
                .lineLimit(1...4)
                .font(.body)
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, 12)
                .accessibilityLabel("输入问题或收支")
            HStack(spacing: 4) {
                plusButton.disabled(isBusy || awaitingDecision || followUp != nil || shopQuote != nil)
                photoButton.disabled(isBusy || awaitingDecision || followUp != nil || shopQuote != nil)
                micButton.disabled(isBusy && !voiceExpanded)
                Spacer(minLength: 0)
                if isBusy {
                    Button { if isBusy { cancelCurrent() } } label: {
                        Image(systemName: "stop.fill")
                            .foregroundStyle(Paper.onInk)
                            .frame(width: 44, height: 44)
                            .background(Paper.ink(for: paperScheme), in: Circle())
                    }.buttonStyle(.pressScale).accessibilityLabel("取消这次处理")
                } else {
                    sendButton
                }
            }
        }
        // 44pt 操作钮半径 22 + 12pt 内距。发送图形为 18 + 4 + 12。
        .padding(SodaSpacing.actions)
        .paperFloat(RoundedRectangle(cornerRadius: 22 + SodaSpacing.actions, style: .continuous), solid: Paper.card)
        .studioZone(.input)
        .padding(.horizontal, SodaSpacing.actions)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .top) { FloatingEdgeFade().studioZone(.input) }
        .background { if dockMaterial == .solid { PageBackgroundFill().ignoresSafeArea(edges: .bottom) } }
        .tint(.primary)
    }

    private var plusButton: some View {
        Menu {
            if !Privacy.isHidden {
                Button("本机查账", systemImage: "chart.xyaxis.line") { openShop("本月经营情况") }
                Button("增收试算", systemImage: "slider.horizontal.3") { openShop("增收试算") }
                Divider()
            }
            Button {
                Haptics.tap()
                showPhotoPicker = true
            } label: {
                Label("识别小票", systemImage: "text.viewfinder")
            }

            Button {
                Haptics.tap()
                runTodayTodos(said: "整理今天待办")
            } label: {
                Label("整理今天待办", systemImage: "checklist")
            }

            Button {
                Haptics.tap()
                runTodayIncome()
            } label: {
                Label("查看今天收入", systemImage: "yensign.circle")
            }

            Button {
                Haptics.tap()
                startBusinessAnalysis(said: "分析经营情况")
            } label: {
                Label("分析最近 30 天的经营", systemImage: "chart.bar.xaxis")
            }

            Divider()

            ForEach(AssistantModel.Mode.allCases) { option in
                Button {
                    Haptics.tap()
                    arm(option)
                } label: {
                    Label(option.title, systemImage: option.icon)
                }
            }

            Divider()

            Button {
                Haptics.tap()
                showReminders = true
            } label: {
                Label("我的提醒", systemImage: "bell")
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Ink.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("更多输入方式")
        .accessibilityHint("小票、待办、收入、经营分析、查一下、天气、翻译、提醒")
    }

    private func armedChip(_ mode: AssistantModel.Mode) -> some View {
        HStack(spacing: 5) {
            Image(systemName: mode.icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Brand.color)
                .accessibilityHidden(true)

            Text(mode.title)
                .font(.caption.weight(.medium))
                .foregroundStyle(Color.primary)

            Button {
                armedMode = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Ink.tertiary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("取消\(mode.title)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 2)
        .padding(.vertical, 2)
        .background(Color.primary.opacity(0.06), in: Capsule(style: .continuous))
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(Paper.hairline, lineWidth: 0.75)
        }
    }

    private var micButton: some View {
        Button {
            Haptics.tap()
            toggleVoice()
        } label: {
            Image(systemName: voiceExpanded ? "mic.fill" : "mic")
                .font(.system(size: 17, weight: .medium))
                .modifier(SodaListeningEffect(listening: dictation.isListening))
                .foregroundStyle(dictation.isActive ? Brand.color : Ink.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(voiceExpanded ? "结束语音输入" : "语音输入")
    }

    private var photoButton: some View {
        Button {
            Haptics.tap()
            showPhotoPicker = true
        } label: {
            Group {
                if ocrBusy {
                    LimberWait().controlSize(.mini)
                } else {
                    Image(systemName: "text.viewfinder")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Ink.secondary)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressScale)
        .disabled(ocrBusy)
        .accessibilityLabel("最多选五张小票，在本机识字后核对")
    }

    private var sendButton: some View {
        Button {
            sendCurrentInput()
        } label: {
            Image(systemName: "arrow.up")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Brand.onColor)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Brand.color.opacity(canSend ? 1 : 0.25)))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressScale)
        .disabled(!canSend)
        .accessibilityLabel("发送")
    }

    private func toggleVoice() {
        if voiceExpanded {
            voiceExpanded = false
            dictation.reset()
            voiceBase = ""
        } else {
            voiceBase = input
            voiceExpanded = true
            dictation.start()
        }
    }

    // MARK: - 发送与意图分发（不新增解析规则、不改底层链，只在页面层把入口收成一个）

    private func attachQuote(_ item: ShopQuote) {
        guard !Privacy.isHidden, !isBusy, !awaitingDecision else { return }
        armedMode = nil
        followUp = nil
        shopQuote = item
        quoteExpanded = true
        inputFocused = true
    }

    private func openShop(_ question: String) {
        guard !isBusy, !awaitingDecision, let message = ShopQuestion.intent(question) else { return }
        guard !Privacy.isHidden else { replyText = SodaCopy.blocked; return }
        beginTurn(question)
        armedMode = nil
        lastTurn = nil
        shopMessages.insert(message, at: 0)
    }

    private func sendQuote(_ item: ShopQuote, question: String) {
        guard !Privacy.isHidden, !isBusy, !awaitingDecision else { return }
        let config = AISettingsSnapshot.load()
        beginTurn(question)
        lastTurn = nil
        replyTitle = "引用追问"
        guard config.ready else {
            replyNote = "本机试算 · 未联网"
            replyText = "引用已保留。配置 AI 后可继续追问，也可以直接在卡片中调整参数。"
            return
        }
        let token = generation
        let draft = input
        replyBusy = true
        sendingQuote = true
        quoteExpanded = false
        replyTask?.cancel()
        replyTask = Task { @MainActor in
            defer { if token == generation { replyBusy = false; sendingQuote = false } }
            guard token == generation, !Task.isCancelled, !Privacy.isHidden else { return }
            let result = await AIChat.complete(
                system: "只根据用户引用回答。试算与真实收支分开，不把新增毛利当净利润。没有依据请说明，不执行操作。",
                user: "引用：" + item.detail + "\n追问：" + question, config: config, jsonMode: false)
            guard !Task.isCancelled, token == generation, !Privacy.isHidden else { return }
            switch result {
            case .success(let answer) where !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
                replyNote = "仅引用和问题 · " + config.model
                replyText = answer
                if input == draft { input = "" }
                if shopQuote == item { shopQuote = nil }
            default:
                replyText = "未获得回答。草稿和引用已保留，可调整后重试。"
            }
        }
    }

    private func sendCurrentInput() {
        let text = trimmedInput
        guard !text.isEmpty, !isBusy, !awaitingDecision else { return }
        if let reference = shopQuote {
            sendQuote(reference, question: text)
            return
        }
        if armedMode == nil && followUp == nil && !EditDetector.wantsEdit(text),
           ShopQuestion.intent(text) != nil {
            guard !Privacy.isHidden else {
                notice = AINotice(kind: .info, message: SodaCopy.blocked, secondary: .dismiss)
                return
            }
            input = ""
            openShop(text)
            return
        }
        if let previous = followUp {
            input = ""
            beginTurn(text)
            askBusiness("上次问：" + previous + "\n本次追问：" + text)
            return
        }
        Haptics.tap()
        input = ""
        let armed = armedMode
        armedMode = nil
        beginTurn(text)

        if let armed {
            runAssistant(armed, text: text)
            return
        }

        if EditDetector.wantsEdit(text) {
            parseLedger(text)
            return
        }

        if let mode = assistantMode(for: text) {
            runAssistant(mode, text: text)
            return
        }

        if isTodayTodoRequest(text) {
            runTodayTodos(said: text)
            return
        }

        if looksLikeBusinessQuestion(text) {
            askBusiness(text)
            return
        }

        if isSearchRequest(text) {
            runAssistant(.search, text: searchPayload(text))
            return
        }

        parseLedger(text)
    }

    /// 新的一轮：清掉上一轮的回复展示（确认卡原样保留，绝不静默丢弃未确认内容）
    private func beginTurn(_ text: String) {
        followUp = nil
        readSummary = nil
        draftReply = ""
        inputFocused = false
        parsedOnce = true
        clearedByUser = false
        copyNote = nil
        lastAsked = text
        editNote = nil
        editProposal = nil
        channel = .idle
        replyTitle = nil
        replyText = nil
        replyNote = nil
        ocrText = nil
        ocrNote = nil
        showFullOCR = true
        notice = nil
        generation += 1
        clearAssistantOutput()
    }

    private func clearAssistantOutput() {
        assistant.answer = ""
        assistant.status = ""
        assistant.failure = nil
        assistant.note = nil
        assistant.sources = []
        assistant.copied = false
        assistant.preview = nil
        assistant.reminderNote = nil
    }

    private func assistantMode(for text: String) -> AssistantModel.Mode? {
        if text.contains("提醒") || text.contains("叫我") { return .remind }
        if ["翻译", "译成", "润色", "缩写", "改写"].contains(where: { text.contains($0) }) { return .translate }
        if ["天气", "下雨", "气温", "几度", "带伞"].contains(where: { text.contains($0) }) { return .weather }
        return nil
    }

    private func isTodayTodoRequest(_ text: String) -> Bool {
        guard text.contains("待办") else { return false }
        return ["整理", "今天", "有哪些", "还有", "看看", "清单", "安排"].contains(where: { text.contains($0) })
    }

    private func looksLikeBusinessQuestion(_ text: String) -> Bool {
        let words = [
            "收入", "支出", "利润", "成本", "经营", "分析", "建议", "待收",
            "欠款", "欠", "逾期", "哪家", "赚", "账上", "这个月", "上月", "昨天", "收了"
        ]
        guard words.contains(where: { text.contains($0) }) else { return false }

        let hasAmount = VoiceEntryParser.firstAmount(in: text) != nil
        let explicitQuestion = text.contains("？") || text.contains("?")
        // 带了金额又不是问句：交给记账解析（「老周欠 500」「今天收 860」）
        if hasAmount && !explicitQuestion { return false }

        let questionWords = ["多少", "哪", "怎么", "为什么", "如何", "有没有", "是不是", "吗", "呢", "几"]
        let asks = explicitQuestion || questionWords.contains(where: { text.contains($0) })
        return asks
            || text.contains("分析经营")
            || text.contains("经营情况")
            || text.contains("今天收入")
            || text.contains("今天支出")
            || text.contains("今天收款")
    }

    private func isSearchRequest(_ text: String) -> Bool {
        let prefixes = ["查一下", "搜一下", "搜索", "帮我查", "帮我搜", "查查"]
        if prefixes.contains(where: { text.hasPrefix($0) }) { return true }
        return text.contains("搜一下")
    }

    private func searchPayload(_ text: String) -> String {
        let prefixes = ["帮我查一下", "帮我查", "帮我搜一下", "帮我搜", "搜索", "搜一下", "查一下"]
        for prefix in prefixes where text.hasPrefix(prefix) {
            let rest = String(text.dropFirst(prefix.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !rest.isEmpty { return rest }
        }
        return text
    }

    private func rewritePayload(_ text: String) -> String {
        let keywords = [
            "翻译一下", "翻译成英文", "翻译成中文", "翻译", "译成英文", "译成中文",
            "润色一下", "润色", "缩写一下", "缩写", "改写一下", "改写"
        ]
        for key in keywords where text.hasPrefix(key) {
            let rest = String(text.dropFirst(key.count))
                .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "：:，,")))
            if !rest.isEmpty { return rest }
        }
        return text
    }

    private func arm(_ option: AssistantModel.Mode) {
        switch option {
        case .weather:
            // 天气不用打字：点一下就查（走「小工具 → 天气」同一份数据）
            beginTurn("今天天气")
            runAssistant(.weather, text: "")
        case .search, .translate, .remind:
            armedMode = option
        }
    }

    private func runAssistant(_ mode: AssistantModel.Mode, text: String) {
        lastTurn = .assistant
        notice = nil
        assistant.select(mode)
        switch mode {
        case .weather:
            assistant.text = ""
        case .translate:
            if text.contains("润色") {
                assistant.rewrite = .polish
            } else if text.contains("缩写") {
                assistant.rewrite = .shorten
            } else {
                assistant.rewrite = .translate
            }
            assistant.text = rewritePayload(text)
        case .search:
            assistant.text = searchPayload(text)
        case .remind:
            assistant.text = text
        }
        assistant.run()
    }

    // MARK: - 三个快捷动作（复用现有链：BusinessDigest / BusinessAI / morningPlan / 账本统计）

    /// 查一下今天收入：和晨报、今天页同一口径（已收的收款），本地统计不联网
    private func runTodayIncome() {
        beginTurn("查一下今天收入")

        let calendar = Calendar.current
        let today = allEntries.filter { calendar.isDateInToday($0.date) }
        let settled = today.filter { !$0.isExpense && $0.isSettled }
        let income = settled.reduce(0) { $0 + $1.amount }
        let pending = today.filter { !$0.isExpense && !$0.isSettled }.reduce(0) { $0 + $1.amount }
        let expense = today.filter(\.isExpense).reduce(0) { $0 + $1.amount }

        var line = "今天收款 \(Privacy.money(income))"
        if !settled.isEmpty { line += "（\(settled.count) 笔）" }
        if pending > 0 { line += "，另有待收 \(Privacy.money(pending))" }
        line += "；今天支出 \(Privacy.money(expense))。"

        replyTitle = "今天收入"
        replyText = line
        replyNote = "根据本机账本汇总。"
    }

    /// 整理今天待办：复用晨报拆解（morningPlan）生成待办确认卡，确认后才写
    private func runTodayTodos(said: String) {
        beginTurn(said)
        let plan = morningPlan()
        guard !plan.isEmpty else {
            replyTitle = "今天待办"
            replyText = "今天没有待办。"
            replyNote = "本地读取现有待办，不新增、不修改。"
            return
        }
        withAnimation(Motion.slide(reduceMotion)) { cards = plan }
    }

    /// 分析经营情况：复用 BusinessDigest 脱敏汇总 + BusinessAI.analyze（失败退回本地规则）
    private func startBusinessAnalysis(said: String) {
        beginTurn(said)
        replyTitle = "经营分析"
        digestReady = false
        replyBusy = true
        lastTurn = .businessAnalysis
        replyTask?.cancel()
        let token = generation
        replyTask = Task { @MainActor in
            guard token == generation, !Task.isCancelled else { return }
            await performBusinessAnalysis()
        }
    }

    @MainActor
    private func performBusinessAnalysis() async {
        let gen = generation
        guard !Task.isCancelled else { return }
        defer { if gen == generation && !Task.isCancelled { replyBusy = false } }
        let digest = BusinessDigest.build(entries: allEntries)
        readSummary = digest
        digestReady = true
        let config = AISettingsSnapshot.load()
        let insight: BusinessInsight

        if config.ready {
            let outcome = await BusinessAI.analyze(digest: digest, config: config)
            guard gen == generation, !Task.isCancelled else { return }
            switch outcome {
            case .ready(let value):
                insight = value
            case .failed(let reason):
                insight = BusinessAI.localInsight(digest: digest, why: reason)
                let kind = AINoticeKind.classify(reason)
                notice = AINotice(
                    kind: kind,
                    message: "经营分析没用上 AI，已退回本地规则。",
                    detail: reason,
                    primary: kind == .config ? .settings : (kind == .balance ? .topUp : .retry),
                    secondary: kind == .config ? nil : .settings
                )
            }
        } else {
            insight = BusinessAI.localInsight(digest: digest, why: config.missing ?? "没配 AI")
            notice = AINotice(
                kind: .config,
                message: "还没配好 AI，先用本地规则分析。",
                detail: config.missing,
                primary: .settings
            )
        }

        guard gen == generation, !Task.isCancelled else { return }
        replyTitle = insight.source.title
        replyText = insightText(insight)
        replyNote = insight.source.note
        Haptics.tap()
    }

    private func insightText(_ insight: BusinessInsight) -> String {
        var lines: [String] = []
        if !insight.yesterday.isEmpty { lines.append(insight.yesterday) }
        lines.append(contentsOf: insight.anomalies)
        lines.append(contentsOf: insight.debts)
        if !insight.suggestion.isEmpty { lines.append("建议：" + insight.suggestion) }
        return lines.joined(separator: "\n")
    }

    /// 问经营的问题：复用 BusinessAI.answer / localAnswer（只发近 30 天脱敏汇总）
    private func askBusiness(_ question: String) {
        replyTitle = "经营问答"
        digestReady = false
        replyBusy = true
        lastTurn = .businessAsk(question)
        replyTask?.cancel()
        generation += 1
        let token = generation
        replyTask = Task { @MainActor in
            guard token == generation, !Task.isCancelled else { return }
            await performBusinessAsk(question)
        }
    }

    @MainActor
    private func performBusinessAsk(_ question: String) async {
        let gen = generation
        guard !Task.isCancelled else { return }
        defer { if gen == generation && !Task.isCancelled { replyBusy = false } }
        let digest = BusinessDigest.build(entries: allEntries)
        readSummary = digest
        digestReady = true
        let config = AISettingsSnapshot.load()

        if !config.ready {
            guard gen == generation, !Task.isCancelled else { return }
            replyTitle = "本地经营问答"
            replyText = BusinessAI.localAnswer(question: question, digest: digest)
            replyNote = "本地规则 · \(config.missing ?? "没配 AI")，没联网。"
            notice = AINotice(
                kind: .config,
                message: "还没配好 AI，先用本地规则回答。",
                detail: config.missing,
                primary: .settings
            )
            Haptics.tap()
            return
        }

        let outcome: Result<String, AIFailure>
        if streamAnswers {
            outcome = await BusinessAI.answer(question: question, digest: digest, config: config, suggestCard: true) { text in
                guard gen == generation, !Task.isCancelled else { return }
                draftReply = ShopCardEnvelope.preview(text)
            }
            if gen == generation { draftReply = "" }
        } else {
            outcome = await BusinessAI.answer(question: question, digest: digest, config: config, suggestCard: true)
        }
        guard gen == generation, !Task.isCancelled else { return }
        switch outcome {
        case .success(let answer):
            guard !Privacy.isHidden else { return }
            replyTitle = "经营问答 · 近 30 天"
            let body = ShopCardEnvelope.preview(answer).trimmingCharacters(in: .whitespacesAndNewlines)
            if let card = ShopCardEnvelope.decode(answer, question: question) {
                shopMessages.insert(card, at: 0)
                replyText = body.isEmpty ? "可在下方卡片继续查看。" : body
            } else {
                replyText = body.isEmpty ? "没有可用的分析内容。可从加号打开本机查账。" : body
            }
            replyNote = "AI 回答 · \(config.model)。只发出去近 30 天脱敏汇总和这个问题。"
            Haptics.success()
        case .failure(let reason):
            replyTitle = "本地经营问答"
            replyText = BusinessAI.localAnswer(question: question, digest: digest)
            replyNote = "本地规则 · AI 这次没用上：\(reason.message)"
            let kind = AINoticeKind.classify(reason.message)
            notice = AINotice(
                kind: kind,
                message: "AI 这次没用上，先用本地规则回答。",
                detail: reason.message,
                primary: kind == .config ? .settings : (kind == .balance ? .topUp : .retry),
                secondary: kind == .config ? nil : .settings
            )
            Haptics.warning()
        }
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
                note: "催一下\(entry.customer?.name ?? "散客")的欠款 \(Privacy.money(entry.amount))"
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
        return !card.amountValue.isFinite || card.amountValue <= 0 || card.paidIsInvalid
    }

    private var invalidCardIDs: Set<UUID> {
        Set(cards.filter { card in
            invalidAmount(card) || (card.kind == .todo && card.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }.map(\.id))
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
                        Text("会记两笔：已收 \(Privacy.money(split.paid))，余款 \(Privacy.money(split.unpaid)) 记成待收（7 天后到期）。")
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
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var segmentDivider: some View {
        Rectangle()
            .fill(Paper.hairline)
            .frame(height: 0.5)
            .padding(.leading, 16)
    }

    // MARK: 解析（规则优先，拿不准才问 AI）——原链接回

    // Capture identity before scheduling. Enter busy state before another tap can submit.
    private func scheduleParse(_ text: String, fromImage: Bool = false) {
        let token = generation
        preparingParse = true
        parseTask = Task { @MainActor in
            guard !Task.isCancelled, token == generation else { return }
            defer { if token == generation { preparingParse = false } }
            await runParse(text, fromImage: fromImage)
        }
    }

    private func scheduleEdit(_ text: String) {
        let token = generation
        editBusy = true
        editTask = Task { @MainActor in
            guard !Task.isCancelled, token == generation else { return }
            await runEdit(text)
        }
    }

    private func parseLedger(_ text: String) {
        parsedOnce = true
        clearedByUser = false
        copyNote = nil

        // 「刚才那笔改成 86」不是记新账，是改旧账
        if EditDetector.wantsEdit(text) {
            withAnimation(Motion.rows(reduceMotion)) { editProposal = nil }
            editNote = nil
            lastTurn = .edit(text)
            editTask?.cancel()
            scheduleEdit(text)
            return
        }

        withAnimation(Motion.rows(reduceMotion)) { editProposal = nil }
        editNote = nil
        lastTurn = .parse(text)
        parseTask?.cancel()
        scheduleParse(text)
    }

    // MARK: 改账（定位 → 对比 → 确认 → 可撤销）

    /// 先拿本地规则找一份，再（配了 Key 的话）让 AI 核认一次；AI 不行就退本地的
    @MainActor
    private func runEdit(_ text: String) async {
        let gen = generation
        editBusy = true
        defer { if gen == generation { editBusy = false } }

        let recent = Array(allEntries.prefix(20))
        let local = EditRules.propose(text: text, entries: recent, customers: customers)
        let config = AISettingsSnapshot.load()

        if config.missing == nil {
            switch await AIEditService.propose(text: text, entries: recent, customers: customers, config: config) {
            case .success(let proposal):
                guard gen == generation, !Task.isCancelled else { return }
                withAnimation(Motion.slide(reduceMotion)) {
                    cards.removeAll()
                    editProposal = proposal
                }
                Haptics.tap()
                return
            case .failure(let reason):
                guard gen == generation, !Task.isCancelled else { return }
                let kind = AINoticeKind.classify(reason.message)
                if local == nil {
                    editNote = reason.message + "。换个说法：「刚才那笔改成 86」。"
                    notice = AINotice(
                        kind: kind,
                        message: "改账没用上 AI。",
                        detail: reason.message,
                        primary: kind == .config ? .settings : .retry,
                        secondary: kind == .config ? nil : .settings
                    )
                    return
                }
                notice = AINotice(
                    kind: kind,
                    message: "AI 这次没用上，先用本地规则找到这一笔。",
                    detail: reason.message,
                    primary: kind == .config ? .settings : .retry,
                    secondary: kind == .config ? nil : .settings
                )
            }
        } else {
            notice = AINotice(
                kind: .config,
                message: "还没配好 AI，先用本地规则改账。",
                detail: config.missing,
                primary: .settings
            )
        }

        guard gen == generation, !Task.isCancelled else { return }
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
        guard !Privacy.isHidden, !isBusy, editProposal?.id == proposal.id else { return }
        guard let entry = context.model(for: proposal.entryID) as? LedgerEntry else {
            withAnimation(Motion.slide(reduceMotion)) { editProposal = nil }
            editNote = "这一笔已经不在了，可能刚被删掉。"
            return
        }

        let before = EditApplier.snapshot(of: entry)
        guard SaveHelper.transaction(context, "改这一笔", change: {
            EditApplier.apply(proposal, to: entry)
        }) else {
            editNote = "没写进账本，改动没生效。"
            return
        }

        Feedback.play(.saved)
        let summary = proposal.changed.map { "\($0.label)改成 \($0.after)" }.joined(separator: "，")
        withAnimation(Motion.slide(reduceMotion)) { editProposal = nil }
        undo = UndoBanner(message: "已改：\(summary)") {
            let current = EditApplier.snapshot(of: entry)
            EditApplier.restore(before, to: entry)
            guard SaveHelper.save(context, "撤销改动") else {
                EditApplier.restore(current, to: entry)
                return false
            }
            return true
        }
    }

    // MARK: 图片 → 文字 → 解析

    /// 选完图：本地 OCR（Vision），原文上屏后直接走同一条解析管线
    @MainActor
    private func runOCR(_ items: [PhotosPickerItem]) async {
        guard !isBusy, !awaitingDecision, !Task.isCancelled else { return }
        beginTurn("识别 \(items.count) 张小票")
        let gen = generation
        ocrBusy = true
        defer { if gen == generation { ocrBusy = false; photoProgress = "" } }
        var texts = [String]()
        var successful = [Int]()
        for (index, item) in items.enumerated() {
            guard gen == generation, !Task.isCancelled else { return }
            photoProgress = "\(index + 1)/\(items.count)"
            imageReady = false
            guard let data = try? await item.loadTransferable(type: Data.self),
                  gen == generation, !Task.isCancelled,
                  let image = UIImage(data: data) else { continue }
            imageReady = true
            if let result = try? await ImageText.recognize(image: image) {
                let tidy = OCRText.tidy(result.joined)
                if !tidy.isEmpty { texts.append(tidy); successful.append(index + 1) }
            }
        }
        guard gen == generation, !Task.isCancelled else { return }
        ocrBusy = false
        guard !texts.isEmpty else {
            notice = AINotice(kind: .ocr, message: "未能读出文字，请换一张清晰的小票。", primary: .pickPhoto, secondary: .dismiss)
            Haptics.warning()
            return
        }
        let tidy = texts.joined(separator: "\n\n")
        if texts.count != items.count {
            lastAsked = "仅识别出 \(texts.count)/\(items.count) 张小票，请核对遗漏"
        }
        ocrText = tidy
        showFullOCR = false
        let list = (1...items.count).map { "第\($0)张" + (successful.contains($0) ? "已识字" : "未识别") }
        ocrNote = list.joined(separator: "、") + "。请核对合计与重复项。"
        lastTurn = .parse(tidy)
        await runParse(tidy, fromImage: true)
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
        let gen = generation
        let localCards = fromImage
            ? imageCards(for: text)
            : AICardFactory.cards(for: text, customers: customers)

        // 规则认得准：一个 token 都不花
        guard let gap = AIGate.gap(in: text) else {
            guard gen == generation else { return }
            channel = .rules
            withAnimation(Motion.slide(reduceMotion)) { cards = localCards }
            return
        }

        guard gen == generation else { return }
        let config = AISettingsSnapshot.load()
        if let missing = config.missing {
            channel = .localFallback(missing)
            withAnimation(Motion.slide(reduceMotion)) { cards = localCards }
            notice = AINotice(
                kind: .config,
                message: "还没配好 AI，先用本地规则解析。",
                detail: missing,
                primary: .settings
            )
            return
        }

        parsing = true
        let outcome = await AIEntryService.parse(text: text, gap: gap, config: config)
        guard gen == generation, !Task.isCancelled else {
            if gen == generation { parsing = false }
            return
        }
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
            let kind = AINoticeKind.classify(reason)
            notice = AINotice(
                kind: kind,
                message: "AI 这次没用上，已退回本地规则。",
                detail: reason,
                primary: kind == .config ? .settings : (kind == .balance ? .topUp : .retry),
                secondary: kind == .config ? nil : .settings
            )
        }
    }

    @MainActor
    private func saveAll() {
        guard !Privacy.isHidden, writePhase.canStart, !isBusy, !cards.isEmpty, invalidCardIDs.isEmpty else { return }
        writePhase = .working
        var insertedTodos: [TodoItem] = []
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let now = Date.now
        let saved = SaveHelper.batch(context, "这些确认卡") {
        for card in cards {
            if card.kind == .entry {
                let customer = customers.first { $0.name == card.customerName }
                for part in card.ledgerParts() {
                    let entry = LedgerEntry(
                        amount: part.amount, isExpense: card.isExpense,
                        category: card.category, note: part.note, date: now,
                        isSettled: part.isSettled,
                        dueDate: part.isSettled ? nil : calendar.date(byAdding: .day, value: 7, to: now),
                        customer: customer,
                        nature: card.isExpense ? Business.nature(for: card.category) : ""
                    )
                    context.insert(entry)
                }
            } else {
                let title = card.note.trimmingCharacters(in: .whitespacesAndNewlines)
                if insertedTodos.contains(where: { $0.title == title }) { continue }
                if let existing = matchingTodo(for: card) {
                    existing.title = title
                    if let due = existing.dueDate {
                        if !calendar.isDate(due, inSameDayAs: today) {
                            let time = calendar.dateComponents([.hour, .minute], from: due)
                            existing.dueDate = calendar.date(bySettingHour: time.hour ?? 0,
                                minute: time.minute ?? 0, second: 0, of: today) ?? today
                        }
                    } else {
                        existing.dueDate = today
                    }
                } else {
                    let todo = TodoItem(title: title, dueDate: today)
                    context.insert(todo)
                    insertedTodos.append(todo)
                }
            }
        }
        }
        guard saved else {
            // batch 入口已拒绝脏上下文、失败已整批 rollback：卡片保留，重试不会重复插入
            writePhase = .failed
            return
        }
        writePhase = .succeeded
        Feedback.play(.saved)
        withAnimation(Motion.slide(reduceMotion)) { cards.removeAll() }
        dismiss()
    }

}

// MARK: - 设置入口（复用现有 AISettingsSection：服务商 / 地址 / Key / 模型 / 余额）

private struct AISettingsSheet: View {
    var body: some View {
        NavigationStack {
            SettingsDetailShell(title: "AI 服务") {
                List { AISettingsSection() }.settingsListChrome()
            }
        }
    }
}

// MARK: - 我的提醒（本地通知列表：复用 AssistantModel 的删除链）

private struct AIRemindersSheet: View {
    @Bindable var assistant: AssistantModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if assistant.reminders.isEmpty {
                        EmptyStateView(
                            icon: "bell.slash",
                            title: "还没有提醒",
                            message: "说一句「明早 8 点提醒进货」，确认后到点响一声。"
                        )
                    } else {
                        ForEach(assistant.reminders) { reminder in
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(reminder.title)
                                        .font(.subheadline)
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(2)

                                    Text(reminder.timeText + (reminder.isPast ? " · 已过" : ""))
                                        .font(.caption)
                                        .monospacedDigit()
                                        .foregroundStyle(Ink.secondary)
                                }

                                Spacer(minLength: 8)

                                Button {
                                    withAnimation(Motion.rows(reduceMotion)) {
                                        assistant.deleteReminder(reminder)
                                    }
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(Ink.secondary)
                                        .frame(width: 36, height: 36)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("删除提醒：\(reminder.title)")
                            }
                        }
                    }

                    Text("提醒只存在这台手机上（本机设置 + 系统本地通知），不联服务器、不进账本备份；过点的会标「已过」，随手能删。")
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    Text("我的提醒")
                }
            }
            .settingsListChrome()
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                PageHeader(title: "我的提醒", onBack: { dismiss() }) { EmptyView() }
            }
        }
        .presentationDetents([.medium, .large])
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
        return !value.isFinite || value < 0
    }

    /// 要拆的话给出两笔的金额（已收 / 待收）；不需要拆就是 nil
    var splitPreview: (paid: Double, unpaid: Double)? {
        guard kind == .entry, !isExpense, !paidIsInvalid else { return nil }
        let total = amountValue
        let paid = paidValue
        guard total.isFinite, paid.isFinite, total > 0, paid > 0, paid < total else { return nil }
        return (paid, total - paid)
    }

    /// 这张卡落账后的形态：
    /// - 已付 0：一笔，收没收看「还没收到钱」那个开关；
    /// - 已付满额（或多付）：一笔，按收齐算；
    /// - 中间的才拆成「已收 paid」+「待收 余款」两笔。
    func ledgerParts() -> [LedgerPart] {
        let total = amountValue
        guard kind == .entry, !paidIsInvalid, total.isFinite, total > 0 else { return [] }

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

private struct ShopAnswer: Identifiable {
    let id = UUID()
    var name: String
    let question: String
    let answer: String
}
private struct ShopAnswerLog: View {
    @Binding var items: [ShopAnswer]
    var body: some View {
        NavigationStack {
            SettingsDetailShell(title: "本次问答") {
                List {
                    Section {
                        if Privacy.isHidden { Text("金额隐藏期间暂停记录。") }
                        else if items.isEmpty { Text("暂无问答记录") }
                        else {
                            ForEach($items) { item in
                                VStack(alignment: .leading, spacing: SodaSpacing.group) {
                                    TextField("记录名称", text: item.name).font(.headline)
                                    Text(item.wrappedValue.question).font(.subheadline)
                                    Text(item.wrappedValue.answer).foregroundStyle(.secondary).textSelection(.enabled)
                                }.padding(.vertical, 6).settingsRow()
                            }.onDelete { items.remove(atOffsets: $0) }
                        }
                    } footer: { Text("只保留本次打开期间最近 20 条文字问答。可改标题、左滑删除，关闭 AI 中心后清空。") }
                }.settingsListChrome()
            }
        }
    }
}
