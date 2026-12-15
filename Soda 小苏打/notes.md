# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。@main ShopkeeperApp。116 个 .swift。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13 只读；ThemePalette 浅bg #FFFFFF/深#0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface` 同前。冻结骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill 不套玻璃；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 只显后4位。

## P3-1（报告 P3-1-NAV-REPORT.md）
改2文件：MemoListView（MemoEditorView 加 `.toolbar(.visible, for:.navigationBar)`）；Workbench（`.customers` 路由 `NavigationStack { CustomersView(asPage:true) }`）。NAV-04 真机穿透 NOT RUN。

## P3-2（报告 P3-2-NAV-REPORT.md）
- NAV-02 修复：新增 IntroGuard.swift（@Observable `PresentationGate.shared.active: Set<String>` + `.presentationBlocker(id:active:)`；onAppear/onChange 上报，onDisappear 仅当自己 reported==true 才注销）。ContentView：`modalGate`/`introSettle`；`anotherSheetUp` 含 `modalGate.isBusy`；presentWhatsNew 不再写 seenVersion；`finishIntro()` 只在收起时写 seenVersion（幂等）；`armIntroPresentation()` 一次性 700ms 落定，`.onChange(of: anotherSheetUp)` 驱动，轮询 retry 已删。IntroView 内容/版本/已完成状态未动。
- 子页上报 id：today / todos / calendar / business / customers / customer-detail / memos / deliveries / search / settings / reading / workbench（共 13 处）。After AIView、工具页 sheet 归根 shell.page 覆盖，未加。
- 触发存储：唯一 `@AppStorage("seenVersion")`（ContentView:15），仅 finishIntro 写；GuideView 注释里的 `introDone` 不存在（陈旧注释，待裁决）。
- NAV-05 修复：CalendarView 页眉末加 ＋（label 新增日程，hint 排进选中的这一天）→ 复用已有 `showingAdd` → TodoEditorView(defaultDate: selected)。未动农历/MonthGrid/SaveHelper。
- NAV-03 只审计未改：IslandToastCenter/IslandRouter/IslandToastOverlay 是自绘 SwiftUI 胶囊，全工程无 ActivityKit/WidgetKit/Live Activity 引用；island→createDraft 300ms 无守卫（低概率并发），待裁决是否加 `guard !anotherSheetUp`。

## 工具坑（run）
每请求 5 次 run 满即拒；先 build；每 run ≤8 步、≤3 图；tap 要最新元素表 id+label；**元素表上限 43 项**，今天页会截断 → 底栏 Tab 不入表；日历 Tab 只能靠临时把 `AppShell.tab`/`mountedTabs` 改 .calendar 取证（用完必须还原再 build）。
侧栏：[1]收起 [3]AI [4]工作台 [5]阅读 [6]功能介绍 [7]备忘 [8]客户簿 [9]外卖 [10]小工具 [11]晨报 [12]设置 [13]全局搜索 [14]记一笔。
日历页（取证时）：[0]Header [1]打开侧边栏 [2]语音加日程 [3]新增日程 [4]上个月 [6]下个月 [7..37]日期格 [38]事项行；点 [3] → 新待办 sheet（[12]取消 [14]记上）。
今天页：[1]打开侧边栏 [23]隐藏金额 [32]查看全部待办。
工作台：1 次 scroll 后 [27]催款。

## 当前数据
演示数据已载入（seeded=true）；金额隐藏=关；浅色＋毛玻璃；AI 未填 Key；seenVersion=1.0.0（介绍已看过，不会弹）。

## NOT RUN
NAV-02 首次介绍真机复发（需清 seenVersion/递增版本）；NAV-03 并发窗口；NAV-04 穿透；朗读发声；分享面板终态；AI 已连接/余额/402；经营 tab 截图；深色/液态/纯白+降透明度复测；各轮源码包 SHA-256（无 shell）。
