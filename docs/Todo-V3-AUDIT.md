# Soda V3｜待办审计报告（只审计，不改代码）

基线：源码包 7595debd（按任务书引用）
日期：2026-12-15 ｜ 性质：只读审计，本批 **未改任何 .swift 文件、未启动 V3 实施**
护栏（V3 实施时必须遵守）：不删功能 / 不改 SwiftData / Repository / 保存逻辑 / 保留 TodoEditor 与左滑 / 不改主题与侧栏。

---

## 1. TodoListView / TodoProgressCard / TodoEditor 功能清单

### 1.1 TodoListView.swift（宿主：ContentView 底栏「待办」tab；`ContentView.swift:519/655`）
文件内还包含：`TodoRowView`（单行）、`ShareFilter`（分享筛选）。

**页面结构（从上到下）**
1. 页眉 `PageHeader("待办")`：`SidebarMenuButton` + 语音待办「mic」→ `VoiceSheet`（`Speech.swift`）→ `add(text)` 直接 `insert(TodoItem(title:, dueDate: selected))` + `SaveHelper.save("语音记的待办")`。
2. `TodoProgressCard`（仅 `!todos.isEmpty` 时显示）：`progressScope` 口径 —— 选中日有安排时数选中日（标题「今天」或 `selected.shortDay`），选中日空着时数全部（标题「全部」）。
3. `WeekStrip`：选中日绑定 `selected`（默认今天零点）、`isMarked`（该日有 dueDate）、`progress`（每日 `DayProgress`：约了几件/做完几件 → `DayProgressRing`）。
4. 空状态（`todos.isEmpty`）：`emptyCard`（图标 + 「这一页还空着」+ 说明 + 「加第一件」→ `TodoEditorView(defaultDate: selected)`），分区标题「待办」。
5. 全部做完（`open.isEmpty && sinking.isEmpty`）：`doneCard`（「都做完了」+ 「再加一件」+ 「清除已完成的 N 件」）+ `doneSection`。
6. 常规态：
   - **快速添加行**：`TextField`（占位「加一件，默认今天」/「加到 短日期」）+ 非空时「记上」→ `addQuick()`（新待办 `dueDate: selected`）；分区标题 `overviewText`（未完成 N 件 · 逾期 N 件 · 最早 X）。
   - **逾期**分区：`visible(.overdue)`（未完成且 `overdueDays != nil`；正在沉底的完成项暂留），按 `dueDate` 升序。
   - **选中日**分区：标题「今天」/ `selected.dayTitle`；空且选中今天时不显示该分区；空了给「这天没有安排。上面写一件就会加进来。」；有则列出（按 `dueDate` 升序）。
   - **以后**分区：`undatedItems + laterItems`（未完成、无日期 + 定在将来且不在选中日的）—— 注意当前「以后」把**无日期**与**将来**混在一起。
   - **已完成**分区：`done`（`isDone && !sinking`）全部平铺 + 独立一行「清除已完成的 N 件」（`confirmationDialog` 确认 → `done.forEach(context.delete)` → `SaveHelper.save("清除已完成")`；**无撤销回执**）。
7. 「更多」分区：`备忘（N 条）`→ `MemoPageView`（`fullScreenCover`）；`整页分享` Menu（分享未完成 / 全部 / 已完成）→ `TodoShareCard` → `ImageExport.render` → `SharePayload` sheet（`ActivityShareSheet`）。

