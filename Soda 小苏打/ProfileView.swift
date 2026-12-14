import SwiftUI
import SwiftData

// MARK: - 设置分组

/// 设置首页一格 = 一个分组，点进二级页。
/// 首页只放「AI 余额」一块大格，其余全部收进格子里；长说明都搬到二级页底部。
enum SettingsGroup: String, CaseIterable, Hashable, Identifiable {
    case ai, car, privacy, reminder, feel, voice, appearance, visual, intro, data

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ai: "AI 接入"
        case .car: "车辆"
        case .privacy: "隐私"
        case .reminder: "提醒"
        case .feel: "音效与触感"
        case .voice: "语音播报"
        case .appearance: "外观"
        case .visual: "视觉效果"
        case .intro: "介绍"
        case .data: "数据与关于"
        }
    }

    var icon: String {
        switch self {
        case .ai: "sparkles"
        case .car: "car"
        case .privacy: "eye.slash"
        case .reminder: "bell"
        case .feel: "hand.tap"
        case .voice: "waveform"
        case .appearance: "photo.on.rectangle.angled"
        case .visual: "circle.hexagongrid"
        case .intro: "book"
        case .data: "externaldrive"
        }
    }

    /// 格子里那一行小字（一级页只留这些，长说明在二级页）
    var caption: String {
        switch self {
        case .ai: "服务商、Key、模型"
        case .car: "令牌与只读车况"
        case .privacy: "收款金额藏不藏"
        case .reminder: "每日一条摘要"
        case .feel: "点击音色与震动"
        case .voice: "语速音调与引擎"
        case .appearance: "网格或相册照片"
        case .visual: "玻璃高光与动效"
        case .intro: "四页功能介绍"
        case .data: "示例、清空、版本"
        }
    }

    /// 一级页的五排（每排两格）
    static let rows: [[SettingsGroup]] = [
        [.ai, .car],
        [.privacy, .reminder],
        [.feel, .voice],
        [.appearance, .visual],
        [.intro, .data]
    ]
}

// MARK: - 设置

/// 设置：便当盒一级页（顶部只留 AI 余额）+ 每个分组一块格子，点进二级页。
/// 所有开关仍读写原来那几个 AppStorage / 钥匙串键，存储逻辑一处没改。
struct ProfileView: View {
    /// 从侧边栏整屏打开时走页眉制（App 自己的大标题 + 关闭圆钮）
    var asPage: Bool = false

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @Query private var entries: [LedgerEntry]
    @Query private var customers: [Customer]
    @Query private var todos: [TodoItem]
    @Query private var memos: [Memo]
    @Query private var rules: [RecurringRule]
    @Query private var deliveries: [Delivery]

    @AppStorage("businessSinceEpoch") private var sinceEpoch: Double = 0
    @AppStorage(MorningBrief.enabledKey) private var briefOn = false
    /// 每日提醒的时间：只存时分两个整数（默认 8:00）
    @AppStorage(MorningBrief.hourKey) private var briefHour = MorningBrief.defaultHour
    @AppStorage(MorningBrief.minuteKey) private var briefMinute = MorningBrief.defaultMinute
    /// 视觉效果三档（完整 / 精简 / 省电）
    @AppStorage(VisualQuality.key) private var qualityRaw = VisualQuality.full.rawValue
    /// 示例数据载入过的标记，退出重进也不会又给一次机会
    @AppStorage("sampleSeeded") private var seeded = false
    /// 收款金额藏不藏：和今天页、经营页共用一个键
    @AppStorage(Privacy.key) private var amountHidden = false
    /// 反馈：两个总开关（声音 / 震动）+ 四个时机各一个
    @AppStorage(Feedback.soundKey) private var feedbackSound = true
    @AppStorage(Feedback.hapticKey) private var feedbackHaptic = true
    @AppStorage("feedback.cue.launch") private var cueLaunch = true
    @AppStorage("feedback.cue.saved") private var cueSaved = true
    @AppStorage("feedback.cue.checked") private var cueChecked = true
    @AppStorage("feedback.cue.deleted") private var cueDeleted = true
    /// 点击音效 / 触感：设置页那一行要跟着变，所以也挂 @AppStorage
    @AppStorage(Feel.soundKey) private var feelSoundRaw = ClickSound.classic.rawValue
    @AppStorage(Feel.hapticKey) private var feelHapticRaw = ClickHaptic.light.rawValue

