import SwiftUI

// MARK: - 经营页的 AI 分析

/// 经营页那张卡点开的整页：先让你看清「发出去的是什么」，再出结论。
struct BusinessInsightSheet: View {
    @Environment(\.dismiss) private var dismiss

    let entries: [LedgerEntry]
    let interval: Range<Date>
    let since: Date?

    @State private var insight: BusinessInsight?
    @State private var running = false
    @State private var showDigest = false
    @State private var config = AISettingsSnapshot.load()

    private var digest: BusinessDigest {
        BusinessDigest.build(entries: entries, interval: interval)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    statRow("交易总额（含待收）", Privacy.money(digest.income))
                    statRow("其中已收", Privacy.money(digest.settledIncome))
                    statRow("待收", Privacy.money(digest.outstanding))
                    statRow(
                        "逾期",
                        digest.overdueCount == 0
                            ? "没有"
                            : "\(digest.overdueCount) 笔 · \(Privacy.money(digest.overdueTotal))"
                    )

                    Button(showDigest ? "收起" : "看看发出去的是什么") {
                        withAnimation(.easeInOut(duration: 0.2)) { showDigest.toggle() }
                    }
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)

                    if showDigest && !Privacy.isHidden {
                        Text(digest.prompt)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(Ink.secondary)
                            .textSelection(.enabled)
                    }

