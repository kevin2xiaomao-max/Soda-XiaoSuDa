# P3-2｜入口完整性与守卫专项报告

日期：2026-12-16 ｜ 基线：57df52bd ｜ 范围：NAV-02 / NAV-03（仅审计）/ NAV-05
护栏：未改 SwiftData / SaveHelper / AI 确认写入 / AI 会话 / 主题 / 侧栏；未删功能；未启动 P3-3 / P4。

---

## 1. NAV-02 版本介绍守卫

### 1.1 改前源码证据
- `ContentView.swift`（改前 715-760）：`anotherSheetUp` 只含根上 8 个状态 + `shell.sheet` / `shell.page`，**不含任何子页局部 sheet**。
- 同处 `presentWhatsNewIfReady()` 把 `seenVersion = Soda.version` 写在 `showIntro = true` **之前**；被系统丢掉即永久不再弹。
- 同处 `armIntroRetry()` 为 600ms × 300ms 轮询，遇 `seenVersion == version` 立刻 break。
- 触发条件存储审计：全工程仅 `ContentView.swift:15 @AppStorage("seenVersion")` 一处；写点仅 `finishIntro()` 一处。`GuideView.swift:10` 注释提到的 `introDone` 在源码中**不存在**（陈旧注释，本轮未改）。
- 子页局部弹层清单（审计 §）：TodayView 7、BusinessView 5、TodoListView 5、CalendarView 3、CustomersView 2、MemoListView 2、Delivery 2、GlobalSearchView 3、ProfileView 3 cover + 2 确认、ReadingViews 1、Workbench 2。

### 1.2 修复
- **新增 `IntroGuard.swift`**：`@Observable final class PresentationGate { active: Set<String>; isBusy }` + `View.presentationBlocker(_:active:)`。`onAppear`/`onChange` 上报；`onDisappear` **仅当本实例上报过开** 才注销（避免同 id 另一实例误清）。只读呈现状态，不读写账本。
- **`ContentView.swift`**：
  - 增 `@State modalGate = PresentationGate.shared`、`@State introSettle: Task<Void, Never>?`。
  - `anotherSheetUp` 增 `|| modalGate.isBusy` → 覆盖子页 sheet / cover / 确认框。
  - `presentWhatsNewIfReady()` **不再写 `seenVersion`**，只 `showIntro = true`；guard `!anotherSheetUp`。
  - `finishIntro()`：`if seenVersion != Soda.version { seenVersion = Soda.version }`；`sheet(onDismiss:)` 与 `IntroView(onDone:)` 共用（完成 / 下拉 / 系统收起同一入口），幂等。
  - `armIntroPresentation()`：无弹层时挂 **一次性 700ms 落定**（取代 600ms×300 轮询）；期间被挡 / 离前台 / 取消即 `introSettle?.cancel()`。
  - `.onChange(of: anotherSheetUp)`：升 → 取消落定；降 → 重新判断。**不会重复弹**：已弹（`showIntro` 真）或已记版本（`seenVersion == version`）即早退。
  - `IntroView` 正文、四条能力、按钮文案、落雪 Canvas、`GuideView` 入口 **一行未改**；`Soda.version` 未改；**已完成状态（seenVersion 现值）未动**。
- **子页上报 13 处**（`.presentationBlocker`，紧跟各自最外层容器，几何/父子关系不变）：
  - `TodayView` id `today`：draft / showingVoice / aiRequest / showingDeliveries / dunningRequest / newDelivery / editingDelivery
  - `TodoListView` id `todos`：showingAdd / editTarget / showingVoice / showingMemos / sharePayload
  - `CalendarView` id `calendar`：showingAdd / editTarget / showingVoice
  - `BusinessView` id `business`：draft / showingBudget / showingRule / showingInsight / showingVoice
  - `CustomersView` id `customers`（showingAdd / confirmingDelete）、`CustomerDetailView` id `customer-detail`（draft）
  - `MemoListView` id `memos`：showingAdd / showingVoice / showingCreate
  - `Delivery.swift` id `deliveries`：adding / editing
  - `GlobalSearchView` id `search`：editingEntry / editingTodo / editingDelivery
  - `ProfileView` id `settings`：showingCSV / showingBackup / showingGuide / confirmingClear / confirmingSeed
  - `ReadingViews` id `reading`：adding；`Workbench` id `workbench`：sheet / route
- 未覆盖处（说明）：AIView 2 sheet、工具页各 sheet 均位于根 `shell.page`/根 sheet 之内，根 `anotherSheetUp` 已为真，不重复上报。

### 1.3 验证
- Build：PASS。
- 运行（改后、未临时改动时）：冷启动 8s 停在今天页，无介绍弹出、无崩溃、无新日志（`seenVersion` 已是 1.0.0，符合预期）。
- **NOT RUN**：首次介绍真机**复发路径**（需清 `seenVersion` 或递增 `Soda.version`；两者均属「不改已完成状态 / 不改介绍」护栏内不可动，run 无重置入口）。循环拦截仅源码级确认（落定一次性 + 三处早退 guard，无轮询）。

---

## 2. NAV-03 灵动岛（只审计，未改一行）

### 2.1 与 Live Activity 的关系
- 全工程 **无** `ActivityKit` / `WidgetKit` / `ActivityAttributes` / `DynamicIsland` 引用（grep 0 命中）。
- 「灵动岛」是**自绘 SwiftUI 胶囊**：`IslandToastCenter`（IslandToast.swift:19，队列≤3）、`IslandRouter`（:61）、`IslandToastOverlay`（:78，ContentView zIndex 4）。仅借灵动岛的**位置与形态**，与系统 Live Activity 无任何关系，也不受 Live Activity 开关/配额影响。

