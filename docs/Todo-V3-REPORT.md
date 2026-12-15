# Soda V3 待办页面｜实施报告

基线：源码包 2690daff（按任务书引用；本环境无 shell / zip / sha 工具，未重新打包、未算 SHA-256）
日期：2026-12-15 ｜ 范围：只做 V3 待办（`TodoListView.swift` + `TodoProgressCard.swift`），不扩展其他页面，不启动 V4。

---

## 1. 改动文件与行数（行数由 grep 行号换算，精确 wc/diff NOT RUN）

| 文件 | 改前 | 改后 | 字节 | 改动概要 |
|---|---|---|---|---|
| `TodoListView.swift` | 711 行 | **838 行**（+127） | 32,430 B | 分组改成 `DueBucket` 五档 + 已完成折叠；分组标题挂件数胶囊；今天组常显并加重；分组标题改为 `groupHeader/itemSection/todaySection/doneHeader/doneSection`；新增跨午夜刷新（`todayStart` + `refreshToday/nextMidnight/watchMidnight`）；**保存 / 删除 / 撤销 / 完成 / 沉底 / 分享 / 语音 / 备忘 / 清除已完成逻辑一行未改** |
| `TodoProgressCard.swift` | 170 行 | **188 行**（+18） | 7,012 B | 新增 `compact: Bool = false` 紧凑辅助档（20pt 数字 / 5pt 细条 / caption2 那句话 / 内距 16×11 / 轻阴影）；大卡长相、无障碍文案、分段动画、内发光全部保留；仅 `TodoListView` 传 `compact: true` |
| 新增资产 | — | `Todo-V3-REPORT.md`（本报告） | — | — |
| Swift 文件数 | 113 | **113**（未增删文件） | — | `list_files` 清点一致 |
| 源码包 | — | 基线 2690daff | — | 重新导出 zip / SHA-256 / git diff：**NOT RUN** |

**未改（护栏核对）**：`Models.swift`（TodoItem 7 个字段不动）、`SaveHelper.swift`、`Undo.swift`（TodoSnapshot）、`Business.swift`（Reminders）、`TodoEditor.swift`、`Theme.swift`、`ThemeTokens.swift`、`Sidebar.swift`、`ContentView.swift`、`WeekStrip.swift`、`TodayView.swift`、`TodayAgenda.swift`、`CalendarView.swift`、`GlobalSearchView.swift`、`BackupFile.swift`。

---

## 2. 实现要点

### 2.1 分组：逾期 → 今天 → 明天 → 以后 → 未安排 → 已完成（默认折叠）
- `DueBucket { overdue, today, tomorrow, later, undated }`，`bucket(_:)`：无日期 → `.undated`；有日期取 `startOfDay(due)` 与 `todayStart` 的 **`Calendar.dateComponents([.day], from:to:).day`** 日历日差：`<0` 逾期、`==0` 今天、`==1` 明天、`>1` 以后；取不到差值时退回 `dueDay` 与 `todayStart` 的大小比较。**全程 Date/Calendar 比较，无任何字符串比日期**。
- 跨月 / 跨年 / 闰年 / 夏令时：日差按 `startOfDay` 之间的日历天算（`12-31 → 1-1` 差 1 天、`12-31 → 次年 1-2` 差 2 天），不自己加 86400。
- **同一条只出现一次**：`bucket` 只给一档；`visible(_:as:)` 只看 `bucket(todo) == group`，完成项只在自己那一档里「沉底期间（`sinking`）」留 260ms；`done = isDone && !sinking`，所以完成项要么在原组沉底、要么在已完成，永不两处同画。
- **无日期不归以后、不补日期**：`undatedItems` 只收 `dueDate == nil`，不写回日期；`quickAdd` 仍按选中日（默认今天）落日期，行为原样。
- 组内排序：`dueSorted` 按到期时刻升序；未安排保持 `@Query` 的创建时间倒序。
- 空组不摆出来；**「今天」这一档在常规态永远摆出来**（0 件时给一行「今天没有安排。上面写一件就会加进来。」），保证首屏今日优先。

