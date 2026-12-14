# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 仍是 ShopkeeperApp。用户口头称「小账房」，源码无此串；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
`Paper` light `#F7F7F1` / dark `#061A13`；`Radius` 12/24/32。底栏＝系统 TabView；`.safeAreaInset(.bottom,62)`。
**App 完全跟随系统明暗**：无根级 preferredColorScheme（仅 `Wallpaper.swift:85`、`Clock.swift:570` 页面内）。

## Theme Center（已实现，B1–B6 落地）
新文件：`GlassThemeTokens.swift`（GlassTheme off/atmos、GlassTier T1–T4、GlassSpec、GlassThemeResolver 纯函数、GlassThemeStore、`\.glassTheme` 环境值）、`GlassThemeCenter.swift`（设置→视觉效果→主题中心，含 T1–T4 实时样张）。
键：`glassTheme`(String off) / `glassTheme.schemaVersion`(Int 1) / `glassTheme.enabled`(Bool false)。既有 7 键未动。
接线：`GlassBackdrop` 按 spec 分三路（solid / atmos / legacy 原样）；`GlassControlBackground` 走 T1；`SolidPanelModifier` 用 T4 阴影深度；`cardRow`/`glassCard` 签名未变；App 根注入环境值。
四级 D1–D6：浅 alpha 0.30/0.42/0.55/0.72、深 0.26/0.38/0.52/0.70；Material 仅 T3/T4（浅 T3 ultraThin、T4 regular；深 T3 thin、T4 regular）；lite 档清 Material；economy/降低透明度→实色 Paper.card。

## A1 审计（已修）
`FestivalTheme.apply`：套节日先 `saveSnapshotIfNeeded`（`festival.snapshot` 新键存两槽+强调色），结束时 `restoreUserChoice` 用新 API `WallpaperStore.restoreKind(_:for:)` 还原（含照片）；无快照的旧数据只收还在节日上的槽；`patchSnapshotAfterManualPick` 让用户手动选择永远优先。`glassTheme` 不被节日路径触碰。

## 验证状态
已实测：默认 off 冷启动、切 完整 档、主题中心 UI（off 态）、atmos 浅色首页截图、`[glass] effective=atmos` 冷启动日志（持久化读回）。
未实测：深色表（本环境无法切系统外观）、Reduce Transparency/Motion、lite/economy 降级截图、五背景矩阵、Instruments 性能。全部标 NOT RUN。
**工具坑**：`run` 5 次/请求；fullScreenCover 上的 tap 常被判 "no effect"/stale（实际已生效）；steps 必填 label；截图 ≤3/次。

## 环境限制
**无 Git 工具** → 无法 commit、无法给 SHA。**github.com 被拦** → 未读 Google 原文。

## 待办
①深色↔浅色实测 ②五背景 × 双模式矩阵 ③Reduce Transparency/Motion ④性能 Instruments ⑤侧栏 atmos 层级（现自绘未接）⑥Sheet `presentationBackground` 逐项评估。
遗留：浅色 dawn +42MB、load() 二次 fetch、400 天农历、＋圆钮遮挡、TabBarHider、外观显示「端午」（A1 快照已修但历史脏值未清）。
