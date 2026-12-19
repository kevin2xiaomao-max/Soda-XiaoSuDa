import SwiftUI
import SwiftData

// MARK: - 设置（原生分组列表）

/// 设置首页能推开的二级页：AI 服务 / 隐私显示 / 周期提醒 / 声音与触感 / 外观。
/// 首页只做入口与分组，全是系统原生分组列表，不再有 5×2 便当格、不再有 AI 余额大卡。
enum SettingsPage: String, Hashable, Identifiable {
    case ai, privacy, reminder, sound, appearance, homeLayout

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ai: "AI 服务"
        case .privacy: "隐私显示"
        case .reminder: "周期提醒"
        case .sound: "声音与触感"
        case .homeLayout: "自定义首页"
        case .appearance: "主题与外观"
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
    /// 只看客户还在不在库里：示例数据「是否已载入」的判定要用（见 sampleLoaded）
    @Query private var customers: [Customer]
    /// 下面四个只用来判「账本里有没有东西」：有东西时载入示例先问一句
    @Query private var todos: [TodoItem]
    @Query private var memos: [Memo]
    @Query private var deliveries: [Delivery]
    @Query private var expiryItems: [ExpiryItem]

    @AppStorage(MorningBrief.enabledKey) private var briefOn = false
    /// 每日提醒的时间：只存时分两个整数（默认 8:00）
    @AppStorage(MorningBrief.hourKey) private var briefHour = MorningBrief.defaultHour
    @AppStorage(MorningBrief.minuteKey) private var briefMinute = MorningBrief.defaultMinute
    /// 示例数据载入过的标记，退出重进也不会又给一次机会
    @AppStorage("sampleSeeded") private var seeded = false
    /// 收款金额藏不藏：和今天页、经营页、分享卡共用一个开关（读全局那份 @Observable 状态）
    private var amountHidden: Bool { Privacy.isHidden }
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

    @AppStorage("soda.motion.simple") private var simpleMotion = false
    @State private var confirmingClear = false
    /// 账本里已经有东西时，载入示例先问一句（追加不清空，但会往人家的账本里加货）
    @State private var confirmingSeed = false
    @State private var briefDenied = false
    /// 数据管理：CSV 预览 / 备份恢复（都是原来的整屏页）
    @State private var showingCSV = false
    @State private var showingBackup = false
    @AppStorage(PaperPreferences.launchMotion) private var launchMotion = true
    @AppStorage(PaperPreferences.firstAction) private var firstAction = CreateAction.entry.rawValue
    /// 关于 → 功能介绍
    @State private var showingGuide = false
    @State private var hasAIKey = false
    /// T1：设置首页「主题与外观」行尾显示当前外观（不再显示壁纸名）
    @State private var theme = ThemeSettingsStore.shared

    private var effectiveScheme: ColorScheme { theme.appearance.resolved(in: colorScheme) }

    private var provider: AIProvider {
        AIProvider(rawValue: aiProviderRaw) ?? .deepseek
    }

