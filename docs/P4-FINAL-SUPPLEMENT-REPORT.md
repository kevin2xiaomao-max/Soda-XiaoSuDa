# Soda P4 最终收官补充报告

基线源码包：cbf779d7（实施起点 19d78005）｜ App 版本：1.0.0 ｜ 备份格式：v6（`BackupFile.currentVersion = 6`）
Swift 文件：118（未增删）｜ 本补充报告为 P4 五项补充的最终口径，覆盖 P4-1～P4-4 报告中被替代的条目。

## 1 测试精度（DataSafetySelfCheck）

| 项 | 做法 | 证据（自检输出） |
| --- | --- | --- |
| 金额精确 Double | 全字段指纹中金额改输出 `Double.bitPattern`（16 进制），逐位比较；样本含 123.45 / 234.56 / 987.65 / 96 / 2800，以及二进制不精确的 `0.1 + 0.2`（0.30000000000000004） | `导出恢复冷启动逐字段(精确Double/日期) · 金额精确=true … 逐字段差异=无` |
| 日期精确比较 | 指纹中日期改输出 `timeIntervalSinceReferenceDate.bitPattern`，逐位比较；样本含 `.125 / .25 / .5` 小数秒（客户创建、账目日期 / 约定收款日、待办到期 / 提醒 / 完成、备忘 updatedAt、规则、配送、临期） | `日期精确=true 待办日期精确=true Memo.updatedAt=true`；v1–v5 恢复的账目日期与 ISO 解析期望值 `==` 精确相等 |
| 区分注入异常与真实持久化失败 | `BackupFault.injected(stage)` 归「注入异常」；其它错误归「真实持久化失败」。迁移回填、五阶段注入、清空事务、清空失败验提醒都分别输出两项 | 全部 9 条负向用例：`注入异常=true 真实持久化失败=false`（且 stage 与请求一致） |
| 注入后真实落盘仍健康 | 迁移注入失败后正常回填成功；连续 5 次注入失败后同一上下文整份恢复成功 | `故障注入后正常恢复 · 客户=["新客户"]` |
| 无法模拟 | 打印 NOT RUN 行，不计入 PASS | 3 条，见第 5 节 |

自检合计（真机 run，内存库，未触碰真实账本）：**PASS 25/25 · NOT RUN 3（不计入）**。
覆盖：迁移回填 1；导出恢复 1；五阶段注入 5 + 故障后正常恢复 1；v1–v5 及校验 8；清空事务 1；CSV 4；提醒隔离 4。

## 2 清空文案（ProfileView 确认框）

新文案（实测截图与元素表一致）：
「客户、账目、待办、备忘、周期规则、配送单和临期货这七类数据都会被删掉，没法恢复；待办提醒也会一并撤掉。AI 服务的 Key 配置、主题与外观、隐私显示这些设置会保留，不用重新设置。」
- 七类删除数据逐一点名 + 「待办提醒也会一并撤掉」+ 保留项三点（AI Key / 主题与外观 / 隐私显示）。
- 行为未改：`Button("全部清空", role: .destructive) { clearAll() }`、取消 `Button("算了", role: .cancel) {}` 空闭包；`clearAll()` 成功才 `seeded = false` + 成功触感，失败 `SaveHelper.report` 不置 seeded、不跳成功反馈。
- 真机（23:53:18 run）：设置 → 数据管理 → 清空全部数据，确认框元素表 `[0] 清空全部数据？ / [1] 新文案 / [2] 全部清空`；**未点「全部清空」**，真实账本与演示数据未动。

## 3 提醒测试（隔离环境，无固定 PASS）

- 上一轮的固定 PASS `notifyContractNote()` **已删除**；合计只统计真实执行断言的 25 项。
- 新增 `ReminderBackend` 协议 + 默认 `SystemReminderBackend`（包 `UNUserNotificationCenter.current()`，生产行为不变）；`Reminders.rescheduleAll(_:backend:)`、`BackupFile.apply/wipe(..., reminderBackend:)` 支持注入。
- 自检用 `StubReminderBackend`（内存待挂列表 + 授权状态 + 撤除 / 新增记录，带锁），**不触碰系统通知中心**：
  1. `提醒撤除(隔离 · 仅 todo-) · 撤除=["todo-1.0","todo-2.0"] 剩余=["morning-brief-9"] 新增=0` —— `rescheduleAll([])` 只撤 `todo-` 前缀，晨报通知保留。
  2. `清空失败不撤提醒(隔离) · 注入异常=true 真实失败=false 撤除=0 待挂=3 差分=无` —— 写盘失败时一条提醒都不撤，数据逐位不变。
  3. `清空成功撤提醒(隔离) · 空库=true 撤除=["todo-a","todo-b"] 剩余=["morning-brief-9"] 新增=0` —— 清空成功才撤 todo 提醒。
  4. `恢复重排提醒(隔离 · 授权/拒绝) · 授权撤旧排新=true 拒绝只撤不排=true` —— 恢复时先撤旧 `todo-` 再按恢复出的待办重排；未授权只撤不排。

## 4 CSV 补测（复制 / 文件 / 预览期间切换隐藏）

