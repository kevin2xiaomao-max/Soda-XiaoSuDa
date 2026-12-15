import SwiftUI

// MARK: - 经营页 V2：月份切换（第一层：首屏经营总览）
//
// 从 BusinessView 拆出来（第 34 轮）；V2 只改「表面」：不再套玻璃卡（原先是 BentoPanel），
// 直接落在页面底上——首屏只留总览卡一张玻璃卡。
// 翻月 / 回本月 / 补记脚注、命中区（44）和无障碍标签全部原样保留。

/// 月份头：上月 / 本月标题 / 下月，翻远了给一颗「本月」。
/// 翻月、回本月都由外面做，这里只负责摆和点。
struct BusinessMonthCard: View {
    let title: String
    /// 正在看的是不是当前月（不是才给「本月」）
    let isCurrentMonth: Bool
    /// 这个月补记了几笔（没有就是 nil）
    let footnote: String?
    let onShift: (Int) -> Void
    let onBackToNow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    onShift(-1)
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: Radius.control, height: Radius.control)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Ink.secondary)
                .accessibilityLabel("上个月")

                Text(title)
                    .font(.headline)
                    .monospacedDigit()
                    .accessibilityAddTraits(.isHeader)

                Button {
                    onShift(1)
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: Radius.control, height: Radius.control)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Ink.secondary)
                .accessibilityLabel("下个月")

                Spacer(minLength: 0)

                // 翻远了能一按回来：以前只能一格一格翻回本月
                if !isCurrentMonth {
                    Button {
                        onBackToNow()
                    } label: {
                        Text("本月")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 9)
                            .frame(height: 28)
                            .background(Capsule().fill(Color.primary.opacity(0.07)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.pressScale)
                    .foregroundStyle(Ink.secondary)
                    .accessibilityLabel("回到本月")
                }
            }

            if let footnote {
                Text(footnote)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
