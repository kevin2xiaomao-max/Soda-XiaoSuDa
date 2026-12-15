# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文。@main ShopkeeperApp。118 .swift。

## 验收基线（2026-12-16）
- 任务书原 Final 基线 cd8477e0；报告口径当前基线 a3889468（118 Swift，修复前 0 改动）。无 git/shell：完整 SHA/提交关系仍 NOT RUN；未静默换基线。
- B-1 已定点修复并真机复验 PASS：唯一改动 ProfileView.swift（页内 resolvedThemeScheme + 显式 palette 文字/行底/样张/accent + SettingsDetailShell 仅外观页跟随；App.swift 已恢复原样）。build PASS。
- 首版 App 根 ThemeRoot 方案已被第一轮 R4/R5 证伪并移除（浅色切换白底深卡）。
- 真机复验（第二轮 V1–V5，5/5 run）：V1 浅色冷启动外观页正确；V2 浅→深立即整页深色；V3 深色冷启动+返回设置行值「深色」；V4 深色→跟随系统立即浅色；V5 跟随系统→浅色立即浅色，收尾今天页浅色+毛玻璃（原状态恢复）。全程未清空/未恢复/未载入示例/未导出写文件。
- 当前设备：浅色+毛玻璃，隐藏收款金额=开（本轮未改），演示数据 8客/15账/8待办/6配送/6备忘/1规则未动。
- 报告资产：B1-FIX-REPORT.md（修复前后截图判读、矩阵、未解决项）。

## 剩余 NOT RUN（不得升级）
四 Tab/加号点击与侧栏高亮截图；AI 四入口确认写入；备忘/客户/配送/工具页面；金额隐藏；JSON 往返 UI；清空与真实提醒；-p4-tests 自检；真机通知中心/分享面板/文件选择器/拖滑块/真实旧备份/磁盘失败；SHA/CI。数据安全项须专用测试数据。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13；ThemePalette 浅 bg#FFFFFF/深 #0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。骨架 375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 只显后4位。

## 已知实现
PresentationGate + `.presentationBlocker`；finishIntro 幂等写 seenVersion；AppShell.clearRecentSidebarEntry() 切 Tab 清高亮。P4 备份 v6、Customer.uid 回填、apply/wipe 事务、位精确比较、提醒/剪贴板/CSV 后端接口与隔离桩、自检 `-p4-tests`（历史真机 25/25 PASS + 3 NOT RUN，本轮未复跑）。

## 工具坑
每请求 5 次 run；先 build；每 run ≤8 步、wait ≤2000；tap 需 id+完整label；元素表上限≈44 项，Tab 条/加号不入表；弹层/键盘常导致元素表不完整；sidebar 打开后需 wait；设置滚动后必须 wait 600–700ms 再 tap；全屏 cover 用 `back` 关闭需 wait；`scroll` 后元素 id 会重排，需以最新表为准。
设置导航：侧边栏 [12] 设置；设置页滚后 [4]「主题与外观、<当前外观>」；外观页 [17] 跟随系统 [18] 浅色 [19] 深色 [23] 液态 [24] 毛玻璃 [16] 返回设置。
