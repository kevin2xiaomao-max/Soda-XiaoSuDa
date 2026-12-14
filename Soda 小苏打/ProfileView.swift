import SwiftUI
import SwiftData

// MARK: - 设置（原生分组列表）

/// 设置首页能推开的二级页：AI 服务 / 隐私显示 / 周期提醒 / 声音与触感 / 外观。
/// 首页只做入口与分组，全是系统原生分组列表，不再有 5×2 便当格、不再有 AI 余额大卡。
enum SettingsPage: String, Hashable, Identifiable {
    case ai, privacy, reminder, sound, appearance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ai: "AI 服务"
        case .privacy: "隐私显示"
        case .reminder: "周期提醒"
        case .sound: "声音与触感"
        case .appearance: "外观"
        }
    }
}

// MARK: - 设置首页

/// 设置：一页原生分组列表，按归并后的六组 + AI 服务排下去。
/// 所有开关仍读写原来那几个 AppStorage / 钥匙串键，存储逻辑一处没改；
/// 数据导出 / 备份恢复仍走原来的 `ExportSheet` / `BackupPageView`，清空仍走 `BackupFile.wipe`。
struct ProfileView: View {
    /// 从侧边栏整屏打开时走页眉制（App 自己的大标题 + 关闭圆钮）
    var asPage: Bool = false

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @Query private var entries: [LedgerEntry]
    @Query private var rules: [RecurringRule]

    @AppStorage(MorningBrief.enabledKey) private var briefOn = false
    /// 每日提醒的时间：只存时分两个整数（默认 8:00）
    @AppStorage(MorningBrief.hourKey) private var briefHour = MorningBrief.defaultHour
    @AppStorage(MorningBrief.minuteKey) private var briefMinute = MorningBrief.defaultMinute
    /// 示例数据载入过的标记，退出重进也不会又给一次机会
    @AppStorage("sampleSeeded") private var seeded = false
    /// 收款金额藏不藏：和今天页、经营页共用一个键
    @AppStorage(Privacy.key) private var amountHidden = false
    /// 反馈：两个总开关 + 四个时机各一个
    @AppStorage(Feedback.soundKey) private var feedbackSound = true
    @AppStorage(Feedback.hapticKey) private var feedbackHaptic = true
    @AppStorage("feedback.cue.launch") private var cueLaunch = true
    @AppStorage("feedback.cue.saved") private var cueSaved = true
    @AppStorage("feedback.cue.checked") private var cueChecked = true
    @AppStorage("feedback.cue.deleted") private var cueDeleted = true
    /// 点击音效 / 触感：设置页那一行要跟着变，所以也挂 @AppStorage
    @AppStorage(Feel.soundKey) private var feelSoundRaw = ClickSound.classic.rawValue
    @AppStorage(Feel.hapticKey) private var feelHapticRaw = ClickHaptic.light.rawValue
    /// 首页「AI 服务」那一行只露服务商和有没有填 Key，不露余额数字
    @AppStorage("aiProvider") private var aiProviderRaw = AIProvider.deepseek.rawValue

    @State private var confirmingClear = false
    @State private var confirmingSeed = false
    @State private var briefDenied = false
    /// 数据管理：CSV 预览 / 备份恢复（都是原来的整屏页）
    @State private var showingCSV = false
    @State private var showingBackup = false
    /// 关于 → 功能介绍：和侧边栏「功能介绍」同一个页面、同一份内容
    @State private var showingGuide = false
    @State private var hasAIKey = false
    /// 壁纸选择（格子里显示当前那张的名字）
    @State private var store = WallpaperStore.shared

    private var provider: AIProvider {
        AIProvider(rawValue: aiProviderRaw) ?? .deepseek
    }

