import SwiftUI

/// AI 页里的「日常助手」：查一下 / 今天天气 / 翻译改文 / 提醒我。
/// 四件事共用一条输入和一块结果区；提醒另有一份列表，随时能删。
struct AssistantSection: View {
    @Bindable var assistant: AssistantModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var mode: AssistantModel.Mode {
        assistant.resolvedMode(for: assistant.text)
    }

    private var trimmed: String {
        assistant.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 只有「点了天气入口」才把输入框收起来；顺手打一句「今天天气」不挤掉输入
    private var isWeatherMode: Bool { assistant.mode == .weather }

    var body: some View {
        Group {
            Section {
                modeRow

                if !isWeatherMode {
                    TextField(mode.placeholder, text: $assistant.text, axis: .vertical)
                        .lineLimit(2...5)
                }

                if mode == .translate {
                    rewriteRow
                }

                actionRow

                if assistant.running {
                    runningRow
                }

                if let failure = assistant.failure {
                    failureRow(failure)
                }

                if let preview = assistant.preview {
                    previewBlock(preview)
                }

                if !assistant.answer.isEmpty {
                    answerBlock
                }

                ForEach(assistant.sources) { hit in
                    sourceRow(hit)
                }

                if let note = assistant.note {
                    Text(note)
                        .formNote()
                }

                if let reminderNote = assistant.reminderNote {
                    Text(reminderNote)
                        .formNote()
                }

                Text(mode.hint)
                    .formNote()
            } header: {
                Text("日常助手")
            }

            remindersSection

            if !assistant.sources.isEmpty || !assistant.answer.isEmpty {
                Section {
                    Button("清掉这次的结果") {
                        withAnimation(Motion.rows(reduceMotion)) {
                            assistant.answer = ""
                            assistant.sources = []
                            assistant.note = nil
                            assistant.failure = nil
                            assistant.copied = false
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                }
            }
        }
    }

    // MARK: 四个入口

    private var modeRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(AssistantModel.Mode.allCases) { option in
                    let selected = assistant.mode == option
                    Button {
                        Haptics.tap()
                        assistant.select(option)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: option.icon)
                                .font(.system(size: 12, weight: .semibold))
                                .accessibilityHidden(true)
                            Text(option.chip)
                                .font(.footnote)
                                .lineLimit(1)
                        }
                        .foregroundStyle(selected ? Brand.color : Color.primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .frame(minHeight: 36)
                        .background(
                            Color.primary.opacity(selected ? 0.10 : 0.06),
                            in: Capsule(style: .continuous)
                        )
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    selected ? Brand.color.opacity(0.55) : Paper.hairline,
                                    lineWidth: 0.75
                                )
                        }
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.title)
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: 翻译改文的三个动作

    private var rewriteRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("动作", selection: $assistant.rewrite) {
                ForEach(AssistantModel.Rewrite.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("改这段文字的方式")

            HStack(spacing: 12) {
                Button {
                    assistant.pasteFromClipboard()
                } label: {
                    Label("粘贴剪贴板", systemImage: "doc.on.clipboard")
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                }
                .buttonStyle(.plain)
                .frame(minHeight: 36)
                .accessibilityLabel("从剪贴板粘贴要改的文字")

                if !trimmed.isEmpty {
                    Button {
                        assistant.text = ""
                        assistant.copied = false
                    } label: {
                        Text("清空")
                            .font(.subheadline)
                            .foregroundStyle(Ink.tertiary)
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: 36)
                    .accessibilityLabel("清空输入")
                }

                Spacer(minLength: 0)
            }
        }
    }

    // MARK: 主按钮 + 取消

    private var actionRow: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.tap()
                assistant.run()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: mode == .weather ? "cloud.sun" : "sparkles")
                        .accessibilityHidden(true)
                    Text(mode.actionTitle)
                    if assistant.running {
                        Spacer(minLength: 8)
                        ProgressView().controlSize(.small)
                    }
                }
            }
            .disabled(!assistant.canRun)
            .accessibilityLabel(mode.actionTitle)

            if assistant.running {
                Button("取消") {
                    assistant.cancel()
                }
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
                .accessibilityLabel("取消这次请求")
            }
        }
    }

    private var runningRow: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(assistant.status.isEmpty ? "正在处理…" : assistant.status)
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 32)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(assistant.status.isEmpty ? "正在处理" : assistant.status)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func failureRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Warning.color)
                .padding(.top, 1)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(Warning.ink)
                    .fixedSize(horizontal: false, vertical: true)

                if mode == .search || mode == .translate {
                    Text("这次没有结果，也没拿 AI 的记忆凑一个答案。")
                        .font(.caption)
                        .foregroundStyle(Ink.tertiary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: 提醒：先看清楚，再定

    private func previewBlock(_ preview: ReminderParser.Parsed) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(preview.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)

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
            .font(.subheadline.weight(.semibold))
            .accessibilityLabel("就这么定这条提醒")

            Text("确认后才排通知；时间认错了就改一句话重说。")
                .formNote()
        }
    }

    // MARK: 结果

    private var answerBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(assistant.answer)
                .font(.subheadline)
                .foregroundStyle(.primary)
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
                    .font(.subheadline)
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

    // MARK: 我的提醒

    private var remindersSection: some View {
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
                                .foregroundStyle(.primary)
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
                .formNote()
        } header: {
            Text("我的提醒")
        }
    }
}
