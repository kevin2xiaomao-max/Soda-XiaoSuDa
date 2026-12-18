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
    private(set) var note = ""
    private(set) var live = false
    private(set) var busy = false
    private var epoch = 0
    @ObservationIgnored private var work: Task<Void, Never>?
    private func erase() {
        guard let url = SodaSurfaceStore.location else { return }
        do {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        } catch { note = "共享数据暂未清除，请解锁后重新打开应用。" }
        WidgetCenter.shared.reloadTimelines(ofKind: "SodaToday")
    }
    func reset() {
        epoch += 1
        work?.cancel()
        erase()
        UserDefaults.standard.removeObject(forKey: batchKey)
        live = false
        let current = Activity<SodaDeliveryActivity>.activities
        Task { for a in current { await a.end(nil, dismissalPolicy: .immediate) } }
    }
    func clear() async {
        reset()
        for a in Activity<SodaDeliveryActivity>.activities { await a.end(nil, dismissalPolicy: .immediate) }
    }
    func refresh(_ container: ModelContainer) {
        guard Self.installed else { return }
        if Privacy.isHidden { reset(); return }
        if !enabled, let url = SodaSurfaceStore.location, FileManager.default.fileExists(atPath: url.path) { erase() }
        work?.cancel()
        let generation = epoch
        work = Task { @MainActor in
            do {
                try await Task.sleep(for: .milliseconds(240))
                guard self.epoch == generation, !Privacy.isHidden else { return }
                let db = ModelContext(container)
                db.autosaveEnabled = false
                let active = Activity<SodaDeliveryActivity>.activities
                if active.isEmpty {
                    self.live = false
                    UserDefaults.standard.removeObject(forKey: self.batchKey)
                }
                guard self.enabled || !active.isEmpty else { return }
                if self.enabled, let url = SodaSurfaceStore.location {
                    let now = Date.now
                    guard let day = Calendar.current.dateInterval(of: .day, for: now) else { self.erase(); return }
                    let tasks = try db.fetch(FetchDescriptor<TodoItem>(predicate: #Predicate<TodoItem> { $0.isDone == false }))
                    var today = 0, overdue = 0
                    for t in tasks {
                        guard let due = t.dueDate else { continue }
                        if due < day.start { overdue += 1 } else if due < day.end { today += 1 }
                    }
                    let outstanding = try db.fetchCount(FetchDescriptor<Delivery>(
                        predicate: #Predicate<Delivery> { $0.deliveredAt == nil }
                    ))
                    let value = SodaCounts(schema: 1, capturedAt: now, expiresAt: min(day.end, now.addingTimeInterval(3600)),
                        todayTasks: today, overdueTasks: overdue, pendingDeliveries: outstanding)
                    try JSONEncoder().encode(value).write(to: url, options: [.atomic, .completeFileProtection])
                    WidgetCenter.shared.reloadTimelines(ofKind: "SodaToday")
                    self.note = "已更新匿名计数"
                }
                guard !active.isEmpty else { return }
                guard let data = UserDefaults.standard.data(forKey: self.batchKey),
                      let batch = try? JSONDecoder().decode(Batch.self, from: data),
                      let activity = active.first(where: { $0.id == batch.id }) else { await self.stop(); return }
                let ids = Set(batch.orders)
                let group = try db.fetch(FetchDescriptor<Delivery>()).filter { ids.contains($0.persistentModelID) }
                guard group.count == ids.count else { await self.stop(); return }
                let left = group.filter { !$0.isDone }.count
                guard left > 0 else { await self.stop(); return }
                self.live = true
                let state = SodaDeliveryActivity.ContentState(pending: left, completed: group.count - left)
                await activity.update(ActivityContent(state: state, staleDate: Date.now.addingTimeInterval(1800)))
            } catch is CancellationError { return }
              catch {
                self.erase()
                self.note = "暂时无法同步，请打开应用核对。"
                await self.stop()
            }
        }
    }
    func start(_ ids: [PersistentIdentifier], container: ModelContainer) {
        guard !busy, !Privacy.isHidden, Self.installed, UIApplication.shared.applicationState == .active,
              ActivityAuthorizationInfo().areActivitiesEnabled, !ids.isEmpty,
              Activity<SodaDeliveryActivity>.activities.isEmpty else { note = "请检查实时活动权限和当前批次。"; return }
        do {
            let db = ModelContext(container)
            db.autosaveEnabled = false
            let chosen = Set(ids)
            let valid = try db.fetch(FetchDescriptor<Delivery>()).filter { !$0.isDone && chosen.contains($0.persistentModelID) }
            guard valid.count == chosen.count else { note = "配送已变更，请重新选择。"; return }
            let state = SodaDeliveryActivity.ContentState(pending: valid.count, completed: 0)
            let activity = try Activity<SodaDeliveryActivity>.request(attributes: SodaDeliveryActivity(beganAt: .now),
                content: ActivityContent(state: state, staleDate: Date.now.addingTimeInterval(1800)), pushType: nil)
            do {
                let batch = Batch(id: activity.id, orders: Array(chosen))
                UserDefaults.standard.set(try JSONEncoder().encode(batch), forKey: batchKey)
                live = true
                note = "已开始配送活动"
            } catch {
                Task { await activity.end(nil, dismissalPolicy: .immediate) }
                note = "无法保存批次，已停止活动。"
            }
        } catch { note = "无法启动活动，请检查权限并重试。" }
    }
    func stop() async {
        busy = true
        defer { busy = false }
        UserDefaults.standard.removeObject(forKey: batchKey)
        live = false
        for a in Activity<SodaDeliveryActivity>.activities { await a.end(nil, dismissalPolicy: .immediate) }
    }
}

struct SurfaceBridge: ViewModifier {
    @Environment(\.modelContext) private var db
    @Environment(\.scenePhase) private var phase
    @AppStorage("soda.widget.anonymous.v1") private var enabled = false
    private func refresh() { SurfaceHub.shared.refresh(db.container) }
    func body(content: Content) -> some View {
        content.onAppear { refresh() }
            .onChange(of: phase) { _, next in if next == .active { refresh() } }
            .onChange(of: enabled) { _, _ in refresh() }
            .onChange(of: Privacy.isHidden) { _, hide in
                if hide { VoiceReader.shared.stop(); SurfaceHub.shared.reset() } else { refresh() }
            }
            .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave).receive(on: RunLoop.main)) { note in
                if let source = note.object as? ModelContext, source === db { refresh() }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refresh() }
    }
}