**行级（`TodoRowView` + `row(_:)`）**
- 点击整行/圆圈：`toggle(todo)`（勾选/取消完成，详见 §2）。
- `CheckCircle(isDone:, tone: todo.checkTone)`：逾期橙 / 今天墨 / 以后灰（`Motion.swift:111-132`）。
- 标题（完成变次色 + 删除线）、备注（≤2 行）、到期行 `due.dayTitle + due.timeSuffix`（仅未完成）、逾期橙胶囊 `StatusPill(.overdue(days:))`（仅未完成且 `overdueDays != nil`）、提醒行「已设提醒 / 提醒没打开 · 去设置开通知」（读 `@AppStorage(Reminders.deniedKey)`，仅未完成且有 `reminderDate`）。
- 完成行整体 `opacity 0.5`；无障碍：combine、value 已完成/未完成、hint 双击切换。
- 手势：`.swipeActions(edge: .trailing, allowsFullSwipe: true)` 仅「删除」；`.contextMenu`：编辑 / 加提醒（改提醒）/ 删除。
- 沉底机制：`sinking` 集合 + `sinkTokens`（连点不排队）；完成项原地停留 260ms 再离开原分组落入「已完成」；`visible(_:as:)` 保证沉底期间不会在两处重复出现。

**文件内读写点**
- `@Query` todos（createdAt 倒序）、`@Query` memos（只用于「备忘（N 条）」计数）。
- 写入全部走 `SaveHelper.save`（7 处：勾掉 / 取消完成 / 撤销完成 / 删除待办 / 这件待办 / 语音记的待办 / 清除已完成）+ `TodoSnapshot.restore` 内部 1 处「撤销删除」。
- 无网络、无 AI、无第三方包；通知权限只在 TodoEditor 里触发（列表只读 deniedKey）。

### 1.2 TodoProgressCard.swift
- 深墨绿渐变卡（与 `BusinessInsightHero` 同一套端点/描边/阴影），全项目仅此第二张；只被 `TodoListView.swift:212` 使用。
- 入参：`done` / `total` / `scope`（由 `TodoListView.progressScope` 计算）。
- 展示：`已完成 done/total`（大数字）、百分比、12 段封顶分段条（段=件数，做完的段实色白；超 12 件按比例点亮）、一句 `sentence`（今天还有 N 件开着 / 都做完了 / 还没有安排）。
- 行为：`onAppear` 错峰生长（`Motion.snappy.delay(0.08)`），`still = reduceMotion || !quality.animates` 时直接到位；`accessibilityElement(children: .ignore)` 完整朗读。
- 依赖：仅 SwiftUI + `Radius.card`、`Color(rgb:)`（Theme.swift）、`Motion`、`@Environment(\.visualQuality)`（VisualFX.swift）。**不碰 SwiftData / 不碰业务数据**，V3 分组与折叠无需改它。

### 1.3 TodoEditor.swift
- `TodoEditorView(todo:defaultDate:)`：新建/编辑待办与日程，带本地提醒。
- 表单：标题（必填，1…3 行）、备注（可选，2…4 行）、`VoiceFill` 语音填标题（Speech.swift）；「定个日子」Toggle + DatePicker（date+time，新建议默认 `defaultDate`/今天，定了日子默认开）；「提醒我」Toggle + DatePicker（默认下一个整点 `nextHour()`，打开时若已过则重置到下一个整点）+ 页脚（权限被拒直说不会响）；编辑态有「删掉这件」。
- 工具栏：取消 / 「记上」（`canSave` 非空才可点）；`.navigationTitle("新待办"/"编辑待办")`、inline、`paperBackground()`。
- 权限流：保存成功后若有提醒 → `Task { await Reminders.authorize() }`；允许 → `IslandToast`（图标 bell.fill、副文标题+时间、点按 `IslandRouter.shared.openTodos()` → 回待办 tab）并 `dismiss()`；被拒 → `showingDeniedAlert`（去设置 / 先存下），待办已保存。
- 兼容壳：`AddTodoView(defaultDate:)`（历史调用点保留）。
- 调用方（4 处）：`TodoListView` 新建（defaultDate: selected）/ 编辑（todo）；`ContentView.swift:179` 底栏「＋」→「加待办」（defaultDate: .now）；`CalendarView.swift:92/95` 新建/编辑；`GlobalSearchView.swift:137` 编辑。
- 依赖：SwiftUI + SwiftData；`TodoItem`；`Reminders.schedule/cancel/authorize/deniedKey/identifier`（Business.swift）；`SaveHelper.save`；`VoiceFill`（Speech.swift）；`formNote()`/`paperBackground()`（Theme.swift）；`Haptics.success()`；`IslandToastCenter/IslandToast/IslandRouter.openTodos`（IslandToast.swift）；`UIApplication.openSettingsURLString`；`Date.dayTitle/timeSuffix`（Support.swift）。**不改**（护栏）。

