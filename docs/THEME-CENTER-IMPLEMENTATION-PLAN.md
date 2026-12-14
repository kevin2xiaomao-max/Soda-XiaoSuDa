# Soda 小苏打｜全局主题中心实施方案

> 状态：方案文档，未实施。等待用户确认后从 B0 开始。
> 基线：2026-12-14 07:16 源码包 644f64dd，仓库 HEAD b424e80。
> 依据：《Soda 小苏打 · 全局主题中心实施前审计》+ 本轮源码核查。

## 已确认决策

- D1 入口：设置 → 外观二级页，不加一级入口，不改 5×2 布局，复用壁纸入口。
- D2 降级优先级：降低透明度 → 实色；VisualQuality economy → 实色；其他 → 用户材质。设置页显示实际生效状态与降级原因。
- D3 例外：solidPanel、SidebarView 继续实色，主题中心说明为有意保留。

## 目标

材质 Frosted(Material) / Gaussian(UIVisualEffectView+UIBlurEffect) / Liquid(.glassEffect)；外观 System/Light/Dark。默认 .liquid/.system，升级视觉不变。

## 文件范围

新增 ThemeCenter.swift、ThemeMaterialView.swift、ThemeCenterSection.swift；AppearanceBridge.swift 仅 B0 证明需要时新增。
修改 App.swift、Glass.swift（GlassBackdrop/GlassControlBackground 两收敛点）、ProfileView.swift。
B5 才处理 TodoProgressCard、WorkbenchBusinessHero 自绘渐变。

## 冻结

SwiftData Schema、Repository、AI 链、WallpaperStore 键/迁移、ThemeAccent、FestivalTheme/Store、WallpaperKind.rawValue 与色板顺序、备份 JSON、TabView/mountedTabs、侧栏手势、safeAreaInset 62、壁纸/节日/照片功能。

## 红线

卡级预览；不新增整屏壁纸层/compositingGroup；不用 .id(material) 重建；不整页包裹；轻量淡变；Reduce Motion 降级；不用 .blur() 冒充高斯；不用私有 CAFilter；三材质可辨认。Intro/Guide/Clock/Share/TabView/solidPanel/Sidebar 保持独立。

## 批次

- B0 验证：preferredColorScheme 驱动动态 UIColor；壁纸试铺浅深；UIBlurEffect 与 Material 差异。forcedLightScheme 用后恢复 nil。不通过不进 B1。
- B1 骨架：状态注入，默认 liquid/system，重启保持，A/B 无差异，无新 UI。
- B2 三材质：只改 Glass 两收敛点，布局不变，降级正确。
- B3 外观三态：冷启动保持，Paper/Ink/Sidebar/scrim/WallpaperPlate 响应，固定外观页不变。
- B4 设置入口：预览/应用/持久化，VoiceOver，最大字号不裁切。
- B5 例外补齐：仅两处自绘渐变。
- B6 性能无障碍：-perf 口径，三材质差异，滚动，Reduce Transparency/Motion，economy，无整屏层，无冷启动回归。

## 待验证（不得写成已完成）

1. Git 工作区：本轮实查干净（git status 无输出），HEAD b424e80。
2. PageBandBackground 重复整屏绘制：Theme.swift:206 定义，Theme.swift:164、PageHeader.swift:53、ReadingViews.swift:1026/1038 调用，是否重复整屏待逐行核实。
3. FestivalThemeStore：FestivalTheme.swift:227 定义，BriefSync.swift:36-40 reconcile/refreshAuto/syncAccent，54 refreshAuto。
4. iOS 27 UIBlurEffect 观感：B0 实测。
5. 动态 UIColor 与 preferredColorScheme：B0 实测。Perf.forcedLightScheme 在 Perf.swift:73，现 nil。

## 证据分级

源码逐行核对：上列行号。项目笔记口径：审计报告其余结论。尚待实测：B0 三项。实施后验收：B1-B6 标准。
