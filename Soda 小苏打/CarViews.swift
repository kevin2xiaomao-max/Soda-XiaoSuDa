import SwiftUI

// MARK: - 工作台上那一格

/// 小工具合集最上面那一整行：车况。
/// 只在页面上读，不轮询；读不到就把原因写清（没填令牌 / 过期 / 车在睡），不摆假数字。
struct CarTile: View {
    @State private var car = CarStore.shared

    private var snapshot: CarSnapshot? { car.snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            HStack(spacing: 0) {
                metric("电量", snapshot?.batteryText ?? "—", warns: snapshot?.isLow ?? false)
                metric("续航", snapshot?.rangeText ?? "—", warns: false)
                metric("锁", snapshot?.lockText ?? "—", warns: snapshot?.locked == false)
                metric("充电", snapshot.map(shortCharge) ?? "—", warns: false)
            }

            HStack(spacing: 6) {
                Image(systemName: "circle.dotted")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Ink.tertiary)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                Text("胎压 \(snapshot?.tpmsText ?? "—")")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)

            if let line = noticeLine {
                Text(line)
                    .font(.caption)
                    .foregroundStyle(car.needsAuth || car.failure != nil ? Warning.ink : Ink.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light, radius: Radius.card)
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("点开看车况详情")
    }

    // MARK: 抬头

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "car.fill")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Brand.color)
                .frame(width: 38, height: 38)
                .background(Brand.color.opacity(0.14), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("车况")
                        .font(.headline)
                        .foregroundStyle(.primary)

                    if snapshot?.isLow == true {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Warning.color)
                            .environment(\.locale, Locale(identifier: "en_US"))
                            .accessibilityHidden(true)
                    }
                }

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if car.loading {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Ink.tertiary)
                    .accessibilityHidden(true)
            }
        }
    }

    private var subtitle: String {
        if let snapshot { return "\(snapshot.name) · \(snapshot.updatedText)" }
        if car.needsAuth { return "令牌过期或还没填，点开填一下" }
        if car.loading { return "正在读车况…" }
        return "只读：电量、续航、锁、胎压、充电"
    }

    /// 底下那一行提醒：只在真有问题时说
    private var noticeLine: String? {
        if let failure = car.failure { return failure.message }
        guard let snapshot else { return nil }
        if snapshot.isLow {
            return "电量只剩 \(snapshot.battery)%（低于 \(CarSnapshot.lowBattery)% 会转橙），该充了。"
        }
        if snapshot.locked == false {
            return "车现在没锁。"
        }
        return nil
    }

    private func shortCharge(_ snapshot: CarSnapshot) -> String {
        if snapshot.isCharging { return "充电中" }
        switch snapshot.chargingState {
        case "Complete": return "已充满"
        case "Disconnected", "": return "没插枪"
        case "Stopped": return "已停充"
        case "NoPower": return "没接电"
        default: return "未充电"
        }
    }

    // MARK: 四格读数

    private func metric(_ title: String, _ value: String, warns: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Ink.tertiary)

            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(warns ? Warning.ink : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(value)")
    }

    private var accessibilityText: String {
        guard let snapshot else { return "车况，\(subtitle)" }
        var parts = ["车况", snapshot.name, "电量 \(snapshot.batteryText)"]
        if snapshot.isLow { parts.append("电量偏低") }
        parts.append("续航 \(snapshot.rangeText)")
        parts.append("锁 \(snapshot.lockText)")
        parts.append("充电 \(snapshot.chargingText)")
        parts.append("胎压 \(snapshot.tpmsText)")
        return parts.joined(separator: "，")
    }
}

// MARK: - 详情页

struct CarPage: View {
    let onBack: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var car = CarStore.shared
    /// 区域 / 令牌的配置：设置里的「车辆」入口摘了，配置收进这一页里的「车辆设置」
    @State private var showingSettings = false

