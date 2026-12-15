# P4-4 CSV 隐藏不绕过与导出恢复冷启动对比报告

> 收官补充：复制内容 / 文件内容 / 预览期间切换隐藏已由隔离自检覆盖（见 `P4-FINAL-SUPPLEMENT-REPORT.md` 第 4 节）；`ExportPreviewView` 改用共享复制 / 写文件入口与稳定文件名。
> 本轮修正（P4 收官修正）：本文原写「隔离剪贴板」有误——当时自检实际读写的是系统 `UIPasteboard.general`。现已在 `Business.swift` 加入 `PasteboardBackend` / `SystemPasteboardBackend`，自检用 `StubPasteboardBackend`，用例名改为 `CSV 复制内容(Stub 剪贴板隔离)`，自检对真实剪贴板零读写；预览页复制行为不变。见 `P4-CLOSE-TEST-REPORT.md`。

基线：cbf779d7 ｜ 实施起点：19d78005 ｜ 补充源码包：3eb0b293（用户提供，未独立核实）｜ Swift 文件：118

## 目标
CSV 隐藏时预览 / 复制 / 存文件都不绕过；导出 → 冷启动 → 恢复逐字段对比。

## 改动
| 文件 | 改动 |
| --- | --- |
| Business.swift | `Backup.csv(entries:maskAmounts:)`：隐藏时金额列写 `Privacy.mask`，分类/客户名/备注经 `Privacy.scrubbed(_:when:)` 遮罩金额文本；行数不变。新增 `Backup.copyToPasteboard` / `Backup.writePreviewFile` 供预览页与自检共用。本轮：`copyToPasteboard` 增加可注入 `PasteboardBackend`（默认写 `UIPasteboard.general`）。 |
| ProfileView.swift | `ExportPreviewView` 的落文件 `.task(id: text)` + `stableFileName`：隐藏开关变化 → `text` 变化 → 同路径重写，预览 / 复制 / 临时 CSV 文件三处同为遮罩文本。 |
| Privacy.swift | `scrubbed(_:when:)` 显式档位擦除（自检不改全局开关；切换测试用全局开关并在结束后还原）。 |

## 真机验证（run，隐藏=开）
- 设置 → 隐藏收款金额 = 开 → 数据管理 → 导出 CSV → 预览截图：金额列全部 `••••`，无明文金额；页眉 `[1] 把 CSV 存成文件 / [2] 复制 / [3] 关闭导出`，存文件按钮存在。
- 验证后已把「隐藏收款金额」拨回关（步骤元素表 `= "0"`）。

## 自检（内存库 + Stub 剪贴板 / 临时文件）
- `CSV 隐藏不绕过`、`CSV 复制内容(Stub 剪贴板隔离)`、`CSV 文件内容(临时文件)`、`CSV 预览期间切换隐藏无残留` 四项全 PASS（本轮真机 run：PASS 25/25 · NOT RUN 3）。
- `导出恢复冷启动逐字段(精确Double/日期) PASS · 逐字段差异=无`（详见 P4-2 与收官补充报告）。

## NOT RUN（本批）
- 真机点击「复制」动作本身与分享面板实际分享（按钮存在；内容一致性由 Stub 隔离自检同一入口覆盖）。
- 真机整链 备份 JSON 导出 → 杀进程冷启动 → 导入 → 覆盖恢复 → 逐字段对比（自检为内存库等价冷启动，L3）。
- 预览打开期间在真机 UI 切换隐藏（由隔离自检覆盖，L1）。
