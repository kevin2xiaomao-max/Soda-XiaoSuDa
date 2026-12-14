# Soda 第二批最终整改报告 · Muse 效果 + Muse 动画

| 项 | 值 |
|---|---|
| 用户裁决 | 2026-12-14 23:03：要 Muse App 的侧边栏效果和动画（supersede「底栏不动、侧栏覆盖底栏」） |
| 改动文件 | `Motion.swift`、`TabCardHost.swift`、`ContentView.swift`、`Sidebar.swift`（其余未动） |
| Build | `Build succeeded`，错误 0（含删除诊断打印后的最终构建） |
| 结论 | 效果/动画已按裁决实现并截图验证：开合 5 次、底栏恢复、按钮命中、Paper 底色、安全区 18pt 全过；深色打开与手势拖动为 NOT RUN |

## 1. 改动文件

- `Motion.swift`
  - 新增 `Motion.sidebarResponse = 0.42`、`Motion.sidebarDamping = 0.86`、`Motion.sidebar`（`.spring(response: 0.42, dampingFraction: 0.86)`）与 `Motion.sidebar(reduceMotion)`（减弱动效退回 0.18s 淡变）。
- `TabCardHost.swift`
  - `CardMetrics` 保留为全局唯一几何类型（scale / offsetX / radius / shadow）。
  - 删除 `TabBarMetrics` 与量底栏/写 `@Observable` 的代码（不再需要写死 51pt）。
  - 新增 `TabBarCardSync`（@MainActor 单例）：把**系统底栏**按 `CardMetrics` 做与页面完全相同的变换（绕屏幕中心缩放 s + 右移 offsetX），只写承载底栏那一层 UIKit 视图的 `CALayer.transform`；`following=true`（跟手）直接写，松手/点开/点关用 `CASpringAnimation`（mass=1、stiffness=(2π/0.42)²、damping=2·0.86·(2π/0.42)，from=presentation transform）；减弱动效不插值；模型值已是目标时不打断进行中的动画。
  - `TabCardHost` 仍是 `UIViewRepresentable` 探针：清 `_UIHostingView` / `UILayoutContainerView` 的 `systemBackground`、找 `UITabBarController`、把 `card/following/reduceMotion` 交给 `TabBarCardSync`。诊断打印已删（源码中无 `print`）。
- `ContentView.swift`
  - `cardSurface`：`.background(TabCardHost(card: m, reduceMotion: reduceMotion, following: sidebarFollowing))`；`sidebarFollowing = sidebarDragging || sidebarGestureLive`。页面内容的 clipShape/shadow/scaleEffect/offset 仍是唯一一份 SwiftUI 几何。
  - body ZStack：新增全屏 `Paper.background`（opacity = reveal，`allowsHitTesting(false)`）作为露出底色；`sidebarStage` 不再画黑色压暗（原 0.20/0.36），改成一个 `Color.clear` 全屏收起点 + `SidebarView`；`sidebarStage.zIndex(3)`（在浮卡之上，菜单不被卡片裁）。
  - 删除 `sidebarBottomInset`（原写死 51pt 的让位）。
  - `settleSidebar` / `closeSidebar` 动画改为 `Motion.sidebar(reduceMotion)`。
- `Sidebar.swift`
  - `SidebarPalette.panel` 删除；`panelBackground` 改为 `Paper.background.ignoresSafeArea()`（浅 #F7F7F1 / 深 #061A13，实色，不再用深色渐变）。
  - `SidebarView` 去掉 `bottomInset` 参数；底部工具排 `.padding(.bottom, 18)`（离真实 safe area 18pt，落在 16–20 区间）。
  - `SidebarMenuButton`、`activate`、底部三颗（设置 / 搜索 / 记一笔）的开合动画统一 `Motion.sidebar(reduceMotion)`。

未改：`App.swift`、SwiftData/Repository/业务逻辑/主题配置/第一批 `pageStack`（`Tab(value:role:.prominent)`、`plusGlyph` 封顶 26pt、`plusImage` 缓存均原样）。

## 2. TabView 唯一性

- 仍然是**唯一一个原生 `TabView`**（`ContentView.pageStack`，四个 `Tab` + `Tab(value: .newEntry, role: .prominent)`），没有复制底栏、没有自绘底栏替代、没有整页快照、没有截图伪造。
- 底栏变换打在系统自己的视图上：R1 诊断打印出的层级（已删打印）
  ```
  UIKitTabBarController
  └ UILayoutContainerView (0,0,375,812)
    ├ UITransitionView (0,0,375,812)            ← 页面内容（SwiftUI 自己变换）
    └ _UITabContainerView (0,0,375,812)
      └ _UIBottomTabBarGroupView (0,729,375,83)
        └ _UITouchPassthroughView (0,-729,375,812)   ← 变换这一层（tabBar.superview，窗口坐标中心 = (187.5,406)）
          └ UITabBar (0,729,375,83)               ← 四格胶囊 + prominent「＋」圆座都在里面
  ```
  `TabBarCardSync.chromeHost` 取 `tbc.tabBar.superview` 且要求它 `!== tbc.view`（避免把页面内容一起变换）；四格胶囊与「＋」圆座作为一个整体同缩同移。
- 无双重变换：SwiftUI 只包页面内容（`cardSurface`），UIKit 只动底栏承载层。

## 3. 几何与安全区

