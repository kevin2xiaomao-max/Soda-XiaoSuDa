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
    var showsSidebar = false
    @Environment(AppShell.self) private var shell: AppShell?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.limber) private var limber
    var subtitle: String? = nil
    var onBack: (() -> Void)? = nil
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
                    HStack(spacing: 12) {
                        leadingControl
                        titleText
                    }
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        actionCapsule
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    leadingControl
                    titleText

                    Spacer(minLength: 8)

                    // 两格并成一颗胶囊（和系统工具栏的按钮组同一个样子）
                    actionCapsule
                }
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 16)
        .padding(.top, 2)
        .padding(.bottom, 6)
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

    @ViewBuilder
    private var leadingControl: some View {
        if let onBack {
            Button(action: onBack) { HeaderActionIcon(icon: "chevron.left") }
                .buttonStyle(.pressScale)
                .accessibilityLabel("返回")

        }
    }

    @ViewBuilder private var titleText: some View {
        if showsSidebar {
            headerTitle.accessibilityElement(children: .combine)
                .accessibilityAction(named: "打开侧边栏") {
                    withAnimation(reduced ? nil : limber.panel) { shell?.openSidebar() }
                }
        } else { headerTitle }
    }

    private var headerTitle: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(PaperType.pageTitle)
                .foregroundStyle(ThemePalette.of(scheme).textPrimary)
            if let subtitle {
                Text(subtitle).font(.caption).foregroundStyle(ThemePalette.of(scheme).textSecondary)
            }
        }
            // 不再封顶字号，也不再允许截断：空间不够时换行（默认字号下永远是一行）
            .lineLimit(stacked ? nil : 1)
            .minimumScaleFactor(stacked ? 1 : 0.7)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    @Environment(\.paperGlass) private var groupGlass
    @ViewBuilder private var actionCapsule: some View {
        if #available(iOS 26.0, *), groupGlass {
            GlassEffectContainer(spacing: 4) { HStack(spacing: 8) { trailing } }
        } else {
            HStack(spacing: 8) { trailing }
        }
    }
}

/// 标题带的底色：一块和页底同色的令牌平底，或者什么都不铺（浮在页底上）
enum PageBand {
    case plate
    /// 页眉直接浮在页底上：不铺底、不遮状态栏
    case none
}

/// 顶部动作：44×44，新增使用强调色，关闭/搜索等保持中性
struct HeaderActionIcon: View {
    let icon: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperGlass) private var glass
    private var isPrimary: Bool { icon == "plus" || icon == "square.and.pencil" || icon == "person.badge.plus" }

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(isPrimary ? Brand.foreground(for: scheme) : Color.primary)
            .frame(width: 44, height: 44)
            .paperFloat(Circle(), solid: isPrimary ? Brand.tint(for: scheme) : Paper.card,
                        tint: isPrimary ? Brand.tint(for: scheme) : nil, button: true)
            .contentShape(Rectangle())
    }
}

// Body clipping is independent of header height, detents, status-bar height and Dynamic Type.
extension View {
    func shopViewport<Header: View>(@ViewBuilder header: () -> Header) -> some View {
        VStack(spacing: 0) {
            header().fixedSize(horizontal: false, vertical: true)
            self.frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .mask {
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: 16)
                    }
                }
        }
        .pageBackground()
    }
}