    var body: some View {
        NavigationStack {
            home
                .navigationDestination(for: SettingsPage.self) { page in
                    SettingsDetailShell(title: page.title) {
                        detailPage(page)
                    }
                }
                .navigationTitle(asPage ? "" : "设置")
                .navigationBarTitleDisplayMode(.inline)
                // 整屏页：系统导航栏收掉，换成 App 自己的页眉（壁纸一通到底）
                .pageChrome("设置", enabled: asPage, closeLabel: "关闭设置") {
                    dismiss()
                }
                .toolbar {
                    if !asPage {
                        ToolbarItem(placement: .cancellationAction) {
                            // 「关闭」也是墨色：绿只留给页面里那一处主要操作
                            Button("关闭") { dismiss() }
                                .tint(.primary)
                                .foregroundStyle(Color(uiColor: .label))
                        }
                    }
                }
                .fullScreenCover(isPresented: $showingCSV) {
                    ExportSheet(asPage: true)
                }
                .fullScreenCover(isPresented: $showingBackup) {
                    BackupPageView()
                }
                .fullScreenCover(isPresented: $showingGuide) {
                    GuideView(asPage: true)
                }
                .confirmationDialog(
                    "清空全部数据？",
                    isPresented: $confirmingClear,
                    titleVisibility: .visible
                ) {
                    Button("全部清空", role: .destructive) { clearAll() }
                    Button("算了", role: .cancel) {}
                } message: {
                    Text("客户、账目、待办、备忘、周期规则、配送单和临期货都会被删掉，没法恢复。")
                }
                .confirmationDialog(
                    "载入示例数据？",
                    isPresented: $confirmingSeed,
                    titleVisibility: .visible
                ) {
                    Button("载入") {
                        seedSample()
                    }
                    Button("算了", role: .cancel) {}
                } message: {
                    Text("会往当前账本里写 4 位客户、6 笔账、4 件待办、3 单外卖和 1 条备忘。万一写多了，可以用「清空全部数据」撤掉。")
                }
                .alert("通知没打开", isPresented: $briefDenied) {
                    Button("去设置") { openSystemSettings() }
                    Button("算了", role: .cancel) {}
                } message: {
                    Text("要收到每日提醒，得先在系统设置里允许「\(Soda.name)」发通知。")
                }
                .task {
                    hasAIKey = AIKeychain.read() != nil
                }
        }
    }

    // MARK: 首页（原生分组列表）

