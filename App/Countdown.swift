import SwiftUI
import UserNotifications

// MARK: - 一只倒数日

/// 倒数日 / 纪念日：自己的一小份数据，存在 UserDefaults 里（不动账本那套 SwiftData 模型）。
/// `repeatYearly` 打开就是纪念日：日子按「月 + 日」每年回来一次，今年过了就落到明年。
struct CountdownItem: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String
    var date: Date
    var repeatYearly: Bool = false
    var remind: Bool = true

    /// 下一次的那个日子（当天零点）
    var target: Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        guard repeatYearly else { return calendar.startOfDay(for: date) }

        let comps = calendar.dateComponents([.month, .day], from: date)
        // 今天也算：往后找的时候从「昨天」起步，今天就是今天
        let anchor = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        if let next = calendar.nextDate(
            after: anchor,
            matching: comps,
            matchingPolicy: .nextTimePreservingSmallerComponents
        ) {
            return calendar.startOfDay(for: next)
        }
        return calendar.startOfDay(for: date)
    }

    var daysLeft: Int {
        let calendar = Calendar.current
        return calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: .now),
            to: target
        ).day ?? 0
    }

    var daysText: String {
        if daysLeft == 0 { return "就是今天" }
        if daysLeft == 1 { return "还有 1 天" }
        if daysLeft > 0 { return "还有 \(daysLeft) 天" }
        return "已过 \(-daysLeft) 天"
    }

    /// 日子那一行：3月12日 · 周三（纪念日多一句「每年」）
    var dateText: String {
        let day = repeatYearly ? target : date
        let base = day.fullDayText
        return repeatYearly ? base + " · 每年" : base
    }
}

// MARK: - 存储

/// 倒数日列表：一份 JSON 存进 UserDefaults，改完立刻落盘。
/// 不碰账本的 SwiftData 模型（那些是记账数据，倒数日不是账）。
@Observable
final class CountdownStore {
    static let shared = CountdownStore()

    private static let key = "countdown.items"
    private let defaults = UserDefaults.standard

    var items: [CountdownItem] = [] {
        didSet { save() }
    }

    init() {
        load()
    }

    /// 离今天最近的那一个（已过的排在最后）
    var nearest: CountdownItem? {
        sorted.first
    }

    /// 按日子排：今天最近的在最前，已经过去的沉到最后
    var sorted: [CountdownItem] {
        items.sorted { a, b in
            let da = a.daysLeft
            let db = b.daysLeft
            if (da < 0) != (db < 0) { return da >= 0 }
            return da < db
        }
    }

    func add(_ item: CountdownItem) {
        items.append(item)
        CountdownAlerts.sync(items)
    }

    func update(_ item: CountdownItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index] = item
        CountdownAlerts.sync(items)
    }

    func remove(_ item: CountdownItem) {
        items.removeAll { $0.id == item.id }
        CountdownAlerts.sync(items)
    }

    /// 备份恢复整块替换：预编码确认 → 解除损坏保护 → 写列表（didSet 落盘）→ 读回核对 → 核对通知。
    /// CountdownAlerts.sync 先撤全部 countdown- 前缀再按新列表排，防重复/遗留。
    @discardableResult
    func replaceForRestore(_ newItems: [CountdownItem]) -> Bool {
        guard let data = try? JSONEncoder().encode(newItems) else { return false }
        loadFailed = false
        items = newItems
        guard defaults.data(forKey: Self.key) == data else { return false }
        CountdownAlerts.sync(items)
        return true
    }

    /// 存量数据读坏了：原值还留在 UserDefaults 里，**禁止保存覆盖**（P0 数据安全）
    private var loadFailed = false

    private func save() {
        guard !loadFailed else {
            AlertPresenter.present(
                title: "没能保存",
                message: "倒数日原数据已损坏，为保护原数据没有覆盖写入。刚才的改动只在本次打开期间有效。"
            )
            return
        }
        do {
            let data = try JSONEncoder().encode(items)
            defaults.set(data, forKey: Self.key)
        } catch {
            SaveHelper.report(what: "倒数日", error: error)
        }
    }

    private func load() {
        // 没存过 = 首次使用，空列表正常；存过但解不出来 = 损坏，必须可见且不许覆盖
        guard let data = defaults.data(forKey: Self.key) else { return }
        do {
            items = try JSONDecoder().decode([CountdownItem].self, from: data)
        } catch {
            loadFailed = true
            AlertPresenter.present(
                title: "倒数日读不出来",
                message: "倒数日数据损坏或读取失败：\(error.localizedDescription)\n原数据没有被覆盖；为保护原数据，倒数日的保存已暂停。"
            )
        }
    }
}

