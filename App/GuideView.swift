import SwiftUI

/// 从设置或首次介绍打开。用真实操作路径解释每项功能。
struct GuideView: View {
    var asPage: Bool = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var expanded: String? = "记账与查账"

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("功能介绍").font(PaperType.pageTitle).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline)
                        .frame(width: 44, height: 44).background(Paper.card, in: Circle())
                }.buttonStyle(.pressScale).accessibilityLabel("关闭功能介绍")
            }.padding(.horizontal, 20).padding(.top, asPage ? 8 : 18).padding(.bottom, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("从底栏加号开始").font(PaperType.pageTitle)
                        Text("记账、加待办或新建配送。常用的操作可以放在第一位。")
                            .foregroundStyle(Paper.onInkSoft).font(.body)
                    }
                    .foregroundStyle(Paper.onInk).padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Paper.ink(for: scheme), in: RoundedRectangle(cornerRadius: Radius.card))
                    topic("记账与查账", "square.and.pencil", "加号 → 记一笔", "选择收入或支出，核对金额和日期后保存。到「今天」查看当天明细，点一笔记录就能修改。")
                    topic("待办与日历", "calendar", "加号 → 添加待办", "在「待办」顶部切换待办和备忘，搜索词会保留。长按可复制到另一页，保存后才会创建新记录。写下要做的事并选好日期。在「待办」勾选完成，也可以在「日历」里点日期查看当天安排。")
                    topic("经营分析", "chart.bar", "底栏 → 经营", "选择今日、本周、本月或自定义日期，查看收支、结余和毛利。点趋势柱查看分段收入。经营报告可分享汇总；本周复核固定检查本周待收和对账状态。结余是收入减支出，和毛利的计算口径不同。")
                    topic("客户与配送", "bicycle", "侧栏 → 客户簿或外卖配送", "从客户详情新建配送会带入姓名和电话。按待收、已结清或逾期筛选客户。配送可以按待送、已送达或超时筛选，再输入关键词缩小范围。")
                    topic("AI 中心", "sparkles", "侧栏 → AI 中心", "一次最多识别五张小票。时钟图标查看本次问答，关闭页面后清空。调用在线模型时会向所选服务商发送请求。请核对确认卡，再保存到账本。")
                    topic("阅读与工具", "square.grid.2x2", "打开侧栏", "在 RSS 新闻里收藏文章，或从小工具打开计算器、找零和临期提醒。")
                    topic("外观与快捷操作", "slider.horizontal.3", "设置 → 主题与外观", "选择明暗外观、强调色和浮动控件的液态玻璃效果。使用偏好支持自定义首页、精简动效、调整加号首选操作。低电量模式可单独设置，系统降低透明度始终优先。")
                    topic("隐私与备份", "lock", "设置 → 数据管理", "隐藏金额可以遮住界面上的数字。完整备份文件仍包含业务数据，请妥善保管。恢复会覆盖当前账本，建议先导出一份备份。")
                }.padding(.horizontal, 16).padding(.bottom, 28)
            }
        }.background { PageBackgroundFill().ignoresSafeArea() }
    }

    private func topic(_ title: String, _ icon: String, _ path: String, _ detail: String) -> some View {
        DisclosureGroup(isExpanded: Binding(
            get: { expanded == title },
            set: { if $0 { expanded = title } else if expanded == title { expanded = nil } }
        )) {
            VStack(alignment: .leading, spacing: 8) {
                Text(path).font(PaperType.action)
                Text(detail).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 16)
        } label: {
            Label(title, systemImage: icon).font(PaperType.headline).frame(minHeight: 58)
        }
        .tint(.primary).padding(.horizontal, 16)
        .background(Paper.card, in: RoundedRectangle(cornerRadius: Radius.base))
    }
}