    private var home: some View {
        List {
            Section {
                NavigationLink(value: SettingsPage.ai) {
                    SettingsRowLabel(icon: "sparkles", title: "AI 服务", value: aiStatus)
                }
                .settingsRow()
            } header: {
                Text("AI")
            }

            Section {
                Toggle("隐藏收款金额", isOn: $amountHidden.animation())
                    .onChange(of: amountHidden) { _, _ in Haptics.tap() }
                    .settingsRow()

                NavigationLink(value: SettingsPage.privacy) {
                    SettingsRowLabel(
                        icon: "eye.slash",
                        title: "隐私显示",
                        value: amountHidden ? "样张已隐藏金额" : "样张显示金额"
                    )
                }
                .settingsRow()
            } header: {
                Text("隐私与安全")
            }

            Section {
                Toggle("每日摘要", isOn: $briefOn)
                    .onChange(of: briefOn) { _, on in
                        handleBriefToggle(on)
                    }
                    .settingsRow()

                if briefOn {
                    DatePicker("提醒时间", selection: briefTime, displayedComponents: .hourAndMinute)
                        .settingsRow()
                }

                NavigationLink(value: SettingsPage.reminder) {
                    SettingsRowLabel(
                        icon: "arrow.triangle.2.circlepath",
                        title: "周期提醒",
                        value: rules.isEmpty ? "未设" : "\(rules.count) 条"
                    )
                }
                .settingsRow()
            } header: {
                Text("提醒")
            }

            Section {
                NavigationLink(value: SettingsPage.sound) {
                    SettingsRowLabel(icon: "hand.tap", title: "声音与触感", value: feelSummary)
                }
                .settingsRow()
            } header: {
                Text("声音与触感")
            }

            Section {
                NavigationLink(value: SettingsPage.appearance) {
                    SettingsRowLabel(
                        icon: "photo.on.rectangle.angled",
                        title: "主题与外观",
                        value: store.kind(for: colorScheme).title
                    )
                }
                .settingsRow()
            } header: {
                Text("主题与外观")
            }

            Section {
                Button {
                    Haptics.tap()
                    showingCSV = true
                } label: {
                    SettingsRowLabel(icon: "tablecells", title: "导出 CSV")
                }
                .settingsRow()

                Button {
                    Haptics.tap()
                    showingBackup = true
                } label: {
                    SettingsRowLabel(icon: "externaldrive", title: "备份与恢复 JSON")
                }
                .settingsRow()

                Button {
                    confirmingSeed = true
                } label: {
                    SettingsRowLabel(
                        icon: "tray.and.arrow.down",
                        title: sampleLoaded ? "示例数据已载入" : "载入示例数据"
                    )
                }
                .disabled(sampleLoaded)
                .settingsRow()

                Button(role: .destructive) {
                    confirmingClear = true
                } label: {
                    Label("清空全部数据", systemImage: "trash")
                        .foregroundStyle(Warning.color)
                }
                .settingsRow()
            } header: {
                Text("数据管理")
            }

            Section {
                LabeledContent("版本") {
                    Text(Soda.versionLine)
                        .foregroundStyle(Ink.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .settingsRow()

                Button {
                    Haptics.tap()
                    showingGuide = true
                } label: {
                    SettingsRowLabel(icon: "book.closed", title: "功能介绍")
                }
                .settingsRow()

                SettingsHint("账本存在这台手机上，不上传、不用注册账号。语音识别由系统处理，可能用到网络。")
            } header: {
                Text("关于 Soda")
            }
        }
        .settingsListChrome()
    }

    // MARK: 二级页

    @ViewBuilder
    private func detailPage(_ page: SettingsPage) -> some View {
        switch page {
        case .ai:
            // 服务商 / 地址 / Key / 模型 / 测试连接 + 默认隐藏的余额
            List { AISettingsSection() }
                .settingsListChrome()

        case .privacy:
            PrivacyDisplayPage()

        case .reminder:
            RecurringReminderPage()

        case .sound:
            SoundHapticsPage()

        case .appearance:
            AppearanceSettingsPage()
        }
    }

    // MARK: 首页行尾的值

    /// AI 服务那一行：服务商 + 有没有填 Key（不露余额数字）
    private var aiStatus: String {
        "\(provider.title) · \(hasAIKey ? "已配置" : "还没填 Key")"
    }

    /// 声音与触感那一行行尾：现在的音效和触感
    private var feelSummary: String {
        let sound = ClickSound(rawValue: feelSoundRaw) ?? .classic
        let haptic = ClickHaptic(rawValue: feelHapticRaw) ?? .light
        return sound.title + " · " + haptic.title
    }

    // MARK: 动作

    /// 示例数据是否已经入过账本：只看持久标记。不再拿招牌数据去猜——
    /// 用户自己的账本里真有一个同名客户时，会被误判成「已载入」而永远不能再用示例。
    private var sampleLoaded: Bool { seeded }

    /// 每日提醒的时间：存的是时分两个整数，这里换成 DatePicker 要的 Date
    private var briefTime: Binding<Date> {
        Binding(
            get: {
                let hour = min(max(briefHour, 0), 23)
                let minute = min(max(briefMinute, 0), 59)
                return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
            },
            set: { newValue in
                MorningBrief.setTime(newValue)
                briefHour = MorningBrief.hour
                briefMinute = MorningBrief.minute
                MorningBrief.sync(entries: entries)
                Haptics.tap()
            }
        )
    }

    /// 开关按用户的点击立刻变（乐观）；系统问完才发现被拒，再弹回去
    private func handleBriefToggle(_ on: Bool) {
        guard on else {
            MorningBrief.setEnabled(false)
            return
        }

        // 先挂上，系统询问期间也算开好了
        MorningBrief.setEnabled(true)
        MorningBrief.sync(entries: entries)

        Task { @MainActor in
            let granted = await MorningBrief.requestPermission()

            // 系统弹窗期间用户又把开关关掉：尊重这次点击，不再打开
            guard briefOn else {
                MorningBrief.cancelAll()
                return
            }

            if granted {
                MorningBrief.sync(entries: entries)
            } else {
                briefOn = false
                briefDenied = true
            }
        }
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    private func clearAll() {
        do {
            // 删 + 存是一个事务：写盘失败就整份回滚，不会只剩一半
            try BackupFile.wipe(context: context)
            // 清空后允许重新载入一份示例
            seeded = false
            Haptics.warning()
        } catch {
            SaveHelper.report(what: "清空数据", error: error)
        }
    }

    // MARK: 示例数据（长名字、五位数、逾期）

    private func seedSample() {
        guard !sampleLoaded else { return }

        let calendar = Calendar.current
        func daysAgo(_ days: Int) -> Date {
            calendar.date(byAdding: .day, value: -days, to: .now) ?? .now
        }
        func daysAhead(_ days: Int) -> Date {
            calendar.date(byAdding: .day, value: days, to: .now) ?? .now
        }

        let aunt = Customer(name: "奉贤区南桥镇老街四十七号 王家阿婆小卖部", term: "半月结")
        let zhou = Customer(name: "大连市甘井子区华北路 1288 号 老周烟酒糖茶批发部（二店）", term: "月结")
        let garden = Customer(name: "锦绣花园便利店", term: "现结")
        let noodle = Customer(name: "刘记面馆", term: "")
        [aunt, zhou, garden, noodle].forEach(context.insert)

        let sampleEntries: [LedgerEntry] = [
            LedgerEntry(amount: 1280, isExpense: false, category: "货款",
                        note: "送货：矿泉水 3 箱、纸巾 2 提", date: daysAgo(6),
                        isSettled: false, dueDate: daysAgo(6), customer: aunt, channel: "微信"),
            LedgerEntry(amount: 42800, isExpense: false, category: "货款",
                        note: "三月整月批发货款", date: daysAgo(3),
                        isSettled: false, dueDate: daysAgo(2), customer: zhou, channel: "现金"),
            LedgerEntry(amount: 8400, isExpense: false, category: "货款",
                        note: "门店补货", date: .now,
                        isSettled: true, customer: garden, channel: "微信"),
            LedgerEntry(amount: 620.5, isExpense: false, category: "货款",
                        note: "面粉两袋", date: daysAgo(1),
                        isSettled: false, dueDate: daysAhead(3), customer: noodle, channel: "支付宝"),
            LedgerEntry(amount: 3215.5, isExpense: true, category: "进货",
                        note: "南桥批发市场补货", date: .now,
                        channel: "现金", nature: "成本"),
            LedgerEntry(amount: 11140, isExpense: false, category: "货款",
                        note: "昨天结的两笔", date: daysAgo(1), channel: "微信")
        ]
        sampleEntries.forEach(context.insert)

        let sampleTodos: [TodoItem] = [
            TodoItem(title: "给王家阿婆小卖部送 3 箱矿泉水和两提纸巾，顺便问她家冰柜修好没有",
                     detail: "上次她说冰箱又坏了，可能需要帮忙联系师傅",
                     dueDate: daysAgo(6)),
            TodoItem(title: "和锦绣花园便利店对账", detail: "带三月的送货单", dueDate: .now),
            TodoItem(title: "给锦绣花园便利店回电话"),
            TodoItem(title: "月底前把三月进货单拍照发给老周", dueDate: daysAhead(5))
        ]
        sampleTodos.forEach(context.insert)

        context.insert(Memo(
            title: "老周说下次货款走微信",
            content: "别再记到账本上了，他没有现金。说完记得回一句收到。"
        ))

        context.insert(RecurringRule(
            title: "门店房租",
            amount: 2800,
            isExpense: true,
            category: "房租",
            dayOfMonth: 1
        ))

        func minutesAgo(_ minutes: Int) -> Date {
            calendar.date(byAdding: .minute, value: -minutes, to: .now) ?? .now
        }
        func minutesAhead(_ minutes: Int) -> Date {
            calendar.date(byAdding: .minute, value: minutes, to: .now) ?? .now
        }

        // 一单还早、一单已经晚了、一单送完带反馈
        let sampleDeliveries: [Delivery] = [
            Delivery(
                guestName: "王姐（3 号楼）",
                phone: "13800001234",
                address: "奉贤区南桥镇老街 12 号 3 楼 302",
                items: "两荤一素 + 米饭两份",
                amount: 38,
                orderedAt: minutesAgo(35),
                expectedAt: minutesAhead(25)
            ),
            Delivery(
                guestName: "老周烟酒",
                phone: "13900005678",
                address: "甘井子区华北路 1288 号（二店后门）",
                items: "矿泉水 2 箱",
                amount: 96,
                orderedAt: minutesAgo(120),
                expectedAt: minutesAgo(45)
            ),
            Delivery(
                guestName: "刘记面馆",
                phone: "13700009012",
                address: "南桥镇人民路 88 号",
                items: "面粉两袋",
                amount: 620.5,
                orderedAt: minutesAgo(90),
                expectedAt: minutesAgo(70),
                deliveredAt: minutesAgo(60),
                feedback: "交给物业了，老板在忙"
            )
        ]
        sampleDeliveries.forEach(context.insert)

        guard SaveHelper.save(context, "示例数据") else {
            // 没写进去就把刚插进去的撤掉，不留半套示例
            context.rollback()
            return
        }
        seeded = true
        Haptics.success()
    }
}

// MARK: - 二级页：隐私显示

/// 隐私与安全下的第二项：小组件 / 锁屏那两张样张（同一个开关的实时预览）。
private struct PrivacyDisplayPage: View {
    var body: some View {
        List {
            Section {
                PrivacySurfacesPreview()
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                    .settingsRow()

                SettingsHint("小组件和锁屏卡片（上面两张样张）读的就是首页「隐私与安全 → 隐藏收款金额」这一个开关；今天页、经营页的收款数字也跟着藏。点今天页收款卡右上角的眼睛、或把卡角往右下拖，也能藏/显；状态重启后还在。")
            } header: {
                Text("隐私显示")
            }
        }
        .settingsListChrome()
    }
}

// MARK: - 二级页：周期提醒

/// 提醒组里的第三项：经营页那套周期记账规则的清单 + 加一条（同一个 `AddRecurringView`）。
/// 只读这份清单；删除仍走经营页（长按规则可删，删错能撤销），不在这里再写一套。
private struct RecurringReminderPage: View {
    @Query private var rules: [RecurringRule]

    @State private var adding = false

    var body: some View {
        List {
            Section {
                if rules.isEmpty {
                    SettingsHint("还没设周期规则。房租、水电这类每月固定的一笔，可以加一条，到日子自动记进账本。")
                } else {
                    ForEach(rules) { rule in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.title)
                                    .font(.body)
                                    .foregroundStyle(.primary)

                                Text("每月 \(rule.dayOfMonth) 日 · \(rule.category)")
                                    .font(.caption)
                                    .foregroundStyle(Ink.secondary)
                            }

                            Spacer(minLength: 8)

                            AmountText(
                                value: rule.amount,
                                isExpense: rule.isExpense,
                                font: .subheadline,
                                weight: .medium,
                                muted: true
                            )
                        }
                        .settingsRow()
                    }

                    SettingsHint("删除规则仍然在「经营 → 周期记账」里：长按一条规则可删，删错了能撤销。")
                }

                Button {
                    Haptics.tap()
                    adding = true
                } label: {
                    SettingsRowLabel(icon: "plus.circle", title: "加一条周期规则")
                }
                .settingsRow()

                SettingsHint("周期提醒就是经营页那套周期记账：同一个月只会生成一次，在这里加的和在经营页加的是同一份规则。")
            } header: {
                Text("周期提醒")
            }
        }
        .settingsListChrome()
        .sheet(isPresented: $adding) {
            AddRecurringView()
        }
    }
}

