# 2-C1 侧栏最终视觉（只做皮肤）· 实测报告

- 源码基线：7b8796f（112 Swift）
- 改动文件：`Sidebar.swift`（仅皮肤）；`App.swift` 仅临时核对打印，已删除（净改动 0）
- 测试日期：2026-12-15
- 开局实际设置核对：浅色 + 毛玻璃（`soda.theme.appearance = light` / `soda.theme.material = frosted`）
- 收尾恢复：浅色 + 毛玻璃（外观页「当前样张：毛玻璃 · 按所选材质」+ 浅色勾选）
- 总结论：三项皮肤要求已完成；液态 / 毛玻璃 / 纯白实色三材质在侧栏实测通过；未触碰任何冻结项。

## 一、本批皮肤改动（Sidebar.swift）

| 要求 | 实现 |
|---|---|
| 侧栏表面对齐新主题 | `SidebarPalette` 全部改读 `ThemePalette.of(scheme)`：`textPrimary` / `textSecondary` / `separator`；删除 `0x123A2C` / `0x43685A` 旧墨绿；硬编码颜色残留 0 |
| 侧栏背景走令牌页底 | `panelBackground` 仍为 `PageBackgroundFill`：浅 #FFFFFF / 深 #0B0F0E；面板本身不套玻璃、不投影 |
| 品牌绿只做点缀 | 未选中行图标退到次级墨色；品牌绿只在选中行（左侧 3pt 短竖条 + 图标 + 淡同色 tint）与「记一笔」主操作（图标 + 12%/22% 很淡染色） |
| 菜单行去玻璃 | 选中行标签走 `.themeSurface(..., role: .listRow)`，任何材质 / 降低透明度下都解析为 solid；行本身不套玻璃 |
| 玻璃预算 | 仅 4 个浮动胶囊：顶栏关闭圆钮 + 底部设置 / 搜索 / 记一笔；均走 `.themeSurface(..., role: .floatingCapsule)`（≤约 6 个） |
| 三材质 + 降透明度 | 统一走既有矩阵：液态→floatingCapsule liquid / listRow solid；毛玻璃→floatingCapsule frosted / listRow solid；纯白实色→全 solid；Reduce Transparency→全 solid |
| 排版与层级 | 顶栏 `.title2.bold()`；分组标题 `.footnote.semibold` + 0.4 tracking、次级色；行标题 `.body`（动态字体，选中 semibold）；行尾值 `.footnote` + 等宽数字；行高 52（`@ScaledMetric`）；图标 20pt 字形 / 24×24 框；左缘统一 24；行间距 2；小字最小 13pt（≥10pt） |
| 底部三胶囊 | 44pt 高圆钮 + 搜索胶囊；设置中性墨色、搜索次级墨色、记一笔品牌绿主操作；全部随材质 / 降低透明度切换 |

## 二、实测证据（run 5/5，图 7）

| 项 | 结果 | 证据 |
|---|---|---|
| 开局设置核对 | PASS | 冷启动日志：`appearance=light material=frosted` |
| 浅色 + 毛玻璃侧栏 | PASS | R1 侧边栏截图：白底、中性墨字、灰色未选中图标、毛玻璃底部三胶囊 + 顶栏关闭圆钮 |
| 浅色 + 液态侧栏 | PASS | R4（冷启动日志 `material=liquid`）step 3 截图：侧栏白底不变，重点浮动胶囊为系统液态玻璃 |
| 浅色 + 纯白实色侧栏 | PASS | R5（冷启动日志 `material=solid`）step 3 截图：侧栏与全部浮动控件实色不透明、列表行仍实色 |
| 设置恢复 | PASS | R5 step 7：外观页「当前样张：毛玻璃 · 按所选材质」+ 浅色勾选；`soda.theme.material` 已写回 `frosted` |
| 冻结项未动 | PASS | `ContentView.swift` / `TabCardHost.swift` / `ThemeTokens.swift` / `Motion.swift` / SwiftData / Repository / AI 链均未改动；侧栏入口、几何、手势、Spring 参数不变 |

## 三、未执行 / 待人工

- **Reduce Transparency 实机开关未人工切换**（工具无法改系统辅助功能设置，沿用 T3 限制）。代码侧已由统一 `.themeSurface` 矩阵保证落 solid。
- 深色三材质未单独截图（本轮全程按约定保持浅色；`ThemePalette.dark` 页底 #0B0F0E 与令牌文字色由同一套 `ThemePalette` 路径提供）。

## 四、工具备忘

- `tap` 步骤需按当前元素列表的**完整 label** 传入（如「液态，系统液态玻璃，只给重点卡片和浮动胶囊。」），缩写成「液态」会报 stale；按 id + 完整 label 即可稳定点击。
- 外观页进页后 [8] 液态 / [9] 毛玻璃可见，[10] 纯白实色需先 `scroll down`。
