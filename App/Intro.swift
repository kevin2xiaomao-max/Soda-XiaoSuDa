import SwiftUI

struct IntroView: View {
    let onDone: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var showingGuide = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PaperSodaMark(side: 64)
                Text("Soda 3.7.3 新功能")
                    .font(PaperType.number)
                    .accessibilityAddTraits(.isHeader)
                Text("从屏幕左边缘向右滑打开侧栏，向左滑收起。")
                    .font(.body).foregroundStyle(.secondary)
                VStack(spacing: 0) {
                    item("list.bullet", "首页更好读", "待收金额单独显示。配送单可分别点按编辑、导航和拨号。")
                    item("clock", "按时间看安排", "点待办周条查看当天，点「查看全部」返回分组。日历支持月历和周历切换。")
                    Divider()
                    item("photo", "添加壁纸", "设置 → 主题与外观，为浅色和深色分别选择、裁剪照片。")
                    Divider()
                    item("square.stack.3d.up", "分区材质", "卡片、侧栏、底栏、加号与 AI 输入栏可以分别选择实色、毛玻璃或液态玻璃。")
                    Divider()
                    item("hand.draw", "滑动选日期", "在今天页的周条左右滑动，松手查看当天收支。也可以直接点日期。")
                    Divider()
                    item("slider.horizontal.3", "选择动效风格", "在设置里选择灵动、自然或简约。系统减弱动态效果优先。")
                    Divider()
                    if SurfaceHub.installed {
                        item("rectangle.grid.2x2", "桌面与锁屏", "桌面新增大号组件。锁屏可直接进入记账、待办或配送，配送活动显示本批进度。")
                        Divider()
                    }
                    item("lock.shield", "先核对，再发送", "AI 请求前确认接收方与内容。锁屏提醒隐藏业务详情。")
                    Divider()
                    item("rectangle.3.group", "按习惯排列首页", "设置里可拖动排序、隐藏模块，也可以预览玻璃效果。")
                    Divider()
                    item("sparkles", "AI 中心", "用本机查账卡切换日期，试算增收、对比方案，再引用参数追问。")
                    Divider()
                    item("chart.bar", "经营报告与每周复核", "拖动查看分段实收。AI 分析跟随所选日期，报告可预览后分享。")
                    Divider()
                    item("checklist", "待办与备忘互通", "右滑打开另一种草稿，保存后保留原件。客户详情可直接安排配送。")
                }
                .padding(.horizontal, 20)
                .background(Paper.card, in: RoundedRectangle(cornerRadius: Radius.card))
                Button("查看功能介绍") { showingGuide = true }
                    .font(PaperType.action).foregroundStyle(.primary)
                    .frame(minHeight: 44)
            }
            .padding(24).padding(.top, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: onDone) {
                Text("进入今天").font(PaperType.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(Brand.foreground(for: scheme))
                    .background(Brand.tint(for: scheme), in: Capsule())
            }
            .buttonStyle(.pressScale).padding(.horizontal, 20).padding(.vertical, 12)
            .background(Paper.background)
        }
        .paperBackground()
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showingGuide) {
            GuideView().paperPresentation(inherited: scheme)
        }
    }

    private func item(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol).font(.headline).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(PaperType.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.vertical, 20).accessibilityElement(children: .combine)
    }
}
