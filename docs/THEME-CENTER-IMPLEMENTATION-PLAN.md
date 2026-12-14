 # Soda 小苏打｜全局主题中心实施方案

> **文档版本**：v2（整合 6 处源码更正）
> **文档状态**：方案（未实施）。等待用户批准 B0 后按批次推进。
> **落库路径**：`docs/THEME-CENTER-IMPLEMENTATION-PLAN.md`
> **用途**：交付给具备 GitHub 能力的 Muse AI 工作流，由该工作流**自行读取仓库、核对当前源码**，再落库。本文档作者**没有**读取 GitHub 当前 HEAD，**没有**创建文件、**没有**提交代码、**没有**做任何实施。
> **归档提示**：本文件属仓库文档，不得加入 App 目标资源（该工程会把平铺资产拷进 bundle 根目录，`docs/` 不应进入产物）。

---

## 0. 文档元信息

| 项 | 值 |
|---|---|
| 基线（用户告知，**未独立验证**） | 源码包 `644f64dd`，仓库 HEAD `b424e80` |
| 依据 | 《Soda 小苏打 · 全局主题中心实施前审计》+ 本地同源工程副本逐行核对 |
| 作者能力声明 | 无 GitHub 访问；无 shell；无法 `git status`/`git log`/`git show`/`git diff` |
| Git 工作区 | **由用户方核实为干净**（`git status` 无输出，HEAD `b424e80`）。本文档**未**独立验证 |
| 已确认决策 | D1 / D2 / D3（§5），不可在本轮被改写 |
| 实施进度 | **0**。B0 尚未开始 |

---

## 1. 交付摘要

1. 主题中心 = **两个新轴**（视觉材质、全局外观），叠加在**已有四套颜色状态**（Paper 系列 / ThemeAccent / WallpaperStore / FestivalThemeStore）之上，**不复制**任何节日或壁纸逻辑。
2. 三材质只需改**两个渲染收敛点**：`GlassBackdrop`（`Glass.swift:18`）与 `GlassControlBackground`（`Glass.swift:310`）。卡片类（`glassCard`/`cardRow`/`CardBlock`/`Bento*`/`heroCard`/`liquidCard`）**全部**最终落到 `GlassBackdrop`，因此 8 个页面零逐页改动。
3. 两个收敛点的既有签名带默认值（`GlassBackdrop(shape:strength:)`，`strength` 默认 `.light`，见 `Glass.swift:19-20`）⇒ 新增 `material` 参数**带默认值 `.liquid`** 即可保持全部现有调用点零改动，并使"单点回退"成立。
4. 外观三态注入点为 `App.swift` 根级 `.preferredColorScheme(_:)`；默认 `.system` ⇒ 参数 `nil` ⇒ 与现状**逐像素等价**。
5. 默认 `.liquid` + `.system`：升级后现有用户视觉**零变化**。
6. D2 的降级链**已有两条在源码中就位**（`VisualFX.swift:40` + `Glass.swift:33/:321`），本轮唯一要新写的是**"把原因读出来给设置页显示"**，**不得**重写既有判据。
7. 三个未知量必须在 B0 实测；不通过**不得进入 B1**。

---

## 2. 证据分级与校验状态

| 级别 | 含义 | 处置 |
|---|---|---|
| **L1** | 本轮在源码中逐行核对到的行号（可在仓库直接复核） | 可直接作为实施依据 |
| **L2** | 基于 L1 结构 + 项目笔记的推断 | 实施时以 L1 复核确认为准 |
| **L3** | 尚未验证，只能靠 B0 实测或后续逐行核 | **不得写成已完成/已验证** |

### 2.1 L1 证据总表（本轮核对，按文件）

| 文件 | 关键 L1 证据 |
|---|---|
| `App.swift` | `:8` `@AppStorage(VisualQuality.key)`；`:28-29` `body: some Scene`/`WindowGroup`；`:32` `.tint(.primary)`；`:34` `.environment(\.visualQuality…)`；`:43-79` `ModelContainer` 兜底；`:117` `.background(Paper.background)` |
| `Glass.swift` | `:8` `enum GlassStrength`；`:18` `struct GlassBackdrop`；`:19` `let shape`；`:20` `var strength = .light`；`:25` `accessibilityReduceTransparency`；`:33` `solid` 判据；`:42-45` `scrim`（深 `0x041A12@0.28` / 浅 `0xF3F8F1@0.22`）；`:48` `body`；`:50/:54/:57` 实色与 `.glassEffect`；`:70` `if !solid`；`:86` `strokeBorder` 棱；`:96` `lineWidth`；`:108-109` 实色 hairline；`:116-117` 强度 alpha；`:132-140` `GlassCardModifier`；`:149` `glassCard(_:radius:)`；`:161-173` `SolidPanelModifier`（`:170` `compositingGroup`）；`:181-182` `solidPanel`；`:187-196` `GlassCard`；`:204/:236/:271` 三个胶囊按钮样式；`:310-311` `GlassControlBackground`；`:315` 降透；`:318/:321/:328/:339` 分支与 `.glassEffect`；`:356` `glassControl(_:tint:interactive:)` |
| `Theme.swift` | `:127-132` `paperBackground()`（`:132` 内建 `WallpaperBackground()`）；`:157` `pinnedHeader()`；`:164` `.background { PageBandBackground() }`；`:167/:185` `listRowBackground(.clear)`；`:206` `struct PageBandBackground`；`:211` `WallpaperFill(size: screen)`；`:564` `CardRowModifier`；`:585` 行背景 = `GlassBackdrop`；`:606/:611` `cardRow` 两个重载；`:638` `.glassCard(strength)` |
| `PageHeader.swift` | `:13` `var band: PageBand = .wallpaper`（**默认值即整屏裁切**）；`:52-53` `case .wallpaper: PageBandBackground().ignoresSafeArea(edges: .top)`；`:79` `.glassControl(Capsule…)` |
| `TodayHeader.swift` | `:12` `PageHeader(title: "今天", band: .none)` |
| `ReadingViews.swift` | `:1026` `.background { PageBandBackground() }`（文章页顶栏）；`:1038` `.background { PageBandBackground() }`（同顶栏 2pt 进度条）；`:358/761/824/1378/1422` `glassCard`；`:544/960/1309` `paperBackground` |
| `Bento.swift` | `:163` `GlassBackdrop(`；`:214` `.glassCard(strength)` |
| `VisualFX.swift` | `:13-16` `enum VisualQuality { full, lite, economy }`；`:40` `usesGlass: Bool { self != .economy }`；`:42` `usesTilt`；`:44` `animates`；`:193` `heroCard(radius:)`；`:196` `GlassBackdrop(`；`:319` `liquidCard(`；`:327` `GlassBackdrop(` |
| `FestivalTheme.swift` | `:13` 四 case；`:19-22` 中文名；`:29-32` 描述；`:38-41` 图标；`:48-51` `kind` 映射；`:59-62` 浅强调色；`:68-71` 深强调色；`:78` `happens(on:)`；`:95` `lunarMatch`；`:103` `windowDay`；`:114` `active(on:)`；`:119` `upcoming(after:)`；`:139-141` `ThemeAccent` + `shared`；`:179/185/195` `set/setCustom/clearCustom`；`:226-228` `FestivalThemeStore` + `shared`；`:244` `setFollow`；`:253` `active(on:)` |
| `BriefSync.swift` | `:19` `scenePhase`；`:36` `reconcile()`；`:37` `refreshAuto()`；`:40` `syncAccent()`；`:48` `onChange(of: scenePhase)`；`:54` `refreshAuto()` |
| `Wallpaper.swift` | `:19` `themes`；`:85` `.preferredColorScheme(editing)`（试铺预览）；`:132-133` `.scrollEdgeEffectHidden`（**不是入口**）；`:225/:283/:598` `glassControl`；`:244/266/308/383/523` `glassCard`；`:484` `festivalPack` 循环；`:499-500` `follow` 绑定；`:532` `FestivalTheme.active()`；`:566` `scenePack` 循环；`:605/620/673` `syncAccent()` |
| `WallpaperPalette.swift` | `:16` 节日 case；`:33-36` 中文名；`:74` `haloPack`（4）；`:77` `festivalPack`（4）；`:80` `scenePack`（1）；`:128` `decor`；`:315/342/370/393` 四套 `WallpaperSpec` |
| `WallpaperRenderer.swift` | `:243-250` 四节日分派；`:261/420/702/885` 四个渲染函数 |
| `WallpaperStore.swift` | `:13-14` `final class` + `shared`；`:22-30` 浅深两槽 + 照片平均色；`:117` `replacedKind`；`:130` `kind(for:)`；`:134` `photo(for:)`；`:139` `isDefault`；`:145` `setKind`；`:158` `setPhoto`；`:181` `reset`；`:197` `resetAll`；`:206` `photoVeil`；`:229` `loadKind`；`:238` `directory`；`:247` `fileURL`；`:253` `prepare`；`:284/289` `averageColor` |
| `WallpaperBackground.swift` | `:16-17` `WallpaperReady`；`:43` `WallpaperPlateView`；`:68` `Perf.noteWallpaperSize` 调用；`:76-78` `WallpaperDraft`；`:97/:125` `colorScheme`；`:188` `Perf.mark(.wallpaper)`；`:229-242` `WallpaperIsolation`（`:238` `compositingGroup`） |
| `ProfileView.swift` | `:9` **恰 10 个 section case** ⇒ 5×2 布局成立；`:15-24` 标题；`:30-39` 图标；`:46-55` 小字说明；`:79` `colorScheme`；`:94` `@AppStorage(VisualQuality.key)`；`:116` `showingWallpaper`；`:125` `NavigationStack`；`:127` `navigationDestination`；`:132-133` `fullScreenCover { WallpaperView(asPage: true) }`；`:135` 录屏 `fullScreenCover`；`:141` `pageChrome("设置")`；`:221/:262/:972` `glassCard`；`:226` `NavigationLink`；`:273-281` 格子小字（`:277` 外观格 = `store.kind(for:).title` 壁纸名）；`:313/320/339/346/366/374/398/409/427/434/442/446/452/461/479/490/505/533` `pinnedHeader()`；`:422` `case .appearance:`（**设置二级列表页**）；`:439` `case .visual:`；`:442-443` `ForEach(VisualQuality.allCases)` + `qualityRow`；`:584` `showingWallpaper = true`；`:587` `Label("壁纸", …)`；`:657` `qualityRow(_:)`；`:883/905/971/979` 整屏页注释 |
| `ContentView.swift` | `:5` `scenePhase`；`:6` `reduceMotion`；`:7` `colorScheme`；`:75/:411` `WallpaperPlateView`；`:176` `onChange(scenePhase)`；`:219` `.blur`；`:348` 起系统 `TabView`；`:423` `tabBarScrim`；`:611/:679` `solidPanel` |
| `Sidebar.swift` | `:146-151` `enum SidebarPalette`（`:148` `0xF7F7F1`、`:150` `0x0A2A20`、`:151` `0x04160F`）；消费点 `:320/321/332/396/501`；`:507` 页眉；`:563` 面板底；`:607` 底排 |
| `TodoProgressCard.swift` | `:85` `.background { cardBackground }`；`:134-138` 自绘深绿渐变（`0x0F5F3A→0x08301F`）；`:156` `.blur` |
| `Workbench.swift` | `:193-194` 自铺壁纸 + `.hard`；`:340/490/686/770/905` `glassCard`；`:586` `BentoPanel`；`:917` `WorkbenchBusinessHero`；`:1024-1025` 自绘深绿渐变 |
| 各页底 | `TodoListView:321`、`MemoListView:58/232/266`（`:155` 自铺）、`CalendarView:70`、`CustomersView:86/266/352`、`Delivery:299/610`、`GlobalSearchView:117`、`Tools:192/291`、`ReadingViews:544/960/1309/1589` |
| `Perf.swift` | `:73` `static var forcedLightScheme: Bool? = nil`（现 `nil`） |
| 刻意固定外观 | `Intro.swift:11-24`、`:33-38`；`Clock.swift:153/570/653`；`ShareCard.swift:156-157`；`ShareStudio.swift:120/267/322/420`；`GuideView.swift:192/243/246` |

