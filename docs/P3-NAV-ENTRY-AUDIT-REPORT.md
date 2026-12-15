# Soda P3｜导航入口逻辑审计报告（只审计不改代码）

- 基线：源码包 `0568b8d2`，115 Swift（本环境 `list_files` 115 个 .swift，未增删改）。
- 范围：P3-A 全局导航盘点 / P3-B 四重点核查 / P3-C 入口完整性；只读源码，**0 个 Swift 文件改动**，未合并 AI 会话，未改 TabView / 侧栏几何 / 主题 / SwiftData 保存 / AI 确认写入，**未启动 P4**。
- 方法说明：本轮为静态源码审计，未 build / 未 run；每条「行为」尽力追到「状态写入点 → 触发路径 → 守卫/呈现点」。依赖 SwiftUI/UIKit 框架呈现语义的结论另标「待运行复核（NOT RUN）」，不当作已复现 Bug。
- 相关旧报告（资产）：`A1-SIDEBAR-AI-ENTRY-REPORT.md`、`A2-AI-CENTER-REFACTOR-REPORT.md`、`2C1-COMPLETION-REPORT.md`、`Todo-V3-AUDIT.md`。

---

## 1. P3-A 全局导航结构图

### 1.1 启动与根骨架

```
ShopkeeperApp (@main, App.swift:6)
└─ WindowGroup { LaunchGate() }                                   App.swift:39-55
   ├─ .tint(.primary) / visualQuality / preferredColorScheme / themeMaterial
   └─ LaunchGate (LaunchGate.swift:13)
      ├─ 首帧：PageBackgroundFill
      ├─ SplashView(onFinish: finishSplash)                       LaunchGate.swift:39
      ├─ StoreBootstrap.make() 后台建库（真库失败→内存库→说明页）
      └─ ContentView(storeNote:)                                  LaunchGate.swift:31
         ├─ 根 ZStack（ContentView.swift:95-137）
         │  ├─ PageBackgroundFill（整屏底）
         │  ├─ PageBackgroundFill(opacity = reveal)（侧栏露出底）
         │  ├─ sidebarStage (ContentView.swift:112/314)          侧栏沉底，reveal>0 才挂 SidebarView
         │  ├─ homeCard (ContentView.swift:282) → pageStack (514)
         │  │  └─ 原生 TabView(selection: tabSelection)（**全 App 唯一底栏**）
         │  │     ├─ Tab 今天  → pageGate(.today)    → TodayView (NavigationStack)
         │  │     ├─ Tab 待办  → pageGate(.todos)    → TodoListView (NavigationStack)
         │  │     ├─ Tab 日历  → pageGate(.calendar) → CalendarView (NavigationStack)
         │  │     ├─ Tab 经营  → pageGate(.business) → BusinessView (NavigationStack)
         │  │     └─ Tab 新建(role:.prominent) → EmptyView；tabSelection 回退原 tab + showingCreate=true
         │  ├─ cardDismissStrip (337)                             只盖浮卡右侧条带，点/左滑收侧栏
         │  ├─ EntryCelebrationOverlay (121)
         │  ├─ BriefSyncView (130，冷启动 3 秒后建)
         │  └─ IslandToastOverlay (134，zIndex 4；IslandToastCenter / IslandRouter)
         └─ 根呈现 9 处（ContentView.swift:148-204，见 1.2）
```

- 页面浮卡几何：`ContentView.swift:81-83`（侧栏 78%、scale 0.92、overlap 10）；`MuseCardSurface`（TabCardHost.swift:43）+ `TabCardHost`（TabCardHost.swift:214）+ `TabBarCardSync`（TabCardHost.swift:148 起）同源驱动页面与系统底栏；本次审计未改。
- `TabBarHider.swift`（UIViewControllerRepresentable）在全工程**未被任何视图引用**；当前底栏行为走 `TabBarCardSync`。记为死代码 NAV-09。
- 四 Tab 页均为独立 `NavigationStack`（TodayView.swift:267 / TodoListView.swift:212 / CalendarView.swift:51 / BusinessView.swift:171），顶部用 `PageHeader` 自绘页眉并隐藏系统导航栏；`mountedTabs` 懒建（ContentView.swift:43、595-614）。

### 1.2 根视图 9 个呈现（ContentView）

| # | 修饰符（行） | 状态 | 承载内容 | 置真触发点 | 关闭 / 归零 |
|---|---|---|---|---|---|
| 1 | `.sheet(item: $shell.sheet)`（148） | `AppShell.sheet` | `SidebarSheetHost`（现仅 `.entry` 可达 → `AddEntryView(EntryDraft())`） | 侧栏底部「记一笔」→ `shell.open(.entry)`（Sidebar.swift:677、97-113） | AddEntryView 取消/记上 → dismiss；item 绑定归 nil |
| 2 | `.fullScreenCover(item: $shell.page)`（152） | `AppShell.page` | `SidebarPageHost`（guide/memos/customers/deliveries/settings/workbench/tools/reading/search/ai） | 侧栏 8 行 → `shell.open(x)`；底部搜索 → `openSearch()`（Sidebar.swift:115） | 各页 `PageCloseButton` / `dismiss()` / AIView 关闭（259） |
| 3 | `.sheet(isPresented: $showingCreate, onDismiss: runPendingCreate)`（169） | `showingCreate` | `CreateMenuSheet`（5 行） | 底栏「＋」`tabSelection` 改选 `.newEntry`（580-590） | 选行 → onPick 写 `pendingCreate` 并置 false；下拉/遮罩关闭 → onDismiss |
| 4 | `.sheet(item: $createDraft)`（175） | `createDraft` | `AddEntryView(draft:)` 记一笔 | `runPendingCreate(.entry)`（673）；island 跳转 300ms 后（155-162） | AddEntryView 取消/记上 dismiss |
| 5 | `.sheet(isPresented: $createTodo)`（178） | `createTodo` | `TodoEditorView(defaultDate: .now)` | `runPendingCreate(.todo)` | 取消/保存 dismiss |
| 6 | `.sheet(isPresented: $createDelivery)`（181） | `createDelivery` | `DeliveryEditorView()` | `runPendingCreate(.delivery)` | 取消/记上 dismiss |
| 7 | `.sheet(isPresented: $showingDeliveries)`（184） | `showingDeliveries` | `DeliveryListView()`（isSheet 默认 true） | `runPendingCreate(.deliveries)` | 完成按钮 dismiss |
| 8 | `.sheet(isPresented: $createAI)`（187） | `createAI` | `AIView(mode: .assistant, seed: nil)` | `runPendingCreate(.ai)` | AI 页右上关闭 dismiss（AIView.swift:259） |
| 9 | `.sheet(isPresented: $showIntro)`（200） | `showIntro` | `IntroView`（版本更新导览；内部可再 `.sheet GuideView()`，Intro.swift:158） | `presentWhatsNewIfReady()`（722-737）/ `armIntroRetry()`（746-760） | 关闭/下拖 `onDone` → seenVersion 写入并 showIntro=false |

