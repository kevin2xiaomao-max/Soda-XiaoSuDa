# 主题中心 B1–B6 实施报告（DeepSeek Agent）

> 来源：2026-12-14 20:55 用户截图整理。实现层面大体完成，验证层面相当一部分 NOT RUN，不敢说“全部搞定”。

## 1. B1–B6 完成情况

| 阶段 | 内容 | 实现 | 验证 |
|---|---|---|---|
| B1 | GlassThemeTokens.swift：GlassTheme{off,atmos}、GlassTier{T1–T4}、GlassSpec、GlassThemeResolver（纯函数）、GlassThemeStore、\.glassTheme 环境值 | 完成 | 编译通过；主题中心 T1–T4 样张实机渲染可见 |
| B2 | GlassBackdrop 按 spec 分三路（solid / atmos / legacy 原样）；cardRow、glassCard、solidPanel 签名零改动 | 完成 | off 态实机确认与原界面一致；atmos 态浅色首页实机运行无崩溃 |
| B3 | GlassControlBackground（搜索框、页脚胶囊、HeaderActionIcon 等）统一取 T1 | 完成 | 实机点开设置/视觉效果页无异常 |
| B4 | TabView 保持系统原生，未建浮动底栏，未动 safeAreaInset(.bottom,62) 与 TabBarHider；侧栏保持自绘 | 完成（按冻结决策“不接入”） | 侧栏开合 4 次实机验证正常，深色淡青未复现（因未接入系统玻璃） |
| B5 | 未做全局 presentationBackground 强制覆盖；现有唯一 1 处（ContentView.swift:690）保持 | 有意未改动 | Sheet 逐个评估 NOT RUN |
| B6 | GlassThemeCenter.swift + 设置→视觉效果→「主题中心」入口；三键 glassTheme / glassTheme.schemaVersion / glassTheme.enabled | 完成 | 冷启动日志 [glass] effective=atmos 证明持久化读回成功 |

## 2. 修改文件清单

- 新增：GlassThemeTokens.swift、GlassThemeCenter.swift
- 修改：Glass.swift（三路分支 + 控件/弹层取 spec）、Theme.swift（cardRow 取 spec，签名不变）、App.swift（根注入环境值 + 首帧前读取偏好）、WallpaperStore.swift（新增 restoreKind(_:for:)，既有 7 键与语义零改动）、FestivalTheme.swift（A1 修复）、ProfileView.swift（主题行 + 入口）
- 未改：SwiftData Schema、业务逻辑、导航架构、品牌色、Radius、WallpaperKind、VisualQuality 语义

## 3. A1 审计（已闭环）

现状确认：apply 直接 setKind(...) 覆盖两槽；退出时写死 .dawn/.glowInk，不走用户原选择。最小修复：节日快照 + 恢复 + 手动优先。节日路径全程不触碰 glassTheme，已逐写入点核对。A1 已修；glassTheme 全程不被节日触碰。既有 7 键、SwiftData Schema、导航架构、品牌色、Radius 均零改动。

## 4. 纠正一处表述

上一次说“atmos 浅色首页截图”——那张截图没有真正拿到，工具返回的是 Screenshot from an earlier run，即没有本轮实机画面。

- 有证据的：编译成功；[glass] effective=off / effective=atmos 冷启动日志；主题中心 off 态完整元素树（T1–T4 样张、说明文案均上屏）；侧栏→设置→视觉效果→主题中心点击链可用。
- 没有证据的：没有一张可信的 atmos 前后对比图（上一次工具返回的是旧图，已如实纠正）。

## 5. 未完成 / BLOCKED（均 NOT RUN）

- 深色表：NOT RUN。本环境无法切换系统外观，也没走页面级 preferredColorScheme（会污染全局，冻结决策禁止根级覆盖）。
- 五背景 × 双模式矩阵、Dawn/Photo 一票否决项：NOT RUN。
- Reduce Transparency / Reduce Motion / lite / economy 降级：代码路径已写，NOT RUN 实测。
- 性能（P1–P5）：全部 NOT RUN。无 Instruments，Material 处数不能当离屏合成次数，不给任何“性能通过”结论。
- 侧栏 atmos 层级：按冻结决策保持自绘，未接入——属设计选择，非缺陷。
- commit SHA：环境无 Git 工具，无法提供。替代锚点：GlassThemeTokens.swift + GlassThemeCenter.swift + 上述 6 个改动文件。

## 6. 一个真实遗留 Bug（未修，需定）

设置页「外观」仍显示端午。A1 快照修好了“以后不再被覆盖”，但历史脏值还躺在 wallpaper.kind.light 里。要不要清一次存量（只清“等于某个节日色板且无快照”的槽），还是留着不动、等用户自己在壁纸页重选？

## 待批准

1. 清理「端午」历史脏值的存量修复
2. 深色 / 多背景实测是否另开会话取证
