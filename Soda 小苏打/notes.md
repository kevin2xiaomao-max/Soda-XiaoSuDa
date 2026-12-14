# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp。用户口头称「小账房」，源码无此串；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
`Paper` light `#F7F7F1` / dark `#061A13`；`Radius` 12/24/32。底栏＝唯一原生 TabView。`Brand.color`＝`ThemeAccent.shared.tint`（@Observable）。App 完全跟随系统明暗（无根级 preferredColorScheme）。

## 底栏「＋」（第一批，禁改）
`Tab(value: .newEntry, role: .prominent)`；`plusGlyph=21` 封顶 26；闭合态胶囊 21..284、＋ (292,729,62×62)。

## 第二批 Muse 侧栏（2-C0 骨架已实施）
- 几何不变：rati=0.78、endScale=0.92、overlap=10；375→侧栏 292.5、L=282.5、offsetX=267.5。
- 层级（ContentView 根 ZStack）：WallpaperPlate → Paper.background(opacity=reveal) → sidebarStage(z0) → homeCard(z1) → cardDismissStrip(z2) → 回执(3) → BriefSync → IslandToast(4)。
- sidebarStage 沉底固定，无 offset 滑入；`.allowsHitTesting(reveal>0.999)`。cardDismissStrip＝Button(Color.clear) 仅 x≥cardLeftX(282.5) 宽 92.5，点=closeSidebar、simultaneousGesture closeDrag。
- 留白根因：TabView 交给页面的布局区是安全区内 375×668（top 61,bottom 83），旧实现直接对页面 clip/scale。现 `MuseCardSurface` 把页面 padding 进整窗 375×812 的卡（`.background{WallpaperBackground()}` 让卡顶/卡底有内容可画），clip/shadow/scale/offset 作用在整窗卡上 → 上下留白 32.5。
- 底栏打开态实测（375 屏）：胶囊 platter 可见 93.3pt（x 281.7..375），`＋`圆座 0（x 531..588 出屏），整条 UITabBar 可见 112.6pt。chromeHost=`tbc.tabBar.superview`(_UITouchPassthroughView，仅含 UITabBar)，非 TabView 容器。
- TabBarCardSync：非恒等时 `UITabBar.isUserInteractionEnabled=false`，回恒等恢复；实测打开态点旧命中区不切 Tab、关闭后底栏恢复。
- run 实测（2026-12-15）：开→点浮卡条带关闭 PASS（回到首页、底栏恢复）；开→点「设置」菜单行 PASS（进设置页、模态不被拦）；浅色稳态截图确认上下留白带/左圆角/阴影/菜单可读。
- 临时诊断代码已清零（grep TEMP-2C0 / [2C0] 无匹配）。

## 工具坑
`run` 5 次/请求、steps ≤8、tap 必带 id、元素列表约 51 条截断；不能拖动手势、不能切外观、不能带 `-perf`；截图本模型可看。BriefSync 冷启动 3s。无源码打包导出工具。

## 待办
①真机人工：深色打开态截图、开合录屏、手势跟手、Reduce Motion、不同安全区
②上下留白 32.5 vs 16–20 取舍
③浅色 dawn +42MB 待 `-perf` 复测
④2-C1：主题 T0–T4 接管背景/侧栏视觉、比例 A/B、×按钮去留
