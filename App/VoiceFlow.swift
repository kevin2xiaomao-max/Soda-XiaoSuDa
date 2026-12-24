import SwiftUI
import SwiftData

// MARK: - 语音记账：录音药丸 → shimmer 整理 → 解析结果错峰滑入

/// 语音页的四档
enum VoiceStage: Equatable {
    /// 底部辉光 + 字幕条 + 「聆听中」药丸
    case recording
    /// 停下来了：短暂 shimmer 整理态
    case processing
    /// 解析结果一行行滑进来，药丸缩成「重录」
    case parsed
    /// 没听清、没权限：说清楚，能重录
    case trouble(String)
}

/// 语音记一笔的整页：点麦克风形变成红色录音药丸，说完一段 shimmer，
/// 然后金额 / 客户 / 类型 / 待收逐行错峰滑入；确认交给原来那张确认卡。
struct VoiceRecordSheet: View {
    let onConfirm: (EntryDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query(sort: [SortDescriptor(\Customer.createdAt)])
    private var customers: [Customer]

    @State private var dictation = SpeechDictation()
    @State private var stage: VoiceStage = .recording
    @State private var elapsed: TimeInterval = 0
    /// 底部辉光这一层：停止后还要多留半秒，把「向内收缩」演完
    @State private var glowVisible = false
    @State private var glowCollapsed = false
    /// 玻璃胶囊：先摆成收起的小圆钮，再长出来（果冻弹簧）
    @State private var capsuleOn = false
    /// 已经滑进来的结果行数 0…4
    @State private var rowsIn = 0
    @State private var parsed: VoiceEntryParser.Parsed?
    @State private var matched: Customer?
    @State private var hints = LedgerHints("")
    /// 逐字流出的转写（识别结果是成串来的，这里按字追上）
    @State private var typing = ""
    /// 连点不排队：每次重录 / 停止都递增，旧的等待链看到号变了就退出
    @State private var token = 0
    @State private var typingTask: Task<Void, Never>?

    private var timeText: String {
        let total = Int(elapsed)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private var trimmedTranscript: String {
        (dictation.transcript.isEmpty ? typing : dictation.transcript)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            // 录音时不摆中间那些卡片：这一刻只有底边辉光、字幕条和药丸
            if stage == .recording {
                Text("说完点右下角的方块，这句话会被拆成金额、客户、类型和收没收钱。")
                    .font(.footnote)
                    .foregroundStyle(Ink.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                pillArea
                transcriptCard
                resultArea
            }

            Spacer(minLength: 0)

            if stage != .recording {
                footer
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .pageBackground()
        .overlay(alignment: .bottom) { recordingDock }
        .tint(.primary)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task { await begin() }
        .onChange(of: dictation.transcript) { _, new in
            stream(new)
        }
        .onChange(of: dictation.phase) { _, phase in
            switch phase {
            case .denied:
                stage = .trouble("没有麦克风或语音识别权限。可以在设置里开，或者关掉这页手动记一笔。")
                shutDock()
            case .failed(let message):
                if stage == .recording {
                    stage = .trouble(message)
                    // 麦克风没启起来：别把底边的绿光留在“听不到”那页上
                    shutDock()
                }
            case .idle:
                // 识别自己被收尾（说完没点停止、切后台、来电打断）：照样进整理态
                guard stage == .recording else { return }
                if !trimmedTranscript.isEmpty {
                    finishRecording()
                } else if let reason = dictation.lastStop,
                          reason == .interruption || reason == .background {
                    stage = .trouble(
                        reason == .interruption
                        ? "被打断了（来电或别的 App 占了麦克风），这次没听到内容。点「重录」再来一遍。"
                        : "切到后台时停了，这次没听到内容。点「重录」再来一遍。"
                    )
                    shutDock()
                }
            default:
                break
            }
        }
        .onDisappear {
            token += 1
            typingTask?.cancel()
            dictation.reset()
            glowVisible = false
            glowCollapsed = false
        }
    }

    // MARK: 抬头

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("语音记一笔")
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                Text(statusLine)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Button {
                dictation.reset()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.primary)
                    .frame(width: 34, height: 34)
                    .glassControl(Circle())
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("关闭语音记一笔")
        }
    }

    private var statusLine: String {
        switch stage {
        case .recording:
            return dictation.isListening ? "正在听，说完点方块停下" : "正在打开麦克风…"
        case .processing:
            return "听完了，正在把这句话拆成账目…"
        case .parsed:
            return "拆好了，核对一下，不对就重录"
        case .trouble(let message):
            return message
        }
    }

    // MARK: 药丸

    @ViewBuilder
    private var pillArea: some View {
        switch stage {
        case .recording:
            EmptyView()
        case .processing:
            processingPill
        case .parsed:
            retakeChip
        case .trouble:
            VStack(alignment: .leading, spacing: 12) {
                retakeChip
                if dictation.needsSettings {
                    SpeechSettingsButton(title: "打开设置，开启麦克风与语音识别")
                }
            }
        }
    }

    /// 处理态：同一颗药丸褪成中性玻璃，一条高光来回扫
    private var processingPill: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Ink.secondary)

            Text("整理中")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.primary)

