# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp。用户口头称「小账房」，源码无此串；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
`Paper` light `#F7F7F1` / dark `#061A13`；`Radius` 12/24/32。底栏＝唯一原生 TabView。`Brand.color`＝`ThemeAccent.shared.tint`。壁纸库/节日主题已退役（T4）；材质液态/毛玻璃/纯白实色；外观系统/浅/深。

## T0/T1/T4（完成）
`ThemeTokens.swift`：`ThemePalette`/`ThemeSemantic`/`ThemeAppearance`/`ThemeMaterial`/`ThemeSurfaceRole`、`resolved(role:reduceTransparency:)`、`.themeSurface`。`ThemeSettingsStore.shared` 键 `soda.theme.appearance`/`.material`/`.schemaVersion`(2)；旧键 `visualQuality` 只读（economy→solid，其余→frosted）。`PageBackgroundFill`+`.pageBackground()` 是页面底唯一入口。App.swift 注入 `.preferredColorScheme` + `.environment(\.themeMaterial)` + `WindowAppearanceSync`。

## T2 三材质（代码完成，实测进行中）
- 角色 keyCard / normalCard / floatingCapsule / listRow。矩阵：liquid→keyCard liquid、normalCard frosted、capsule liquid、listRow solid；frosted→除 listRow 外 frosted；solid→全 solid；降低透明度→全 solid。
- 唯一入口 `.themeSurface`；兼容外壳 `glassCard`/`glassControl`/`cardRow`。`solidPanel` 实色，阴影固定 0.18/26/12。
- 主卡「今日收款」那道斜向高光来自 `VisualFX.heroCard` 的 `TiltSpecularLayer`（陀螺仪高光，full 档），不是玻璃材质。
- 实测（2026-12-15 补测，报告 `T3-TEST-REPORT.md`）：深色+纯白实色 PASS、浅色+纯白实色 PASS（均不透底）、深色+液态 PASS；浅色+毛玻璃、浅色+液态、深色+毛玻璃 NOT RUN（run 配额）；Reduce Transparency NOT RUN（工具限制）；solidPanel 弹层截图 NOT RUN。

## T3 主题收口（完成）
删 `GlassThemeTokens.swift`、`GlassThemeCenter.swift`、`GlassBackdrop` 定体及专用辅助；App.swift 摘除注入。Swift 内 GlassTheme/GlassTier/GlassBackdrop/glassTheme 残留 0。旧键 `glassTheme` 三键只审计不删除/不清除/不迁移（Final）。

## 用户当前设置
外观 `浅色`、材质 `毛玻璃`（2026-12-15 补测收尾已恢复；补测开局实际是 深色+纯白实色）。

## 工具坑（重要）
`run` 5 次/请求；`shot` 步不算步数但受每请求 12 张图上限。导航链：今天页 [1] 打开侧边栏 → 侧栏 [11] 设置 → `scroll down` → [6]「主题与外观、<当前外观>」→ 外观页。外观页：**[1] 返回设置 tap 无效，用 `back`**；[2] 跟随系统/[3] 浅色/[4] 深色；[8] 液态/[9] 毛玻璃 可见；**纯白实色需先 `scroll down`，滚动后为 [10]**；[7] 文本「当前样张：X · Y」读当前材质。外观三选切换后标签文本不变→run 可能误报 no effect（实际已生效，用设置行尾值确认）。`关闭设置` 在刚 back 的同一 run 里可能被判 no effect。写完非 Swift 资产后 `run` 前置仍需重新 `build` 一次。
