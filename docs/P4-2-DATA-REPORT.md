# P4-2 恢复 ID 化与回滚报告

基线源码包：19d78005 ｜ Swift 文件：118

## 目标
恢复按 UUID 映射（同名客户分别恢复）；失败回滚原数据不变；五阶段故障注入验证无半批残留。

## 改动
| 文件 | 改动 |
| --- | --- |
| BackupFile.swift | `apply(_:context:faultStage:rescheduleReminders:)`：关 autosave，`deleteAll` → `insert`（客户先建并按 uid 建索引 `customersByID`，账目优先 `customerID` 挂账、空则退回名字）→ `save`，同一事务；任何抛出 `context.rollback()` 后原样抛出。`faultStage` 仅自检注入，默认 nil 不影响生产。`insert` 也接受 `faultStage`：`.insertCustomers` / `.insertEntries` / `.insertOthers` 三个注入点。 |
| BackupFile.swift | `BackupStage` / `BackupFault`（自检注入用）；`validate` 删数据前完成（见 P4-1）。 |
| DataSafetySelfCheck.swift（新） | 五阶段故障注入 + 连续失败后正常恢复 + 冷启动新库逐字段对比。 |

## 恢复映射
1. 客户：`Customer(name:term:phone:createdAt:uid:)`，uid 为空（v1–v5）时由 init 生成新 UUID 并落盘；uid 非空原样恢复。
2. 账目：`customerID` 非空 → `customersByID[customerID]`；否则 `customersByName[name]`；否则 nil（散客，仅旧版兼容路径，已计数）。
3. 提醒：写盘成功后才 `Reminders.rescheduleAll(restored)`，放在事务外，通知失败不误报恢复失败。

## 证据（内存库自检，19/19 PASS）
### 导出 → 冷启动新库恢复 → 逐字段
`导出恢复冷启动逐字段 PASS · 版本=6/6 同名分别恢复=true Memo.updatedAt=true 逐字段差异=无`
- 源库 3 客户（两位同名「同名便利店」uid=uid-same-A / uid-same-B，phone 不同）、3 账目、1 待办、1 备忘（updatedAt=createdAt+50s）、1 规则、1 配送、1 临期货。
- 导出 JSON 后新建内存容器（等价冷启动新库）恢复，指纹函数覆盖 7 张表全部持久化字段（含 uid/phone/customerID 关系/updatedAt/recurringKey），逐行对比无差异。
- 两位同名客户各自恢复，A 的账挂 uid-same-A / phone 13800000001，B 的账挂 uid-same-B / phone 13800000002。
- 导出 `version` 与 `BackupFile.currentVersion` 一致（6）。

### 五阶段故障注入（对同一原库连续注入，每次核对原库指纹）
| 阶段 | 结果 |
| --- | --- |
| delete | PASS · 抛出=true 差分=无 残留=false |
| insertCustomers | PASS · 抛出=true 差分=无 残留=false |
| insertEntries | PASS · 抛出=true 差分=无 残留=false |
| insertOthers | PASS · 抛出=true 差分=无 残留=false |
| save | PASS · 抛出=true 差分=无 残留=false |
| 故障后正常恢复 | PASS · 客户=["新客户"] |

- 每次注入后：原库全字段指纹与注入前逐行相同（差分无）；目标快照独有的「新客户 / 新备忘」一条不留（无半批残留）。
- 连续五次失败后同一上下文仍可正常完成整份恢复（证明 rollback 后上下文干净）。

## 调试记录
- 首次自检运行崩溃（SIGTRAP，SwiftData 内部栈，位于 `populateSample` 的 `forEach`）：自检脚手架的内存 `ModelContainer` 在 `ModelContext` 仍存活时被释放。修复仅在自检文件保留容器引用（`retainedContainers`），未改任何生产逻辑；后续运行 19/19 PASS。

## NOT RUN（本批）
- 真机真实账本上的故障注入（护栏禁止；仅内存库自检，L2）。
- 真机 UI：导出文件 → 杀进程冷启动 → 从文件导入 → 拖滑块覆盖恢复 → 回执文案（L3）。
- 恢复写盘失败时真机弹窗提示（L2/L3）。