### 2.2 v2 相对 v1 草稿的 6 处更正（本轮实测所得）

| # | v1 草稿写法 | v2 更正 | 依据 |
|---|---|---|---|
| 1 | 侧栏配色 `Sidebar.swift:238-270` | **`Sidebar.swift:146-151`**，消费点 `:320/321/332/396/501` | `:238-270` 是 `SidebarGroup:180`/`SidebarEntry:189`/`SidebarLayout:258` 一带，不是配色 |
| 2 | 壁纸 `fullScreenCover` 在 `Wallpaper.swift:132` | **`ProfileView.swift:132-133`**（触发 `:584`，行 `:587`） | `Wallpaper.swift:132-133` 是 `.scrollEdgeEffectHidden` |
| 3 | `PageBandBackground` 调用点存疑 | **确认 4 处**：`Theme.swift:164`、`PageHeader.swift:53`、`ReadingViews.swift:1026`、`ReadingViews.swift:1038`；文章页页眉**叠两层** | 逐行核对 |
| 4 | B4"`:273` 小字显示当前材质/外观组合" | **删掉**。`:277` 该格小字现为壁纸名，改它会动现有 UI；当前组合**只放二级页内** | `ProfileView.swift:273-281` |
| 5 | B2 验收"实现降级链" | **改为**"验证既有降级链 + 暴露原因"：`VisualFX.swift:40`、`Glass.swift:33/:321` **原样不动** | 同上 |
| 6 | 红线缺一条 | **新增**：主题中心不得进入 `ArticleReadingPage.topBar`（`ReadingViews.swift:1026/1038` 已叠两层整屏填色） | 同上 |

### 2.3 **未做**的事（不得写成已完成）

- **未**读取 GitHub 当前 HEAD，**未** `clone`、**未**比对远端。
- **未**执行 `git status` / `git log` / `git diff`（无 shell）。
- **未** build、**未** run、**未**截图、**未**测量内存。
- **未**创建、修改、删除任何源文件；**未**新增 `docs/` 文件。
- **未**修改主题默认值；**未**开始任何批次。

### 2.4 L3 待验证清单

| # | 事项 | 现状 | 判定批次 |
|---|---|---|---|
| V1 | 根级 `.preferredColorScheme` 是否驱动 `Paper/Ink/…` 这类动态 `UIColor` | 未实测 | B0-A |
| V2 | 根级覆盖 与 `Wallpaper.swift:85` 局部覆盖的优先级 | 未实测；Apple 文档未明确 | B0-B |
| V3 | iOS 27 下 `UIBlurEffect` 遗留样式观感与可用性 | 未实测 | B0-C |
| V4 | `PageBandBackground` 的实际内存量级（4 处调用已 L1，量级未测） | 结构已知，量级未测 | B0-D（记录）/ B6 |
| V5 | `FestivalThemeStore` 的 `reconcile/refreshAuto/syncAccent` 方法体细节 | 调用点 L1，方法体未逐行核 | 实施前补核 |

---

## 3. 目标与不变量

### 3.1 功能目标

| 轴 | 取值 | 说明 |
|---|---|---|
| 视觉材质 | `frosted` / `gaussian` / `liquid` | 三档必须**真实不同**（背板机制不同），不允许只改 opacity |
| 全局外观 | `system` / `light` / `dark` | `system` 为默认，等价现状 |
| 节日主题 | 现有 4 个（圣诞 / 春节 / 端午 / 中秋） | 复用 `FestivalThemeStore`，不重复开发 |
| 壁纸 | 现有 `WallpaperStore` + `WallpaperKind` | 浅/深两槽分别保存；照片与场景能力全保留 |
| 入口 | 设置 → 外观二级页 | 唯一入口，不加一级格，不改 5×2 布局 |

