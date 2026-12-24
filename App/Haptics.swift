import UIKit

/// 全 App 统一的触感反馈。
///
/// 之前全项目一处触感都没有：勾待办、标记已收、标送达、助手落账、左滑删除
/// 全靠眼睛看，手上没反应。这里把「什么时候该震、震多重」收在一处：
/// - `tap`：选中、展开、切换这类轻动作（light）
/// - `success`：完成了一件确定的事（勾完、标记已收、已送达、落账、复制成功）
/// - `warning`：需要人看一眼的（逾期提示、权限被拒、预算超支）
/// - `error`：写不进去（保存失败、文件读不出来）
/// - `soft`：删除、撤销这类「撤掉」的动作
enum Haptics {
    /// 轻点：选中日期、展开/收起一段。声音与力度都按设置里的「音效与触感」（Feel）来，
    /// 选「关」就是真的不响也不震。
    static func tap() { Feel.click() }

    /// 完成：勾完待办、标记已收、标送达、助手落账
    static func success() { notify(.success) }

    /// 需要注意
    static func warning() { notify(.warning) }

    /// 失败
    static func error() { notify(.error) }

    /// 撤掉：删除、撤销
    static func soft() { impact(.soft) }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        emit(.impact(style))
    }
    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        emit(.notice(type))
    }
    static func snap() { emit(.selection) }
    private enum Pulse {
        case selection
        case impact(UIImpactFeedbackGenerator.FeedbackStyle)
        case notice(UINotificationFeedbackGenerator.FeedbackType)
    }
    private static func emit(_ pulse: Pulse) {
        let work = {
            guard Feedback.hapticOn else { return }
            switch pulse {
            case .selection:
                UISelectionFeedbackGenerator().selectionChanged()
            case .notice(let type):
                UINotificationFeedbackGenerator().notificationOccurred(type)
            case .impact(let style):
                UIImpactFeedbackGenerator(style: style).impactOccurred()
            }
        }
        if Thread.isMainThread { work() }
        else { DispatchQueue.main.async(execute: work) }
    }
}