// MARK: - 到日子的通知

/// 到日子当天早上 9 点响一条本地通知；改了、删了就重排。
/// 只排「今天以后」的那些：沉到底下的已过纪念日不再吵人。
enum CountdownAlerts {
    static let prefix = "countdown-"
    static let hour = 9

    static func identifier(_ item: CountdownItem) -> String {
        "countdown-" + item.id.uuidString
    }

    static func sync(_ items: [CountdownItem]) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let stale = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
            if !stale.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: stale)
            }

            let calendar = Calendar.current
            let today = calendar.startOfDay(for: .now)
            let upcoming = items.filter { $0.remind && $0.target >= today }
            guard !upcoming.isEmpty else { return }

            Task {
                let status = await center.notificationSettings().authorizationStatus
                switch status {
                case .authorized, .provisional, .ephemeral:
                    for item in upcoming {
                        if let request = request(for: item, calendar: calendar) {
                            try? await center.add(request)
                        }
                    }
                case .denied, .notDetermined:
                    // 没允许就不排：挂上去不会响，还让人以为设好了
                    break
                @unknown default:
                    break
                }
            }
        }
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound])) ?? false
    }

    private static func request(for item: CountdownItem, calendar: Calendar) -> UNNotificationRequest? {
        var comps = calendar.dateComponents([.year, .month, .day], from: item.target)
        comps.hour = hour
        comps.minute = 0

        guard let fire = calendar.date(from: comps),
              fire > .now else { return nil }

        let content = UNMutableNotificationContent()
        content.title = Soda.name
        content.body = "打开查看倒数日提醒。"
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        return UNNotificationRequest(
            identifier: identifier(item),
            content: content,
            trigger: trigger
        )
    }
}

// MARK: - 工具页

struct CountdownTool: View {
    let onBack: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store = CountdownStore.shared
    @State private var editing: CountdownItem?
    @State private var adding = false
    @State private var denied = false

    var body: some View {
        ToolPage(title: "倒数日", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    if let nearest = store.nearest {
                        hero(nearest)
                    } else {
                        emptyCard
                    }

                    BentoPanel(
                        title: "全部倒数日",
                        note: store.items.isEmpty ? nil : "\(store.items.count) 个"
                    ) {
                        if store.items.isEmpty {
                            CardLine(showsDivider: false) {
                                Text("还没有倒数日。纪念日、房租到期、证件年检、答应客户的交货日，都能放进来。")
                                    .font(.subheadline)
                                    .foregroundStyle(Ink.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        } else {
                            let list = store.sorted
                            ForEach(Array(list.enumerated()), id: \.element.id) { index, item in
                                CardLine(showsDivider: index < list.count - 1) {
                                    row(item)
                                }
                            }
                        }
                    }

                    Button {
                        Haptics.tap()
                        adding = true
                    } label: {
                        Label("加一个日子", systemImage: "plus")
                    }
                    .buttonStyle(.solidCapsule)

                    Text("离今天最近的一个排在最前，已经过去的沉到下面。打开「每年重复」就是纪念日：日子按月和日每年回来一次，今年过了自动落到明年。开着提醒的日子，当天早上 9 点会响一条本地通知（提醒权限要在系统里允许）。这些日子只存在这台手机上，不进账本、不进备份。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(isPresented: $adding) {
            CountdownEditorView(item: nil) { item in
                store.add(item)
                if item.remind { askPermissionIfNeeded() }
            }
        }
        .sheet(item: $editing) { item in
            CountdownEditorView(item: item) { updated in
                store.update(updated)
                if updated.remind { askPermissionIfNeeded() }
            }
        }
        .alert("通知没打开", isPresented: $denied) {
            Button("去设置") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("算了", role: .cancel) {}
        } message: {
            Text("日子已经存好了，只是到那天不会响。要收到提醒，得先在系统设置里允许「\(Soda.name)」发通知。")
        }
    }

    // MARK: 大卡

    private func hero(_ item: CountdownItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: item.repeatYearly ? "heart" : "hourglass")
                    .font(.system(size: 15))
                    .foregroundStyle(Brand.color)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                Text(item.title)
                    .font(PaperType.headline)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(item.dateText)
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
                    .lineLimit(1)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(item.daysLeft == 0 ? "今天" : "\(abs(item.daysLeft))")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.primary)

                Text(item.daysLeft < 0 ? "天前" : (item.daysLeft == 0 ? "" : "天"))
                    .font(.title3)
                    .foregroundStyle(Ink.secondary)
            }

            Text(item.daysLeft < 0
                 ? "这个日子过去了 \(-item.daysLeft) 天。"
                 : (item.daysLeft == 0 ? "就是今天。" : "离「\(item.title)」\(item.daysText)。"))
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("最近的倒数日，\(item.title)，\(item.dateText)，\(item.daysText)")
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("一个日子都还没有")
                .font(PaperType.headline)
            Text("加一个：明年春节回家还有几天、房租哪天到期、答应客户的交货日。")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light)
    }

    // MARK: 一行

    private func row(_ item: CountdownItem) -> some View {
        HStack(spacing: 12) {
            Button {
                Haptics.tap()
                editing = item
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: item.repeatYearly ? "heart" : "hourglass")
                        .font(.system(size: 17))
                        .foregroundStyle(item.daysLeft >= 0 && item.daysLeft <= 7 ? Brand.color : Ink.tertiary)
                        .frame(width: 24)
                        .environment(\.locale, Locale(identifier: "en_US"))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text(item.dateText + (item.remind ? " · 提醒" : ""))
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    Text(item.daysText)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(item.daysLeft < 0 ? Ink.tertiary : Color.primary)
                        .lineLimit(1)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.title)，\(item.dateText)，\(item.daysText)")
            .accessibilityHint("点开修改")

            Button {
                Haptics.soft()
                store.remove(item)
            } label: {
                Image(systemName: "trash")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Ink.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("删除 \(item.title)")
        }
        .padding(.vertical, 2)
    }

    private func askPermissionIfNeeded() {
        Task { @MainActor in
            let granted = await CountdownAlerts.requestPermission()
            if !granted { denied = true }
        }
    }
}