    var body: some View {
        ToolPage(title: "车况", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    if let snapshot = car.snapshot {
                        batteryCard(snapshot)
                        statusPanel(snapshot)
                        tpmsPanel(snapshot)
                        detailPanel(snapshot)
                    } else {
                        emptyCard
                    }

                    if let failure = car.failure {
                        failureCard(failure)
                    }

                    settingsPanel

                    Text("只读：这里只发两条 GET（车列表、车况），不发解锁、空调这类控制命令，也不在后台取位置。令牌只进本机钥匙串，不进备份、不进日志；过期了只会明说重新授权，不会自己偷偷重试。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .refreshable { await car.refresh() }
        }
        .task { await car.refreshIfNeeded() }
        .sheet(isPresented: $showingSettings) {
            CarSettingsSheet()
        }
    }

    /// 这一页自带的「车辆设置」入口：区域 + Fleet API 令牌（钥匙串）+ 现在读一次。
    /// 全 App 只有这一份车况页面，配置也归到同一页里。
    private var settingsPanel: some View {
        BentoPanel(title: "车辆设置", footnote: "令牌只进这台设备的钥匙串：不进备份 JSON、不进日志，界面上只显示后 4 位。") {
            CardLine(showsDivider: false) {
                Button {
                    Haptics.tap()
                    showingSettings = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 15))
                            .foregroundStyle(Brand.color)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("接口区域与 Fleet API 令牌")
                                .font(.subheadline)
                                .foregroundStyle(.primary)

                            Text(CarConfig.region.title + " · " + (car.isConfigured ? "已填令牌" : "还没填令牌"))
                                .font(.caption)
                                .foregroundStyle(Ink.secondary)
                        }

                        Spacer(minLength: 8)

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Ink.tertiary)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("车辆设置，接口区域与 Fleet API 令牌")
            }
        }
    }

    // MARK: 没读到时

    private var emptyCard: some View {
        BentoPanel {
            CardLine(showsDivider: false) {
                VStack(alignment: .leading, spacing: 12) {
                    EmptyStateView(
                        icon: "car.fill",
                        title: car.loading ? "正在读车况…" : "还没读到车",
                        message: car.isConfigured
                            ? "点下面这颗按钮真读一次。车睡着时会读不到，先在 Tesla App 里唤醒一下。"
                            : "点下面「车辆设置」选区域、贴一枚 Tesla Fleet API 令牌，回来再读。"
                    )

                    Button {
                        Haptics.tap()
                        Task { await car.refresh() }
                    } label: {
                        Label(car.loading ? "正在读…" : "读一次车况", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.solidCapsule)
                    .disabled(car.loading || !car.isConfigured)
                    .accessibilityLabel("读一次车况")
                }
            }
        }
    }

    // MARK: 电量

    private func batteryCard(_ snapshot: CarSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(snapshot.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text(snapshot.updatedText)
                        .font(.caption)
                        .foregroundStyle(Ink.tertiary)
                }

                Spacer(minLength: 8)

                if snapshot.isLow {
                    StatusPill(text: "电量偏低", tone: .warning, icon: "exclamationmark.triangle.fill", small: true)
                } else if snapshot.isCharging {
                    StatusPill(text: "充电中", tone: .success, icon: "bolt.fill", small: true)
                } else {
                    StatusPill(text: "电量正常", tone: .neutral, small: true)
                }

                Button {
                    Haptics.tap()
                    Task { await car.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Ink.secondary)
                        .frame(width: 36, height: 36)
                        .background(Color.primary.opacity(0.07), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.pressScale)
                .disabled(car.loading)
                .accessibilityLabel("重新读一次车况")
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(snapshot.batteryText)
                    .font(.system(size: 46, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(snapshot.isLow ? Warning.ink : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                VStack(alignment: .leading, spacing: 3) {
                    Text("续航 \(snapshot.rangeText)")
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.primary)

                    Text("充电 \(snapshot.chargingText)")
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.10))
                    Capsule()
                        .fill(snapshot.isLow ? Warning.color : Brand.color)
                        .frame(width: max(geo.size.width * CGFloat(min(max(snapshot.battery, 0), 100)) / 100, 6))
                }
            }
            .frame(height: 10)
            .accessibilityHidden(true)

            if snapshot.isLow {
                Label("低于 \(CarSnapshot.lowBattery)%：今晚记得插上充电枪。", systemImage: "bolt.slash")
                    .font(.caption)
                    .foregroundStyle(Warning.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
        .accessibilityElement(children: .contain)
    }

    // MARK: 状态

    private func statusPanel(_ snapshot: CarSnapshot) -> some View {
        BentoPanel(title: "状态", note: "只读") {
            CardLine {
                row("锁", snapshot.lockText, icon: snapshot.locked == false ? "lock.open" : "lock")
            }
            CardLine {
                row("续航", snapshot.rangeText, icon: "gauge.with.dots.needle.67percent")
            }
            CardLine {
                row("充电", snapshot.chargingText, icon: "bolt.car")
            }
            CardLine(showsDivider: false) {
                row("胎压", snapshot.tpmsText, icon: "circle.dotted")
            }
        }
    }

    private func row(_ title: String, _ value: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Ink.secondary)
                .frame(width: 20)
                .accessibilityHidden(true)

            Text(title)
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)

            Spacer(minLength: 8)

            Text(value)
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(value)")
    }

    // MARK: 四轮

    private func tpmsPanel(_ snapshot: CarSnapshot) -> some View {
        BentoPanel(
            title: "胎压",
            note: snapshot.tpms.allSatisfy { $0 != nil } ? "四个轮子" : "有的没读到"
        ) {
            CardLine(showsDivider: false) {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: Radius.gap),
                        GridItem(.flexible(), spacing: Radius.gap)
                    ],
                    spacing: 10
                ) {
                    ForEach(Array(snapshot.tpmsCells.enumerated()), id: \.offset) { _, cell in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(cell.0)
                                .font(.caption2)
                                .foregroundStyle(Ink.tertiary)
                            Text(cell.1)
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(cell.0) \(cell.1)")
                    }
                }
            }
        }
    }

    // MARK: 明细

    private func detailPanel(_ snapshot: CarSnapshot) -> some View {
        BentoPanel(title: "这辆车") {
            CardLine {
                row("车架号", String(snapshot.vin.suffix(6)), icon: "number")
            }
            if let odometer = snapshot.odometerText {
                CardLine { row("里程", odometer, icon: "point.topleft.down.to.point.bottomright.curvepath") }
            }
            if let version = snapshot.carVersion, !version.isEmpty {
                CardLine { row("车机版本", version, icon: "cpu") }
            }
            CardLine(showsDivider: false) {
                row("接口区域", CarConfig.region.title, icon: "globe.asia.australia")
            }
        }
    }

    // MARK: 失败

    private func failureCard(_ failure: CarFailure) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: failure.unauthorized ? "key.slash" : "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Warning.color)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(failure.unauthorized ? "要重新授权" : "这次没读到")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text(failure.message)
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)

            if failure.unauthorized {
                Button {
                    Haptics.tap()
                    if let url = URL(string: "https://developer.tesla.com") { openURL(url) }
                } label: {
                    HStack(spacing: 6) {
                        Text("去 Tesla 开发者页拿新令牌")
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.outlineCapsule(compact: true))
                .accessibilityLabel("在 developer.tesla.com 重新授权")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Warning.color.opacity(0.10), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

// MARK: - 车辆设置（车况页里那一层）

/// 区域 + 令牌（钥匙串）+ 现在读一次。
/// 设置首页的「车辆」入口已摘除，配置统一从车况页的「车辆设置」进来；数据和存储键一个都没动。
struct CarSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List { CarSettingsSection() }
                .settingsListChrome()
                .navigationTitle("车辆设置")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { dismiss() }
                    }
                }
        }
    }
}

