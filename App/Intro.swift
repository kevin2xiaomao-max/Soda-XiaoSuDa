import SwiftUI

struct IntroView: View {
    let onDone: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var showingGuide = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PaperSodaMark(side: 64)
                Text("Soda 3.7.4 新功能")
                    .font(PaperType.number)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    item("clock", "连续时间轴", "待办按时间排列，未定日期的事项放在最后。")
                    item("checkmark.circle", "今日完成与待处理", "当天进度单独统计，逾期事项保留在待处理清单里。")
                    item("rectangle.bottomthird.inset.filled", "悬浮底栏", "壁纸延伸至底部，列表末端平滑淡出。")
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