---

## 2. 滑动 / 完成 / 删除 / 撤销 现状清单

| 动作 | 当前实现 | 保存 | 撤销 |
|---|---|---|---|
| 左滑删除 | `row(_:)` `swipeActions(edge: .trailing, allowsFullSwipe: true)` → `delete(todo)` | `SaveHelper.save(context, "删除待办")` | `UndoBanner("已删除「title」")` 4.5s → `TodoSnapshot.restore`（重建字段 + 提醒重新 schedule + `SaveHelper.save("撤销删除")`） |
| 上下文菜单删除 | 同上 `delete(todo)` | 同上 | 同上 |
| 点击完成 | `toggle(todo)`：`Feedback.play(.checked)`；`isDone=true, completedAt=.now`（snappy）；`sinking.insert`；260ms 后 `sinking.remove`（token 只认最后一次）；`Reminders.cancel` | `SaveHelper.save(context, "勾掉这件待办")` | `UndoBanner("「title」已完成")` → `undoCompletion`：`isDone=false, completedAt=nil`、清 sinking、`Reminders.schedule`（若有提醒）、`SaveHelper.save("撤销完成")` |
| 取消完成 | `toggle(todo)`：清 sinking、`isDone=false, completedAt=nil`、`Haptics.tap`、`Reminders.schedule`（若有提醒） | `SaveHelper.save(context, "取消完成")` | 无需撤销（可直接再勾） |
| 清除已完成 | `confirmationDialog` → `done.forEach(context.delete)` → `Feedback.play(.deleted)` | `SaveHelper.save(context, "清除已完成")` | **无撤销回执**（现状，审计记录；V3 除非批准否则不改） |
| 编辑删除（Editor） | `Reminders.cancel` → `context.delete(todo)` → save 成功才 `dismiss()` | `SaveHelper.save(context, "删除这件待办")` | 无（编辑页内删除，现状） |
| 快速添加 / 语音添加 / Editor 保存 | 见 §3 | 见 §3 | — |
| 其它页面同源动作 | TodayView `toggle`（`SaveHelper.save("勾掉这件事")`，无撤销）、`deleteTodo`（有撤销）；CalendarView `row` toggle（`SaveHelper.save("勾掉这件事")`）、`delete`（有撤销）；Backup 恢复后 `Reminders.rescheduleAll`（BackupFile.swift:347） | — | — |

**注意点（审计发现，不动代码，留给 V3 决策）**
1. **没有「右滑完成」**：当前只有左滑删除；完成只能点行。若 V3 要做「滑动完成」，建议在 leading 边加 `.swipeActions(edge: .leading)` 调 `toggle(todo)`，删除仍留在 trailing，两套撤销沿用 `UndoBanner`；不要动 `sinking` 与 `SaveHelper`。
2. `TodoListView` 的 `@Environment(AppShell.self) private var shell` 目前声明未使用（死依赖，可保留不动）。
3. 「以后」分区把无日期和将来日混排；「已完成」始终全量平铺，件数多时会把页尾（更多 / 分享）推很远。
4. 清除已完成无撤销，且与「已完成折叠」交互时需保证入口仍可达。

---

## 3. 保存流程清单（待办域）

