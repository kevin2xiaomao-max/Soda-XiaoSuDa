# 第一批验证报告 · 底栏「＋」对齐 + 浮层卡探针接线（两处 review 问题修复）

| 项 | 值 |
|---|---|
| 对象 | 第一批：底部 Tab 栏「＋」对齐（TabRole.prominent + 品牌色图标）+ 第二批底座（浮层卡探针） |
| 本轮改动 | `TabCardHost.swift` 重写为纯探针；`ContentView.swift` 恢复 `cardSurface` 的 SwiftUI 几何并挂上探针、删掉重复的 `CardMetrics` |
| 结论 | 两处 review 问题均已修复并实测：底栏量到 83、`bottomInset`=51、侧边栏底部一排 y=675；卡片圆角外透出侧边栏/压暗层，无白板 |
| 第二批 | 未启动（Muse 式圆角浮层侧边栏等用户最终验收后再开） |

## Review 问题 1（high）· `pageGate` 没接探针 → `barHeight` 恒 0

- 原因：上一轮为恢复可编译删了悬空的 `.background(TabSurfaceClearer())`，没有把探针挂回 `pageGate`。
- 修复：`cardSurface(_:)` 里挂 `.background(TabCardHost(card: cardMetrics, reduceMotion: reduceMotion))`，
  于是 `pageGate(.today/.todos/.calendar/.business)` 每一页都带探针；`TabBarMetrics.barHeight/safeBottom` 有写入。
- 顺带统一几何类型：删掉 `ContentView` 里的私有 `CardMetrics`，全项目只用 `TabCardHost.swift` 的 `CardMetrics`（加 `isIdentity`）。
- 实测（`run`，打开侧边栏）：`_UIHostingView` 的 `superview` 是 `UIViewControllerWrapperView`，祖先链里有
  `UILayoutContainerView` 与系统底栏；量到 `bar=83`、`safe=30` → `sidebarBottomInset = 83 − 30 − 2 = 51`。
- 侧边栏底部一排（设置 / 全局搜索 / 记一笔）y 从 **726 → 675**（顶 675，底 719），底栏上沿 729：空 10pt，不再被底栏玻璃压住。

## Review 问题 2（medium）· 没清底色 + 两套卡片实现会双重变换

- 原因：探针不在树上 → `clearBackgrounds()` 从不运行；两处（SwiftUI `cardSurface` 与 `TabCardHost.applyCard`）都会做缩放/位移。
- 修复（把两份几何实现收成一份）：
  - `TabCardHost.swift` 重写为**纯探针**：只做 ①清 `_UIHostingView` / `UILayoutContainerView` 的 `systemBackground` ②量底栏（`view.next as? UITabBarController`，找不到再在窗口里找 `UITabBar`）。**不再写 `CALayer.transform`**，`applyCard`/阴影/shadowPath 全删。
  - `ContentView.cardSurface` 恢复并保留唯一的几何实现：`clipShape(连续圆角) → shadow → scaleEffect → offset`。
- 为什么不让 UIKit 做几何（实测记录）：SwiftUI 里这一层页面没有单独的宿主，
  探针祖先链最上面只有整屏的 `_UIHostingView<RootView>`（superview=`UIViewControllerWrapperView`），
  它里面同时装着侧边栏和系统底栏；写进它的 transform 会被 SwiftUI 自己布局重置，且即使留住也会把底栏一起缩放。
  临时加过 `[TabCardHost] setCard/apply` 日志确认这一路径，现已删除诊断打印（代码中无 `print`）。
- 实测（`run`，打开侧边栏截图）：左侧暖白面板、右侧压暗层都在；卡片从 x≈238pt 处起浮在上面，
  圆角外是压暗灰/面板而不是白板；关闭侧边栏后回到整页今天页 + 原生底栏，无残影。
- 只一份变换：`scaleEffect/offset/clipShape` 只出现在 `ContentView.cardSurface`；`TabCardHost.swift` 里没有 transform/clip。

## 本轮 `run` 记录（3 次）

| # | 步骤 | 结果 |
|---|---|---|
| 1 | 打开侧边栏 + wait 900 | 侧栏底部一排 y=675（旧 726）；日志 `bar=83 safe=30`；截图（无 SwiftUI 卡时）侧栏被整页盖住 → 暴露 UIKit transform 不生效 |
| 2 | 打开侧边栏 + wait 1200 + shot | 同上；日志显示 `apply scale=0.8` 后被重置 |
| 3 | 打开 → wait 900 → 收起 → wait 900 → 截图 | 打开：面板 + 压暗 + 浮层卡圆角正确、底部一排 675；收起：整页今天页恢复、底栏原样 |
| 4 | 打开 → 收起（最终无诊断版） | 同上，`build` 成功、日志无自定义 print |

## 第一批累积验收对照（不变 + 本轮补强）

| 项 | 结果 |
|---|---|
| 加号与 Tab 项目中心线对齐 / 不压经营 / 点＋弹菜单 / 菜单关闭后恢复 | PASS（前轮） |
| 不同安全区仍对齐 | **NOT RUN**（需另一安全区设备） |
| 侧栏打开无残影 / 底部一排让开底栏 | PASS（本轮复核 y=675） |
| 浅色 / 深色 / off / atmos / Dynamic Type 封顶 | PASS（前轮） |
| 强调色切换 → 图标刷新 | 冷启动口径 PASS（前轮）；同会话即时刷新未截到图 |
| 浮层卡圆角外透明（不露白板）| PASS（本轮截图） |

## 待办

1. 同会话不重启时「＋」即时刷新补验；整改二（另一安全区）需真机。
2. 用户最终验收第一批 → 才开第二批（Muse 式圆角浮层侧边栏）。
3. 遗留：外观「端午」历史脏值、浅色 dawn +42MB。
