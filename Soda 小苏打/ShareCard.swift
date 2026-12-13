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

    private let paper = Color(rgb: 0xFFFFFF)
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
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(quiet)
            }

            Text(heading)
                .font(.system(size: 40, weight: .bold))
                .foregroundStyle(ink)
                .padding(.top, 14)

            Text("\(subtitle) · \(date.fullDayText)")
                .font(.system(size: 18))
                .foregroundStyle(quiet)
                .padding(.top, 6)

            Rectangle()
                .fill(line)
                .frame(height: 1)
                .padding(.top, 22)

            VStack(spacing: 0) {
                if items.isEmpty {
                    Text("还没有记录")
                        .font(.system(size: 20))
                        .foregroundStyle(quiet)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 24)
                }

                ForEach(visibleItems) { item in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 21))
                            .foregroundStyle(item.isDone ? Brand.light : quiet)
                            .padding(.top, 1)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.title)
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
                    .padding(.vertical, 14)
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
                        .padding(.top, 14)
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

            Text("由「\(Soda.name)」整理")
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
