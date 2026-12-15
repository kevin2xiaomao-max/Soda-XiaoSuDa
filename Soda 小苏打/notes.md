# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp。用户口头称「小账房」，源码无此串；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
`Paper` light `#F7F7F1` / dark `#061A13`；`Radius` 12/24/32。底栏＝唯一原生 TabView。`Brand.color`＝`ThemeAccent.shared.tint`。壁纸库/节日主题已退役（T4）；材质液态/毛玻璃/纯白实色；外观系统/浅/深。

## T0 令牌底座（完成）
`ThemeTokens.swift`：`ThemePalette`（bg #FFFFFF/#0B0F0E，surface #FFFFFF/#161B19）、`ThemeSemantic`、`ThemeAppearance`/`ThemeMaterial`/`ThemeSurfaceRole`、`resolved(role:reduceTransparency:)`、`.themeSurface(shape, role:, material:, tint:, interactive:)`。`ThemeSettingsStore.shared` 键 `soda.theme.appearance`/`soda.theme.material`/`soda.theme.schemaVersion`（=2）；旧键 `visualQuality` 只读（economy→solid，其余→frosted，Final 前不动）。App.swift 注入 `.preferredColorScheme` + `.environment(\.themeMaterial)` + `WindowAppearanceSync`。

## T1 页面接管（完成）
`PageBackgroundFill` + `.pageBackground()` 是全 App 页面底唯一入口。ProfileView 外观页只留外观三选+材质三选。深色验收 2026-12-15 通过。

## T4 壁纸/节日退役（完成，2026-12-15）
删 Wallpaper*/FestivalTheme 等；新增 `ThemeAccent.swift`；schema 2 `retireLegacyWallpaper` 清旧键与壁纸照片；不碰 `visualQuality` 与自定义强调色。

## T2 三材质落地（本批代码完成，2026-12-15）
- `ThemeSurfaceRole` 新增 `normalCard`；`ThemeSurfaceReason` 新增 `.normalCard`。矩阵：liquid→keyCard liquid / normalCard frosted / capsule liquid / listRow solid；frosted→除 listRow 外 frosted；solid→全 solid；降低透明度→全 solid。
- 唯一入口 `.themeSurface`。兼容外壳（内部只调它）：`glassCard`（strong→keyCard，light→normalCard，保留 `Perf.noteGlassCard()`）、`glassControl`/`GlassControlBackground`（role .floatingCapsule，传 tint/interactive）、`cardRow`（role .listRow，永远实色）。直接迁移：`heroCard`(.keyCard)、`liquidCard`、`BentoStatCard`、`IslandToast`(.floatingCapsule)。
- 有意未迁移：`solidPanel` 保持实色安全面板；`TodoProgressCard` 深墨绿主卡；`GlassThemeCenterView` 不可达预览仍用 `GlassBackdrop`（页面调用为 0）。
- 测试中通过 UI 把材质从「液态」改为「毛玻璃」（现存储 frosted）。
- 未实测：六组合其余格、Reduce Transparency、冷启动保持、真机项。T3 主题中心收口未做。

## 底栏「＋」（禁改）
`Tab(value: .newEntry, role: .prominent)`；`plusGlyph=21` 封顶 26；闭合态胶囊 21..284、＋ (292,729,62×62)。

## Muse 侧栏（2-C0）
rati=0.78、endScale=0.92、overlap=10；375→侧栏 292.5、L=282.5。2-C0 真机人工尾项留 Final。

## 工具坑
`run` 5 次/请求、tap 必带 id、列表截断；不能拖动/切系统外观；grep 带 `file` 或多词「|」常返回空。导航链：今天页 [1] 打开侧边栏 → 侧栏 [11] 设置 → 设置 [10] 主题与外观 → 外观页 [8] 液态 / [9] 毛玻璃。

## Perf（本批清理）
删壁纸专用钩子：`PerfStage.wallpaper`、`forcedWallpaper`/`forcedWallNoGroup`/`forcedLightScheme`、`noteWallpaperSize`/`noteWallpaperContext`/`wallSizeText`(+4 私有)、`abWallpaper`/`abWallNoGroup`/`plateOnlyWallpaper`/`wallNoGroup`、`PerfRecorder.noteContext`+`contextLine`、`[perf][CTX]` 文案。Perf.swift 700→592 行，Swift 内 0 残留；保留 forcedPerf/forcedGlass/abGlass/solidGlass 与全部采样、总结工具。