补充：
- `CreateMenuSheet` 5 行映射：记一笔→#4、加待办→#5、新增配送→#6、配送列表→#7、问 Soda→#8；选行后统一走 `onDismiss: runPendingCreate`，注释明示「同时弹两个 sheet 会丢，得等前一个收完」（ContentView.swift:668）。
- `anotherSheetUp`（ContentView.swift:739-742）只列根状态：`shell.sheet / shell.page / showingCreate / createDraft / createTodo / createDelivery / showingDeliveries / createAI`；未列任何子页局部 sheet。
- 子页局部呈现（不在根 9 里，共 30+ 处 sheet/fullScreenCover）：TodayView 338-363（draft / Voice / AI morning / 配送列表 / 催款 / newDelivery(死) / editingDelivery）；BusinessView 221-233（draft / 预算 / 周期规则 / AI 洞察 / 语音）；TodoListView 319-339（新增 / 编辑 / 语音 / 备忘整屏 / 分享）；CalendarView 92-98（新增 / 编辑 / 语音）；AIView 185-186（AI 设置 / 我的提醒）；GlobalSearchView 133-139；DeliveryListView 387-390；CustomersView 167/361；MemoListView 136/139；ProfileView 108/111/114/518；WorkbenchView 221-231；ReadingViews 86；ToolWeather 576；CarViews 203；Countdown 253；ToolPayCode 121；Clock 128；Intro 158。
- **Popover：全工程 Swift 无 `.popover` 调用**（只在 GLASS-DESIGN.md 文案里出现）。
- 其它确认对话框：TodoList 清除已完成（305）、Memo 新建菜单（131）、Customer 删户头（170）、Profile 清空全部（117）/ 载入示例（127）、TodoEditor 通知被拒 alert（127）、Profile 通知被拒 alert（137）、Backup 恢复 alert（769）、CustomerCard 补电话 alert（135）、Countdown 通知被拒 alert（265）。
- 自绘覆盖层（非系统呈现）：侧栏 + cardDismissStrip；Today 待收催款 overlay（TodayView 306-319）；Today 小卡放大 zoomOverlay（818 起）；Business 收入趋势 `IncomeTrendDetail` overlay（BusinessView 244-252）；EntryCelebrationOverlay；IslandToastOverlay；BriefSyncView。

### 1.3 侧栏结构（Sidebar.swift）

```
侧栏 = sidebarStage（底层，reveal>0 挂载；关到底后延 420ms 拆） + homeCard（Floating card）
打开：左缘 26pt 右滑 openDrag / 页眉 SidebarMenuButton；关闭：header X、点浮卡露出条带、浮卡左滑 closeDrag
SidebarView（325）：
├─ header：Soda 小苏打 + X「收起侧边栏」（580）
├─ 常用（SidebarGroup.common，SidebarEntry 9 行，Sidebar.swift:176-235）
│  ├─ AI 助手        .ai        → 页  → SidebarPageHost .ai        → AIView(.assistant, seed:nil)   (898)
│  ├─ 工作台         .workbench → 页  → WorkbenchView(asPage:true)                                 (889)
│  ├─ 阅读           .reading   → 页  → ReadingView(asPage:true)                                   (893)
│  ├─ 功能介绍       .guide     → 页  → GuideView(asPage:true)                                     (877)
│  ├─ 备忘           .memos     → 页  → MemoPageView()                                             (879)
│  ├─ 客户簿         .customers → 页  → NavigationStack { CustomersView(asPage:true) }             (881-883)
│  ├─ 外卖配送       .deliveries→ 页  → DeliveryListView(isSheet:false, asPage:true)               (885)
│  ├─ 小工具         .tools     → 页  → ToolsHubView(asPage:true)                                  (891)
│  └─ 晨报播报       .brief     → 无页，toggleBrief()（VoiceReader.toggle，id="morning-brief"）     (491-520)
├─ bottomBar（666）：设置（.settings→页 ProfileView(asPage:true) 887）
│                  全局搜索（openSearch→page .search→GlobalSearchView(asPage:true) 895）
│                  记一笔（.entry→根 #1 sheet AddEntryView）(671/675/677)
└─ 交互：行 Button select+activate；selectionDrag 只改 activeEntry 不激活（527）
```

- 路由规则（AppShell.open，Sidebar.swift:97-113）：`item == .entry` → `sheet = item, page = nil`；其余 → `page = item, sheet = nil`；`lastOpened = item` 并写 `sidebar.lastOpened`；`openSearch()`（115-121）只写 `page = .search`，`sheet = nil`，**不改 lastOpened**（注释：搜索不是侧栏项，不改胶囊位置）。
- 由此 `SidebarSheetHost`（834-869）除 `.entry` 外的 10 个分支在现有路由下不可达（死分支，NAV-09）。

### 1.4 加号 / 设置 / 页面跳转 / 返回路径速查

| 入口 | 动作 | 目标 | 来源 |
|---|---|---|---|
| 底栏 prominent「＋」（AppTab.newEntry） | 永不选中；回退 `shell.tab` 并 `showingCreate = true` | CreateMenuSheet（5 行） | ContentView.swift:531-543、580-590 |
| 侧栏底部「设置」 | `open(.settings)` | 整屏 ProfileView(asPage:true)，页眉「设置」+「关闭设置」 | Sidebar.swift:671、887；ProfileView.swift:95 |
| 设置首页 | `NavigationLink(value:)` | AI 服务 / 隐私显示 / 周期提醒 / 声音与触感 / 主题与外观 | ProfileView.swift:157/170/194/207/216；87-91 |
| 设置二级页返回 | `SettingsDetailShell` 页眉「返回设置」→ `dismiss()` | 回设置首页 | ProfileView.swift:945-959 |
| 设置数据管理 | 全屏 cover | 导出 CSV（ExportSheet asPage）/ 备份 JSON / 功能介绍 | ProfileView.swift:108-119 |
| 设置对话框 | confirmationDialog | 清空全部（117）/ 载入示例（127，有数据才问，sampleLoaded 禁用） | ProfileView.swift:117-136 |
| 侧栏「记一笔」 | 根 sheet | AddEntryView(新) | Sidebar.swift:677；ContentView.swift:148-150 |
| 今日页待收行（有客户） | NavigationLink | CustomerDetailView | TodayReceivables.swift:239 |
| 经营页「客户簿」 | NavigationLink | CustomersView()（BusinessView 栈，CustomersView asPage:false 显示系统导航栏） | BusinessInfoCards.swift:147-148；CustomersView.swift:8、189 |
| 备忘页行 | NavigationLink | MemoEditorView | MemoListView.swift:156 |
| 客户簿行 | NavigationLink | CustomerDetailView | CustomersView.swift:189 |
| 全局搜索「客户 / 备忘」 | NavigationLink | CustomerDetailView / MemoEditorView | GlobalSearchView.swift:242、325 |
| 读数页内部 | 自管 detail 状态 | 文章 / 源 / 外观，`onBack` 回列表 | ReadingViews.swift:42-105、1311、1434 |
| 小工具 | 自管 `open: SmallTool?` | ToolPage（左上「返回小工具」） | Tools.swift:124-141、265-300、353-364 |
| 工作台全屏路由 | fullScreenCover(item:$route) | reading / customers / car / weather / festival / expiry / calculator / paycode | Workbench.swift:231-249 |
| 开屏 / Intro | 无返回；OnFinish / onDone | LaunchGate → ContentView；Intro → 关闭 | LaunchGate.swift:47-86；Intro.swift:100-160 |

### 1.5 全部返回 / 关闭 / 重进路径（逐类）

- Tab 四页：常驻 TabView 保活，无关闭；换 Tab 保留滚动/选中（注释 ContentView.swift:514 附近）。
- 侧栏页（#2 fullScreenCover）：各页自身关闭：Guide 跳过/关闭（GuideView.swift:115-152）；Memo 页眉「关闭备忘」（MemoListView.swift:109-115）；Customers 页眉「关闭客户簿」（CustomersView.swift:147-153）；Delivery 页眉「关闭配送列表」（Delivery.swift:359-363）；Settings「关闭设置」（ProfileView.swift:95-99）；Workbench「关闭工作台」（Workbench.swift:195）；ToolsHub「关闭小工具」（Tools.swift:166）；Reading「关闭阅读」（ReadingViews.swift:105-110）；Search「关闭搜索」（GlobalSearchView.swift:121）；AI 标题栏「关闭」（AIView.swift:253-260）。全部调用 `dismiss()`（fullScreenCover(item:) 由系统回写 `shell.page = nil`）。
- 根 sheet：CreateMenuSheet 下拉/点遮罩；AddEntry 取消；TodoEditor 取消；DeliveryEditor 取消；DeliveryListView「完成」；AIView「关闭」；Intro 关闭/下拉（`interactiveDismissDisabled`，自管 pull，Intro.swift:356-363）。
- 工作台 8 条 fullScreenCover 路由：Car/Weather/Festival/Expiry/Calculator/PayCode 传 `onBack { route = nil }`（Workbench.swift:238-248）；Reading/Customers(asPage:true) 用 `dismiss()`（234-236）。
- 子页嵌套 sheet 关闭：Weather 选城市「取消」（ToolWeather.swift:576-585 + CityPickerSheet）；Reading 添加源 X（ReadingViews.swift:86、AddSourceSheet）；Delivery 列表内新增/编辑 sheet 取消/记上；Countdown 新增/编辑；Car 设置；Profile 周期提醒 AddRecurring；AI 设置「关闭」/提醒「关闭」（AIView.swift:2533-2560+）。
- 详情推入返回：CustomerDetailView 显式 `.toolbar(.visible, for: .navigationBar)`（CustomersView.swift:360，注释「上层收起了导航栏，这里要把返回按钮要回来」）；MemoEditorView **没有**这一行（见 NAV-01）；设置二级页用自绘页眉返回。