### 3.2 默认值与升级行为

- `theme.material` 默认 `liquid`（= 现状 `.glassEffect(.clear)` + scrim + 高光 + 棱）。
- `theme.appearance` 默认 `system`（= 根级 `preferredColorScheme(nil)` = 无覆盖）。
- 结论：**老用户升级后视觉逐像素不变**（B1 验收项）。

### 3.3 不变量（冻结，任何批次不得触碰）

1. **数据与业务**：SwiftData `Schema`、`Models.swift` 全部实体、Repository/加载逻辑、`BackupFile` 的 JSON 字段与版本、AI 链路（`AIConfig`/`AIEntryParser`/`AIBusiness`/`AIEdit`/`AIWallet`/`Assistant*`）。
2. **壁纸**：`WallpaperStore` 全部键名与迁移（`WallpaperStore.swift:117/229/238/247/253/284`）、浅深两槽语义、照片壁纸与罩子（`:206`）、`WallpaperKind.rawValue` 与四个 pack 顺序（`WallpaperPalette.swift:74/77/80`）、`WallpaperSpec` 色板。
3. **节日**：`FestivalTheme` 全部、`ThemeAccent` 全部、`FestivalThemeStore` 全部、`BriefSync.swift:36/37/40/54` 四条调用与顺序。
4. **App 结构**：系统 `TabView`（`ContentView.swift:348` 起）与 `mountedTabs` 懒建、侧栏手势与平铺 `zIndex`、`.safeAreaInset(.bottom,62)`、＋圆钮、`PageHeader`/`PageChrome` 骨架、`Motion` 全套、`VisualQuality` 三档语义（`VisualFX.swift:13-44`）。
5. **布局与交互**：现有页面布局、导航、动画时长与曲线一律不改；主题中心不得引入新滚动容器、新分页、新层级。

---

## 4. 现状架构（L1）

### 4.1 架构图

```
ShopkeeperApp（App.swift）
  ├ @AppStorage(VisualQuality.key)        App.swift:8
  ├ .tint(.primary)                       App.swift:32
  └ .environment(\.visualQuality, …)      App.swift:34
        ↓
LaunchGate → ContentView
  ├ 底：WallpaperPlateView                ContentView.swift:75 / :411
  ├ 主体：系统 TabView                    ContentView.swift:348 起
  └ 底栏渐隐 tabBarScrim                  ContentView.swift:423
        ↓
各页面（今天/待办/日历/经营/备忘/客户/配送/工作台/小工具/搜索/设置）
        ↓ 卡面统一落到
  ┌─────────────────────────────────────────────────────────────┐
  │ GlassBackdrop              Glass.swift:18   ← 卡面收敛点    │
  │   shape :19 / strength :20 / solid :33                      │
  │   scrim :42-45 / glassEffect :57 / 棱 :86 / hairline :108   │
  │ GlassControlBackground     Glass.swift:310  ← 控件收敛点    │
  │   solid :321 / glassEffect :339                             │
  └─────────────────────────────────────────────────────────────┘
        ↑ 读数：colorScheme / accessibilityReduceTransparency /
                visualQuality.usesGlass(VisualFX.swift:40) / PerfExperiment
```

### 4.2 五套并行状态

| # | 状态 | 定义处 | 消费方 |
|---|---|---|---|
| ① | `Paper / Ink / Warning / Neutral / StatusTone` | `Theme.swift` 动态色 | 全站 |
| ② | `ThemeAccent` → `Brand.color` | `FestivalTheme.swift:139-141` | 强调色/选中态/＋钮 |
| ③ | `WallpaperStore`（浅/深两槽） | `WallpaperStore.swift:13-14`、`:22-30` | `WallpaperSurface`、`WallpaperView` |
| ④ | `FestivalThemeStore`（follow/applied） | `FestivalTheme.swift:226-228` | 启动对账、壁纸、强调色 |
| ⑤ | 材质 | **无显式状态**，仅 `Glass.swift:33` 与 `:321` 两处**重复**的隐式布尔 | 卡面与控件 |

### 4.3 结论

- 材质切换的唯一障碍是 `Glass.swift` 里**两处重复判据**；收敛成一处材质枚举即可。
- 外观切换的唯一障碍是"根级无任何覆盖"；加一行 `preferredColorScheme` 即可，但需 V1/V2 实测。
- **降级链已有两条在源码中就位**，主题中心无需重建：`reduceTransparency`（`Glass.swift:25/:315`）与 `VisualQuality == economy`（`VisualFX.swift:40` → `Glass.swift:33/:321`）。
- 节日与壁纸**无需任何改动**。

---

## 5. 已确认决策（不可改写）

### D1 · 入口位置

- **决定**：设置 → **外观二级页**。落点 `ProfileView.swift:21`（`case .appearance: "外观"`）+ `ProfileView.swift:422`（`case .appearance:` 的设置二级列表页，页内含 `Text("外观").pinnedHeader()` `:427`、壁纸行 `:584/:587`）。不加一级格，不改 5×2 布局（`ProfileView.swift:9` 恰 10 个 case，L1 确认），复用已有壁纸入口（`ProfileView.swift:132-133`）。
- **实现含义**：该二级页内新增一个 Section（标题同现有 `pinnedHeader()` 风格），含"视觉材质"三选、"全局外观"三选、"当前生效"说明；壁纸一行仍跳现有 `WallpaperView(asPage: true)`（只读入口，零逻辑复制）。
- **禁止**：在 `ProfileView` 一级格子加"主题"格；新建平行设置页；侧栏加主题入口。
- **备选落点（不改决策，仅记录）**：`ProfileView.swift:439`（`case .visual:`，页内已有 `VisualQuality` 行 `:442-443`、`qualityRow` `:657`）语义更近；两者都在 `ProfileView.swift` 内，交付成本等价。

### D2 · 降级优先级

- **决定**：`Reduce Transparency` → **实色**；`VisualQuality == economy` → **实色**；其他 → **用户所选材质**。
- **实现含义**：两条判据**已在源码**（`Glass.swift:25/:33`、`:315/:321`、`VisualFX.swift:40`），**原样保留，不得重写**。本轮新增的只是 `ThemeCenterStore.effective(reduceTransparency:quality:)` 把**原因**读出来，供设置页显示。
- **禁止**：偷偷降级而不告知；用降级态冒充用户选择；为"支持材质"而改动 `usesGlass` 或 `solid` 判据。

### D3 · 例外（有意保留，不跟材质）

- **决定**：`solidPanel`（`Glass.swift:161/181`）与 `SidebarView`（配色 `Sidebar.swift:146-151`，消费 `:320/321/332/396/501`）**继续实色**，并在主题中心写明"为可读性有意保留"。
- **理由**：弹层透字会叠字；侧栏玻璃降可读性并改观感。
- **禁止**：把这两处悄悄玻璃化；把它们列入"待补齐"。

---

## 6. 数据模型与持久化（新增 `ThemeCenter.swift`）

### 6.1 设计

```swift
// ThemeCenter.swift  —— 新增，仅本文件定义主题状态；不触碰任何既有键
enum VisualMaterial: String, CaseIterable, Identifiable {
    case frosted, gaussian, liquid
    var id: String { rawValue }
    var title: String { … }        // 毛玻璃 / 高斯模糊 / 液态玻璃
    var caption: String { … }      // 一句话差异说明（背板机制不同，不是透明度）
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { … }        // 跟随系统 / 固定浅色 / 固定深色
    var scheme: ColorScheme? {     // system → nil，等价现状
        switch self { case .system: nil; case .light: .light; case .dark: .dark }
    }
}

enum MaterialFallbackReason { case reduceTransparency, economy }

@Observable
final class ThemeCenterStore {           // 与 WallpaperStore 同构：单例 + UserDefaults
    static let shared = ThemeCenterStore()
    private(set) var material: VisualMaterial
    private(set) var appearance: AppearanceMode
    // 键：theme.material / theme.appearance（新命名空间）
    func setMaterial(_ m: VisualMaterial)
    func setAppearance(_ a: AppearanceMode)
    // 唯一"读原因"入口；不复制降级判据，只转述
    func effective(reduceTransparency: Bool,
                   quality: VisualQuality) -> (VisualMaterial, MaterialFallbackReason?)
}
```

