import SwiftUI

// MARK: - 设置页的列表外壳（本批：原生分组列表）
//
// 设置首页与二级页共用同一套模子：**系统 insetGrouped 分组列表**，底仍是全 App 的壁纸；
// 行底用现有令牌实色 `Paper.card`，分隔线隐藏；
// 不给每行套玻璃胶囊（本批只重整入口与分组，主题 / 材质留到 T 段）。

extension View {
    /// 设置列表的一行：使用组内留白代替横线
    func settingsRow() -> some View {
        modifier(PaperSettingsRowModifier())
    }

    /// 设置列表外壳：原生分组列表 + 壁纸底 + 中性墨色（绿只留给图标和选中勾）
    func settingsListChrome() -> some View {
        modifier(PaperSettingsListModifier())
    }
}

private struct PaperSettingsRowModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let palette = ThemePalette.of(scheme)
        content
            .foregroundStyle(palette.textPrimary)
            .listRowBackground(palette.surface)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
    }
}

private struct PaperSettingsListModifier: ViewModifier {
    @Environment(\.colorScheme) private var inherited
    @State private var theme = ThemeSettingsStore.shared
    func body(content: Content) -> some View {
        let scheme = theme.appearance.resolved(in: inherited)
        let palette = ThemePalette.of(scheme)
        content
            .listStyle(.insetGrouped)
            .listSectionSpacing(SodaSpacing.module)
            .listSectionSeparator(.hidden)
            .scrollContentBackground(.hidden)
            .foregroundStyle(palette.textPrimary)
            .background { palette.background.ignoresSafeArea() }
            .tint(Brand.tint(for: scheme))
            .environment(\.colorScheme, scheme)
    }
}

struct SettingsSectionTitle: View {
    let title: String
    @Environment(\.colorScheme) private var scheme
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title)
            .font(PaperType.cardLabel)
            .tracking(0.6)
            .foregroundStyle(ThemePalette.of(scheme).textSecondary)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 设置列表里的一条灰色脚注：落在分组里，行底同卡片实色，不画分隔线
struct SettingsHint: View {
    @Environment(\.colorScheme) private var scheme
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(ThemePalette.of(scheme).textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowBackground(ThemePalette.of(scheme).surface)
            .listRowSeparator(.hidden)
    }
}

/// 设置列表里的一行入口：图标 + 名字 +（可选）行尾值。
/// 走 `NavigationLink` 时箭头由系统自己画；当普通按钮用时行尾不画箭头。
struct SettingsRowLabel: View {
    let icon: String
    let title: String
    var value: String? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(Brand.tint(for: scheme))
                .frame(width: 32, height: 32)
                .background(Brand.tint(for: scheme).opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                // SF Symbols 有几个会被本地化成一串汉字，钉成拉丁字形才是那个图标
                .environment(\.locale, Locale(identifier: "en_US"))
                .accessibilityHidden(true)

            Text(title)
                .font(PaperType.action)
                .foregroundStyle(ThemePalette.of(scheme).textPrimary)

            Spacer(minLength: 8)

            if let value, !value.isEmpty {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(ThemePalette.of(scheme).textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
