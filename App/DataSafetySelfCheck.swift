import Foundation
import SwiftData
import UIKit
import UserNotifications

// MARK: - P4 数据安全自检（只在 -p4-tests 启动参数下运行）
//
// 全部用**内存库**（isStoredInMemoryOnly: true）：不碰真实账本、不删重建真实数据库。
// 测试精度（P4 收官补充）：
// - 金额一律按 Double 位模式（bitPattern）逐位比较，不做字符串四舍五入；
// - 日期一律按 Date 的 timeIntervalSinceReferenceDate 位模式逐位比较，不做毫秒字符串截断；
// - 失败分类：BackupFault 属于「注入异常」，其它错误属于「真实持久化失败」，两者分开计数与输出；
// - 无法模拟的真实持久化失败（磁盘满 / 只读库）标 NOT RUN，不计入 PASS；
// - 没有任何固定 PASS：每一条都需要真实执行断言；提醒测试用隔离桩后端，不触碰系统通知中心；
// - CSV 复制测试注入 StubPasteboardBackend：全程不读取、不覆盖、不清空用户真实 UIPasteboard。
//
// 覆盖：
// 1. 旧库客户 UUID 回填 + 注入失败回滚 + 重启不变（新 context 读取）；
// 2. v6 导出 → 新库（冷启动）恢复 → 全字段逐位对比；同名客户按 UUID 分别恢复；
// 3. 恢复五阶段故障注入（清空 / 写客户 / 写账目 / 写其余 / 落盘）→ 原数据逐位不变；
// 4. v1–v5 兼容、旧同名歧义拒绝、重复客户编号 / 悬空 customerID 报错；
// 5. 清空事务注入失败原数据不变 + 成功后清空为 0 条；
// 6. CSV 隐藏金额：预览文本 / 复制内容（Stub 剪贴板）/ 文件内容 / 预览期间切换隐藏无明文残留；
// 7. 提醒隔离测试：仅撤 todo- 前缀、清空失败不撤提醒、清空成功撤提醒、恢复重排（授权/拒绝）。

@MainActor
enum DataSafetySelfCheck {

    private struct Result {
        let name: String
        let passed: Bool
        let detail: String
    }

    private struct NotRun {
        let name: String
        let detail: String
    }

    /// 无法在当前环境模拟的路径：只列 NOT RUN，不计入 PASS
    private static let notRunNotes: [NotRun] = [
        NotRun(
            name: "真实持久化失败(磁盘满/只读库)",
            detail: "沙盒内无法可靠制造真实写盘失败；自检只验证注入异常与回滚，真实失败路径未模拟"
        ),
        NotRun(
            name: "系统通知中心待挂请求",
            detail: "自检用隔离桩后端，不触碰真实 UNUserNotificationCenter；真机通知撤除实观察未运行"
        ),
        NotRun(
            name: "真实旧库失败回滚",
            detail: "内存库构造旧行并注入失败；真机真实账本不注入、不删库"
        )
    ]

    static func run() {
        Task { @MainActor in
            var results: [Result] = []
            results.append(migrationBackfill())
            results.append(exportRestoreColdStartSameName())
            results.append(contentsOf: faultInjectionStages())
            results.append(contentsOf: legacyAndValidation())
            results.append(wipeTransaction())
            results.append(contentsOf: csvIsolated())
            results.append(contentsOf: await reminderIsolation())
            results.append(contentsOf: p1BackupSemantics())
            results.append(contentsOf: historicalRegressions())

            for item in results {
                print("[P4] \(item.passed ? "PASS" : "FAIL") · \(item.name) · \(item.detail)")
            }
            for note in notRunNotes {
                print("[P4] NOT RUN · \(note.name) · \(note.detail)")
            }
            print("[P4] 合计 PASS \(results.filter(\.passed).count)/\(results.count) · NOT RUN \(notRunNotes.count)（不计入）")
        }
    }

    // MARK: 脚手架

    /// 自检期间把内存容器都留在手里：上下文本身不保证强持有容器，提前释放会触发 SwiftData 内部崩溃
    private static var retainedContainers: [ModelContainer] = []

