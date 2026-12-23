import SwiftUI
import SwiftData
import WidgetKit
import ActivityKit
import UIKit

@MainActor @Observable final class SurfaceInbox {
    static let shared = SurfaceInbox()
    var pending: SodaRoute?
    private var last: (SodaRoute, Date)?
    func receive(_ url: URL) {
        guard let route = SodaRoute(url: url) else { return }
        if let last, last.0 == route, Date.now.timeIntervalSince(last.1) < 1 { return }
        last = (route, .now)
        pending = route
    }
}

@MainActor @Observable final class SurfaceHub {
    static let shared = SurfaceHub()
    static let option = "soda.widget.anonymous.v1"
    private let batchKey = "soda.delivery.local.batch.v1"
    private struct Batch: Codable {
        let id: String
        let orders: [PersistentIdentifier]
    }
    private var enabled: Bool { UserDefaults.standard.bool(forKey: Self.option) }
    static let installed: Bool = {
        guard let root = Bundle.main.builtInPlugInsURL,
              let files = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return false }
        return files.contains { file in
            guard file.pathExtension == "appex",
                  let info = Bundle(url: file)?.object(forInfoDictionaryKey: "NSExtension") as? [String: Any]
            else { return false }
            return info["NSExtensionPointIdentifier"] as? String == "com.apple.widgetkit-extension"
        }
    }()
    private(set) var widgetNote = ""
    private(set) var activityNote = ""
    private(set) var progress: SodaDeliveryActivity.ContentState?
    private(set) var busy = false
    var live: Bool { progress != nil }
    private var epoch = 0
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var observer: Task<Void, Never>?
    private var watched: String?

    private func erase() {
        widgetNote = ""
        guard let url = SodaSurfaceStore.location else { return }
        do {
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        } catch { widgetNote = "共享数据暂未清除，请解锁后重新打开应用。" }
        WidgetCenter.shared.reloadTimelines(ofKind: "SodaToday")
    }

    private func forget() {
        observer?.cancel()
        observer = nil
        watched = nil
        progress = nil
        UserDefaults.standard.removeObject(forKey: batchKey)
    }

    private func follow(_ activity: Activity<SodaDeliveryActivity>) {
        guard watched != activity.id else { return }
        observer?.cancel()
        watched = activity.id
        observer = Task { @MainActor [weak self] in
            for await state in activity.activityStateUpdates {
                guard !Task.isCancelled, let self, self.watched == activity.id else { return }
                if state == .dismissed || state == .ended {
                    self.forget()
                    self.activityNote = "配送活动已结束，订单状态不变。"
                    return
                }
                if state == .stale { self.activityNote = "进度已过期，请刷新核对。" }
            }
        }
    }

    func reset() {
        epoch += 1
        work?.cancel()
        erase()
        forget()
        activityNote = ""
        let current = Activity<SodaDeliveryActivity>.activities
        Task { for activity in current { await activity.end(nil, dismissalPolicy: .immediate) } }
    }

    func clear() async {
        epoch += 1
        work?.cancel()
        erase()
        await stop()
    }

    func sharingChanged(_ container: ModelContainer, enabled: Bool) {
        if !enabled { reset(); return }
        refresh(container, immediate: true)
    }

    private func publish(_ db: ModelContext, to url: URL, force: Bool) throws {
        let now = Date.now
        guard let day = Calendar.current.dateInterval(of: .day, for: now) else { erase(); return }
        let tasks = try db.fetch(FetchDescriptor<TodoItem>(predicate: #Predicate<TodoItem> { $0.isDone == false }))
        var today = 0, overdue = 0
        for task in tasks {
            guard let due = task.dueDate else { continue }
            if due < day.start { overdue += 1 } else if due < day.end { today += 1 }
        }
        let pending = try db.fetchCount(FetchDescriptor<Delivery>(
            predicate: #Predicate<Delivery> { $0.deliveredAt == nil }
        ))
        if !force, let old = SodaSurfaceStore.read(now), old.todayTasks == today, old.overdueTasks == overdue,
           old.pendingDeliveries == pending, now.timeIntervalSince(old.capturedAt) < 300 {
            widgetNote = "匿名计数已同步"
            return
        }
        let snapshot = SodaCounts(schema: 1, capturedAt: now, expiresAt: min(day.end, now.addingTimeInterval(3600)),
            todayTasks: today, overdueTasks: overdue, pendingDeliveries: pending)
        try JSONEncoder().encode(snapshot).write(to: url, options: [.atomic, .completeFileProtection])
        WidgetCenter.shared.reloadTimelines(ofKind: "SodaToday")
        widgetNote = "已更新匿名计数，桌面显示时间由系统决定。"
    }

    func refresh(_ container: ModelContainer, immediate: Bool = false, forceSnapshot: Bool = false) {
        if Privacy.isHidden { reset(); return }
        guard Self.installed else { return }
        if !enabled, let url = SodaSurfaceStore.location, FileManager.default.fileExists(atPath: url.path) { erase() }
        epoch += 1
        work?.cancel()
        let generation = epoch
        work = Task { @MainActor in
            if !immediate {
                do { try await Task.sleep(for: .milliseconds(220)) } catch { return }
            }
            guard !Task.isCancelled, self.epoch == generation, !Privacy.isHidden else { return }
            let active = Activity<SodaDeliveryActivity>.activities
            if active.isEmpty && (self.live || UserDefaults.standard.object(forKey: self.batchKey) != nil) {
                self.forget()
                self.activityNote = "配送活动已结束。"
            }
            let destination = self.enabled ? SodaSurfaceStore.location : nil
            guard destination != nil || !active.isEmpty else { return }
            let db = ModelContext(container)
            db.autosaveEnabled = false
            // Locked files and missing group permissions must not cancel an independent live batch.
            if let destination {
                do { try self.publish(db, to: destination, force: forceSnapshot) }
                catch {
                    self.erase()
                    if self.widgetNote.isEmpty { self.widgetNote = "无法更新桌面计数，请解锁后重试。" }
                }
            }
            guard !active.isEmpty, !self.busy else { return }
            guard active.count == 1, let data = UserDefaults.standard.data(forKey: self.batchKey),
                  let batch = try? JSONDecoder().decode(Batch.self, from: data),
                  let current = active.first(where: { $0.id == batch.id }),
                  ActivityAuthorizationInfo().areActivitiesEnabled else {
                await self.stop(message: "原活动不可用，请重新开始配送。")
                return
            }
            do {
                let ids = Set(batch.orders)
                let group = try db.fetch(FetchDescriptor<Delivery>()).filter { ids.contains($0.persistentModelID) }
                guard group.count == ids.count else {
                    await self.stop(message: "原批次有订单被移除，活动已结束。")
                    return
                }
                let left = group.filter { !$0.isDone }.count
                guard left > 0 else {
                    await self.stop(message: "本批已全部送达，活动已结束。")
                    return
                }
                let state = SodaDeliveryActivity.ContentState(pending: left, completed: group.count - left)
                self.follow(current)
                self.progress = state
                self.activityNote = ""
                let old = current.content
                if old.state != state || (old.staleDate ?? .distantPast).timeIntervalSinceNow < 900 {
                    await current.update(ActivityContent(state: state, staleDate: Date.now.addingTimeInterval(1800)))
                }
            } catch {
                await self.stop(message: "无法核对配送记录，活动已结束。请解锁后重试。")
            }
        }
    }

    func start(_ ids: [PersistentIdentifier], container: ModelContainer) {
        guard !busy, !Privacy.isHidden, Self.installed, !ids.isEmpty else { return }
        guard Bundle.main.object(forInfoDictionaryKey: "NSSupportsLiveActivities") as? Bool == true else {
            activityNote = "当前包未启用实时活动，请核对完整包配置。"
            return
        }
        guard UIApplication.shared.applicationState == .active else { activityNote = "请回到前台再开始配送。"; return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            activityNote = "实时活动不可用，请在系统设置中检查 Soda 的实时活动权限。"
            return
        }
        guard Activity<SodaDeliveryActivity>.activities.isEmpty else {
            refresh(container, immediate: true)
            return
        }
        busy = true
        defer { busy = false }
        do {
            let db = ModelContext(container)
            db.autosaveEnabled = false
            let chosen = Set(ids)
            let valid = try db.fetch(FetchDescriptor<Delivery>(predicate: #Predicate<Delivery> { $0.deliveredAt == nil }))
                .filter { chosen.contains($0.persistentModelID) }
            guard valid.count == chosen.count else { activityNote = "配送已变更，请重新选择。"; return }
            let state = SodaDeliveryActivity.ContentState(pending: valid.count, completed: 0)
            let activity = try Activity<SodaDeliveryActivity>.request(attributes: SodaDeliveryActivity(beganAt: .now),
                content: ActivityContent(state: state, staleDate: Date.now.addingTimeInterval(1800)), pushType: nil)
            do {
                let batch = Batch(id: activity.id, orders: Array(chosen))
                UserDefaults.standard.set(try JSONEncoder().encode(batch), forKey: batchKey)
                follow(activity)
                progress = state
                activityNote = ""
            } catch {
                Task { await activity.end(nil, dismissalPolicy: .immediate) }
                activityNote = "无法保存批次，已停止活动。"
            }
        } catch { activityNote = "启动失败，请检查系统权限及扩展签名。" }
    }

    func stop(message: String = "已结束活动，订单状态不变。") async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let current = Activity<SodaDeliveryActivity>.activities
        forget()
        activityNote = message
        for activity in current { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}

struct SurfaceBridge: ViewModifier {
    @Environment(\.modelContext) private var db
    @Environment(\.scenePhase) private var phase
    @AppStorage("soda.widget.anonymous.v1") private var enabled = false
    private func refresh() { SurfaceHub.shared.refresh(db.container) }
    func body(content: Content) -> some View {
        content.onAppear { refresh() }
            .onChange(of: phase) { _, next in
                if next == .active || next == .background { SurfaceHub.shared.refresh(db.container, immediate: true) }
            }
            .onChange(of: enabled) { _, value in SurfaceHub.shared.sharingChanged(db.container, enabled: value) }
            .onChange(of: Privacy.isHidden) { _, hide in
                if hide { VoiceReader.shared.stop(); SurfaceHub.shared.reset() } else { refresh() }
            }
            .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave).receive(on: RunLoop.main)) { note in
                if let source = note.object as? ModelContext, source.container === db.container {
                    SurfaceHub.shared.refresh(db.container, immediate: phase != .active)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refresh() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in refresh() }
    }
}

struct SurfacePreferences: View {
    @Environment(\.modelContext) private var db
    @AppStorage("soda.widget.anonymous.v1") private var enabled = false
    var body: some View {
        Section {
            if SurfaceHub.installed {
                SettingsHint("桌面提供小、中、大三种尺寸。锁屏圆形打开记账，行内打开待办，矩形打开配送。")
                if SodaSurfaceStore.location != nil {
                    Toggle("桌面显示匿名计数", isOn: $enabled).disabled(Privacy.isHidden).settingsRow()
                    SettingsHint("只共享今日待办、逾期和待送数量，最多保留一小时。关闭共享或隐藏金额会清除快照并结束配送活动。")
                    if !SurfaceHub.shared.widgetNote.isEmpty { Text(SurfaceHub.shared.widgetNote).font(.footnote) }
                } else {
                    SettingsHint("当前没有可用的共享容器。桌面保留快捷入口，不展示账本数字。")
                }
                Button("请求刷新小组件") {
                    SurfaceHub.shared.refresh(db.container, immediate: true, forceSnapshot: true)
                    if !enabled || SodaSurfaceStore.location == nil {
                        WidgetCenter.shared.reloadTimelines(ofKind: "SodaToday")
                    }
                }.settingsRow()
                SettingsHint("在配送列表开始一批实时活动，结束活动不会修改订单。")
            } else {
                SettingsHint("当前安装包没有可用的小组件扩展。请核对完整包中的 SodaWidgets 和扩展签名。")
            }
        } header: { SettingsSectionTitle("桌面与锁屏") }
    }
}

struct DeliveryActivityControl: View {
    @Environment(\.modelContext) private var db
    let rows: [Delivery]
    @State private var selection: [PersistentIdentifier] = []
    @State private var show = false
    @State private var ending = false
    @State private var hub = SurfaceHub.shared
    var body: some View {
        if SurfaceHub.installed && !Privacy.isHidden {
            if let progress = hub.progress {
                VStack(alignment: .leading, spacing: 8) {
                    Label("配送进行中", systemImage: "bicycle").font(.headline)
                    ProgressView(value: Double(progress.completed), total: Double(progress.completed + progress.pending))
                    Text("本批已送 \(progress.completed) 单 · 待送 \(progress.pending) 单").font(.subheadline).monospacedDigit()
                    HStack {
                        Button("刷新进度") { hub.refresh(db.container, immediate: true) }
                        Spacer()
                        Button("结束活动") { ending = true }
                    }.buttonStyle(.borderless).frame(minHeight: 44).disabled(hub.busy)
                }
                .confirmationDialog("结束锁屏活动？订单状态保持不变。", isPresented: $ending, titleVisibility: .visible) {
                    Button("结束活动") { Task { await hub.stop() } }
                    Button("取消", role: .cancel) {}
                }
            } else if !rows.isEmpty {
                Button {
                    selection = rows.map(\.persistentModelID)
                    show = true
                } label: {
                    Label("开始配送活动 · \(rows.count) 单", systemImage: "bicycle")
                        .frame(minHeight: 44)
                }
                .disabled(hub.busy).settingsRow()
                .confirmationDialog("锁屏将显示所选 \(selection.count) 单的进度，不显示姓名、金额或地址。", isPresented: $show, titleVisibility: .visible) {
                    Button("开始本批配送") { hub.start(selection, container: db.container) }
                    Button("取消", role: .cancel) {}
                }
            }
            if !hub.activityNote.isEmpty { Text(hub.activityNote).font(.footnote).foregroundStyle(.secondary) }
        }
    }
}