    var body: some View {
        NavigationStack {
            home
                .navigationDestination(for: SettingsPage.self) { page in
                    SettingsDetailShell(
                        title: page.title
                    ) {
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
                            Button("关闭") { dismiss() }
                        }
                    }
                }
                .fullScreenCover(isPresented: $showingCSV) {
                    ExportSheet(asPage: true).paperPresentation(inherited: effectiveScheme)
                }
                .fullScreenCover(isPresented: $showingBackup) {
                    BackupPageView().paperPresentation(inherited: effectiveScheme)
                }
                .fullScreenCover(isPresented: $showingGuide) {
                    GuideView(asPage: true).paperPresentation(inherited: effectiveScheme)
                }
                .confirmationDialog(
                    "清空全部数据？",
                    isPresented: $confirmingClear,
                    titleVisibility: .visible
                ) {
                    Button("全部清空", role: .destructive) { clearAll() }
                    Button("算了", role: .cancel) {}
                } message: {
                    Text("客户、账目、待办、备忘、周期规则、配送单和临期货这七类数据都会被删掉，没法恢复；待办提醒也会一并撤掉。AI 服务的 Key 配置、主题与外观、隐私显示这些设置会保留，不用重新设置。")
                }
                .confirmationDialog(
                    "载入示例数据？",
                    isPresented: $confirmingSeed,
                    titleVisibility: .visible
                ) {
                    Button("追加载入") { seedSample() }
                    Button("算了", role: .cancel) {}
                } message: {
                    Text("载入的是演示用的虚拟数据，只会「追加」，不会清掉现有账本：新增 \(SampleSeed.counts)。你原有的客户、账目、待办、备忘、配送单和周期规则一条不动；已经在库里的演示不会再写第二遍。")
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
                .onReceive(NotificationCenter.default.publisher(for: .aiKeyDidChange)) { _ in
                    hasAIKey = AIKeychain.read() != nil
                }
                // NAV-02：本页三个 cover 与两个确认框汇总上报
                .presentationBlocker(
                    "settings",
                    active: showingCSV || showingBackup || showingGuide || confirmingClear || confirmingSeed
                )
        }
        .environment(\.colorScheme, effectiveScheme)
        .tint(Brand.tint(for: effectiveScheme))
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
                SettingsSectionTitle("AI")
            }

            Section {
                Toggle("隐藏金额", isOn: Privacy.store.binding.animation())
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
                SettingsSectionTitle("隐私与安全")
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
                SettingsSectionTitle("提醒")
            }

            Section {
                NavigationLink(value: SettingsPage.appearance) {
                    SettingsRowLabel(icon: "circle.lefthalf.filled", title: "主题与外观", value: theme.appearance.title)
                }.settingsRow()
                NavigationLink(value: SettingsPage.sound) {
                    SettingsRowLabel(icon: "hand.tap", title: "声音与触感", value: feelSummary)
                }.settingsRow()
                NavigationLink(value: SettingsPage.homeLayout) {
                    Label("自定义首页", systemImage: "rectangle.3.group")
                }.settingsRow()
                Toggle("精简动效", isOn: $simpleMotion).settingsRow()
                Toggle("开屏动效", isOn: $launchMotion).settingsRow()
                Picker("加号首选操作", selection: $firstAction) {
                    ForEach(CreateAction.allCases, id: \.self) { item in
                        Text(item.title).tag(item.rawValue)
                    }
                }.pickerStyle(.menu).settingsRow()
                SettingsHint("首选操作会放在加号面板最上方。关闭开屏动效或开启系统「减弱动态效果」后，账本准备好就进入首页。")
            } header: {
                SettingsSectionTitle("使用偏好")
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

                // 演示数据：只追加、不清空。账本里已经有东西时先弹一次确认，
                // 写盘失败只撤这一批新增；演示已在库里时这一行是禁用的（不重复写）。
                Button {
                    Haptics.tap()
                    if hasAnyData {
                        confirmingSeed = true
                    } else {
                        seedSample()
                    }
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
                        .foregroundStyle(ThemeSemantic.danger)
                }
                .settingsRow()

                SettingsHint("载入示例数据是演示用的虚拟数据：只追加、不清空，新增 \(SampleSeed.counts)；原有的客户、账目、待办、备忘、配送单和周期规则一条不动。")
            } header: {
                SettingsSectionTitle("数据管理")
            }

