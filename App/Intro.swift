import SwiftUI

struct IntroView: View {
    let onDone: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var showingGuide = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PaperSodaMark(side: 64)
                Text("Soda 3.9.1 · Fluid")
                    .font(PaperType.number)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    item("slider.horizontal.3", "更统一的动效", "自然、灵动和简约档保留，控制反馈更克制。")
                    item("bubble.left.and.bubble.right", "AI 操作更连贯", "回到当前操作、清晰的处理状态与语音反馈。")
                    item("checkmark.circle", "清晰的完成反馈", "待办、回执和金额显示更加简洁。")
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
