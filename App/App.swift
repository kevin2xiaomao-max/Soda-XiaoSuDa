import SwiftUI
import SwiftData
import UserNotifications

@main
struct ShopkeeperApp: App {
    /// 视觉效果三档（设置 → 视觉效果），默认完整
    @AppStorage(VisualQuality.key) private var qualityRaw = VisualQuality.full.rawValue
    /// T0 主题令牌：外观三选（默认跟随系统）+ 材质三档（默认毛玻璃）
    @State private var theme = ThemeSettingsStore.shared

    init() {
        // 性能基线（Batch 1）：带 `-perf` 启动参数时记 T0 并开 1Hz 采样窗口。
        // 不带 `-perf` 就是一句 guard 返回：不开定时器、不打日志、不动启动流程。
        Perf.start()

        // 账本**不在这里建**：SwiftData 开库要 300–500ms。放在 init 里，首帧之前
        // 窗口已经摆上来却什么也画不出来（启动黑屏帧），开库那一下还会把
        // 开屏动画的头几帧一起卡住。现在由 `LaunchGate` 在开屏画上去之后到后台建。
        //
        // init 里只留三件不碰账本的小事：通知代理、提示安静期起点、按启动参数跑自检。
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
        AlertPresenter.markLaunch()

        let arguments = ProcessInfo.processInfo.arguments
        #if DEBUG
        if arguments.contains("-voice-tests") { VoiceTestRunner.run() }
        if arguments.contains("-voice-lifecycle-tests") { VoiceLifecycleSelfCheck.run() }
        if arguments.contains("-r34-tests") { print(SodaChecks.run()) }
        if arguments.contains("-p4-tests") { DataSafetySelfCheck.run() }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            LaunchGate()
                .onOpenURL { SurfaceInbox.shared.receive($0) }
                .modifier(PrivacyCurtain())
                .modifier(PaperEffects())
                // 根节点统一用系统蓝强调色：按钮、开关、链接、选中态都由它上色
                .tint(Brand.color)
                // 玻璃卡、陀螺仪高光、卡内水位都读这一个档位；在设置里改完立刻生效
                .environment(\.visualQuality, VisualQuality(rawValue: qualityRaw) ?? .full)
                // T0 主题令牌：外观默认跟随系统（nil = 不覆盖），选浅色 / 深色时在根节点覆盖
                .preferredColorScheme(theme.appearance.colorScheme)
                // T0 材质三档：注入环境供新的 `.themeSurface` 读取（本批只预览样张引用）
                .environment(\.themeMaterial, theme.material)
                // T1：外观三选同步到窗口 trait，Sheet / 全屏弹窗 / 侧边栏一起生效
                .background { WindowAppearanceSync(appearance: theme.appearance) }
        }
    }
}

// MARK: - 账本的建法（唯一的）

/// 建库结果：容器 + 降级说明。**跨线程传它**（开库在后台线程做，不占主线程）。
struct StoreSnapshot: @unchecked Sendable {
    let container: ModelContainer?
    let note: String?
    let isTemporary: Bool
}

/// 仅打开持久化账本，失败时禁止挂载写入入口。
enum StoreBootstrap {
    /// 不要在主线程调：这一步要读盘、跑迁移，300–500ms
    nonisolated static func make() -> StoreSnapshot {
        let schema = Schema([
            Customer.self,
            LedgerEntry.self,
            TodoItem.self,
            Memo.self,
            RecurringRule.self,
            Delivery.self,
            ExpiryItem.self
        ])

        do {
            // **不要给配置起名字**：`ModelConfiguration("Soda", …)` 会让 SwiftData 去开一个
            // 全新的 `Soda.store`，而老的 `.modelContainer(for:)` 写的是 `default.store`——
            // 一升级就成了空账本，看起来和「数据全丢」一模一样。无名配置 = 继续用原来那个库。
            // 主库始终位于应用私有目录。即使为小组件签发了共享组，也只共享匿名快照。
            let disk = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, groupContainer: .none)
            let container = try ModelContainer(for: schema, configurations: disk)
            return StoreSnapshot(container: container, note: nil, isTemporary: false)
        } catch {
            return StoreSnapshot(container: nil, note: "账本未能打开，已暂停写入。请检查设备存储空间，解锁后重试。", isTemporary: false)
        }
    }
}

struct StoreUnavailableView: View {
    let message: String?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(Ink.secondary)
                .accessibilityHidden(true)

            Text("账本暂时打不开")
                .font(.headline)

            Text(message ?? "无法读取账本。请检查设备存储空间，解锁后重试。")
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pageBackground()
    }
}


struct SodaCheckPanel: View {
    @State private var result = ""
    var body: some View {
        Button {
            result = SodaChecks.run()
        } label: {
            Label("运行离线自检", systemImage: "checkmark.shield")
        }.settingsRow()
        if !result.isEmpty { Text(result).font(.footnote).settingsRow() }
    }
}

