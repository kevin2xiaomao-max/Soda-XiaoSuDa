# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
旧 Paper light `#F7F7F1` / dark `#061A13` 只读保留；新 ThemePalette light bg `#FFFFFF` / dark `#0B0F0E`，surface `#FFFFFF`/`#161B19`；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。ThemeTokens.swift 的 .themeSurface 是唯一材质入口；liquid→keyCard liquid/normalCard frosted/capsule liquid/listRow solid；frosted→除 listRow 全 frosted；solid→全 solid；降透明度→全 solid。旧键 visualQuality/glassTheme 只读不动。Reduce Transparency 真机人工未测。

## 2-C0 冻结骨架（禁止改）
整窗卡 375×812、侧栏宽 78%（292.5）、卡终点 scale 0.92、重叠 10、卡左缘约 282.5、上缘留白 32.5；侧栏沉底固定、浮卡缩小右移；关闭条带只盖 x≥卡左缘；唯一原生 TabView + prominent「＋」；Spring 0.42/0.86 与跟手手势不变。

## 2-C1 侧栏皮肤（完成，报告 2C1-SIDEBAR-REPORT.md）
Sidebar.swift：SidebarPalette 走 ThemePalette.of(scheme)，无硬编码色。面板底=PageBackgroundFill，不套玻璃。菜单行不套玻璃：选中标签 `.listRow` 实色 + 左 3pt 品牌绿竖条；玻璃仅 4 浮动胶囊（顶栏关闭 + 设置/搜索/记一笔）。

## 2-C1 收尾实施（代码已完成，报告 2C1-SPECULAR-SAFEAREA-REPORT.md）
- 高光 C 方案：VisualFX.swift 删 import CoreMotion / DeviceTilt / TiltSpecular / TiltSpecularLayer 传感器启停；新 `HeroSpecular`（固定对角渐变 左上→右下，白 0.46 前归零；peak 浅 0.34/深 0.10，浅色底缘黑 0.022）+ 私有 `HeroSpecularLayer`（active = usesTilt(full) && !reduceMotion）。heroCard 层次不变：页底→themeSurface(.keyCard)→高光→内容→折角。Sensor 监听已完全移除。TodaySummary.swift 仅剩一句旧注释「陀螺仪高光」未改。
- 侧栏标题安全区：根因=根 ZStack 被 ignoresSafeArea 子层撑成整窗高并在安全区内居中，面板顶落在 15.33pt（窗口 safeArea top=61），SwiftUI GR inset 只报 15.33。修复=Sidebar.swift 私有 `SidebarTopSafeAreaProbe`(UIViewRepresentable，读 UIKit safeAreaInsets.top=45.67) + @State topSafeInset + 标题 `.padding(.top, 6 + topSafeInset)`。修复后标题 y=77（旧 20），关闭钮 y=67，菜单下移同一段；不改宽度/几何。

## 当前设置（2026-12-15 收尾，**未恢复**）
设备当前 = **浅色 + 液态**。恢复浅色+毛玻璃差一次 run：打开侧边栏 → [11] 设置 → 下滑 → [6]「主题与外观、浅色」→ [9]「毛玻璃，原生 Material 磨砂，卡面通透。」

## 待补（NOT RUN）
六组合主卡截图只拍到 浅色+毛玻璃；深色侧栏截图（毛玻璃/实色）；浅色液态主卡；深色高光观感；倾斜/Reduce Motion 运行态；四 Tab/加号/侧栏入口/冷启动回归；GitHub 上传与源码包 SHA-256（本环境无 git/打包工具）。

## 工具坑（重要）
run **5 次/请求**，每次 ≤8 步（shot/wait 计步），12 图/请求；诊断别用 run，主题链要留 1 次 run 恢复设置。tap 必须 id+完整 label；**外观页 push 后立刻 scroll 会 no effect，须先 wait 500–700ms**；外观切换常报 no effect 但已生效，看最终图对勾。导航：侧栏 [1] 打开 → [11] 设置 → scroll → [6]「主题与外观、<浅色/深色>」→ 外观页 [3] 浅色/[4] 深色/[8] 液态/[9] 毛玻璃；纯白实色先 wait→scroll→[10]（切纯白实色 7 步）。`back` 从外观回设置，wait 700 后点 [1] 关闭设置。侧栏：[1] 收起、[3..10] 八项、[11] 设置、[12] 全局搜索、[13] 记一笔、[14] 点浮卡收起。今天页：[1] 打开侧边栏、[35] 新建、[36]-[39] 四 Tab。