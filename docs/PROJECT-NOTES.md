# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入，AI 确认卡。主屏名 `Soda 小苏打`，@main 仍是 ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。50ms 原始表与方差写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
显示名唯一来源 `Soda.swift`；深色统一深墨绿；无金色。`Paper.darkBaseRGB=0x061A13`/`light=0xF7F7F1`，`Paper.backgroundUIColor` 动态色。
底栏＝系统 TabView；`mountedTabs` 懒建；`.safeAreaInset(.bottom,62)`；＋圆钮 52；侧栏平铺 zIndex。
**App 完全跟随系统明暗**：无 appearance 开关、无根级 preferredColorScheme、无 overrideUserInterfaceStyle。全工程 `preferredColorScheme` 仅 `Wallpaper.swift:85`、`Clock.swift:570`。屏幕 375×812pt @3x ⇒ 1 层整屏 RGBA8 = 10.45MB。

## 外观覆盖机制（实测）
`.preferredColorScheme` 写在 **hosting rootVC.overrideUserInterfaceStyle**，**UIWindow override 恒 U**；`nil` 时回 unspecified（真清除）。
**存在「UIKit 已 D、@Environment(\.colorScheme) 仍 L」的瞬间**（S0 采样实证）→ 将来查冷启动闪色值得盯这里。

## B0 补充验证最终结论（报告 `B0-SUPPLEMENT-FINAL.md`）
A1 反向外观 **BLOCKED**；A2 冷启动首帧 **BLOCKED**（无录屏/逐帧，截图最早 t≥2s，开屏 1.5s 交班）。
A3 壁纸入口 **PASS**；B1 System→Dark **PASS**；B2 Dark→Light **PASS**；B3 →System **PASS**；B4 根级Dark进壁纸页 **PASS**；B5 页面内 editing 覆盖整页 **PASS**；B6 退出恢复 **PASS**（本轮补测）。
B6 证据：`top(d=2)=L topOvc=L`（页内浅色）→ 关闭后 `top(d=1)=D topOvc=D`，根 `vcOvc=D` 全程不变；外观页/今天页截图均深色。
**B1–B6 都是「App 强制外观」，真实系统深色跟随未验证（设备恒浅色）。**
源码净改动 0，无探针；`App.swift` 29–34 行与原版一致；清理后 Build succeeded。

## 待排查（暂缓）
壁纸页「浅色」槽显示 **端午**（更早记录为 墨绿光晕 moss）；自动跟节日=0，未改 WallpaperStore/存储键。原因未查。

## 导航 a11y id 链（run 用，深色态）
今天[2]打开侧边栏 → 侧栏[14]设置 → **不要等**，立刻 设置[15]「外观，墨绿光」（等 2s 余额刷新会把 id 挪成 14）→ wait 900 → 外观[2]壁纸 → 壁纸页[1]关闭壁纸/[3]浅色/[4]深色。
侧栏：3 工作台/4 阅读/5 功能介绍/6 备忘/7 客户簿/8 外卖配送/9 小工具/10 晨报播报/12 CSV/13 JSON/14 设置/15 搜索/16 记一笔。

## 工具坑
`run` 5 次/请求；steps ≤8，导航吃 5，末端动作只能 1 个 + 结尾 1 个 wait；`tap` 回报「no effect」多为列表滞后一帧（看截图，别重试）；截图 ≤3 张/次。
大文件 `read_file` 只回行数 → 用 `grep_files` + regex `^` 取前 40 行原文。`grep_files` 给 file 参数有时返回 0 命中，改用全工程 grep。

## 待办（等批准，不自动开始）
①真实系统深色跟随（需人工切设备）②端午异常 ③冷启动帧证据 ④B1/Theme Center 未授权。
遗留：浅色 dawn +42MB（sheen/group 交互）、5.2s 尖峰、load() 二次 fetch、400 天农历、＋圆钮遮挡、TabBarHider、Money.formatter。
