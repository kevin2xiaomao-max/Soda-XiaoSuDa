# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文，不进块。不写「回滚」「状态」行。

## 底座（禁止改）
旧 Paper light #F7F7F1/dark #061A13 只读保留；新 ThemePalette light bg #FFFFFF/dark #0B0F0E，surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface`：liquid→keyCard liquid/normalCard frosted/floatingCapsule liquid/listRow solid；frosted→除 listRow 全 frosted；solid→全 solid；降透明度→全 solid。
冻结骨架：整窗卡 375×812、侧栏宽 78%、scale 0.92、重叠 10、卡左缘≈282.5；Spring 0.42/0.86。侧栏底=PageBackgroundFill 不套玻璃；玻璃仅 4 浮动胶囊。
侧栏「AI 助手」→ AIView；AI 设置 6 组，Key 仍 AIKeychain 只显后 4 位。

## V1 Today（已验收）
两焦点：TodayHeroCard 原样 + TodayAgendaCard 整行卡；周条去玻璃、dayHeight=50/barHeight=20；TodayLayout 12/16/14。报告 assets/Today-V1-REPORT.md。

## V2 经营页面（本次完成，待复审）
- 四层：① 月份切换（BusinessMonthCard 去玻璃一行）+ BusinessSummaryCard 总览卡（收入大数字/支出/结余，`.glassCard(.strong)`，不再是按钮）；② 核心功能：BusinessTrendEntryCard（独立入口卡，matchedGeometryEffect 打开 IncomeTrendDetail）+ HabitCard（未改）+ BusinessInsightCard（未改）；③ 经营管理：BentoRow{毛利,预算}、经营结果、现金流预测、BusinessInsightHero（从首屏下沉到本层尾）；④ 账务管理：BentoRow{周期记账,对账}、本月明细、客户簿。
- 新增 BusinessLayout(gap 12/paddingH 16/paddingV 14，同 TodayLayout)、BusinessSectionHeader(纯文字不套玻璃)、BusinessTrendEntryCard，均在 BusinessInfoCards.swift。
- isBlank 空状态：月份切换 + 空状态卡 + 预算/周期记账 + 客户簿（不加分区标题）。
- 改动：BusinessView.swift、BusinessSummaryCard.swift、BusinessMonthCard.swift、BusinessInfoCards.swift、assets/Business-V2-REPORT.md。未改：Theme/ThemeTokens/Glass/VisualFX/Sidebar/ContentView、SwiftData/Repository/SaveHelper、AI/OCR/语音、Privacy、Habit.swift、Trend.swift、CashFlow.swift、Bento.swift。
- 实测 PASS：Build（无 warning）、浅色+毛玻璃首屏截图、上个月切换（2026年11月+回到本月）、收入趋势整屏、AI 经营分析整页、四层齐全、底栏 4tab+新建。NOT RUN：深色/液态/实色截图、侧栏点开、回到本月点按、空状态、面板展开/删除撤销、行数/diff/SHA-256。Swift 文件数 113→113。
- 趋势入口的「去玻璃纯文字行」方案试做后已回退（运行额度用尽无法截图复核），留待下批。

## 当前设置
设备/App = 浅色（跟随系统）+ 毛玻璃；未改用户外观/材质设置。12-15 账本 2 笔（支 ¥332.34：12.34+320），预算 ¥5,000；金额隐藏开关当前为关。

## 工具坑
每请求 run 上限 5 次，超出直接拒；每次截图前先想清楚。每 run ≤8 步；tap 带 id 且 label 逐字一致；每次重启 App。scroll 需带可滚元素 id，dir: down 往下看内容。tap 后元素 id 会整体位移（点「上个月」后多出「回到本月」，后续 id +1）。经营页浅色树：上个月[3]、下个月[5]、打开收入趋势[12]、打开 AI 经营分析[15]；底栏经营 tab 在 [42] 或 [47]（先看列表）。
