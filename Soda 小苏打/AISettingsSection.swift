import SwiftUI

/// 设置页里的「AI 接入」分组：服务商 / 接口地址 / API Key / 模型名 + 测试连接。
/// 这一版只存配置，不把请求接进解析流程（确认卡机制原样不动）。
struct AISettingsSection: View {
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

    /// 从缓存里读回来的模型名
    private var models: [String] {
        guard let data = modelListJSON.data(using: .utf8),
              let list = try? JSONDecoder().decode([String].self, from: data)
        else { return [] }
        return list
    }

    private var modelsEmptyOrManual: Bool { models.isEmpty || manualModel }

    var body: some View {
        Section {
            providerRow
                .settingsRow()

            baseURLRow
                .settingsRow()

            keyRow
                .settingsRow()

            modelRow
                .settingsRow()

            // DeepSeek 余额：默认隐藏，点「查看余额」才开始查、才显示（总 / 赠送 / 充值分开，失败写明原因）
            balanceRows

            testRow
                .settingsRow()

            SettingsHint(provider.note)

            SettingsHint("Key 只进这台设备的钥匙串：不在源码里、不进备份 JSON、不同步 iCloud，界面上只显示后 4 位；清空账本也不会删掉它。配好之后：规则拿不准的句子（一句多事、分类不明）才会送去读，回来的金额分类仍要逐张确认。")
        } header: {
            Text("AI 接入")
        }
        .task {
            // 每次进设置页都从钥匙串读一次（别处也可能清过）
            if savedKey == nil {
                savedKey = AIKeychain.read()
                editingKey = savedKey == nil
            }
            // 有 Key 但列表是空的（比如刚升完版）：静默拉一次，拉不到也不打扰
            if let savedKey, models.isEmpty {
                await loadModels(quiet: true, key: savedKey)
            }
        }
    }

    // MARK: 余额（默认隐藏）

    @ViewBuilder
    private var balanceRows: some View {
        if revealBalance {
            AIWalletCard()
                .settingsRow()

            Button {
                Haptics.tap()
                revealBalance = false
            } label: {
                HStack(spacing: 10) {
                    Label("收起余额", systemImage: "eye.slash")
                        .foregroundStyle(.primary)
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
            } label: {
                HStack(spacing: 10) {
                    Label("AI 余额", systemImage: "creditcard")
                        .foregroundStyle(.primary)
                    Spacer(minLength: 8)
                    Text("已隐藏 · 点开查看")
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(Ink.tertiary)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .settingsRow()
            .accessibilityLabel("AI 余额，已隐藏，点开查看")
        }
    }

    // MARK: 服务商

    private var providerRow: some View {
        HStack(spacing: 10) {
            Label("服务商", systemImage: "sparkles")
                .foregroundStyle(.primary)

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
                        .foregroundStyle(Ink.secondary)
                        .multilineTextAlignment(.trailing)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Ink.tertiary)
                }
            }
            .accessibilityLabel("服务商，当前 \(provider.title)")
            .accessibilityHint("可切换 DeepSeek、OpenAI 或自定义兼容接口")
        }
        .frame(minHeight: 44)
    }

