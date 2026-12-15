# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
旧 Paper 浅#F7F7F1/深#061A13 只读；新 ThemePalette 浅bg #FFFFFF/深#0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface`：liquid→keyCard liquid/normalCard frosted/floatingCapsule liquid/listRow solid；frosted→除listRow全frosted；solid→全solid；降透明度→全solid。
冻结骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10、卡左缘≈282.5；Spring 0.42/0.86。侧栏底=PageBackgroundFill不套玻璃；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 在 AIKeychain 只显后4位。

## V1 Today（已验收）/ V2 经营（待复审）
V1：Hero+Agenda 两焦点卡；周条去玻璃 dayHeight50/barHeight20；报告 Today-V1-REPORT.md。
V2：四层（月份+总览→核心功能→经营管理→账务管理）；报告 Business-V2-REPORT.md；趋势去玻璃不做。

## V3 待办（待复审）
只改 TodoListView.swift 711→838 行 + TodoProgressCard.swift（compact 档）；分组 逾期→今天→明天→以后→未安排→已完成(折叠)；Calendar 日差判档+零点刷新；报告 assets/Todo-V3-REPORT.md。

## V4 日历（本批实施，待复审）
- 基线 1af0f55a；只改 `CalendarView.swift` 416→503 行（+87）；Swift 113 不变；报告 assets/Calendar-V4-REPORT.md。
- 月历=首屏第一焦点：每格 日号15pt + 农历小字9pt（节气/节日品牌绿 semibold；初一写月名 冬月/腊月）+ 4pt 待办点（选中反白）；格高44/间距2；月历行 insets(4,32,4,32)。
- 今天=品牌绿1.5圈+绿粗体日号；选中=墨块反白；同时成立→绿圈 padding(-2.5) 到块外；点=待办标记。
- 农历按月缓存 `@State labels:[Date:DayLabel]`（onAppear/onChange(anchor)），只调 Almanac.termName/lunarInfo，算法未动；节日口径 春节/中秋/国庆（同 FestivalMath）。
- 选中日事项在月历之后；emptyCard(title:message:) 简洁空态（整页空/选中日空）；月份空→sectionNote；summaryText 空→「没有安排」；选中日标题带农历「12月15日 · 周二 · 冬月初七 · 1 件 · 已做 1」。
- 保留：shift 换月（选中跟到新月1号）、回到今天、点日选中、语音、勾选、左滑删+撤销、长按菜单、TodoEditor。
- 实测 PASS：Build（CalendarView 零警告）、月份切换、跨月选中、回到今天、今天与选中同时成立、标记准确、完成后刷新、选中日空态、侧栏零回归、恢复毛玻璃（run 5/5 满）。
- NOT RUN：深色/液态/实色截图、毛玻璃下日历页独立截图、整页0条空态、农历节日实测、语音/编辑/删除、超大字号、跨午夜刷今天、SHA-256。

## 当前设置
设备/App＝浅色＋**毛玻璃**（V4 第5次 run 从「液态」切回；之前 notes 记错）；金额隐藏关。测试数据：待办1条「给老周回电话」12月15日 已完成；账本2笔/预算¥5,000。

## 工具坑
run 5次/请求用满即拒；每 run ≤8步、≤3图、步骤中途不可看；每次冷启回 今天页。tap 必须给 id+精确 label（不匹配按唯一 label 兜底）。数据变后 id 移位。外观页：外观 [2]跟随/[3]「浅色，始终用白底浅色。」/[4]「深色，始终用中性近黑深色。」，材质 [8]液态/[9]「毛玻璃，原生 Material 磨砂，卡面通透。」；`back` 无效。路径：侧栏[12]设置→scroll down→[6]「主题与外观、浅色」。日历页（浅色，1条已完成待办）：日历 tab[41]、下个月[5]、15日[20]、行[37]、标题[38]；换月后「回到今天」=[6]。其他文件有 ~19 条既有编译警告，非本批引入。