### 6.2 约束

- 键名只用新命名空间 `theme.*`；**不得**复用或改名 `WallpaperStore`、`FestivalThemeStore`、`ThemeAccent` 的键。
- 未知值/读取失败 → 回落 `.liquid` / `.system`（无迁移、无版本号）。
- 注入：`App.swift:34` 旁追加 `.environment(ThemeCenterStore.shared)`；消费方 `@Environment(ThemeCenterStore.self)`。
- **不得**用 `@AppStorage` 分散读（会出现在多个 body 里，粒度失控）；单例 + Observation 才能保证"只有读它的视图重绘"。
- `effective(...)` **只做转述**，判据来源必须是 `quality.usesGlass`（`VisualFX.swift:40`）与 `reduceTransparency`，不允许在 `ThemeCenter.swift` 里再写一份等价条件。

---

## 7. 三材质技术方案

### 7.1 统一背板（新增 `ThemeMaterialView.swift`）

```swift
struct MaterialBackdrop<S: InsettableShape>: View {
    let shape: S
    let material: VisualMaterial        // 已由 effective(...) 解析的生效材质
    let strength: GlassStrength
    var body: some View {
        switch material {
        case .liquid:   existingLiquid(shape, strength)   // 现状路径，原样保留
        case .frosted:  shape.fill(.ultraThinMaterial)    // + 现有 hairline
        case .gaussian: GaussianBlurPlate(shape: shape)   // UIViewRepresentable
        }
    }
}
```

`GlassBackdrop`（`Glass.swift:18`）与 `GlassControlBackground`（`Glass.swift:310`）保留现有对外签名与 `solid` 判据（`:33`/`:321`），只在**非 solid 分支**里按材质选背板；`strength`（`:8`/`:96`/`:116-117`）、`Radius`、hairline（`:108`）、棱（`:86`）词表不变。
`material` 参数须有默认值 `.liquid`，使 `Glass.swift:139-140`、`Theme.swift:585`、`Bento.swift:163`、`VisualFX.swift:196/327` 等既有构造点**零改动**。

### 7.2 三档真实差异（技术对比）

| | Frosted 毛玻璃 | Gaussian 高斯模糊 | Liquid 液态玻璃（现状） |
|---|---|---|---|
| 背板 | SwiftUI `Material`（`.ultraThinMaterial`） | `UIVisualEffectView(effect: UIBlurEffect(style:))` | `.glassEffect(.clear/.regular, in:)`（`Glass.swift:57/:339`） |
| 采到身后内容 | 是 | 是 | 是 |
| 磨砂颗粒/活力色 | **有** | **无** | 有（系统镜面） |
| 边缘 | hairline 描边 | 无棱 / 极淡内描边 | 渐变高光棱（`Glass.swift:86`）+ 内影 |
| 折射 | 无 | 无 | 有 |
| 相对成本 | 中 | 低（通常最省） | 高（折射+内影+高光+棱） |
| 半径可调 | 系统固定 | 系统固定，**无公开 API** | 系统固定 |

### 7.3 Gaussian 实现要点（关键约束）

```swift
struct GaussianBlurPlate<S: InsettableShape>: UIViewRepresentable {
    let shape: S
    func makeUIView(context: Context) -> UIVisualEffectView {
        let v = UIVisualEffectView(effect: UIBlurEffect(style: .regular))
        v.isUserInteractionEnabled = false        // 不吞手势
        v.backgroundColor = .clear                // 不叠不透明底
        return v
    }
    func updateUIView(_ v: UIVisualEffectView, context: Context) { /* 无状态 */ }
}
```

- 用 `.clipShape(shape)` / `mask` 得圆角；`cardRow` 的首末行是 `UnevenRoundedRectangle`（`Theme.swift:564` 起的 `CardRowModifier`），需确认裁切形状一致。
- **禁止**用 SwiftUI `.blur()` 冒充高斯：它只模糊自身绘制内容，采不到身后壁纸（现有 10 处 `blur()` 全是装饰层：`ContentView:219`、`Privacy:131`、`IslandToast:183`、`VoiceGlow:50/55/73/114`、`LiquidGlassRecorder:259/425/435/585`、`TodoProgressCard:156`）。
- **禁止**私有 `CAFilter`、私有字串调半径。
- **禁止**整屏截图 + blur。
- List 行复用场景需在 B6 复测滚动；若劣化明显，只允许"收紧裁切/降采样"这类不改变观感的优化，不得换成假高斯。

### 7.4 必须独立处理的位置

| 位置 | 处理 |
|---|---|
| `solidPanel`（`Glass.swift:161/181`） | **不跟材质**（D3），保持实色 |
| `SidebarView`（`Sidebar.swift:146-151` + 消费点） | **不跟材质**（D3），保持实色 |
| `tabBarScrim`（`ContentView.swift:423`） | 不是卡，不处理 |
| `Intro` / `GuideView` / `Clock` / `ShareCard` / `ShareStudio` | 刻意固定外观，**不接**材质与外观 |
| 系统 `TabView` | 系统自带材质，**不替换** |
| `ArticleReadingPage.topBar`（`ReadingViews.swift:1026/1038`） | **禁入**：已叠两层整屏填色，见 §13-11 |

### 7.5 兼容性

- 工程最低 iOS 27 ⇒ `.glassEffect`、`Glass`、`.scrollEdgeEffectStyle/.scrollEdgeEffectHidden`（`TodayView:300-301`、`BusinessView:233-234`、`PageChrome:52-53`、`ReadingViews:962/1433`、`Tools:193/292`、`BackupFile:737-738`、`Wallpaper:132-133`）**全部无需 `#available`**。
- `UIBlurEffect` 遗留样式从 iOS 8/10 起可用；**iOS 27 观感待 B0-C 实测（V3）**。
- 若 V3 判定不可用/无法与 Material 分辨，处置见 B0 退出条件（**需用户批准**才可改档数）。

---

## 8. 外观三态方案

### 8.1 注入点

```swift
// App.swift，:34 附近
.environment(ThemeCenterStore.shared)
.preferredColorScheme(ThemeCenterStore.shared.appearance.scheme)   // system → nil
```

- `nil` 等价于"从未设置"，因此默认 `.system` 时行为与现状一致；`App.swift:32` 的 `.tint(.primary)` 保持不变。

### 8.2 动态色跟随（V1）

- `Paper/Ink/Warning/Neutral/StatusTone` 均为 `UIColor { trait in … }`（L2 口径，定义处 L1）。
- **B0-A 判定法**：强制深色后取 `Paper.background` 屏幕像素，应与深色基准一致（项目笔记口径：深 `0x061A13`、浅 `0xF7F7F1`，L2）。
- **失败备选**：新增 `AppearanceBridge.swift`（条件新增），用 `UIWindow.overrideUserInterfaceStyle`（经 `UIViewRepresentable` 抓 window）。不改布局、不改层级，仅设一次样式。**是否必要由 B0 决定，方案不预设结论。**

### 8.3 与壁纸页局部覆盖的优先级（V2）

- 现状：`Wallpaper.swift:85` 有 `.preferredColorScheme(editing)`，用于"试铺时按浅/深预览"，**必须保留**。
- 风险：根级覆盖与它并存时的叠加顺序，Apple 文档未明确。
- **B0-B 判定**：固定深色下进壁纸页，切浅色试铺，看背景与壁纸是否变浅。
- **失败处置**：让壁纸页局部覆盖继续最高优先（它本身在 `ProfileView.swift:132-133` 的 `fullScreenCover` 内），并在主题中心写明"壁纸试铺按预览明暗显示，不受全局外观影响"。**不允许**为此删试铺功能。

### 8.4 壁纸 / 节日 / Paper 的同步