struct SurfacePreferences: View {
    @AppStorage("soda.widget.anonymous.v1") private var enabled = false
    var body: some View {
        if SurfaceHub.installed {
            Section {
                if SodaSurfaceStore.location != nil {
                    Toggle("桌面显示匿名计数", isOn: $enabled).disabled(Privacy.isHidden).settingsRow()
                    SettingsHint("仅显示待办、逾期和待送数量，旁人也可能看到。隐藏金额时停止同步。")
                } else { SettingsHint("当前签名未提供共享容器，仅支持快捷入口。") }
                SettingsHint("在配送列表开始实时活动。结束活动不会更改配送状态。")
                if !SurfaceHub.shared.note.isEmpty { Text(SurfaceHub.shared.note).font(.footnote) }
            } header: { SettingsSectionTitle("桌面与锁屏") }
        }
    }
}

struct DeliveryActivityControl: View {
    @Environment(\.modelContext) private var db
    let rows: [Delivery]
    @State private var show = false
    @State private var hub = SurfaceHub.shared
    var body: some View {
        if SurfaceHub.installed && !Privacy.isHidden {
            if hub.live {
                Button("结束配送活动") { Task { await hub.stop() } }.disabled(hub.busy).settingsRow()
            } else if !rows.isEmpty {
                Button("开始配送活动") { show = true }.disabled(hub.busy).settingsRow()
                    .confirmationDialog("锁屏将显示当前筛选的 \(rows.count) 单配送进度，不显示姓名与地址。", isPresented: $show, titleVisibility: .visible) {
                        Button("开始本批配送") { hub.start(rows.map(\.persistentModelID), container: db.container) }
                        Button("取消", role: .cancel) {}
                    }
            }
            if !hub.note.isEmpty { Text(hub.note).font(.footnote).foregroundStyle(.secondary) }
        }
    }
}
