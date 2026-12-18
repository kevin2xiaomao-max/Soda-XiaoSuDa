import SwiftUI
import SwiftData

// MARK: - 临期货

/// 一件会到期的货：牛奶、面包、药、保鲜膜都行。到期前 3 天开始在今天页提醒。
@Model
final class ExpiryItem {
    var name: String
    var expiresAt: Date
    /// 处理掉了（扔了 / 退了 / 卖完了都算）：勾上就不再提醒
    var isHandled: Bool
    var handledAt: Date?
    var createdAt: Date

    init(
        name: String,
        expiresAt: Date,
        isHandled: Bool = false,
        handledAt: Date? = nil,
        createdAt: Date = .now
    ) {
        self.name = name
        self.expiresAt = expiresAt
        self.isHandled = isHandled
        self.handledAt = handledAt
        self.createdAt = createdAt
    }

    /// 还有几天到期：0 就是今天，负数就是已经过期
    var daysLeft: Int { -expiresAt.overdueDays }

    /// 到期前 3 天（含已过期）才提醒
    var isUrgent: Bool { !isHandled && daysLeft <= 3 }

    var statusText: String {
        if daysLeft > 0 { return "还有 \(daysLeft) 天" }
        if daysLeft == 0 { return "今天到期" }
        return "过期 \(-daysLeft) 天"
    }
}

// MARK: - 工具页

struct ExpiryTool: View {
    let onBack: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query(sort: [SortDescriptor(\ExpiryItem.expiresAt)])
    private var items: [ExpiryItem]

    @State private var name = ""
    @State private var expiresAt = Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now
    @State private var note: String?

    private var pending: [ExpiryItem] { items.filter { !$0.isHandled } }
    private var handled: [ExpiryItem] { items.filter(\.isHandled) }