| 对象 | 是否跟随强制外观 | 依据 |
|---|---|---|
| `Paper/Ink/…` | 应跟随（V1） | 动态色（L2） |
| 壁纸槽 | 跟随，且语义正确：`WallpaperStore.kind(for: scheme)`（`:130`）按 scheme 取槽 | L1 |
| `WallpaperPlateView(light:)` | 跟随（`ContentView:75/:411`） | L1 调用点 |
| `Glass` scrim | 跟随（`Glass.swift:42-45` 按 `dark` 分支） | L1 |
| 侧栏配色 | 跟随（`Sidebar.swift:146-151` + 消费点按 scheme） | L1 |
| 节日强调色 | 跟随（`ThemeAccent` 动态色 → `Brand.color`） | L2 |
| 节日壁纸 | 不冲突：apply 同时写浅/深两槽（`FestivalTheme.swift:179` 链 → `WallpaperStore.setKind:145`） | L1 |
| `Intro/GuideView/Clock/Share*` | **不跟随**（刻意） | L1 |

### 8.5 必须排除在全局外观之外

`Intro.swift:11-24`（墨绿定版）、`GuideView.swift:192/243/246`（自有明暗）、`Clock.swift:153/570/653`（强制深色）、`ShareCard.swift:156-157`、`ShareStudio.swift:120/267/322/420`（导出图固定明暗）。

---

## 9. 节日与壁纸复用方案

### 9.1 现有资产清单（L1）

- 节日 4 个：`christmas`（圣诞）、`springFestival`（春节）、`dragonBoat`（端午）、`midAutumn`（中秋）——`FestivalTheme.swift:13/19-22`；强调色 `:59-62`（浅）/`:68-71`（深）；壁纸映射 `:48-51`；图标 `:38-41`。
- 壁纸：`haloPack` 4（`WallpaperPalette.swift:74`）、`festivalPack` 4（`:77`）、`scenePack` 1（`:80`，冬景）、内置网格 + `.photo`；渲染分派 `WallpaperRenderer.swift:243-250`。

### 9.2 实际调用链（调用点 L1，方法体细节 V5）

```
启动 / 回前台
  BriefSync.swift:19 scenePhase
  BriefSync.swift:48 .onChange(of: scenePhase)
    ├ 首次 :36 FestivalThemeStore.shared.reconcile()
    │       :37 …refreshAuto()
    │       :40 …syncAccent()
    └ 回前台 :54 …refreshAuto()
        → FestivalTheme.active(on:)   FestivalTheme.swift:253 / :114
            → happens(on:)            FestivalTheme.swift:78
            → windowDay(around:)      FestivalTheme.swift:103
        → apply：WallpaperStore.setKind(…:145) + ThemeAccent.set(:179)

手动选壁纸（WallpaperView）
  Wallpaper.swift:484 festivalPack 循环 / :566 scenePack 循环
  → 选后 :605/:620/:673 themes.syncAccent()
  → 自动跟随开关 :499-500 themes.setFollow(…)
  → 当前节日展示 :532 FestivalTheme.active()

强调色变化
  ThemeAccent（FestivalTheme.swift:139-141）→ Brand.color → @Observable 自动重绘
```

**主题中心不介入以上任何一条链路。**

### 9.3 必须原样保留（红线，逐条）

1. `FestivalTheme` 的 case、中文名、`accentLight/accentDark`、`happens/windowDay/active/upcoming`、`kind` 映射。
2. `ThemeAccent` 的 `set/setCustom/clearCustom`、版本迁移、`Brand.color` 读数方式。
3. `FestivalThemeStore` 的 `followKey/appliedKey`、`setFollow`（`:244`）、apply、`syncAccent`、`reconcile`、`refreshAuto`。
4. `WallpaperStore` 全部键与迁移、`paletteVersion`、浅深两槽、照片壁纸、`photoVeil`、`prepare/averageColor`。
5. `WallpaperKind.rawValue`、四个 pack 的顺序与内容、`WallpaperSpec` 全部色板与 `decor`。
6. `BriefSync.swift:36/37/40/54` 四条调用与顺序。
7. `WallpaperView` 的节日/场景段落、试铺（`Wallpaper.swift:85`）、`commit/cancel`。

### 9.4 主题中心如何接节日与壁纸

- 只放**只读入口**：一行"壁纸与节日" → 打开现有 `WallpaperView(asPage: true)`（复用 `ProfileView.swift:132-133` 的机制，`Wallpaper.swift` 不必改）。
- 主题中心页显示"当前节日/当前壁纸"**文字状态**（读只读属性），**不提供**选择 UI。
- **禁止**新建第二套壁纸选择器、第二套节日开关、第二个"自动节日"Toggle。

---

## 10. 全页面材质覆盖矩阵

| 页面 | 铺底 | 卡面/行 | 页眉 | 绕过点 | 是否需改 |
|---|---|---|---|---|---|
| 今天 | `TodayView:296` 自铺 + `:300` `.soft` | `TodayWeekCard:270`、`BentoPanel:380/392`、`TodayHeroCard:410`、`BentoRow:457`、`:458-480`、`BentoPanel:591`、`BentoStatCard:670`、`solidPanel:872` | `TodayHeader:12`（`band: .none`） | 无（页眉浮于壁纸） | 否 |
| 待办 | `TodoListView:321` `paperBackground()` | `cardRow` ×13（`:217-521`） | `:329` | 无 | 否 |
| 日历 | `CalendarView:70` | `cardRow` `:57/123/144/148/162` | `:74` | 周条自绘（非卡） | 否 |
| 经营 | `BusinessView:230` + `:233` `.hard` | `BentoPanel`（`BusinessMonthCard:19`）、`BentoStatCard`/`BentoPanel`（`BusinessProfitCard:17/40`）等 | `:236` | 无 | 否 |
| 备忘录 | `MemoListView:58/232/266`，`:155` 自铺 | `cardRow:37` | `pageChrome:64` | 自铺而非 `paperBackground()` | 否（可留） |
| 客户 | `CustomersView:86/266/352` | `cardRow` `:43-260`、`cardRow(strong:) :212` | `:91` | 无 | 否 |
| 配送 | `Delivery:299/610` | `cardRow` `:251/264/287` | — | 无 | 否 |
| 工作台 | `Workbench:193-194` | `glassCard :340/490/686/770/905`、`BentoPanel:586` | — | **`WorkbenchBusinessHero:917/1024` 自绘渐变** | B5 |
| 小工具 | `Tools:192/291` | `glassCard`（`Tools:158/276`、`ToolCalculator:92/112`、`ToolWeather:641/722/745` 等） | `Tools:295` | 无 | 否 |
| 公共卡 | — | `Bento.swift:163/214`、`VisualFX:193/319`、`Theme:638` | — | 无 | 否 |
| 侧边栏 | 实色 `Sidebar:146-151` | 实色胶囊（消费 `:320/321/332/396/501`） | `:507` | **整套自绘** | 否（D3） |
| 弹窗/弹层 | `presentationBackground(.clear)`（`ContentView:679`） | `solidPanel`（`:611/:679`）、`glassCard`（`Wallpaper:244/266/308/383/523`…） | — | `solidPanel` 故意实色 | 否（D3） |
| 搜索 | `GlobalSearchView:117` | `cardRow` 全篇 + `glassCard:181` | `pageChrome` | 无 | 否 |
| 底部 Tab | 系统 `TabView`（`ContentView:348`） | `tabBarScrim:423` | — | 系统材质 | **不改** |
| 阅读页顶栏 | — | — | `ReadingViews:1026/1038` **叠两层 `PageBandBackground`** | 整屏填色 ×2 | **禁入（§13-11）** |
| TodoProgress 卡 | — | 自绘渐变（`TodoProgressCard:85/134-138`） | — | **真绕过** | B5 |

**结论**：材质上线后 8 个页面 + 全部公共卡自动跟随；仅 2 处自绘渐变在 B5 处理；侧栏与弹层按 D3 保留；阅读页顶栏禁入。