- 卡片几何（沿用上一轮）：`scale = 1 − 0.20·p`（终点 0.80）、`left = sidebarWidth + 6`（375 宽 → sidebarWidth 228、left 234）、`offsetX = 196.5·p`（绕屏幕中心）、圆角 24·p、阴影 radius 22 / y 9 / opacity 0.18。
- 底栏同一变换后的实际位置（375×812，p=1）：
  - 胶囊 + ＋ 组合宽 333 → 266.4（在 300 宽的卡片里左右各 16.8），**不横贯全屏**；
  - x：250.8 → 517.2（比菜单右缘 228 更右，**不压侧边栏**）；y：664.4 → 714（在卡片底 730.8 之内）；
  - 屏幕可见部分 250.8 → 375（卡片右侧随整卡一起出屏，「＋」圆座也随卡片一起走、不再留在原地压侧栏）。
- 侧边栏底部工具排：元素列表实测 `设置 (16,720 44×44)`、`全局搜索 (70,720 88×44)`、`记一笔 (168,720 44×44)` → 底 764；safe=30 → 安全区底 782；**留 18pt**（16–20 区间），由 SwiftUI 安全区布局（真实 `safeAreaInsets`）给出，不再用底栏高度推算 51。
- 露出底色：全屏 `Paper.background`（浅 #F7F7F1 / 深 #061A13）+ 侧栏面板同一色；无高斯模糊、无玻璃叠层、无大渐变；只有卡片柔和阴影。

## 4. 动画

- 开合：`Motion.sidebar` = spring(response 0.42, damping 0.86)，页面卡片（SwiftUI）与底栏（UIKit `CASpringAnimation`，同 stiffness/damping、初始速度 0、从 presentation 值出发）同一条曲线。
- 跟手：`openDrag` 每帧改 `shell.progress`，探针 `updateUIView` 拿到新 `CardMetrics` 且 `following=true` → 底栏层直接写 transform（不插值）；松手 `settleSidebar` 用同一弹簧。
- 关闭：弹簧回 0；`closeSidebar` / `activate` / 底部三颗 / 打开按钮统一 `Motion.sidebar`。
- 减弱动效：SwiftUI 退回 0.18s 淡变，底栏不插值直接到位。

## 5. Build

- `Build succeeded`（最终代码，无诊断打印，错误 0）。

## 6. 截图（真实当前构建，仅对话里）

| 图 | 内容 | 结果 |
|---|---|---|
| 1 | 关闭态（R2 初始） | 今天页整页 + 原生底栏：胶囊 21..284、「＋」圆座 (292,729,62×62)，与第一批一致 |
| 2 | 打开完整侧栏 + 底部工具排 + 卡片与 Paper（R2 step3 shot） | 左侧 Paper 面板全高；底部一排 y=720..764（18pt）；234pt 起浮卡圆角 + 柔和阴影；卡片上方/下方/缝隙是 Paper；底栏胶囊同缩右移至 250.8 起、止于屏幕右缘，不跨全屏、不压侧栏 |
| 3 | 关闭恢复（R2 step6 shot） | 与图 1 一致：整页复原、底栏回原位、无残影 |
| 4 | 待办页打开侧栏（R5，验证别的 Tab） | 同图 2；底栏胶囊选中项为「待办」，随卡片右移缩放 |
| 5 | 侧栏底部「设置」命中（R4） | 打开设置整屏页：点击生效、无点击穿透；侧栏收起后底栏回原位 |

（深色打开见 NOT RUN。）

## 7. 连续开合与恢复

- R3：8 步连续 tap 打开/收起 ×4（每步间隔即工具节拍，部分落在动画中段 → 打断弹簧重定向），全部成功；结束截图与元素列表：整页今天页、底栏「今天/待办/日历/经营」在 25..280、新建 (292,729,62×62) —— 恢复原位、无残影、无裁切。
- R2 另有 1 次开合 → 共 5 次开合。
- R4：打开 → 点底部「设置」→ 设置页出现（按钮命中）。
- R5：先点底栏「待办」→ 待办页出现（恢复后的底栏命中正常）→ 在待办页开侧栏，卡片/底栏变换仍正确。

## 8. NOT RUN / NOT VERIFIED

- **NOT RUN**：深色打开截图 —— 设备当前为浅色，`run` 无法切换系统外观；App 按设计完全跟随系统明暗（无根级 `preferredColorScheme` 覆盖），需切到深色再拍。代码侧：`Paper.background` 是动态色（深 #061A13），`SidebarPalette.ink` 深色为白、`secondaryInk` 白 0.72。
- **NOT RUN**：真实手势拖动 / 松手吸附 / 甩动 —— `run` 工具不能拖动；逻辑沿用原 `openDrag`+`finishSidebarDrag`，只换了弹簧曲线并加了 `following` 直写路径。
- **NOT RUN**：不同安全区 / 旋转设备（同第一批）。
- **NOT VERIFIED**：SwiftUI 卡片与 UIKit 底栏弹簧的逐帧同步（参数按同一物理公式；只截到达稳态画面）；动画中段的快照残影（只截到达稳态）；VoiceOver 读侧栏模态层。
- **说明**：卡片按既有几何（scale 0.80、左缘 234）会伸出屏幕右缘，因此底栏右端（含「＋」）随卡片在屏幕外；可见部分是缩小的胶囊（今天/待办/日历…），符合「跟卡片作为整体一起缩小右移、只覆盖卡片宽度、不横贯全屏、不压侧边栏」。若要求「＋」在打开态仍可见，需要改卡片终点缩放（或改菜单宽度），属改设计，等确认。

## 9. 待批准

- 深色打开截图（请把设备切到深色，或确认由真机补验）。
- 若打开态必须看到「＋」圆座：是否允许改卡片缩放/位移（需另立设计，不改第一批加号本身）。
- 本报告等复审；不自行启动第三批。