### 2.2 现状（未改）
- `ContentView.swift` 157-165：`islandRouter.entry` 变化 → 清 entry → `Task { sleep 300ms; createDraft = EntryDraft(entry:) }`。注释写「等上一个弹层收完」，实现**无状态守卫**。

### 2.3 守卫必要性
- 需要的守卫定义已经存在：NAV-02 的 `anotherSheetUp`（含 `PresentationGate`）。
- 风险窗口：点胶囊后 300ms 内再触底栏「＋」（`showingCreate`）或子页弹层 → 两根 sheet 并发，可能吞一张；属低概率并发。
- 产品必要性：触发需 300ms 内双触点，无产品需求；按指示「无产品必要保留现状」→ **保留现状，不改**。

---

## 3. NAV-05 日历新增

### 3.1 改前源码证据
- `CalendarView.swift` 页眉 safeAreaInset（改前 75-84）：只有 `SidebarMenuButton` + 语音钮（mic），**无新增**。
- `showingAdd = true` 全文件仅空态卡「加一件」（改前 154）一处。
- 底栏「＋→加待办」固定 `TodoEditorView(defaultDate: .now)`（ContentView 673-674）。
- → 选中日已有事项时无页内新增入口（缺口成立）。

### 3.2 最小补充
- `CalendarView.swift` 页眉 actions 末尾加一颗 `HeaderActionIcon(icon: "plus")` 按钮：`Haptics.tap()` → `showingAdd = true`；`accessibilityLabel("新增日程")`、`accessibilityHint("排进选中的这一天")`。
- 复用**已有** `.sheet(isPresented: $showingAdd) { TodoEditorView(defaultDate: selected) }`（零新增状态）。
- 未改：`LunarCalendar` / `Almanac` 数据源、`MonthGrid` 选日、`SaveHelper` 保存、空态卡「加一件」、语音入口、行勾选/删除/长按。

### 3.3 真机验证（iOS 27，临时取证后已还原）
- 日历 Tab 在 run 元素表中不可达（今天页元素 ≥43 项被截断，Tab 条不入表）。为取证**临时**把 `AppShell.tab` 默认值设为 `.calendar`、`mountedTabs` 初值设为 `[.calendar]`，取证完毕**两行已还原**（全工程 grep `TEMP-VERIFY` 0 命中）并重新 Build PASS。
- 截图：日历页（月历 / 今天绿圈+选中墨块 / 农历节气完好），页眉三钮「打开侧边栏 / 语音加日程 / 新增日程」(315,63)。
- 点 `[3] 新增日程` → 新待办 sheet：「定个日子」=开，日期 `Dec 15, 2026`（= 选中的今天）→ 入口确实排进**选中日**，非固定今天。

---

## 4. 改动清单

| # | 文件 | 变更 |
|---|---|---|
| 1 | `IntroGuard.swift` | **新增**（PresentationGate + presentationBlocker 修饰器，约 70 行） |
| 2 | `ContentView.swift` | 介绍守卫：modalGate / introSettle；anotherSheetUp 含子页；不提前写 seenVersion；finishIntro；armIntroPresentation 一次性落定；onChange 驱动（删轮询 retry） |
| 3 | `TodoListView.swift` | + `.presentationBlocker("todos", …)` 及注释 |
| 4 | `TodayView.swift` | + `.presentationBlocker("today", …)` 及注释 |
| 5 | `CalendarView.swift` | 页眉 ＋ 按钮（含 2 注释）+ `.presentationBlocker("calendar", …)` |
| 6 | `BusinessView.swift` | + `.presentationBlocker("business", …)` 及注释 |
| 7 | `CustomersView.swift` | + `.presentationBlocker("customers" / "customer-detail", …)` 及注释 |
| 8 | `MemoListView.swift` | + `.presentationBlocker("memos", …)` 及注释 |
| 9 | `Delivery.swift` | + `.presentationBlocker("deliveries", …)` 及注释 |
| 10 | `GlobalSearchView.swift` | + `.presentationBlocker("search", …)` 及注释 |
| 11 | `ProfileView.swift` | + `.presentationBlocker("settings", …)` 及注释 |
| 12 | `ReadingViews.swift` | + `.presentationBlocker("reading", …)` 及注释 |
| 13 | `Workbench.swift` | + `.presentationBlocker("workbench", …)` 及注释 |
| — | `Sidebar.swift` | 临时取证改动已还原，**净改动 0** |

新增/删除功能：无删；无新增业务功能（仅新增 1 个守卫辅助文件）。
Swift 文件数：**116**（115 + IntroGuard.swift）。
源码包 SHA-256：**NOT RUN**（本环境无 shell）。

---

## 5. 结论分类

- **修复**：NAV-02（触发存储审计：唯一单键 `seenVersion` 无误；子页弹层统一覆盖；介绍只在真正收起后落盘；取消轮询重试，无重复弹出/循环拦截）、NAV-05（日历页眉 ＋ → 选中日的新待办）。
- **保留**：NAV-03（自绘灵动岛提示条，与 Live Activity 无关；无产品必要，未动一行）。
- **待裁决**：
  1. NAV-03 是否在 300ms 后加 `guard !anotherSheetUp` 并在弹层收完后补弹（判据已现成）。
  2. `GuideView.swift:10` 注释 `introDone` 陈旧（真实键为 `seenVersion`），是否顺手清理注释。
  3. 今天页元素 >43 项时底栏 Tab 不入 run 元素表，是否列为测试工具已知限制（非产品缺陷）。

## 6. NOT RUN
- NAV-02 首次介绍真机复发（需全新安装/清 `seenVersion`/递增 `Soda.version`）。
- NAV-03 300ms 并发窗口实证。
- NAV-04 工作台→催款→客户簿→点客户行穿透（P3-1 遗留，未跑）。
- 源码包 SHA-256。
