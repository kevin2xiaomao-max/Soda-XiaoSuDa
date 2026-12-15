# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
旧 Paper light `#F7F7F1` / dark `#061A13` 只读保留；新 ThemePalette light bg `#FFFFFF` / dark `#0B0F0E`，surface `#FFFFFF`/`#161B19`；Radius 12/24/32。底栏＝唯一原生 TabView。Brand.color＝ThemeAccent.shared.tint。壁纸库/节日主题已退役（T4）；材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。

## T0/T1/T4（完成）
ThemeTokens.swift：ThemePalette/ThemeSemantic/ThemeAppearance/ThemeMaterial/ThemeSurfaceRole、resolved(role:reduceTransparency:)、.themeSurface。ThemeSettingsStore 键 `soda.theme.appearance`/`.material`/`.schemaVersion`(2)；旧键 visualQuality 只读（economy→solid，余→frosted）。PageBackgroundFill + `.pageBackground()`。App.swift 注入 preferredColorScheme + themeMaterial。

## T2 材质（六格全 PASS）
liquid→keyCard liquid / normalCard frosted / capsule liquid / listRow solid；frosted→除 listRow 全 frosted；solid→全 solid；降低透明度→全 solid。唯一入口 .themeSurface；外壳 glassCard/glassControl/cardRow。Reduce Transparency 真机人工未测。

## 2-C0 冻结骨架（禁止改）
整窗卡 375×812、侧栏宽 78%（292.5pt）、卡终点 scale 0.92、重叠 10pt、卡左缘约 282.5、上缘留白 32.5；侧栏沉底固定、浮卡缩小右移；关闭条带只盖 x≥卡左缘；唯一原生 TabView + prominent「＋」，底栏随浮卡同缩同移；Spring 0.42/0.86 与跟手手势不变。不改 SwiftData/Repository/AI 链/业务逻辑/保存；主题底座数值与矩阵不动。

## 2-C1 侧栏皮肤（完成，报告 2C1-SIDEBAR-REPORT.md）
Sidebar.swift：SidebarPalette 全走 ThemePalette.of(scheme)，删 0x123A2C/0x43685A，硬编码色 0。面板底=PageBackgroundFill，不套玻璃。菜单行不套玻璃：选中标签 `.listRow` 实色 + 左 3pt 品牌绿竖条；图标选中品牌绿/未选次级；玻璃仅 4 浮动胶囊（顶栏关闭 + 设置/搜索/记一笔，.floatingCapsule）。行高 52，图标 20pt/24 框，左缘 24，小字 ≥13pt。

## 高光（VisualFX.swift，现状=方案 A，未改）
`heroCard()` 仅 TodaySummary.swift:123 用：背景 = themeSurface(.keyCard) + TiltSpecularLayer，层次＝页底→材质→高光→内容→折角；`DeviceTilt` 20Hz gravity.x/0.55,(g.y+0.55)/0.55，位移上限 16%宽/12%高，easeOut 0.18 仅 tilt 变化时；peak dark 0.16 / light 0.55，shade light 0.05 / dark 0；`active = usesTilt(full) && !reduceMotion`，否则不渲染并 stop；无传感器 point=.zero 居中。B/C 未实现，用户未选。补测报告 `2C1-COMPLETION-REPORT.md`（今日卡三态截图、陀螺仪/Reduce Motion 运行态本轮 NOT RUN）。

## 当前设置（2026-12-15 收尾）
外观 浅色、材质 毛玻璃（R5 收尾图确认）。

## 工具坑（重要）
run 5 次/请求；每次 ≤8 步（shot/wait 计步）；12 图/请求；本轮 5 run 只回传 3 张图——未见图按 NOT RUN 记。tap 必须 id+完整 label；**外观页 push 后立刻 scroll 会 no effect，须先 wait 500–700ms**；外观切换常报 no effect 但已生效，看收尾图对勾。导航：侧栏 [1] 打开 → [11] 设置 → scroll → [6]「主题与外观、<浅色/深色>」→ 外观页：[3] 浅色/[4] 深色/[8] 液态/[9] 毛玻璃；纯白实色先 wait→scroll→[10]。恢复=浅色[3]+毛玻璃[9]。侧栏：[1] 收起、[3..10] 八项、[11] 设置、[12] 全局搜索、[13] 记一笔、[14] 点浮卡收起。今天页：[1] 打开侧边栏、[35] 新建、[36] 今天/[37] 待办/[38] 日历/[39] 经营；「今天」在周条也有，勿按 label 点 tab。至少留 5 个 run 给主题切换链，每状态截图放开场。