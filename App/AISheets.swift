import SwiftUI
import SwiftData

// MARK: - 设置入口（复用现有 AISettingsSection：服务商 / 地址 / Key / 模型 / 余额）

struct AISettingsSheet: View {
    var body: some View {
        NavigationStack {
            SettingsDetailShell(title: "AI 服务") {
                List { AISettingsSection() }.settingsListChrome()
            }
        }
    }
}

// MARK: - 我的提醒（本地通知列表：复用 AssistantModel 的删除链）

struct AIRemindersSheet: View {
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

struct ShopAnswer: Identifiable {
    let id = UUID()
    var name: String
    let question: String
    let answer: String
}
struct ShopAnswerLog: View {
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
