import SwiftUI

// MARK: - 设置页的列表外壳（本批：原生分组列表）
//
// 设置首页与二级页共用同一套模子：**系统 insetGrouped 分组列表**，底仍是全 App 的壁纸；
// 行底用现有令牌实色 `Paper.card`，分隔线走 `Paper.hairline` 的同色系；
// 不给每行套玻璃胶囊（本批只重整入口与分组，主题 / 材质留到 T 段）。

extension View {
    /// 设置列表的一行：现有令牌实色行底 + 现有分隔线
    func settingsRow() -> some View {
        listRowBackground(Paper.card)
            .listRowSeparatorTint(Paper.hairline)
    }

    /// 设置列表外壳：原生分组列表 + 壁纸底 + 中性墨色（绿只留给图标和选中勾）
    func settingsListChrome() -> some View {
        listStyle(.insetGrouped)
            .listSectionSpacing(Radius.gap)
            .scrollContentBackground(.hidden)
            .background { WallpaperBackground().ignoresSafeArea() }
            .scrollEdgeEffectStyle(.hard, for: .top)
            .tint(.primary)
    }
}

/// 设置列表里的一条灰色脚注：落在分组里，行底同卡片实色，不画分隔线
struct SettingsHint: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Ink.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowBackground(Paper.card)
            .listRowSeparator(.hidden)
    }
}

/// 设置列表里的一行入口：图标 + 名字 +（可选）行尾值。
/// 走 `NavigationLink` 时箭头由系统自己画；当普通按钮用时行尾不画箭头。
struct SettingsRowLabel: View {
    let icon: String
    let title: String
    var value: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(Brand.color)
                .frame(width: 24)
                // SF Symbols 有几个会被本地化成一串汉字，钉成拉丁字形才是那个图标
                .environment(\.locale, Locale(identifier: "en_US"))
                .accessibilityHidden(true)

            Text(title)
                .foregroundStyle(.primary)

            Spacer(minLength: 8)

            if let value, !value.isEmpty {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
