import Foundation
import SwiftData

// MARK: - 示例数据（演示用虚拟数据）

/// 「设置 → 数据管理 → 载入示例数据」写的就是这一份：8 位客户、15 笔账、
/// 8 件待办、6 单外卖、6 条备忘、1 条周期规则。
///
/// 全部是虚构的演示数据，只走 `ModelContext` 插入 + `SaveHelper.save`，不改任何业务规则。
/// **只追加、不清空**：现有的客户、账目、待办、备忘、配送单、周期规则一条都不动。
/// 演示已经在库里就一条也不写（不会越点越多）；写盘失败只撤掉这一批新增。
enum SampleSeed {
    /// 追加载入的结果
    enum Outcome {
        /// 已把演示追加进账本
        case added
        /// 演示已经在库里了，什么都没写
        case alreadyThere
        /// 写盘失败，只撤掉了本次新增（原有数据未动）
        case failed
    }

    /// 这批演示里的户头名：设置页判断「演示还在不在库里」用它，
    /// 不只看 `seeded` 标记——标记还在、数据却没了的时候按钮要能再点。
    static let customerNames: Set<String> = [
        "奉贤区南桥镇老街四十七号 王家阿婆小卖部",
        "大连市甘井子区华北路 1288 号 老周烟酒糖茶批发部（二店）",
        "锦绣花园便利店",
        "刘记面馆",
        "张阿姨豆制品摊",
        "南桥中学食堂",
        "幸福里超市",
        "老街口 小陈水果摊"
    ]

    /// 载入前的数量说明：确认文案与设置页脚注共用，不各写一份
    static let counts = "8 位客户、15 笔账、8 件待办、6 单外卖、6 条备忘和 1 条周期规则"