| 流程 | 写入 | 保存调用 | 失败处理 |
|---|---|---|---|
| 快速添加 `addQuick()` | `insert(TodoItem(title, dueDate: selected))` | `SaveHelper.save("这件待办")`，成功才清空输入框并保持聚焦 | 失败保留输入框文字（不丢） |
| 语音添加 `add(text)`（待办页/日历页） | `insert(TodoItem(title, dueDate: selected))` | `SaveHelper.save("语音记的待办")` / `"这件日程"` | `SaveHelper` 弹人话；对象已插入（沿用现状） |
| 编辑器保存 `TodoEditorView.save()` | 编辑：逐字段写回；新建：`insert(TodoItem(...))`（无默认日期时 `dueDate=nil`）；`Reminders.schedule` / `cancel` | `SaveHelper.save("这件待办")`；失败则 `Reminders.cancel(for: item)` 并 `return`（**不 dismiss、内容保留**） | 同上；成功后 `Haptics.success()`，有提醒再 `authorize()`，允许→岛提示 + dismiss；拒绝→alert 并保留已保存 |
| 编辑器删除 | `Reminders.cancel` → `context.delete` | `SaveHelper.save("删除这件待办")`，成功才 dismiss | 失败留在编辑页 |
| 勾选 / 取消勾选 / 撤销完成 | `isDone/completedAt` 变更 + `Reminders.cancel/schedule` | 各 1 次 `SaveHelper.save`（见 §2） | `SaveHelper` 统一报错（不做回滚，沿用现状） |
| 删除待办（列表 / 右键） | `Reminders.cancel` → `context.delete` | `SaveHelper.save("删除待办")` | 同上 |
| 撤销删除 | `TodoSnapshot.restore`：`insert(TodoItem(...))` + 未完成且有提醒时 `Reminders.schedule` | `SaveHelper.save("撤销删除")` | 同上 |
| 清除已完成 | `done.forEach(context.delete)` | `SaveHelper.save("清除已完成")` | 同上 |
| TodayView / CalendarView 同域动作 | 同模型 | `SaveHelper.save("勾掉这件事" / "删除待办" / "删除日程")` + 快照撤销 | 同上 |
| 备份恢复 | `BackupFile.swift:347` `Reminders.rescheduleAll(restored)` | 备份流程自身保存 | 不改 |

**V3 护栏**：以上任一保存调用与 SwiftData 模型/关系（`TodoItem` 7 个存储字段）不得改动。

---

## 4. V3 待办改版方案（仅方案，待批准后实施）

### 4.1 分组：今天 / 明天 / 以后（保留周条与选中日）
- **保留** `WeekStrip` 与 `selected`（选中日查看功能不删）；`dueGroup` / `visible` / `sinking` 沉底机制沿用。
- 建议口径（相对「今天零点」`todayStart`，而不是相对任意选中日）：
  - **逾期**：`startOfDay(due) < todayStart`（未完成）。
  - **今天**：`due == todayStart`（选中日为今天时，原「选中日」分区正好就是今天）。
  - **明天**：`due == todayStart + 1 天`。
  - **以后**：`startOfDay(due) > 明天` **或** `due == nil`（无日期放最后）。
- **选中非今天时**：为避免删掉「翻到某天看那天安排」的原功能，保留一个「`selected.dayTitle`（选中日）」分区（放在逾期之后、明天之前或替换今天区），其余仍按今天/明天/以后；或者把选中日分区作为附加段，批准时二选一并写进验收。
- 排序：每组内**未完成优先**（已完成本来就在独立分区，仍保证完成项永不出现在上面四组，沉底 260ms 期间除外），同日按 `dueDate` 升序（无日期按 `createdAt` 倒序），保持稳定。

### 4.2 逾期橙小标签
- 现状：行内已有橙胶囊 `StatusPill(.overdue(days:))`（`Theme.swift` `StatusDescriptor.overdue`，tone `.warning`，设计系统里的「橙」= `Warning` 朱砂色，**不新增颜色**）。
- 方案：**逾期分区标题右侧**加一颗小号橙胶囊 `StatusPill(StatusDescriptor(text: "\(overdue.count) 件", tone: .warning), small: true)`（复用 `StatusPill` 的 `small` 规格，已有 7pt/2pt 尺寸）；行内「逾期 N 天」胶囊保留不变。分区标题改为 `HStack { Text("逾期"); Spacer(); StatusPill(...) }`，不改 `Theme.swift`。
- 可选：选中日分区有逾期件时标题也可挂同一颗小标签（批准时定，默认只挂逾期区）。

