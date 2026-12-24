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
    var inline = false

    @FocusState private var focused: Bool

    @ViewBuilder var body: some View {
        if inline {
            field.padding(.horizontal, 16).padding(.top, 4).agendaCell()
        } else {
            field.padding(.horizontal, 12)
                .glassCard(.strong, radius: 16)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        }
    }

    private var field: some View {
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
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清空搜索")
            }
        }
        .frame(minHeight: 44)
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

// Paper R3.2 — 筛选由调用页持有，列表和汇总共用一个结果集。
struct SodaFilterRail<Option: Hashable>: View {
    @Environment(\.limber) private var limber
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    let symbol: (Option) -> String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualQuality) private var quality

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(options, id: \.self) { item in
                        let active = item == selection
                        Button {
                            guard !active else { return }
                            Haptics.tap()
                            selection = item
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: symbol(item))
                                if active || size.isAccessibilitySize {
                                    Text(title(item)).fixedSize()
                                }
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(active ? Brand.foreground(for: scheme) : Color.primary)
                            .padding(.horizontal, active ? 15 : 10)
                            .padding(.vertical, 8)
                            .frame(minWidth: 44, minHeight: 44)
                            .background(active ? Brand.tint(for: scheme) : Color.primary.opacity(0.075), in: Capsule())
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.pressScale)
                        .accessibilityLabel(Text(title(item)))
                        .accessibilityAddTraits(active ? [.isSelected] : [])
                        .id(item)
                    }
                }
                .animation(reduced || !quality.animates ? nil : limber.selection, value: selection)
            }
            .onChange(of: selection) { _, value in proxy.scrollTo(value, anchor: .center) }
        }
    }
}

enum CustomerScope: String, CaseIterable {
    case all = "全部", due = "待收", paid = "已结清", late = "逾期"
    var symbol: String {
        switch self {
        case .all: "tray.full"
        case .due: "wallet.pass"
        case .paid: "checkmark.circle"
        case .late: "clock"
        }
    }
    func includes(_ customer: Customer) -> Bool {
        switch self {
        case .all: true
        case .due: customer.debt > 0
        case .paid: customer.debt <= 0
        case .late: customer.debt > 0 && customer.worstOverdueDays != nil
        }
    }
}

enum DeliveryScope: String, CaseIterable {
    case all = "全部", pending = "待送", finished = "已送达", late = "超时"
    var symbol: String {
        switch self {
        case .all: "tray.full"
        case .pending: "bicycle"
        case .finished: "checkmark.circle"
        case .late: "clock"
        }
    }
    func includes(_ order: Delivery) -> Bool {
        switch self {
        case .all: true
        case .pending: !order.isDone
        case .finished: order.isDone
        case .late: !order.isDone && order.lateMinutes != nil
        }
    }
}
