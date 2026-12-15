import SwiftUI
import SwiftData
import UserNotifications

@main
struct ShopkeeperApp: App {
    /// 视觉效果三档（设置 → 视觉效果），默认完整
    @AppStorage(VisualQuality.key) private var qualityRaw = VisualQuality.full.rawValue
    /// 全局玻璃主题（Theme Center）：读它的 theme 注入环境；改一下全 App 当帧重算
    @State private var glass = GlassThemeStore.shared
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
        if arguments.contains("-voice-tests") { VoiceTestRunner.run() }
        if arguments.contains("-voice-lifecycle-tests") { VoiceLifecycleSelfCheck.run() }
    }

    var body: some Scene {
        WindowGroup {
            LaunchGate()
                // 根节点一律中性墨色：绿只给选中态、图标这类点缀，由用到的地方自己 .tint(Brand.color)。
                .tint(.primary)
                // 玻璃卡、陀螺仪高光、卡内水位都读这一个档位；在设置里改完立刻生效
                .environment(\.visualQuality, VisualQuality(rawValue: qualityRaw) ?? .full)
                // Theme Center：默认 off = 今天的表现；改成 atmos 时全部玻璃卡 / 控件当帧换材质，
                // 不需要重进页面、不需要重启（环境值变 → 读到它的视图重建）
                .environment(\.glassTheme, glass.theme)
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

/// 手工建 SwiftData 容器：**先建真库，失败就降级成内存库，并把原因留着明示给用户**。
///
/// 为什么不用 `.modelContainer(for:)`：那个便利重载内部是 `try!`，磁盘满、库文件损坏、
/// 字段迁移打架都会在 `App.init` 里直接 `fatalError`——冷启动表现为"打开就退回桌面"，
/// 日志里什么也留不下（和启动时序那类崩溃长得一模一样，很难查）。
/// 现在失败只会退到内存容器：这一程能照常用，只是改动不会落盘，而且界面上说清楚。
///
/// 什么时候建：**开屏画上去之后**，在后台线程（`LaunchGate` 调 `make()`）。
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
            let disk = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            let container = try ModelContainer(for: schema, configurations: disk)
            return StoreSnapshot(container: container, note: nil, isTemporary: false)
        } catch {
            let reason = error.localizedDescription
            let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            if let fallback = try? ModelContainer(for: schema, configurations: memory) {
                return StoreSnapshot(
                    container: fallback,
                    note: "账本文件这次没能打开（\(reason)）。这一程用的是临时账本：现在记的东西都在，但关掉 App 就不会留下。",
                    isTemporary: true
                )
            }
            return StoreSnapshot(
                container: nil,
                note: "账本建不起来：\(reason)（原来的数据还在手机上，重启一次 App 再试）",
                isTemporary: false
            )
        }
    }
}

/// 两个容器都建不起来时的落地页：一页说明，不崩、不白屏。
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

            Text(message ?? "账本文件没能打开。数据还在手机上，重启一次 App 再试。")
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
