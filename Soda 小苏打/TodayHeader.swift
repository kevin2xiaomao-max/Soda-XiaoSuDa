import SwiftUI

/// 今天页的页眉：侧边栏 + 语音入口。
/// 从 `TodayView` 拆出来，位置、图标、无障碍文案都原样搬过来。
/// 第 66 轮：页眉**不再铺一条平底带**（`band: .none`）——
/// 页底就是整屏壁纸（`WallpaperBackground`），页眉直接浮在它上面，
/// 深色下不再出现「上面一块深墨绿、下面一块壁纸」的接缝。
struct TodayHeaderBar: View {
    let onVoice: () -> Void

    var body: some View {
        PageHeader(title: "今天", band: .none) {
            SidebarMenuButton()

            Button {
                onVoice()
            } label: {
                HeaderActionIcon(icon: "mic")
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("语音记一笔")
            .accessibilityHint("说一句就记一笔账")
        }
    }
}
