# P4-3 清空（事务 / 提醒撤除 / 文案）报告

基线源码包：19d78005 ｜ Swift 文件：118

## 目标
清空成功后 `rescheduleAll([])` 清提醒；文案写明保留 Key 配置；取消零操作；失败不假成功。

## 改动
| 文件 | 改动 |
| --- | --- |
| BackupFile.swift | `wipe(context:injectFailure:rescheduleReminders:)`：关 autosave → `deleteAll` → 注入点（仅自检）→ `save`，同一事务；抛出 `rollback()` 原样抛。**写盘成功之后**才 `Reminders.rescheduleAll([])`（事务之外，通知问题不被报成清空失败）。 |
| ProfileView.swift | 确认框文案补齐：客户/账目/待办/备忘/周期规则/配送单/临期货都会被删、没法恢复；待办提醒一并撤掉；**AI 服务的 Key 配置会保留，不用重新填**。`clearAll()`：成功才 `seeded = false` + `Haptics.warning()`；catch 走 `SaveHelper.report(what:"清空数据")`，不置 seeded、不跳成功反馈。取消按钮 `Button("算了", role: .cancel) {}` 空闭包。 |

## 真机验证（run，不改真实账本）
- 设置 → 数据管理 → 清空全部数据（23:38:58）：确认框标题「清空全部数据？」，正文实测显示：
  「客户、账目、待办、备忘、周期规则、配送单和临期货都会被删掉，没法恢复；待办提醒也会一并撤掉。AI 服务的 Key 配置会保留，不用重新填。」
  元素表 `[0] 标题 / [1] 正文 / [2] Button "全部清空"`。
- **未点「全部清空」**，真实账本保持演示数据不变（随后启动今天页仍显示今日待办 3 件、待收 6 笔 ¥57,755.30）。
- 取消路径：确认框按钮不入元素表（系统确认框、run 点击限制），取消零操作由源码确认（空闭包、无任何写操作；presenting 本身只改 `confirmingClear` 状态）。

## 自检（内存库）
- `清空事务(失败不变/成功清空) PASS · 失败注入回滚=true 差分=无 成功后空库=true`
  - 注入失败：抛出、7 张表全字段指纹与清空前逐行相同（差分无）。
  - 正常清空：成功后全部表 0 条。
- `清空提醒契约 PASS · wipe(默认 rescheduleReminders:true) → Reminders.rescheduleAll([])`
  - 源码链：`wipe` save 成功 → `Reminders.rescheduleAll([])` → 取消全部 `todo-` 前缀待挂通知，upcoming 为空直接 return（不再申请权限、不再排新通知）。

## NOT RUN（本批）
- 真机「全部清空」实际执行 + 系统通知中心待挂请求实际被撤除的观察（护栏：不跳失败测试但不动真实账本；清空成功会删演示数据，本轮未执行，L3）。
- 真机清空写盘失败提示（需磁盘故障注入，L3）。
- 确认框「算了」按钮点击（系统确认框按钮不入元素表，run 无法点，L1）。
