import SwiftUI

/// 根级「现在有没有弹层」的统一登记处（NAV-02）。
///
/// 以前根上的版本介绍只检查 `ContentView` 自己那 8 个状态（`anotherSheetUp`），
/// 子页（今天 / 待办 / 日历 / 经营 / 客户详情…）自己弹的 sheet、全屏 cover 都不在其中：
/// 介绍会和子页弹层撞在同一帧，谁被系统丢掉都不一定；而 `seenVersion` 又在弹之前就写掉，
/// 一旦介绍被丢，这一版就再也不弹。
///
/// 现在所有持有局部弹层的子页，都把自己「这一页有没有弹层」汇总成一个 Bool，
/// 通过 `.presentationBlocker(id:active:)` 报到这里。根只在 `active` 为空时才弹介绍；
/// 子页弹层的开合会直接驱动根重新判断（不再 600ms × 300 的轮询重试）。
///
/// 只记录呈现状态，不读写账本、不改任何业务数据。
@Observable
final class PresentationGate {
    static let shared = PresentationGate()

    /// 当前登记为「有局部弹层」的页面 id
    private(set) var active: Set<String> = []

    var isBusy: Bool { !active.isEmpty }

    func set(_ id: String, active on: Bool) {
        if on {
            active.insert(id)
        } else {
            active.remove(id)
        }
    }

    func clear(_ id: String) {
        active.remove(id)
    }
}

/// 把一页的局部弹层状态上报给 `PresentationGate`；视图消失时自动注销，
/// 避免切页 / 关页后把版本介绍永远挡在外面。
private struct PresentationBlockerModifier: ViewModifier {
    let id: String
    let active: Bool
    @State private var reported = false

    func body(content: Content) -> some View {
        content
            .onAppear { report(active) }
            .onChange(of: active) { _, on in report(on) }
            .onDisappear {
                // 只有自己确实上报过「开着」才注销：免得同 id 的另一个实例还在开着时被误清
                if reported { PresentationGate.shared.set(id, active: false) }
                reported = false
            }
    }

    private func report(_ on: Bool) {
        guard on != reported else { return }
        reported = on
        PresentationGate.shared.set(id, active: on)
    }
}

extension View {
    /// 统一上报子页局部弹层（sheet / fullScreenCover / 确认框）是否有值。
    /// `active` 只做只读判断，不拦截、不关闭任何弹层。
    func presentationBlocker(_ id: String, active: Bool) -> some View {
        modifier(PresentationBlockerModifier(id: id, active: active))
    }
}
