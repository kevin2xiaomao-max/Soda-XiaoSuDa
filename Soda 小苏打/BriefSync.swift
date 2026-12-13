import SwiftUI
import SwiftData

/// 冷启动时**故意晚到**的那一块：晨报通知重排、周期记账补月、节日主题对账。
///
/// 为什么单独拆出来（第 66 轮）：
/// 这几件事全都要把账本读一遍，而它们需要的 `@Query`（全部账 + 全部待办）原本挂在
/// `ContentView` 上——`ContentView` 的第一帧一算「签名」就把两张表整表取出来，
/// 和今天页自己的五条查询、一屏玻璃卡挤在同一帧里。用户机上那一下就是 0.07 秒被系统收掉。
/// 现在这里是独立的一小块，**冷启动 3 秒之后**才由 `ContentView` 建出来：
/// 首帧里 `ContentView` 一笔账都不查，只有今天页自己要看的那几条。
///
/// 它只做副作用，不画东西（`Color.clear`），也不拦手势。
struct BriefSyncView: View {
    @Query private var entries: [LedgerEntry]
    @Query private var todos: [TodoItem]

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
                MorningBrief.sync(entries: entries)
                // 通知权限可能在设置里被改过：待办行的「提醒没打开」跟着系统走
                Reminders.refreshPermission()
                // 周期记账启动时就生成，并把没开 App 的月份一次补齐
                RecurringRunner.runAll(context: context)
                // 节日主题：先把壁纸和强调色对成一套（迁移收过强调色的那批），
                // 再看要不要跟着节日换、要不要切回平时那张
                FestivalThemeStore.shared.reconcile()
                FestivalThemeStore.shared.refreshAuto()
                // 强调色按「当前壁纸是不是节日主题」重算一遍：
                // 上次开着节、壁纸后来改回平时那张，强调色不能还停在节日色上
                FestivalThemeStore.shared.syncAccent()
            }
            // 账本一笔变了就重算一次通知正文：昨天排的数字不能留到今天。
            // 盯「签名」而不是只盯笔数：改约定收款日、把账标成已收都不会改笔数，
            // 但锁屏那一行字（今日笔数 / 未收笔数 / 逾期笔数）会变。
            .onChange(of: signature) { _, _ in
                MorningBrief.sync(entries: entries)
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                MorningBrief.sync(entries: entries)
                // 回前台也可能已经进了新的一个月：补一次漏月
                RecurringRunner.runAll(context: context)
                // 节日可能就在后台这段时间到了（或过了）
                FestivalThemeStore.shared.refreshAuto()
            }
    }

    /// 每日通知正文的「签名」：笔数、今日笔数、已收合计、逾期笔数、待办数。
    ///
    /// 选了这一条，而不是只靠 scenePhase 变 active：
    /// 回前台重算已经有了，但它管不到「App 一直开着」的情况——用户改完约定日或勾了已收就锁屏，
    /// 那条每天的通知要等到下次回前台才更新。签名不依赖那次生命周期事件。
    /// 比「每次渲染都重排」便宜得多：一天里绝大多数渲染算出来的都是同一个值。
    private var signature: String {
        let settled = entries
            .filter { !$0.isExpense && $0.isSettled }
            .reduce(0) { $0 + $1.amount }
        let overdue = entries.filter { $0.overdueDays != nil }.count
        let today = entries
            .filter { Calendar.current.isDateInToday($0.date) }
            .count
        return "\(entries.count)|\(todos.count)|\(today)|\(overdue)|\(String(format: "%.2f", settled))"
    }
}
