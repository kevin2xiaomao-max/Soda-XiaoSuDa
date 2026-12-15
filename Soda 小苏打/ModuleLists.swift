import SwiftUI

// MARK: - 四模块共用的列表零件（V5）
//
// 备忘 / 客户 / 配送 三个列表的「分组标题、搜索入口、空态」全部走这一份，
// 行卡片仍各自用 `.cardRow`（列表行永远实色），业务字段与保存逻辑一处不动。

/// 分组标题：标题 + 件数胶囊。和待办页的分组标题同一规格
/// （footnote 字重 + StatusPill 小号计数 + pinnedHeader 不透明底）。
struct ModuleGroupHeader: View {
    let title: String
    let count: Int
    var unit: String = "条"
    var tone: StatusTone = .neutral
    /// 首屏第一组加一档字重（和待办页「今天」那一档一样）
    var emphasized: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.footnote.weight(emphasized ? .semibold : .medium))
                .foregroundStyle(emphasized ? Color.primary : Ink.secondary)

            StatusPill(text: "\(count) \(unit)", tone: tone, small: true)

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .pinnedHeader()
    }
}

/// 行内搜索框：和全局搜索页那一颗同一规格（玻璃胶囊 + 放大镜 + 清空）。
/// 放在列表页最上面一格，筛的是本页自己的那一份数据，不新开页面、不新增入口。
struct ModuleSearchField: View {
    let prompt: String
    @Binding var query: String
    var label: String = "搜索"

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Ink.secondary)
                .accessibilityHidden(true)

            TextField(prompt, text: $query)
                .font(.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($focused)
                // 只给输入框本身加标签：整块容器加会把「清空搜索」等子元素也覆盖掉
                .accessibilityLabel(label)

            if !query.isEmpty {
                Button {
                    query = ""
                    focused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Ink.tertiary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        // 自己一块卡，不靠 listRowBackground：键盘弹起时列表一滚，行底会被行框裁掉一半
        .glassCard(.strong, radius: 16)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }
}

/// 搜索没结果：和整页空态同一个 EmptyStateView，放在一张实色卡里，给一句提示和一个清空动作。
struct ModuleSearchEmptyCard: View {
    let keyword: String
    let hint: String
    let clear: () -> Void

    var body: some View {
        EmptyStateView(
            icon: "magnifyingglass",
            title: "没找到「\(keyword)」",
            message: hint
        ) {
            Button("清空搜索", action: clear)
                .buttonStyle(InkSolidButtonStyle())
        }
        .cardRow()
    }
}
