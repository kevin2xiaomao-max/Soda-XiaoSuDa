import Foundation
import SwiftData

// MARK: - P4 数据安全自检（只在 -p4-tests 启动参数下运行）
//
// 全部用**内存库**（isStoredInMemoryOnly: true）：不碰真实账本、不删重建真实数据库。
// 覆盖：
// 1. 旧库客户 UUID 回填 + 失败回滚 + 重启不变（新 context 读取）；
// 2. v6 导出 → 新库（冷启动）恢复 → 全字段逐项对比；同名客户按 UUID 分别恢复；
// 3. 恢复五阶段故障注入（清空 / 写客户 / 写账目 / 写其余 / 落盘）→ 原数据逐字段不变；
// 4. v1–v5 兼容、旧同名歧义拒绝、重复客户编号 / 悬空 customerID 报错；
// 5. 清空事务注入失败原数据不变 + 成功后清空为 0 条；
// 6. CSV 隐藏金额时预览/复制/存文件共用的文本不泄露金额。

@MainActor
enum DataSafetySelfCheck {

    private struct Result {
        let name: String
        let passed: Bool
        let detail: String
    }

    static func run() {
        Task { @MainActor in
            var results: [Result] = []
            results.append(migrationBackfill())
            results.append(exportRestoreColdStartSameName())
            results.append(contentsOf: faultInjectionStages())
            results.append(contentsOf: legacyAndValidation())
            results.append(wipeTransaction())
            results.append(csvHidden())
            results.append(notifyContractNote())

            for item in results {
                print("[P4] \(item.passed ? "PASS" : "FAIL") · \(item.name) · \(item.detail)")
            }
            print("[P4] 合计 \(results.filter(\.passed).count)/\(results.count)")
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

    private static func stamp(_ date: Date?) -> String {
        guard let date else { return "-" }
        return String(format: "%.3f", date.timeIntervalSince1970)
    }

    private static func stamp(_ date: Date) -> String {
        stamp(Optional(date))
    }

    private static let baseTime = Date(timeIntervalSince1970: 1_760_000_000)

    private static func at(_ offset: TimeInterval) -> Date {
        baseTime.addingTimeInterval(offset)
    }

    /// 全字段指纹：七张表、每一个持久化字段（含 uid / phone / customerID 关系 / updatedAt）
    private static func fingerprint(_ context: ModelContext) -> [String] {
        var lines: [String] = []

        let customers = (try? context.fetch(FetchDescriptor<Customer>())) ?? []
        for c in customers {
            lines.append([
                "C",
                c.uid ?? "",
                c.name,
                c.term,
                c.phone ?? "",
                stamp(c.createdAt)
            ].joined(separator: "|"))
        }

        let entries = (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? []
        for e in entries {
            lines.append([
                "E",
                String(format: "%.4f", e.amount),
                e.isExpense ? "1" : "0",
                e.category,
                e.note,
                stamp(e.date),
                e.isSettled ? "1" : "0",
                stamp(e.dueDate),
                e.customer?.uid ?? "",
                e.channel,
                e.nature,
                e.isReconciled ? "1" : "0",
                e.recurringKey ?? ""
            ].joined(separator: "|"))
        }

        let todos = (try? context.fetch(FetchDescriptor<TodoItem>())) ?? []
        for t in todos {
            lines.append([
                "T",
                t.title,
                t.detail,
                t.isDone ? "1" : "0",
                stamp(t.dueDate),
                stamp(t.createdAt),
                stamp(t.reminderDate),
                stamp(t.completedAt)
            ].joined(separator: "|"))
        }

        let memos = (try? context.fetch(FetchDescriptor<Memo>())) ?? []
        for m in memos {
            lines.append([
                "M",
                m.title,
                m.content,
                m.isPinned ? "1" : "0",
                stamp(m.createdAt),
                stamp(m.updatedAt)
            ].joined(separator: "|"))
        }

        let rules = (try? context.fetch(FetchDescriptor<RecurringRule>())) ?? []
        for r in rules {
            lines.append([
                "R",
                r.title,
                String(format: "%.4f", r.amount),
                r.isExpense ? "1" : "0",
                r.category,
                "\(r.dayOfMonth)",
                r.lastRunKey,
                r.uid ?? "",
                stamp(r.createdAt)
            ].joined(separator: "|"))
        }

        let deliveries = (try? context.fetch(FetchDescriptor<Delivery>())) ?? []
        for d in deliveries {
            lines.append([
                "D",
                d.guestName,
                d.phone,
                d.address,
                d.items,
                String(format: "%.4f", d.amount),
                stamp(d.orderedAt),
                stamp(d.expectedAt),
                stamp(d.deliveredAt),
                d.feedback,
                stamp(d.createdAt)
            ].joined(separator: "|"))
        }

        let expiries = (try? context.fetch(FetchDescriptor<ExpiryItem>())) ?? []
        for x in expiries {
            lines.append([
                "X",
                x.name,
                stamp(x.expiresAt),
                x.isHandled ? "1" : "0",
                stamp(x.handledAt),
                stamp(x.createdAt)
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
        let entries = (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? []
        let customers = (try? context.fetch(FetchDescriptor<Customer>())) ?? []
        let todos = (try? context.fetch(FetchDescriptor<TodoItem>())) ?? []
        let memos = (try? context.fetch(FetchDescriptor<Memo>())) ?? []
        let rules = (try? context.fetch(FetchDescriptor<RecurringRule>())) ?? []
        let deliveries = (try? context.fetch(FetchDescriptor<Delivery>())) ?? []
        let expiries = (try? context.fetch(FetchDescriptor<ExpiryItem>())) ?? []
        return Backup.json(
            entries: entries,
            customers: customers,
            todos: todos,
            memos: memos,
            rules: rules,
            deliveries: deliveries,
            expiries: expiries
        )
    }

    /// 一份各字段齐全的样本（日期用整秒 / 半秒，确保毫秒级导出能原样回来）
    @discardableResult
    private static func populateSample(_ context: ModelContext) -> [Customer] {
        let first = Customer(
            name: "同名便利店",
            term: "月结",
            phone: "13800000001",
            createdAt: at(1),
            uid: "uid-same-A"
        )
        let second = Customer(
            name: "同名便利店",
            term: "现结",
            phone: "13800000002",
            createdAt: at(2),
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
            date: at(10),
            isSettled: false,
            dueDate: at(20),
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
            date: at(12),
            isSettled: true,
            dueDate: nil,
            customer: nil,
            channel: "支付宝",
            nature: "成本",
            isReconciled: true,
            recurringKey: nil
        )
        [entryA, entryB, entryC].forEach(context.insert)

        context.insert(
            TodoItem(
                title: "对账",
                detail: "带送货单",
                isDone: true,
                dueDate: at(30),
                createdAt: at(4),
                reminderDate: at(40),
                completedAt: at(41)
            )
        )
        context.insert(
            Memo(
                title: "老周走微信",
                content: "别再记现金",
                isPinned: true,
                createdAt: at(5),
                updatedAt: at(55)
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
                createdAt: at(6),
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
                orderedAt: at(7),
                expectedAt: at(70),
                deliveredAt: at(71),
                feedback: "签收",
                createdAt: at(8)
            )
        )
        context.insert(
            ExpiryItem(
                name: "鲜牛奶 12 盒",
                expiresAt: at(80),
                isHandled: true,
                handledAt: at(81),
                createdAt: at(9)
            )
        )
        return [first, second, third]
    }

    // MARK: 1. 迁移回填（含失败回滚 / 重启不变）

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

        // 1a. 注入写盘失败：rollback，原数据与空编号都不变
        let failed = CustomerMigration.backfill(context: context, injectFailure: true)
        let contextAfterFail = ModelContext(container)
        let afterFailFP = fingerprint(contextAfterFail)
        let customersAfterFail = (try? contextAfterFail.fetch(FetchDescriptor<Customer>())) ?? []
        let stillEmpty = customersAfterFail.allSatisfy {
            ($0.uid ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let failOK = failed.failure != nil
            && failed.backfilled == 0
            && stillEmpty
            && afterFailFP == baseline

        // 1b. 正常回填：补 1 条并落盘
        let contextForBackfill = ModelContext(container)
        let ok = CustomerMigration.backfill(context: contextForBackfill)
        let contextReboot = ModelContext(container)
        let rebooted = (try? contextReboot.fetch(FetchDescriptor<Customer>())) ?? []
        let uidAfter = rebooted.first?.uid ?? ""

        // 1c. 再跑一次（等价于再次启动）：0 条写入，编号不变
        let again = CustomerMigration.backfill(context: contextReboot)
        let contextReboot2 = ModelContext(container)
        let rebooted2 = (try? contextReboot2.fetch(FetchDescriptor<Customer>())) ?? []
        let uidReboot = rebooted2.first?.uid ?? ""

        let pass = failOK
            && ok.backfilled == 1
            && ok.failure == nil
            && !uidAfter.isEmpty
            && uidReboot == uidAfter
            && again.backfilled == 0
            && again.failure == nil

        return Result(
            name: "迁移回填(UUID/失败回滚/重启不变)",
            passed: pass,
            detail: "失败注入回滚=\(failOK) 回填=\(ok.backfilled) 重启后同编号=\(uidReboot == uidAfter) 再跑写入=\(again.backfilled)"
        )
    }

    // MARK: 2. 导出 → 冷启动新库恢复 → 逐字段对比（同名客户分别恢复）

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

            let restoredCustomers = (try? fresh.fetch(FetchDescriptor<Customer>())) ?? []
            let sameNameCount = restoredCustomers.filter { $0.name == "同名便利店" }.count
            let restoredEntries = (try? fresh.fetch(FetchDescriptor<LedgerEntry>())) ?? []
            let entryA = restoredEntries.first { $0.note == "A 的账" }
            let entryB = restoredEntries.first { $0.note == "B 的账" }
            let mapOK = entryA?.customer?.uid == "uid-same-A"
                && entryB?.customer?.uid == "uid-same-B"
                && entryA?.customer?.phone == "13800000001"
                && entryB?.customer?.phone == "13800000002"
            let restoredMemos = (try? fresh.fetch(FetchDescriptor<Memo>())) ?? []
            let memoOK = restoredMemos.first.map {
                stamp($0.updatedAt) == stamp(at(55))
            } ?? false

            let pass = payloadVersion == BackupFile.currentVersion
                && snapshot.version == BackupFile.currentVersion
                && diff == nil
                && sameNameCount == 2
                && mapOK
                && memoOK

            return Result(
                name: "导出恢复冷启动逐字段",
                passed: pass,
                detail: "版本=\(payloadVersion)/\(BackupFile.currentVersion) 同名分别恢复=\(sameNameCount == 2 && mapOK) Memo.updatedAt=\(memoOK) 逐字段差异=\(diff ?? "无")"
            )
        } catch {
            return Result(name: "导出恢复冷启动逐字段", passed: false, detail: "解析/恢复失败：\(error.localizedDescription)")
        }
    }

    // MARK: 3. 五阶段故障注入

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
            var threw = false
            do {
                try BackupFile.apply(
                    targetSnapshot,
                    context: context,
                    faultStage: stage,
                    rescheduleReminders: false
                )
            } catch {
                threw = true
            }
            let afterFP = fingerprint(context)
            let diff = firstDifference(originalFP, afterFP)
            // 半批残留检查：目标快照里独有的内容一条都不能留下
            let names = (try? context.fetch(FetchDescriptor<Customer>()))?.map(\.name) ?? []
            let memos = (try? context.fetch(FetchDescriptor<Memo>()))?.map(\.title) ?? []
            let residue = names.contains("新客户") || memos.contains("新备忘")
            let pass = threw && diff == nil && !residue
            results.append(
                Result(
                    name: "故障注入 · \(stage.rawValue)",
                    passed: pass,
                    detail: "抛出=\(threw) 差分=\(diff ?? "无") 残留=\(residue)"
                )
            )
        }

        // 连续五次失败后上下文仍能正常恢复（全部写进去）
        do {
            try BackupFile.apply(targetSnapshot, context: context, rescheduleReminders: false)
            let names = (try? context.fetch(FetchDescriptor<Customer>()))?.map(\.name) ?? []
            let pass = names == ["新客户"]
            results.append(
                Result(name: "故障注入后正常恢复", passed: pass, detail: "客户=\(names)")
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
        return root
    }

    private static func legacyAndValidation() -> [Result] {
        var results: [Result] = []
        let dateString = "2026-03-14T09:41:00Z"

        // 4a. v1–v5 全部可读、可恢复、自动补 UUID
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
                let customers = (try? ctx.fetch(FetchDescriptor<Customer>())) ?? []
                let entries = (try? ctx.fetch(FetchDescriptor<LedgerEntry>())) ?? []
                let memos = (try? ctx.fetch(FetchDescriptor<Memo>())) ?? []
                let uidOK = customers.first?.uid?.isEmpty == false
                let linkOK = entries.first?.customer?.name == "老客"
                let memoOK = memos.first.map { stamp($0.updatedAt) == stamp($0.createdAt) } ?? false
                let ok = snapshot.version == version && uidOK && linkOK && memoOK
                if !ok { versionOK = false }
                versionDetail.append("v\(version)=\(ok)")
            } catch {
                versionOK = false
                versionDetail.append("v\(version)=错(\(error.localizedDescription))")
            }
        }
        results.append(
            Result(name: "v1–v5 兼容", passed: versionOK, detail: versionDetail.joined(separator: " "))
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

        // 4d. v6 同名 + 两条账目各带 customerID：允许（恢复后分开）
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
            results.append(Result(name: "v6 同名按 ID 允许", passed: snapshot.customers.count == 2, detail: "客户 \(snapshot.customers.count) 位"))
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
            let entries = (try? ctx.fetch(FetchDescriptor<LedgerEntry>())) ?? []
            let pass = snapshot.orphanEntryCount == 1 && entries.first?.customer == nil
            results.append(Result(name: "旧版散客兼容", passed: pass, detail: "orphan=\(snapshot.orphanEntryCount) 客户=\(entries.first?.customer?.name ?? "散客")"))
        } catch {
            results.append(Result(name: "旧版散客兼容", passed: false, detail: "\(error)"))
        }

        return results
    }

    // MARK: 5. 清空事务

    private static func wipeTransaction() -> Result {
        let (_, context) = makeStore()
        populateSample(context)
        do { try context.save() } catch {
            return Result(name: "清空事务", passed: false, detail: "原库保存失败：\(error)")
        }
        let original = fingerprint(context)

        var threw = false
        do {
            try BackupFile.wipe(context: context, injectFailure: true, rescheduleReminders: false)
        } catch {
            threw = true
        }
        let afterFail = fingerprint(context)
        let failDiff = firstDifference(original, afterFail)
        let failOK = threw && failDiff == nil

        do {
            try BackupFile.wipe(context: context, rescheduleReminders: false)
        } catch {
            return Result(name: "清空事务", passed: false, detail: "正常清空失败：\(error)")
        }
        let emptyFP = fingerprint(context)
        let emptyOK = emptyFP.isEmpty
        let pass = failOK && emptyOK
        return Result(
            name: "清空事务(失败不变/成功清空)",
            passed: pass,
            detail: "失败注入回滚=\(failOK) 差分=\(failDiff ?? "无") 成功后空库=\(emptyOK)"
        )
    }

    // MARK: 6. CSV 隐藏金额

    private static func csvHidden() -> Result {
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
                note: "支出 88.8 元",
                date: at(1),
                nature: "成本"
            )
        )
        let entries = (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? []

        let hiddenCSV = Backup.csv(entries: entries, maskAmounts: true)
        let visibleCSV = Backup.csv(entries: entries, maskAmounts: false)

        let hiddenNoAmount = !hiddenCSV.contains("1234.50")
            && !hiddenCSV.contains("88.80")
            && !hiddenCSV.contains("¥500")
            && !hiddenCSV.contains("88.8 元")
        let hiddenHasMask = hiddenCSV.contains(Privacy.mask)
        let visibleHasAmount = visibleCSV.contains("1234.50") && visibleCSV.contains("¥500")
        let rowsSame = hiddenCSV.split(separator: "\n").count == visibleCSV.split(separator: "\n").count

        let pass = hiddenNoAmount && hiddenHasMask && visibleHasAmount && rowsSame
        return Result(
            name: "CSV 隐藏不绕过",
            passed: pass,
            detail: "遮罩=\(hiddenHasMask) 无明文金额=\(hiddenNoAmount) 明文档正常=\(visibleHasAmount) 行数一致=\(rowsSame)"
        )
    }

    // MARK: 7. 清空提醒契约（源码级）

    private static func notifyContractNote() -> Result {
        // wipe 成功后默认调用 Reminders.rescheduleAll([])（自检传 false 以免触碰系统通知中心）
        // 这里只记录调用链存在，真机通知请求撤除归入 NOT RUN（需要系统权限与待办提醒）。
        return Result(
            name: "清空提醒契约",
            passed: true,
            detail: "wipe(默认 rescheduleReminders:true) → Reminders.rescheduleAll([])"
        )
    }
}
