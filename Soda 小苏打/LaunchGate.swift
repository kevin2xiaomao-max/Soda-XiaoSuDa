import SwiftUI
import SwiftData

/// 冷启动闸门：**第一帧只画一块主题底**，开屏下一帧才建，首页等开屏退干净再建。
///
/// 第 68 轮：开屏演完**直接切首页**。
/// - 删掉开屏 0.18s 的淡出，也删掉首页 0.16s 的淡入：两套界面不在同一帧里叠着画
///   （以前那两段透明度叠层是冷启动峰值最高的一下，也是「首页像浮上来」那种拖沓感的来源）；
/// - 首帧仍然只有一块色：深色深墨绿、浅色暖白（和首页 / 侧边栏同一套主题），不闪白、不闪黑；
/// - 开屏下一帧才建（第 62 轮定下的时序，别动）；
/// - 账本容器仍在**后台线程**建（`StoreBootstrap.make()`），不占主线程；
/// - 首页仍然等开屏退干净才建：两套界面不同时在场。
struct LaunchGate: View {
    /// 账本容器（首帧之后、后台线程建好再送回来）
    @State private var store: StoreSnapshot?
    /// 开屏建没建：首帧故意是 false，下一帧才 true
    @State private var splashFrameUp = false
    /// 开屏还在不在树上
    @State private var splashUp = true
    /// 首页建没建
    @State private var homeUp = false

    var body: some View {
        ZStack {
            // 首帧**只画这一块底**：T1 起就是全 App 同一条令牌页底（浅白 / 中性近黑），
            // 由已存的外观选择直接解析（不等 trait），首帧→开屏→首页同一色，不闪旧色。
            PageBackgroundFill().ignoresSafeArea()

            if homeUp, let store {
                if let container = store.container {
                    ContentView(storeNote: store.note)
                        .modelContainer(container)
                } else {
                    StoreUnavailableView(message: store.note)
                }
            }

            if splashFrameUp, splashUp {
                SplashView(onFinish: finishSplash)
            }
        }
        .task { await boot() }
    }

    /// 首帧放过去之后：建开屏 → 后台建账本 → 等开屏交班再建首页
    @MainActor
    private func boot() async {
        // T1：闸门起来（首帧之后的第一件事）
        Perf.mark(.launchGate)

        // 让出第一帧（这一帧只有那块底色，工作量近乎零）
        await Task.yield()
        splashFrameUp = true
        // T2：开屏那一帧挂上去了（开屏本身不在 Batch 1 的改动范围里，所以在闸门这侧打点）
        Perf.mark(.splash)

        // 再让出一帧，让开屏先真的画到屏上，然后才去开库
        await Task.yield()

        if store == nil {
            let snapshot = await Task.detached(priority: .userInitiated) {
                StoreBootstrap.make()
            }.value
            store = snapshot
        }
        // T3：账本开好了（真库或降级的内存库，都算这一步做完）
        Perf.mark(.storeReady)

        // P4-1：旧库轻量迁移后给没有编号的客户补 UUID（一次落盘；重启后编号不变）。
        // 失败会 rollback（原数据不动）并排队提示，下次启动再试。
        if let container = store?.container {
            let outcome = CustomerMigration.backfill(context: container.mainContext)
            if let failure = outcome.failure {
                AlertPresenter.present(
                    title: "客户编号没补上",
                    message: "旧账本的客户这次没能补上固定编号，原有数据一条没动。重启一次 App 会再试：\(failure.localizedDescription)"
                )
            }
        }

        mountHomeIfReady()
    }

    /// 开屏演完（或被点掉）：**同一帧**把开屏换下来、把首页换上去。
    /// 不做淡出、不做淡入、不叠层——中间只剩主题底，一帧都不多。
    @MainActor
    private func finishSplash() {
        guard splashUp else { return }
        splashUp = false
        splashFrameUp = false
        mountHomeIfReady()
    }

    /// 开屏真退掉之后才建首页：不在帘子后面提前把四页都建出来
    @MainActor
    private func mountHomeIfReady() {
        guard !splashUp, !homeUp, store != nil else { return }
        homeUp = true
    }
}
