# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
旧 Paper light `#F7F7F1` / dark `#061A13` 只读保留；新 ThemePalette light bg `#FFFFFF` / dark `#0B0F0E`，surface `#FFFFFF`/`#161B19`；Radius 12/24/32。底栏＝唯一原生 TabView。Brand.color＝ThemeAccent.shared.tint。壁纸库/节日主题已退役（T4）；材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。

## T0/T1/T4（完成）
ThemeTokens.swift：ThemePalette/ThemeSemantic/ThemeAppearance/ThemeMaterial/ThemeSurfaceRole、resolved(role:reduceTransparency:)、.themeSurface。ThemeSettingsStore 键 `soda.theme.appearance`/`.material`/`.schemaVersion`(2)；旧键 visualQuality 只读（economy→solid，余→frosted）。PageBackgroundFill + `.pageBackground()` 页面底唯一入口。App.swift 注入 preferredColorScheme + themeMaterial + WindowAppearanceSync。

## T2 材质（六格全 PASS）
liquid→keyCard liquid / normalCard frosted / capsule liquid / listRow solid；frosted→除 listRow 全 frosted；solid→全 solid；降低透明度→全 solid。唯一入口 .themeSurface；外壳 glassCard/glassControl/cardRow；solidPanel＝Paper.card + hairline + 阴影 0.18/26/12。主卡斜向高光＝VisualFX.heroCard TiltSpecularLayer，非玻璃透底。Reduce Transparency 真机人工未测。

## T3 主题收口（完成）
删 GlassThemeTokens/GlassThemeCenter/GlassBackdrop 及辅助；App.swift 摘除注入；Swift 残留 0。旧键 glassTheme 三键只审计不动。

## 2-C0 冻结骨架（禁止改）
ContentView/TabCardHost：整窗卡 375×812、侧栏宽 78%（292.5pt）、卡终点 scale 0.92、重叠 10pt、卡左缘约 282.5、上缘留白 32.5；侧栏沉底固定、浮卡缩小右移；关闭条带只盖 x≥卡左缘；唯一原生 TabView + prominent「＋」，底栏随浮卡同缩同移；Spring 0.42/0.86 与跟手手势不变。不改 SwiftData/Repository/AI 链/业务逻辑/保存；主题底座数值与矩阵不动。

## 2-C1 侧栏最终皮肤（完成）
Sidebar.swift：SidebarPalette 全走 ThemePalette.of(scheme)（textPrimary/textSecondary/separator），删 0x123A2C/0x43685A，硬编码颜色残留 0。面板底=PageBackgroundFill（#FFFFFF/#0B0F0E），不套玻璃。菜单行不套玻璃：选中标签 `.themeSurface(role:.listRow)` 永实色（surface + stroke + 品牌绿 7%/14% tint）+ 左 3pt 品牌绿竖条；选中图标品牌绿、标题 .body semibold。未选中图标次级墨色；品牌绿仅选中与「记一笔」。玻璃仅 4 个浮动胶囊：顶栏关闭 + 底部设置/搜索/记一笔，均 `.themeSurface(role:.floatingCapsule)`。排版：顶栏 .title2.bold，分组 .footnote.semibold 次级色，行标题 .body，行尾 .footnote 等宽，行高 52，图标 20pt/24 框，左缘 24，行距 2，小字 ≥13pt。底排 44pt：设置中性、搜索次级、记一笔品牌绿染色。报告 `2C1-SIDEBAR-REPORT.md`。

## 当前设置（2026-12-15 收尾）
外观 浅色、材质 毛玻璃。开局已核对、收尾已恢复；App.swift 临时 print 已删除。

## 工具坑（重要）
run 5 次/请求；每次 run ≤8 步；12 图/请求；screenshot:true 给开局+收尾图。导航：今天 [1] 打开侧边栏 → 侧栏 [11] 设置 → scroll down → [6]「主题与外观、<外观>」→ 外观页；[1] 返回无效用 `back`；[2] 系统/[3] 浅/[4] 深；[6] 样张；[7] 当前样张：X · Y；[8] 液态/[9] 毛玻璃；纯白实色先 scroll down→[10]。**tap 必须传完整 label**（如「液态，系统液态玻璃，只给重点卡片和浮动胶囊。」），缩写报 stale。`back` 后 wait 600–700ms 再点 [1] 关闭设置。切换常报 no effect 但已生效，用样张确认。今天页 [35] 新建（看截图）。