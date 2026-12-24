import Foundation
import SwiftData
import UIKit

// MARK: - 保存的唯一出口

/// 全项目保存都走这里：成功返回 true，失败返回 false **并弹一句人话**。
/// 以前 49 处 `try? context.save()` 把错误吞掉了——写盘失败时界面照旧关掉，
/// 用户以为记上了，其实一个字都没落进去。现在失败会留在原地，内容都还在。
///
/// 调用方拿到 false 时该做的事：
/// - 编辑页：**不要 dismiss**、不要清空输入，让人改完再按一次；
/// - 列表页手势：可以照常收动画，但要先把刚插进去的对象撤掉（或等用户重试）。
enum SaveHelper {
    /// 保存；失败弹提示。返回是否成功。
    @discardableResult
    static func save(_ context: ModelContext, _ what: String = "这次改动") -> Bool {
        do {
            try context.save()
            return true
        } catch {
            report(what: what, error: error)
            return false
        }
    }

    /// 独立编辑/破坏性操作先确认共享上下文干净；失败只回滚这一轮，避免误伤别处编辑。
    @discardableResult
    static func transaction(_ context: ModelContext, _ what: String, change: () -> Void) -> Bool {
        guard !context.hasChanges else {
            AlertPresenter.present(title: "还有未保存的改动", message: "请先完成或取消当前编辑，再执行\(what)。")
            return false
        }
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        change()
        do {
            try context.save()
            return true
        } catch {
            // SwiftData rollback 不清已插入对象在既有对象上的反向关系（如客户名下账目），
            // 残留的失效对象会让重试保存校验失败；回滚后显式删除本批插入并落盘清理。
            for model in context.insertedModelsArray {
                if let entry = model as? LedgerEntry { entry.customer = nil }
                if let customer = model as? Customer { customer.entries = [] }
            }
            context.rollback()
            AlertPresenter.present(title: "操作未完成", message: "\(what)未生效，原数据已保留。\n\(error.localizedDescription)")
            return false
        }
    }

    /// 待办状态先写盘，失败只恢复本次改动，再决定是否触发提醒与成功反馈。
    @discardableResult
    static func setDone(_ todo: TodoItem, to done: Bool, in context: ModelContext) -> Bool {
        let oldDone = todo.isDone
        let oldCompleted = todo.completedAt
        todo.isDone = done
        todo.completedAt = done ? .now : nil
        guard save(context, done ? "完成待办" : "取消完成") else {
            todo.isDone = oldDone
            todo.completedAt = oldCompleted
            return false
        }
        if done { Reminders.cancel(for: todo) }
        else if todo.reminderDate != nil { Reminders.schedule(for: todo) }
        return true
    }

    /// 一批插入/修改的事务核心（AI 确认卡 saveAll 与自检共用同一条路径）：
    /// 入口拒绝脏上下文（回滚只撤这一批，不误伤别处编辑）；提交失败整批 rollback，
    /// 调用方重试时不会把上一批重复插入。`commit` 仅自检注入失败用，生产走真实 save。
    @discardableResult
    static func batch(
        _ context: ModelContext,
        _ what: String,
        commit: (ModelContext) throws -> Void = { try $0.save() },
        change: () -> Void
    ) -> Bool {
        guard !context.hasChanges else {
            AlertPresenter.present(title: "暂时无法记账", message: "还有未保存的改动，请完成后重试。")
            return false
        }
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        change()
        do {
            try commit(context)
            return true
        } catch {
            // SwiftData rollback 不清已插入对象在既有对象上的反向关系（如客户名下账目），
            // 残留的失效对象会让重试保存校验失败；回滚后显式删除本批插入并落盘清理。
            for model in context.insertedModelsArray {
                if let entry = model as? LedgerEntry { entry.customer = nil }
                if let customer = model as? Customer { customer.entries = [] }
            }
            context.rollback()
            report(what: what, error: error)
            return false
        }
    }

    /// 一批写入（备份恢复、周期记账）用：失败先回滚上下文，再把错误抛给调用方
    static func commit(_ context: ModelContext) throws {
        do {
            try context.save()
        } catch {
            // SwiftData rollback 不清已插入对象在既有对象上的反向关系（如客户名下账目），
            // 残留的失效对象会让重试保存校验失败；回滚后显式删除本批插入并落盘清理。
            for model in context.insertedModelsArray {
                if let entry = model as? LedgerEntry { entry.customer = nil }
                if let customer = model as? Customer { customer.entries = [] }
            }
            context.rollback()
            throw error
        }
    }