                    Text("发出去之前已经脱敏：客户只用代号（客户A、客户B…），没有店名、电话、地址，也没有任何备注原文。")
                        .formNote()
                } header: {
                    Text(digest.scopeTitle)
                }
                .paperRowFill()

                Section {
                    Button {
                        Task { await run() }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                            Text(running ? "正在算…" : (config.ready ? "让 AI 分析" : "用本地规则分析"))
                            if running {
                                Spacer(minLength: 8)
                                ProgressView().controlSize(.small)
                            }
                        }
                    }
                    .disabled(running || Privacy.isHidden)

                    if !config.ready {
                        Text("还没配好 AI（\(config.missing ?? "缺配置")）。这一版直接用本地规则算，结论一样四条，只是不联网。")
                            .formNote()
                    }
                } header: {
                    Text("分析")
                }
                .paperRowFill()

                if let insight, !Privacy.isHidden {
                    Section {
                        // 两个小圆环：毛利率、待收回收率（百分比，不是金额）
                        HStack(alignment: .top, spacing: 20) {
                            RateRing(
                                title: "毛利率",
                                progress: grossMargin,
                                caption: grossMargin == nil ? "暂无可比实收" : "按启用日计算"
                            )

                            RateRing(
                                title: "待收回收率",
                                progress: recoveryRate,
                                caption: recoveryRate == nil ? "没有待收" : "已收 / 应收"
                            )

                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 2)

                        // 结论：一条一行、前面一颗小勾（清单式，不再分段标题 + 小圆点）
                        ForEach(Array(checklist(insight).enumerated()), id: \.offset) { _, line in
                            checklistRow(line)
                        }

                        // 播报：把这几条 ✓ 一口气读完（再点就是停）
                        SpeakButton(
                            text: Privacy.text(insightSpeech(insight)),
                            id: "insight-checklist",
                            title: "播报这几条",
                            style: .row
                        )

                        Text(insight.source.note)
                            .formNote()
                    } header: {
                        Text(insight.source.title)
                    }
                    .paperRowFill()

                    Section {
                        Button("再算一次") { Task { await run() } }
                            .disabled(running || Privacy.isHidden)
                    }
                    .paperRowFill()
                }
            }
            .paperBackground()
            .navigationTitle("AI 经营分析")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            // 关页就闭嘴：读一半跟到别的页面上去很吵
            .onDisappear { VoiceReader.shared.stop() }
            .onChange(of: Privacy.isHidden) { _, hide in
                if hide { showDigest = false; insight = nil; VoiceReader.shared.stop() }
            }
            .task {
                config = AISettingsSnapshot.load()
                // 一进来就把结论摆好：本地规则先算一份，配了 AI 的点「让 AI 分析」再覆盖。
                // 以前只有没配 Key 才自动摆，配了 Key 的人进来先看到一片空白，
                // 「✓ 清单 + 两个百分比圆环」要再点一下才出现。
                if insight == nil {
                    // 理由要跟顶部按钮的文案对得上：配了 AI 的人看到的是「还没点『让 AI 分析』」，
                    // 而不是默认的「没配 AI」（那样等于自己打自己脸）。
                    insight = BusinessAI.localInsight(
                        digest: digest,
                        why: config.ready
                            ? "还没点「让 AI 分析」，先用本地规则"
                            : (config.missing ?? "没配 AI")
                    )
                }
            }
        }
    }

    // MARK: 小件

    /// 结论清单：昨天的情况、异常、欠款、一条建议，按这个顺序摆
    private func checklist(_ insight: BusinessInsight) -> [String] {
        var lines: [String] = []
        if !insight.yesterday.isEmpty { lines.append(insight.yesterday) }
        lines.append(contentsOf: insight.anomalies)
        lines.append(contentsOf: insight.debts)
        if !insight.suggestion.isEmpty { lines.append("建议：" + insight.suggestion) }
        return lines
    }

    /// 播报用的那一句：就是这份 ✓ 清单，条与条之间用句号断开
    private func insightSpeech(_ insight: BusinessInsight) -> String {
        checklist(insight)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "。")
    }

    /// 清单里的一行：绿勾 + 中性文字（勾是「看过一条」，不把整行染绿）
    private func checklistRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Brand.color)
                .padding(.top, 1)
                .accessibilityHidden(true)

            Text(Privacy.text(text))
                .font(.subheadline)
                .foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: 所选区间内的两个比率
    private var windowEntries: [LedgerEntry] {
        entries.filter { interval.contains($0.date) }
    }

    /// 毛利率 = （收款 − 成本类支出）/ 收款（口径 B）；没有收款就是 nil
    private var grossMargin: Double? {
        let start = since.map { Calendar.current.startOfDay(for: $0) } ?? interval.lowerBound
        let summary = Business.summary(of: windowEntries.filter { $0.date >= start })
        guard summary.income > 0 else { return nil }
        let value = summary.grossProfit / summary.income
        return value.isFinite ? value : nil
    }

    /// 待收回收率 = 已收 / （已收 + 未收）
    private var recoveryRate: Double? {
        let income = windowEntries.filter { !$0.isExpense }
        let settled = income.filter(\.isSettled).reduce(0) { $0 + $1.amount }
        let unpaid = income.filter { !$0.isSettled }.reduce(0) { $0 + $1.amount }
        let total = settled + unpaid
        guard total > 0 else { return nil }
        return min(max(settled / total, 0), 1)
    }

    private func statRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(Ink.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func labeled(_ title: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Ink.tertiary)
            if let value {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bullet(_ text: String, tone: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(tone.opacity(0.55))
                .frame(width: 5, height: 5)
                .offset(y: -4)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func run() async {
        guard !running, !Privacy.isHidden else { return }
        running = true
        config = AISettingsSnapshot.load()
        let current = digest

        if !config.ready {
            insight = BusinessAI.localInsight(digest: current, why: config.missing ?? "没配 AI")
            running = false
            Haptics.tap()
            return
        }

        let result = await BusinessAI.analyze(digest: current, config: config)
        running = false
        guard !Privacy.isHidden else { return }
        switch result {
        case .ready(let value):
            insight = value
            Haptics.success()
        case .failed(let reason):
            // 失败不留白：直接退回本地，并且说明为什么
            insight = BusinessAI.localInsight(digest: current, why: reason)
            Haptics.warning()
        }
    }
}

// MARK: - 百分比小圆环

/// 一个百分比小圆环：底环 10% 的墨，进度环品牌绿，中间是整数百分比。
/// 没有基数（分母为 0）时中间显示「—」，环也不画。减弱动效时直接到位。
struct RateRing: View {
    let title: String
    /// 0…1；nil 表示这一项还没有基数
    let progress: Double?
    var caption: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var shown = false

    private var trimmed: CGFloat {
        CGFloat(min(max(progress ?? 0, 0), 1))
    }

    private var percentText: String {
        guard let progress else { return "—" }
        return String(format: "%.0f%%", progress * 100)
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.10), lineWidth: 6)

                Circle()
                    .trim(from: 0, to: shown ? trimmed : 0)
                    .stroke(Brand.color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                Text(percentText)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(progress == nil ? Ink.tertiary : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 58, height: 58)

            Text(title)
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            if let caption {
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(Ink.tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            progress == nil ? "\(title)：没有基数" : "\(title)：\(percentText)"
        )
        .onAppear {
            if reduceMotion {
                shown = true
            } else {
                withAnimation(Motion.snappy.delay(0.1)) { shown = true }
            }
        }
    }
}

// MARK: - 问经营的问题（AI 页里的一节）

struct BusinessAskSection: View {
    let entries: [LedgerEntry]

    @State private var question = ""
    @State private var answer: String?
    @State private var sourceNote: String?
    @State private var asking = false
    @State private var config = AISettingsSnapshot.load()

    private var digest: BusinessDigest { BusinessDigest.build(entries: entries) }

    private var trimmed: String { question.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Section {
            TextField("例：这个月哪家欠得最多？", text: $question, axis: .vertical)
                .lineLimit(1...3)

            Button {
                Task { await ask() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "text.bubble")
                    Text(asking ? "正在问…" : (config.ready ? "问一下" : "用本地规则答"))
                    if asking {
                        Spacer(minLength: 8)
                        ProgressView().controlSize(.small)
                    }
                }
            }
            .disabled(trimmed.isEmpty || asking)
            .accessibilityLabel("问一个经营问题")

            if let answer {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Privacy.text(answer))
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let sourceNote {
                        Text(sourceNote)
                            .formNote()
                    }
                }
                .accessibilityElement(children: .combine)

                // 这也是 AI 的一条回复：可以当场读出来
                SpeakButton(
                    text: Privacy.text(answer + (sourceNote.map { "。" + $0 } ?? "")),
                    id: "ai-answer",
                    title: "朗读这个回答",
                    style: .row
                )
            }

            Text("只答账上有的数：近 30 天脱敏汇总（客户代号、没有电话地址）。\(config.ready ? "配了 AI，问什么都行。" : "现在没配 AI，只能答欠款、昨天、收支、建议这几类。")")
                .formNote()
        } header: {
            Text("问经营的问题")
        }
        .task { config = AISettingsSnapshot.load() }
    }

    private func ask() async {
        guard !asking else { return }
        asking = true
        config = AISettingsSnapshot.load()
        let text = trimmed
        let current = digest

        if !config.ready {
            answer = BusinessAI.localAnswer(question: text, digest: current)
            sourceNote = "本地规则 · \(config.missing ?? "没配 AI")，没联网。"
            asking = false
            Haptics.tap()
            return
        }

        let result = await BusinessAI.answer(question: text, digest: current, config: config)
        asking = false
        switch result {
        case .success(let reply):
            answer = reply
            sourceNote = "AI 回答 · \(config.model)。只发出去那段脱敏汇总和这个问题。"
            Haptics.success()
        case .failure(let reason):
            answer = BusinessAI.localAnswer(question: text, digest: current)
            sourceNote = "本地规则 · AI 这次没用上：\(reason.message)"
            Haptics.warning()
        }
    }
}