// MARK: - 二级页：声音与触感

/// 原来分成两级的「音效与触感」和「语音播报」合并成一页：
/// 音效、震动、语音播报各占一个分区，不再有同名二级入口，语音播报也不再单独一级。
/// 写回的还是同一批键：feedback.* / feel.click* / voice.*。
private struct SoundHapticsPage: View {
    @AppStorage(Feedback.soundKey) private var feedbackSound = true
    @AppStorage(Feedback.hapticKey) private var feedbackHaptic = true
    @AppStorage("feedback.cue.launch") private var cueLaunch = true
    @AppStorage("feedback.cue.saved") private var cueSaved = true
    @AppStorage("feedback.cue.checked") private var cueChecked = true
    @AppStorage("feedback.cue.deleted") private var cueDeleted = true
    @AppStorage(Feel.soundKey) private var soundRaw = ClickSound.classic.rawValue
    @AppStorage(Feel.hapticKey) private var hapticRaw = ClickHaptic.light.rawValue

    private var sound: ClickSound { ClickSound(rawValue: soundRaw) ?? .classic }
    private var haptic: ClickHaptic { ClickHaptic(rawValue: hapticRaw) ?? .light }

    var body: some View {
        List {
            Section {
                Toggle("声音", isOn: $feedbackSound)
                    .onChange(of: feedbackSound) { _, on in
                        if on { Feedback.play(.checked) }
                    }
                    .settingsRow()

                Toggle("震动", isOn: $feedbackHaptic)
                    .onChange(of: feedbackHaptic) { _, on in
                        if on { Haptics.tap() }
                    }
                    .settingsRow()

                SettingsHint("手机拨到侧边静音时不出声，震动照旧（只震不响）。")
            } header: {
                Text("音效与震动")
            }

            Section {
                ForEach(FeedbackCue.allCases) { cue in
                    feedbackRow(cue, isOn: cueBinding(cue))
                }

                SettingsHint("四个时机可以分开关：关掉一个，它就不出声也不震，别的照常。")
            } header: {
                Text("什么时候出声")
            }

            Section {
                ForEach(ClickSound.allCases) { option in
                    optionRow(
                        title: option.title,
                        note: option.note,
                        icon: option.icon,
                        selected: sound == option
                    ) {
                        Feel.haptic.fire()
                        soundRaw = option.rawValue
                        Feel.preview(option)
                    }
                }

                SettingsHint("点击音效：关 / 经典 / 清脆 / 柔和 / 纯净。选的时候当场响一声，改完全 App 立刻生效，重启也还在。")
            } header: {
                Text("点击音效")
            }

            Section {
                ForEach(ClickHaptic.allCases) { option in
                    optionRow(
                        title: option.title,
                        note: option.note,
                        icon: option.icon,
                        selected: haptic == option
                    ) {
                        hapticRaw = option.rawValue
                        option.fire()
                    }
                }

                SettingsHint("点击触感：关 / 轻触 / 选择 / 柔和 / 标准 / 强烈。选的时候当场震一下，改完全 App 立刻生效，重启也还在。")
            } header: {
                Text("点击触感")
            }

            // 播报（开关 / 语速 / 音调 / 试听）+ AI 声音（系统语音或豆包）
            VoiceSettingsSection()
            DoubaoSettingsSection()
        }
        .settingsListChrome()
    }