// 只创建未插入数据库的临时对象；不调用恢复、写入、通知或网络接口。
@MainActor
enum SodaChecks {
    static func run() -> String {
        var failures = [String]()
        var count = 0
        func check(_ name: String, _ valid: Bool) {
            count += 1
            if !valid { failures.append(name) }
        }
        for i in 0..<16 {
            let actual = FloatPolicy.active(i & 1 != 0, opaque: i & 2 != 0, saving: i & 4 != 0, adapt: i & 8 != 0)
            check("玻璃 \(i)", actual == [1, 5, 9].contains(i))
        }
        let order = HomeSection.order("tasks,unknown,tasks,brief")
        check("布局去重", order.count == HomeSection.allCases.count && Set(order).count == order.count)
        check("布局顺序", Array(order.prefix(2)) == [.tasks, .brief])
        check("默认布局", HomeSection.order("") == HomeSection.allCases)
        check("隐藏设置", HomeSection.decode("assistant,x,assistant") == [.assistant])
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        guard let day = cal.date(from: DateComponents(year: 2028, month: 2, day: 29)) else { return "无法建立测试日期" }
        let month = ReportPeriod.month.interval(anchor: day, first: day, last: day, calendar: cal)
        let week = ReportPeriod.week.interval(anchor: day, first: day, last: day, calendar: cal)
        check("闰月", cal.dateComponents([.day], from: month.lowerBound, to: month.upperBound).day == 29)
        check("周一开头", cal.component(.weekday, from: week.lowerBound) == 2)
        check("期间上界", !month.contains(month.upperBound))
        let custom = ReportPeriod.custom.interval(anchor: day, first: day, last: month.lowerBound, calendar: cal)
        check("反选日期", custom == month)
        let sample = [
            LedgerEntry(amount: 100, isExpense: false, category: "销售", date: day),
            LedgerEntry(amount: 20, isExpense: false, category: "销售", date: day, isSettled: false),
            LedgerEntry(amount: 35, isExpense: true, category: "进货", date: day, nature: "成本"),
            LedgerEntry(amount: 5, isExpense: true, category: "杂费", date: day, nature: "经营"),
            LedgerEntry(amount: 300, isExpense: false, category: "销售", date: month.upperBound),
            LedgerEntry(amount: 70, isExpense: false, category: "销售", date: month.lowerBound.addingTimeInterval(-1))
        ]
        let report = ShopReview(sample, month, month: true, since: nil, calendar: cal, weekly: false)
        check("实收", report.current.income == 100 && report.count == 4)
        check("待收", report.pending == 1 && report.pendingTotal == 20)
        check("核账", report.unchecked == 1)
        check("毛利", report.gross == 65)
        check("结余", report.current.net == 60 && report.current.expense == 40)
        check("上月", report.previous.income == 70)
        check("周条", TodayWeekIndex(entries: sample, todos: [], anchor: day, calendar: cal).totals[day] == 100)
        let bars = ReportBucket.build(sample, range: month, calendar: cal)
        check("趋势合计", bars.reduce(0.0) { $0 + $1.total } == report.current.income)
        let single = ReportPeriod.today.interval(anchor: day, first: day, last: day, calendar: cal)
        check("单日八段", ReportBucket.build(sample, range: single, calendar: cal).count == 8)
        let pre = ShopReview(sample, month, month: true, since: month.upperBound, calendar: cal, weekly: false)
        check("启用前毛利", pre.gross == nil)
        check("收款渠道", report.channels["微信"] == 100)
        let digest = BusinessDigest.build(entries: Array(sample.prefix(5)), now: day, calendar: cal)
        check("经营问答", digest.settledIncome == 100 && digest.outstanding == 20 && digest.week.last?.income == 100)
        func accepts(_ raw: String) -> Bool {
            do { _ = try BackupFile.snapshot(from: Data(raw.utf8)); return true }
            catch { return false }
        }
        let valid = #"{"version":7,"counts":{"entries":0,"todos":0,"memos":0,"customers":0,"deliveries":0,"expiries":0,"recurringRules":1,"assistantReminders":0,"countdowns":0},"entries":[],"todos":[],"memos":[],"customers":[],"deliveries":[],"expiries":[],"assistantReminders":[],"countdowns":[],"recurringRules":[{"title":"测试","amount":1,"dayOfMonth":1}]}"#
        check("合法备份", accepts(valid))
        for bad in ["0", "32", "1.5", "1e80", "true", "\"NaN\""] {
            let invalid = valid.replacingOccurrences(of: "\"dayOfMonth\":1", with: "\"dayOfMonth\":" + bad)
            check("周期日期 \(bad)", !accepts(invalid))
        }
        check("布尔金额", !accepts(valid.replacingOccurrences(of: "\"amount\":1", with: "\"amount\":true")))
        check("版本精度", !accepts(valid.replacingOccurrences(of: ":7,", with: ":6.8,")))
        check("空块", !accepts(#"{"version":7,"entries":null}"#))
        check("缺失数据块", !accepts(#"{"version":7,"customers":[{"name":"测试"}]}"#))
        check("旧版缺块可读", accepts(#"{"version":5,"customers":[{"name":"测试"}]}"#))
        check("计数冲突", !accepts(valid.replacingOccurrences(of: "\"entries\":0", with: "\"entries\":9")))
        check("拒绝写入路由", URL(string: "sodashop://entry?save=true").flatMap { SodaRoute(url: $0) } == nil)
        check("允许只读路由", SodaRoute.todos.url.flatMap { SodaRoute(url: $0) } == .todos)
        check("拒绝 HTTP", AIConnection.endpoint(base: "http://example.invalid", path: "models") == nil)
        check("拒绝 URL 凭证", AIConnection.endpoint(base: "https://token@example.invalid", path: "models") == nil)
        let expired = SodaCounts(schema: 1, capturedAt: day, expiresAt: day.addingTimeInterval(1), todayTasks: 0, overdueTasks: 0, pendingDeliveries: 0)
        check("过期快照", !expired.usable(at: day.addingTimeInterval(1), calendar: cal))
        check("当日快照", expired.usable(at: day, calendar: cal))
        return failures.isEmpty ? "离线自检通过 \(count) 项，仅使用模拟数据。" :
            "离线自检 \(count) 项，未通过：" + failures.joined(separator: "、")
    }
}