// MARK: - 催款话术

/// 把要催的那几笔装进一个可识别的请求里（sheet(item:) 用）
struct DunningRequest: Identifiable {
    let id = UUID()
    let entries: [LedgerEntry]
}

/// 待收明细里点「生成催款话术」弹出来的那一页：先给一段本地写好的，能改、能抄。
struct DunningSheet: View {
    @Environment(\.dismiss) private var dismiss

    let entries: [LedgerEntry]

    @State private var script = ""
    @State private var note = "本地模板：名字、金额、天数都从账本直接填，不上网。"
    @State private var copying = false
    @State private var busy = false
    @State private var config = AISettingsSnapshot.load()

    private var total: Double { entries.reduce(0) { $0 + $1.amount } }
    private var names: [String] {
        Array(Set(entries.map { $0.customer?.nameLine ?? "散客" })).sorted()
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if names.count == 1 {
                        Text(names[0] + " · " + "\(entries.count) 笔 · " + Privacy.money(total))
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                    } else {
                        Text("\(names.count) 家 · \(entries.count) 笔 · \(Privacy.money(total))")
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                    }
                } header: {
                    Text("催这一组")
                }
                .paperRowFill()

                Section {
                    Text(Privacy.isHidden ? Privacy.mask : script)
                        .font(.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text(note)
                        .formNote()
                } header: {
                    Text("催款话术")
                }
                .paperRowFill()

                Section {
                    Button {
                        guard !Privacy.isHidden else { return }
                        UIPasteboard.general.string = script
                        copying = true
                        Haptics.success()
                    } label: {
                        Label(copying ? "已复制，去微信粘贴吧" : "复制话术", systemImage: copying ? "checkmark" : "doc.on.doc")
                    }
                    .disabled(Privacy.isHidden)
                    .accessibilityLabel("复制催款话术")

                    Button {
                        Task { await polish() }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                            Text(busy ? "正在润色…" : "让 AI 改得更客气")
                            if busy {
                                Spacer(minLength: 8)
                                ProgressView().controlSize(.small)
                            }
                        }
                    }
                    .disabled(busy || !config.ready)

                    if !config.ready {
                        Text("没配 AI 也能用：上面那段就是本地写的，直接复制。配了 Key 可以再让 AI 润色一遍。")
                            .formNote()
                    } else {
                        Text("润色会把这家的名字、金额和逾期天数发出去（别的账不动）。")
                            .formNote()
                    }

                    Button("重新生成") {
                        script = BusinessAI.localDunning(for: entries)
                        note = "本地模板：名字、金额、天数都从账本直接填，不上网。"
                        copying = false
                    }
                    .foregroundStyle(Ink.secondary)
                }
                .paperRowFill()
            }
            .paperBackground()
            .navigationTitle("催款话术")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .task {
                config = AISettingsSnapshot.load()
                if script.isEmpty {
                    script = BusinessAI.localDunning(for: entries)
                }
            }
        }
    }

    private func polish() async {
        guard !busy else { return }
        busy = true
        config = AISettingsSnapshot.load()
        let base = script
        let result = await BusinessAI.polishedDunning(base: base, config: config)
        busy = false
        switch result {
        case .success(let text):
            script = text
            note = "AI 润色 · \(config.model)。金额和日期都保留原样，发之前自己再读一遍。"
            copying = false
            Haptics.success()
        case .failure(let reason):
            note = "AI 这次没用上（\(reason.message)）。上面还是本地模板，照样能复制。"
            Haptics.warning()
        }
    }
}