            SurfacePreferences()
            Section {
                SodaCheckPanel()
                LabeledContent("版本") {
                    Text(Soda.versionLine)
                        .foregroundStyle(ThemePalette.of(effectiveScheme).textSecondary)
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

                SettingsHint("账本保存在本机。在线 AI 和系统语音识别可能使用网络，请妥善保管导出的文件。")
            } header: {
                SettingsSectionTitle("关于 Soda")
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

        case .homeLayout: HomeLayoutSettings()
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

    /// 账本里有没有东西：有的话载入示例先问一句（追加不清空，但会往人家的账本里加货）
    private var hasAnyData: Bool {
        LedgerDataPresence.hasAnyData(
            customers: customers.count, entries: entries.count, todos: todos.count,
            memos: memos.count, deliveries: deliveries.count, rules: rules.count,
            expiries: expiryItems.count
        )
    }

    /// 示例数据是否已经载入：持久标记 + 演示户头确实还在库里，两个都成立才算。
    /// 只看标记的话，清空过、或旧版留下的标记会把这一行锁死（库是空的却点不动）；
    /// 只看数据的话，用户自己建了同名客户又会误判成「已载入」。
    private var sampleLoaded: Bool {
        seeded && customers.contains { SampleSeed.customerNames.contains($0.name) }
    }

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
            // 删 + 存是一个事务：写盘失败就整份回滚，不会只剩一半。
            // 成功后 wipe 里会 rescheduleAll([]) 把待办提醒请求一并撤掉。
            try BackupFile.wipe(context: context)
            // 清空后允许重新载入一份示例（只有真写成功了才复位）
            seeded = false
            Haptics.warning()
        } catch {
            // 失败不假成功：数据回滚、seeded 不动、不跳成功反馈，只报错
            SaveHelper.report(what: "清空数据", error: error)
        }
    }

    // MARK: 示例数据（演示用虚拟数据，见 SampleSeed.swift）

    /// 载入演示数据：**只追加、不清空**（见 SampleSeed.append）。
    /// 原有数据一条不动；演示已在库里就什么都不写；写盘失败只撤本次新增、不置 seeded。
    private func seedSample() {
        guard !sampleLoaded else { return }
        switch SampleSeed.append(into: context) {
        case .added:
            // 完整写进去了才置标记
            seeded = true
            Haptics.success()
        case .alreadyThere:
            // 演示本来就在库里：一条没写，标记也不用改
            seeded = true
            Haptics.tap()
        case .failed:
            // 失败提示已由 SaveHelper 弹出；只有本次新增被撤掉，标记不动
            Haptics.error()
        }
    }
}

// MARK: - 导出预览（CSV）

/// 导出预览：整屏一页。页眉三格：把 CSV 存成文件（ShareLink）/ 复制 / 关闭导出。
/// 预览正文、剪贴板复制、临时文件三处用同一份 `text`（金额隐藏时已经是遮罩文本）；
/// `text` 一变（比如预览期间切了隐藏开关），`.task(id: text)` 就用同一个文件名原子重写，
/// 不留下旧明文文件。`stableFileName` 只在本次预览定一次，分钟翻转也不换路径。
struct ExportPreviewView: View {
    /// 从设置 → 数据管理整屏打开时走页眉制
    var asPage: Bool = false
    let title: String
    let text: String
    let fileName: String

    @Environment(\.dismiss) private var dismiss
    @State private var stableFileName: String?
    @State private var fileURL: URL?
    @State private var copied = false

