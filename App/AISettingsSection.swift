import SwiftUI

/// 设置页里的「AI 接入」：原生分组列表，分开摆服务商 / API 端点 / API Key / 模型 / 余额 / 连接测试。
/// A-3 只整理配置与展示：
/// - Key 仍只进这台设备的钥匙串，界面上只显示后 4 位；
/// - 填好 Key 自动拉模型列表可点选，同时永远保留手填模型名（兼容没有 /models 的 BYOK 端点）；
/// - 余额默认隐藏，用户点了才查、才显示；只有服务商真的支持余额查询才显示数字，否则写「不可查询」，不把未知值当 ¥0；
/// - 低于 ¥5 橙色提醒、低于 ¥1 提示充值，沿用 AIWalletSnapshot 里已有阈值；
/// - 连接测试明确写成功或失败原因。
/// 这一版只存配置，不把请求接进解析流程（确认卡机制原样不动）。
struct AISettingsSection: View {
    @AppStorage("soda.ai.stream") private var streamAnswers = false
    @Environment(\.colorScheme) private var scheme
    @AppStorage("aiProvider") private var providerRaw = AIProvider.deepseek.rawValue
    @AppStorage("aiBaseURL") private var baseURL = AIProvider.deepseek.defaultBase
    @AppStorage("aiModel") private var model = AIProvider.deepseek.defaultModel
    /// 拉回来的模型名缓存：下次进设置页就不用再等一次网络
    @AppStorage("aiModelListJSON") private var modelListJSON = ""

    @State private var savedKey: String?
    @State private var draftKey = ""
    @State private var editingKey = false
    @State private var keyMessage: String?
    @State private var probe: Probe = .idle
    /// 模型列表：拉了没拉、拉失败没有
    @State private var loadingModels = false
    @State private var modelNote: String?
    /// 列表里没有想要的？切回手输
    @State private var manualModel = false
    /// AI 余额默认隐藏，点「查看余额」才拉一次、才显示（金额不摆在设置页上）
    @State private var revealBalance = false
    /// 余额查询能力只跟当前接口地址走（官方 DeepSeek 才有 /user/balance）
    @State private var wallet = AIWallet.shared

    /// 测试连接的三态：没试过 / 正在连 / 有结论
    enum Probe: Equatable {
        case idle
        case running
        case done(ok: Bool, text: String)
    }

    private var provider: AIProvider {
        AIProvider(rawValue: providerRaw) ?? .deepseek
    }

    private var allPresets: [String] {
        AIProvider.allCases.flatMap { [$0.defaultBase, $0.defaultModel] }.filter { !$0.isEmpty }
    }

    /// 当前接口地址是否真的支持余额查询
    private var balanceSupported: Bool {
        AIWalletAPI.isDeepSeek(base: baseURL)
    }

    /// 从缓存里读回来的模型名
    private var models: [String] {
        guard let data = modelListJSON.data(using: .utf8),
              let list = try? JSONDecoder().decode([String].self, from: data)
        else { return [] }
        return list
    }

    private var modelsEmptyOrManual: Bool { models.isEmpty || manualModel }

