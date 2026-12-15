# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文，不进块。不写「回滚」「状态」行。

## 底座（禁止改）
旧 Paper light #F7F7F1/dark #061A13 只读保留；新 ThemePalette light bg #FFFFFF/dark #0B0F0E，surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface`：liquid→keyCard liquid/normalCard frosted/floatingCapsule liquid/listRow solid；frosted→除 listRow 全 frosted；solid→全 solid；降透明度→全 solid。
冻结骨架：整窗卡 375×812、侧栏宽 78%、scale 0.92、重叠 10、卡左缘≈282.5；Spring 0.42/0.86。侧栏底=PageBackgroundFill 不套玻璃；玻璃仅 4 浮动胶囊。
侧栏「AI 助手」→ AIView；AI 设置 6 组，Key 仍 AIKeychain 只显后 4 位。

## V1 Today（已验收）
两焦点：TodayHeroCard 原样 + TodayAgendaCard 整行卡；周条去玻璃、dayHeight=50/barHeight=20；TodayLayout 12/16/14。报告 Today-V1-REPORT.md。

## V2 经营页面（待复审）
四层：月份切换+总览卡 → 核心功能（趋势入口轻玻璃/Habit/AI 分析）→ 经营管理（毛利预算/经营结果/现金流/近 7 天洞察卡在尾部）→ 账务管理（周期对账/明细/客户簿）。报告 Business-V2-REPORT.md、Business-V2-FINISH-REPORT.md。趋势去玻璃不做。

## V3 待办（本批实施，待复审）
- 基线 2690daff。只改 `TodoListView.swift`（711→838 行）+ `TodoProgressCard.swift`（170→188 行，新增 `compact: Bool = false`）。Swift 文件 113 不变。报告 assets/Todo-V3-REPORT.md、Todo-V3-AUDIT.md。
- 分组 `DueBucket`：逾期→今天→明天→以后→未安排→已完成（默认折叠）。`bucket()` 用 `Calendar.dateComponents(.day, from todayStart, to startOfDay(due))`；无日期只进未安排、不补日期；`visible` + `done = isDone && !sinking` 防重复。
- 今天组常显（空给「今天没有安排。上面写一件就会加进来。」）标题 semibold+primary；`groupHeader` 挂 `StatusPill("N 件", small:true)`，逾期 tone `.warning`；已完成标题本身是开关按钮（label「已完成 N 件」，value 已折叠/已展开），展开后才有 done 行 + 清除已完成行。
- 跨午夜：`@State todayStart` + `refreshToday()`（原选中=旧今天则跟随）+ `.task { watchMidnight() }`（下一 00:00 +0.5s）+ scenePhase active。
- 保留未改：addQuick/add/toggle/delete/undoCompletion/SaveHelper 文案/Reminders/progressScope/周条/更多/分享/TodoEditor/SwiftData/Theme/Sidebar。
- 实测 PASS：Build 无警告；浅色+毛玻璃待办页首屏（紧凑完成度卡 0/1、今天[1 件]、行在首屏）；TodoEditor 正常；重启一致；今天页勾掉跨页一致。run 5/5 用满。
- NOT RUN：深色/液态/实色截图、已完成折叠展开界面、逾期/明天/以后/未安排实测、左滑删除撤销、真实跨零点、SHA-256/zip/diff。
- 测试数据：待办 1 条「给老周回电话」（due 今天，已完成）留在库里；账本 2 笔/预算 ¥5,000 未动。

## 当前设置
设备/App = 浅色 + 毛玻璃（未改，即要求的恢复态）；金额隐藏关。

## 工具坑
run 上限 5 次/请求，用满直接拒；每次冷启动回 今天页。每 run ≤8 步，步骤不可中途看结果。tap：id 处 label 必须一致，否则按全屏唯一 label 兜底；label 不唯一（底栏「待办」两处）判 stale。数据变后 id 整体移位（今天页有待办行时底栏 待办=[41]）。type 后若提示行消失，后续 id 整体 -1。待办页浅色 1 条今日待办：完成度卡[15]、快速添加[17]、行[18]、未完成 N 件[19]、更多[20]、今天 header[21]、新建[22]。TodoEditor：标题[0]、定个日子[4]、记上[14]（打字后 [13]）。