---

## 2. P3-B 四重点核查（源码证据 + 触发路径）

### 2.1 根视图 9 呈现并发（结论：无 P0；2 条真实守卫缺口 + 1 类延时串行风险）

- 事实 1：9 处呈现全部挂在 ContentView 同一根 ZStack 链上（8 sheet + 1 fullScreenCover）。源码自己承认 SwiftUI 单次只能弹一个 sheet：TodayView.swift:343「两个 sheet 同时弹会丢」；ContentView.swift:668「同时弹两个 sheet 会丢，得等前一个收完」。
- 事实 2：项目已做的串行机制
  - `showingCreate` → `onDismiss: runPendingCreate`（ContentView.swift:169、669-679）：onDismiss 后清 `pendingCreate` 再写目标状态，顺序安全；选行时只置 `pendingCreate` 不直接弹目标。
  - `showIntro` 前查 `anotherSheetUp`（722-737），被挡则 `armIntroRetry` 每 600ms 重试，最多 300 次（746-760）。
  - 子页语音→编辑用固定等待：TodayView 460ms（345）、BusinessView 520ms（643/661）、island 300ms（ContentView:160）、记账成功灵动岛 420ms（EntryEditor:296）。
- **缺口 A（NAV-02，P2）**：`anotherSheetUp`（ContentView.swift:739-742）只覆盖根状态与 `shell.sheet/page`，不覆盖任何子页局部 sheet（Today 7 个、Business 5 个、Todo 5 个、Calendar 3 个、AIView 2 个、Profile 3 cover、Memo/Customers/Delivery/Workbench/Reading 内层等）。
  - 触发路径：冷启动 `scheduleWhatsNew()` 5 秒后 `presentWhatsNewIfReady()`；此时用户在任一 Tab 打开子页 sheet（例：今天页点「记收入」→ TodayView `draft` sheet #338；或今天页「今日晨报」AI sheet #350；或待办页分享 sheet #338）。`anotherSheetUp == false` → `seenVersion = Soda.version`（733）→ `showIntro = true`（734）→ 根 `.sheet($showIntro)` 与子页 sheet 同时活跃。
  - 无论框架最终丢哪一个，源码级后果已经成立：`seenVersion` 在「弹成功之前」就落盘；若根 sheet 被系统丢掉，`armIntroRetry` 因 `seenVersion == Soda.version` 立刻 break（753），这一版介绍永久不再弹（与 727 行注释「先不写，等它收完再弹」的设计意图相矛盾）。实际丢哪张 → **待运行复核（NOT RUN）**。
- **缺口 B（NAV-03，P2）**：`islandRouter.entry` 路径（ContentView.swift:155-162）注释写「等提示条收缩、上一个弹层（如果有）收完，再弹编辑页」，但实现只有 `sleep 300ms` 后 `createDraft = EntryDraft(entry:)`，**没有任何状态守卫**（不查 `anotherSheetUp` / `showingCreate` / `shell.page`）。
  - 触发路径：灵动岛 toast 可点（TodayView.swift:987-993 标记已收 / EntryEditor.swift:297-303 新记账）→ 点胶囊 → `IslandRouter.open(entry)` → root onChange → 300ms 内用户点底栏「＋」（或其它根 sheet 触发点）→ `showingCreate = true`；300ms 到 → `createDraft` 与 `showingCreate` 同时为真 → 同根两个 `.sheet` 并发（#3 + #4）。窗口 300ms，概率低但路径成立；框架结果待复核。
- **风险 C（NAV-12，P3）**：上述 300/420/460/520ms 固定延时都是「等上一個 sheet 收完」的启发式；系统动画慢/降级时可能弹空，属已知设计取舍，不当作已复现 Bug。
- 结论：根 9 呈现中，1↔2 由 AppShell.open 互斥（open 写一清一、openSearch 清 sheet）；3→4/5/6/7/8 由 onDismiss 顺序化；9 有根级守卫但漏子页 + 先写 seenVersion；island→4 无守卫。**P0 = 0**。

### 2.2 配送的两种呈现（结论：两种都可达且可关；另有 2 条死分支与文案差异）

| 维度 | 呈现 A：sheet | 呈现 B：整屏页 |
|---|---|---|
| 入口 | 今天页配送卡「配送列表」TodayView.swift:353、643；底栏＋→配送列表 ContentView.swift:184 | 侧栏「外卖配送」Sidebar.swift:885 |
| 构造 | `DeliveryListView()`（`isSheet=true` 默认、`asPage=false`）Delivery.swift:216-218 | `DeliveryListView(isSheet:false, asPage:true)` |
| 容器 | 自带 `NavigationStack`（Delivery.swift:244） | 同样自带 `NavigationStack`，外层为 `shell.page` fullScreenCover |
| 标题 | `navigationTitle("配送列表")`，`.inline` | 系统导航栏隐藏；页眉 `pageChrome("配送")`（359） |
| 关闭 | 工具栏左「完成」→ `dismiss()`（`isSheet` 分支） | 页眉 `PageCloseButton("关闭配送列表")` → `dismiss()` |
| 新增 | 工具栏右「＋」（`!asPage`）→ `adding = true` | 页眉 `PageActionButton("新增配送")` → `adding = true` |
| 行操作 | 同：点行 `editing = delivery`→sheet；右滑 送达/删除；列表内搜索；已送达前 30 单展开 | 同左 |
| 返回路径 | 完成按钮 / 下拉 | 关闭配送列表 / 下滑（fullScreenCover 默认） |
| 备注 | 根 #7 与 TodayView 的 showingDeliveries 是两个不同状态、同一视图；两处都可弹 | `toolbar` 中 `isSheet=false && asPage=true` → 不显示系统导航栏/工具栏额外按钮 |

- 死分支 1：`SidebarSheetHost .deliveries → DeliveryListView()`（Sidebar.swift:851 附近）不可达（`shell.sheet` 只在 `.entry` 时被赋值，Sidebar.swift:97-113）。
- 死分支 2：`TodayView.newDelivery` 声明（TodayView.swift:36）与 `.sheet(isPresented: $newDelivery) { DeliveryEditorView() }`（359-361）存在，但全工程无 `newDelivery = true` 写入点（grep 仅两处命中）→ 永不可触发。
- 其它可达配送路径：底栏＋→新增配送（ContentView #6）；客户详情 `CustomerActionCard`「排配送」原地形变直接 insert Delivery（CustomerCard.swift:334-360）；GlobalSearch 配送结果→DeliveryEditorView sheet（GlobalSearchView.swift:139）；Today 配送行点开→DeliveryEditorView sheet（TodayView.swift:362、600）。
- 未发现「进得去出不来」；仅标题/关闭文案两套（NAV-10, P3）。

### 2.3 AI 入口与会话隔离（结论：源码为视图级独立会话；未见共享会话设计，不合并）