    /// 把演示**追加**进上下文并落盘：不清空、不覆盖任何现有数据。
    /// 演示已经在库里就什么都不写；写盘失败只撤掉这一批新增。
    @MainActor
    static func append(into context: ModelContext) -> Outcome {
        // 重复载入保护（内容层面）：账本里已经有这份演示的痕迹，就一条都不再写。
        // 看两处：演示的客户名（8 位里出现 2 位以上肯定是演示）、演示里那笔特征账目。
        // 查询失败立即停止：把错误当「库里没数据」会重复写入整份演示（P0 数据安全）
        let existingCustomers: [Customer]
        let existingEntries: [LedgerEntry]
        do {
            existingCustomers = try context.fetch(FetchDescriptor<Customer>())
            existingEntries = try context.fetch(FetchDescriptor<LedgerEntry>())
        } catch {
            SaveHelper.report(what: "示例数据（读取现有账本失败，未写入）", error: error)
            return .failed
        }
        let presentNames = Set(existingCustomers.map(\.name))
        let demoEntryThere = existingEntries.contains {
            $0.note == "三月整月批发货款" && abs($0.amount - 42800) < 0.005
        }
        if demoEntryThere || presentNames.intersection(customerNames).count >= 2 {
            return .alreadyThere
        }

        // 用户自己已经建过同名客户：直接挂到那一位身上，不新建第二份、也不改它的资料
        let byName = Dictionary(
            existingCustomers.map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        // 这一批新增的撤退名单：写盘失败只按它撤，用户原有的数据一条碰不到
        var undo: [() -> Void] = []
        func track<T: PersistentModel>(_ model: T) {
            context.insert(model)
            undo.append { context.delete(model) }
        }
        func demoCustomer(_ name: String, _ term: String, phone: String? = nil) -> Customer {
            if let there = byName[name] { return there }
            let customer = Customer(name: name, term: term, phone: phone)
            track(customer)
            return customer
        }

        let calendar = Calendar.current
        func daysAgo(_ days: Int) -> Date {
            calendar.date(byAdding: .day, value: -days, to: .now) ?? .now
        }
        func daysAhead(_ days: Int) -> Date {
            calendar.date(byAdding: .day, value: days, to: .now) ?? .now
        }
        func minutesAgo(_ minutes: Int) -> Date {
            calendar.date(byAdding: .minute, value: -minutes, to: .now) ?? .now
        }
        func minutesAhead(_ minutes: Int) -> Date {
            calendar.date(byAdding: .minute, value: minutes, to: .now) ?? .now
        }

        // 8 位客户：结算约定各不相同（半月结 / 月结 / 现结 / 周结 / 季结 / 未约定），
        // 逾期、未到期、已结清都占齐。待收合计 57,755.30，逾期 4 笔。
        let aunt = demoCustomer("奉贤区南桥镇老街四十七号 王家阿婆小卖部", "半月结", phone: "13800001234")
        let zhou = demoCustomer("大连市甘井子区华北路 1288 号 老周烟酒糖茶批发部（二店）", "月结", phone: "13900005678")
        let garden = demoCustomer("锦绣花园便利店", "现结", phone: "13700009012")
        let noodle = demoCustomer("刘记面馆", "")
        let zhang = demoCustomer("张阿姨豆制品摊", "周结", phone: "13600002211")
        let school = demoCustomer("南桥中学食堂", "月结", phone: "13500003322")
        let happy = demoCustomer("幸福里超市", "季结")
        let chen = demoCustomer("老街口 小陈水果摊", "")

        // 15 笔账：前 8 笔每位客户一笔（5 笔未收逾期 / 2 笔未收未到期 / 2 笔已结清，
        // 其中刘记、南桥中学未到期），第 9–15 笔是散客收入与各项支出。
        let sampleEntries: [LedgerEntry] = [
            LedgerEntry(amount: 1280, isExpense: false, category: "货款",
                        note: "送货：矿泉水 3 箱、纸巾 2 提", date: daysAgo(6),
                        isSettled: false, dueDate: daysAgo(6), customer: aunt, channel: "微信"),
            LedgerEntry(amount: 42800, isExpense: false, category: "货款",
                        note: "三月整月批发货款", date: daysAgo(3),
                        isSettled: false, dueDate: daysAgo(2), customer: zhou, channel: "现金"),
            LedgerEntry(amount: 8400, isExpense: false, category: "货款",
                        note: "门店补货", date: daysAgo(9),
                        isSettled: true, customer: garden, channel: "微信"),
            LedgerEntry(amount: 620.5, isExpense: false, category: "货款",
                        note: "面粉两袋", date: daysAgo(1),
                        isSettled: false, dueDate: daysAhead(3), customer: noodle, channel: "支付宝"),
            LedgerEntry(amount: 358.8, isExpense: false, category: "货款",
                        note: "本周豆制品货款", date: daysAgo(2),
                        isSettled: false, dueDate: daysAgo(1), customer: zhang, channel: "微信"),
            LedgerEntry(amount: 12600, isExpense: false, category: "货款",
                        note: "食堂整月补货", date: daysAgo(4),
                        isSettled: false, dueDate: daysAhead(10), customer: school, channel: "微信"),
            LedgerEntry(amount: 2330, isExpense: false, category: "货款",
                        note: "季度结算，已到账", date: daysAgo(8),
                        isSettled: true, customer: happy, channel: "支付宝"),
            LedgerEntry(amount: 96, isExpense: false, category: "货款",
                        note: "两箱矿泉水", date: daysAgo(17),
                        isSettled: false, dueDate: daysAgo(15), customer: chen, channel: "现金"),
            LedgerEntry(amount: 3215.5, isExpense: true, category: "进货",
                        note: "南桥批发市场补货", date: .now,
                        channel: "现金", nature: "成本"),
            LedgerEntry(amount: 11140, isExpense: false, category: "货款",
                        note: "昨天结的两笔散客", date: daysAgo(1), channel: "微信"),
            LedgerEntry(amount: 2800, isExpense: true, category: "房租",
                        note: "门店房租", date: daysAgo(3),
                        channel: "微信", nature: "经营"),
            LedgerEntry(amount: 186, isExpense: true, category: "水电",
                        note: "上月水电", date: daysAgo(5),
                        channel: "微信", nature: "经营"),
            LedgerEntry(amount: 2400, isExpense: false, category: "货款",
                        note: "散客现结", date: daysAgo(4), channel: "微信"),
            LedgerEntry(amount: 128, isExpense: true, category: "餐饮",
                        note: "午饭", date: .now,
                        channel: "微信", nature: "经营"),
            LedgerEntry(amount: 460, isExpense: true, category: "运费",
                        note: "送货运费", date: daysAgo(2),
                        channel: "现金", nature: "成本")
        ]
        sampleEntries.forEach(track)

        // 8 件待办：逾期 2、今天 1、明天 1、以后 1、无日期 2、已完成 1
        let sampleTodos: [TodoItem] = [
            TodoItem(title: "给王家阿婆小卖部送 3 箱矿泉水和两提纸巾，顺便问她家冰柜修好没有",
                     detail: "上次她说冰箱又坏了，可能需要帮忙联系师傅",
                     dueDate: daysAgo(2)),
            TodoItem(title: "把上月的房租转账记录找出来",
                     detail: "月底对账要用",
                     dueDate: daysAgo(4)),
            TodoItem(title: "和锦绣花园便利店对账", detail: "带三月的送货单", dueDate: .now),
            TodoItem(title: "给南桥中学食堂送下月报价单", dueDate: daysAhead(1)),
            TodoItem(title: "月底前把三月进货单拍照发给老周", dueDate: daysAhead(6)),
            TodoItem(title: "给幸福里超市回电话"),
            TodoItem(title: "问刘记面馆要不要再加两袋面粉"),
            TodoItem(title: "把冰柜保修电话记到备忘", isDone: true,
                     dueDate: daysAgo(1), completedAt: daysAgo(1))
        ]
        sampleTodos.forEach(track)

        // 6 条备忘：2 条置顶、4 条普通
        let sampleMemos: [Memo] = [
            Memo(title: "老周说下次货款走微信",
                 content: "别再记到账本上了，他没有现金。说完记得回一句收到。",
                 isPinned: true, createdAt: daysAgo(1)),
            Memo(title: "冰柜保修电话",
                 content: "400-820-1234，师傅姓李，上午九点以后打。",
                 isPinned: true, createdAt: daysAgo(3)),
            Memo(title: "华润万家的送货单",
                 content: "放在收银台下面第二个抽屉，月底对账要翻。",
                 createdAt: daysAgo(2)),
            Memo(title: "南桥中学食堂对账时间",
                 content: "每周三下午统一对账，找后勤的王老师。",
                 createdAt: daysAgo(4)),
            Memo(title: "鲜奶和酸奶分开摆",
                 content: "鲜奶靠里，酸奶靠外，临期的贴黄标。",
                 createdAt: daysAgo(5)),
            Memo(title: "房租每月 1 号自动记",
                 content: "检查一下周期规则有没有生成当月那笔。",
                 createdAt: daysAgo(6))
        ]
        sampleMemos.forEach(track)

        track(RecurringRule(
            title: "门店房租",
            amount: 2800,
            isExpense: true,
            category: "房租",
            dayOfMonth: 1
        ))

        // 6 单外卖：4 单待送（2 单迟到、2 单还早）、2 单已送达带反馈
        let sampleDeliveries: [Delivery] = [
            Delivery(
                guestName: "王姐（3 号楼）",
                phone: "13800001234",
                address: "奉贤区南桥镇老街 12 号 3 楼 302",
                items: "两荤一素 + 米饭两份",
                amount: 38,
                orderedAt: minutesAgo(35),
                expectedAt: minutesAhead(25)
            ),
            Delivery(
                guestName: "老周烟酒",
                phone: "13900005678",
                address: "甘井子区华北路 1288 号（二店后门）",
                items: "矿泉水 2 箱",
                amount: 96,
                orderedAt: minutesAgo(120),
                expectedAt: minutesAgo(45)
            ),
            Delivery(
                guestName: "刘记面馆",
                phone: "13700009012",
                address: "南桥镇人民路 88 号",
                items: "面粉两袋",
                amount: 620.5,
                orderedAt: minutesAgo(90),
                expectedAt: minutesAgo(70),
                deliveredAt: minutesAgo(60),
                feedback: "交给物业了，老板在忙"
            ),
            Delivery(
                guestName: "南桥中学食堂",
                phone: "13500003322",
                address: "南桥中学 2 号门 后勤处",
                items: "整月补货清单",
                amount: 12600,
                orderedAt: minutesAgo(20),
                expectedAt: minutesAhead(40)
            ),
            Delivery(
                guestName: "幸福里超市",
                phone: "13600007788",
                address: "幸福里 3 号楼底商",
                items: "季度补货",
                amount: 2330,
                orderedAt: minutesAgo(200),
                expectedAt: minutesAgo(150),
                deliveredAt: minutesAgo(140),
                feedback: "老板娘签收，说下季还是这个量"
            ),
            Delivery(
                guestName: "张阿姨豆制品",
                phone: "13600002211",
                address: "城东菜市场 12 号摊",
                items: "本周豆制品",
                amount: 358.8,
                orderedAt: minutesAgo(60),
                expectedAt: minutesAgo(20)
            )
        ]
        sampleDeliveries.forEach(track)

        guard SaveHelper.save(context, "示例数据") else {
            // 写盘失败：只撤掉这一批刚插进去的，原有数据一条不动
            undo.forEach { $0() }
            do {
                try context.save()
            } catch {
                // 连撤销都写不进去：把还没落盘的改动丢掉，账本回到上次成功保存的样子
                context.rollback()
            }
            return .failed
        }
        return .added
    }
}