/// 车况 → 车辆设置：区域 + 令牌（钥匙串）+ 现在读一次。
/// 令牌过期不静默：这里和格子、详情页都明说「重新授权」。
struct CarSettingsSection: View {
    @AppStorage(CarConfig.regionKey) private var regionRaw = CarRegion.china.rawValue

    @State private var savedToken: String?
    @State private var draftToken = ""
    @State private var editing = false
    @State private var message: String?
    @State private var car = CarStore.shared

    private var region: CarRegion {
        CarRegion(rawValue: regionRaw) ?? .china
    }

    var body: some View {
        Section {
            regionRow
                .settingsRow()

            tokenRow
                .settingsRow()

            statusRow
                .settingsRow()

            Button {
                Haptics.tap()
                Task { await car.refresh() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15))
                        .foregroundStyle(Brand.color)
                        .accessibilityHidden(true)

                    Text(car.loading ? "正在读车况…" : "现在读一次车况")
                        .foregroundStyle(.primary)

                    Spacer(minLength: 8)

                    if car.loading {
                        ProgressView().controlSize(.small)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .settingsRow()
            .disabled(car.loading || savedToken == nil)
            .accessibilityLabel("现在读一次车况")

            SettingsHint("只读。这个 App 不发送解锁、空调、鸣笛这类控制命令，也不在后台追踪车的位置；打开工作台、车况页或这一页才各读一次（一分钟内不重复问）。")

            SettingsHint("令牌只进这台设备的钥匙串：不进源码、不进备份 JSON、不进日志，界面上只显示后 4 位。Fleet API 的令牌会过期（通常几小时），过期后这里会写明「重新授权」，不会自己重试。电量低于 \(CarSnapshot.lowBattery)% 时，格子和详情页转橙，晨报播报也会带一句车况。")
        } header: {
            Text("车辆")
        }
        .task {
            if savedToken == nil {
                savedToken = CarKeychain.read()
                editing = savedToken == nil
            }
        }
    }

    // MARK: 区域

    private var regionRow: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                Label("接口区域", systemImage: "globe.asia.australia")
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                Menu {
                    ForEach(CarRegion.allCases) { option in
                        Button {
                            regionRaw = option.rawValue
                            Haptics.tap()
                            // 换区等于换一套令牌：旧的读数不再代表这辆车
                            Task { await car.refresh() }
                        } label: {
                            if option == region {
                                Label(option.title, systemImage: "checkmark")
                            } else {
                                Text(option.title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(region.title)
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Ink.tertiary)
                    }
                }
                .accessibilityLabel("接口区域，当前 \(region.title)")
            }
            .frame(minHeight: 44)

            Text(region.note + " · " + region.host)
                .font(.caption)
                .foregroundStyle(Ink.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 令牌

    private var tokenRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Label("Fleet API 令牌", systemImage: "key")
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if let savedToken, !editing {
                    Text("后 4 位 \(CarKeychain.last4(savedToken))")
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundStyle(Ink.secondary)

                    Button("更换") {
                        editing = true
                        draftToken = ""
                        message = nil
                    }
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                }
            }
            .frame(minHeight: 44)

            if editing || savedToken == nil {
                HStack(spacing: 10) {
                    SecureField("粘贴令牌，存进本机钥匙串", text: $draftToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.subheadline, design: .monospaced))
                        .frame(minHeight: 44)
                        .accessibilityLabel("Fleet API 令牌")

                    Button("保存") { commit() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .disabled(draftToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if savedToken != nil {
                        Button("取消") {
                            editing = false
                            draftToken = ""
                            message = nil
                        }
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                    }
                }
            } else {
                Button("清除令牌") {
                    CarKeychain.delete()
                    savedToken = nil
                    draftToken = ""
                    editing = true
                    message = "已清除。"
                    Haptics.warning()
                }
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .frame(minHeight: 32)
            }

            if let message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 现在的车况

    private var statusRow: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                Text("现在")
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if car.loading {
                    ProgressView().controlSize(.mini)
                }

                Text(car.snapshot?.oneLine ?? "还没读到")
                    .font(.subheadline)
                    .foregroundStyle(car.snapshot?.isLow == true ? Warning.ink : Ink.secondary)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
            }
            .frame(minHeight: 44)

            if let failure = car.failure {
                Text(failure.message)
                    .font(.footnote)
                    .foregroundStyle(Warning.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func commit() {
        let trimmed = draftToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        guard CarKeychain.save(trimmed) else {
            message = "没写进钥匙串，再试一次。"
            Haptics.error()
            return
        }

        savedToken = trimmed
        draftToken = ""
        editing = false
        message = "已存进本机钥匙串，备份里不会有它。"
        Haptics.success()
        Task { await car.refresh() }
    }
}

private extension CarSnapshot {
    /// 设置页行尾那一句：电量 + 续航 + 锁
    var oneLine: String {
        "\(batteryText) · \(rangeText) · \(lockText)"
    }
}
