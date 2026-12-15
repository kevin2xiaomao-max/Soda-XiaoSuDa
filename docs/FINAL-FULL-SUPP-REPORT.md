# Soda Final｜全量补测验收包（只验收，不改代码，待复审）

日期：2026-12-16
基准提交：`0c29307`（用户提供；B-1 已收官不再改）
本轮性质：一次性全量补测取证；**0 代码改动**；未启动 P5。

## 1. 基线与改动

- Swift 源码：**0 改动**（118 个 .swift 与基线一致），本轮未调用 set_build_setting；build 在未编辑源码上直接 **Build succeeded**（Swift 5 模式 / minimal strict concurrency / -Onone）。
- 本环境无 git / shell：无法独立解析 `0c29307` 完整 SHA 或与历史基线（cd8477e0 / a3889468）的祖先关系；**未静默更换基线**，仍按用户给定的 `0c29307` 记录。
- 本轮仅新增本报告资产 `FINAL-FULL-SUPP-REPORT.md`；未写任何项目 Swift 文件。

## 2. 真机执行记录（run 5/5，全部 outcome=running，无崩溃）

每 run 工具上限 8 步；底栏 Tab 条与「＋」不进入元素表，无法驱动四 Tab 切换。

| Run | 步骤 | 结果 |
|---|---|---|
| R1 | 冷启动 10s（无步骤） | **PASS**：开屏退净 → 今天页（浅色+毛玻璃）；金额隐藏=开（收款卡 ••••、待收 7 笔 / •••• 没收、眼睛按钮在）；底部 4 Tab + ＋ 正常；日志无异常 |
| R2 | 侧栏→设置→滚动→「导出 CSV」 | **PASS**：设置首屏「隐藏收款金额」=1、「隐私显示、样张已隐藏金额」、「主题与外观、浅色」、「周期提醒、1 条」；滚后：导出 CSV / 备份与恢复 JSON / 示例数据已载入（禁用）/ 清空全部数据 / 版本 1.0.0；CSV 预览页头「把 CSV 存成文件 / 复制 / 关闭导出」，正文金额列全部 `••••`、备注无明文金额，列头正常 |
| R3 | 侧栏→设置→滚动→主题与外观→「深色」 | **PASS**：外观页立即整页转深色（页底近黑、行卡深色、主文字浅、次级灰、绿勾），样张「当前样张：毛玻璃 · 按所选材质」、样张金额遮罩 ••••；背后设置行值同步「主题与外观、深色」 |
| R4 | 同路径→外观页（深色）→「浅色」 | **PASS**：立即整页浅色一致（白底/白卡/深字/绿勾/浅色样张），设置行值回「主题与外观、浅色」；**原状态恢复**（浅色+毛玻璃） |
| R5 | 侧栏→AI 助手→「整理今天待办」 | **PASS**：AI 助手欢迎页四入口齐全（查一下今天收入 / 整理今天待办 / 识别一张小票 / 分析经营情况）+ 提示「Soda 先把要记的列出来，你点了确认才写进账本。」；状态行「DeepSeek · deepseek-flash · 没填 API Key」+ 去设置；点「整理今天待办」生成 5 张「确认卡 · 待办」+ 「全部记进账本 / 都不要」，欠款卡金额显示 ••••（金额隐藏生效）；**未点确认 → 零写入** |

## 3. 逐项验收结论（10 项清单）