    private static func makeStore() -> (ModelContainer, ModelContext) {
        let schema = Schema([
            Customer.self,
            LedgerEntry.self,
            TodoItem.self,
            Memo.self,
            RecurringRule.self,
            Delivery.self,
            ExpiryItem.self
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        // 内存配置在测试里失败直接崩出来，不能静默跳过
        let container = try! ModelContainer(for: schema, configurations: config)
        retainedContainers.append(container)
        return (container, container.mainContext)
    }

    /// 金额：Double 位模式（逐位精确，不做 %.4f 之类的舍入）
    private static func bits(_ value: Double) -> String {
        String(value.bitPattern, radix: 16)
    }

    /// 日期：Date.timeIntervalSinceReferenceDate 的位模式（逐位精确，不做毫秒字符串截断）
    private static func bits(_ date: Date?) -> String {
        guard let date else { return "-" }
        return String(date.timeIntervalSinceReferenceDate.bitPattern, radix: 16)
    }

    private static func bits(_ date: Date) -> String { bits(Optional(date)) }

    private static let baseTime = Date(timeIntervalSince1970: 1_760_000_000)

    /// 整秒与二进制精确小数（.125 / .25 / .5 / .75），毫秒级 ISO 往返能原样回来
    private static func at(_ offset: TimeInterval) -> Date {
        baseTime.addingTimeInterval(offset)
    }

    /// 自检专用查询：失败返回 nil（与「查到 0 条」严格区分），
    /// 调用方必须把 nil 判 FAIL，禁止当空数组继续（P0：自检不得误报 PASS）。
    private static func fetchAll<T: PersistentModel>(
        _ context: ModelContext, _ type: T.Type
    ) -> [T]? {
        do { return try context.fetch(FetchDescriptor<T>()) } catch { return nil }
    }

    /// 指纹/导出查询失败时用的唯一标记：每次调用都不同，
    /// 保证任何一边查询失败时对比必然不等、空库判定必然为假。
    private static var fetchErrorCounter = 0
    private static func fetchErrorMarker(_ what: String) -> String {
        fetchErrorCounter += 1
        return "ERROR#\(fetchErrorCounter) 自检查询失败：\(what)"
    }

    /// 全字段指纹：七张表、每一个持久化字段（含 uid / phone / customerID 关系 / updatedAt）。
    /// 金额与日期按位模式输出，任何一位不同都会体现在差分里。
    private static func fingerprint(_ context: ModelContext) -> [String] {
        var lines: [String] = []

        guard let customers = fetchAll(context, Customer.self) else { return [fetchErrorMarker("Customer")] }
        for c in customers {
            lines.append([
                "C",
                c.uid ?? "",
                c.name,
                c.term,
                c.phone ?? "",
                bits(c.createdAt)
            ].joined(separator: "|"))
        }

        guard let entries = fetchAll(context, LedgerEntry.self) else { return [fetchErrorMarker("LedgerEntry")] }
        for e in entries {
            lines.append([
                "E",
                bits(e.amount),
                e.isExpense ? "1" : "0",
                e.category,
                e.note,
                bits(e.date),
                e.isSettled ? "1" : "0",
                bits(e.dueDate),
                e.customer?.uid ?? "",
                e.channel,
                e.nature,
                e.isReconciled ? "1" : "0",
                e.recurringKey ?? ""
            ].joined(separator: "|"))
        }

        guard let todos = fetchAll(context, TodoItem.self) else { return [fetchErrorMarker("TodoItem")] }
        for t in todos {
            lines.append([
                "T",
                t.title,
                t.detail,
                t.isDone ? "1" : "0",
                bits(t.dueDate),
                bits(t.createdAt),
                bits(t.reminderDate),
                bits(t.completedAt)
            ].joined(separator: "|"))
        }

        guard let memos = fetchAll(context, Memo.self) else { return [fetchErrorMarker("Memo")] }
        for m in memos {
            lines.append([
                "M",
                m.title,
                m.content,
                m.isPinned ? "1" : "0",
                bits(m.createdAt),
                bits(m.updatedAt)
            ].joined(separator: "|"))
        }

        guard let rules = fetchAll(context, RecurringRule.self) else { return [fetchErrorMarker("RecurringRule")] }
        for r in rules {
            lines.append([
                "R",
                r.title,
                bits(r.amount),
                r.isExpense ? "1" : "0",
                r.category,
                "\(r.dayOfMonth)",
                r.lastRunKey,
                r.uid ?? "",
                bits(r.createdAt)
            ].joined(separator: "|"))
        }

        guard let deliveries = fetchAll(context, Delivery.self) else { return [fetchErrorMarker("Delivery")] }
        for d in deliveries {
            lines.append([
                "D",
                d.guestName,
                d.phone,
                d.address,
                d.items,
                bits(d.amount),
                bits(d.orderedAt),
                bits(d.expectedAt),
                bits(d.deliveredAt),
                d.feedback,
                bits(d.createdAt)
            ].joined(separator: "|"))
        }

        guard let expiries = fetchAll(context, ExpiryItem.self) else { return [fetchErrorMarker("ExpiryItem")] }
        for x in expiries {
            lines.append([
                "X",
                x.name,
                bits(x.expiresAt),
                x.isHandled ? "1" : "0",
                bits(x.handledAt),
                bits(x.createdAt)
            ].joined(separator: "|"))
        }

        return lines.sorted()
    }

    private static func firstDifference(_ lhs: [String], _ rhs: [String]) -> String? {
        if lhs == rhs { return nil }
        let maxCount = max(lhs.count, rhs.count)
        for index in 0..<maxCount {
            let l = index < lhs.count ? lhs[index] : "<缺>"
            let r = index < rhs.count ? rhs[index] : "<缺>"
            if l != r { return "第 \(index + 1) 行：原「\(l)」≠ 新「\(r)」" }
        }
        return "长度不同"
    }

    private static func exportText(_ context: ModelContext) -> String? {
        guard let entries = fetchAll(context, LedgerEntry.self) else { return nil }
        guard let customers = fetchAll(context, Customer.self) else { return nil }
        guard let todos = fetchAll(context, TodoItem.self) else { return nil }
        guard let memos = fetchAll(context, Memo.self) else { return nil }
        guard let rules = fetchAll(context, RecurringRule.self) else { return nil }
        guard let deliveries = fetchAll(context, Delivery.self) else { return nil }
        guard let expiries = fetchAll(context, ExpiryItem.self) else { return nil }
        return Backup.json(
            entries: entries,
            customers: customers,
            todos: todos,
            memos: memos,
            rules: rules,
            deliveries: deliveries,
            expiries: expiries,
            assistantReminders: [
                BackupSnapshot.ReminderRow(
                    id: "11111111-1111-1111-1111-111111111111",
                    title: "自检提醒", fireAt: at(500), createdAt: at(400)
                )
            ],
            countdowns: [
                BackupSnapshot.CountdownRow(
                    id: "22222222-2222-2222-2222-222222222222",
                    title: "自检倒数日", date: at(600), repeatYearly: true, remind: false
                )
            ]
        )
    }

    // MARK: 失败分类（注入异常 vs 真实持久化失败）

    private enum FailureKind {
        case injected(BackupStage)
        case real
    }

    private static func classify(_ error: Error) -> FailureKind {
        if let fault = error as? BackupFault {
            switch fault {
            case .injected(let stage): return .injected(stage)
            }
        }
        return .real
    }

    // MARK: 一份各字段齐全的样本（日期含二进制精确小数，确保毫秒级导出能原样回来）

    @discardableResult
    private static func populateSample(_ context: ModelContext) -> [Customer] {
        let first = Customer(
            name: "同名便利店",
            term: "月结",
            phone: "13800000001",
            createdAt: at(0.5),
            uid: "uid-same-A"
        )
        let second = Customer(
            name: "同名便利店",
            term: "现结",
            phone: "13800000002",
            createdAt: at(2.25),
            uid: "uid-same-B"
        )
        let third = Customer(
            name: "独一份小卖部",
            term: "周结",
            phone: nil,
            createdAt: at(3),
            uid: "uid-single"
        )
        [first, second, third].forEach(context.insert)

        let entryA = LedgerEntry(
            amount: 123.45,
            isExpense: false,
            category: "货款",
            note: "A 的账",
            date: at(10.5),
            isSettled: false,
            dueDate: at(20.25),
            customer: first,
            channel: "微信",
            nature: "",
            isReconciled: true,
            recurringKey: "rule-1|2026-01"
        )
        let entryB = LedgerEntry(
            amount: 234.56,
            isExpense: false,
            category: "货款",
            note: "B 的账",
            date: at(11),
            isSettled: true,
            dueDate: nil,
            customer: second,
            channel: "现金",
            nature: "",
            isReconciled: false,
            recurringKey: nil
        )
        let entryC = LedgerEntry(
            amount: 987.65,
            isExpense: true,
            category: "进货",
            note: "散客支出",
            date: at(12.125),
            isSettled: true,
            dueDate: nil,
            customer: nil,
            channel: "支付宝",
            nature: "成本",
            isReconciled: true,
            recurringKey: nil
        )
        // 0.1 + 0.2 不是二进制精确数：能原样往返才说明金额是 Double 逐位保留，不是字符串凑出来的
        let entryFloat = LedgerEntry(
            amount: 0.1 + 0.2,
            isExpense: false,
            category: "货款",
            note: "浮点精度账",
            date: at(12.5),
            isSettled: true,
            dueDate: nil,
            customer: third,
            channel: "微信"
        )
        [entryA, entryB, entryC, entryFloat].forEach(context.insert)

        context.insert(
            TodoItem(
                title: "对账",
                detail: "带送货单",
                isDone: true,
                dueDate: at(30.5),
                createdAt: at(4.75),
                reminderDate: at(40.25),
                completedAt: at(41.5)
            )
        )
        context.insert(
            Memo(
                title: "老周走微信",
                content: "别再记现金",
                isPinned: true,
                createdAt: at(5.5),
                updatedAt: at(55.25)
            )
        )
        context.insert(
            RecurringRule(
                title: "门店房租",
                amount: 2800,
                isExpense: true,
                category: "房租",
                dayOfMonth: 1,
                lastRunKey: "2026-01",
                createdAt: at(6.25),
                uid: "rule-1"
            )
        )
        context.insert(
            Delivery(
                guestName: "王姐",
                phone: "13900000003",
                address: "老街 12 号",
                items: "矿泉水 2 箱",
                amount: 96,
                orderedAt: at(7.5),
                expectedAt: at(70.25),
                deliveredAt: at(71.5),
                feedback: "签收",
                createdAt: at(8.125)
            )
        )
        context.insert(
            ExpiryItem(
                name: "鲜牛奶 12 盒",
                expiresAt: at(80.125),
                isHandled: true,
                handledAt: at(81.25),
                createdAt: at(9)
            )
        )
        return [first, second, third]
    }

    // MARK: 1. 迁移回填（含注入失败回滚 / 重启不变）

    private static func migrationBackfill() -> Result {
        let (container, context) = makeStore()
        let legacy = Customer(name: "旧库客户", term: "半月结", phone: "13800001111", createdAt: at(0))
        legacy.uid = nil   // 模拟轻量迁移后的旧行
        context.insert(legacy)
        context.insert(
            LedgerEntry(
                amount: 500,
                isExpense: false,
                category: "货款",
                note: "旧账",
                date: at(1),
                customer: legacy
            )
        )
        do { try context.save() } catch {
            return Result(name: "迁移回填", passed: false, detail: "基线保存失败：\(error)")
        }
        let baseline = fingerprint(context)

        // 1a. 注入写盘异常：rollback，原数据与空编号都不变
        let failed = CustomerMigration.backfill(context: context, injectFailure: true)
        let injectedFail: Bool
        let realFail: Bool
        if let error = failed.failure {
            switch classify(error) {
            case .injected(let stage): injectedFail = stage == .save
            case .real: injectedFail = false
            }
            realFail = !injectedFail
        } else {
            injectedFail = false
            realFail = false
        }
        let contextAfterFail = ModelContext(container)
        let afterFailFP = fingerprint(contextAfterFail)
        let customersAfterFail = fetchAll(contextAfterFail, Customer.self)
        let stillEmpty = customersAfterFail?.allSatisfy {
            ($0.uid ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        } ?? false
        let failOK = injectedFail && !realFail
            && failed.backfilled == 0
            && stillEmpty
            && afterFailFP == baseline

        // 1b. 正常回填：补 1 条并真实落盘（同时证明注入异常之后的存储是健康的）
        let contextForBackfill = ModelContext(container)
        let ok = CustomerMigration.backfill(context: contextForBackfill)
        let contextReboot = ModelContext(container)
        let rebooted = fetchAll(contextReboot, Customer.self) ?? []
        let uidAfter = rebooted.first?.uid ?? ""

        // 1c. 再跑一次（等价于再次启动）：0 条写入，编号不变
        let again = CustomerMigration.backfill(context: contextReboot)
        let contextReboot2 = ModelContext(container)
        let rebooted2 = fetchAll(contextReboot2, Customer.self) ?? []
        let uidReboot = rebooted2.first?.uid ?? ""

        let sameUID = !uidAfter.isEmpty && uidReboot == uidAfter
        let pass = failOK
            && ok.backfilled == 1
            && ok.failure == nil
            && sameUID
            && again.backfilled == 0
            && again.failure == nil

        return Result(
            name: "迁移回填(UUID/注入异常/重启不变)",
            passed: pass,
            detail: "注入异常=\(injectedFail) 真实失败=\(realFail) 回填=\(ok.backfilled) 重启后同编号=\(sameUID) 再跑写入=\(again.backfilled)"
        )
    }

    // MARK: 2. 导出 → 冷启动新库恢复 → 逐字段逐位对比（同名客户分别恢复）

    private static func exportRestoreColdStartSameName() -> Result {
        let (_, source) = makeStore()
        populateSample(source)
        do { try source.save() } catch {
            return Result(name: "导出恢复冷启动逐字段", passed: false, detail: "源保存失败：\(error)")
        }
        let sourceFP = fingerprint(source)

        guard let json = exportText(source),
              let data = json.data(using: .utf8) else {
            return Result(name: "导出恢复冷启动逐字段", passed: false, detail: "导出 JSON 为空")
        }

        // 版本统一常量：导出写的就是 currentVersion
        let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let payloadVersion = (root?["version"] as? NSNumber)?.intValue ?? -1

        do {
            let snapshot = try BackupFile.snapshot(from: data)
            let (_, fresh) = makeStore()
            try BackupFile.apply(snapshot, context: fresh, rescheduleReminders: false)
            let restoredFP = fingerprint(fresh)
            let diff = firstDifference(sourceFP, restoredFP)

            let restoredCustomersQ = fetchAll(fresh, Customer.self)
            let restoredEntriesQ = fetchAll(fresh, LedgerEntry.self)
            let restoredMemosQ = fetchAll(fresh, Memo.self)
            let restoredTodosQ = fetchAll(fresh, TodoItem.self)
            let fetchOK = restoredCustomersQ != nil && restoredEntriesQ != nil
                && restoredMemosQ != nil && restoredTodosQ != nil
            let restoredCustomers = restoredCustomersQ ?? []
            let restoredEntries = restoredEntriesQ ?? []
            let restoredMemos = restoredMemosQ ?? []
            let restoredTodos = restoredTodosQ ?? []
            let sameNameCount = restoredCustomers.filter { $0.name == "同名便利店" }.count
            let entryA = restoredEntries.first { $0.note == "A 的账" }
            let entryB = restoredEntries.first { $0.note == "B 的账" }
            let entryC = restoredEntries.first { $0.note == "散客支出" }
            let entryFloat = restoredEntries.first { $0.note == "浮点精度账" }

            let mapOK = entryA?.customer?.uid == "uid-same-A"
                && entryB?.customer?.uid == "uid-same-B"
                && entryFloat?.customer?.uid == "uid-single"
                && entryA?.customer?.phone == "13800000001"
                && entryB?.customer?.phone == "13800000002"

            // 金额：Double 逐位精确（含 0.1 + 0.2 这种二进制不精确数）
            let amountExact = entryA?.amount == 123.45
                && entryB?.amount == 234.56
                && entryC?.amount == 987.65
                && entryFloat?.amount == 0.1 + 0.2
                && entryC?.amount.bitPattern == Double(987.65).bitPattern

            // 日期：Date 逐位精确（含 .125 / .25 / .5 小数秒）
            let dateExact = entryA?.date == at(10.5)
                && entryA?.dueDate == at(20.25)
                && entryB?.date == at(11)
                && entryB?.dueDate == nil
                && entryC?.date == at(12.125)
                && restoredCustomers.first { $0.uid == "uid-same-A" }?.createdAt == at(0.5)
                && restoredCustomers.first { $0.uid == "uid-same-B" }?.createdAt == at(2.25)
                && restoredMemos.first?.createdAt == at(5.5)
                && restoredMemos.first?.updatedAt == at(55.25)

            let todo = restoredTodos.first
            let todoExact = todo?.createdAt == at(4.75)
                && todo?.dueDate == at(30.5)
                && todo?.reminderDate == at(40.25)
                && todo?.completedAt == at(41.5)

            let memoOK = restoredMemos.first.map { $0.updatedAt == at(55.25) } ?? false

            let pass = fetchOK && payloadVersion == BackupFile.currentVersion
                && snapshot.version == BackupFile.currentVersion
                && diff == nil
                && sameNameCount == 2
                && mapOK
                && amountExact
                && dateExact
                && todoExact
                && memoOK

            return Result(
                name: "导出恢复冷启动逐字段(精确Double/日期)",
                passed: pass,
                detail: "版本=\(payloadVersion)/\(BackupFile.currentVersion) 同名分别恢复=\(sameNameCount == 2 && mapOK) 金额精确=\(amountExact) 日期精确=\(dateExact) 待办日期精确=\(todoExact) Memo.updatedAt=\(memoOK) 逐字段差异=\(diff ?? "无")"
            )
        } catch {
            return Result(name: "导出恢复冷启动逐字段(精确Double/日期)", passed: false, detail: "解析/恢复失败：\(error.localizedDescription)")
        }
    }

    // MARK: 3. 五阶段故障注入（区分注入异常与真实持久化失败）

    private static func faultInjectionStages() -> [Result] {
        let (_, context) = makeStore()
        populateSample(context)
        do { try context.save() } catch {
            return [Result(name: "五阶段故障注入", passed: false, detail: "原库保存失败：\(error)")]
        }
        let originalFP = fingerprint(context)

        // 目标快照：另一份完全不同的数据（从另一只内存库导出）
        let (_, targetStore) = makeStore()
        let targetCustomer = Customer(name: "新客户", term: "现结", phone: "13700000009", createdAt: at(100), uid: "uid-new")
        targetStore.insert(targetCustomer)
        targetStore.insert(
            LedgerEntry(
                amount: 66.6,
                isExpense: false,
                category: "货款",
                note: "新账",
                date: at(101),
                customer: targetCustomer
            )
        )
        targetStore.insert(Memo(title: "新备忘", content: "新的", createdAt: at(102), updatedAt: at(103)))
        do { try targetStore.save() } catch {
            return [Result(name: "五阶段故障注入", passed: false, detail: "目标库保存失败：\(error)")]
        }
        guard let targetText = exportText(targetStore),
              let targetData = targetText.data(using: .utf8),
              let targetSnapshot = try? BackupFile.snapshot(from: targetData) else {
            return [Result(name: "五阶段故障注入", passed: false, detail: "目标快照生成失败")]
        }

        var results: [Result] = []
        for stage in BackupStage.allCases {
            var injectedStage: BackupStage?
            var realFailure = false
            do {
                try BackupFile.apply(
                    targetSnapshot,
                    context: context,
                    faultStage: stage,
                    rescheduleReminders: false
                )
            } catch {
                switch classify(error) {
                case .injected(let thrown): injectedStage = thrown
                case .real: realFailure = true
                }
            }
            let afterFP = fingerprint(context)
            let diff = firstDifference(originalFP, afterFP)
            // 半批残留检查：目标快照里独有的内容一条都不能留下
            let namesQ = fetchAll(context, Customer.self)?.map(\.name)
            let memosQ = fetchAll(context, Memo.self)?.map(\.title)
            let residue = namesQ == nil || memosQ == nil
                || (namesQ?.contains("新客户") ?? true) || (memosQ?.contains("新备忘") ?? true)
            let injected = injectedStage == stage
            let pass = injected && !realFailure && diff == nil && !residue
            results.append(
                Result(
                    name: "故障注入 · \(stage.rawValue)",
                    passed: pass,
                    detail: "注入异常=\(injected)(\(injectedStage?.rawValue ?? "无")) 真实持久化失败=\(realFailure) 差分=\(diff ?? "无") 残留=\(residue)"
                )
            )
        }

        // 连续五次注入异常后上下文仍能正常恢复（真实落盘健康，写进去）
        do {
            try BackupFile.apply(targetSnapshot, context: context, rescheduleReminders: false)
            let names = fetchAll(context, Customer.self)?.map(\.name)
            let pass = names == ["新客户"]
            results.append(
                Result(name: "故障注入后正常恢复", passed: pass, detail: "客户=\(names ?? ["查询失败"])")
            )
        } catch {
            results.append(
                Result(name: "故障注入后正常恢复", passed: false, detail: "恢复失败：\(error.localizedDescription)")
            )
        }

        return results
    }

    // MARK: 4. v1–v5 兼容 / 同名歧义 / 重复 / 悬空

    private static func jsonData(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }

    private static func minimalPayload(
        version: Int?,
        customers: [[String: Any]],
        entries: [[String: Any]],
        memos: [[String: Any]] = []
    ) -> [String: Any] {
        var root: [String: Any] = [
            "app": Soda.name,
            "customers": customers,
            "entries": entries,
            "memos": memos
        ]
        if let version { root["version"] = version }
        if version == 6 {
            for key in ["todos", "recurringRules", "deliveries", "expiries"] { root[key] = [Any]() }
        }
        return root
    }

    private static func legacyAndValidation() -> [Result] {
        var results: [Result] = []
        let dateString = "2026-03-14T09:41:00Z"
        let iso = ISO8601DateFormatter()
        let expectedDate = iso.date(from: dateString) ?? Date(timeIntervalSince1970: 0)

        // 4a. v1–v5 全部可读、可恢复、自动补 UUID；金额与日期精确
        var versionOK = true
        var versionDetail: [String] = []
        for version in 1...5 {
            let root = minimalPayload(
                version: version,
                customers: [[
                    "name": "老客",
                    "term": "月结",
                    "createdAt": dateString
                ]],
                entries: [[
                    "date": dateString,
                    "amount": 88.5,
                    "type": "income",
                    "category": "货款",
                    "customer": "老客",
                    "settled": true
                ]],
                memos: [[
                    "title": "旧备忘",
                    "content": "内容",
                    "pinned": false,
                    "createdAt": dateString
                ]]
            )
            do {
                let snapshot = try BackupFile.snapshot(from: jsonData(root))
                let (_, ctx) = makeStore()
                try BackupFile.apply(snapshot, context: ctx, rescheduleReminders: false)
                let customers = try ctx.fetch(FetchDescriptor<Customer>())
                let entries = try ctx.fetch(FetchDescriptor<LedgerEntry>())
                let memos = try ctx.fetch(FetchDescriptor<Memo>())
                let uidOK = customers.first?.uid?.isEmpty == false
                let linkOK = entries.first?.customer?.name == "老客"
                let amountOK = entries.first?.amount == 88.5
                let dateOK = entries.first?.date == expectedDate
                let memoOK = memos.first.map {
                    $0.updatedAt == $0.createdAt && $0.createdAt == expectedDate
                } ?? false
                let ok = snapshot.version == version && uidOK && linkOK && amountOK && dateOK && memoOK
                if !ok { versionOK = false }
                versionDetail.append("v\(version)=\(ok)")
            } catch {
                versionOK = false
                versionDetail.append("v\(version)=错(\(error.localizedDescription))")
            }
        }
        results.append(
            Result(name: "v1–v5 兼容(金额/日期精确)", passed: versionOK, detail: versionDetail.joined(separator: " "))
        )

        // 4b. 没写版本号按 v1
        do {
            let root = minimalPayload(
                version: nil,
                customers: [["name": "无名版客户"]],
                entries: [[
                    "date": dateString,
                    "amount": 10,
                    "type": "income",
                    "customer": "无名版客户"
                ]]
            )
            let snapshot = try BackupFile.snapshot(from: jsonData(root))
            results.append(Result(name: "无版本号当 v1", passed: snapshot.version == 1, detail: "version=\(snapshot.version)"))
        } catch {
            results.append(Result(name: "无版本号当 v1", passed: false, detail: "\(error.localizedDescription)"))
        }

        // 4c. 旧版同名歧义：删数据前拒绝（无 entries 也拒绝）
        do {
            let root = minimalPayload(
                version: 5,
                customers: [
                    ["name": "同名店", "createdAt": dateString],
                    ["name": "同名店", "createdAt": dateString]
                ],
                entries: [[
                    "date": dateString,
                    "amount": 20,
                    "type": "income",
                    "customer": "同名店"
                ]]
            )
            _ = try BackupFile.snapshot(from: jsonData(root))
            results.append(Result(name: "旧版同名歧义拒绝", passed: false, detail: "没有报错"))
        } catch let error as BackupFile.Failure {
            if case .ambiguousCustomerName = error {
                results.append(
                    Result(name: "旧版同名歧义拒绝", passed: true, detail: error.localizedDescription)
                )
            } else {
                results.append(Result(name: "旧版同名歧义拒绝", passed: false, detail: "报错类型不对：\(error)"))
            }
        } catch {
            results.append(Result(name: "旧版同名歧义拒绝", passed: false, detail: "\(error)"))
        }

        // 4d. v6 同名 + 两条账目各带 customerID：允许（恢复后分开），金额精确
        do {
            let root = minimalPayload(
                version: 6,
                customers: [
                    ["name": "同名店", "uid": "u-1", "createdAt": dateString],
                    ["name": "同名店", "uid": "u-2", "createdAt": dateString]
                ],
                entries: [
                    ["date": dateString, "amount": 20, "type": "income", "customer": "同名店", "customerID": "u-1"],
                    ["date": dateString, "amount": 30, "type": "income", "customer": "同名店", "customerID": "u-2"]
                ]
            )
            let snapshot = try BackupFile.snapshot(from: jsonData(root))
            let amountsOK = snapshot.entries.map(\.amount) == [20, 30]
            let datesOK = snapshot.entries.allSatisfy { $0.date == expectedDate }
            let pass = snapshot.customers.count == 2 && amountsOK && datesOK
            results.append(Result(name: "v6 同名按 ID 允许", passed: pass, detail: "客户 \(snapshot.customers.count) 位 金额精确=\(amountsOK) 日期精确=\(datesOK)"))
        } catch {
            results.append(Result(name: "v6 同名按 ID 允许", passed: false, detail: "\(error.localizedDescription)"))
        }

        // 4e. v6 同名但账目只写名字（无 customerID）：歧义拒绝
        do {
            let root = minimalPayload(
                version: 6,
                customers: [
                    ["name": "同名店", "uid": "u-1", "createdAt": dateString],
                    ["name": "同名店", "uid": "u-2", "createdAt": dateString]
                ],
                entries: [[
                    "date": dateString, "amount": 20, "type": "income", "customer": "同名店"
                ]]
            )
            _ = try BackupFile.snapshot(from: jsonData(root))
            results.append(Result(name: "v6 同名无 ID 拒绝", passed: false, detail: "没有报错"))
        } catch let error as BackupFile.Failure {
            if case .ambiguousCustomerName = error {
                results.append(Result(name: "v6 同名无 ID 拒绝", passed: true, detail: "同名歧义报错"))
            } else {
                results.append(Result(name: "v6 同名无 ID 拒绝", passed: false, detail: "报错类型不对：\(error)"))
            }
        } catch {
            results.append(Result(name: "v6 同名无 ID 拒绝", passed: false, detail: "\(error)"))
        }

        // 4f. 重复客户编号
        do {
            let root = minimalPayload(
                version: 6,
                customers: [
                    ["name": "甲", "uid": "dup", "createdAt": dateString],
                    ["name": "乙", "uid": "dup", "createdAt": dateString]
                ],
                entries: []
            )
            _ = try BackupFile.snapshot(from: jsonData(root))
            results.append(Result(name: "重复客户编号报错", passed: false, detail: "没有报错"))
        } catch let error as BackupFile.Failure {
            if case .duplicateCustomerID = error {
                results.append(Result(name: "重复客户编号报错", passed: true, detail: "重复编号报错"))
            } else {
                results.append(Result(name: "重复客户编号报错", passed: false, detail: "报错类型不对：\(error)"))
            }
        } catch {
            results.append(Result(name: "重复客户编号报错", passed: false, detail: "\(error)"))
        }

        // 4g. 悬空 customerID
        do {
            let root = minimalPayload(
                version: 6,
                customers: [["name": "甲", "uid": "u-1", "createdAt": dateString]],
                entries: [[
                    "date": dateString,
                    "amount": 20,
                    "type": "income",
                    "customer": "甲",
                    "customerID": "missing-id"
                ]]
            )
            _ = try BackupFile.snapshot(from: jsonData(root))
            results.append(Result(name: "悬空 customerID 报错", passed: false, detail: "没有报错"))
        } catch let error as BackupFile.Failure {
            if case .danglingCustomerID = error {
                results.append(Result(name: "悬空 customerID 报错", passed: true, detail: "悬空引用报错"))
            } else {
                results.append(Result(name: "悬空 customerID 报错", passed: false, detail: "报错类型不对：\(error)"))
            }
        } catch {
            results.append(Result(name: "悬空 customerID 报错", passed: false, detail: "\(error)"))
        }

        // 4h. 旧版未知名记散客（兼容行为保留）
        do {
            let root = minimalPayload(
                version: 5,
                customers: [["name": "老客", "createdAt": dateString]],
                entries: [[
                    "date": dateString,
                    "amount": 20,
                    "type": "income",
                    "customer": "不在册"
                ]]
            )
            let snapshot = try BackupFile.snapshot(from: jsonData(root))
            let (_, ctx) = makeStore()
            try BackupFile.apply(snapshot, context: ctx, rescheduleReminders: false)
            let entries = try ctx.fetch(FetchDescriptor<LedgerEntry>())
            let pass = snapshot.orphanEntryCount == 1
                && entries.first?.customer == nil
                && entries.first?.amount == 20
            results.append(Result(name: "旧版散客兼容", passed: pass, detail: "orphan=\(snapshot.orphanEntryCount) 客户=\(entries.first?.customer?.name ?? "散客")"))
        } catch {
            results.append(Result(name: "旧版散客兼容", passed: false, detail: "\(error)"))
        }

        return results
    }

    // MARK: 5. 清空事务（注入异常 vs 真实失败）

    private static func wipeTransaction() -> Result {
        let (_, context) = makeStore()
        populateSample(context)
        do { try context.save() } catch {
            return Result(name: "清空事务", passed: false, detail: "原库保存失败：\(error)")
        }
        let original = fingerprint(context)

        var injected = false
        var realFailure = false
        do {
            try BackupFile.wipe(context: context, injectFailure: true, rescheduleReminders: false)
        } catch {
            switch classify(error) {
            case .injected(let stage): injected = stage == .delete
            case .real: realFailure = true
            }
        }
        let afterFail = fingerprint(context)
        let failDiff = firstDifference(original, afterFail)
        let failOK = injected && !realFailure && failDiff == nil

        do {
            try BackupFile.wipe(context: context, rescheduleReminders: false)
        } catch {
            return Result(name: "清空事务", passed: false, detail: "正常清空失败：\(error)")
        }
        let emptyFP = fingerprint(context)
        let emptyOK = emptyFP.isEmpty
        let pass = failOK && emptyOK
        return Result(
            name: "清空事务(注入失败原样/成功清空)",
            passed: pass,
            detail: "注入异常=\(injected) 真实失败=\(realFailure) 差分=\(failDiff ?? "无") 成功后空库=\(emptyOK)"
        )
    }

    // MARK: 6. CSV：隐藏预览 / 复制 / 文件 / 预览期间切换隐藏

    private static let csvForbidden = ["1234.50", "88.80", "¥500", "88.8 元", "¥12", "1234.5", "88.8"]

    private static func csvEntries() -> (ModelContext, [LedgerEntry]) {
        let (_, context) = makeStore()
        let customer = Customer(name: "现金客户", term: "现结", phone: "13800002222")
        context.insert(customer)
        context.insert(
            LedgerEntry(
                amount: 1234.5,
                isExpense: false,
                category: "货款",
                note: "收定金 ¥500 与 2 箱",
                date: at(0),
                customer: customer
            )
        )
        context.insert(
            LedgerEntry(
                amount: 88.8,
                isExpense: true,
                category: "进货",
                note: "支出 88.8 元，尾款 ¥12",
                date: at(1),
                nature: "成本"
            )
        )
        let entries = fetchAll(context, LedgerEntry.self) ?? []
        return (context, entries)
    }

    /// 读文件原始字节：UTF-8 BOM 用字节核对（`String(contentsOf:)` 会把 BOM 自动吃掉）
    private static func readFile(_ url: URL?) -> (hasBOM: Bool, text: String) {
        guard let url, let data = try? Data(contentsOf: url) else { return (false, "") }
        let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
        let hasBOM = data.count >= 3 && Array(data.prefix(3)) == bom
        let body = hasBOM ? data.dropFirst(3) : data
        return (hasBOM, String(decoding: body, as: UTF8.self))
    }

    /// 隔离剪贴板后端：只在本进程内存里存一份文本。
    /// 自检所有写入 / 读回都在这里完成，用户真实 `UIPasteboard` 零读写。
    @MainActor
    private final class StubPasteboardBackend: PasteboardBackend {
        private(set) var writes: [String] = []
        private(set) var reads = 0
        private var stored: String?

        func write(_ text: String) {
            stored = text
            writes.append(text)
        }

        func read() -> String? {
            reads += 1
            return stored
        }
    }

    @MainActor
    private static func csvIsolated() -> [Result] {
        var results: [Result] = []
        let (_, entries) = csvEntries()

        let hiddenCSV = Backup.csv(entries: entries, maskAmounts: true)
        let visibleCSV = Backup.csv(entries: entries, maskAmounts: false)

        // 6a. 隐藏文本本身不泄露
        let hiddenNoPlain = !csvForbidden.contains { hiddenCSV.contains($0) }
        let hiddenHasMask = hiddenCSV.contains(Privacy.mask)
        let visibleHasAmount = visibleCSV.contains("1234.50")
            && visibleCSV.contains("¥500")
            && visibleCSV.contains("88.80")
        let rowsSame = hiddenCSV.split(separator: "\n").count == visibleCSV.split(separator: "\n").count
        results.append(
            Result(
                name: "CSV 隐藏不绕过",
                passed: hiddenNoPlain && hiddenHasMask && visibleHasAmount && rowsSame,
                detail: "遮罩=\(hiddenHasMask) 无明文金额=\(hiddenNoPlain) 明文档正常=\(visibleHasAmount) 行数一致=\(rowsSame)"
            )
        )

        // 6b. 复制内容：走预览页同一个复制入口（注入隔离桩后端），读回逐字核对。
        // 全程只碰 StubPasteboardBackend 的内存槽，不读写用户真实剪贴板
        let pasteStub = StubPasteboardBackend()
        Backup.copyToPasteboard(visibleCSV, backend: pasteStub)
        let pastedVisible = pasteStub.read() ?? ""
        Backup.copyToPasteboard(hiddenCSV, backend: pasteStub)
        let pastedHidden = pasteStub.read() ?? ""
        let visibleCopyOK = pastedVisible == visibleCSV
        let hiddenCopyOK = pastedHidden == hiddenCSV
        let copyNoPlain = !csvForbidden.contains { pastedHidden.contains($0) }
        let stubWritesOK = pasteStub.writes.count == 2
        results.append(
            Result(
                name: "CSV 复制内容(Stub 剪贴板隔离)",
                passed: visibleCopyOK && hiddenCopyOK && copyNoPlain && stubWritesOK,
                detail: "明文档一致=\(visibleCopyOK) 隐藏档一致=\(hiddenCopyOK) 无明文残留=\(copyNoPlain) 写入=\(pasteStub.writes.count) 读回=\(pasteStub.reads)"
            )
        )

        // 6c. 文件内容：走预览页同一个写文件入口，读回逐字核对（CSV 带 BOM）
        let hiddenName = "P4-SelfCheck-hidden.csv"
        let hiddenURL = Backup.writePreviewFile(text: hiddenCSV, named: hiddenName)
        let hiddenFile = readFile(hiddenURL)
        let hiddenFileText = hiddenFile.text
        let hasBOM = hiddenFile.hasBOM
        let fileBody = hiddenFileText
        let fileOK = hiddenURL != nil && hasBOM && fileBody == hiddenCSV
        let fileNoPlain = !csvForbidden.contains { hiddenFileText.contains($0) }
        if let hiddenURL { try? FileManager.default.removeItem(at: hiddenURL) }
        results.append(
            Result(
                name: "CSV 文件内容(临时文件)",
                passed: fileOK && fileNoPlain,
                detail: "落盘=\(hiddenURL != nil) BOM=\(hasBOM) 内容一致=\(fileBody == hiddenCSV) 无明文残留=\(fileNoPlain)"
            )
        )

        // 6d. 预览期间切换隐藏：同一路径覆盖写 + 复制当前 text，无旧明文残留。
        // 复制同样走隔离桩：预览期间点「复制」也不碰用户真实剪贴板
        let originalHidden = Privacy.isHidden
        defer { Privacy.setHidden(originalHidden) }
        Privacy.setHidden(false)
        let visible = Backup.csv(entries: entries)
        let previewName = "P4-SelfCheck-preview.csv"
        let urlVisible = Backup.writePreviewFile(text: visible, named: previewName)
        let textVisible = readFile(urlVisible).text
        let visibleHadPlain = visible.contains("1234.50") && textVisible.contains("1234.50")
        let previewStub = StubPasteboardBackend()
        Backup.copyToPasteboard(visible, backend: previewStub)
        let pastedAtVisible = previewStub.read() ?? ""
        let visiblePreviewOK = pastedAtVisible == visible

        Privacy.setHidden(true)
        let hidden = Backup.csv(entries: entries)
        // 预览页 .task(id: text) 在 text 变化后重写同一文件（稳定文件名），这里走同一个写入口
        let urlHidden = Backup.writePreviewFile(text: hidden, named: previewName)
        let hiddenPreview = readFile(urlHidden)
        let textHidden = hiddenPreview.text
        // 用户此刻在预览页点「复制」：同一个复制入口拿当前 text
        Backup.copyToPasteboard(hidden, backend: previewStub)
        let pasted = previewStub.read() ?? ""

        let samePath = urlVisible != nil && urlVisible?.path == urlHidden?.path
        let fileClean = hiddenPreview.hasBOM
            && textHidden == hidden
            && !csvForbidden.contains { textHidden.contains($0) }
        let pasteClean = pasted == hidden && !csvForbidden.contains { pasted.contains($0) }
        let stubTouched = previewStub.writes.count == 2 && previewStub.reads == 2
        let tempDir = FileManager.default.temporaryDirectory
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: tempDir.path))?
            .filter { $0.hasPrefix("P4-SelfCheck-preview") }
        let noExtraFile = leftovers == [previewName]
        if let urlHidden { try? FileManager.default.removeItem(at: urlHidden) }

        results.append(
            Result(
                name: "CSV 预览期间切换隐藏无残留",
                passed: visibleHadPlain && visiblePreviewOK && samePath && fileClean
                    && pasteClean && stubTouched && noExtraFile,
                detail: "切换前有明文=\(visibleHadPlain) 明文档复制=\(visiblePreviewOK) 同路径覆盖=\(samePath) 文件无明文=\(fileClean) 剪贴板(Stub)无明文=\(pasteClean) 无多余文件=\(noExtraFile)"
            )
        )

        return results
    }

    // MARK: 7. 提醒隔离测试（隔离桩后端，不触碰系统通知中心）

    private final class StubReminderBackend: ReminderBackend, @unchecked Sendable {
        private let lock = NSLock()
        private var pending: [String]
        private var removedIDs: [String] = []
        private var addedIDs: [String] = []
        private let status: UNAuthorizationStatus

        init(pending: [String], status: UNAuthorizationStatus = .authorized) {
            self.pending = pending
            self.status = status
        }

        func pendingIdentifiers(_ completion: @escaping ([String]) -> Void) {
            lock.lock()
            let snapshot = pending
            lock.unlock()
            completion(snapshot)
        }

        func removePending(identifiers: [String]) {
            lock.lock()
            removedIDs.append(contentsOf: identifiers)
            pending.removeAll { identifiers.contains($0) }
            lock.unlock()
        }

        func authorizationStatus() async -> UNAuthorizationStatus {
            currentStatus()
        }

        private func currentStatus() -> UNAuthorizationStatus {
            lock.lock()
            defer { lock.unlock() }
            return status
        }

        func add(_ request: UNNotificationRequest) async {
            recordAdd(request.identifier)
        }

        private func recordAdd(_ identifier: String) {
            lock.lock()
            addedIDs.append(identifier)
            pending.append(identifier)
            lock.unlock()
        }

        func snapshot() -> (pending: [String], removed: [String], added: [String]) {
            lock.lock()
            defer { lock.unlock() }
            return (pending, removedIDs, addedIDs)
        }
    }

    private static func pause(_ milliseconds: Int) async {
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }

    private static func waitUntil(
        timeoutMilliseconds: Int = 1000,
        _ condition: @escaping () -> Bool
    ) async -> Bool {
        var waited = 0
        while waited < timeoutMilliseconds {
            if condition() { return true }
            await pause(20)
            waited += 20
        }
        return condition()
    }

    @MainActor
    private static func reminderIsolation() async -> [Result] {
        var results: [Result] = []

        // 7a. rescheduleAll([])：只撤 todo- 前缀，其他通知（晨报）保留
        let emptyStub = StubReminderBackend(pending: ["todo-1.0", "todo-2.0", "morning-brief-9"])
        Reminders.rescheduleAll([], backend: emptyStub)
        await pause(60)
        let s1 = emptyStub.snapshot()
        let pass1 = Set(s1.removed) == ["todo-1.0", "todo-2.0"]
            && s1.pending == ["morning-brief-9"]
            && s1.added.isEmpty
        results.append(
            Result(
                name: "提醒撤除(隔离 · 仅 todo-)",
                passed: pass1,
                detail: "撤除=\(s1.removed.sorted()) 剩余=\(s1.pending) 新增=\(s1.added.count)"
            )
        )

        // 7b. 清空写盘失败（注入）→ 提醒一条不撤、原数据逐位不变
        do {
            let (_, context) = makeStore()
            populateSample(context)
            do { try context.save() } catch {
                throw error
            }
            let before = fingerprint(context)
            let stub = StubReminderBackend(pending: ["todo-keep-1", "todo-keep-2", "morning-brief-9"])
            var injected = false
            var realFailure = false
            do {
                try BackupFile.wipe(context: context, injectFailure: true, reminderBackend: stub)
            } catch {
                switch classify(error) {
                case .injected(let stage): injected = stage == .delete
                case .real: realFailure = true
                }
            }
            await pause(60)
            let s = stub.snapshot()
            let diff = firstDifference(before, fingerprint(context))
            let pass = injected && !realFailure && s.removed.isEmpty && s.added.isEmpty
                && s.pending == ["todo-keep-1", "todo-keep-2", "morning-brief-9"]
                && diff == nil
            results.append(
                Result(
                    name: "清空失败不撤提醒(隔离)",
                    passed: pass,
                    detail: "注入异常=\(injected) 真实失败=\(realFailure) 撤除=\(s.removed.count) 待挂=\(s.pending.count) 差分=\(diff ?? "无")"
                )
            )
        } catch {
            results.append(Result(name: "清空失败不撤提醒(隔离)", passed: false, detail: "基线保存失败：\(error)"))
        }

        // 7c. 清空成功 → todo- 提醒撤除，晨报通知保留，不新增
        do {
            let (_, context) = makeStore()
            populateSample(context)
            try context.save()
            let stub = StubReminderBackend(pending: ["todo-a", "todo-b", "morning-brief-9"])
            try BackupFile.wipe(context: context, reminderBackend: stub)
            await pause(60)
            let s = stub.snapshot()
            let emptied = fingerprint(context).isEmpty
            let pass = emptied
                && Set(s.removed) == ["todo-a", "todo-b"]
                && s.pending == ["morning-brief-9"]
                && s.added.isEmpty
            results.append(
                Result(
                    name: "清空成功撤提醒(隔离)",
                    passed: pass,
                    detail: "空库=\(emptied) 撤除=\(s.removed.sorted()) 剩余=\(s.pending) 新增=\(s.added.count)"
                )
            )
        } catch {
            results.append(Result(name: "清空成功撤提醒(隔离)", passed: false, detail: "清空失败：\(error)"))
        }

        // 7d. 恢复重排：授权 → 撤旧 todo 再排新；拒绝 → 撤旧不排新
        do {
            let future = Date.now.addingTimeInterval(7200)
            // 只带待办的旧版备份（v5）：缺失区块保留现有，恢复后重排待办提醒
            let root: [String: Any] = [
                "app": Soda.name,
                "version": 5,
                "todos": [[
                    "title": "将来提醒",
                    "detail": "",
                    "done": false,
                    "due": "",
                    "reminder": BackupFile.isoString(from: future),
                    "completedAt": "",
                    "createdAt": BackupFile.isoString(from: at(500))
                ]]
            ]
            let snapshot = try BackupFile.snapshot(from: jsonData(root))

            let authStub = StubReminderBackend(
                pending: ["todo-stale", "morning-brief-9"],
                status: .authorized
            )
            let (_, context) = makeStore()
            try BackupFile.apply(snapshot, context: context, reminderBackend: authStub)
            let restoredTodo = fetchAll(context, TodoItem.self)?.first
            let expectedID = restoredTodo.map { Reminders.identifier(for: $0) } ?? ""
            let added = await waitUntil { authStub.snapshot().added.contains(expectedID) }
            let sa = authStub.snapshot()
            let authOK = added
                && Set(sa.removed).contains("todo-stale")
                && !sa.pending.contains("todo-stale")
                && sa.pending.contains(expectedID)
                && sa.pending.contains("morning-brief-9")

            let deniedStub = StubReminderBackend(pending: ["todo-stale-2"], status: .denied)
            Reminders.rescheduleAll(restoredTodo.map { [$0] } ?? [], backend: deniedStub)
            await pause(80)
            let sd = deniedStub.snapshot()
            let deniedOK = Set(sd.removed).contains("todo-stale-2")
                && sd.added.isEmpty
                && sd.pending.isEmpty

            results.append(
                Result(
                    name: "恢复重排提醒(隔离 · 授权/拒绝)",
                    passed: authOK && deniedOK,
                    detail: "授权撤旧排新=\(authOK) 拒绝只撤不排=\(deniedOK)"
                )
            )
        } catch {
            results.append(Result(name: "恢复重排提醒(隔离 · 授权/拒绝)", passed: false, detail: "\(error)"))
        }

        return results
    }
}


// MARK: - P1 整改回归（旧备份语义 / 提醒倒数日 / 三个历史缺陷）

extension DataSafetySelfCheck {

