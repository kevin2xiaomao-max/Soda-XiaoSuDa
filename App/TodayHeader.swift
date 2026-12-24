import SwiftUI

/// 今天页的页眉：侧边栏 + 语音入口。
/// 从 `TodayView` 拆出来，位置、图标、无障碍文案都原样搬过来。
/// T1：页眉**不铺一条平底带**（`band: .none`）——
/// 页底就是全 App 统一的令牌 background，页眉直接浮在它上面，没有接缝。
struct TodayHeaderBar: View {
    let date: Date
    let onVoice: () -> Void
    let onAdd: () -> Void

    var body: some View {
        PageHeader(title: "Soda", band: .none, showsSidebar: true, subtitle: date.fullDayText) {

            Button {
                onVoice()
            } label: {
                HeaderActionIcon(icon: "mic")
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("语音记一笔")
            .accessibilityHint("说一句就记一笔账")
            Button(action: onAdd) { HeaderActionIcon(icon: "plus").studioZone(.plus) }
                .buttonStyle(.pressScale)
                .accessibilityLabel("记一笔")
        }
    }
}
