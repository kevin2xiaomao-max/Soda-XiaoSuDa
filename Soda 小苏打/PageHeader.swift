import SwiftUI

/// 四个 Tab 页统一的顶部标题行：
/// 左边大标题（34pt 粗体、左距 20），右边动作按钮并成一颗液态玻璃胶囊（右距 16），
/// 两者垂直居中；页面内容（周条 / 月份头）紧接在下面，不再单独占一行导航栏。
///
/// T1/T4：页面底统一为令牌 background 之后，标题带只分两种：
/// `.plate` 画同一块令牌底色（和页底严丝合缝），`.none` 保持透明浮在页底上。
struct PageHeader<Trailing: View>: View {
    let title: String
    var band: PageBand = .plate
    @ViewBuilder var trailing: Trailing

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme

    /// 辅助功能字号：标题和动作胶囊不再挤一行（会让大标题被压成「今…」），
    /// 改成标题独占一行、胶囊在下面一排，字号全程不封顶。
    private var stacked: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 8) {
                    titleText
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        actionCapsule
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    titleText

                    Spacer(minLength: 8)

                    // 两格并成一颗胶囊（和系统工具栏的按钮组同一个样子）
                    actionCapsule
                }
            }
        }
        .padding(.leading, stacked ? 20 : 20)
        .padding(.trailing, 16)
        .padding(.top, 2)
        .padding(.bottom, 4)
        // 列表从下面滚过去：标题带铺一块和页底同色（令牌）的不透明带（连状态栏一起盖住），
        // 字才不糊，又不会在页顶多出一条色差。
        .background {
            switch band {
            case .plate:
                PageBandBackground().ignoresSafeArea(edges: .top)
            case .none:
                // 页眉直接浮在页底上：不铺任何底，滚动到顶部时靠页面的
                // `scrollEdgeEffectStyle(.soft)` 把内容柔化一下，不靠一条不透明的带子遮。
                Color.clear
            }
        }
    }

    private var titleText: some View {
        Text(title)
            .font(.largeTitle.bold())
            // 不再封顶字号，也不再允许截断：空间不够时换行（默认字号下永远是一行）
            .lineLimit(stacked ? nil : 1)
            .minimumScaleFactor(stacked ? 1 : 0.7)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private var actionCapsule: some View {
        HStack(spacing: 0) {
            trailing
        }
        .glassControl(Capsule(style: .continuous))
    }
}

/// 标题带的底色：一块和页底同色的令牌平底，或者什么都不铺（浮在页底上）
enum PageBand {
    case plate
    /// 页眉直接浮在页底上：不铺底、不遮状态栏
    case none
}

/// 顶部胶囊里的一格：44×44，中性墨色图标（绿只留给选中行和完成勾）
struct HeaderActionIcon: View {
    let icon: String

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(Color(uiColor: .label))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}