            ShimmerSweep(shape: Capsule(style: .continuous))
                .frame(height: 4)
                .frame(width: 90)
                .padding(.leading, 2)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 60)
        .glassControl(Capsule(style: .continuous), interactive: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("正在整理这句话")
    }

    /// 药丸缩成的一小片「重录」
    private var retakeChip: some View {
        Button {
            restart()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.clockwise")
                    .font(.caption.weight(.bold))
                Text("重录")
                    .font(.footnote.weight(.semibold))
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .contentShape(Capsule(style: .continuous))
            .glassControl(Capsule(style: .continuous))
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("重录")
        .accessibilityHint("再说一遍，重新拆一次")
    }

    // MARK: 录音时的底边（辉光 + 字幕条 + 药丸）

    /// 底部这一条：贴边辉光线（绿→青，随音量呼吸，火花上飘）、
    /// 实时字幕条，左下「聆听中」药丸，右边「完成」。
    /// 停止时整条向内收成一小段、字幕与药丸淡出，只留辉光演完那 0.4 秒。
    @ViewBuilder
    private var recordingDock: some View {
        if glowVisible {
            ZStack(alignment: .bottom) {
                VoiceEdgeGlow(level: dictation.level, collapsed: glowCollapsed)
                    .frame(height: 140)
                    .ignoresSafeArea(edges: .bottom)

                VStack(spacing: 12) {
                    VoiceCaptionBar(
                        text: typing,
                        placeholder: "说一句，比如「给王家阿婆送货一千二，还没收钱」",
                        listening: stage == .recording && dictation.isListening
                    )

                    // 录音主体：一块会伸缩的玻璃胶囊（第 23 轮那块）
                    // 左边的麦克风、中间的计时、右边的方块都在玻璃里；
                    // 录没录、录了几秒、此刻多大声，全由这一页交给它。
                    GeometryReader { geo in
                        LiquidGlassRecorder(
                            expandedWidth: min(GlassRecorder.expanded, geo.size.width),
                            input: GlassRecorderInput(
                                recording: stage == .recording && capsuleOn,
                                seconds: Int(elapsed),
                                level: dictation.level
                            ),
                            onStop: { _ in finishRecording() }
                        )
                        .position(x: geo.size.width / 2, y: GlassRecorder.height / 2)
                    }
                    .frame(height: GlassRecorder.height)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                // 内容（字幕、药丸、完成）先淡出，辉光自己再收缩
                .opacity(stage == .recording ? 1 : 0)
                .allowsHitTesting(stage == .recording)
                .animation(Motion.fade, value: stage)
            }
            .transition(.opacity)
        }
    }

    // MARK: 转写

    private var transcriptCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if stage == .processing && typing.isEmpty {
                skeleton
            } else if typing.isEmpty {
                Text(placeholderText)
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    Text(typing)
                        .font(stage == .recording ? .title3 : .body)
                        .foregroundStyle(stage == .parsed ? Ink.secondary : .primary)
                        .fixedSize(horizontal: false, vertical: true)

                    if stage == .recording {
                        Text("▍")
                            .font(.body)
                            .foregroundStyle(Color(uiColor: .systemRed))
                            .opacity(reduceMotion ? 0.6 : 1)
                    }
                }
            }

            if stage == .parsed {
                Text("这条转写不会存进账里，账里只留上面拆出来的内容。")
                    .font(.caption2)
                    .foregroundStyle(Ink.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light)
        .animation(Motion.fade, value: stage)
    }

    private var placeholderText: String {
        if case .trouble = stage {
            return "没听到内容。再说一遍，或者关掉这张页手输一笔。"
        }
        return "点一下麦克风开始说，比如「给王家阿婆送货一千二，还没收钱」。"
    }

    /// 整理中的三条骨架 + 一条扫过的光
    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(0..<3, id: \.self) { index in
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.10))
                    .frame(height: 11)
                    .frame(maxWidth: index == 2 ? 150 : .infinity, alignment: .leading)
                    .overlay {
                        ShimmerSweep(shape: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: 解析结果（错峰滑入）

    @ViewBuilder
    private var resultArea: some View {
        if stage == .parsed, let parsed {
            VStack(spacing: 0) {
                resultRow(index: 0, icon: "banknote", label: "金额", value: Money.text(parsed.amount), tint: nil, note: nil)
                resultRow(index: 1, icon: "person.crop.circle", label: "客户", value: matched?.nameLine ?? "散客（不记名）", tint: nil, note: nil)
                resultRow(
                    index: 2,
                    icon: parsed.isExpense ? "arrow.up.right" : "arrow.down.left",
                    label: "类型",
                    value: parsed.isExpense ? "支出 · \(parsed.category)" : "收款 · \(parsed.category)",
                    tint: nil,
                    note: nil
                )
                let paid = parsed.paid ?? 0
                let pending = !parsed.isExpense && (paid > 0 ? paid < parsed.amount : !parsed.isSettled)
                resultRow(
                    index: 3,
                    icon: pending ? "clock.badge.exclamationmark" : "checkmark.seal",
                    label: parsed.isExpense ? "支出状态" : "收款状态",
                    value: parsed.isExpense ? "已支出" : (paid > parsed.amount ? "请核对已付金额" : (pending ? "待收 " + Money.text(parsed.amount - paid) : "已收齐")),
                    tint: pending ? Warning.color : nil,
                    note: pending && paid > 0 ? "已收 " + Money.text(paid) : nil
                )
            }
            .glassCard(.strong)
            .accessibilityElement(children: .contain)
        }
    }

    private func resultRow(
        index: Int,
        icon: String,
        label: String,
        value: String,
        tint: Color?,
        note: String?
    ) -> some View {
        let shown = index < rowsIn
        return VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint ?? Ink.secondary)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.caption)
                        .foregroundStyle(Ink.tertiary)

                    Text(value)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint ?? .primary)
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)

                    if let note, shown {
                        Text(note)
                            .font(.caption2)
                            .foregroundStyle(Ink.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if index < 3 {
                Rectangle()
                    .fill(Paper.hairline)
                    .frame(height: 0.5)
                    .padding(.leading, 46)
            }
        }
        .opacity(shown ? 1 : 0)
        .offset(y: shown || reduceMotion ? 0 : 12)
        .animation(reduceMotion ? Motion.fade : Motion.snappy, value: rowsIn)
        .accessibilityElement(children: .combine)
    }

    // MARK: 底部

    private var footer: some View {
        VStack(spacing: 6) {
            Button {
                guard let parsed else { return }
                Haptics.tap()
                onConfirm(draft(from: parsed))
                dictation.reset()
                dismiss()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                    Text("核对账目")
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(InkSolidButtonStyle())
            .disabled(parsed == nil)
            .opacity(parsed == nil ? 0.45 : 1)
            .accessibilityHint("打开确认卡，核对后再存下")

            Text("点「记下来」还会先给你一张确认卡，核对完才落账。")
                .font(.caption2)
                .foregroundStyle(Ink.tertiary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: 节奏

    private func begin() async {
        guard stage == .recording else { return }
        dictation.start()
        glowCollapsed = false
        withAnimation(Motion.fade) { glowVisible = true }
        // 胶囊从收起的小圆钮长出来（果冻弹簧）；连点时旧的等待链不做事
        capsuleOn = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            guard stage == .recording else { return }
            capsuleOn = true
        }

        // 计时只在真的在听的时候走
        while !Task.isCancelled {
            if dictation.isListening {
                elapsed += 0.1
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// 底边那一层收掉：胶囊先缩回圆钮，辉光向内收，半秒后整层拆掉
    private func shutDock() {
        capsuleOn = false
        withAnimation(Motion.snappy) { glowCollapsed = true }
        token += 1
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(560))
            glowVisible = false
        }
    }

    /// 转写逐字追上识别结果（识别是成串来的，这里按字流出来）
    private func stream(_ text: String) {
        guard !text.isEmpty else {
            typing = ""
            return
        }
        // 识别修正了前面的字：直接换，不硬追
        guard text.hasPrefix(typing) else {
            typing = text
            return
        }
        typingTask?.cancel()
        typingTask = Task { @MainActor in
            while typing.count < text.count {
                guard !Task.isCancelled else { return }
                let end = text.index(text.startIndex, offsetBy: typing.count + 1)
                typing = String(text[text.startIndex..<end])
                try? await Task.sleep(for: .milliseconds(22))
            }
        }
    }

    /// 停止录音：辉光先向内收缩，同时给一段 shimmer，再让结果一行行滑进来
    private func finishRecording() {
        guard stage == .recording else { return }
        Haptics.tap()
        dictation.stop()
        stage = .processing
        // 胶囊缩回小圆钮，辉光同时向内收
        capsuleOn = false
        withAnimation(Motion.snappy) { glowCollapsed = true }
        token += 1
        let mine = token

        Task { @MainActor in
            // 收缩 + 淡出演完就把这一层拆掉（字幕、胶囊也跟着走）
            try? await Task.sleep(for: .milliseconds(560))
            glowVisible = false
        }

        Task { @MainActor in
            // shimmer 至少 0.55 秒；识别慢的话最多再等 2 秒
            try? await Task.sleep(for: .milliseconds(550))
            let deadline = Date().addingTimeInterval(2)
            while dictation.isActive, Date() < deadline {
                try? await Task.sleep(for: .milliseconds(80))
            }
            guard mine == token else { return }
            reveal(trimmedTranscript)
        }
    }

    /// 停下来了：解析 + 四行错峰
    private func reveal(_ text: String) {
        guard !text.isEmpty, let result = VoiceEntryParser.parse(text) else {
            stage = .trouble(text.isEmpty ? "没听清，请再说一遍。" : "这句话里没听出金额，再说一遍或者手动记一笔。")
            Haptics.warning()
            return
        }

        parsed = result
        hints = LedgerHints(text)
        let owners = LedgerMatch.owners(text, customers)
        matched = owners.count == 1 ? owners.first : nil
        rowsIn = 0
        stage = .parsed

        token += 1
        let mine = token
        Task { @MainActor in
            for row in 1...4 {
                try? await Task.sleep(for: .milliseconds(70))
                guard mine == token else { return }
                rowsIn = row
            }
            Haptics.success()
        }
    }

    /// 重录：清干净再来一遍（连点不会叠两条录音）
    private func restart() {
        token += 1
        typingTask?.cancel()
        typing = ""
        parsed = nil
        matched = nil
        rowsIn = 0
        elapsed = 0
        dictation.reset()
        stage = .recording
        Haptics.tap()
        glowCollapsed = false
        capsuleOn = false
        withAnimation(Motion.fade) { glowVisible = true }
        dictation.start()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            guard stage == .recording else { return }
            capsuleOn = true
        }
    }

    private func draft(from parsed: VoiceEntryParser.Parsed) -> EntryDraft {
        EntryDraft(
            amountText: parsed.amount.plainAmount,
            isExpense: parsed.isExpense,
            category: parsed.category,
            note: parsed.note,
            customer: matched,
            isSettled: parsed.isSettled,
            dueDate: parsed.isSettled
                ? nil
                : Calendar.current.date(byAdding: .day, value: 7, to: hints.date),
            date: hints.date, channel: hints.channel ?? "微信",
            paidText: parsed.paid?.plainAmount ?? ""
        )
    }
}

// MARK: - 声波

/// 一排随音量跳的小竖条：高矮由实时音量 + 一点正弦摆动决定。
/// 减弱动效 / 省电档：只按当前音量给一个静态高度，不摆。
struct WaveformBars: View {
    let level: Double
    let active: Bool
    let still: Bool
    var bars: Int = 9

    @Environment(\.visualQuality) private var quality

    private var frozen: Bool { still || !quality.animates || !active }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: frozen)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 3) {
                ForEach(0..<bars, id: \.self) { index in
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.92))
                        .frame(width: 3, height: height(index, t))
                }
            }
            .frame(height: 26)
            .animation(.linear(duration: 0.08), value: level)
        }
        .accessibilityHidden(true)
    }

    private func height(_ index: Int, _ t: TimeInterval) -> CGFloat {
        let base: CGFloat = 4
        let energy = CGFloat(max(0.16, min(1, level)))
        guard !frozen else { return base + energy * 20 }
        let wobble = (sin(t * 7 + Double(index) * 0.7) + 1) / 2
        return base + CGFloat(wobble) * energy * 22
    }
}

// MARK: - shimmer

/// 一条来回扫的高光（整理态、骨架行用）。
/// 减弱动效 / 省电档：不扫，只留一层淡淡的高光。
struct ShimmerSweep<S: Shape>: View {
    let shape: S

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality
    @State private var phase: CGFloat = -1

    private var still: Bool { reduceMotion || !quality.animates }

    var body: some View {
        GeometryReader { geo in
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .white.opacity(0.70), location: 0.5),
                    .init(color: .clear, location: 1)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: max(24, geo.size.width * 0.45))
            .offset(x: still ? geo.size.width * 0.22 : phase * geo.size.width * 1.2)
        }
        .clipShape(shape)
        .allowsHitTesting(false)
        .onAppear {
            guard !still else { return }
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) {
                phase = 1
            }
        }
    }
}

// MARK: - 小工具