---

## 11. 文件清单

### 11.1 新增

| 文件 | 内容 | 批次 |
|---|---|---|
| `ThemeCenter.swift` | `VisualMaterial`、`AppearanceMode`、`ThemeCenterStore`（`theme.material`/`theme.appearance`）、`effective(reduceTransparency:quality:)` | B1 |
| `ThemeMaterialView.swift` | `MaterialBackdrop`、`FrostedPlate`、`GaussianBlurPlate` | B2 |
| `ThemeCenterSection.swift` | 主题中心 UI（卡级样张、三材质、三外观、生效状态与原因、壁纸只读入口） | B4 |
| `AppearanceBridge.swift` | **仅当 B0-A 证明 V1 失败时**新增 | B3（条件） |

### 11.2 修改

| 文件 | 改动点 | 批次 |
|---|---|---|
| `Glass.swift` | `GlassBackdrop`（`:18`）与 `GlassControlBackground`（`:310`）非 solid 分支按材质选背板；`solid` 判据（`:33`/`:321`）、`scrim`（`:42-45`）、hairline（`:108`）、棱（`:86`）**语义与数值一律不变** | B2 |
| `App.swift` | `:34` 旁追加环境注入；根级 `.preferredColorScheme(...)` | B1 / B3 |
| `ProfileView.swift` | `:422` 的 `.appearance` 二级页内新增一行入口 + 一个新 Section（含当前生效状态）；**`:277` 格子小字保持壁纸名不动** | B4 |
| `TodoProgressCard.swift` | `:134-138` 自绘渐变 → 公共卡底 | B5 |
| `Workbench.swift` | `:917/1024-1025` 自绘渐变 → 公共卡底 | B5 |

### 11.3 冻结（不改）

`Models.swift`、`Business*.swift`（业务逻辑）、`BackupFile.swift`、`WallpaperStore.swift`、`WallpaperBackground.swift`、`WallpaperPalette.swift`、`WallpaperRenderer.swift`、`Wallpaper.swift`（除 B0 临时实验）、`FestivalTheme.swift`、`BriefSync.swift`、`AIConfig/AIEntryParser/AIBusiness/AIEdit/AIWallet/Assistant*`、`Motion.swift`、`TabBarHider.swift`、`Sidebar.swift`（D3）、`Perf.swift`（除 B0 临时接线，交付前 `forcedLightScheme` 必须回 `nil`，见 `Perf.swift:73`）。

### 11.4 明确排除（刻意不跟）

`Intro.swift`、`GuideView.swift`、`Clock.swift`、`ShareCard.swift`、`ShareStudio.swift`、系统 `TabView`、`ArticleReadingPage.topBar`。

---

## 12. 批次 B0–B6

> 依赖：`B0 → B1 → B2 → B3 → B4 → B5 → B6`。每批**必须**通过退出条件才可进下一批；未通过即停在本批。

### B0 · 验证 spike（可整体丢弃，不产出产品代码）

**目标**：把 V1/V2/V3 三个未知量变成已知量。**不通过不得进入 B1。**

**改动范围（全部临时、一次性回退）**
- 临时接线 `Perf.swift:73` 的 `forcedLightScheme`。
- 临时新增"高斯 vs Material"并排样张（B0 结束删除）。
- 不改 `Glass.swift` 正式路径。

| 项 | 做法 | 通过判定 | 失败处置 |
|---|---|---|---|
| B0-A（V1）动态色 | 强制深/浅色，截图取 `Paper.background` 屏幕像素 | 与深 `0x061A13` / 浅 `0xF7F7F1`（L2 基准）一致 | B3 引入 `AppearanceBridge.swift` |
| B0-B（V2）与壁纸试铺 | 固定深色下进壁纸页，切浅色试铺 | 背景与壁纸都变浅，试铺可用 | 保留壁纸页局部覆盖为最高优先，并写明 |
| B0-C（V3）高斯观感 | 同位置并排 `UIBlurEffect` 与 `.ultraThinMaterial` 卡 | 肉眼可分（颗粒/活力色差异），不劣于现状卡 | 需**用户批准**后才可改档；不得私自降档 |
| B0-D（V4，可选）整屏量级 | `-perf` 记录一次多分区页（待办/搜索）+ 一次阅读页顶栏 | 仅记录，不作门槛 | — |

**验收标准**：三项判定有书面结论（通过/失败 + 证据）；`Perf.forcedLightScheme` 已恢复 `nil`。
**回滚点**：删临时样张 + 恢复 `Perf.swift` 原值，仓库不留 B0 残留。
**退出条件**：B0-A/B/C 均有结论；若 B0-C 失败，必须拿到用户对档位调整的批准。

---

### B1 · 引擎骨架（零视觉变化）

**改动范围**
- 新增 `ThemeCenter.swift`。
- `App.swift:34` 旁 `.environment(ThemeCenterStore.shared)`（**不加** `preferredColorScheme`，外观留到 B3）。
- 不改 `Glass.swift`；不在 `ProfileView` 加 UI。

**验收标准**
1. build 通过、冷启动通过。
2. 默认值 `.liquid` / `.system`；键名确为 `theme.material` / `theme.appearance`。
3. 手改键后重启仍保持。
4. **A/B 截图逐像素无差异**（同机同壁纸同明暗：今天页、待办页、设置页）。
5. 未新增任何 `preferredColorScheme` 调用。

**回滚点**：删 `ThemeCenter.swift` + 还原 `App.swift` 一行。
**退出条件**：1-5 全过。

---

### B2 · 三材质落到两个收敛点

**改动范围**
- 新增 `ThemeMaterialView.swift`。
- `Glass.swift`：`GlassBackdrop`（`:18`）、`GlassControlBackground`（`:310`）非 solid 分支接材质（新参数默认 `.liquid`）；`scrim`/hairline/棱**原样**。
- 先用临时调试开关切材质（不引入设置 UI）。

**不做**：不动 `solidPanel`（D3）、不动 `Sidebar`（D3）、不动 `Intro/Guide/Clock/Share*`、不动 `Glass.swift:33/:321` 判据。

**验收标准**
1. 8 个页面 + 搜索页 × 三材质截图齐全；三档**肉眼可分辨**（不是透明度差）。
2. 布局零变化：行高、圆角、`cardRow` 首末行圆角、间距、滚动位置、点击热区与现状一致。
3. **降级为既有行为，本批只验证 + 暴露原因**：开"降低透明度"→ 三档都实色；`economy` → 实色；均不开 → 用户材质。**不得**改动 `VisualFX.swift:40` 或 `Glass.swift:33/:321`。
4. 高斯档**不吞手势**（卡内按钮、滑动删除、`SlideToConfirm` 可用）。
5. `solidPanel` / 侧栏在三种材质下**保持不变**（对照截图）。
6. 无 `#available` 分支、无私有 API、无 `.blur()` 冒充。

**回滚点**：`material == .liquid` 时完全走原路径（单点回退）；或删 `ThemeMaterialView.swift` + 还原 `Glass.swift`。
**退出条件**：1-6 全过；B0-C 结论在本批产品化验证。

---

### B3 · 外观三态

**改动范围**
- `App.swift` 根级 `.preferredColorScheme(ThemeCenterStore.shared.appearance.scheme)`。
- 条件：`AppearanceBridge.swift`（仅当 B0-A 失败）。

**验收标准**
1. 三态各自冷启动后仍保持（重启 3 次）。
2. 跟随正确：`Paper/Ink/Warning/StatusTone`、侧栏配色、`Glass` scrim、`WallpaperPlateView`、壁纸槽（浅/深自动切换）、节日强调色。
3. 壁纸试铺仍可左右切（B0-B 结论固化）。
4. **不变**：`Intro`、`GuideView`、`Clock`、`ShareCard`、`ShareStudio` 逐像素一致；系统 `TabView` 未替换。
5. 切外观无布局跳动、无卡顿尖峰；只允许淡变，不允许缩放/位移。