    var body: some View {
        Group {
            Section {
                Toggle("经营问答逐字显示", isOn: $streamAnswers).settingsRow()
            } footer: {
                Text("适用于支持流式回复的服务。不兼容时切回本地回答，关闭后可使用普通请求。")
            }
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label(provider.title, systemImage: "sparkles").font(PaperType.pageTitle)
                    Text(savedKey?.isEmpty == false ? "已保存密钥" : "尚未配置密钥")
                        .font(.subheadline).foregroundStyle(Paper.onInkSoft)
                    Text("当前模型 · " + (model.isEmpty ? "未选择" : model))
                        .font(.footnote).lineLimit(2).truncationMode(.middle)
                }
                .foregroundStyle(Paper.onInk).padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Paper.ink(for: scheme), in: RoundedRectangle(cornerRadius: Radius.card))
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            Section {
                providerRow.settingsRow()
                SettingsHint(provider.note)
                baseURLRow.settingsRow()
                SettingsHint("核对服务地址后再保存密钥。请求会发往这个地址。")
            } header: { SettingsSectionTitle("服务商与接口地址") }
            Section {
                keyRow.privacySensitive().settingsRow()
                SettingsHint("密钥保存在本机钥匙串，仅显示末四位，不写入账本备份。")
                modelRow.settingsRow()
                SettingsHint("确认服务地址后，可手动获取模型列表或填写模型名称。")
            } header: { SettingsSectionTitle("密钥与模型") }
            Section {
                testRow.settingsRow()
            } header: { SettingsSectionTitle("连接测试") }
            Section {
                balanceRows.privacySensitive()
            } header: { SettingsSectionTitle("账户余额") }
        }
        .task {
            // 每次进设置页都从钥匙串读一次（别处也可能清过）
            if savedKey == nil {
                savedKey = AIKeychain.read()
                editingKey = savedKey == nil
            }
        }
        // P2：离开这一页就把余额重新藏回去，草稿里的 Key 也不留着
        .onChange(of: baseURL) { _, _ in wallet.invalidate(); revealBalance = false }
        .onDisappear {
            revealBalance = false
            draftKey = ""
            editingKey = savedKey != nil
        }
    }

    // MARK: 余额（默认隐藏 · 只显示真正可查的服务商）

    @ViewBuilder
    private var balanceRows: some View {
        if revealBalance {
            if balanceSupported {
                AIWalletCard()
                    .settingsRow()
            } else {
                unsupportedBalanceRow
                    .settingsRow()
            }

            Button {
                Haptics.tap()
                revealBalance = false
            } label: {
                HStack(spacing: 12) {
                    Label("收起余额", systemImage: "eye.slash")
                        .foregroundStyle(ThemePalette.of(scheme).textPrimary)
                    Spacer(minLength: 8)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .settingsRow()
            .accessibilityLabel("收起余额")
        } else {
            Button {
                Haptics.tap()
                revealBalance = true
                if balanceSupported {
                    Task { await wallet.refresh(force: true) }
                }
            } label: {
                HStack(spacing: 12) {
                    Label("AI 余额", systemImage: "creditcard")
                        .foregroundStyle(ThemePalette.of(scheme).textPrimary)
                    Spacer(minLength: 8)
                    Text(balanceSupported ? "已隐藏 · 点开查看" : "不可查询")
                        .font(.subheadline)
                        .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .settingsRow()
            .accessibilityLabel(balanceSupported ? "AI 余额，已隐藏，点开查看" : "AI 余额，不可查询")
        }
    }

    /// 不支持余额查询的服务商：明说「不可查询」，绝不显示 ¥0 或「—」冒充数字
    private var unsupportedBalanceRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("不可查询", systemImage: "creditcard")
                .font(.subheadline)
                .foregroundStyle(ThemePalette.of(scheme).textPrimary)

            Text("当前服务商不支持余额查询（只有 DeepSeek 官方接口有 /user/balance）。没有余额数据时不会显示成 ¥0。")
                .font(.footnote)
                .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: 服务商

    private var providerRow: some View {
        HStack(spacing: 12) {
            Label("服务商", systemImage: "sparkles")
                .foregroundStyle(ThemePalette.of(scheme).textPrimary)

            Spacer(minLength: 8)

            Menu {
                ForEach(AIProvider.allCases) { option in
                    Button {
                        choose(option)
                    } label: {
                        if option == provider {
                            Label(option.title, systemImage: "checkmark")
                        } else {
                            Text(option.title)
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(provider.title)
                        .font(.subheadline)
                        .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                        .multilineTextAlignment(.trailing)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                }
            }
            .accessibilityLabel("服务商，当前 \(provider.title)")
            .accessibilityHint("可切换 DeepSeek、OpenAI 或自定义兼容接口")
        }
        .frame(minHeight: 44)
    }

    /// 换服务商时把地址和模型名一起换成它的默认值——但只在用户没自己改过的情况下，
    /// 手填的地址不会被「切一下就抹掉」。缓存的模型列表跟着清空，避免串到别家。
    private func choose(_ option: AIProvider) {
        guard option != provider else { return }

        if option != .custom {
            let base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            if base.isEmpty || allPresets.contains(base) {
                baseURL = option.defaultBase
            }
            let name = model.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty || allPresets.contains(name) {
                model = option.defaultModel
            }
        }

        providerRaw = option.rawValue
        probe = .idle
        revealBalance = false
        modelNote = nil
        manualModel = false
        modelListJSON = ""
        Haptics.tap()

        wallet.invalidate()
    }

    // MARK: API 端点

    private var baseURLRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Text("接口地址")
                    .foregroundStyle(ThemePalette.of(scheme).textPrimary)

                Spacer(minLength: 8)

                if provider != .custom, baseURL != provider.defaultBase {
                    Button("用默认") {
                        baseURL = provider.defaultBase
                        probe = .idle
                    }
                    .font(.footnote)
                    .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                    .accessibilityLabel("接口地址恢复成 \(provider.title) 的默认值")
                }
            }

            TextField(provider.defaultBase.isEmpty ? "https://…" : provider.defaultBase, text: $baseURL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .font(.system(.subheadline, design: .monospaced))
                .foregroundStyle(ThemePalette.of(scheme).textPrimary)
                .frame(minHeight: 44)
                .accessibilityLabel("接口地址")
        }
        .onChange(of: baseURL) { _, _ in
            probe = .idle
        }
    }

    // MARK: API Key

    private var keyRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Label("API Key", systemImage: "key")
                    .foregroundStyle(ThemePalette.of(scheme).textPrimary)

                Spacer(minLength: 8)

                if let savedKey, !editingKey {
                    Text("后 4 位 \(AIKeychain.last4(savedKey))")
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                        .accessibilityLabel("API Key 已配置，后四位 \(AIKeychain.last4(savedKey))")

                    Button("更换") {
                        editingKey = true
                        draftKey = ""
                        keyMessage = nil
                    }
                    .font(.subheadline)
                    .foregroundStyle(ThemePalette.of(scheme).textPrimary)
                }
            }
            .frame(minHeight: 44)

            if editingKey || savedKey == nil {
                HStack(spacing: 12) {
                    SecureField("粘贴 Key，存进本机钥匙串", text: $draftKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.subheadline, design: .monospaced))
                        .frame(minHeight: 44)
                        .accessibilityLabel("API Key")

                    Button("保存") { commitKey() }
                        .font(PaperType.action)
                        .foregroundStyle(ThemePalette.of(scheme).textPrimary)
                        .disabled(draftKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if savedKey != nil {
                        Button("取消") {
                            editingKey = false
                            draftKey = ""
                            keyMessage = nil
                        }
                        .font(.subheadline)
                        .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                    }
                }
            } else {
                Button("清除 Key") {
                    clearKey()
                }
                .font(.footnote)
                // 中性墨色：红只留给真正的错误，这里只是「不想用了」
                .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                .frame(minHeight: 32)
            }

            if let keyMessage {
                Text(keyMessage)
                    .font(.footnote)
                    .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func commitKey() {
        let trimmed = draftKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        guard AIKeychain.save(trimmed) else {
            keyMessage = "没写进钥匙串，再试一次。"
            Haptics.error()
            return
        }

        savedKey = trimmed
        draftKey = ""
        editingKey = false
        keyMessage = "已存进本机钥匙串，备份里不会有它。"
        probe = .idle
        Haptics.success()
        NotificationCenter.default.post(name: .aiKeyDidChange, object: nil)

        wallet.invalidate()
    }

    private func loadModels(quiet: Bool, key: String? = nil) async {
        guard let usable = (key ?? savedKey)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !usable.isEmpty
        else {
            if !quiet { modelNote = "先存 Key 才能拉模型列表。" }
            return
        }

        guard !loadingModels else { return }
        loadingModels = true
        if !quiet { modelNote = nil }

        let result = await AIConnection.fetchModels(base: baseURL, key: usable)
        loadingModels = false

        if result.ok {
            if let data = try? JSONEncoder().encode(result.models),
               let text = String(data: data, encoding: .utf8) {
                modelListJSON = text
            }
            manualModel = false
            let name = model.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty || !result.models.contains(name) {
                if name.isEmpty || allPresets.contains(name) {
                    // 空 / 还是服务商默认值：自动换到列表里最像的一个
                    let preferred = result.models.first { $0.contains("flash") }
                        ?? result.models.first { $0.contains("chat") }
                        ?? result.models[0]
                    model = preferred
                    modelNote = "原来的「\(name.isEmpty ? "空" : name)」不在列表里，已换成 \(preferred)。"
                } else {
                    // 用户手填的名字：保留，不悄悄改掉
                    modelNote = "拉到 \(result.models.count) 个模型；当前「\(name)」不在列表里，保留手填，也可以点选别的。"
                }
            } else {
                modelNote = "拉到 \(result.models.count) 个模型名，点「\(name)」可以换。"
            }
            if !quiet { Haptics.success() }
        } else if !quiet {
            modelNote = result.error
        }
    }

    private func clearKey() {
        AIKeychain.delete()
        savedKey = nil
        draftKey = ""
        editingKey = true
        revealBalance = false
        keyMessage = "已清除。"
        probe = .idle
        Haptics.warning()
        NotificationCenter.default.post(name: .aiKeyDidChange, object: nil)
        wallet.invalidate()
    }

    // MARK: 模型

    private var modelRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Label("模型", systemImage: "cpu")
                    .foregroundStyle(ThemePalette.of(scheme).textPrimary)

                Spacer(minLength: 8)

                if loadingModels {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("正在拉模型列表")
                } else if savedKey != nil {
                    Button(models.isEmpty ? "拉列表" : "刷新") {
                        Task { await loadModels(quiet: false) }
                    }
                    .font(.footnote)
                    .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                    .accessibilityLabel("重新拉一次模型列表")
                }

                if provider != .custom, model != provider.defaultModel, !provider.defaultModel.isEmpty {
                    Button("用默认") { model = provider.defaultModel }
                        .font(.footnote)
                        .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                        .accessibilityLabel("模型名恢复成 \(provider.defaultModel)")
                }
            }
            .frame(minHeight: 44)

            if modelsEmptyOrManual {
                TextField(provider.defaultModel.isEmpty ? "例如 deepseek-flash" : provider.defaultModel, text: $model)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(ThemePalette.of(scheme).textPrimary)
                    .frame(minHeight: 44)
                    .accessibilityLabel("模型名")

                if !models.isEmpty {
                    Button("从列表里点选") { manualModel = false }
                        .font(.footnote)
                        .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                        .accessibilityLabel("改成从列表里点选模型")
                }
            } else {
                // 点选：当前名字 + 下拉，底下留一条「手动输入」的退路
                Menu {
                    ForEach(models, id: \.self) { name in
                        Button {
                            model = name
                            modelNote = "已选 \(name)。"
                            Haptics.tap()
                        } label: {
                            if name == model {
                                Label(name, systemImage: "checkmark")
                            } else {
                                Text(name)
                            }
                        }
                    }
                    Divider()
                    Button("手动输入…") { manualModel = true }
                } label: {
                    HStack(spacing: 5) {
                        Text(model.isEmpty ? "选一个模型" : model)
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundStyle(ThemePalette.of(scheme).textPrimary)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("模型名，当前 \(model.isEmpty ? "未选" : model)")
                .accessibilityHint("点开列出拉回来的模型名，也可以切回手动输入")
            }

            if let modelNote {
                Text(modelNote)
                    .font(.footnote)
                    .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 测试连接

    private var testRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task { await runTest() }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "bolt.horizontal.circle")
                        .font(.system(size: 17))
                        .foregroundStyle(Brand.color)
                        .accessibilityHidden(true)

                    Text(probe == .running ? "正在连接…" : "测试连接")
                        .font(.body)
                        .foregroundStyle(ThemePalette.of(scheme).textPrimary)

                    Spacer(minLength: 8)

                    if probe == .running {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(probe == .running)
            .accessibilityLabel("测试连接")
            .accessibilityHint("用填好的地址和 Key 连一次服务商，验证配置")

            if case let .done(ok, text) = probe {
                AIInlineNotice(
                    kind: ok ? .success : AINoticeKind.classify(text),
                    message: ok ? "连接成功" : "连接失败",
                    detail: text
                )
            }
        }
    }

    /// 只查 `/models`：不花 token，也不会因为余额不足误报配置错误
    private func runTest() async {
        probe = .running

        // 还没保存的草稿也能直接测，省得先存再改
        let key = savedKey ?? draftKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let result = await AIConnection.probe(base: baseURL, model: model, key: key)

        probe = .done(ok: result.ok, text: result.message)
        if result.ok { Haptics.success() } else { Haptics.warning() }
    }
}