**可达 AIView 入口（5 个 + 1 个不可达）**

| 入口 | 路径 | AIView 参数 | 呈现方式 | 源码 |
|---|---|---|---|---|
| E1 侧栏「AI 助手」 | SidebarEntry .ai → `shell.open(.ai)` → `shell.page=.ai` → SidebarPageHost | `.assistant, seed:nil` | fullScreenCover 整屏页；关闭 X dismiss | Sidebar.swift:898；Content/AppShell 148-153 |
| E2 底栏＋→「问 Soda 小苏打」 | CreateMenuSheet(.ai) → runPendingCreate(.ai) → `createAI` | `.assistant, seed:nil` | 根 sheet #8 | ContentView.swift:187-189、677 |
| E3 今天页「今日晨报」卡 | `aiRequest = AIRequest(seed: morningLine)` → sheet(item:) | `seed==nil ? .assistant : .morning, seed:` | TodayView sheet | TodayView.swift:350-352、468 |
| E4 小工具/工作台 → 计算器「记一笔」 | `confirm = AIRequest(seed:nil, preset:[card])` → sheet(item:) | `.assistant, seed:nil, preset:` | CalculatorTool 内 sheet（从 ToolsHub .calculator 或 Workbench route .calculator 进） | ToolCalculator.swift:55-57、363；Tools.swift:265+；Workbench.swift:246 |
| E5 工作台「快捷→查一下」 | sheet `.ask` → AIView | `.assistant, seed:nil` | Workbench sheet（.sheet item） | Workbench.swift:221-227 |
| E0（不可达） | SidebarSheetHost .ai | `.assistant, seed:nil` | `shell.sheet` 永不为 .ai | Sidebar.swift:865（对照 97-113） |

**会话是否共享（源码逐点）**
- AIView 内全部会话状态都是 `@State` 视图实例私有：`input`、`assistant = AssistantModel()`（AIView.swift:111）、`cards`、`lastAsked`、`channel`、`editProposal`、`replyText/Title`、`ocrText`、`started`（114）、`dictation` 等。仓库中**没有**任何 `ConversationStore` / 共享 `AssistantModel` / 会话持久化；`AssistantModel` 每次随 AIView 新建（AIView.swift:111）。
- 关闭页即销毁：AIView `.onDisappear` 只停 `VoiceReader` 并 `dictation.reset()`（AIView.swift:203-206），未落盘会话；再进任何入口都是全新空白会话（`conversationEmpty` 389）。
- 跨入口真正共享的只有进程级/持久化设施：配置 `AISettingsSnapshot` + `AIKeychain`、余额 `AIWallet.shared`（AIView.swift:158）、播报 `VoiceReader.shared`、提醒列表 `AssistantReminderStore`（UserDefaults，`AssistantReminder`/`AssistantReminders`，Assistant.swift）与系统本地通知；另外 AIView 内套 `AISettingsSheet`（185）、`AIRemindersSheet`（186）。
- 入口参数 `mode` 声明为 `let mode: AIMode`（AIView.swift:102），但全文件没有任何读取（grep `AIMode`/`.mode` 仅声明与调用点）→ `.morning` 与 `.assistant` 在现有实现里等价，行为只由 `seed` 是否为空决定（`handleFirstAppear` 1846-1860：有 seed 时清输入并 `morningPlan()`；无 seed 且有 `preset` 时直接摆卡）。
- 设计选择判定：A1 报告与 Sidebar 注释只统一「同一个目标页、同一个参数」（Sidebar.swift:53-57；A1 报告 §一），明确不改 AIView 内部；代码层面也没有共享会话接口。因此**「每个入口一份独立会话、关页即清」是现状/事实设计选择**，不属于 P3 应擅自合并的 Bug。若产品需要跨入口续聊，应另立设计任务（提升会话模型 + 明确持久化/清空策略），不在本轮范围。

### 2.4 侧栏高亮脱节（结论：存在 4 条确定的「高亮 ≠ 当前去向」路径；1 条为注释明示的设计行为）

**高亮状态来源**
- `SidebarView.activeEntry: @State SidebarEntry?`；init 从 `sidebar.lastOpened` 映射（Sidebar.swift:325 附近 init；`SidebarEntry.sheet` 映射 218-231）。
- 同步点只有两处：`onAppear { syncActiveEntry() }`（438）与 `.onChange(of: shell?.sheet)`（440）；`syncActiveEntry()`（471-477）取 `shell?.sheet ?? shell?.lastOpened`，再找 `SidebarEntry.allCases.first { $0.sheet == sheet }`，找不到就 `return`（保持旧值）。
- 行选中展示：`SidebarRowView(... selected: activeEntry == entry)`（646）；点行 `select(entry)` + `activate(entry)`（479-501）；拖动 `selectionDrag` 只 `select(target)` 不激活（527-536）。

**逐路径核查**

| 路径 | 状态变化 | 高亮实际行为 | 源码证据 | 判定 |
|---|---|---|---|---|
| 1 侧栏行点按（AI/工作台/阅读/功能介绍/备忘/客户簿/外卖配送/小工具） | `select(entry)` → `shell.open(sheet)`：page=item、lastOpened=item | 高亮=该行；下次打开侧栏 init 命中 lastOpened | Sidebar.swift:479-501、640-655、218-231 | 正常 |
| 2 侧栏底部「设置」 | `open(.settings)`：page=.settings、lastOpened=.settings；sheet 保持 nil；不调用 select | **当前仍停在旧行**（无 onChange 触发、无 select）；关闭设置重开侧栏：init 读 lastOpened="settings" 无 SidebarEntry 对应 → `activeEntry=nil` → **无任何高亮** | Sidebar.swift:671-674、97-113、471-477；`SidebarEntry.sheet` 218-231 无 .settings；旧报告 2C1-COMPLETION-REPORT.md:70 已记录「设置不对应菜单行→没有行被高亮」 | 脱节（NAV-06，P2） |
| 3 侧栏底部「记一笔」 | `open(.entry)`：sheet=.entry、lastOpened="entry" | onChange(sheet) 触发 sync，但 `SidebarEntry.sheet` 无 .entry → guard return 保留旧 highligh；重开侧栏：init lastOpened="entry" 无匹配 → 无高亮 | Sidebar.swift:677-679、97-113、440、471-477 | 脱节（NAV-06） |
| 4 侧栏底部「搜索」 | `openSearch()`：page=.search、sheet=nil、**lastOpened 不变** | 高亮仍停在上次打开那行；源码注释明说「搜索不是侧边栏的一项：打开它不改最近打开那一行的胶囊位置」 | Sidebar.swift:115-121、718 | **设计行为**（不算 Bug；但视觉上仍是脱节，供产品确认） |
| 5 外部重复入口：待办页「更多→备忘」 | TodoListView `showingMemos` fullScreenCover MemoPageView（335-337、576）不动 AppShell | 侧栏重开仍高亮上次侧栏条目，与当前正在看的备忘（确实由入口打开）不一致 | TodoListView.swift:335-337、576；MemoPageView MemoListView.swift:224 | 脱节（NAV-06，P3 同级） |
| 6 外部重复入口：经营页→客户簿；工作台→经营明细 | BusinessInfoCards NavigationLink 进 CustomersView（147-148）；Workbench `shell?.tab = .business; dismiss()`（419）不改 lastOpened | 高亮仍为上次侧栏条目 | BusinessInfoCards.swift:147-148；Workbench.swift:406-422 | 脱节（NAV-06） |
| 7 手指在侧栏内拖动选行 | selectionDrag 只改 activeEntry；onEnded 只清 draggingRows，不激活/不回退 | 松手后高亮停在新行但未打开任何页；注释说明这是有意的「拖动只高亮」 | Sidebar.swift:527-536、509-525 | **设计行为**（注释明示）；下次挂载/点行恢复 |
| 8 关闭侧栏页之后 | 各页 dismiss 只清 page；lastOpened 保留 | 重开侧栏高亮上次打开项（即使页面已关）；若上次为 settings/entry/search → 无高亮 | Sidebar.swift:81-85、471-477；各 Host 关闭见 §1.5 | 语义为「最近打开」；无高亮见路径 2/3 |