### 2.2 页面：今日待办首屏第一焦点 / 完成度卡降为紧凑辅助
- 顺序：页眉 → **紧凑完成度卡**（`compact: true`，约 98pt 含行距，原大卡约 150pt）→ 周条（未改）→ 快速添加（头部仍写「未完成 N 件 · 逾期 N 件 · 最早 X」）→ 逾期 → **今天** → 明天 → 以后 → 未安排 → 已完成 → 更多。
- 各分组标题 = `groupHeader`：标题 + `StatusPill("N 件", small: true)`（复用全 App 唯一状态胶囊规格）；**今天**标题用 `.semibold + Color.primary` 加重一档，其余 `Ink.secondary`。
- **逾期克制橙色**：逾期组只在标题挂一颗小号橙胶囊（`tone: .warning` → 朱砂 Warning 色）；行内原有「逾期 N 天」橙胶囊与橙圈 `CheckCircle` 保留，不铺底、不加大卡。
- 不做每组大卡：每组仍是 1 张列表卡（`cardRow(top:bottom:)`），不加第二张深墨绿大卡。
- 已完成：`doneExpanded`（默认 `false`）；标题本身是开关按钮（`已完成` + `[N 件]` + 右侧「展开/收起 + chevron 旋转」），无障碍 label「已完成 N 件」、value「已折叠/已展开」、hint「双击展开/收起」。展开后才铺 done 行 + 单独一行的「清除已完成的 N 件」（确认框、删除实现原样）。

### 2.3 跨午夜 / 跨月 / 跨年
- `@State todayStart`（初始 = 今天零点）：`onAppear`、`scenePhase == .active`、以及 `.task { watchMidnight() }` 在下一个零点（`Calendar.nextDate(after:matching: 00:00, matchingPolicy: .nextTime)`，加 0.5s 余量）刷新。
- `refreshToday()`：`todayStart` 变新的零点；**原选中日正好是旧的今天时，`selected` 跟着翻到新今天**（避免快速添加加到昨天）；特意翻看别的日子则保持不动。
- `selectedIsToday` 改为 `isDate(selected, inSameDayAs: todayStart)`，与应用内分组口径一致；`progressScope / dayProgress / marked` 口径未改。

### 2.4 保留清单（逐项核对）
快速添加（`addQuick`：写入失败保留输入、成功清空并保持聚焦）｜TodoEditor 完整编辑（新建/编辑/删除/提醒/语音填标题，未改文件）｜左滑删除（`swipeActions` trailing, allowsFullSwipe）｜撤销（删除 → `TodoSnapshot.restore`；完成 → `undoCompletion`；4.5s 回执）｜完成操作（`toggle` 沉底 260ms + `sinkTokens`）｜进度计算（`progressScope` 口径原样）｜日期提醒保存（`Reminders.schedule/cancel` + `SaveHelper.save` 文案原样）｜长按菜单（编辑/加改提醒/删除）｜备忘入口、整页分享（未完成/全部/已完成）｜周条选中与「回到今天」｜语音待办。

---

## 3. 验证（本请求 run 上限 5 次，已用满）

**Build：PASS**（`build` 成功，无报错、无警告输出；改完两个文件后直接编译通过，无需要改的构建设置）。

**运行 5 次（本机浅色 + 毛玻璃，未改任何外观/材质设置）：**
1. 冷启动 今天页（当时待办为 0）：无待办；底栏 4 tab + 「新建」在位。
2. 切到 待办 tab：空状态卡（「这一页还空着」+「加第一件」）+ 周条 + 更多（备忘/整页分享）；紧凑完成度卡在空态不显示（原逻辑）。
3. 点「加第一件」：TodoEditor 正常弹出，字段与原文案一致（标题 / 备注 / 语音说出这件事 / 定个日子=开、日期 12月15日 / 提醒我=关 / 取消 / 记上）。
4. 在 TodoEditor 输入「给老周回电话」并记上 → **待办页实测截图（浅色 + 毛玻璃）**：
   - 页眉「待办」+ 侧边栏 / 语音待办胶囊；
   - **紧凑完成度卡**：`已完成 0/1`、`0%`、5pt 分段条、「今天还有 1 件开着。」（深墨绿身份保留，高度明显收窄）；
   - 周条 12月14—20日，今天（15）选中并带完成 0/1 小环；
   - 头部「未完成 1 件」+ 快速添加行「加一件，默认今天」；
   - **「今天 [1 件]」分组**（标题加重）+ 行「给老周回电话 · 今天」，墨色圆圈；行在首屏内（y≈479–533，底栏 729 之上）→ **首屏今日优先 PASS**；
   - 更多（备忘 / 整页分享）。
   - 无障碍树：`Text "完成度，已完成 0，共 1 件，0%。今天还有 1 件开着。"`、`TextField "加一件，默认今天"`、`Button "给老周回电话、今天" = "未完成"`、`Header "今天、1 件"` → 标题合并朗读、件数正确。