**回滚点**：删 `preferredColorScheme` 一行 → 回到"完全跟随系统"；若加了 `AppearanceBridge` 一并删除。
**退出条件**：1-5 全过。

---

### B4 · 设置中心入口（唯一入口）

**改动范围**
- 新增 `ThemeCenterSection.swift`。
- `ProfileView.swift`：`:422` 的 `.appearance` 二级页内新增 Section（材质三选 / 外观三选 / 当前生效 / 壁纸只读入口）。

**UI 约定**
- 一级页**仍是 5×2**（`ProfileView.swift:9` 恰 10 个 case），一格不加（D1）。
- **`:277` 外观格小字保持壁纸名不动**（它现在显示 `store.kind(for:).title`）；当前材质/外观组合只在**二级页内**显示。
- **预览必须是卡级样张**：一张固定尺寸小卡演示当前材质，**禁止**铺整屏壁纸或整屏模糊。
- 文案照现有中文风格，不用营销词。

**验收标准**
1. 一级页布局与现状一致（截图对照）。
2. 二级页可预览、可应用、可持久（杀进程重启验证）。
3. 壁纸行仍存在、行为不变（打开同一 `WallpaperView(asPage: true)`）。
4. 降级可见：开"降低透明度"后明确写出"当前按实色显示：系统已开启降低透明度"；`economy` 同理。
5. VoiceOver：每个选项有 label + value + `.isSelected`；分组有标题；顺序合理。
6. 最大动态字号下不裁切、不重叠；375pt 窄屏不换行溢出。
7. 主题中心打开/关闭**不重建**页面树（滚动位置保留）。

**回滚点**：删 `ThemeCenterSection.swift` + 还原 `ProfileView.swift` 该段。
**退出条件**：1-7 全过。

---

### B5 · 例外补齐（仅两处自绘渐变）

**改动范围**
- `TodoProgressCard.swift:134-138` 自绘 `LinearGradient`（`0x0F5F3A→0x08301F`）→ 公共卡底（可保留渐变色作叠色层以维持观感）。
- `Workbench.swift:917/1024-1025` 同款处理。
- `ThemeCenterSection` 增加说明："弹层与侧边栏使用实色，为可读性有意保留。"

**验收标准**
1. 两处在三材质下表现与公共卡一致；同屏内与相邻卡无观感断裂。
2. 布局与交互零变化；深浅色都正常。
3. 说明文字存在且不被截断。
4. **不**把 `solidPanel` / `Sidebar` 改成跟材质。

**回滚点**：逐文件 `git checkout`，两处互不依赖。
**退出条件**：1-4 全过。

---

### B6 · 性能与无障碍验收

**测量口径（沿用既有约定）**
- `-perf`（`Perf.swift`），`phys_footprint`，单定时器，T0–T8 / 1Hz，窗口 50ms。
- 读 `[perf][CTX]` 与 `[perf][SIZE]`（调用点 `WallpaperBackground.swift:68`）。
- 整屏口径：375×812pt @3x = 1125×2436px ⇒ **1 层 RGBA8 = 10.45MB**。
- 参考背景（L2，项目笔记 3D-2）：浅色 dawn 峰值 104.05MB、比深色高约 40MB ≈ 3.94 层整屏，来源是"有 blend 的 dawn 路径"，与 group 本身无关。

**验收矩阵（8 组代表组合 + 1 组大字）**

| # | 明暗 | 材质 | 壁纸 |
|---|---|---|---|
| 1 | 浅 | liquid | dawn |
| 2 | 深 | liquid | glowInk |
| 3 | 浅 | gaussian | dawn |
| 4 | 深 | gaussian | glowInk |
| 5 | 浅 | frosted | 照片壁纸 |
| 6 | 深 | frosted | 春节 |
| 7 | 强制降透 | liquid | glowInk（应实色） |
| 8 | `economy` | liquid | dawn（应实色） |
| 9 | 最大字号 | liquid | 深色 glowInk |

**验收标准**
1. 三材质的内存与冷启动相对现状**差值可解释**：不得出现新增一整屏量级（≥10MB）的稳定增量；瞬时尖峰需说明来源。
2. 待办页与客户页（`cardRow` 最多）长列表滚动，三材质均无明显掉帧；与现状 liquid 对比不劣化。
3. 无新增整屏壁纸层、无新增卡级 `compositingGroup`；`ReadingViews.swift:1026/1038` 的双层填色**未增加**（比对 `-perf` 的 `[perf][SIZE]` 最大面积）。
4. Reduce Transparency / Reduce Motion / `economy` 三开关：正确降级且不破相。
5. 冷启动首帧：读默认材质不得让首帧变慢。
6. 主题切换无 `.id` 重建、无滚动位置丢失、无 Tab 内容重建。

**回滚点**：本批默认只出报告；若须调整，只调"默认材质/外观"与原因暴露，不调三档视觉定义。
**退出条件**：1-6 全过，§18 更新。

---

## 13. 性能红线（任何批次不得违反）

1. **禁止新增整屏层**：主题中心或任何材质实现里不得铺整屏壁纸、整屏模糊、整屏截图模糊。
2. **禁止整屏截图 + blur** 冒充高斯；禁止对整棵页面树 `snapshotView`。
3. **禁止重复 `compositingGroup`**：条件版在 `WallpaperBackground.swift:229-242`（`:238`），弹层在 `Glass.swift:170`；卡级不得新增。
4. **禁止 `.id(material)` / `.id(appearance)`** 或为切材质再包一层容器（会重建子树、丢滚动位置）。
5. **禁止替换系统 `TabView`**，禁止为材质改底栏结构。
6. **禁止把降级态当成用户所选材质**；降级必须可见。
7. **禁止用私有 API**（`CAFilter` 等）。
8. **预览只做卡级样张**（B4 硬要求）。
9. 材质切换动画只允许淡变，且必须服从 Reduce Motion（`Motion.swift`）。
10. **禁止改写既有降级判据**：`VisualFX.swift:40`、`Glass.swift:33`、`Glass.swift:321` 一字不改。
11. **禁止主题中心进入 `ArticleReadingPage.topBar`**（`ReadingViews.swift:1026/1038`）——该顶栏已叠**两层** `PageBandBackground`（顶栏 + 2pt 进度条），是当前已知最重的单点；任何新层都会叠加。
12. 已知既有问题（**本方案不修，但不得加剧**）：`PageBandBackground`（`Theme.swift:206`，内部 `:211` 整屏 `WallpaperFill`）共 4 处调用（`Theme.swift:164`、`PageHeader.swift:53`、`ReadingViews.swift:1026/1038`），且 `PageHeader.band` **默认值就是 `.wallpaper`**（`PageHeader.swift:13`）⇒ 未显式传 `band: .none` 的页眉都会整屏重绘。

---

## 14. 无障碍要求

| 项 | 要求 |
|---|---|
| Reduce Transparency | 三档材质 → 实色；`WallpaperSurface` 既有降透分支保持；主题中心显示原因 |
| Reduce Motion | 材质/外观切换只做淡变；`Motion.swift` 既有降级函数不动 |
| Dynamic Type | 主题中心所有行在最大字号下不裁切；选项纵向可自适应 |
| VoiceOver | 三材质、三外观各有 label + value + `.isSelected`；"当前生效"行可读；壁纸入口有 hint |
| 对比度 | 三材质下正文与卡片背景对比度不低于现状；高斯档尤其需查（无活力色可能致文字发灰） |
| 深色 | 三材质 × 深色全部验证；hairline 与棱在 gaussian 下不能消失到看不清 |

---

## 15. 回归测试清单

**页面级**：今天、待办、日历、经营、备忘录、客户、配送、工作台、小工具、搜索、设置、侧边栏、壁纸页、备份页、AI 页、阅读页（含文章顶栏）、介绍页。

**每页检查项**：① 布局/间距/行高 ② 首末行圆角 ③ 滚动与吸顶 ④ 点击/滑动手势 ⑤ 弹层与确认卡 ⑥ 深色/浅色 ⑦ 三材质 ⑧ 降低透明度 ⑨ `economy` ⑩ 最大字号 ⑪ VoiceOver 朗读顺序。

