import SwiftUI
import UIKit

// MARK: - 底栏收起（侧边栏滑出时）

/// 侧边栏滑出时把系统底栏整个收掉。
///
/// 为什么不用 `.toolbar(.hidden, for: .tabBar)`：这套 TabView 带一颗
/// `role: .prominent` 的「＋」，系统只肯把四格的胶囊藏掉、那颗「＋」留在右下角，
/// 侧边栏的无色玻璃一透就露出来（就是那个「底栏玻璃透出」的瑕疵）。
/// 这里直接找到承载 TabView 的 `UITabBarController`，用 iOS 18 起的
/// `isTabBarHidden` 一起收：胶囊和「＋」同进同退。
///
/// 它只负责「藏 / 显」，不改布局、不碰其它设置；0 尺寸地放在 TabView 背景里。
struct TabBarHider: UIViewControllerRepresentable {
    var hidden: Bool

    func makeUIViewController(context: Context) -> Controller {
        Controller(hidden: hidden)
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.setHidden(hidden)
    }

    final class Controller: UIViewController {
        private var hidden: Bool

        init(hidden: Bool) {
            self.hidden = hidden
            super.init(nibName: nil, bundle: nil)
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func setHidden(_ hidden: Bool) {
            self.hidden = hidden
            apply(animated: true)
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            apply(animated: false)
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            // 系统布局可能把它摆回来：每次布局都再确认一遍（幂等）
            apply(animated: false)
        }

        private func apply(animated: Bool) {
            guard let tabBarController = parentTabBarController() else { return }
            if tabBarController.isTabBarHidden != hidden {
                tabBarController.setTabBarHidden(hidden, animated: animated)
            }
            // 只收掉胶囊不够：iOS 26 的悬浮底栏背后还有一层**容器**（那条玻璃底、
            // 以及右下角那颗 prominent 「＋」的座子）。容器是 tabBar 的父视图，
            // 一起藏掉，侧边栏的无色玻璃才不再透出那块方形的底。
            let container = tabBarController.tabBar.superview
            if container?.isHidden != hidden {
                container?.isHidden = hidden
            }
            // 只靠 `isHidden` 不够：卡缩放/裁切时系统会把底栏重新摆一遍，
            // 那份快照仍会透到左上（用户看到的就是叠字）。透明度一并归零，
            // 系统怎么重摆都看不见它。
            let alpha: CGFloat = hidden ? 0 : 1
            if tabBarController.tabBar.alpha != alpha {
                tabBarController.tabBar.alpha = alpha
            }
            if let container, container.alpha != alpha {
                container.alpha = alpha
            }
        }

        private func parentTabBarController() -> UITabBarController? {
            var controller: UIViewController? = self
            while let current = controller {
                if let tabBar = current as? UITabBarController { return tabBar }
                controller = current.parent
            }
            return nil
        }
    }
}