5. 重启 App（第 5 次运行）：今天页「今日待办」仍显示 `1 件待办` 与「给老周回电话」→ **重启数据一致 PASS**；在该页点这一行勾掉 → 今天页「今日待办」变「没有待办 / 今天没有要做的事。」，周条该日仍显示有安排（已完成）→ 完成写入与跨页一致 PASS（这次点的是今天页的同一颗 `toggle`/同一条待办，不是待办页的完成动画）。

**数据影响（如实）**：为验证新建了 1 条测试待办「给老周回电话」（due 今天，现为**已完成**）；账本 2 笔、预算 ¥5,000 未动。该条待办可在待办页左滑删除或「清除已完成」。设备/App 仍是浅色 + 毛玻璃。

### NOT RUN（如实）
- **界面截图未覆盖**：深色 + 毛玻璃、浅色/深色 + 纯白实色、液态（未改外观/材质，避免用尽 run 预算后无法恢复；当前设置保持浅色 + 毛玻璃 = 任务要求的恢复态）。
- **待办页「已完成」折叠/展开的界面截图与点按**：第 5 次 run 想切回待办页时元素的 tab id 已位移（今天页多了待办行），点按判定为 stale，随后 run 次数用满；折叠态标题按钮（Section 空内容 + 可点 header）、展开态 done 行 + 「清除已完成的 1 件」只做了静态代码核对，**未在屏上核对**。
- **分组实测只覆盖「今天」一档**：逾期 / 明天 / 以后 / 未安排 四档的件数胶囊与排序、无日期进「未安排」（不补日期）——未造出对应数据，**未实测**（逻辑为静态核对）。
- 左滑删除 + 快照撤销（含提醒重排）、长按菜单编辑/改提醒/删除、右侧滑删整行手势、连点沉底 token、整页分享三档、语音待办、备忘整页、全部做完态 `doneCard` + 折叠已完成、清除已完成确认框、空态「加第一件」以外的入口。
- 真实跨午夜 / 跨月（12-31→1-1）/ 跨年 / 夏令时：未改设备时间，未实测；仅代码路径核对（`Calendar` 日差 + 零点定时刷新）。
- Dynamic Type 超大字号、减弱动效、降低透明度、深色模式下的对比度。
- 源码包 zip 导出、SHA-256、精确 `wc -l` / diff、git 提交（无 shell / git / zip 工具）。

---

## 4. 结论
- V3 待办改版按任务书落地，只改 `TodoListView.swift`（711→838 行）与 `TodoProgressCard.swift`（170→188 行，新增 compact 档），Swift 文件数 113 不变；SwiftData / Repository / SaveHelper / TodoEditor / 主题 / 侧栏 / 周条一行未改。
- 分组口径（逾期→今天→明天→以后→未安排→已完成）、无日期独立成组、不重复分组、组标题件数胶囊、逾期克制橙色小标签、今天组常显并加重、已完成默认折叠、完成度卡降为紧凑辅助均已实现；跨午夜用 Calendar 日差 + 零点刷新 + 选中日跟随处理，不用字符串比日期。
- 已实测：Build 无警告、浅色 + 毛玻璃待办页首屏（今天组 + 件数正确 + 紧凑完成度卡）、TodoEditor 照常、新建保存与重启一致、跨页完成一致。
- 未实测项（深色/实色截图、折叠展开界面、其余四组数据、左滑删除撤销、真实跨零点等）已逐条列入 NOT RUN，留待复审或下一轮补齐。

---

## 5. 交付块（约定格式）

```text
改动文件：TodoListView.swift 711→838 行；TodoProgressCard.swift 170→188 行（compact 档）；新增 Todo-V3-REPORT.md
关键数据：Swift 文件 113（未增删）；基线 2690daff；分组逾期→今天→明天→以后→未安排→已完成(默认折叠)；无日期只进未安排不补日期；Calendar 日差判档 + 零点刷新；测试数据 1 条「给老周回电话」(今日,已完成)
验证结果：Build PASS 无警告；浅色+毛玻璃待办页首屏截图 PASS（今天 1 件胶囊、紧凑完成度卡 0/1）；重启一致 PASS；完成写入跨页一致 PASS；run 5/5 用满
NOT RUN：深色/液态/实色截图；已完成折叠展开界面；逾期/明天/以后/未安排实测；左滑删除撤销；真实跨零点；源码包 SHA-256 与 zip 导出
结论：V3 待办按方案落地且护栏未破，首屏今日优先与件数胶囊实测通过；其余分组与折叠展开仅静态核对，未屏上复核
待批准：① 复审折叠展开与其余四组数据的补测（需新请求 run 额度）② 是否允许清理测试待办「给老周回电话」③ 源码包 SHA-256 需提供 shell/打包工具
```