    /// 绿色介绍页（老版介绍页，第 57 轮按原样恢复）：墨绿一整屏，随时可以重看。
    /// 新版本第一次开启时它也会自动弹一次（作为「版本更新内容」），这里只是入口。
    @State private var showingWelcome = false
    @State private var confirmingClear = false
    @State private var confirmingSeed = false
    @State private var briefDenied = false
    @State private var showingWallpaper = false
    /// 音效与触感：和工具页共用同一块设置内容
    @State private var showingFeel = false
    /// 动效样片：液体玻璃录音
    @State private var showingRecorder = false
    /// 玻璃主题（Theme Center）
    @State private var showingGlassCenter = false
    @State private var glass = GlassThemeStore.shared
    /// 壁纸选择（格子里显示当前那张的名字）
    @State private var store = WallpaperStore.shared

    var body: some View {
        NavigationStack {
            home
                .navigationDestination(for: SettingsGroup.self) { group in
                    SettingsDetailShell(title: group.title) {
                        detailList(group)
                    }
                }
                .fullScreenCover(isPresented: $showingWallpaper) {
                    WallpaperView(asPage: true)
                }
                .fullScreenCover(isPresented: $showingRecorder) {
                    LiquidGlassRecorderDemo()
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
                .sheet(isPresented: $showingWelcome) {
                    IntroView {
                        showingWelcome = false
                    }
                }
                .sheet(isPresented: $showingFeel) {
                    FeelSettingsSheet()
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
        }
    }

    // MARK: 便当盒首页

    /// 顶部一块 AI 余额，下面五排两列。没有车辆卡、没有流水卡。
    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Radius.gap) {
                balanceTile

                ForEach(Array(SettingsGroup.rows.enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .top, spacing: Radius.gap) {
                        ForEach(row) { group in
                            tile(group)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .paperBackground()
    }

    /// 余额格：整张卡就是 AIWalletCard，外面一层玻璃
    private var balanceTile: some View {
        AIWalletCard()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(.strong)
    }

    /// 一格：图标 + 名字 + 一行小字 + 箭头
    private func tile(_ group: SettingsGroup) -> some View {
        NavigationLink(value: group) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: group.icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Brand.color)
                        .frame(width: 30, height: 30)
                        .background(
                            Brand.color.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                        .accessibilityHidden(true)

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Ink.tertiary)
                        .accessibilityHidden(true)
                }

                Text(group.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Text(caption(for: group))
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: captionBox, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .padding(14)
            .glassCard(.light)
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(group.title)，\(caption(for: group))")
        .accessibilityHint("打开\(group.title)设置")
    }

    /// 两行小字固定占位，一排两格才能高低平齐
    @ScaledMetric(relativeTo: .caption) private var captionBox: CGFloat = 30

    /// 格子里的小字：有的格带当前值（壁纸名字、音效组合、提醒时间）
    private func caption(for group: SettingsGroup) -> String {
        switch group {
        case .feel: feelSummary
        case .appearance: store.kind(for: colorScheme).title
        case .reminder: briefOn ? "每天 \(MorningBrief.timeText)" : "现在关着"
        case .intro: "墨绿一整屏"
        case .data: sampleLoaded ? "示例已载入" : "示例、清空、版本"
        case .visual: glass.theme == .atmos ? "\(quality.title) · 大气玻璃" : "\(quality.title) · 玻璃关闭"
        default: group.caption
        }
    }

    // MARK: 二级页

    @ViewBuilder
    private func detailList(_ group: SettingsGroup) -> some View {
        switch group {
        case .ai:
            // 这一组自带余额卡与两段说明（服务商 / 地址 / Key / 模型 / 测试连接）
            List { AISettingsSection() }
                .settingsList()

        case .car:
            List { CarSettingsSection() }
                .settingsList()

        case .privacy:
            List {
                Section {
                    Toggle("隐藏收款金额", isOn: $amountHidden.animation())
                        .cardRow(top: true, bottom: true)
                        .onChange(of: amountHidden) { _, _ in Haptics.tap() }

                    // 小组件 / 锁屏样张：这个 App 没有扩展，用两张实时样张说明同一开关的效果
                    PrivacySurfacesPreview()
                        .listRowInsets(EdgeInsets(top: 8, leading: 32, bottom: 8, trailing: 32))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } header: {
                    Text("隐私").pinnedHeader()
                }

                Section {
                    Text("小组件和锁屏卡片（上面两张样张）读的就是这一个开关，今天页、经营页的收款数字也跟着藏。点今天页收款卡右上角的眼睛、或把卡角往右下拖，也能藏/显；状态重启后还在。")
                        .sectionNote()
                } header: {
                    Text("说明").pinnedHeader()
                }
            }
            .settingsList()

        case .reminder:
            List {
                Section {
                    Toggle("每日提醒", isOn: $briefOn)
                        .cardRow(top: true, bottom: !briefOn)
                        .onChange(of: briefOn) { _, on in
                            handleBriefToggle(on)
                        }

                    if briefOn {
                        DatePicker("提醒时间", selection: briefTime, displayedComponents: .hourAndMinute)
                            .cardRow(bottom: true)
                    }
                } header: {
                    Text("提醒").pinnedHeader()
                }

                Section {
                    Text("每天 \(MorningBrief.timeText) 留一条摘要：只写今天记了几笔、还有几笔没收（有逾期再提一句），金额和客户名一个都不写。不出声、不弹横幅，只在通知中心和锁屏上等你打开；笔数是每次打开 App 时按账本重算的。今天页那张「今日晨报」卡是 App 里的，不会另外再推一条。")
                        .sectionNote()
                } header: {
                    Text("说明").pinnedHeader()
                }
            }
            .settingsList()

        case .feel:
            List {
                Section {
                    Toggle("声音", isOn: $feedbackSound)
                        .cardRow(top: true)
                        .onChange(of: feedbackSound) { _, on in
                            if on { Feedback.play(.checked) }
                        }

                    Toggle("震动", isOn: $feedbackHaptic)
                        .cardRow()
                        .onChange(of: feedbackHaptic) { _, on in
                            if on { Haptics.tap() }
                        }
                } header: {
                    Text("总开关").pinnedHeader()
                }

                Section {
                    ForEach(FeedbackCue.allCases) { cue in
                        feedbackRow(cue, isOn: cueBinding(cue))
                    }
                } header: {
                    Text("什么时候出声").pinnedHeader()
                }

                Section {
                    Button {
                        showingFeel = true
                    } label: {
                        HStack(spacing: 10) {
                            Label("音效与触感", systemImage: "hand.tap")
                                .foregroundStyle(.primary)
                            Spacer(minLength: 8)
                            Text(feelSummary)
                                .font(.subheadline)
                                .foregroundStyle(Ink.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(Ink.tertiary)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .cardRow()
                } header: {
                    Text("音效与触感").pinnedHeader()
                }

                Section {
                    Text("手机拨到侧边静音时不出声，震动照旧（只震不响）。")
                        .sectionNote()
                    Text("四个时机可以分开关：关掉一个，它就不出声也不震，别的照常。")
                        .sectionNote()
                    Text("点击音效：关 / 经典 / 清脆 / 柔和 / 纯净；点击触感：关 / 轻触 / 选择 / 柔和 / 标准 / 强烈。选的时候当场响一声、震一下，改完全 App 立刻生效，重启也还在。")
                        .sectionNote()
                } header: {
                    Text("说明").pinnedHeader()
                }
            }
            .settingsList()

        case .voice:
            // 播报（开关 / 语速 / 音调 / 试听）+ AI 声音（系统语音或豆包）
            List {
                VoiceSettingsSection()
                DoubaoSettingsSection()
            }
            .settingsList()

        case .appearance:
            List {
                Section {
                    wallpaperRow
                } header: {
                    Text("外观").pinnedHeader()
                }

                Section {
                    Text("浅色和深色可以各设一张：6 张内置网格渐变，或从相册选照片（自动模糊 + 按平均色压暗/提亮，对比度 ≥4.5:1）。只存本机。")
                        .sectionNote()
                } header: {
                    Text("说明").pinnedHeader()
                }
            }
            .settingsList()

        case .visual:
            List {
                Section {
                    Button {
                        Haptics.tap()
                        showingGlassCenter = true
                    } label: {
                        glassThemeRow
                    }
                    .buttonStyle(.plain)
                    .cardRow(top: true, bottom: true)
                    .fullScreenCover(isPresented: $showingGlassCenter) {
                        GlassThemeCenterView()
                    }
                } header: {
                    Text("玻璃主题").pinnedHeader()
                }

                Section {
                    ForEach(VisualQuality.allCases) { option in
                        qualityRow(option)
                    }
                } header: {
                    Text("视觉效果").pinnedHeader()
                }

                Section {
                    LiquidGlassRecorderEntry()
                } header: {
                    Text("动效样片").pinnedHeader()
                }

                Section {
                    Text("「完整」才有陀螺仪高光和水面微波；「省电」把卡片换成实色、动画全停。系统开了「减弱动态效果」时，高光和动画同样会自动让路。")
                        .sectionNote()
                    Text("一段会伸缩的玻璃录音条：点麦克风长成胶囊、计时数着走、玻璃里一层品牌绿的彩光随音量呼吸；拖它会往手指方向拉长再弹回，点方块收回成一颗圆钮。语音记账页里用的就是这一块（那里接的是真实麦克风电平）。")
                        .sectionNote()
                } header: {
                    Text("说明").pinnedHeader()
                }
            }
            .settingsList()

        case .intro:
            List {
                Section {
                    Button {
                        Haptics.tap()
                        showingWelcome = true
                    } label: {
                        introRow("重新介绍", icon: "leaf.fill", note: "墨绿一整屏，四件事看完", top: true, bottom: true)
                    }
                    .buttonStyle(.plain)
                    .cardRow(top: true, bottom: true)
                    .accessibilityHint("打开绿色介绍页")
                } header: {
                    Text("介绍").pinnedHeader()
                }

                Section {
                    Text("墨绿一整屏的老式介绍页：应用图标、Soda 小苏打、slogan、四件事，最底下一颗「开始记账」。")
                        .sectionNote()
                    Text("新增功能后版本号递增，那一版第一次开启时会自动弹一次这一页作为「版本更新内容」。看完、跳过、往下滑关掉都算看过，记下版本号，之后不再弹。")
                        .sectionNote()
                    Text("平时冷启动只有开屏的图标、名字和 slogan。四页功能介绍（经营 / AI 助手 / 阅读 · 小工具 / 外观）在侧边栏的「功能介绍」里。")
                        .sectionNote()
                } header: {
                    Text("说明").pinnedHeader()
                }
            }
            .settingsList()

        case .data:
            List {
                Section {
                    Button(sampleLoaded ? "示例数据已载入" : "载入示例数据") {
                        confirmingSeed = true
                    }
                    .foregroundStyle(sampleLoaded ? Ink.secondary : .primary)
                    .disabled(sampleLoaded)
                    .cardRow()
                } header: {
                    Text("示例数据").pinnedHeader()
                }

                Section {
                    Button("清空全部数据", role: .destructive) {
                        confirmingClear = true
                    }
                    .cardRow()
                }

                Section {
                    LabeledContent("版本") {
                        Text(Soda.versionLine)
                            .foregroundStyle(Ink.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .cardRow()
                }

                Section {
                    Text("示例数据用来检查长名字、五位数和逾期；会往当前账本里写 4 位客户、6 笔账、4 件待办、3 单外卖和 1 条备忘。清空全部数据后可以再载入一次。")
                        .sectionNote()
                    Text("客户、账目、待办、备忘、周期规则、配送单和临期货都会删掉，没法恢复。")
                        .sectionNote()
                    Text("账本存在这台手机上，不上传、不用注册账号。语音识别由系统处理，可能用到网络。")
                        .sectionNote()
                } header: {
                    Text("说明").pinnedHeader()
                }
            }
            .settingsList()
        }
    }

    /// 介绍组的行：一枚方牌图标 + 名字 + 一行小字 + 箭头（点整行就开）
    private func introRow(
        _ title: String,
        icon: String,
        note: String,
        top: Bool,
        bottom: Bool
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Brand.color)
                .frame(width: 30, height: 30)
                .background(
                    Brand.color.opacity(0.14),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Text(note)
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Ink.tertiary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title)，\(note)")
    }

    /// 玻璃主题那一行：当前主题 + 箭头（点开 Theme Center）
    private var glassThemeRow: some View {
        HStack(spacing: 10) {
            Label("主题中心", systemImage: "square.stack.3d.up")
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            Text(glass.theme.title)
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Ink.tertiary)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("主题中心，当前\(glass.theme.title)")
        .accessibilityHint("打开玻璃主题中心")
    }

    private var wallpaperRow: some View {
        Button {
            showingWallpaper = true
        } label: {
            HStack(spacing: 10) {
                Label("壁纸", systemImage: "photo.on.rectangle.angled")
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                Text(store.kind(for: colorScheme).title)
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .cardRow()
    }

    // MARK: 反馈

    /// 设置页那一行行尾：现在的音效和触感
    private var feelSummary: String {
        let sound = ClickSound(rawValue: feelSoundRaw) ?? .classic
        let haptic = ClickHaptic(rawValue: feelHapticRaw) ?? .light
        return sound.title + " · " + haptic.title
    }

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
        .cardRow(top: cue == .launch, bottom: cue == .deleted)
        .onChange(of: isOn.wrappedValue) { _, on in
            if on { Feedback.play(cue) }
        }
    }

    // MARK: 视觉效果

    private var quality: VisualQuality {
        VisualQuality(rawValue: qualityRaw) ?? .full
    }

    /// 一档一行：名字 + 一句说明 + 选中勾（绿只给这一个勾）
    private func qualityRow(_ option: VisualQuality) -> some View {
        let all = VisualQuality.allCases
        let isOn = quality == option

        return Button {
            guard quality != option else { return }
            Haptics.tap()
            qualityRaw = option.rawValue
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(option.title)
                        .font(.subheadline.weight(isOn ? .semibold : .regular))
                        .foregroundStyle(.primary)
                    Text(option.caption)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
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
        .cardRow(top: all.first == option, bottom: all.last == option)
        .accessibilityLabel("\(option.title)，\(option.caption)")
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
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

/// 二级页的列表底：inset 分组 + 统一间距 + 中性文字 + 壁纸
private struct SettingsListStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .listStyle(.inset)
            .listSectionSpacing(Radius.gap)
            .tint(.primary)
            .paperBackground()
    }
}

private extension View {
    func settingsList() -> some View { modifier(SettingsListStyle()) }
}

/// 动效样片入口：点开全屏的液体玻璃录音
private struct LiquidGlassRecorderEntry: View {
    @State private var showing = false

    var body: some View {
        Button {
            Haptics.tap()
            showing = true
        } label: {
            HStack(spacing: 10) {
                Label("液体玻璃录音", systemImage: "waveform.circle.fill")
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .cardRow()
        .fullScreenCover(isPresented: $showing) {
            LiquidGlassRecorderDemo()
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
