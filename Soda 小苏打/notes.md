# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。@main ShopkeeperApp。116 个 .swift。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13 只读；ThemePalette 浅bg #FFFFFF/深#0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface` 同前。冻结骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill 不套玻璃；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 只显后4位。

## P3-1（报告 P3-1-NAV-REPORT.md）
改2文件：MemoListView（MemoEditorView 加 `.toolbar(.visible, for:.navigationBar)`）；Workbench（`.customers` 路由 `NavigationStack { CustomersView(asPage:true) }`）。

## P3-2（报告 P3-2-NAV-REPORT.md）
- NAV-02：IntroGuard.swift（PresentationGate.shared.active + `.presentationBlocker`）；ContentView modalGate/introSettle/anotherSheetUp 含子页；finishIntro 幂等写 seenVersion；一次性 700ms 落定；13 处子页上报。
- NAV-05：CalendarView 页眉 ＋ 复用 showingAdd→TodoEditorView(defaultDate: selected)。
- NAV-03 只审计未改。

## P3-3（报告 P3-3-NAV-REPORT.md）
- Sidebar.swift：AppShell 新增 `clearRecentSidebarEntry()`（清 lastOpened + 移除 sidebar.lastOpened 键，不新增状态/键）；`syncActiveEntry()` 改为 `sheet = shell?.sheet ?? shell?.lastOpened` 后显式赋值（无映射→nil）；监听改为 `onChange(of: shell?.lastOpened)`。init 仍读同一 lastOpened 键。
- ContentView.swift：`.onChange(of: shell.tab)` 在 stop 后调 `shell.clearRecentSidebarEntry()`（切 Tab/工作台经营大格→经营均清高亮）。
- 补测真机 PASS：首次介绍完成→还原临时 reset 后 8s 无介绍（重启跳过）；守卫并发（工作台整页开时介绍不弹，关闭后 1.5s 内单次弹出）；NAV-04 工作台→催款→客户簿→小陈水果摊详情→返回。
- NAV-03 保留不加 guard（自绘胶囊、300ms 低概率双触点、无产品必要）。
- run 配额 5/5 用完；Tab 切换清高亮仅源码验证（工作台经营卡 label>80 字，run tap 失败；Tab 条不入元素表）。临时 `TEMP-VERIFY` 已删净。
- P3 导航专项收官，P4 未启动，待复审。

## 工具坑（run）
每请求 5 次 run 满即拒；先 build；每 run ≤8 步且 **wait ms ≤2000**；tap 必须 id+label 且 label 1–80 字；**元素表上限 43 项**，今天页会截断→底栏 Tab 不入表；标 `Text` 的长 label 可能超 80 字不可 tap。
侧栏：[1]收起 [3]AI [4]工作台 [5]阅读 [6]功能介绍 [7]备忘 [8]客户簿 [9]外卖 [10]小工具 [11]晨报 [12]设置 [13]搜索 [14]记一笔。
工作台：[1]关闭工作台，[7]经营卡(Text，label超长不可tap)；scroll down+wait 后 [27]催款。客户簿：[6]小陈水果摊，详情 [24]返回。
今天页：[1]打开侧边栏 [23]隐藏金额 [28]记收入 [29]记支出 [32]查看全部待办。
首次介绍：从今天页 task 起 5s+700ms；介绍元素 [6]开始记账 [0]收起功能介绍。

## 当前数据
演示数据已载入（seeded=true）；金额隐藏=关；浅色＋毛玻璃；AI 未填 Key；seenVersion=1.0.0（介绍已看过，不再弹）；sidebar.lastOpened=workbench（Run3 后未再清）；UserDefaults 残留无用键 tempIntroVerifyDone=true（代码不再读取）。

## NOT RUN
源码包 SHA-256（无 shell）；Tab 切换高亮清空真机点击；四页其余三页/备忘/配送/工具/AI 五入口/日历新增/MemoEditor 本轮复跑；深色/液态/纯白复测；NAV-03 并发窗口；朗读发声、分享面板、AI 连接。