    // MARK: 四个时机

    /// 四个时机各要一个 @AppStorage，这里按 cue 取回对应的 Binding
    private func cueBinding(_ cue: FeedbackCue) -> Binding<Bool> {
        switch cue {
        case .launch: $cueLaunch
        case .saved: $cueSaved
        case .checked: $cueChecked
        case .deleted: $cueDeleted
        }
    }

    /// 一行一个时机：打开时当场响一声，听完就知道这一声是什么
    private func feedbackRow(_ cue: FeedbackCue, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 10) {
                Image(systemName: cue.icon)
                    .font(.system(size: 15))
                    .foregroundStyle(Ink.secondary)
                    .frame(width: 22)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(cue.title)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                    Text(cue.note)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .settingsRow()
        .onChange(of: isOn.wrappedValue) { _, on in
            if on { Feedback.play(cue) }
        }
    }

    // MARK: 音效 / 触感的一行

    private func optionRow(
        title: String,
        note: String,
        icon: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundStyle(selected ? Brand.color : Ink.tertiary)
                    .frame(width: 24)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(.primary)

                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                if selected {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Brand.color)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .settingsRow()
        .accessibilityLabel("\(title)，\(note)")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

// MARK: - 二级页：主题与外观

/// T0 主题令牌底座的入口页：
/// 外观三选（跟随系统 / 浅色 / 深色）+ 材质三选（液态 / 毛玻璃 / 纯白实色），
/// 材质只做卡级小样张预览（不做整屏预览）；切换立刻生效、冷启动保持。
/// 旧壁纸入口本批保留在同页下方，T1 再摘。
private struct AppearanceSettingsPage: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var showingWallpaper = false
    @State private var store = WallpaperStore.shared
    @State private var theme = ThemeSettingsStore.shared

    private var resolution: ThemeSurfaceResolution {
        theme.material.resolved(role: .keyCard, reduceTransparency: reduceTransparency)
    }

    var body: some View {
        List {
            Section {
                ForEach(ThemeAppearance.allCases) { option in
                    appearanceRow(option)
                }
                SettingsHint("跟随系统时随手机的外观设置切换；选浅色或深色就固定这一档。切换立刻生效，重启后保持。")
            } header: {
                Text("外观")
            }

            Section {
                materialSample
                ForEach(ThemeMaterial.allCases) { option in
                    materialRow(option)
                }
                SettingsHint(materialHint)
            } header: {
                Text("材质")
            }

            Section {
                Button {
                    Haptics.tap()
                    showingWallpaper = true
                } label: {
                    SettingsRowLabel(
                        icon: "photo.on.rectangle.angled",
                        title: "壁纸",
                        value: store.kind(for: colorScheme).title
                    )
                }
                .settingsRow()

                SettingsHint("浅色和深色可以各设一张壁纸；换好的外观立刻生效，只存在这台手机上。")
            } header: {
                Text("壁纸")
            }
        }
        .settingsListChrome()
        .fullScreenCover(isPresented: $showingWallpaper) {
            WallpaperView(asPage: true)
        }
    }

    // MARK: 外观三选

    private func appearanceRow(_ option: ThemeAppearance) -> some View {
        let isOn = theme.appearance == option

        return Button {
            guard !isOn else { return }
            Haptics.tap()
            theme.setAppearance(option)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: option.icon)
                    .font(.system(size: 16))
                    .foregroundStyle(isOn ? Brand.color : Ink.tertiary)
                    .frame(width: 24)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(.subheadline.weight(isOn ? .semibold : .regular))
                        .foregroundStyle(.primary)

                    Text(option.caption)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                if isOn {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Brand.color)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .settingsRow()
        .accessibilityLabel("\(option.title)，\(option.caption)")
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    // MARK: 材质三档

    /// 卡级小样张：小块品牌色底上放一张卡，按当前材质解析结果渲染（不做整屏预览）
    private var materialSample: some View {
        let palette = ThemePalette.of(colorScheme)
        let res = resolution

        return VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                    .fill(palette.background)

                Circle()
                    .fill(ThemeSemantic.brand.opacity(colorScheme == .dark ? 0.38 : 0.22))
                    .frame(width: 120, height: 120)
                    .offset(x: -70, y: -26)

                Circle()
                    .fill(ThemeSemantic.warning.opacity(colorScheme == .dark ? 0.22 : 0.14))
                    .frame(width: 92, height: 92)
                    .offset(x: 82, y: 30)

                VStack(alignment: .leading, spacing: 3) {
                    Text("本周流水")
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                    Text("¥1,280.00")
                        .font(.system(.title3, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(ThemeSemantic.amount)
                    Text("已收 3 笔")
                        .font(.caption2)
                        .foregroundStyle(palette.textSecondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(width: 190, alignment: .leading)
                .themeSurface(
                    RoundedRectangle(cornerRadius: Radius.base, style: .continuous),
                    role: .keyCard,
                    material: theme.material
                )
            }
            .frame(height: 132)
            .clipShape(RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                    .strokeBorder(palette.separator, lineWidth: 0.75)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("材质样张：\(res.effective.title)")

            Text("当前样张：\(res.effective.title) · \(res.reason.note)")
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .listRowBackground(Paper.card)
        .listRowSeparator(.hidden)
    }

    private func materialRow(_ option: ThemeMaterial) -> some View {
        let isOn = theme.material == option

        return Button {
            guard !isOn else { return }
            Haptics.tap()
            theme.setMaterial(option)
        } label: {
            HStack(spacing: 12) {
                ThemeMaterialSwatch(material: option)

                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(.subheadline.weight(isOn ? .semibold : .regular))
                        .foregroundStyle(.primary)

                    Text(option.caption)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                if isOn {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Brand.color)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .settingsRow()
        .accessibilityLabel("\(option.title)，\(option.caption)")
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    private var materialHint: String {
        if resolution.reason == .reduceTransparency {
            return "手机已开启「降低透明度」：材质自动落纯白实色（深色为中性近黑），关掉系统选项后恢复所选材质。切换立刻生效，重启后保持。"
        }
        return "毛玻璃是默认档；液态只给重点卡片和浮动胶囊，列表行不套玻璃。切换立刻生效，重启后保持。"
    }
}

/// 每一档材质的小样张（56×40）：品牌色小底 + 一张按该档材质渲染的小卡
private struct ThemeMaterialSwatch: View {
    let material: ThemeMaterial

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = ThemePalette.of(scheme)

        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(palette.background)

            Circle()
                .fill(ThemeSemantic.brand.opacity(scheme == .dark ? 0.40 : 0.26))
                .frame(width: 34, height: 34)
                .offset(x: -12, y: -10)

            Circle()
                .fill(ThemeSemantic.warning.opacity(scheme == .dark ? 0.26 : 0.16))
                .frame(width: 28, height: 28)
                .offset(x: 14, y: 12)

            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(.clear)
                .frame(width: 38, height: 26)
                .themeSurface(
                    RoundedRectangle(cornerRadius: 7, style: .continuous),
                    role: .keyCard,
                    material: material
                )
        }
        .frame(width: 56, height: 40)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(palette.separator, lineWidth: 0.75)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 二级页外壳

/// 二级页：内容 + App 自己的页眉（左上角返回、大标题）。
/// 不用系统导航栏：那层玻璃会在壁纸上叠一条白雾（跟其它页一致）。
private struct SettingsDetailShell<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        content()
            .pageChrome(title, enabled: true) {
                Button {
                    Haptics.tap()
                    dismiss()
                } label: {
                    HeaderActionIcon(icon: "chevron.left")
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel("返回设置")
            }
    }
}

/// 导出/备份的文本预览
struct ExportPreviewView: View {
    @Environment(\.dismiss) private var dismiss

    /// 从侧边栏整屏打开时走页眉制
    var asPage: Bool = false

    let title: String
    let text: String
    /// 给了文件名就把内容也写成一份真文件：ShareLink 能存进「文件」或直接发出去
    var fileName: String? = nil

    @State private var copied = false
    @State private var fileURL: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text.isEmpty ? "还没有可以导出的内容。" : text)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    // 和其他页一样：壁纸 + 玻璃卡，不再是纯白/纯黑一整块
                    .glassCard()
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }
            .background { WallpaperBackground().ignoresSafeArea() }
            .navigationTitle(asPage ? "" : title)
            .navigationBarTitleDisplayMode(.inline)
            // 整屏页：壁纸一通到底，页眉用 App 自己的（分享 / 复制 / 关闭都在页眉胶囊里）
            .pageChrome(title, enabled: asPage) {
                if let fileURL {
                    ShareLink(item: fileURL) {
                        HeaderActionIcon(icon: "square.and.arrow.up")
                    }
                    .accessibilityLabel("把 CSV 存成文件")
                }

                PageActionButton(
                    icon: copied ? "checkmark" : "doc.on.doc",
                    label: copied ? "已复制" : "复制"
                ) {
                    copyText()
                }

                PageCloseButton(label: "关闭导出") { dismiss() }
            }
            .tint(.primary)
            // 文件落到临时目录（CSV 带 BOM，Excel 打开中文不乱码）
            .task {
                guard let fileName else { return }
                fileURL = writeFile(named: fileName)
            }
            .toolbar {
                if !asPage {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { dismiss() }
                    }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if let fileURL {
                            ShareLink(item: fileURL) {
                                Label("存成文件", systemImage: "square.and.arrow.up")
                                    .labelStyle(.iconOnly)
                            }
                            .accessibilityLabel("把 CSV 存成文件")
                        }
                        Button(copied ? "已复制" : "复制") {
                            copyText()
                        }
                    }
                }
            }
        }
    }

    /// 复制全文；按钮在两秒后回到「复制」，不然一直停在「已复制」，像卡住了
    private func copyText() {
        UIPasteboard.general.string = text
        Haptics.success()
        copied = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }

    private func writeFile(named name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let body = name.hasSuffix(".csv") ? "\u{FEFF}" + text : text
        do {
            try body.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            Haptics.error()
            return nil
        }
    }
}