- 另：`syncActiveEntry` 先 guard 再赋值；找不到匹配时不会清空 activeEntry（471-477），所以「当前仍在内存中的 SidebarView」会保留旧行高亮，直至重建/点行。
- 未改侧栏几何/宽度/胶囊动画；以上纯逻辑。

---

## 3. P3-C 入口完整性清单

标记：✅ 可达且有返回；⚠️ 可达但有缺口/难找；☠️ 死路径；🔁 重复入口。

### 3.1 今天（Tab）
| 入口 | 去向 | 源码 | 状态 |
|---|---|---|---|
| 页眉侧栏按钮 / 麦克风 | Sidebar / VoiceRecordSheet→AddEntryView（460ms） | TodayHeader.swift:11-25；TodayView.swift:297、341-348 | ✅ |
| 周条 / 日期 | 只改选中日 | TodaySummary.swift | ✅ |
| 收款大卡眼睛 / 折角 / 记收入 / 记支出 | Privacy.setHidden；AddEntryView sheet | TodaySummary.swift；TodayView.swift:417-419 | ✅ |
| 今日待办卡：勾选 / 查看全部 | toggle；zoom overlay | TodayAgenda.swift；TodayView.swift:425-433 | ✅ |
| 放大详情里的待办行 | 勾选 / 长按删除（无编辑） | TodayAgenda.swift:255-266 | ⚠️ NAV-08 |
| 放大详情「记一笔」（明细空态） | AddEntryView | TodayView.swift:932 | ✅ |
| 待收横幅 → 催款卡 → 逐笔明细 | overlay；标记已收（灵动岛）；生成催款话术 sheet；有客户行 NavigationLink→CustomerDetailView | TodayView.swift:436-462、305-319；TodayReceivables.swift:239 | ✅（客户详情返回由 CustomerDetail toolbar visible） |
| 临期货卡 / 节日卡 | 展示（ExpiryTodayCard / FestivalTodayCard 无跳转） | ToolExpiry.swift:279；ToolFestival.swift:202 | ✅（只读展示） |
| 今日晨报卡 | AIView(morning, seed) sheet | TodayView.swift:468、350-352 | ✅ |
| 配送区：行点开/长按/全部展开/配送列表 | DeliveryEditorView sheet / 送达 / 删除 / DeliveryListView sheet | TodayView.swift:590-650、362、353 | ✅（`newDelivery` 死：36、359）☠️ |
| 当天明细卡 → zoom | 行点开→AddEntryView 编辑；长按删除；空态记一笔 | TodayView.swift:688-704、932、941 | ✅ |

### 3.2 经营（Tab）
| 入口 | 去向 | 源码 | 状态 |
|---|---|---|---|
| 页眉：侧栏 / 语音记一笔 | Sidebar；VoiceSheet→draft 520ms | BusinessView.swift:198-210、233-241、643/661 | ✅ |
| 月份卡 | 上/下月；回到本月 | BusinessMonthCard.swift | ✅ |
| 总览卡 | 只读 | BusinessSummaryCard.swift | ✅ |
| 收入趋势入口 | `IncomeTrendDetail` 全屏 overlay；closeTrend/下滑 | BusinessView.swift:244-252、404-435 | ✅（自绘返回） |
| 连续记账热力图 | 只读 | HabitCard | ✅ |
| AI 经营分析卡 | BusinessInsightSheet sheet | BusinessView.swift:488、230-232 | ✅ |
| 毛利卡 → 口径面板 | 原地展开；启用/停用 | BusinessView.swift:389-400 | ✅ |
| 月度预算卡 | BudgetSheet sheet | BusinessView.swift:224-226、461 | ✅ |
| 经营结果 / 现金流 / 近 7 天洞察 | 只读 | BusinessView.swift:429-450 | ✅ |
| 周期记账卡 → 面板 | 展开；AddRecurringView sheet；长按删除+撤销 | BusinessView.swift:227-229、466-475 | ✅ |
| 收款对账卡 → 面板 | 展开；标记已对账 | BusinessView.swift:476-484 | ✅ |
| 本月明细卡 | 编辑/删除/新增（AddEntryView sheet） | BusinessView.swift:490-500 | ✅ |
| 客户簿卡 | NavigationLink CustomersView()（栈内推入，返回系统按钮） | BusinessInfoCards.swift:141-160；CustomersView.swift:147-153 | ✅ |
| 空状态 | 记一笔；预算/周期/客户簿仍保留 | BusinessView.swift:344-365 | ✅ |

### 3.3 待办（Tab）
| 入口 | 去向 | 源码 | 状态 |
|---|---|---|---|
| 页眉：侧栏 / 语音待办 | Sidebar；VoiceSheet | TodoListView.swift:292-304、325-333 | ✅ |
| 完成度卡 / 周条 | 只读/选日 | TodoListView.swift:220-235 | ✅ |
| 快速添加 | 直接 insert（选中日） | TodoListView.swift:437-470 | ✅ |
| 待办行 | 点=勾选；右滑=删除；**长按=编辑/加提醒/删除** | TodoListView.swift:632-651 | ⚠️ 编辑仅长按（NAV-07） |
| 已完成折叠 / 清除 | 标题展开；confirmationDialog | TodoListView.swift:305-317 | ✅ |
| 空态 / 全完成卡 | 加一件（showingAdd sheet，defaultDate: selected） | TodoListView.swift:490、514、319-321 | ✅ |
| 更多→备忘 | fullScreenCover MemoPageView（整屏，自带关闭） | TodoListView.swift:335-337、570-578 | ✅（返回见备忘） |
| 更多→整页分享 | Menu 三选→渲染图→ActivityShareSheet sheet | TodoListView.swift:338-341、580-612 | ✅ |

### 3.4 日历（Tab）
| 入口 | 去向 | 源码 | 状态 |
|---|---|---|---|
| 页眉：侧栏 / 语音加日程 | Sidebar；VoiceSheet→直接 insert 选中日 | CalendarView.swift:75-84、98-106 | ✅ |
| 月历 | 上月/下月/今天/选日 | CalendarView.swift:294-420 | ✅ |
| 事项行 | 点=勾选；右滑删除；**长按=编辑/删除** | CalendarView.swift:198-226 | ⚠️ 编辑仅长按（NAV-07） |
| 空态卡「加一件」 | TodoEditorView(defaultDate: selected) | CalendarView.swift:154、92-94 | ✅ |
| **已有事项的某天** | 无页面内新增按钮；只能语音（进选中日）或底栏＋（加待办固定 .now） | CalendarView.swift:75-84（页眉无＋）、154 唯一置真；ContentView.swift:673-674 → TodoEditorView(defaultDate:.now) | ⚠️ NAV-05（P2） |

### 3.5 AI
见 §2.3 表格：E1 侧栏 / E2 加号 / E3 晨报 / E4 计算器 / E5 工作台 = 5 个可达入口；E0 死分支。AI 页内：设置（AISettingsSheet sheet，关闭）、我的提醒（AIRemindersSheet sheet，关闭）、`去设置/去充值`（`openURL` 充值或 showSettings）。关闭：头部 X。✅（会话不共享为设计现状，见 §2.3）。