    /// P1-01 + D：缺失区块保留、present 空块清空、v7 必需、损坏拒绝、重复恢复幂等、事务失败全回滚
    private static func p1BackupSemantics() -> [Result] {
        var results: [Result] = []
        let dateString = "2026-03-14T09:41:00Z"

        func populated() -> ModelContext {
            let (_, ctx) = makeStore()
            populateSample(ctx)
            try? ctx.save()
            return ctx
        }
        func counts(_ ctx: ModelContext) -> [Int] {
            [
                fetchAll(ctx, Customer.self)?.count ?? -1,
                fetchAll(ctx, LedgerEntry.self)?.count ?? -1,
                fetchAll(ctx, TodoItem.self)?.count ?? -1,
                fetchAll(ctx, Memo.self)?.count ?? -1,
                fetchAll(ctx, Delivery.self)?.count ?? -1,
                fetchAll(ctx, ExpiryItem.self)?.count ?? -1
            ]
        }

        // 1. v5 只有客户+账目：其余区块保留现有，不清空
        do {
            let ctx = populated()
            let before = counts(ctx)
            let root: [String: Any] = [
                "version": 5,
                "customers": [["name": "新客", "createdAt": dateString]],
                "entries": [["date": dateString, "amount": 42, "type": "income", "customer": "新客"]]
            ]
            let snapshot = try BackupFile.snapshot(from: jsonData(root))
            try BackupFile.apply(snapshot, context: ctx, rescheduleReminders: false)
            let after = counts(ctx)
            let pass = after[0] == 1 && after[1] == 1
                && after[2] == before[2] && after[3] == before[3]
                && after[4] == before[4] && after[5] == before[5]
                && snapshot.assistantReminders == nil && snapshot.countdowns == nil
            results.append(Result(name: "P1旧备份缺失区块保留", passed: pass, detail: "前=\(before) 后=\(after)"))
        } catch {
            results.append(Result(name: "P1旧备份缺失区块保留", passed: false, detail: "\(error.localizedDescription)"))
        }

        // 2. present 空数组 = 明确清空该块；缺失备忘保留
        do {
            let ctx = populated()
            let before = counts(ctx)
            let root: [String: Any] = [
                "version": 5,
                "customers": [["name": "新客", "createdAt": dateString]],
                "todos": [Any]()
            ]
            let snapshot = try BackupFile.snapshot(from: jsonData(root))
            try BackupFile.apply(snapshot, context: ctx, rescheduleReminders: false)
            let after = counts(ctx)
            let pass = after[2] == 0 && after[3] == before[3] && after[1] == before[1]
            results.append(Result(name: "P1空块清空缺失保留", passed: pass, detail: "前=\(before) 后=\(after)"))
        } catch {
            results.append(Result(name: "P1空块清空缺失保留", passed: false, detail: "\(error.localizedDescription)"))
        }

        // 3. v7 缺区块 / counts 不符 / 提醒编号重复 / 编号非法：一律解析拒绝
        do {
            let ctx = populated()
            guard let text = exportText(ctx), let data = text.data(using: .utf8),
                  var root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                throw BackupFile.Failure.notBackup
            }
            func rejects(_ mutate: (inout [String: Any]) -> Void) -> Bool {
                var copy = root
                mutate(&copy)
                return (try? BackupFile.snapshot(from: jsonData(copy))) == nil
            }
            let missingCountdown = rejects { $0["countdowns"] = nil }
            let badCounts = rejects { $0["counts"] = ["entries": 999] }
            let dupReminder = rejects {
                let row: [String: Any] = ["id": "11111111-1111-1111-1111-111111111111", "title": "x", "fireAt": dateString]
                $0["assistantReminders"] = [row, row]
                var counts = $0["counts"] as? [String: Any] ?? [:]
                counts["assistantReminders"] = 2
                $0["counts"] = counts
            }
            let badID = rejects {
                $0["countdowns"] = [["id": "not-a-uuid", "title": "x", "date": dateString]]
                var counts = $0["counts"] as? [String: Any] ?? [:]
                counts["countdowns"] = 1
                $0["counts"] = counts
            }
            // 正常 v7 往返：提醒/倒数日字段原样
            let snapshot = try BackupFile.snapshot(from: data)
            let auxOK = snapshot.assistantReminders?.first?.title == "自检提醒"
                && snapshot.countdowns?.first?.repeatYearly == true
                && snapshot.countdowns?.first?.remind == false
            let pass = missingCountdown && badCounts && dupReminder && badID && auxOK
            results.append(Result(
                name: "P1v7完整性与提醒倒数日往返", passed: pass,
                detail: "缺块拒=\(missingCountdown) 计数拒=\(badCounts) 重复编号拒=\(dupReminder) 非法编号拒=\(badID) 往返=\(auxOK)"
            ))
            _ = root
        } catch {
            results.append(Result(name: "P1v7完整性与提醒倒数日往返", passed: false, detail: "\(error.localizedDescription)"))
        }