    /// 换服务商时把地址和模型名一起换成它的默认值——但只在用户没自己改过的情况下，
    /// 手填的地址不会被「切一下就抹掉」。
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
        Haptics.tap()
    }

    // MARK: 接口地址

    private var baseURLRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text("接口地址")
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if provider != .custom, baseURL != provider.defaultBase {
                    Button("用默认") { baseURL = provider.defaultBase }
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                        .accessibilityLabel("接口地址恢复成 \(provider.title) 的默认值")
                }
            }

            TextField(provider.defaultBase.isEmpty ? "https://…" : provider.defaultBase, text: $baseURL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .font(.system(.subheadline, design: .monospaced))
                .foregroundStyle(.primary)
                .frame(minHeight: 44)
                .accessibilityLabel("接口地址")
        }
    }

    // MARK: API Key

    private var keyRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Label("API Key", systemImage: "key")
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if let savedKey, !editingKey {
                    Text("后 4 位 \(AIKeychain.last4(savedKey))")
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundStyle(Ink.secondary)

                    Button("更换") {
                        editingKey = true
                        draftKey = ""
                        keyMessage = nil
                    }
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                }
            }
            .frame(minHeight: 44)

            if editingKey || savedKey == nil {
                HStack(spacing: 10) {
                    SecureField("粘贴 Key，存进本机钥匙串", text: $draftKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.subheadline, design: .monospaced))
                        .frame(minHeight: 44)
                        .accessibilityLabel("API Key")

                    Button("保存") { commitKey() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .disabled(draftKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if savedKey != nil {
                        Button("取消") {
                            editingKey = false
                            draftKey = ""
                            keyMessage = nil
                        }
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                    }
                }
            } else {
                Button("清除 Key") {
                    clearKey()
                }
                .font(.footnote)
                // 中性墨色：红只留给真正的错误，这里只是「不想用了」
                .foregroundStyle(Ink.secondary)
                .frame(minHeight: 32)
            }

            if let keyMessage {
                Text(keyMessage)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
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

        // 填完 Key 就自动拉模型列表：拉到了，模型名就能直接点选
        Task { await loadModels(quiet: false, key: trimmed) }
        // 顺手查一次余额（Key 换了，余额也就换了）
        Task { await AIWallet.shared.refresh(force: true) }
    }

    /// 拉模型列表。quiet = 后台拉，失败不吭声（进设置页时用）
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
            modelNote = "拉到 \(result.models.count) 个模型名，点「\(model)」换。"
            // 当前填的名字不在列表里、又不是手输的：自动换到第一个
            let name = model.trimmingCharacters(in: .whitespacesAndNewlines)
            if !result.models.contains(name) {
                let preferred = result.models.first { $0.contains("flash") }
                    ?? result.models.first { $0.contains("chat") }
                    ?? result.models[0]
                model = preferred
                modelNote = "原来的「\(name.isEmpty ? "空" : name)」不在列表里，已换成 \(preferred)。"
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
        keyMessage = "已清除。"
        probe = .idle
        Haptics.warning()
        Task { await AIWallet.shared.refresh(force: true) }
    }

    // MARK: 模型名

    private var modelRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text("模型名")
                    .foregroundStyle(.primary)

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
                    .foregroundStyle(Ink.secondary)
                    .accessibilityLabel("重新拉一次模型列表")
                }

                if provider != .custom, model != provider.defaultModel, !provider.defaultModel.isEmpty {
                    Button("用默认") { model = provider.defaultModel }
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                        .accessibilityLabel("模型名恢复成 \(provider.defaultModel)")
                }
            }

            if modelsEmptyOrManual {
                TextField(provider.defaultModel.isEmpty ? "例如 deepseek-flash" : provider.defaultModel, text: $model)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(.primary)
                    .frame(minHeight: 44)
                    .accessibilityLabel("模型名")

                if !models.isEmpty {
                    Button("从列表里点选") { manualModel = false }
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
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
                            .foregroundStyle(.primary)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Ink.tertiary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("模型名，当前 \(model.isEmpty ? "未选" : model)")
                .accessibilityHint("点开列出拉回来的模型名")
            }

            if let modelNote {
                Text(modelNote)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 测试连接

    private var testRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                Task { await runTest() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "bolt.horizontal.circle")
                        .font(.system(size: 17))
                        .foregroundStyle(Brand.color)
                        .accessibilityHidden(true)

                    Text(probe == .running ? "正在连接…" : "测试连接")
                        .font(.body)
                        .foregroundStyle(.primary)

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
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ok ? Brand.color : Warning.color)
                        .accessibilityHidden(true)

                    Text(text)
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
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