### 3.6 备忘 / 客户 / 配送
- **备忘**：入口 = 侧栏「备忘」（页）+ 待办「更多→备忘」（整屏 cover）🔁。页内：搜索（`ModuleSearchField`）、新建（页眉＋ / 空态按钮 / 确认对话框 写一条/语音备忘）、行推入 MemoEditorView、左滑置顶、右滑删除（4.5s 撤销）。返回：列表页眉关闭；**MemoEditorView 无可见返回/关闭** ⚠️ NAV-01（P1）。MemoEditorView 保存：直接绑定模型 + 更新 updatedAt，无保存按钮（非导航范围）。
- **客户**：入口 = 侧栏「客户簿」（页，NavigationStack 包裹）+ 经营「客户簿」（栈内推入）+ 今日待收行（NavigationLink）+ 全局搜索客户结果 + 工作台「催款」（fullScreenCover，**缺 NavigationStack** ⚠️ NAV-04）。页内：搜索、加客户（页眉＋ / 空态 / toolbar 加号 → AddCustomerView sheet）、行→CustomerDetailView、右滑删除（confirmationDialog）。详情：CustomerActionCard（记一笔→AddEntryView sheet；排配送→原地形变；打电话；看账目滚动）、往来行编辑（AddEntryView sheet）、左滑标记已收、右滑删除（撤销）。返回：列表页眉关闭；详情系统返回按钮（toolbar visible，360）。
- **配送**：见 §2.2（A sheet / B page，2 个死分支，3 个新增路径）。返回全部可达。

### 3.7 小工具（18 件）与工作台
- 入口：侧栏「小工具」→ ToolsHubView（分组：算钱收钱 6 / 账目与提醒 3 / 日子与天气 4 / 屏幕与手感 5 / 车况 1；Tools.swift:106-141、166-260；车况仅整行入口）。每件进 `ToolPage(title:onBack:)`，左上「返回小工具」（Tools.swift:353-364）✅。
- 子功能入口：计算器→AI 确认卡 sheet（ToolCalculator:55-57）；收款码→全屏亮屏 cover（ToolPayCode:121，自带关闭？见下）；天气→手动选城市 sheet（ToolWeather:576-585，CityPickerSheet 取消）；节日/临期/对账/分享（Reconcile:366、ShareStudio:485）；倒数日→新增/编辑 sheet + 通知被拒 alert（Countdown:253、259、265）；全屏时钟→cover（Clock:128）；车况→设置 sheet（CarViews:203）；其他工具页内自管。
- 工作台（SidebarPageHost .workbench → WorkbenchView(asPage:true)）：页眉关闭；header 天气→route .weather；晨报播报（VoiceReader id workbench-brief）；经营大格→`shell.tab=.business; dismiss()`；今日三件事→勾选 / .todo sheet；三小格→weather/festival/expiry route；RSS 精选→reading route；快捷六格→entry sheet / ask(AI) sheet / reading route / dunning→**customers route（无 NavigationStack → 行 NavigationLink 失效，NAV-04）** / calculator route / paycode route；番茄钟；车况→car route。全屏路由 8 条见 Workbench.swift:231-249，返回 `route=nil` 或 `dismiss()` ✅（customers 详情例外 ⚠️）。

### 3.8 阅读 / 功能介绍 / 全局搜索 / 设置
- **阅读**：侧栏页 + 工作台 route 两个入口；两个 Tab（今日/频道）；今日焦点/频道卡/文章列表→内部 detail（onBack）；频道「添加订阅源」sheet（X 关闭）；收藏左滑取消；关闭页眉。✅
- **功能介绍**：侧栏页（GuideView asPage:true，右上「关闭」）；Intro 内嵌套 sheet（GuideView 带「跳过」）；设置关于「功能介绍」fullScreenCover（GuideView asPage:true，关闭）。✅
- **全局搜索**：唯一入口=侧栏底部搜索胶囊（openSearch→page .search）；结果→账目 AddEntryView sheet / 客户 push CustomerDetailView / 待办 TodoEditorView sheet / 备忘 push MemoEditorView（⚠️ NAV-01）/ 配送 DeliveryEditorView sheet；关闭页眉。✅（备忘返回缺口）
- **设置**（唯一入口侧栏底部齿轮；ProfileView asPage:true；另 AIView 内可进 AI 配置 sheet 🔁）：
  - AI 服务 → 二级页 AISettingsSection（服务商/端点/Key/模型/余额默认隐藏点开/测试连接）；返回「返回设置」。✅
  - 隐私与安全：隐藏收款金额 Toggle（与 Today 眼睛/折角同一 `Privacy`）；隐私显示二级页（PrivacySurfacesPreview 样张 + 说明；**无开关**，开关在首页/今天页）⚠️ NAV-13。
  - 提醒：每日摘要 Toggle + 时间；周期提醒二级页（清单 + AddRecurringView sheet；删除仍在经营）。✅
  - 声音与触感二级页（音效/触感/时机/点击音效/点击触感 + VoiceSettingsSection/DoubaoSettingsSection）。✅
  - 主题与外观二级页（外观三选 + 材质三选 + 样张 + 系统降透明度说明）；返回。**强调色入口不在此页**，只在 小工具→颜色转换→「主题强调色」卡（ColorTool.swift:463-536）⚠️ NAV-11（P3 难找；Guide 文案提到强调色可自定）。
  - 数据管理：导出 CSV cover / 备份与恢复 JSON cover（BackupPageView 自带页眉关闭 + 导入/恢复）、载入示例（空库直接；有数据 confirmationDialog；sampleLoaded 禁用）、清空全部（confirmationDialog）。✅
  - 关于：版本、功能介绍 cover；说明提示。✅

### 3.9 新增 / 编辑 / 详情 / 返回 总表（缺口汇总）
- ✅ 有返回/关闭：AddEntry（取消）、TodoEditor（取消）、DeliveryEditor（取消）、AddMemo（取消）、MemoEditor（**仅系统默认返回；在 asPage 页面内被隐藏 → NAV-01**）、AddCustomer（取消）、CustomerDetail（toolbar visible）、DeliveryList（完成/页眉关闭）、Settings 二级（页眉返回）、Reading detail（onBack）、ToolPage（返回）、Workbench 路由（onBack/dismiss）、Guide/Intro（关闭/跳过）、AI（关闭）。
- ⚠️ 缺口：NAV-01 MemoEditor 返回；NAV-04 Workbench 客户簿栈缺失；NAV-05 日历非空日无新增；NAV-07 待办/日历编辑仅长按；NAV-08 今天页待办不可编辑；NAV-11 强调色入口埋在小工具；NAV-13 隐私显示页无开关。
- ☠️ 死/重复：SidebarSheetHost 非 entry 分支（含第二个 AI 入口 865、第二个配送入口、Memo/Customers 等）；TodayView.newDelivery；TabBarHider 未引用；AIView.mode 未读取；GlobalSearchView（asPage:false）只可能由死 SidebarSheetHost 进入。

---

## 4. 状态关系图（导航核心状态）