        // 4. 损坏文件拒绝且原库不变；重复恢复幂等；事务注入失败全回滚
        do {
            let ctx = populated()
            let beforeFP = fingerprint(ctx)
            let corruptedRejected = (try? BackupFile.snapshot(from: Data("{\"version\":5,\"customers\":".utf8))) == nil
            let unchangedAfterCorrupt = fingerprint(ctx) == beforeFP

            guard let text = exportText(ctx), let data = text.data(using: .utf8) else {
                throw BackupFile.Failure.notBackup
            }
            let snapshot = try BackupFile.snapshot(from: data)
            try BackupFile.apply(snapshot, context: ctx, rescheduleReminders: false)
            let onceFP = fingerprint(ctx)
            try BackupFile.apply(snapshot, context: ctx, rescheduleReminders: false)
            let idempotent = fingerprint(ctx) == onceFP

            var injected = false
            do {
                try BackupFile.apply(snapshot, context: ctx, faultStage: .save, rescheduleReminders: false)
            } catch {
                if case .injected = classify(error) { injected = true }
            }
            let rolledBack = fingerprint(ctx) == onceFP
            let pass = corruptedRejected && unchangedAfterCorrupt && idempotent && injected && rolledBack
            results.append(Result(
                name: "P1损坏拒绝/重复恢复/事务回滚", passed: pass,
                detail: "损坏拒=\(corruptedRejected) 原库不变=\(unchangedAfterCorrupt) 幂等=\(idempotent) 注入=\(injected) 回滚=\(rolledBack)"
            ))
        } catch {
            results.append(Result(name: "P1损坏拒绝/重复恢复/事务回滚", passed: false, detail: "\(error.localizedDescription)"))
        }

