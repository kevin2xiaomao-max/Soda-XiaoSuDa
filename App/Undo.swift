import SwiftUI
import SwiftData

// MARK: - 删除后的撤销

/// 一次可撤销的删除：一句回执文案 + 一个「按原样插回去」的动作。
/// 以前只有「勾完待办」有回执，账目、配送、备忘左滑就没了，删错了没法回头。
struct UndoBanner: Identifiable {
    let id = UUID()
    let message: String
    let restore: () -> Bool
}

/// 底部浮起的回执：8 秒内可以撤销，过时自己走开
private struct UndoInset: ViewModifier {
    @Binding var undo: UndoBanner?
    @Environment(\.limber) private var limber
    @State private var failedID: UUID?

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if let banner = undo {
                UndoReceipt(message: banner.message) {
                    guard undo?.id == banner.id else { return }
                    if banner.restore() {
                        failedID = nil
                        withAnimation(limber.feedback) { undo = nil }
                    } else {
                        failedID = banner.id
                    }
                }
                .id(banner.id)
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
                .transition(limber.detailTransition)
                .task {
                    do { try await Task.sleep(for: .seconds(8)) } catch { return }
                    guard undo?.id == banner.id, failedID != banner.id else { return }
                    withAnimation(limber.feedback) { undo = nil }
                }
            }
        }
    }
}

extension View {
    /// 页面底部挂一条可撤销回执（列表页统一用它）
    func undoInset(_ undo: Binding<UndoBanner?>) -> some View {
        modifier(UndoInset(undo: undo))
    }
}

/// 浮在壁纸上的回执胶囊（玻璃底，不是实色饼）
struct UndoReceipt: View {
    let message: String
    var icon: String = "checkmark.circle.fill"
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(Brand.color)
                .accessibilityHidden(true)

            Text(message)
                .font(.footnote)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            Button("撤销", action: onUndo)
                .font(.footnote.weight(.semibold))
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .glassControl(Capsule(style: .continuous), interactive: false)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - 删掉的东西先抄一份

/// SwiftData 删掉就回不来，撤销只能按字段重建一份（id 会变，内容原样）。
/// 关系（客户）留对象引用：删一笔账不会把客户也删掉。

struct TodoSnapshot {
    let title: String
    let detail: String
    let isDone: Bool
    let dueDate: Date?
    let createdAt: Date
    let reminderDate: Date?
    let completedAt: Date?

    @discardableResult
    func restore(in context: ModelContext) -> Bool {
        let todo = TodoItem(
            title: title,
            detail: detail,
            isDone: isDone,
            dueDate: dueDate,
            createdAt: createdAt,
            reminderDate: reminderDate,
            completedAt: completedAt
        )
        guard SaveHelper.transaction(context, "撤销删除", change: { context.insert(todo) }) else { return false }
        if reminderDate != nil, !isDone { Reminders.schedule(for: todo) }
        return true
    }
}

extension TodoItem {
    var snapshot: TodoSnapshot {
        TodoSnapshot(
            title: title,
            detail: detail,
            isDone: isDone,
            dueDate: dueDate,
            createdAt: createdAt,
            reminderDate: reminderDate,
            completedAt: completedAt
        )
    }
}

struct EntrySnapshot {
    let amount: Double
    let isExpense: Bool
    let category: String
    let note: String
    let date: Date
    let isSettled: Bool
    let dueDate: Date?
    let customer: Customer?
    let channel: String
    let nature: String
    let isReconciled: Bool
    let recurringKey: String?

    @discardableResult
    func restore(in context: ModelContext) -> Bool {
        if let customer, customer.isDeleted || customer.modelContext !== context { return false }
        if let key = recurringKey, !key.isEmpty {
            let lookup: String? = key
            let request = FetchDescriptor<LedgerEntry>(predicate: #Predicate<LedgerEntry> { $0.recurringKey == lookup })
            guard let count = try? context.fetchCount(request), count == 0 else { return false }
        }
        return SaveHelper.transaction(context, "撤销删除") {
            let entry = LedgerEntry(
                amount: amount,
                isExpense: isExpense,
                category: category,
                note: note,
                date: date,
                isSettled: isSettled,
                dueDate: dueDate,
                customer: customer,
                channel: channel,
                nature: nature,
                isReconciled: isReconciled,
                recurringKey: recurringKey
            )
            context.insert(entry)
        }
    }
}

extension LedgerEntry {
    var snapshot: EntrySnapshot {
        EntrySnapshot(
            amount: amount,
            isExpense: isExpense,
            category: category,
            note: note,
            date: date,
            isSettled: isSettled,
            dueDate: dueDate,
            customer: customer,
            channel: channel,
            nature: nature,
            isReconciled: isReconciled,
            recurringKey: recurringKey
        )
    }
}

struct DeliverySnapshot {
    let guestName: String
    let phone: String
    let address: String
    let items: String
    let amount: Double
    let orderedAt: Date
    let expectedAt: Date?
    let deliveredAt: Date?
    let feedback: String
    let createdAt: Date

    @discardableResult
    func restore(in context: ModelContext) -> Bool {
        let delivery = Delivery(
            guestName: guestName,
            phone: phone,
            address: address,
            items: items,
            amount: amount,
            orderedAt: orderedAt,
            expectedAt: expectedAt,
            deliveredAt: deliveredAt,
            feedback: feedback,
            createdAt: createdAt
        )
        return SaveHelper.transaction(context, "撤销删除") { context.insert(delivery) }
    }
}

extension Delivery {
    var snapshot: DeliverySnapshot {
        DeliverySnapshot(
            guestName: guestName,
            phone: phone,
            address: address,
            items: items,
            amount: amount,
            orderedAt: orderedAt,
            expectedAt: expectedAt,
            deliveredAt: deliveredAt,
            feedback: feedback,
            createdAt: createdAt
        )
    }
}

struct MemoSnapshot {
    let title: String
    let content: String
    let isPinned: Bool
    let createdAt: Date
    let updatedAt: Date

    @discardableResult
    func restore(in context: ModelContext) -> Bool {
        let memo = Memo(title: title, content: content, isPinned: isPinned, createdAt: createdAt)
        memo.updatedAt = updatedAt
        return SaveHelper.transaction(context, "撤销删除") { context.insert(memo) }
    }
}

extension Memo {
    var snapshot: MemoSnapshot {
        MemoSnapshot(
            title: title,
            content: content,
            isPinned: isPinned,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

@MainActor
enum Settlement {
    static func mark(_ entry: LedgerEntry, in context: ModelContext,
                     restored: @escaping () -> Void = {}) -> UndoBanner? {
        guard !entry.isDeleted, !entry.isExpense, !entry.isSettled,
              SaveHelper.transaction(context, "标记已收", change: { entry.isSettled = true }) else { return nil }
        let id = entry.persistentModelID
        let after = EditApplier.snapshot(of: entry)
        return UndoBanner(message: "已标记为已收") {
            guard entry.modelContext === context, !entry.isDeleted, entry.persistentModelID == id,
                  !entry.isExpense, entry.isSettled else { return true }
            guard EditApplier.snapshot(of: entry) == after else { return false }
            guard SaveHelper.transaction(context, "撤销已收", change: { entry.isSettled = false }) else { return false }
            restored()
            return true
        }
    }
}
