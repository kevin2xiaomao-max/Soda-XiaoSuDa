import Foundation
import SwiftData

// MARK: - P4-1：旧库客户编号回填（轻量迁移后的一次性补写）

/// `Customer.uid` 是可选属性，旧库升级时 SwiftData 轻量迁移会把它补成 nil。
/// 启动建完库之后跑这里：凡是空编号的客户补一个 UUID 并**一次落盘**。
/// - 第二次启动再跑：没有空编号的客户，一条不写（回填数量 0），编号不变；
/// - 写盘失败：rollback，编号回到空、原有数据一条不动，下次启动再试。
enum CustomerMigration {
    struct Outcome {
        var backfilled: Int = 0
        var failure: Error?
    }

    /// 不要在主线程之外调。`injectFailure` 仅自检用。
    @MainActor
    @discardableResult
    static func backfill(context: ModelContext, injectFailure: Bool = false) -> Outcome {
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }

        do {
            let customers = try context.fetch(FetchDescriptor<Customer>())
            var changed = 0
            for customer in customers {
                let current = customer.uid?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if current.isEmpty {
                    customer.uid = UUID().uuidString
                    changed += 1
                }
            }
            guard changed > 0 else { return Outcome(backfilled: 0) }
            if injectFailure { throw BackupFault.injected(.save) }
            try context.save()
            return Outcome(backfilled: changed)
        } catch {
            context.rollback()
            return Outcome(backfilled: 0, failure: error)
        }
    }
}
