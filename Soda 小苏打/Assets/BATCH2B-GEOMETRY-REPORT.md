# Soda 第二批整改 2-B 报告 · Muse 几何比例 + 手势关闭 + 动画同步

| 项 | 值 |
|---|---|
| 对象 | 第二批 Muse 侧边栏（提交 39e2e90 之后的整改） |
| 范围 | 只改几何比例、点击关闭、手势跟手、动画同步；不重做侧栏 |
| 改动文件 | `TabCardHost.swift`（重写）、`ContentView.swift`（几何 + 手势 + 命中层）；`Motion.swift`/`Sidebar.swift`/其余未动 |
| Build | `Build succeeded`，错误 0（最终代码，无诊断 print） |
| 结论 | 几何比例已按公式落到真机坐标；全屏透明层已拆成「面板 + 露出区关闭层」；开合统一为单一 Animatable 进度源；跟手/吸附按位移 + 预测落点。真机仅能验证静态坐标与点击，拖动录屏无法由 run 工具产生（见验收表） |

## 1. 改动文件与实现

### `TabCardHost.swift`（重写）
- **删除** `TabBarCardSync` 里的 `CASpringAnimation`（mass/stiffness/damping/from=presentation）与 `following`/`reduceMotion`/`animate` 分支。
- **新增 `MuseCardSurface<Content>: View, Animatable`**：把「页面卡片」做成 Animatable 视图，`animatableData = progress`。开合动画时 SwiftUI 逐帧插值 `progress`，`body` 每帧拿**同一个插值进度**同时驱动：
  - 卡片变换（`.clipShape → .shadow → .scaleEffect → .offset`，SwiftUI）；
  - 系统底栏变换（`.background(TabCardHost(card:))` → `TabBarCardSync` 直接写 `CALayer.transform`）。
- **几何只在这里一份**：`L = sidebarWidth − overlap`，`offsetX = L − W·(1 − scale)/2`，`scale = 1 − (1 − endScale)·p`；`CardMetrics` 仍是全局唯一几何类型。
- `TabBarCardSync.sync` 现在**只直写、不叠动画**：每次拿到的 `CardMetrics` 已是这一帧的插值结果（跟手是手指位移、松手后是 SwiftUI 弹簧逐帧插值），所以底栏与卡片永远同一条时间线。
- 探针 `ProbeView` 优化：`UITabBarController` 查找、清底色只在挂载/层级变化时做一次并缓存；动画期间每帧只写几何，不逐帧遍历祖先。
- **D.5 命中测试**：仍写 `CALayer.transform`（不碰 `UIView.transform`，避免改布局/命中递归）。侧栏露出时浮卡整层 `allowsHitTesting(false)`，底栏「视觉位置变了、命中框还在原处」无害；关闭态是恒等变换，视觉与命中框一致。

### `ContentView.swift`
- 几何常量（唯一数值源）：`sidebarWidthRatio = 0.78`、`cardEndScale = 0.92`、`sidebarOverlap = 10`；`sidebarWidth = 屏宽 × 0.78`（删除旧的 0.60/228/300 与固定 234 左缘、196.5 offsetX）。
- `cardSurface` 改为构造 `MuseCardSurface(progress:width:sidebarWidth:endScale:overlap:content:)`；删除旧 `cardMetrics` 与 `sidebarFollowing`。
- **命中层拆分（B）**：
  - 删除全屏 `Color.clear` 收起点。
  - `sidebarStage` 里现在只有 `SidebarView`（左侧面板）+ `cardDismissLayer`（**只盖面板右侧那一截**，`frame(width: 屏宽−侧栏宽).offset(x: 侧栏宽)`）。
  - `cardDismissLayer` 用真 `Button`（无色）：点击 = `closeSidebar`，左滑 = `closeDrag`，两条手势分开。
  - `homeCard` 改为 `.allowsHitTesting(homeCardInteractive)`：`(!sidebarOpen && reveal ≤ 0.001) || sidebarDragging`——关合动画里不可命中（防点击穿透），拖动中保持可命中（防取消拖动）。
- **跟手/吸附（C）**：
  - 新增 `SidebarDragKind { open, close }` 与 `sidebarDragKind` 状态。
  - `openDrag`（左缘 26pt 起手右滑）不变，加 `sidebarDragKind = .open`。
  - 新增 `closeDrag`：只在打开态、向左为主（`dx < −10 && |dx| > 1.5·|dy|`）时接管，`progress = 1 + dx/sidebarWidth` 连续跟手，过滤纵滚。
  - `finishSidebarDrag` 按 kind 分结算：开＝过半或右甩 >0.6；关＝`progress ≥ 0.5 && fling ≥ −0.6`（拖过一半或左甩 <−0.6 才关）。
  - `settleSidebar` 仍用 `Motion.sidebar(reduceMotion)` 统一弹簧。
- `closeSidebar` 加幂等守卫：完全关闭时不再重复触发。
- **修布局 bug**：`sidebarStage` 补 `.frame(maxWidth:.infinity, maxHeight:.infinity, alignment:.topLeading)`。`offset` 不参与布局尺寸，去掉全屏 `Color.clear` 后这一层按内容宽（292.5）被外层 ZStack 居中，导致整块侧栏右偏 41.25pt；铺满 + top-leading 后归位（真机坐标已复测）。

