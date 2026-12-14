# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp。用户口头称「小账房」，源码无此串；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
`Paper` light `#F7F7F1` / dark `#061A13`；`Radius` 12/24/32。底栏＝唯一原生 TabView。`Brand.color`＝`ThemeAccent.shared.tint`（@Observable）。正式决策：壁纸库/节日主题整体退役（T4 删）；材质液态/毛玻璃/纯白实色；外观系统/浅/深。

## T0 主题令牌底座（已完成）
- 新文件 `ThemeTokens.swift`：`ThemePalette`（light/dark/current：bg #FFFFFF/#0B0F0E，surface #FFFFFF/#161B19，stroke/shadow/textPrimary/textSecondary/separator）；`ThemeSemantic`（brand #146B52/#2FBF71，warning 橙 #B45309/#FFA24D，danger #B42318/#FF6B61，amount #1B211E/#E9EFEB，固定不随材质）；`ThemeAppearance`(system/light/dark)；`ThemeMaterial`(liquid/frosted/solid)；`ThemeSurfaceRole`(keyCard/floatingCapsule/listRow)；`resolved(role:reduceTransparency:)`（reduceTransparency→solid 可查原因，listRow→solid）；`.themeSurface(shape, role:, material:)` 唯一实现（liquid=Glass.regular，frosted=.regularMaterial，solid=palette.surface）。旧令牌全部保留未改数值。
- `ThemeSettingsStore.shared`：新键 `soda.theme.appearance` / `soda.theme.material` / `soda.theme.schemaVersion`(=1)。旧键 `visualQuality` 只读不写：economy→solid，其余/缺失→frosted。
- App.swift：`.preferredColorScheme(theme.appearance.colorScheme)`（system=nil）+ `.environment(\.themeMaterial, theme.material)`。
- ProfileView `AppearanceSettingsPage`：外观三选+材质三选（小样张+卡级样张，不整屏）；旧壁纸入口留在同页下方（T1 摘）。设置首页未改（仍显示壁纸名）。页面暂不引用新令牌。
- 2026-12-15 验证：build 成功；run 5/5，首页/设置首页截图与改前一致；材质毛玻璃→液态即时变化截图确认。未跑：深色外观切换截图、冷启动保持实机复验（配额用尽）。设备现持久化 material=liquid、appearance=system。

## 底栏「＋」（第一批，禁改）
`Tab(value: .newEntry, role: .prominent)`；`plusGlyph=21` 封顶 26；闭合态胶囊 21..284、＋ (292,729,62×62)。

## 第二批 Muse 侧栏（2-C0 骨架已实施）
- 几何：rati=0.78、endScale=0.92、overlap=10；375→侧栏 292.5、L=282.5、offsetX=267.5。
- 层级（ContentView 根 ZStack）：WallpaperPlate → Paper.background(opacity=reveal) → sidebarStage(z0) → homeCard(z1) → cardDismissStrip(z2) → 回执(3) → BriefSync → IslandToast(4)。
- sidebarStage 沉底固定；`.allowsHitTesting(reveal>0.999)`。cardDismissStrip＝Button(Color.clear) x≥282.5 宽 92.5（点=closeSidebar，simultaneousGesture closeDrag）。
- `MuseCardSurface` 把页面 padding 进整窗 375×812 卡 → 上下留白 32.5。底栏打开态：胶囊可见 93.3pt，整条 UITabBar 112.6pt；TabBarCardSync 非恒等时关 UITabBar 交互。实测开→点条带关闭 PASS、开→点设置行 PASS。临时诊断已清零。

## 工具坑
`run` 5 次/请求、steps ≤8、tap 必带 id、元素列表约 51 条截断；不能拖动、不能切系统外观；BriefSync 冷启动 3s；无源码打包导出工具。edit_file 的 old_text 多行需 \n 转义（不能裸换行）。

## 待办
①T1：页面接管新令牌/背景、摘旧壁纸入口、深色验收 ②T4：删壁纸/节日 ③旧 visualQuality 键清理时机 ④2-C0 真机人工项（深色打开态截图、开合录屏、手势跟手、Reduce Motion、安全区）