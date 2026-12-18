import SwiftUI
import SwiftData

/// 新建 / 编辑待办与日程，带提醒
struct TodoEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var todo: TodoItem?
    var defaultDate: Date?

    @State private var title: String
    @State private var detail: String
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var hasReminder: Bool
    @State private var reminderDate: Date
    /// 通知权限被拒：存下提醒的同时得把话说清楚，不能默默不响
    @State private var showingDeniedAlert = false
    @State private var saving = false
    @AppStorage(Reminders.deniedKey) private var reminderDenied = false
    @FocusState private var editingDetail: Bool
    @FocusState private var titleFocused: Bool

    init(todo: TodoItem? = nil, defaultDate: Date? = nil, seedTitle: String = "", seedDetail: String = "") {
        self.todo = todo
        self.defaultDate = defaultDate

        let base = todo?.dueDate ?? defaultDate ?? .now
        _title = State(initialValue: todo?.title ?? seedTitle)
        _detail = State(initialValue: todo?.detail ?? seedDetail)
        _hasDueDate = State(initialValue: todo?.dueDate != nil || defaultDate != nil)
        _dueDate = State(initialValue: base)
        _hasReminder = State(initialValue: todo?.reminderDate != nil)
        // 默认提醒就是「未来最近的整点」：14:20 打开就落在 15:00
        _reminderDate = State(initialValue: todo?.reminderDate ?? Self.nextHour())
    }

    /// 未来最近的整点：14:20 → 15:00；正好 15:00 就取 16:00（不会落在过去）
    static func nextHour(from date: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.nextDate(
            after: date,
            matching: DateComponents(minute: 0),
            matchingPolicy: .nextTime
        ) ?? date.addingTimeInterval(3600)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("例如：给老周送两箱矿泉水", text: $title, axis: .vertical)
                        .lineLimit(1...3)
                        .focused($titleFocused)
                    TextField("备注（可选）", text: $detail, axis: .vertical)
                        .focused($editingDetail)
                        .lineLimit(2...4)
                    HStack {
                        Button((detail == "#优先" || detail.hasPrefix("#优先\n")) ? "取消优先" : "标为优先") {
                            if (detail == "#优先" || detail.hasPrefix("#优先\n")) {
                                detail = String(detail.dropFirst(4))
                            } else { detail = "#优先\n" + detail }
                        }.buttonStyle(.borderless)
                        Spacer()
                        Button("添加子项") {
                            detail += (detail.isEmpty || detail.hasSuffix("\n") ? "" : "\n") + "☐ "
                            editingDetail = true
                        }
                            .buttonStyle(.borderless)
                    }
                    let lines = detail.components(separatedBy: "\n")
                    ForEach(lines.indices, id: \.self) { index in
                        let line = lines[index]
                        if line.hasPrefix("☐ ") || line.hasPrefix("☑ ") {
                            Button {
                                var parts = detail.components(separatedBy: "\n")
                                guard parts.indices.contains(index), parts[index] == line else { return }
                                parts[index] = (line.hasPrefix("☐ ") ? "☑ " : "☐ ") + String(line.dropFirst(2))
                                detail = parts.joined(separator: "\n")
                            } label: { Text(line) }.buttonStyle(.borderless)
                        }
                    }
                    VoiceFill(text: $title, buttonTitle: "语音说出这件事")

                    if !canSave {
                        Text("先写一句要做什么。")
                            .formNote()
                    }
                } header: {
                    Text("要做的事")
                }
                .paperRowFill()

                Section {
                    Menu("快速安排") {
                        ForEach([1, 3, 7], id: \.self) { days in
                            Button(days == 1 ? "明天" : "\(days) 天后") {
                                let cal = Calendar.current
                                if let next = cal.date(byAdding: .day, value: days, to: Date.now) {
                                    dueDate = next
                                    hasDueDate = true
                                    if hasReminder { reminderDate = next }
                                }
                            }
                        }
                    }
                    Toggle("定个日子", isOn: $hasDueDate.animation())
                    if hasDueDate {
                        DatePicker(
                            "日期",
                            selection: $dueDate,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                    }

                    Text("定了日子又没做完的，会在待办和日历里标成「逾期」。")
                        .formNote()
                }
                .paperRowFill()

                Section {
                    Toggle("提醒我", isOn: $hasReminder.animation())
                        .onChange(of: hasReminder) { _, on in
                            // 之前那个时间已经过了：一打开就换到下一个整点
                            if on, reminderDate <= .now { reminderDate = Self.nextHour() }
                        }
                    if hasReminder {
                        DatePicker(
                            "提醒时间",
                            selection: $reminderDate,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                    }

                    Text(reminderFooter)
                        .formNote()
                }
                .paperRowFill()

                if let todo {
                    Section {
                        Button("删掉这件", role: .destructive) {
                            let reminderID = Reminders.identifier(for: todo)
                            guard SaveHelper.transaction(context, "删除这件待办", change: { context.delete(todo) }) else { return }
                            Reminders.cancel(identifier: reminderID)
                            dismiss()
                        }
                    }
                    .paperRowFill()
                }
            }
            .disabled(saving)
            .interactiveDismissDisabled(saving)
            .navigationTitle(todo == nil ? "新待办" : "编辑待办")
            .navigationBarTitleDisplayMode(.inline)
            .paperBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "已保存" : "记上") { save() }
                        .disabled(!canSave || saving)
                }
            }
            .onAppear {
                if todo == nil { titleFocused = true }
            }
            .alert("通知没打开", isPresented: $showingDeniedAlert) {
                Button("去设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                    dismiss()
                }
                Button("先存下", role: .cancel) { dismiss() }
            } message: {
                Text("这条待办的提醒已经存下来了，但系统不允许「\(Soda.name)」发通知，到点不会响。")
            }
        }
    }

    /// 权限被拒时页脚就直说，不再承诺「到点会响」
    private var reminderFooter: String {
        if hasReminder, reminderDenied {
            return "系统里的通知被关了，这条提醒存得住但不会响；在设置里允许通知后就会生效。"
        }
        return "默认是下一个整点。提醒由系统本地通知发出，关掉 App 也会响，不需要联网。"
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = detail.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !saving, !trimmed.isEmpty else { return }
        var item: TodoItem?
        guard SaveHelper.transaction(context, "这件待办", change: {
            if let todo {
                todo.title = trimmed
                todo.detail = note
                todo.dueDate = hasDueDate ? dueDate : nil
                todo.reminderDate = hasReminder ? reminderDate : nil
                item = todo
            } else {
                let created = TodoItem(
                    title: trimmed,
                    detail: note,
                    dueDate: hasDueDate ? dueDate : nil,
                    reminderDate: hasReminder ? reminderDate : nil
                )
                context.insert(created)
                item = created
            }

        }), let item else { return }
        // 只在待办持久化成功之后调整通知。
        if hasReminder && !item.isDone { Reminders.schedule(for: item) }
        else { Reminders.cancel(for: item) }
        Haptics.success()

        guard hasReminder && !item.isDone else {
            dismiss()
            return
        }
        // 提醒要系统权限：问一次，被拒就把结果说清楚（待办照样存住了）
        saving = true
        let reminder = reminderDate
        let reminderTitle = trimmed
        Task { @MainActor in
            let granted = await Reminders.authorize()
            if granted {
                IslandToastCenter.shared.show(
                    IslandToast(
                        icon: "bell.fill",
                        title: "待办提醒",
                        subtitle: "「\(reminderTitle.prefix(14))」\(reminder.dayTitle)\(reminder.timeSuffix)",
                        action: { IslandRouter.shared.openTodos() }
                    )
                )
                dismiss()
            } else {
                showingDeniedAlert = true
            }
        }
    }
}

/// 兼容旧调用点
struct AddTodoView: View {
    var defaultDate: Date?

    var body: some View {
        TodoEditorView(defaultDate: defaultDate)
    }
}