### 4.3 未完成优先
- 现状已满足（逾期 / 今天 / 明天 / 以后只放未完成；已完成独立分区）。
- V3 只需保证：新分组逻辑继续排除 `isDone`；`sinking` 中的完成项仍留原分区直到沉底结束；`done` 仍为 `isDone && !sinking`，避免同一条画两遍。

### 4.4 已完成折叠
- 现状：`doneSection` 全量平铺 + 独立「清除已完成的 N 件」行。
- 方案：
  - 新增 `@State private var doneExpanded = false`（可选 `@AppStorage("todoDoneExpanded")` 记住偏好，默认折叠）。
  - 折叠态：只显示一行摘要入口（如「已完成 N 件」+ chevron 旋转），复用 `pinnedHeader` 或一张 `cardRow` 行（44pt 命中区、无障碍 label「已完成 N 件，展开/收起」）。
  - 展开态：原样平铺 `done` 行 + 原「清除已完成的 N 件」行（`doneSection` 逻辑不动，删除入口永远在展开后可达；若批准也可让折叠行右侧保留清除入口，但需防误触）。
  - 全部做完（`open.isEmpty && sinking.isEmpty`）分支：`doneCard` 仍显示「都做完了」与「再加一件」，下方改为折叠/展开的已完成（默认折叠，N=件数写清楚）；`done.count` 为 0 时不显示折叠行。
  - 动画用 `Motion.rows(reduceMotion)` / `Motion.snapy` 同源；折叠不改变 `done` 计算，不改 `context.delete` 与保存。
  - 回归重点：沉底动画与折叠同帧（完成最后一件 → doneCard 分支切换）；VoiceOver 折叠状态值。

### 4.5 添加入口方案
- 现状入口共 4 条：快速添加行（仅常规态）、空状态「加第一件」/ 全部完成「再加一件」、页眉语音待办、底栏「＋」→「加待办」（`ContentView.swift:179`，弹 `TodoEditorView(defaultDate: .now)`）；日历页也有新建/语音。
- 方案（不删任何入口、不新增悬浮按钮 —— 底栏「＋」已是全局唯一 prominent）：
  1. 保留快速添加行，占位文案沿用「加一件，默认今天」/「加到 日期」；建议在**全部做完态**也保留/显示快速添加行（或保留现有「再加一件」按钮，二者选一，默认保留按钮不动）。
  2. 快速添加的 `dueDate: selected` 语义不变（选中今天=今天；明天分组可在选中明天时用周条选中，仍走原入口）。
  3. 页眉语音、底栏＋、空状态按钮全部保留；不新增 Theme / Sidebar 改动。
  4. 无障碍：新分区标题挂 `.accessibilityAddTraits(.isHeader)`；折叠/展开行给出状态值。

### 4.6 不做 / 不碰
- 不删任何手势（左滑删除 + 长按菜单保留；「右滑完成」为可选项，需另行批准）。
- 不改 `TodoEditor.swift`、`Models.swift`（TodoItem）、`SaveHelper.swift`、`Undo.swift`、`Business.swift` 的 `Reminders`、`Theme.swift`、`Sidebar.swift`、`ContentView.swift`。
- 不改 `TodayAgenda` / `CalendarView` 的待办展示（除非复审要求同步「明天」口径，另批处理）。
- `TodoProgressCard.swift` 预计不改（只随分组口径由 `progressScope` 计算，口径可保持现状）。

---

## 5. 文件范围（V3 预计）
| 文件 | 预计改动 |
|---|---|
| `TodoListView.swift` | **唯一核心改动**：分会话逻辑（逾期/今天/明天/以后 + 选中日兼容）、分区标题橙小标签、已完成折叠状态与入口、必要的排序/无障碍；不动保存与删除实现 |
| 新增文件 | 预计 0（若把折叠行/分区头拆成独立 `View`，可选新增 1 个 .swift；优先内联在 `TodoListView.swift`，保持扁平单模块、113→113 或 114） |
| 不改 | `TodoProgressCard.swift`、`TodoEditor.swift`、`Models.swift`、`App.swift`、`SaveHelper.swift`、`Undo.swift`、`Business.swift`、`Theme.swift`、`ThemeTokens.swift`、`Sidebar.swift`、`ContentView.swift`、`TodayAgenda.swift`、`CalendarView.swift`、`GlobalSearchView.swift`、`BackupFile.swift` |
| 资产 | `Todo-V3-REPORT.md`（实施后报告） |

