import SwiftUI

// MARK: - 冷启动发牌（Kites 简报式入场）

/// 开屏字标之后那一下：今天页的便当卡片先以散乱倾斜的小堆出现，
/// 再各自转正飞回便当格（每张错峰 60ms），周条和底栏最后淡入。
/// 整段 ≤1.2 秒，点一下跳过。
///
/// 只在**冷启动**播一次：`played` 是进程级的，热启动（切后台再回来）不会重播；
/// TodayView 被 TabView 保活，也不会因为切 Tab 再播一遍。
@MainActor
@Observable
final class LaunchDeal {
    static let shared = LaunchDeal()

    /// 开屏还盖在页面上（今天页先别急着演，免得上场在帘子后面）
    private(set) var splashUp = true
    /// 开屏刚交班：等今天页接手
    private(set) var firing = false

    private var played = false
    private var claimed = false

    /// 整套入场演完了（开屏退完 + 今天页发牌落定）：首次介绍只在这之后才弹。
    /// 转场中间拉 sheet 会在头几帧撞上 UIKit 还没收拾完的呈现过程。
    private(set) var settled = false

    /// 还轮得到今天页演吗
    var pending: Bool { firing && !claimed }

    /// 开屏演完（或被点掉）时叫一次：本进程还没播过就点亮
    func fire() {
        splashUp = false
        guard !played else { return }
        played = true
        claimed = false
        firing = true
    }

    /// 今天页把入场摆定之后叫一次（跑发牌、不演、跳过都算）：告诉外面可以弹介绍了
    ///
    /// 开屏还在演时这一下**不算数**：以前这里能被提前叫到（今天页的 2 秒等超过开屏尾部、
    /// 或开屏被系统延后），结果「版本更新」那张 sheet 在开屏还没撤、底栏还在淡入时被拉起来，
    /// 头几帧就崩（日志只剩 LCBootstrap）。开屏没退就不许落定。
    func settle() {
        guard !splashUp else { return }
        settled = true
    }

    /// 今天页取一次；只有第一次返回 true（连点和重复出现都拿不到第二次）
    func claim() -> Bool {
        guard firing, !claimed else { return false }
        claimed = true
        firing = false
        return true
    }
}

/// 发牌的三档：还没轮到自己 / 歪斜的一小堆 / 摆正在位
enum DealPhase: Equatable {
    case waiting
    case pile
    case landed
}

/// 一张卡片在发牌里的位置：小堆时歪着、缩到 72%，摆正时回原位。
/// 位移和角度是各卡自己的（散乱才像「一摞卡片摊在桌上」），错峰只靠索引 × 60ms。
struct DealIn: ViewModifier {
    let phase: DealPhase
    let index: Int
    /// 小堆里的倾斜角（度）
    let tilt: Double
    /// 小堆里相对自己位置的偏移
    let drift: CGSize
    /// false：这张不参与小堆，只在摆正那一下淡入（明细这类不该飞）
    let piled: Bool
    let reduceMotion: Bool

    private var landed: Bool { phase == .landed }
    private var still: Bool { !piled || reduceMotion }

    func body(content: Content) -> some View {
        content
            .scaleEffect(landed || still ? 1 : 0.72, anchor: .top)
            .rotationEffect(.degrees(landed || still ? 0 : tilt))
            .offset(
                x: landed || still ? 0 : drift.width,
                y: landed || still ? 0 : drift.height
            )
            .opacity(phase == .waiting ? 0 : 1)
            .animation(animation, value: phase)
            .allowsHitTesting(landed)
    }

    private var animation: Animation? {
        if reduceMotion { return Motion.fade }
        switch phase {
        case .waiting:
            return .easeOut(duration: 0.14)
        case .pile:
            return .easeOut(duration: 0.16)
        case .landed:
            // 每张晚 60ms 出发：同一档弹簧（response 0.4 / damping 0.82）
            return Motion.snappy.delay(Double(index) * 0.06)
        }
    }
}

// MARK: - 放大进详情（同一套 matchedGeometry 口径）

enum ZoomID {
    static let agenda = "zoom.agenda"
    static let entries = "zoom.entries"
}

/// 小卡和它的详情共用一只 id：点开是卡片长成详情，返回是详情缩回卡片。
/// 两张同时在场时只能有一张 isSource：开的时候详情当源，卡片被摆到详情的位子（同时隐掉），
/// 关的时候反过来。两张都当源会互相抢几何——详情会被摆到小卡那一格里。
/// 减弱动效时干脆不加，交给默认的淡入淡出。
struct ZoomGrow: ViewModifier {
    let id: String
    let namespace: Namespace.ID
    var isSource: Bool = true
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.matchedGeometryEffect(id: id, in: namespace, isSource: isSource)
        }
    }
}