```
UserDefaults / Keychain（跨启动）
 ├ sidebar.lastOpened ──► AppShell.init / SidebarView.init.activeEntry
 ├ seenVersion ──► ContentView.showIntro 抑制
 ├ amountHidden ──► Privacy.store（Today 眼睛/折角、Settings Toggle、Share/Speak）
 ├ aiProvider/aiBaseURL/aiModel/aiModelListJSON ─► AISettingsSnapshot / AISettingsSection
 ├ AIKeychain（key）─► AISettingsSnapshot.missing；AIView 状态行
 ├ AssistantReminderStore ─► AssistantModel.reminders（跨 AI 入口共享提醒列表）
 └ ReadingStore/CarStore/WeatherCache/ThemeSettingsStore/Privacy/VisualQuality …

AppShell(@Observable, .environment)
 ├ tab: AppTab(.today/.todos/.calendar/.business；.newEntry 不落地)
 │    ├ .onChange → mountedTabs.insert(tab)（懒建）
 │    └ IslandRouter.todosAt → tab = .todos（ContentView:164-167）
 ├ sidebarOpen: Bool / progress: 0…1 ──► reveal ──► sidebarStage / MuseCardSurface / TabCardSync / cardDismissStrip
 ├ lastOpened: SidebarSheet?（= UserDefaults sidebar.lastOpened）
 ├ sheet: SidebarSheet? ──► 根 .sheet(item) ──► SidebarSheetHost（仅 .entry 可达）
 └ page: SidebarSheet? ──► 根 .fullScreenCover(item) ──► SidebarPageHost
        ▲ open(item)：entry→sheet，其余→page；openSearch()→page=.search（不改 lastOpened）
        ▼ 各页 dismiss() → 系统回写 page=nil

ContentView 根局部状态（9 呈现）
 showingCreate ──onDismiss──► runPendingCreate ──► pendingCreate ──►
     ├ .entry   → createDraft  ─► #4 AddEntryView
     ├ .todo    → createTodo   ─► #5 TodoEditorView(.now)
     ├ .delivery→ createDelivery► #6 DeliveryEditorView
     ├ .deliveries→ showingDeliveries ─► #7 DeliveryListView
     └ .ai      → createAI     ─► #8 AIView
 showIntro ◄── scheduleWhatsNew(5s) / presentWhatsNewIfReady / armIntroRetry(600ms×300)
     guard: !showIntro && scenePhase==active && seenVersion!=version && !anotherSheetUp(仅根)
     seenVersion 在 showIntro=true 之前落盘（733）
 islandRouter.entry(onChange) ──300ms 无守卫──► createDraft(#4)
 IslandToastCenter（队列≤3，单条播放）→ IslandToastOverlay → action

子页局部呈现（每个 Tab 独立 state，不进入 anotherSheetUp）
 TodayView: draft / showingVoice / aiRequest / showingDeliveries / dunningRequest / newDelivery(死) / editingDelivery
 BusinessView: draft / showingBudget / showingRule / showingInsight / showingVoice / trendOpen(overlay)
 TodoListView: showingAdd / editTarget / showingVoice / showingMemos(cover) / sharePayload
 CalendarView: showingAdd / editTarget / showingVoice
 AIView: showSettings / showReminders (+ PhotosPicker；conversation/assistant 视图私有)
 ProfileView: showingCSV / showingBackup / showingGuide (cover) + confirmingClear / confirmingSeed (dialog)
 SidebarView: activeEntry（本地）◄ init(lastOpened)、onAppear sync、onChange(sheet) sync、select(row)、selectionDrag
```

---

## 5. 问题分级（P0–P3）

分级口径：P0 崩溃/数据丢失/核心不可用；P1 主要路径死路或核心入口失效；P2 状态不一致/条件缺口/需绕行；P3 发现性/一致性/死代码/文档级。

- **P0：0 项**（导航范围未见崩溃、数据丢失或 AI 确认写入绕过；未改任何保存/确认逻辑）。

| ID | 级别 | 问题 | 源码证据 / 触发路径 | 实际行为 / 复核 | 最小修复建议（仅建议，未改） |
|---|---|---|---|---|---|
| NAV-01 | P1（待真机复核） | MemoEditorView 推入后无可见返回/关闭 | `MemoListView.swift:156`、`GlobalSearchView.swift:325` 推入 MemoEditorView（274-309）；父页 asPage 时 `.pageChrome`（MemoListView:109 / GlobalSearchView:121）隐藏系统导航栏；MemoEditorView 只设 `navigationTitle`（292）与 toolbar 项，无 `.toolbar(.visible, for:.navigationBar)`。对照 CustomerDetailView.swift:360 明确加了同一行并注释「上层收起了导航栏，这里要把返回按钮要回来」。路径：侧栏备忘→点一条；待办更多→备忘→点一条；全局搜索→备忘结果 | 预期：返回按钮不可见（只剩系统边缘手势与否待复核）；编辑页的置顶 toolbar 项也可能不显示。**NOT RUN** | 在 MemoEditorView 加 `.toolbar(.visible, for: .navigationBar)`（与 CustomerDetailView 同款），不动其它 |
| NAV-02 | P2 | 版本介绍弹层守卫不覆盖子页 sheet，且 seenVersion 先落盘 | ContentView.swift:739-742 `anotherSheetUp` 只含根状态；722-737 先 `seenVersion=version`（733）再 `showIntro=true`（734）；753 retry 遇 seenVersion 即 break。触发：启动 5 秒时任一子页 sheet 开着（Today draft/AI/配送、Todo 分享…）→ 根 sheet 并发；若被系统丢弃→版本介绍永不补弹 | 根 vs 子页 sheet 冲突；丢哪张取决于框架/时序。**NOT RUN** | 把子页呈现纳入统一「有弹层」判定，或改由根协调器排队；`seenVersion` 改到介绍真正上屏/关闭后再写（onDismiss 已写，去掉提前写） |
| NAV-03 | P2 | islandRouter 跳编辑笔无守卫延时 | ContentView.swift:155-162：注释称等上一个弹层收完，实际仅 `sleep(300ms)` 后 `createDraft=...`；触发：点灵动岛胶囊后 300ms 内触底栏＋→showingCreate=true；两根 sheet #3/#4 并发 | 低概率并发；可能吞一张 sheet。**NOT RUN** | 设置 `createDraft` 前检查 `anotherSheetUp`（排除 pending 自身），有弹层则挂 pending 或等 onDismiss 后再弹 |
| NAV-04 | P2 | 工作台「催款」进客户簿缺 NavigationStack，点客户行不会推入详情 | Workbench.swift:231-237 `.fullScreenCover(item:$route){ case .customers: CustomersView(asPage:true) }`；CustomersView 本身无 NavigationStack，行 `NavigationLink`（CustomersView.swift:189）；对照侧栏 Sidebar.swift:881-883 明确 `NavigationStack { CustomersView(asPage:true) }` | 客户簿可看/可关，点行详情跳转失效（无栈）。**NOT RUN** | Workbench `.customers` 路由用 `NavigationStack { CustomersView(asPage:true) }` 包裹（与侧栏一致） |
| NAV-05 | P2 | 日历某天已有事项时无新增入口；底栏＋加待办固定今天 | CalendarView.swift:75-84 页眉只有侧栏+语音；`showingAdd` 仅在空态卡置真（154）；`ContentView.swift:673-674` `.todo` → `TodoEditorView(defaultDate:.now)`；只有语音（CalendarView:98-106）进选中日 | 想在已有安排的那天加第二件：只能语音或切待办页快速添加。**NOT RUN** | 日历页眉加一颗「＋」按钮 → `TodoEditorView(defaultDate: selected)`（沿用已有 showingAdd 绑定） |
| NAV-06 | P2 | 侧栏高亮与当前去向脱节（设置/记一笔无映射、外部入口不改 lastOpened） | 见 §2.4 路径 2/3/5/6：Sidebar.swift:97-121、218-231、440、471-477、671-679；TodoListView:335-337/576；BusinessInfoCards:147；Workbench:419；旧报告 2C1:70 亦记录「设置不对应菜单行→无高亮」 | 进设置/记一笔时旧行仍亮，重开无高亮；经营→客户簿/待办→备忘后侧栏高亮不更新。**NOT RUN** | 明确「高亮=当前去向」还是「最近打开」：若前者，为 settings/entry/search 建显式映射并在 open/openSearch/外部入口同步（或统一由 shell.page/sheet/tab 推导）；不改行几何 |
| NAV-07 | P3 | 待办/日历「编辑已有事项」只藏在长按 contextMenu | TodoListView.swift:632-651（右滑只有删除；context 编辑/加提醒/删除）；CalendarView.swift:198-226（同） | 用户难发现编辑；快捷添加/新增均不能编辑已有项。**NOTE** | 行右滑加「编辑」或行内可见 editorial 入口（保持动作不合并/不删） |
| NAV-08 | P3 | 今天页待办（卡内与放大详情）无编辑入口 | TodayAgenda.swift:153-215（点=勾选）、241-266（zoom 行点=勾选、context 只有删除）；TodayView.swift:941-944 | 改标题/日期必须切到待办/日历（且长按）。**NOTE** | 在 TodayAgendaZoomRows 的 context 增加「编辑」（把已有 editTarget 状态传进来） |
| NAV-09 | P3 | 死代码/重复分支：SidebarSheetHost 非 entry 全不可达；TodayView.newDelivery 永假；TabBarHider 未被引用；AIView.mode 未读取 | Sidebar.swift:97-113 vs 834-869（AIView 865、DeliveryListView 等不可达）；TodayView.swift:36、359（grep 无 `newDelivery = true`）；TabBarHider.swift 全域无引用；AIView.swift:102 `let mode` 无读取（`.morning` 等同 `.assistant`） | 不影响当前可达路径；后续改动易误判/误用「多出的一套入口」。**NOTE** | 清理或显式标注不可达分支/参数（不在 P3 合并功能；如需保留说明加注释即可） |
| NAV-10 | P3 | 配送两种呈现标题/关闭文案不一致 | Delivery.swift:216-218、359-383；Sidebar.swift:885；TodayView.swift:353、ContentView.swift:184 | A「配送列表」+完成 vs B「配送」+关闭配送列表；功能等价。**NOTE** | 统一标题/关闭文案（或注释说明两模式） |
| NAV-11 | P3 | 强调色设置只在小工具→颜色转换页 | ColorTool.swift:463-536（主题强调色/设为强调色/恢复品牌绿）；ProfileView AppearanceSettingsPage（709-940）无入口；GuideView.swift:343 文案提「强调色也能自己定」 | 主题设置里找不到强调色，需绕到小工具。**NOTE** | 主题与外观页加一行跳转/复用该控件，或功能说明指明位置 |
| NAV-12 | P3 | 固定 sleep 串行弹 sheet 的时序风险 | TodayView.swift:343-348（460ms）、BusinessView.swift:643/661（520ms）、ContentView.swift:160（300ms）、EntryEditor.swift:296（420ms 灵动岛） | 动画慢/后台切换时目标 sheet 可能弹空。**RISK** | 改由 onDismiss / 状态确认驱动（最小改动可复用 onDismiss），不动业务 |
| NAV-13 | P3 | 设置「隐私显示」页只有样张与说明，无总开关 | ProfileView.swift:444-460（PrivacyDisplayPage 仅 PrivacySurfacesPreview + SettingsHint；提示「总开关在设置首页」）；Toggle 在 168-171 | 进页想改开关却点不到，需退回首页。**NOTE** | 页内补同一 Toggle（复用 Privacy.store.binding）或首行明确回跳入口 |
| NAV-14 | P3 | 空/重复启动说明：GlobalSearchView(asPage:false) 路径不可达 | SidebarSheetHost .search（不可达）；唯一可达 asPage:true（Sidebar 895） | 无用户影响。**NOTE** | 随 NAV-09 一起清理 |