    private var canAdd: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ToolPage(title: "临期提醒", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    addCard

                    if pending.isEmpty {
                        BentoPanel {
                            CardLine(showsDivider: false) {
                                EmptyStateView(
                                    icon: "calendar.badge.clock",
                                    title: "还没有要盯的货",
                                    message: "把牛奶、面包、药这些有日子的货记一条；到期前 3 天，今天页会自动提醒。"
                                )
                            }
                        }
                    } else {
                        BentoPanel(
                            title: "还没到期",
                            note: "\(pending.count) 件"
                        ) {
                            ForEach(Array(pending.enumerated()), id: \.element.id) { index, item in
                                CardLine(showsDivider: index < pending.count - 1) {
                                    row(item)
                                }
                            }
                        }
                    }

                    if !handled.isEmpty {
                        BentoPanel(title: "已处理", note: "\(handled.count) 件") {
                            ForEach(Array(handled.enumerated()), id: \.element.id) { index, item in
                                CardLine(showsDivider: index < handled.count - 1) {
                                    handledRow(item)
                                }
                            }
                        }
                    }

                    Text("今天页只在「到期前 3 天」「今天到期」「已经过期」这几种情况下提醒；勾上「已处理」就立刻从今天页消失。数据只在本机。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: 加一条

    private var addCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("记一件会到期的货")
                .font(PaperType.headline)

            TextField("商品名，例：鲜牛奶 12 盒", text: $name)
                .textFieldStyle(.plain)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityLabel("商品名")

            DatePicker("到期日", selection: $expiresAt, displayedComponents: .date)

            Button {
                add()
            } label: {
                Label("加进来", systemImage: "plus")
                    .font(PaperType.headline)
                    .foregroundStyle(Color.primary)
                    .frame(minHeight: 48)
                    .frame(maxWidth: .infinity)
                    .glassCard(.light, radius: Radius.card)
            }
            .buttonStyle(.pressScale)
            .disabled(!canAdd)
            .accessibilityLabel("把这件货加进临期清单")

            if let note {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Warning.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light, radius: Radius.card)
    }

    // MARK: 行

    private func row(_ item: ExpiryItem) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.body.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 6) {
                    Image(systemName: item.daysLeft <= 0 ? "exclamationmark.circle.fill" : "calendar")
                        .font(.caption2)
                        .foregroundStyle(item.daysLeft <= 0 ? Warning.color : Ink.tertiary)
                        .accessibilityHidden(true)

                    Text("\(item.expiresAt.shortDay) · \(item.statusText)")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(item.daysLeft <= 0 ? Warning.color : Ink.secondary)
                }
            }

            Spacer(minLength: 8)

            Button {
                guard SaveHelper.transaction(context, "标为已处理", change: {
                    item.isHandled = true
                    item.handledAt = .now
                }) else { return }
                Haptics.success()
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Brand.color, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("把「\(item.name)」标为已处理")
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button("删除这一条", systemImage: "trash", role: .destructive) {
                delete(item)
            }
        }
    }

    private func handledRow(_ item: ExpiryItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 17))
                .foregroundStyle(Ink.tertiary)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(1)
                    .strikethrough(true, color: Ink.tertiary)

                Text("\(item.expiresAt.shortDay) 到期")
                    .font(.caption2)
                    .foregroundStyle(Ink.tertiary)
            }

            Spacer(minLength: 8)

            Button("撤销") {
                guard SaveHelper.transaction(context, "撤销已处理", change: {
                    item.isHandled = false
                    item.handledAt = nil
                }) else { return }
                Haptics.tap()
            }
            .font(.caption)
            .foregroundStyle(Ink.secondary)
            .frame(minHeight: 44)
        }
        .padding(.vertical, 2)
        .contextMenu {
            Button("删除这一条", systemImage: "trash", role: .destructive) {
                delete(item)
            }
        }
    }

    // MARK: 动作

    private func add() {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let item = ExpiryItem(name: title, expiresAt: Calendar.current.startOfDay(for: expiresAt))
        context.insert(item)
        // 写不进去就留在输入框里，别让人以为记上了
        guard SaveHelper.save(context, "这件临期货") else {
            context.delete(item)
            note = "存不进去，再点一次试试。"
            Haptics.warning()
            return
        }
        Haptics.success()
        withAnimation(Motion.rows(reduceMotion)) {
            name = ""
            note = nil
        }
        expiresAt = Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now
    }

    private func delete(_ item: ExpiryItem) {
        Haptics.soft()
        withAnimation(Motion.rows(reduceMotion)) {
            _ = SaveHelper.transaction(context, "删除临期货") { context.delete(item) }
        }
    }
}

// MARK: - 今天页的那张小卡

/// 到期前 3 天的货直接在今天页列出来，一行一个勾。
struct ExpiryTodayCard: View {
    let items: [ExpiryItem]

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        BentoPanel(
            title: "临期货",
            note: "\(items.count) 件",
            footnote: "到期前 3 天开始在这里提醒；点了勾就算处理掉了（扔了、退了、卖完了都算）。"
        ) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                CardLine(showsDivider: index < items.count - 1) {
                    HStack(spacing: 12) {
                        Button {
                            handle(item)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)

                                Text("\(item.expiresAt.shortDay) · \(item.statusText)")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(item.daysLeft <= 0 ? Warning.color : Ink.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("「\(item.name)」，\(item.expiresAt.shortDay) 到期，\(item.statusText)")
                        .accessibilityHint("点一下标为已处理")

                        Button {
                            handle(item)
                        } label: {
                            Text("已处理")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Ink.secondary)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                                .background(Color.primary.opacity(0.07), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.pressScale)
                        .accessibilityLabel("把「\(item.name)」标为已处理")
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func handle(_ item: ExpiryItem) {
        guard withAnimation(Motion.rows(reduceMotion), {
            SaveHelper.transaction(context, "标为已处理") {
                item.isHandled = true
                item.handledAt = .now
            }
        }) else { return }
        Haptics.success()
    }
}
