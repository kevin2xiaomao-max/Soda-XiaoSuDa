# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp。用户口头称「小账房」，源码无此串；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
`Paper` light `#F7F7F1` / dark `#061A13`；`Radius` 12/24/32。底栏＝唯一原生 TabView。`Brand.color`＝`ThemeAccent.shared.tint`（@Observable）。决策：壁纸库/节日主题退役（T4 已删）；材质液态/毛玻璃/纯白实色；外观系统/浅/深。

## T0 令牌底座（完成）
- `ThemeTokens.swift`：`ThemePalette`（light/dark/current：bg #FFFFFF/#0B0F0E，surface #FFFFFF/#161B19，stroke/shadow/textPrimary/textSecondary/separator）；`ThemeSemantic`（brand #146B52/#2FBF71，warning 橙 #B45309/#FFA24D，danger #B42318/#FF6B61，amount #1B211E/#E9EFEB）；`ThemeAppearance`/`ThemeMaterial`/`ThemeSurfaceRole`；`resolved(role:reduceTransparency:)`；`.themeSurface(shape, role:, material:)`（liquid=Glass.regular，frosted=.regularMaterial，solid=palette.surface）。
- `ThemeSettingsStore.shared`：键 `soda.theme.appearance` / `soda.theme.material` / `soda.theme.schemaVersion`（**现为 2**）。旧键 `visualQuality` 只读不写：economy→solid，其余/缺失→frosted。
- App.swift：根上 `.preferredColorScheme(theme.appearance.colorScheme)` + `.environment(\.themeMaterial, …)` + `WindowAppearanceSync`（Sheet/全屏弹窗同窗口 trait 同步）。

## T1 页面接管（完成）
- `PageBackgroundFill` + `.pageBackground()` 是全 App 页面底唯一入口；`paperBackground()` 走它。
- ProfileView：设置首页行尾显示外观；`AppearanceSettingsPage` 只留外观三选+材质三选（小样张+卡级样张），壁纸入口已摘。
- `PageBand` 只剩 `.plate`（默认）与 `.none`（TodayHeader）；`.wallpaper` 已删。
- 深色验收 2026-12-15：Today/设置/外观页深色正常（设备深色，已存 appearance=深色、material=liquid）。

## T4 壁纸/节日退役（完成，2026-12-15）
- 删：Wallpaper.swift / WallpaperPalette.swift / WallpaperRenderer.swift / WallpaperStore.swift / WallpaperBackground.swift / FestivalTheme.swift。
- 新增 `ThemeAccent.swift`：只剩品牌绿 + ColorTool 自定义强调色（`accent.customLight/Dark`）。
- BriefSync 去掉 FestivalThemeStore 三个调用；GuideView 外观页文案改为新主题说明，`HaloBackdrop` 自带颜色工具；GlassThemeCenter 状态卡改为 外观/材质；ColorTool 文案去壁纸。
- `ThemeSettingsStore` schema 2 迁移 `retireLegacyWallpaper`：删旧键 `wallpaper.kind.light/dark`、`wallpaper.paletteVersion`、`festival.follow/applied/snapshot`、`accent.festivalTheme/version`，删 App Support 下 `wallpaper-light.jpg`、`wallpaper-dark.jpg`；**不碰** `visualQuality` 与自定义强调色键。
- 保留：`Perf.swift` 壁纸采样钩子；`ToolFestival` 与节日主题无关。

## 底栏「＋」（禁改）
`Tab(value: .newEntry, role: .prominent)`；`plusGlyph=21` 封顶 26；闭合态胶囊 21..284、＋ (292,729,62×62)。

## Muse 侧栏（2-C0）
rati=0.78、endScale=0.92、overlap=10；375→侧栏 292.5、L=282.5。层级：PageBackground×2 → sidebarStage(z0) → homeCard(z1) → cardDismissStrip(z2, x≥282.5 宽 92.5) → 回执(3) → BriefSync → IslandToast(4)。sidebarStage 沉底固定、`.allowsHitTesting(reveal>0.999)`；`MuseCardSurface` 整窗 375×812 卡；TabBarCardSync 非恒等时关 UITabBar 交互。

## 工具坑
`run` 5 次/请求、steps ≤8、tap 必带 id、元素列表约 51 条截断；不能拖动/切系统外观；BriefSync 冷启动 3s；截图常带转场中间帧；grep 带 `file` 或多词「|」有时返回空，改单词 pattern。

## 待办
①旧 `visualQuality` 键与 Perf 壁纸钩子清理 ②2-C0 真机人工项（深色打开态、开合录屏、手势跟手、Reduce Motion、安全区）。