## 2. 几何公式（同一组 CardMetrics，唯一来源）

```
L        = sidebarWidth − overlap
offsetX  = L − W·(1 − scale)/2        // 绕屏幕中心缩放后右移
scale    = 1 − (1 − endScale)·p
```
常量：`sidebarWidth = 0.78·W`，`endScale = 0.92`，`overlap = 10`。

375×812 参考（真机实测 W=375，`shellSize=(375,812)`）：

| 项 | 公式值 | 目标 | 结果 |
|---|---|---|---|
| 侧栏宽 | 292.5 | 293–300 | 约 293，OK |
| 卡片左缘 L | 282.5 | 281–292 | OK |
| 卡片右侧露出 | 375−282.5 = 92.5 | 83–94 | OK |
| 视觉重叠 | 10 | 8–12 | OK |
| offsetX(终点) | 267.5 | — | — |
| 卡片上/下留白 | (812−812·0.92)/2 = 32.48 | 16–20 | 未达标（见下） |

- 上下留白 32.5pt：统一 scale 0.92 在 812 高度上必然产生（题述已知）；要 16–20 需 scale≈0.95–0.96（与「卡片右侧露出 83–94」冲突）或非等比变形。**按「不要只为满足数字而产生卡片变形」保持等比、居中**，未做变形。真机需再人工核对视觉比例。

## 3. 底栏同变换后位置（公式推算，p=1，375×812）

- 底栏胶囊 x：21→301.8、284→543.8；可见部分 ≈ 301.8–375（约 73pt）。
- 「＋」圆座 x：292→551.1、354→608.2 → **完全出屏**（与卡片整体右移一致）。
- y：729→703.2、791→760.2（落在卡片内）。

## 4. 动画同步（D）

- **是，统一进度源**：单一 `shell.progress`（0 关 / 1 开），由 `MuseCardSurface`（Animatable）逐帧插值；卡片与底栏每帧读同一 `CardMetrics`。
- 跟手期间：`openDrag`/`closeDrag` 直写 `shell.progress`，无动画，两者逐帧同值。
- 松手后：`withAnimation(Motion.sidebar)` 让这一个 progress 从当前值弹簧吸附，卡片与底栏继续同源，无第二条时间线。
- Reduce Motion：拖动不跟手（沿用），松手用 `Motion.sidebar(reduceMotion)` 的 0.18s 淡变；底栏与卡片同源，不再出现「卡片淡变、底栏直跳」的分叉。

## 5. Build

`Build succeeded`（最终代码，错误 0；源码无 `print`）。

## 6. 真机验收（真实当前构建坐标，来自 run 元素列表）

| # | 项 | 结果 |
|---|---|---|
| 1 | 侧栏关闭态 | PASS：今天/待办/日历/经营 25..280、新建 (292,729,62×62)，与第一批一致 |
| 2 | 侧栏完全打开态 | PASS：面板 x=0..约293（Soda 小苏打 x=20、X 钮 237..281、行 12..281、设置 16、记一笔 233..277） |
| 3 | 卡片右侧露出比例 | 公式 92.5pt（83–94 ✓）；NOT DIRECTLY MEASURED——侧栏 `.isModal` 打开时卡片不进无障碍树，run 元素列表测不到卡片 |
| 4 | 卡片顶部/底部留白 | 公式 32.5pt；NOT DIRECTLY MEASURED；16–20 未达标（等比 0.92 不可兼得，未变形） |
| 5 | 打开过程中间帧 | NOT RUN（run 无逐帧抓取/截图无法由模型查看） |
| 6 | 关闭过程中间帧 | NOT RUN |
| 7 | 左缘右滑打开录屏 | NOT RUN（run 工具不能拖动手势） |
| 8 | 卡片左滑关闭录屏 | NOT RUN（同上） |
| 9 | 点击卡片关闭 | NOT VERIFIED：已实现为露出区 Button；本次 run 次数已用尽，未回跑确认该元素可被工具命中 |
| 10 | 连续开合 ≥10 次 | NOT RUN（本次未复测） |
| 11 | 深浅色各一次 | NOT RUN（设备浅色；run 不能切外观） |
| 12 | 第一批加号位置/大小/菜单/交互 | PASS（关闭态 新建 (292,729,62×62) 与第一批完全一致；pageStack/TabRole.prominent/plusGlyph 26 封顶未改） |

## 7. 冻结护栏

- 未改第一批加号实现（`Tab(value: .newEntry, role: .prominent)`、`plusGlyph`、`plusPointSize=min(...,26)`、`plusImage` 缓存、`CreateMenuSheet`）。
- 未重构 TabView、未新增 TabView、未用整页快照、未改 SwiftData/Repository/业务/主题中心。
- `pageStack` / `tabSelection` / `pageGate` 结构原样；只改了 `cardSurface` 与 `homeCard` 命中/手势。

## 8. 待办 / 待批准

- 真机人工补验：卡片区域点击关闭、左右滑跟手、开合中间帧、深浅色、上下留白视觉。
- 上下留白 32.5pt 与目标 16–20 的取舍，请确认保持等比（本报告已按「不变形」执行）。
