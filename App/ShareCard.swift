import SwiftUI
import UIKit

/// 待分享的图片
struct SharePayload: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// 系统分享面板
struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// 把 SwiftUI 视图渲染成图片
@MainActor
enum ImageExport {
    static func render<V: View>(_ view: V, scale: CGFloat = 2.5) -> UIImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

struct TodoShareItem: Identifiable {
    let id = UUID()
    let title: String
    let isDone: Bool
    var overdueDays: Int? = nil
}

/// 待办分享图：系统风格的浅色卡片，圆角、SF Symbols、一处绿色强调
struct TodoShareCard: View {
    let heading: String
    let subtitle: String
    let items: [TodoShareItem]
    let date: Date

    private let paper = Color(rgb: 0xF8F7F4)
    private let ink = Color(rgb: 0x1A1A1C)
    private let quiet = Color(rgb: 0x6B6B6E)
    private let line = Color(rgb: 0xE3E0D8)

    private let maxItems = 14

    private var visibleItems: [TodoShareItem] { Array(items.prefix(maxItems)) }
    private var doneCount: Int { items.filter { $0.isDone }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "checklist")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Brand.light)
                Text(Soda.name)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(quiet)
            }

            Capsule().fill(line).frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule().fill(ink).frame(width: proxy.size.width * CGFloat(doneCount) / CGFloat(max(1, items.count)))
                    }
                }
                .padding(.top, 24)

            Text(heading)
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .foregroundStyle(ink)
                .padding(.top, 16)

            Text("\(subtitle) · \(date.fullDayText)")
                .font(.system(size: 18))
                .foregroundStyle(quiet)
                .padding(.top, 6)

            Rectangle()
                .fill(line)
                .frame(height: 1)
                .padding(.top, 24)

            VStack(spacing: 0) {
                if items.isEmpty {
                    Text("还没有记录")
                        .font(.system(size: 20))
                        .foregroundStyle(quiet)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 24)
                }

                ForEach(visibleItems) { item in
                    HStack(alignment: .top, spacing: 16) {
                        Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 21))
                            .foregroundStyle(item.isDone ? Brand.light : quiet)
                            .padding(.top, 1)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(Privacy.text(item.title))
                                .font(.system(size: 22))
                                .foregroundStyle(item.isDone ? quiet : ink)
                                .strikethrough(item.isDone, color: quiet)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)

                            if let days = item.overdueDays {
                                Text("逾期 \(days) 天")
                                    .font(.system(size: 15))
                                    .foregroundStyle(quiet)
                            }
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 16)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(line)
                            .frame(height: 1)
                    }
                }

                if items.count > maxItems {
                    Text("… 还有 \(items.count - maxItems) 件")
                        .font(.system(size: 17))
                        .foregroundStyle(quiet)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 16)
                }
            }
            .padding(.top, 4)

            HStack(alignment: .firstTextBaseline) {
                Text("完成 \(doneCount) / \(items.count) 件")
                    .font(.system(size: 17))
                    .monospacedDigit()
                    .foregroundStyle(quiet)

                Spacer(minLength: 24)

                Text(date.shortDay)
                    .font(.system(size: 17))
                    .monospacedDigit()
                    .foregroundStyle(quiet)
            }
            .padding(.top, 20)

            Text("Soda  ·  待办清单")
                .font(.system(size: 15))
                .foregroundStyle(quiet)
                .padding(.top, 24)
        }
        .padding(.horizontal, 42)
        .padding(.vertical, 40)
        .frame(width: 700, alignment: .leading)
        .background(paper)
        .environment(\.colorScheme, .light)
    }
}

/// 先确认真实输出图片，只有再次点分享才交给系统。
struct PaperSharePreview: View {
    let image: UIImage
    var hint = "请检查待办标题里是否有姓名、电话或金额。"
    @State private var systemSheet = false

    var body: some View {
        NavigationStack {
            SettingsDetailShell(title: "分享预览") {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(hint).font(.subheadline).foregroundStyle(.secondary)
                        Image(uiImage: image).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: Radius.base))
                            .accessibilityLabel("分享图片预览")
                    }.padding(20)
                }
                .safeAreaInset(edge: .bottom) {
                    Button { systemSheet = true } label: {
                        Label("分享给朋友", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.solidCapsule).padding(16).background(Paper.background)
                }
                .paperBackground()
            }
        }
        .sheet(isPresented: $systemSheet) { ActivityShareSheet(items: [image]) }
    }
}