（NAV-14 并入 NAV-09 亦可；此处独立列出便于回归。）

---

## 6. 最小修复建议汇总（按优先级；全部为建议，本轮未改代码）

1. NAV-01：`MemoListView.swift` MemoEditorView 增 `.toolbar(.visible, for: .navigationBar)`（对齐 `CustomersView.swift:360` 已有修复模式）。
2. NAV-04：`Workbench.swift:236` `.customers` 路由外包 `NavigationStack { CustomersView(asPage: true) }`（对齐 Sidebar.swift:881-883）。
3. NAV-05：`CalendarView.swift` 页眉增加＋→ `TodoEditorView(defaultDate: selected)`（复用已有 `showingAdd` sheet）。
4. NAV-02：`ContentView.swift` 统一呈现协调：`anotherSheetUp` 纳入子页弹层状态或集中路由；`seenVersion` 不在弹前写（保留 onDismiss 写）。
5. NAV-03：`ContentView.swift:155-162` island 跳转前检查 `anotherSheetUp`；有弹层挂起，等 onDismiss 后再弹 `createDraft`。
6. NAV-06：`Sidebar.swift` 定义「高亮=当前去向/最近打开」单一来源；为 `.settings/.entry/.search` 提供显式映射或清空策略，并在外部等价入口（Todo→备忘、Workbench→客户簿/经营）同步。
7. NAV-07/08：待办/日历/今天 zoom 增加可见或 context「编辑」（复用已有 `editTarget` / `TodoEditorView`），不删任何现有动作。
8. NAV-09/10/11/13/14：清理或注释死分支、统一配送文案、主题页补强调色入口、隐私页补开关或回跳、删除不可达 asPage:false 路径；不改 TabView/侧栏几何/主题令牌/SwiftData/AI 确认写入。

---

## 7. 回归清单（修复后逐项验证；当前均为待执行）

1. 根 9 呈现互斥：底栏＋→五项逐一选，目标 sheet 出现且 CreateMenuSheet 已收；选中态始终回原 tab。
2. 版本介绍：冷启动 5s 时分别停在 今天/待办/日历/经营 且任一子页 sheet 打开 → 不并发丢介绍；关闭后 seenVersion 记下；下次不再弹。
3. 灵动岛：今天页标记已收→点胶囊→改这一笔 sheet；300ms 内点＋→不并发、不吞。
4. 侧栏高亮：行点（AI/工作台/阅读/功能介绍/备忘/客户簿/外卖配送/小工具）；设置；记一笔；搜索；经营→客户簿；待办→备忘；工作台→经营明细；重开侧栏无错位/无假高亮。
5. 侧栏行关闭层/左缘滑/浮卡左滑/头部 X 四种开合不变（几何、78%、0.92、重叠10）。
6. 配送 A：今天页配送列表（完成关闭、行编辑、新增、送达、删除）；底栏＋→配送列表；搜索。
7. 配送 B：侧栏外卖配送（页眉关闭、新增、行编辑、送达、删除）；确认与 A 文案一致。
8. AI 入口 E1–E5：逐一进入/关闭，确认各入口会话独立（输入/确认卡不串）；提醒列表共享一致；设置/余额/Key 只显示后4位；关闭后再进为空会话。
9. 备忘返回：侧栏备忘→点一条→可返回；待办更多→备忘→点一条→可返回；全局搜索→备忘结果→可返回；编辑置顶按钮可用。
10. 工作台催款：工作台→快捷催款→客户簿→点客户→能进详情并返回。
11. 日历新增：选中已有事项的一天→页眉＋→编辑器默认选中该日→保存回列表；空日同。
12. 待办/日历/今天编辑：长按/新入口编辑标题日期提醒；删除/勾选/撤销行为不变。
13. 设置：AI 服务（Key 后4位/余额默认隐藏/测试连接/返回）；隐私开关与今天页眼睛/折角同步；隐私显示页；主题与外观（外观三选/材质三选/返回）；强调色入口（若加）；导出/备份/恢复/示例/清空对话框；功能介绍 cover 可关。
14. 工具 18 件逐一进/回；天气选城市取消；计算器→AI 确认卡关闭；收款码/时钟全屏可退；倒数日/车况 sheet 可关。
15. 阅读：今日/频道/文章/外观/加源关闭/返回；工作台阅读入口返回。
16. 全局搜索：5 类结果跳转与返回（账目/待办/配送 sheet 关；客户详情返回；备忘见 9）。
17. 开屏→首页同一帧切换、无弹层重复；Topic/Popover 仍为 0（不引入）。
18. 深色/浅色/液态/毛玻璃/纯白实色不回归（本审计不改主题；回归时择一做抽查）。

## 8. NOT RUN / 待复核与护栏声明

- 本轮未运行 App（run=0）、未 build；所有「框架最终丢哪张 sheet / 隐藏导航栏是否继承 / 是否还剩边缘滑回」标 **NOT RUN**，修复批次或复审时用真机/运行补证。
- 未改 Swift（0 文件）、未改资产中既有代码/文档、未删/合并/隐藏任何功能、未改 TabView/侧栏几何/主题/SwiftData 保存/AI 确认写入；未启动 P4。
- 新增交付资产仅本报告：`P3-NAV-ENTRY-AUDIT-REPORT.md`。