**功能级（必须无回归）**：记一笔/编辑/删除/撤销、待办完成与逾期、日历切换、经营汇总与对账（`BusinessView:125-132/444-448`）、配送状态、客户往来、搜索、备份导出与恢复、AI 解析确认卡、语音输入、节日自动识别与手动切换、壁纸浅深两槽与试铺、照片壁纸、强调色同步。

---

## 16. 风险登记

| # | 风险 | 级别 | 依据 | 处置 |
|---|---|---|---|---|
| R1 | 升级后视觉漂移 | 高 | 现玻璃 = scrim(`Glass.swift:42-45`)+`.clear`(:57)+高光+棱(:86) | 默认 `.liquid/.system`；旧路径逐行保留；B1 逐像素 A/B |
| R2 | 根级覆盖与 `Wallpaper.swift:85` 局部覆盖冲突 | 中 | 两处 `preferredColorScheme` | B0-B 实测；失败则壁纸页局部优先并写明 |
| R3 | 动态 UIColor 不跟强制外观 | 高 | `Theme.swift` 全动态色 | B0-A 实测；失败走 `AppearanceBridge` |
| R4 | List 每行一个背板的滚动成本 | 中 | `cardRow` 每行一个 `GlassBackdrop`（`Theme.swift:585`） | B6 复测；只允许不改变观感的优化 |
| R5 | 高斯"不可调半径"的预期落差 | 中 | `UIBlurEffect` 无公开半径 | 产品说明写清；不得用私有 API |
| R6 | 降透/省电悄悄覆盖用户选择 | 高 | `Glass.swift:33/:321`、`VisualFX.swift:40` | D2 只读原因 + 设置页可见；判据不改 |
| R7 | 整屏壁纸重复（既有，且比初判更重） | 中 | `Theme.swift:206/211` + 4 处调用；`PageHeader.swift:13` 默认 `.wallpaper`；`ReadingViews:1026/1038` 叠两层 | 不修、不加剧；预览卡级；禁入阅读顶栏 |
| R8 | 切换引发大面积重建 | 中 | 无 `.id` 先例 | 禁止 `.id`/容器切换；Environment 只在收敛点读 |
| R9 | 组合爆炸致验收不充分 | 中 | 3×3×16 壁纸×2 槽 | 只跑 B6 的 9 组，其余抽检 |
| R10 | 误碰业务/数据 | 高 | 冻结要求 | 白名单：`App.swift`、`Glass.swift`、`ProfileView.swift`（B5 +2 文件）+ 3(4) 新文件 |
| R11 | 侧栏/弹层被"顺手"玻璃化 | 中 | D3 | 设置页写明；评审对照截图 |
| R12 | 主题中心出现第二套壁纸/节日入口 | 高 | D1 | 只读入口；PR 评审检查无新选择器 |
| R13 | B4 误改外观格小字 | 中 | `ProfileView.swift:273-281`（`:277` 现为壁纸名） | 小字不动；组合只在二级页显示 |

---

## 17. 回滚总则

| 级别 | 场景 | 操作 | 影响 |
|---|---|---|---|
| L1 单点回退 | 材质出问题 | 强制 `material == .liquid` 走原路径（因新参数带默认值，B2 内建单点开关） | 立即恢复现状玻璃 |
| L2 批次回退 | 某批不通过 | `git checkout` 该批改动的文件；删该批新增文件 | 回到上一批已验收状态 |
| L3 全局回退 | 整体放弃 | 删 4 个新文件、还原 `App.swift`/`Glass.swift`/`ProfileView.swift`（及 B5 两文件） | 完全回到基线；`UserDefaults` 残留 `theme.*` 键可忽略（无人读取） |

- 回滚**不涉及**任何数据迁移：`WallpaperStore`/`FestivalThemeStore`/`ThemeAccent` 键与本方案无关。
- 每批结束**必须**记录：改动文件清单、验收截图编号、`-perf` 关键行、回滚命令。

---

## 18. 待验证与未完成声明（不得改写为"已完成"）

1. **Git 工作区**：由用户方核实为干净（`git status` 无输出，HEAD `b424e80`）。**本文档未独立验证**。
2. **V1**：根级 `.preferredColorScheme` 是否驱动动态 `UIColor` —— **未实测**，B0-A 决定。
3. **V2**：与 `Wallpaper.swift:85` 局部覆盖的优先级 —— **未实测**，B0-B 决定。
4. **V3**：iOS 27 下 `UIBlurEffect` 遗留样式观感 —— **未实测**，B0-C 决定。
5. **V4**：`PageBandBackground` 的**实际内存量级** —— 调用点已 L1（4 处，含 `ReadingViews:1026/1038` 双层），**量级未实测**（B0-D 记录）。
6. **V5**：`FestivalThemeStore` 的 `reconcile/refreshAuto/syncAccent` 方法体细节 —— 调用点 L1（`BriefSync.swift:36/37/40/54`），**方法体未逐行核**。
7. **实施状态**：B0–B6 **全部未开始**。
8. **文档状态**：本文本**未**写入仓库、**未**提交。

---

## 19. 变更记录

| 版本 | 内容 |
|---|---|
| v1（草稿，3KB） | 决策 D1/D2/D3、目标、文件范围、冻结、红线、批次 B0–B6、待验证、证据分级 |
| **v2（本文件）** | 整合 6 处源码更正：①侧栏配色 → `Sidebar.swift:146-151`（消费 `:320/321/332/396/501`）②壁纸入口 → `ProfileView.swift:132-133`（触发 `:584`、行 `:587`）③`PageBandBackground` 调用点补全为 4 处并标注阅读顶栏双层 ④B4 删除"`:277` 小字改组合"（避免动现有 UI）⑤B2 降级验收改为"验证既有链 + 暴露原因"（`VisualFX.swift:40`、`Glass.swift:33/:321` 不动）⑥红线新增"禁入 `ArticleReadingPage.topBar`"。另补：`ProfileView.swift:9` 恰 10 个 case ⇒ 5×2 由源码确认；`PageHeader.swift:13` `band` 默认 `.wallpaper` ⇒ 未传 `.none` 的页眉都整屏重绘；收敛点新参数带默认值 ⇒ 单点回退成立；新增 R13 风险 |

---

**本文件到此结束。等待对 B0 的批准；B0 三项若有一项失败，需用户决定替代方案后才继续。**

```
改动文件：无（本轮只输出文档文本；未写入 docs/、未 build、未 run、未提交）
交付物：docs/THEME-CENTER-IMPLEMENTATION-PLAN.md v2 全文（20 节）
更正6处：Sidebar:146-151（消费320/321/332/396/501）｜壁纸入口 ProfileView:132-133｜PageBandBackground 4 处调用+阅读顶栏双层｜B4 不动 :277 小字｜B2 降级只验证不改判据｜红线禁入 ArticleReadingPage.topBar
新L1事实：ProfileView:9 恰 10 case ⇒ 5×2 确认｜PageHeader:13 band 默认 .wallpaper ⇒ 页眉默认整屏重绘｜GlassBackdrop(shape:strength:) 带默认值 ⇒ 新参数可零改动+单点回退
降级链已存在：VisualFX:40 usesGlass != .economy、Glass:33/:321 —— 只新增"读原因"，不重写
三材质：Frosted=Material｜Gaussian=UIVisualEffectView+UIBlurEffect｜Liquid=glassEffect 现状
默认值：.liquid + .system ⇒ 升级逐像素不变（B1 验收项）
改动预算：改 3 个现有文件（App/Glass/ProfileView）+B5 两文件 + 3(4) 个新文件
待实测：V1 动态色跟随｜V2 与 Wallpaper:85 优先级｜V3 iOS 27 UIBlurEffect 观感（B0 三项，不过不进 B1）
待批准：B0 开工；若 B0-C 失败，是否接受"Material 去高光去棱"替代高斯档
```