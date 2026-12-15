# P4-1 数据身份化（v6）报告

基线源码包：19d78005 ｜ 版本：1.0.0 ｜ Swift 文件：118（新增 DataSafety.swift / DataSafetySelfCheck.swift）

## 目标
Customer 持久化 UUID（旧库迁移回填、重启不变）、phone 全链、账目 customerID、Memo.updatedAt、备份版本统一常量；v1–v5 兼容、旧同名歧义删数据前拒绝、重复/悬空报错。

## 改动
| 文件 | 改动 |
| --- | --- |
| Models.swift | `Customer.uid: String?`（可选属性，轻量迁移旧行为 nil；`init` 未给则自动生成 UUID）。`Memo.init` 增加可选 `updatedAt`（缺省 = createdAt）。 |
| DataSafety.swift（新） | `CustomerMigration.backfill(context:injectFailure:)`：查全部客户，空/空白 uid 补 `UUID().uuidString`，一次 `context.save()`；无空编号直接返回 0 不写盘；失败 `rollback()` 并返回 error。 |
| LaunchGate.swift | 开库完成后在主上下文执行回填；失败弹「客户编号没补上」提示（原数据未动、重启再试）。 |
| Business.swift | `Backup.json`：customers 写 `uid`、`phone`；entries 写 `customerID`（`customer?.uid`）；memos 写 `updatedAt`；根 `version` 改用 `BackupFile.currentVersion`（不再散落数字）。 |
| BackupFile.swift | `BackupSnapshot` 行结构加 `uid` / `phone` / `customerID` / `updatedAt`（旧版读为空，恢复时退回旧规则）；`currentVersion = 6`；`Failure` 新增 `duplicateCustomerID` / `ambiguousCustomerName` / `danglingCustomerID`，文案均写「现有数据没动」。 |
| Privacy.swift | 抽出 `Privacy.scrubbed(_:when:)`（显式档位擦除），原 `scrub` 委托它；供 CSV 自检指定档位而不改全局开关。 |
| GlobalSearchView.swift | 客户搜索补 `phone` 与地址行（和客户簿同口径）。 |
| App.swift | 启动参数 `-p4-tests` 触发 `DataSafetySelfCheck.run()`（与既有 `-voice-tests` 同模式，不改变正常启动）。 |
| DataSafetySelfCheck.swift（新） | 全部内存库自检 19 项（不碰真实账本）。 |

## phone 全链
- 建档：CustomersView `AddCustomerView` 电话输入 → `Customer(phone:)`。
- 拨号：CustomerCard「打电话」→ `tel://`，未记电话时原地补录 `customer.phone` 并落盘。
- 搜索：CustomersView 本页筛选 + GlobalSearchView 全局搜索均含 `phone`。
- 备份/恢复：`Backup.json` 写 `phone`，`snapshot` 读 `phone`（空 → nil），`insert` 还原。

## 校验位置（删数据之前）
`BackupFile.snapshot(from:)` 末尾 `validate(&snapshot)` 在 `apply` 任何删除之前完成：
- 重复客户 uid → `duplicateCustomerID`（指出第 i / 第 j 条）。
- v1–v5 客户同名（≥2 位）→ 直接 `ambiguousCustomerName` 拒绝（即使没有账目引用也拒绝）。
- 账目带 `customerID` 但客户里找不到 → `danglingCustomerID`（指出第 i 条与编号）。
- v6 同名客户：账目各带自己的 `customerID` 允许；账目只写名字且该名字对应多位客户 → `ambiguousCustomerName` 拒绝。
- 旧版账目写名但客户簿没有该名字 → 保留旧行为记散客并计数（回执可见）。
- 没写 `version` 按 v1；版本 > 6 → `tooNew` 拒绝。

## 真机证据（回填 / 重启不变）
- 首次冷启动（23:31:43）：回填 8 位客户，最小 createdAt 客户编号 `3F860E6C-C569-4EED-92A2-6B7CF2CCCCEB`。
- 再次冷启动（23:36:31）：回填 0 条，同一客户编号仍为 `3F860E6C-C569-4EED-92A2-6B7CF2CCCCEB` → 重启不变、不重复写。
- 上述两次用临时取证打印读取，取证后已从 LaunchGate.swift 删除（Swift 文件无残留），重新 Build PASS。
- 自检（内存库）：`迁移回填(UUID/失败回滚/重启不变) PASS · 失败注入回滚=true 回填=1 重启后同编号=true 再跑写入=0`。

## 自检（兼容与拒绝，内存库）
- `v1–v5 兼容 PASS · v1=true v2=true v3=true v4=true v5=true`（旧版恢复自动补 UUID、按名挂账、Memo.updatedAt=createdAt）。
- `无版本号当 v1 PASS · version=1`
- `旧版同名歧义拒绝 PASS · 这份备份里有 2 位客户都叫「同名店」…现有数据没动。`
- `v6 同名按 ID 允许 PASS · 客户 2 位`
- `v6 同名无 ID 拒绝 PASS · 同名歧义报错`
- `重复客户编号报错 PASS · 重复编号报错`
- `悬空 customerID 报错 PASS · 悬空引用报错`
- `旧版散客兼容 PASS · orphan=1 客户=散客`

## NOT RUN（本批）
- 真实旧库（含旧版备份文件）从文件导入恢复的整条 UI 流程（L3）。
- 迁移真机「失败回滚」路径（仅内存库注入，L2）。