    var body: some View {
        Group {
            if asPage {
                content
                    .pageChrome(title, enabled: true) { actions }
            } else {
                NavigationStack {
                    content
                        .navigationTitle(title)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭导出") { dismiss() }
                            }
                            ToolbarItem(placement: .primaryAction) { actions }
                        }
                }
            }
        }
        .task(id: text) { writeFile() }
    }

    // MARK: 正文

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Radius.gap) {
                Text(text)
                    .font(.system(.footnote, design: .monospaced))
                    .lineSpacing(3)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background {
                        RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                            .fill(Paper.card)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                            .strokeBorder(Paper.hairline, lineWidth: 0.75)
                            .allowsHitTesting(false)
                    }

                Text("预览、复制和存出去的文件是同一份文本：隐藏金额打开时，这里和文件里都只显示 \(Privacy.mask)，不会带出明文金额。")
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let fileURL {
                    Text(fileURL.lastPathComponent)
                        .font(.caption2)
                        .foregroundStyle(Ink.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { PageBackgroundFill().ignoresSafeArea() }
    }

    // MARK: 页眉三格

    @ViewBuilder
    private var actions: some View {
        if let fileURL {
            ShareLink(item: fileURL) {
                HeaderActionIcon(icon: "square.and.arrow.up")
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("把 CSV 存成文件")
        }

        Button(action: copy) {
            HeaderActionIcon(icon: copied ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("复制")
        .accessibilityHint("把这份 CSV 文本复制到剪贴板")

        if asPage {
            PageCloseButton(label: "关闭导出") { dismiss() }
        }
    }

    // MARK: 动作

    private func copy() {
        Haptics.tap()
        // 和预览正文、临时文件是同一份 text（隐藏时已是遮罩文本）
        Backup.copyToPasteboard(text)
        copied = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            copied = false
        }
    }

    /// 把当前 text 落到临时目录；文件名只在本次预览定一次
    private func writeFile() {
        let name = stableFileName ?? fileName
        if stableFileName == nil { stableFileName = name }
        fileURL = Backup.writePreviewFile(text: text, named: name)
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

                SettingsHint("上面两张样张（小组件 / 锁屏）有自己的隐私：默认不显示营业额，点「看一眼」才露数，离开这一页又藏回去；全局开关打开时永远只显示 ••••。设置首页「隐私与安全 → 隐藏金额」是同一个总开关，今天页、经营页、客户欠款、明细、图表和分享卡都跟着它一起藏；点今天页收款卡上的眼睛，也能藏/显；状态重启后还在。")
            } header: {
                SettingsSectionTitle("隐私显示")
            }
        }
        .settingsListChrome()
    }
}

// MARK: - 二级页：周期提醒

/// 提醒组里的第三项：经营页那套周期记账规则的清单 + 加一条（同一个 `AddRecurringView`）。
/// 只读这份清单；删除仍走经营页（长按规则可删，删错能撤销），不在这里再写一套。
private struct RecurringReminderPage: View {
    @Environment(\.colorScheme) private var scheme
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
                                    .foregroundStyle(ThemePalette.of(scheme).textPrimary)

                                Text("每月 \(rule.dayOfMonth) 日 · \(rule.category)")
                                    .font(.caption)
                                    .foregroundStyle(ThemePalette.of(scheme).textSecondary)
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
                SettingsSectionTitle("周期提醒")
            }
        }
        .settingsListChrome()
        .sheet(isPresented: $adding) {
            AddRecurringView().paperPresentation(inherited: scheme)
        }
    }
}

// MARK: - 二级页：声音与触感

