# P4-3 清空（事务 / 提醒撤除 / 文案）报告

> 收官补充：提醒测试与清空文案以 `P4-FINAL-SUPPLEMENT-REPORT.md` 为准（固定 PASS 已作废，改为隔离桩真实断言；文案扩写为七类数据 + 提醒撤除 + 保留 AI Key / 主题与外观 / 隐私显示）。

基线源码包：19d78005 ｜ Swift 文件：118

## 目标
清空成功后 `rescheduleAll([])` 清提醒；文案写明保留 Key 配置；取消零操作；失败不假成功。

## 改动
| 文件 | 改动 |
| --- | --- |
| BackupFile.swift | `wipe(context:injectFailure:rescheduleReminders:reminderBackend:)`：关 autosave → `deleteAll` → 注入点（仅自检）→ `save`，同一事务；抛出 `rollback()` 原样抛。**写盘成功之后**才 `Reminders.rescheduleAll([], backend:)`（事务之外，通知问题不被报成清空失败）。 |
| ProfileView.swift | 确认框文案：客户/账目/待办/备忘/周期规则/配送单/临期货七类都会被删、没法恢复；待办提醒一并撤掉；AI 服务 Key 配置、主题与外观、隐私显示设置保留。`clearAll()`：成功才 `seeded = false` + 成功触感；catch 走 `SaveHelper.report(what:"清空数据")`，不置 seeded、不跳成功反馈。取消按钮 `Button("算了", role: .cancel) {}` 空闭包。 |

## 真机验证（run，不改真实账本）
- 确认框标题「清空全部数据？」、新文案、`Button "全部清空"`；**未点「全部清空」**，真实账本保持演示数据不变。
- 取消路径：确认框按钮不入元素表（系统确认框、run 点击限制），取消零操作由源码确认（空闭包、无任何写操作）。

## 自检（内存库 + 隔离桩）
- `清空事务(注入失败原样/成功清空) · 注入异常=true 真实失败=false 差分=无 成功后空库=true`
- 提醒改由 `P4-FINAL-SUPPLEMENT-REPORT.md` 第 3 节隔离桩测试真实断言：失败不撤提醒、成功只撤 `todo-` 前缀、恢复重排（授权/拒绝）。
- ~~`清空提醒契约 PASS`（固定 PASS）~~ 已作废：固定 PASS 不计运行测试。

## NOT RUN（本批）
- 真机「全部清空」实际执行 + 系统通知中心待挂请求实际被撤除的观察（护栏不动真实账本；L3）。
- 真机清空写盘失败提示（需真实磁盘故障，L3）。
- 确认框「算了」按钮点击（系统确认框按钮不入元素表，run 无法点，L1）。
