import SwiftUI
import SwiftData

/// 冷启动时**故意晚到**的那一块：晨报通知重排、周期记账补月、待办提醒权限刷新。
///
/// 为什么单独拆出来（第 66 轮）：
/// 这些事原本挂在 `ContentView` 上，和今天页自己的查询、一屏玻璃卡挤在同一帧里。
/// 现在这里是独立的一小块，**冷启动 3 秒之后**才由 `ContentView` 建出来：
/// 首帧里 `ContentView` 一笔账都不查，只有今天页自己要看的那几条。
///
/// 它只做副作用，不画东西（`Color.clear`），也不拦手势。
struct BriefSyncView: View {
    // P1-02：晨报正文已泛化、sync 不再读账目，这里不再挂两条全表 @Query
    // （以前每次记账都让这块不可见视图跟着失效、签名再扫三遍全表）。

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // T6：晚到的那一块（晨报 / 漏月 / 节日）被建出来
            .onAppear { Perf.mark(.briefSync) }
            .task {
                // 启动就把每日那条按当前账本重排一遍（开关关着时这个调用会顺手清掉）
                MorningBrief.sync(entries: [])
                // 通知权限可能在设置里被改过：待办行的「提醒没打开」跟着系统走
                Reminders.refreshPermission()
                // 周期记账启动时就生成，并把没开 App 的月份一次补齐
                RecurringRunner.runAll(context: context)
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                MorningBrief.sync(entries: [])
                // 回前台也可能已经进了新的一个月：补一次漏月
                RecurringRunner.runAll(context: context)
            }
    }
}