- 抽出预览页同一路径：`Backup.copyToPasteboard(_:)`（`UIPasteboard.general.string = text`）、`Backup.writePreviewFile(text:named:)`（临时目录同路径原子覆盖，CSV 带 BOM）；`ExportPreviewView` 的复制 / 写文件都改调这两处。
- `ExportPreviewView` 新增 `stableFileName`：文件名只在本次预览定一次，隐藏开关切换导致 body 重算时仍写同一路径，分钟翻转也不会在临时目录留下旧明文文件。
- 自检（25/25 中 4 项 CSV）：
  1. `CSV 隐藏不绕过 · 遮罩=true 无明文金额=true 明文档正常=true 行数一致=true`（隐藏文本不含 1234.50 / 88.80 / ¥500 / 88.8 元 / ¥12）。
  2. `CSV 复制内容(隔离剪贴板) · 明文档一致=true 隐藏档一致=true 无明文残留=true` —— 写入系统剪贴板后逐字读回核对。
  3. `CSV 文件内容(临时文件) · 落盘=true BOM=true 内容一致=true 无明文残留=true` —— 读原始字节核对 UTF-8 BOM（EF BB BF）与正文逐字一致。
  4. `CSV 预览期间切换隐藏无残留 · 切换前有明文=true 同路径覆盖=true 文件无明文=true 剪贴板无明文=true 无多余文件=true` —— 先显后隐：同一文件名被遮罩文本覆盖，文件与剪贴板均无明文，临时目录同前缀文件只有一个。
- 修复记录：首轮自检 `BOM=false` 为误判——`String(contentsOf:)` 会自动吞掉 BOM；改为读 `Data` 原始字节后 `BOM=true`。产品代码未因此改动。
- 真机（23:53:05 run，隐藏=开）：设置 → 导出 CSV，预览标题「CSV 预览」，页眉 `[1] 把 CSV 存成文件 / [2] 复制 / [3] 关闭导出`，截图金额列全部 `••••`，行与分类/备注完整；存文件按钮已出现（说明稳定文件名落盘成功）。

## 5 交付：Build 与 CI 分开、NOT RUN 全列

### Build（本地 build 工具）
- **PASS**：最终源码（App.swift 已恢复 `-p4-tests` 门控、无临时取证代码，grep `TEMP-` 在 Swift 文件 0 命中）编译通过；此前自检临时无条件运行版本同样编译通过。
- 临时改动已还原：取证期间把 App.swift 的 `-p4-tests` 门控临时改为无条件 `DataSafetySelfCheck.run()` 以抓取自检日志（run 工具不能传启动参数），取证后恢复原样并重新 Build。

### CI
- **NOT RUN**：本项目环境没有 CI 流水线 / 无 shell，未执行任何 CI 任务；以上仅为本地 build 工具结果。

### 源码包 SHA-256
- **NOT RUN**：无 shell，无法访问宿主源码目录打包与哈希；需宿主侧对源码包自行计算 SHA-256。

### 改动清单（本轮 6 个 Swift 文件）
1. `Business.swift`：`import UIKit`；`ReminderBackend` / `SystemReminderBackend`；`Reminders.rescheduleAll(_:backend:)`；`Backup.copyToPasteboard`、`Backup.writePreviewFile`。
2. `BackupFile.swift`：`apply` / `wipe` 增加 `reminderBackend`（默认系统后端，生产行为不变）。
3. `ProfileView.swift`：清空确认文案（七类 + 提醒 + 保留 Key/主题/隐私）；`ExportPreviewView` 复制/写文件改用共享入口 + `stableFileName`。
4. `DataSafetySelfCheck.swift`：位精确金额/日期、注入异常与真实失败分类、CSV 复制/文件/切换测试、隔离提醒桩 4 项、3 条 NOT RUN、删除固定 PASS。
5. `App.swift`：仅取证期临时改后已还原（最终与基线一致）。
6. 未改：主题 / 侧栏 / 导航 / AI / Keychain / 金额 UI / 侧栏 ExportSheet 结构；未删库、未动真实账本、未启动 P5。

### NOT RUN 全列（含分级）
- **L3（宿主/环境不可得）**：源码包 SHA-256；CI 流水线。
- **L3（真机路径，护栏不执行）**：真机「全部清空」成功执行与系统通知中心待挂请求实际撤除；真机整链 备份 JSON 导出 → 杀进程冷启动 → 导入 → 覆盖恢复 → 逐字段对比；真实旧备份文件导入；AI Key 实际保留（当前未填 Key）。
- **L2（仅内存库/隔离桩）**：真实磁盘满 / 只读库导致的真实持久化失败；真实旧库失败回滚；系统通知中心（全部提醒测试为隔离桩）；清空写盘失败真机弹窗。
- **L1（系统弹层不可驱动）**：清空确认框「算了」按钮点击（取消零操作为源码空闭包）；CSV「把 CSV 存成文件」分享面板实际分享；预览打开期间在真机 UI 切换隐藏（已由隔离自检 `CSV 预览期间切换隐藏无残留` 覆盖）。
- **L1（本轮 run 配额 5/5 用完）**：隐藏开关拨回关后的冷启动今天页截图复核（拨回已在步骤元素表确认 `隐藏收款金额 = "0"`，并写入 UserDefaults）。
- 自检副作用说明：只在 `-p4-tests` 启动参数下运行；本轮取证临时无条件运行过一次，内存库与隔离桩之外仅「复制内容」用例写入 / 读回系统剪贴板（内容为测试 CSV 遮罩文本），正常启动不执行。