// MARK: - 新建 / 修改

struct CountdownEditorView: View {
    @Environment(\.dismiss) private var dismiss

    let item: CountdownItem?
    let onSave: (CountdownItem) -> Void

    @State private var title = ""
    @State private var date = Date.now
    @State private var repeatYearly = false
    @State private var remind = true
    @FocusState private var titleFocused: Bool

    private var editing: Bool { item != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名字，比如「房租到期」", text: $title)
                        .focused($titleFocused)
                        .submitLabel(.done)

                    DatePicker("日子", selection: $date, displayedComponents: .date)
                } header: {
                    Text("哪一天")
                } footer: {
                    Text("例子：春节回家、结婚纪念、房租到期、证件年检、客户交货日。")
                        .formNote()
                }
                .paperRowFill()

                Section {
                    Toggle("每年重复", isOn: $repeatYearly)
                    Toggle("到日子提醒", isOn: $remind)
                } header: {
                    Text("重复与提醒")
                } footer: {
                    Text("每年重复就是纪念日：日子按月和日每年回来一次。提醒在当天早上 9 点，是本地通知，不联网。")
                        .formNote()
                }
                .paperRowFill()

                Section {
                    Text(previewText)
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    Text("到时候是这样")
                }
                .paperRowFill()
            }
            .paperBackground()
            .tint(.primary)
            .navigationTitle(editing ? "改这个日子" : "加一个日子")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("存下") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { titleFocused = false }
                }
            }
            .onAppear(perform: load)
        }
    }

    private var previewText: String {
        var draft = CountdownItem(
            title: title.isEmpty ? "这个名字" : title,
            date: date,
            repeatYearly: repeatYearly,
            remind: remind
        )
        if let item { draft.id = item.id }
        return "\(draft.title) · \(draft.dateText) · \(draft.daysText)"
    }

    private func load() {
        guard let item, title.isEmpty else { return }
        title = item.title
        date = item.date
        repeatYearly = item.repeatYearly
        remind = item.remind
    }

    private func save() {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        var result = item ?? CountdownItem(title: name, date: date)
        result.title = name
        result.date = date
        result.repeatYearly = repeatYearly
        result.remind = remind
        Haptics.success()
        onSave(result)
        dismiss()
    }
}