    static func report(what: String, error: Error) {
        AlertPresenter.present(
            title: "没能保存",
            message: "\(what)没写进账本：\(error.localizedDescription)\n请检查当前页面后重试。"
        )
    }
}

// MARK: - 唯一的提示出口

/// 用 UIKit 的 alert，从**当前最上层**的弹层里弹出来。
/// SwiftUI 的 `.alert` 挂在页面下面，sheet 一盖就弹不出来；
/// 而保存失败十有八九正好发生在 sheet（记一笔、待办、配送、客户…）里。
///
/// **启动期不弹**：冷启动头几秒里 UIAlertController 会压在开屏淡出、发牌、底栏淡入
/// 这几段转场上，呈现方还没收拾完，头几帧说没就没（和 sheet 撞转场是同一类死法）。
/// 这几秒里进来的提示先排队，安静下来再**一条一条**弹：上一条收掉才弹下一条，不丢、不叠。
enum AlertPresenter {
    /// 启动安静期：`markLaunch()` 记下起点，这之后 quietPeriod 秒内不弹
    private static let quietPeriod: TimeInterval = 4
    private static var launchedAt = Date.distantPast
    /// 攒着还没弹的提示。按「标题 + 正文」去重（不能按标题：保存失败全叫「没能保存」，
    /// 只按标题去重会把后面真正失败的几条默丢）。不封条数：攒下的每一条都要露面。
    private static var pending: [Pending] = []
    /// 已经有一条串行出口在跑：后来的只管入队，不再各排一条
    private static var draining = false

    private struct Pending {
        let title: String
        let message: String
        let actionTitle: String
        /// 去重用的指纹
        var key: String { title + "\u{1}" + message }
    }

    /// App 启动时叫一次，安静期从这一刻算
    static func markLaunch() {
        launchedAt = Date()
    }

    static func present(title: String, message: String, actionTitle: String = "知道了") {
        // 从非主线程/后台队列调进来也一样安全：切回主线程再弹
        Task { @MainActor in
            let item = Pending(title: title, message: message, actionTitle: actionTitle)
            guard !pending.contains(where: { $0.key == item.key }) else { return }
            pending.append(item)
            await drain()
        }
    }

    /// 串行出口：安静期先等过去，然后一条一条弹，**上一条真的收掉再弹下一条**。
    /// （以前是一次循环里连着 present 三条：第一条还在转场，后两条被 UIKit 丢掉，
    /// 用户只看到一条，剩下那几次写盘失败就没人知道了。）
    @MainActor
    private static func drain() async {
        guard !draining else { return }
        draining = true

        let remaining = quietPeriod - Date().timeIntervalSince(launchedAt)
        if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }

        while !pending.isEmpty {
            let item = pending.removeFirst()
            let delivered = await presentOne(item)
            guard delivered else {
                // 这一下弹不出去（没窗口、或上面还压着一层 alert）：放回队头，20 秒后再试，不丢
                pending.insert(item, at: 0)
                break
            }
        }
        draining = false

        if !pending.isEmpty {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(20))
                await drain()
            }
        }
    }

    /// 弹一条并等它收掉。返回 true = 已经处理完（弹过并收掉，或本身就是同一条）；
    /// false = 这一下弹不出去，请词后再试。
    @MainActor
    private static func presentOne(_ item: Pending) async -> Bool {
        // 已经有一层 alert 正开着（系统权限提示、或上一轮留下的）：先等它收掉，最多 20 秒
        var blocking = 0
        while let top = topViewController(), top is UIAlertController, blocking < 40 {
            try? await Task.sleep(for: .milliseconds(500))
            blocking += 1
        }
        if let top = topViewController(), top is UIAlertController { return false }
        guard let top = topViewController() else { return false }

        let alert = UIAlertController(title: item.title, message: item.message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: item.actionTitle, style: .cancel))
        top.present(alert, animated: true)

        // 先等它真的上去（present 是异步转场，约 0.3 秒）
        var appeared = 0
        while !(top.presentedViewController is UIAlertController), appeared < 20 {
            try? await Task.sleep(for: .milliseconds(100))
            appeared += 1
        }

        // 再等用户点掉：它还在最上层就继续等，最多 2 分钟
        var waited = 0
        while let current = topViewController(), current is UIAlertController, waited < 240 {
            try? await Task.sleep(for: .milliseconds(500))
            waited += 1
        }
        return true
    }

    @MainActor
    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive }
            ?? scenes.first { $0.activationState == .foregroundInactive }
            ?? scenes.first
        guard let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first,
              var top = window.rootViewController else { return nil }

        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}
