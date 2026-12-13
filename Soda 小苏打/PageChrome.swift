import SwiftUI

// MARK: - 页眉制外壳

/// 侧边栏打开的每一页（设置 / 客户簿 / 壁纸 / 搜索 / 配送 / CSV / 备份 / 功能介绍）共用同一套页眉：
/// 收掉系统导航栏，换成 App 自己的 `PageHeader`（34pt 墨色大标题 + 玻璃圆钮）。
///
/// 为什么不用系统导航栏：那层无色玻璃会在壁纸上方叠出一条硬边的白雾，上下断成两截，
/// 标题压在玻璃下也会发灰；分区标题带还要按自己那一行取壁纸像素，系统导航栏插进来就接不上。
/// 换成页眉制之后，这几页和今天/待办/日历/经营是同一个模子：壁纸一通到底、标题带逐像素对齐。
extension View {
    /// 页眉制：`enabled` 为 false 时什么都不做（同一页在弹窗/推入里仍用系统导航栏）。
    @ViewBuilder
    func pageChrome<Trailing: View>(
        _ title: String,
        enabled: Bool,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) -> some View {
        if enabled {
            modifier(PageChromeBody(title: title, trailing: trailing))
        } else {
            self
        }
    }

    /// 页眉制，右上角只有一颗关闭圆钮
    @ViewBuilder
    func pageChrome(
        _ title: String,
        enabled: Bool,
        closeLabel: String,
        onClose: @escaping () -> Void
    ) -> some View {
        pageChrome(title, enabled: enabled) {
            PageCloseButton(label: closeLabel, action: onClose)
        }
    }
}

private struct PageChromeBody<Trailing: View>: ViewModifier {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    func body(content: Content) -> some View {
        content
            // 系统导航栏整条收掉：不要再往壁纸上糊一层玻璃
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                PageHeader(title: title) { trailing() }
            }
            // 顶部是硬边界（标题带自己完全不透明），底部交给列表自己的玻璃
            .scrollEdgeEffectStyle(.hard, for: .top)
            .scrollEdgeEffectHidden(true, for: .bottom)
    }
}

/// 页眉右上角的关闭圆钮：44×44，和打开侧边栏那颗同一个形状
struct PageCloseButton: View {
    var label: String = "关闭"
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HeaderActionIcon(icon: "xmark")
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(label)
    }
}

/// 页眉动作胶囊里的一格：只有一个图标的小按钮（加客户、新增配送这类）
struct PageActionButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HeaderActionIcon(icon: icon)
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(label)
    }
}