| # | 项目 | 结论 | 依据 |
|---|---|---|---|
| 1 | Tab 高亮清高亮 | **NOT RUN（缺真机证据）** | 底栏 Tab 不入元素表，本轮无法触发切 Tab。静态核对：ContentView.swift `.onChange(of: shell.tab)` → `shell.clearRecentSidebarEntry()`；Sidebar.swift 该方法清 `lastOpened` 并删 `sidebar.lastOpened` 键（无新增状态源）；SidebarView `.onChange(of: shell?.lastOpened)` → `syncActiveEntry()`，设置/记一笔映射为空时置空胶囊。R3/R4 中间接证：进设置后侧栏行值/高亮随 `lastOpened` 走，未见残留 |
| 2 | 深色三材质 | **部分 PASS（1/3）** | 「深色 + 毛玻璃」R3 真机 PASS（页底/行卡/文字/样张一致，金额遮罩）。**「深色 + 液态」「深色 + 纯白实色」NOT RUN**（每 run 需 7 步到达外观页，仅剩 1 步可点，两档材质 + 恢复需额外 run，本轮 5/5 已用尽）。静态：ThemeTokens.swift `ThemeMaterial.resolved(role:reduceTransparency:)` 矩阵（liquid: 重点卡 liquid / 普通卡降 frosted / 浮动胶囊 liquid / 列表行 solid；frosted→frosted；solid→solid；降透明度→solid），`ThemeSurfaceModifier.surface` 三档分支齐备 |
| 3 | AI 四入口确认写入 | **部分 PASS（展示与确认卡）/ 确认写入 NOT RUN** | R5：四快捷入口 + 待办确认卡 + 「全部记进账本」按钮真机 PASS，未确认零写入。**未点「全部记进账本」**（会改写演示待办日子，本轮不做业务写入）；记账解析 / 改账确认卡 / OCR 入口 / 语音入口未逐条取证。静态：`saveAll()` 仅在「全部记进账本」调用；改账仅「就改这一笔」→ `EditApplier.apply` + `SaveHelper.save`，失败恢复快照；「都不要」/取消零写入 |
| 4 | 备忘 / 客户 / 配送 / 工具 页面 | **NOT RUN** | 五个侧栏入口在 R2 侧栏列表可见（[7] 备忘 / [8] 客户簿 / [9] 外卖配送 / [10] 小工具 / [11] 晨报播报），**未进入页面**；每页需独立 run（本次 run 已用尽）。静态：SidebarPageHost 映射（memos→MemoPageView、customers→CustomersView(asPage:true)、deliveries→DeliveryListView(isSheet:false, asPage:true)、tools→ToolsHubView(asPage:true)） |
| 5 | 金额隐藏 | **PASS（显示层，开关未改）** | R1 今天页遮罩；R2 设置开关=1 / 隐私显示行值「样张已隐藏金额」/ CSV 预览金额列 `••••` 且备注无明文；R5 AI 待办卡「欠款 ••••」。**未切换开关**（保持开），关闭态未取证。静态：金额统一走 `Privacy.money / text / scrub`；`Backup.csv(entries:maskAmounts:)` 默认读全局开关 |
| 6 | JSON 往返 UI | **NOT RUN** | 入口「备份与恢复 JSON」R2 可见；写入需要文件选择器 / 分享面板，run 工具不能驱动系统面板；按数据安全原则**未导出写文件、未恢复**。静态：BackupFile v6、`snapshot(from:)` / `apply` 五阶段事务、uid/customerID 校验（重复编号 / 悬空 / 同名歧义拒绝） |
| 7 | 清空真实通知 | **NOT RUN** | 会清真实演示账本并发真实 UNUserNotificationCenter 撤除，本轮不执行；`-p4-tests` 隔离桩自检需启动参数，run 工具不能带参数。入口「清空全部数据」+ 确认弹窗文案（含「待办提醒也会一并撤掉」）R2 可见。静态：`ProfileView.clearAll()` → `BackupFile.wipe(context:)`（删+存事务，失败回滚、不置 seeded、不跳成功反馈）→ `reminders.rescheduleAll([])` 仅撤 `todo-` 前缀，晨报通知保留 |
| 8 | CSV 复制文件 | **部分 PASS** | 预览页真机 PASS（遮罩金额、行数完整、页头「把 CSV 存成文件 / 复制 / 关闭导出」）；`.task(id: text)` 已写临时 CSV（带 BOM 由 `writePreviewFile` 负责）。**未点「复制」**（避免覆盖用户真实剪贴板）与**未点「存成文件」**（系统分享面板无法驱动）；字节级 BOM/内容一致未取证。静态：`Backup.copyToPasteboard` / `writePreviewFile` 与自检 6b/6c/6d 同源 |
| 9 | 冷启动重启 | **PASS** | R1 冷启动正常（运行 10.2s 无崩溃、峰值 +75MB）；R4 冷启动读到「主题与外观、深色」（R3 写入持久化），R5 冷启动为浅色（R4 写回）——外观持久化与重启保持正常；演示数据未变（R5 待办仍为原 5 条计划项） |
| 10 | 磁盘失败保护 | **NOT RUN（真实写盘失败无法在本环境制造）** | 静态核对：`BackupFile.apply` 五阶段（清空/写客户/写账目/写其余/落盘）注入异常逐阶段 rollback，逐字段指纹比较；`CustomerMigration.backfill` 注入失败 rollback 后编号回空、下次启动重试；`wipe` 注入失败原数据不变；`SaveHelper.report` 失败不假成功（清空/载入示例/改账/确认卡） |

## 4. 数据安全声明（本轮）

- 未清空、未恢复备份、未载入示例、未导出写文件到「文件」；未读写真实剪贴板；未触碰系统通知中心。
- 唯一状态变化：外观「浅色→深色→浅色」（R3/R4），收尾为**浅色 + 毛玻璃 + 金额隐藏=开**，与开测前一致；材质未改。
- 业务数据零写入（R5 确认卡未确认；演示数据 8 客 / 15 账 / 8 待办 / 6 配送 / 6 备忘 / 1 规则保持）。
- R2 CSV 预览页按设计在临时目录写了一份遮罩文本 CSV（`writePreviewFile`），不涉及用户数据目录。

## 5. 本轮新发现 / 风险

- 无 FAIL、无崩溃、无布局截断/对比度异常（截图逐张核对：今天页、设置页浅/深、CSV 预览、外观页浅/深、AI 助手欢迎与确认卡）。
- 残留缺口（不得升级为 PASS）：Tab 高亮清高亮真机未取证；深色液态/纯白实色未取证；AI 确认写入（记账/改账/OCR/语音四路）未取证；备忘/客户/配送/小工具四页未取证；JSON 往返 UI、清空真实通知、CSV 复制与存文件写入动作、磁盘真实写盘失败均未取证；`-p4-tests` 自检未复跑；完整 SHA 仍无法核对。

## 6. 结论

- 基准 `0c29307` 上 **0 代码改动**，build PASS，run 5/5 全部健康。
- 10 项补测：**PASS 2**（冷启动重启、金额隐藏显示层）、**部分 PASS 3**（深色三材质 1/3、AI 四入口展示与确认卡、CSV 预览/文件生成）、**NOT RUN 5**（Tab 高亮清高亮、备忘/客户/配送/小工具页面、JSON 往返 UI、清空真实通知、磁盘失败保护）。
- 未启动 P5；交复审。