/// 原来分成两级的「音效与触感」和「语音播报」合并成一页：
/// 音效、震动、语音播报各占一个分区，不再有同名二级入口，语音播报也不再单独一级。
/// 写回的还是同一批键：feedback.* / feel.click* / voice.*。
private struct SoundHapticsPage: View {
    @Environment(\.colorScheme) private var scheme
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
                SettingsSectionTitle("音效与震动")
            }

            Section {
                ForEach(FeedbackCue.allCases) { cue in
                    feedbackRow(cue, isOn: cueBinding(cue))
                }

                SettingsHint("四个时机可以分开关：关掉一个，它就不出声也不震，别的照常。")
            } header: {
                SettingsSectionTitle("什么时候出声")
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
                SettingsSectionTitle("点击音效")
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
                SettingsSectionTitle("点击触感")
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
                    .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                    .frame(width: 22)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(cue.title)
                        .font(.subheadline)
                        .foregroundStyle(ThemePalette.of(scheme).textPrimary)
                    Text(cue.note)
                        .font(.caption)
                        .foregroundStyle(ThemePalette.of(scheme).textSecondary)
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
                    .foregroundStyle(selected ? Brand.tint(for: scheme) : ThemePalette.of(scheme).textSecondary)
                    .frame(width: 24)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(ThemePalette.of(scheme).textPrimary)

                    Text(note)
                        .font(.caption)
                        .foregroundStyle(ThemePalette.of(scheme).textSecondary)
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
    @AppStorage("soda.paper.glassSaver") private var adapt = true
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @AppStorage("soda.paper.glass") private var glassEnabled = false
    @Environment(\.paperGlass) private var glassActive
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var inheritedScheme

    @State private var theme = ThemeSettingsStore.shared

    private var resolution: ThemeSurfaceResolution {
        theme.material.resolved(role: .keyCard, reduceTransparency: reduceTransparency)
    }

    /// B-1：这一页直接按已选外观解析明暗，不读弹窗滞后的环境 trait
    private var scheme: ColorScheme { theme.appearance.resolved(in: inheritedScheme) }
    private var palette: ThemePalette { .of(scheme) }
    /// 选中态 / 图标用的强调色（跟自定义强调色，按当前明暗取对应那一档）
    private var accent: Color {
        let pair = ThemeAccent.shared.hexes
        return Color(rgb: scheme == .dark ? pair.dark : pair.light)
    }

    var body: some View {
        List {
            Section {
                ForEach(ThemeAppearance.allCases) { option in
                    appearanceRow(option)
                }
                hint("选择「跟随系统」可自动切换浅色和深色，也可以固定使用一种外观。")
            } header: {
                Text("外观")
                    .foregroundStyle(palette.textSecondary)
            }
            Section {
                materialSample
                ForEach(ThemeMaterial.allCases) { option in
                    materialRow(option)
                }
                hint(materialHint)
            } header: {
                SettingsSectionTitle("材质")
            }
            Section {
                Toggle("液态玻璃", isOn: $glassEnabled).settingsRow()
                if glassEnabled {
                    Toggle("低电量模式下使用实色", isOn: $adapt).settingsRow()
                }
                ZStack {
                    Capsule().fill(Brand.color.opacity(0.45)).frame(width: 46, height: 76).rotationEffect(.degrees(35))
                    Label(glassActive ? "原生玻璃已生效" : "当前为实色", systemImage: "square.on.square")
                        .font(.subheadline.bold()).padding(.horizontal, 20).frame(minHeight: 48)
                        .paperFloat(Capsule(), solid: Paper.card)
                }.frame(maxWidth: .infinity).settingsRow()
                hint(glassEnabled && !glassActive
                    ? (opaque ? "系统已开启「降低透明度」，优先使用实色。" :
                       (adapt && ProcessInfo.processInfo.isLowPowerModeEnabled ? "低电量模式已暂停玻璃。关闭上方省电选项可立即恢复。" : "原生玻璃需要 iOS 26 或更高版本。"))
                    : "仅用于底栏、加号、AI 输入栏和浮动按钮。列表、侧栏与卡片保持实色。")
            } header: { SettingsSectionTitle("浮动控件") }
            Section {
                accentRow("品牌绿", light: 0x146B52, dark: 0x2FBF71, isDefault: true)
                accentRow("系统蓝", light: 0x007AFF, dark: 0x0A84FF)
                accentRow("活力橙", light: 0xC34614, dark: 0xFF5A1E)
                accentRow("暖灰褐", light: 0x625E55, dark: 0xA8A49A)
                hint("强调色用于选中状态和主要按钮。也可以到「小工具」的颜色转换里自定义。")
            } header: {
                SettingsSectionTitle("强调色")
            }
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("暖纸 · 石墨").font(PaperType.headline)
                    Text(Privacy.money(2386)).font(PaperType.number).monospacedDigit()
                    Text("示例收款 · 实色卡片").font(.caption).foregroundStyle(Color.white.opacity(0.72))
                }
                .foregroundStyle(Color.white)
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .heroCard()
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } header: {
                SettingsSectionTitle("外观预览")
            }
        }
        .settingsListChrome()
        .environment(\.colorScheme, scheme)
    }

    /// B-1：脚注用当前已解析的次文字色与行底，不跟滞后 trait
    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowBackground(palette.surface)
            .listRowSeparator(.hidden)
    }

    private func accentRow(_ title: String, light: UInt32, dark: UInt32, isDefault: Bool = false) -> some View {
        let pair = ThemeAccent.shared.hexes
        let selected = pair.light == light && pair.dark == dark
        return Button {
            Haptics.tap()
            if isDefault { ThemeAccent.shared.clearCustom() }
            else { ThemeAccent.shared.setCustom(light: light, dark: dark) }
        } label: {
            HStack(spacing: 12) {
                Circle().fill(Color(rgb: scheme == .dark ? dark : light)).frame(width: 30, height: 30)
                    .overlay { Circle().strokeBorder(palette.separator, lineWidth: 1) }
                    .accessibilityHidden(true)
                Text(title).foregroundStyle(palette.textPrimary)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(accent) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(palette.surface)
        .listRowSeparatorTint(palette.separator.opacity(0.7))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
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
                    .foregroundStyle(isOn ? accent : palette.textSecondary)
                    .frame(width: 24)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(.subheadline.weight(isOn ? .semibold : .regular))
                        .foregroundStyle(palette.textPrimary)

                    Text(option.caption)
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                if isOn {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(accent)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(palette.surface)
        .listRowSeparatorTint(palette.separator.opacity(0.7))
        .accessibilityLabel("\(option.title)，\(option.caption)")
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    // MARK: 材质三档

    /// 卡级小样张：小块品牌色底上放一张卡，按当前材质解析结果渲染（不做整屏预览）
    private var materialSample: some View {
        let palette = self.palette
        let res = resolution
        let scheme = self.scheme

        return VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                    .fill(palette.background)

                Circle()
                    .fill((scheme == .dark ? ThemeSemantic.brandDark : ThemeSemantic.brandLight)
                        .opacity(scheme == .dark ? 0.38 : 0.22))
                    .frame(width: 120, height: 120)
                    .offset(x: -70, y: -26)

                Circle()
                    .fill((scheme == .dark ? ThemeSemantic.warningDark : ThemeSemantic.warningLight)
                        .opacity(scheme == .dark ? 0.22 : 0.14))
                    .frame(width: 92, height: 92)
                    .offset(x: 82, y: 30)

                VStack(alignment: .leading, spacing: 3) {
                    Text("本周流水")
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                    Text(Privacy.money(1280))
                        .font(.system(.title3, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(scheme == .dark ? ThemeSemantic.amountDark : ThemeSemantic.amountLight)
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
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .listRowBackground(palette.surface)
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
                ThemeMaterialSwatch(material: option, scheme: scheme)

                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(.subheadline.weight(isOn ? .semibold : .regular))
                        .foregroundStyle(palette.textPrimary)

                    Text(option.caption)
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                if isOn {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(accent)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(palette.surface)
        .listRowSeparatorTint(palette.separator)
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
    /// B-1：外观页直接传入按已选外观解析的明暗，不读滞后 trait
    let scheme: ColorScheme

    var body: some View {
        let palette = ThemePalette.of(scheme)

        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(palette.background)

            Circle()
                .fill((scheme == .dark ? ThemeSemantic.brandDark : ThemeSemantic.brandLight)
                    .opacity(scheme == .dark ? 0.40 : 0.26))
                .frame(width: 34, height: 34)
                .offset(x: -12, y: -10)

            Circle()
                .fill((scheme == .dark ? ThemeSemantic.warningDark : ThemeSemantic.warningLight)
                    .opacity(scheme == .dark ? 0.26 : 0.16))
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
struct SettingsDetailShell<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var inheritedScheme
    @State private var theme = ThemeSettingsStore.shared

    var body: some View {
        let scheme = theme.appearance.resolved(in: inheritedScheme)
        content()
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                PageHeader(title: title, onBack: {
                    Haptics.tap()
                    dismiss()
                }) { EmptyView() }
            }
            .environment(\.colorScheme, scheme)
            .tint(Brand.tint(for: scheme))
    }
}


/// 账本里有没有东西（七类计数纯函数，设置页与自检共用同一口径；临期货不能漏）
enum LedgerDataPresence {
    static func hasAnyData(
        customers: Int, entries: Int, todos: Int, memos: Int,
        deliveries: Int, rules: Int, expiries: Int
    ) -> Bool {
        customers > 0 || entries > 0 || todos > 0 || memos > 0
            || deliveries > 0 || rules > 0 || expiries > 0
    }
}
