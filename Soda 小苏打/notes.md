# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp。用户口头称「小账房」，源码无此串；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
`Paper` light `#F7F7F1` / dark `#061A13`；`Radius` 12/24/32。底栏＝唯一原生 TabView。`Brand.color`＝`ThemeAccent.shared.tint`。壁纸库/节日主题已退役（T4）；材质液态/毛玻璃/纯白实色；外观系统/浅/深。

## T0 令牌底座（完成）
`ThemeTokens.swift`：`ThemePalette`、`ThemeSemantic`、`ThemeAppearance`/`ThemeMaterial`/`ThemeSurfaceRole`、`resolved(role:reduceTransparency:)`、`.themeSurface(...)`。`ThemeSettingsStore.shared` 键 `soda.theme.appearance`/`soda.theme.material`/`soda.theme.schemaVersion`（=2）；旧键 `visualQuality` 只读（economy→solid，其余→frosted，Final 前不动）。App.swift 注入 `.preferredColorScheme` + `.environment(\.themeMaterial)` + `WindowAppearanceSync`。

## T1 页面接管（完成）
`PageBackgroundFill` + `.pageBackground()` 是全 App 页面底唯一入口。深色验收 2026-12-15 通过。

## T4 壁纸/节日退役（完成，2026-12-15）
删 Wallpaper*/FestivalTheme 等；新增 `ThemeAccent.swift`；schema 2 `retireLegacyWallpaper` 清旧键与壁纸照片；不碰 `visualQuality` 与自定义强调色。

## T2 三材质（代码完成）
- 角色：keyCard / normalCard / floatingCapsule / listRow。矩阵：liquid→keyCard liquid、normalCard frosted、capsule liquid、listRow solid；frosted→除 listRow 外 frosted；solid→全 solid；降低透明度→全 solid。
- 唯一入口 `.themeSurface`。兼容外壳：`glassCard`、`glassControl`、`cardRow`。
- `solidPanel` 实色面板，阴影固定 0.18 / 26 / 12。

## T3 主题收口（完成，2026-12-15）
- 删 `GlassThemeTokens.swift`（GlassTheme/GlassTier/GlassSpec/GlassThemeResolver/GlassThemeStore/glassTheme 环境值）与 `GlassThemeCenter.swift`（无入口可达）；删 `GlassBackdrop` 定体及专用辅助；App.swift 摘除注入。
- Swift 内 GlassTheme/GlassTier/GlassBackdrop/glassTheme 残留 0（仅历史 GLASS-DESIGN.md 等 md）。
- 旧键 `glassTheme` / `glassTheme.schemaVersion` / `glassTheme.enabled`：只审计不删除、不清除、不迁移（Final 处理）。

## 主题段状态
T0/T1/T3/T4 完成；T2 代码完成，实测：浅色 Frosted PASS（本批截图）、浅色 Liquid PASS（前轮）；浅色 Solid、深色三材质、新组合冷启动保持、Reduce Transparency、solidPanel 弹层截图 = NOT RUN（run 配额）。
Final 保留项：`visualQuality` 只读映射 + `legacyMaterial`；`glassTheme` 三键登记；2-C0 真机人工项；P 段隐私。

## 工具坑
`run` 5 次/请求。设置页需先 `scroll down` + `wait` 再点行；`tap` 的 label 必须与元素标签**完全一致**（"主题与外观、跟随系统"、"纯白实色，不透明卡面：浅色纯白，深色中性近黑；列表行只用这一档。"），否则会命中同名分区标题而 no effect。
