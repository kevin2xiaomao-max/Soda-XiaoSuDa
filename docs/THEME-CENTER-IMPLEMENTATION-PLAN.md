# Soda 小苏打｜主题中心实施方案 v3.4

状态：B0 已结项，B1 未批准。只改文档，Swift 0 改动。

## 1 摘要
外观 system/light/dark，材质 frosted/solid，默认 system+frosted。毛玻璃原生 Material，实色不透明。不整屏模糊，不改壁纸。Reduce Transparency/economy 降 solid。solidPanel/Sidebar 独立实色。入口设置→外观，不改 5×2。

## 3 目标
ThemeCenterStore 持久化 appearance/material，未知值回落 system/frosted。

## 7.1 实现
GlassBackdrop/GlassControlBackground 非 solid 分支按材质选背板：frosted 用 .ultraThinMaterial，solid 用不透明色。旧 .glassEffect 仅回滚基线。

## 7.2 对照
|材质|实现|
|---|---|
|毛玻璃|原生 Material|
|实色|不透明背板|

## 8/11 文件
新增 ThemeCenter.swift、ThemeMaterialView.swift、ThemeCenterSection.swift；修改 App.swift、Glass.swift、ProfileView.swift；冻结 Schema/Repository/AI/WallpaperStore。AppearanceBridge 不需要，B0 已证明根级 preferredColorScheme 可用。

## 12 批次
B0 历史：A1/A2 BLOCKED，A3/B1-B6 PASS 仅 App 强制外观，真实系统深色未验证，已结项。
B1 骨架、B2 材质、B3 外观、B4 入口、B5 例外、B6 验收。每批独立批准。

## 18 未验证
真实系统深色、V4 内存量级、V5 方法体核查、端午槽、冷启动闪色。

## 19 变更
v3.4 2026-12-14 正文清理。