---

## 6. 回归计划（V3 实施后必测；本轮 NOT RUN）

**A. 编译与基线**
1. Build 成功、无警告。
2. Swift 文件数核对（113 或 +1，与声明一致）；不改 SwiftData schema（`TodoItem` 字段 7 个不变）。

**B. 待办主流程（浅色 + 毛玻璃，截图核对）**
3. 空待办：空状态卡 + 「加第一件」→ TodoEditor 新建（默认选中日）。
4. 常规：快速添加「加一件，默认今天」→ 进今天组；overviewText 计数正确。
5. 分组：造 4 类数据（逾期 1、今天 2、明天 1、以后 1、无日期 1、已完成 1）→ 逾期 / 今天 / 明天 / 以后（无日期在后）顺序与数量正确；选中非今天时选中日分区仍可用。
6. 逾期：行内「逾期 N 天」橙胶囊保留；逾期分区标题橙小标签计数一致；CheckCircle 橙圈不变。
7. 未完成优先：完成一项后 260ms 沉底 → 仅出现在已完成；不重复出现；计数更新。
8. 已完成折叠：默认折叠、点开/收起、N 件数正确；展开后「清除已完成的 N 件」可用（确认框 → 删除）；全部做完时 doneCard + 折叠正常。
9. 左滑删除 → 快照撤销（4.5s 内点撤销恢复，含提醒），不回归；长按菜单 编辑/提醒/删除 可达。
10. 点击完成/取消完成，撤销回执（「已完成」→ 撤销回到原组、提醒恢复）。
11. 连续点击同一行（sinkTokens）不重复/不排队。
12. 语音待办（无权限/离线也能用）、TodoEditor 新建/编辑/删掉这件（保存失败留在页内）。
13. 备忘入口、整页分享（未完成/全部/已完成三档）仍可用。
14. 周条：`DayProgressRing` 完成比例、选中日切换、跨周翻页。

**C. 关联页面回归**
15. 今天页今日待办卡（勾选、查看全部放大详情、删除撤销）。
16. 日历页当天列表（ScheduleRow 勾选、左滑删除撤销、新建议日期）。
17. 全局搜索待办命中与编辑；侧边栏待办计数/晨报。
18. 备份导出/恢复后待办与原提醒（`rescheduleAll`）不被 V3 破坏（只测不改）。
19. 深色 / 液态 / 实色材质截图（如设备允许改设置）；Dynamic Type、减弱动效、降低透明度逐项。

**本轮（审计批）验证状态**：Build / 运行 / 截图 / 回归用例 **全部 NOT RUN**（只读审计，未改代码；V2 部分见 `Business-V2-FINISH-REPORT.md`）。

---

## 7. 结论
- 待办三文件依赖边界清楚：`TodoProgressCard` 只读展示（SwiftUI + Theme + Motion），`TodoEditor` 独立表单（SwiftData + Reminders + SaveHelper + 岛提示），`TodoListView` 承担分组/手势/撤销/分享编排；保存全部经 `SaveHelper`，删除撤销经 `UndoBanner` + `TodoSnapshot`。
- V3 的「今天/明天/以后 + 逾期橙小标签 + 未完成优先 + 已完成折叠 + 添加入口」可**只改 `TodoListView.swift`** 落地，复用现有 `StatusPill`、`pinnedHeader`、`Motion`、`UndoBanner`，不触碰 SwiftData / 保存 / 主题侧栏，护栏可满足。
- 待复审批准后进入 V3 实施；本轮到此停止。
