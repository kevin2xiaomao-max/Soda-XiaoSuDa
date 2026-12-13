# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入，AI 确认卡。主屏名 `Soda 小苏打`，@main 仍是 ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。50ms 原始表与方差写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
显示名唯一来源 `Soda.swift`；深色统一深墨绿；无金色。`Paper.darkBaseRGB=0x061A13`/`light=0xF7F7F1`。
底栏＝系统 TabView + tint(Brand.color)；`mountedTabs` 懒建；`.safeAreaInset(.bottom,62)`；＋圆钮 52；侧边栏平铺 zIndex。
**App 完全跟随系统明暗**：无 appearance 开关、无 preferredColorScheme 根级、无 overrideUserInterfaceStyle；`WallpaperStore` 只按 scheme 分「浅/深」两个壁纸槽。→ 测浅色必须让手机处于浅色模式。屏幕 375×812pt @3x = 1125×2436px ⇒ 1 层整屏 RGBA8 = **10.45MB**（3C 的 12.1MB 是错屏幕）。

## Perf.swift（3D-2 后）
`-perf`；phys_footprint；单定时器。T0–T8／1Hz（12s、10s steady）／窗口 50ms（HOME 1.5s、SIDEBAR 2s）。
开关：glass、wallpaper、wall-nogroup；`forcedLightScheme`（未接线，nil）。
`[perf][CTX]`（T7+总结各一次）：scheme/light/kind/halo/photo/reduceTransparency/blend/group/px。
**新增 `Perf.noteWallpaperSize`**：`[perf][SIZE]` 真实点尺寸×scale→px 与「1 层 RGBA8」MB；取运行中最大面积；11.2s 复述一行防截断。调用点在 `WallpaperBackground` 的 GeometryReader（onAppear + onChange)。
`Perf.forcedPerf/forcedGlass/forcedWallpaper/forcedWallNoGroup` 交付全 nil。

## WallpaperBackground.swift
`WallpaperSurface`：`.modifier(WallpaperIsolation(active:))`（条件版 compositingGroup）；`hasBlend`=greenLift(深色&&!降透&&非照片&&!halo) || sheen(有spec && !halo)；`isolationActive`＝flag&&!hasBlend 才不加。
**关键推论：dawn 属「有 spec 且非 halo」→ hasBlend=true → wall-nogroup 在 dawn 上恒不生效（G≡C0 同路径）**。只有 halo／photo／降透明 才会被跳过。

## 实测
### 3D-1 深色 glowInk（halo=true, blend=false, group=true）C0×3，G×2
C0 64.92/64.44/64.28（均 64.55 σ0.27）base 49.08 steady 36.05；G 63.72/65.08（均 64.40）steady 35.67 → Δ −0.15MB＝噪声。
**该分支整屏 group 不花钱。** 5/5 次 +1.0–1.2s 掉 −20MB 到 36.0（低于开窗基准）→ 首页爆发是纯瞬时。
### 3D-2 浅色 dawn（halo=false, blend=true, group=true）C0×3
base 48.35/48.44/48.19（均 48.33）；**peak 103.61/103.50/105.03（均 104.05 σ0.70）**；Δ窗口 55.72；1.35s 53.79；steady 51.24。
M3→M5：+42.28/+42.28/+38.85（均 **+41.14**）；深色同段仅 +1.00 → **差 40.1MB**。
**结论：3B 的 104.28 就是浅色 dawn，本批 104.05 复现（+0.23，σ 内）。42MB 只在「有 blend 的 dawn 路径」出现，halo 路径没有。**
41.14/10.45 ≈ **3.94 层整屏**（深色 0.10 层）。group 两组都在场→不是 group 本身；嫌疑＝sheen plusLighter 与/或 MeshGradient，或「group×blend 交互」。
steady 差 +15.19、1.35s 差 +17.19、base 差 −0.75。

## 工具坑
`grep` 用于取精确行内容（大文件 read_file 只回行数不回内容）；`run` ≤5 次/请求、不能传参、只回最后 40 行；截图抬高内存；`edit_file` 必须带 replace_all；**perf 只在 forcedPerf=true 时输出**。

## 待办（等批准，不自动开始）
下一实验优先级：①`sheen off` ②`dawn 强制去 group（绕过 hasBlend）` ③合并 halo 四层同心光晕 ④页眉带整屏重绘 ⑤Mem oPageView 同页两张 ⑥多 Tab。
遗留：5.2s 尖峰、load() 二次整表 fetch、400 天农历扫描、D.2 动画、侧边栏/小工具浅色截图、＋圆钮遮挡、TabBarHider、AppRouter、Money.formatter、M3 重复标签、M1 被截。
