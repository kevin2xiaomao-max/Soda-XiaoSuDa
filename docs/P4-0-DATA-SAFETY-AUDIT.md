# Soda P4-0 数据安全联合审计报告（Muse 方）

- 基线：GitHub main HEAD `e444b422148ed58e59243d2d2c9b1062ac78c531`（P3-2，源码包 965fc7d0）
- Swift 文件：116；审计文件：Models.swift(389)、BackupFile.swift(887)、Business.swift(Backup/Reminders)、SampleSeed.swift(273)、SaveHelper.swift(164)、ProfileView.swift(1070)、AIConfig.swift(306)、App.swift、ToolExpiry.swift、Sidebar.swift(ExportSheet)
- 本批只审计：未改 Swift、未执行清空/恢复、未启动 P4-1。

## 数据模型清单（7 个，App.swift Schema 注册一致）
Customer(name/term/phone?/createdAt，entries nullify 删客户保账)、LedgerEntry(amount Double/isExpense/category/note/date/isSettled/dueDate/customer?/channel/nature/isReconciled/recurringKey?)、TodoItem(title/detail/isDone/dueDate/createdAt/reminderDate/completedAt)、Memo(title/content/isPinned/createdAt/updatedAt)、RecurringRule(title/amount/isExpense/category/dayOfMonth/lastRunKey/uid?/createdAt)、Delivery(guestName/phone/address/items/amount/orderedAt/expectedAt/deliveredAt/feedback/createdAt)、ExpiryItem(name/expiresAt/isHandled/handledAt/createdAt)。
无任何 @Attribute(.unique) 主键约束；身份靠 SwiftData 内部 ID，备份靠客户名关联。

## 数据流
- 导出：Backup.json（Business.swift:420）拼 v5 JSON（version 写死 5，与 BackupFile.currentVersion=5 两处维护），拼不出返回 nil 不冒充成功；writeFile 原子写临时目录；ShareLink 分享。
- 恢复：snapshot(from:) 整份严格校验（版本>5 拒绝、坏行指名报错、金额>0 且<1e9、日期/布尔严格），校验不过现有数据不动；确认卡滑块确认；apply 关 autosave、deleteAll+insert+save 单事务，失败 rollback；成功后 Reminders.rescheduleAll 重排提醒（事务外）。
- 清空：ProfileView confirmationDialog 单层确认 → BackupFile.wipe 单事务删 7 类全表，失败回滚；成功后 seeded=false。
- SampleSeed：只追加，内容级重复保护（演示客户名≥2 或特征账目），同名客户挂靠不新建，失败只撤本批 undo 名单，seeded 成功后置位。
- API Key：AIKeychain（AIConfig.swift:64）kSecClassGenericPassword + AfterFirstUnlockThisDeviceOnly，界面只显后四位；备份 payload 无 Key 字段；审计文件内无 print/NSLog 输出 Key。特斯拉/语音令牌同为 ThisDeviceOnly。

## 风险分级
### P0：0 项（未见密钥泄漏、先删后导无回滚等不可恢复路径）
### P1
1. **客户电话静默丢失**：Customer.phone 存在（Models.swift:11），但导出 customerList 只写 name/term/createdAt（Business.swift），CustomerRow 无 phone、insert 不写 phone。导出→恢复一次全部客户电话变空，回执计数看不出来。触发：任何一次备份恢复。建议：v6 加 phone 字段，旧备份缺字段读 nil 兼容。需真机验证。
2. **同名客户恢复合并错位**：insert 用 [String:Customer] 按名建索引（BackupFile.swift insert），备份含同名客户时后者覆盖前者，全部账目挂到最后一位；账目关联本身靠 customerName 字符串。建议：备份加客户稳定 ID，账目引用 ID；或恢复前检测重名并警告。需真机验证（构造同名备份）。
### P2
3. **清空不取消系统提醒**：wipe 不调用 Reminders 清理（apply 有 rescheduleAll，wipe 没有），删掉的待办提醒到点照弹。建议 wipe 成功后 rescheduleAll([]) 或按前缀移除 pending。
4. **清空确认弱于恢复**：恢复用滑块确认，清空只有 confirmationDialog 一层点按（ProfileView.swift:118-126），且不可恢复。建议统一滑块或二次输入确认。
5. **CSV 预览明文**：ExportPreviewView 全文显示含金额/客户名，可一键复制到剪贴板（ProfileView.swift:972 起），不读 amountHidden 开关。建议隐藏开启时预览遮罩或进入前提示。
6. **备忘 updatedAt 不进备份**：MemoRow 只有 createdAt，恢复后 updatedAt=createdAt，排序/最近编辑信息丢失。建议随 v6 一并补。
7. **清空不处理配置与 Key**：wipe 只删业务 7 表，AI Key、主题、隐私开关保留——可能符合预期，但确认文案未说明，争议项交 ChatGPT 裁决是否明示。
### P3
8. 金额 Double 存储/JSON 往返精度（分币级误差理论存在，展示 %.2f 掩盖）。
9. plainDate 解析无时区（yyyy-MM-dd 按本地时区），跨时区恢复日期可能差一天；ISO8601 主路径无此问题。
10. 导出 version 写死 5 与 currentVersion 双处维护，升版易漏改一处。
11. 备份文件明文 JSON 含客户电话（配送）/地址，分享即全量外泄，无加密选项——产品取舍，登记。

## Muse 自审结论
备份恢复主链设计扎实：先校验后覆盖、单事务回滚、坏行不静默丢、提醒重排、Key 隔离均成立。真缺陷集中在字段覆盖（电话、updatedAt）、同名关联、清空善后（提醒/确认强度）。

## 交 ChatGPT 复核的争议项
- 电话丢失定 P1 还是 P0（静默、不可恢复，但不丢账目主体）。
- 清空保留 Key/配置是否需文案明示或一并清除选项。
- CSV 明文与金额隐藏开关的关系（导出本就是明文，预览是否算绕过）。
- 备份明文无加密是否接受。

## P4-1~P4-4 建议顺序
P4-1 字段补齐（phone+updatedAt，格式 v6 兼容旧版）→ P4-2 同名客户 ID 化关联 → P4-3 清空善后（取消提醒+确认升级）→ P4-4 CSV 预览隐私+真机全量回归（导出→清空→恢复计数与字段核对、坏文件、重复导入）。

## NOT VERIFIED
真机恢复/清空运行期行为、写盘失败注入回滚、同名备份实测、跨时区日期、提醒残留实弹——均未实测，不得标 PASS。
