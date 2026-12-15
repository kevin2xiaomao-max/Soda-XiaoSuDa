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

## V2 经营页面（待复审）
- 四层：① 月份切换（BusinessMonthCard 去玻璃一行）+ BusinessSummaryCard 总览卡；② 核心功能：BusinessTrendEntryCard（仍轻玻璃，去玻璃不做）、HabitCard、BusinessInsightCard；③ 经营管理：BentoRow{毛利,预算}、经营结果、现金流预测、BusinessInsightHero（近 7 天洞察卡，已在本层尾部，全页仅 1 张）；④ 账务管理：BentoRow{周期记账,对账}、本月明细、客户簿。
- 新增 BusinessLayout(gap 12/paddingH 16/paddingV 14)、BusinessSectionHeader、BusinessTrendEntryCard（BusinessInfoCards.swift）。isBlank 空状态照旧。
- 收尾小改：源码已满足（BusinessView.swift:307 heroBlock 在 manageBlock 尾），本轮无 Swift 改动；报告 assets/Business-V2-FINISH-REPORT.md。基线 7595debd；zip/SHA NOT RUN。
- 实测 PASS：Build、浅色+毛玻璃首屏、滚动到经营管理尾部（洞察卡在现金流预测后、账务管理前）、趋势入口未去玻璃。NOT RUN：深色/液态/实色、侧栏、交互复测、空状态、源码包导出。

## V3 待办审计（只审计不改码，待复审批准）
- 报告 assets/Todo-V3-AUDIT.md：TodoListView/TodoProgressCard/TodoEditor 功能与依赖、滑动完成删除撤销、保存流程、今天/明天/以后分组+逾期橙小标签+未完成优先+已完成折叠+添加入口方案、文件范围、回归计划。
- 结论：V3 预计只改 TodoListView.swift（可内联，不新增文件），复用 StatusPill(small:.warning)、pinnedHeader、Motion、UndoBanner；不动 SwiftData/SaveHelper/TodoEditor/Theme/Sidebar。现状：无右滑完成、清除已完成无撤销、以后混无日期、已完成全量平铺。
- 本轮 NOT RUN：V3 Build/运行/回归。

## 当前设置
设备/App = 浅色 + 毛玻璃；未改用户外观/材质。12-15 账本 2 笔（支 ¥332.34），预算 ¥5,000；金额隐藏关。

## 工具坑
每请求 run 上限 5 次。每 run ≤8 步；tap 带 id 且 label 逐字一致；每次重启 App。scroll 需带滚动内容里的元素 id（页眉 [0] 在 ScrollView 外，滚不动；内容元素 id 可用，如 [16] 经营管理），dir: down。tap 后 id 整体位移。经营页浅色：上个月[3]、下个月[5]、打开收入趋势[12]、打开 AI 经营分析[15]；底栏经营 tab 初始 [42]，经营页内 [47]。run 结束常回到 Today 页。
