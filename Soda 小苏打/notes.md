# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp。用户口头称「小账房」，源码无此串；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
`Paper` light `#F7F7F1` / dark `#061A13`；`Radius` 12/24/32。底栏＝唯一原生 TabView。`Brand.color`＝`ThemeAccent.shared.tint`（@Observable）。App 完全跟随系统明暗（无根级 preferredColorScheme）。

## 底栏「＋」（第一批，禁改）
`Tab(value: .newEntry, role: .prominent)`；`plusGlyph=21` 封顶 26；闭合态胶囊 21..284、＋ (292,729,62×62)。

## 第二批 Muse 侧栏（整改 2-B 已实施）
报告资产 `BATCH2B-GEOMETRY-REPORT.md`（`BATCH2-MUSE-REPORT.md` 为 2-B 前基线）。
- 几何（ContentView 唯一来源）：`sidebarWidthRatio=0.78`、`cardEndScale=0.92`、`sidebarOverlap=10`；375→侧栏 292.5、L=282.5、终点 offsetX=267.5、右侧露出 92.5pt、上下留白 32.5pt（16–20 与等比 0.92 不可兼得，按「不变形」执行）。
- 统一时间线：`TabCardHost.swift` 的 `MuseCardSurface<Content>: View, Animatable` 逐帧同源驱动卡片与底栏（`tabBar.superview` 写 `CALayer.transform`）；无 CASpringAnimation。
- 命中层：`sidebarStage`＝SidebarView(0..292.5) + `cardDismissLayer`(只盖 292.5..375，点=closeSidebar、左滑=closeDrag)；`homeCardInteractive = (!sidebarOpen && reveal≤0.001) || sidebarDragging`。
- 手势：`openDrag`（左缘 26pt 右滑）/ `closeDrag`（打开态左滑，|dx|>1.5|dy|）；`settleSidebar` 用 `Motion.sidebar`。
- 布局坑：`sidebarStage` 必须 `.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)`。打开态「＋」出屏属预期。

## 本轮修复（2026-12-15）
- **「＋」同会话刷新**（ContentView.plusImage）：缓存键改为 `"\(hex)-\(pointSize)"`（hex 取 `ThemeAccent.shared.hexes` 按 `scheme == .dark`），不再用动态 UIColor 相等比较；调用传 `dark: scheme == .dark`。
- **「端午」脏值**（FestivalTheme.swift）：`setFollow(false)` 且 `applied != nil` → `apply(nil)`；`refreshAuto` 在 `!follow && applied != nil` 时补收一次；`reconcile` 只在 `follow` 为真时写 `applied`/强调色（follow 关时的节日壁纸视为用户手选，不标成自动套上）。
- 实测：run 两轮开合（开→X 关→开→关）PASS、无崩溃、坐标与 2-B 一致；卡片露出区点击关闭**未实测**（`Color.clear` 按钮不进无障碍树，`SidebarView.isModal` 隐掉模态外元素，run 配额 5/5 用尽）。临时验证改动已全部还原，最终 build 成功。

## 工具坑
`run` 5 次/请求、steps ≤8、tap 必带 id、元素列表约 51 条截断；不能拖动手势、不能切外观、不能带 `-perf` 启动参数；本模型看不了截图。BriefSync 冷启动 3s。

## 待办
①真机人工补验：卡片露出区点击关闭、左右滑跟手录屏、开合中间帧、深浅色、上下留白视觉
②上下留白 32.5 vs 16–20 取舍待确认
③不同安全区需另一台真机
④浅色 dawn +42MB 待 `-perf` 复测（本轮未改渲染；home 只有一张壁纸，推断来自 MeshGradient+3 光晕+白雾 plusLighter 同组离屏）