        // 5. 客户整块替换、账目保留：保留账目按 uid 挂回新客户，不变散客
        do {
            let (_, ctx) = makeStore()
            let old = Customer(name: "老客", createdAt: at(0), uid: "uid-keep")
            ctx.insert(old)
            ctx.insert(LedgerEntry(amount: 10, isExpense: false, category: "货款", date: at(1), customer: old))
            try ctx.save()
            let root: [String: Any] = [
                "version": 6,
                "entries": [["date": dateString, "amount": 10, "type": "income", "customer": "老客", "customerID": "uid-keep"]],
                "customers": [["name": "老客", "uid": "uid-keep", "createdAt": dateString]],
                "todos": [Any](), "memos": [Any](), "recurringRules": [Any](),
                "deliveries": [Any](), "expiries": [Any]()
            ]
            // 只取客户块的旧备份：账目保留并重挂
            var customersOnly = root
            customersOnly["version"] = 5
            customersOnly["entries"] = nil
            customersOnly["todos"] = nil
            customersOnly["memos"] = nil
            customersOnly["recurringRules"] = nil
            customersOnly["deliveries"] = nil
            customersOnly["expiries"] = nil
            let snapshot = try BackupFile.snapshot(from: jsonData(customersOnly))
            try BackupFile.apply(snapshot, context: ctx, rescheduleReminders: false)
            let entries = fetchAll(ctx, LedgerEntry.self) ?? []
            let pass = entries.count == 1 && entries.first?.customer?.uid == "uid-keep"
            results.append(Result(name: "P1保留账目重挂客户", passed: pass, detail: "账=\(entries.count) 客户uid=\(entries.first?.customer?.uid ?? "散客")"))
        } catch {
            results.append(Result(name: "P1保留账目重挂客户", passed: false, detail: "\(error.localizedDescription)"))
        }

