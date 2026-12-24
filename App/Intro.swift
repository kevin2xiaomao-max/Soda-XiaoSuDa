import SwiftUI

struct IntroView: View {
    let onDone: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var showingGuide = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PaperSodaMark(side: 64)
                Text("Soda 3.8.0 新功能")
                    .font(PaperType.number)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    item("calendar", "日期与渠道", "语音和 AI 记账支持核对日期、客户和收款渠道。")
                    item("plus.circle", "连续记账", "长按底部加号直达记账，连续补录可保留日期和分类。")
                    item("arrow.uturn.backward", "撤销操作", "删除账目、删除配送单和标记已收后可撤销。")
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