        return results
    }

    /// 三个历史缺陷回归：AI 批量保存失败回滚不重复 / hasAnyData 含临期货 / 撤销带回 recurringKey
    private static func historicalRegressions() -> [Result] {
        var results: [Result] = []

        // ① SaveHelper.batch 注入提交失败：整批回滚；重试成功恰好一份
        do {
            let (_, ctx) = makeStore()
            struct Injected: Error {}
            let failed = SaveHelper.batch(ctx, "自检批量", commit: { _ in throw Injected() }) {
                ctx.insert(LedgerEntry(amount: 88, isExpense: false, category: "货款", date: at(1)))
                ctx.insert(TodoItem(title: "自检待办", createdAt: at(1)))
            }
            let afterFail = (fetchAll(ctx, LedgerEntry.self)?.count ?? -1)
            let retried = SaveHelper.batch(ctx, "自检批量") {
                ctx.insert(LedgerEntry(amount: 88, isExpense: false, category: "货款", date: at(1)))
            }
            let afterRetry = fetchAll(ctx, LedgerEntry.self)?.count ?? -1
            let todosAfter = fetchAll(ctx, TodoItem.self)?.count ?? -1
            let pass = !failed && afterFail == 0 && retried && afterRetry == 1 && todosAfter == 0
            results.append(Result(
                name: "回归AI批量失败回滚不重复", passed: pass,
                detail: "失败=\(!failed) 回滚后账=\(afterFail) 重试后账=\(afterRetry) 待办=\(todosAfter)"
            ))
        }

        // ② hasAnyData：只有临期货也算有数据；七类全空才算没有
        do {
            let onlyExpiry = LedgerDataPresence.hasAnyData(
                customers: 0, entries: 0, todos: 0, memos: 0, deliveries: 0, rules: 0, expiries: 1
            )
            let allEmpty = LedgerDataPresence.hasAnyData(
                customers: 0, entries: 0, todos: 0, memos: 0, deliveries: 0, rules: 0, expiries: 0
            )
            results.append(Result(
                name: "回归hasAnyData含临期货", passed: onlyExpiry && !allEmpty,
                detail: "仅临期货=\(onlyExpiry) 全空=\(allEmpty)"
            ))
        }

        // ③ 撤销恢复带回 recurringKey，周期补记不重复生成
        do {
            let (_, ctx) = makeStore()
            let key = "rule-uid|2026-01"
            let entry = LedgerEntry(
                amount: 100, isExpense: true, category: "房租", date: at(1), recurringKey: key
            )
            ctx.insert(entry)
            try ctx.save()
            let snapshot = entry.snapshot
            ctx.delete(entry)
            try ctx.save()
            let restored = snapshot.restore(in: ctx)
            let entries = fetchAll(ctx, LedgerEntry.self) ?? []
            let pass = restored && entries.count == 1 && entries.first?.recurringKey == key
            results.append(Result(
                name: "回归撤销带回recurringKey", passed: pass,
                detail: "恢复=\(restored) 账=\(entries.count) key=\(entries.first?.recurringKey ?? "无")"
            ))
        } catch {
            results.append(Result(name: "回归撤销带回recurringKey", passed: false, detail: "\(error.localizedDescription)"))
        }

        return results
    }
}
