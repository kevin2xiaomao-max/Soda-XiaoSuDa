# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。@main ShopkeeperApp。115 个 .swift。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13 只读；ThemePalette 浅bg #FFFFFF/深#0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface`：liquid→keyCard liquid、normalCard frosted、floatingCapsule liquid、listRow solid；frosted→除listRow全frosted；solid→全solid；降透明度→全solid。冻结骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill不套玻璃；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 在 AIKeychain 只显后4位。

## 已验收
V1-V4 四 Tab；V5 四模块+客户搜索+演示数据；P1 全局金额隐藏；P2 AI 配置隐私（报告见 assets）。P1-P2 补测2轮 PASS。复审：ModuleSearchField label 在 TextField 自身。

## P3-1（报告 P3-1-NAV-REPORT.md）
改2文件：MemoListView.swift（MemoEditorView 加 `.toolbar(.visible, for: .navigationBar)`，同 CustomerDetailView）；Workbench.swift（`.customers` 路由 `NavigationStack { CustomersView(asPage: true) }`，同 Sidebar 881-883）。+5行含2注释、0删、0新文件。
NAV-01 真机 iOS27 侧栏→备忘→编辑：改前改后返回 `Button "返回"`(16,61) 均可见可点，未复现无返回；点返回回列表；关闭备忘再进 6 条数据完整 PASS。全局搜索路径 NOT RUN。
NAV-04 真机仅到工作台 1 次 scroll 后 [27] 催款 y720 可见（截图）；点催款→客户簿→点客户行→详情→返回 因 run 配额 5/5 用满 NOT RUN。Build succeeded 无警告。
基线 fd796e34；改动后 SHA-256 NOT RUN（无 shell）；未启动 P3-2/3/4。

## 隐私层现状
唯一开关 AmountPrivacyStore（UserDefaults `amountHidden`）。Privacy.money/text/scrub/isHidden/setHidden/binding。ShareStudio 走 Privacy.money；AI 晨报走 Privacy.text；Voice 念「已隐藏」。故意不遮：AmountPad、语音转写原文/解析行、工具页自算、AI prompt。Key 只显后4位、未配 Key 不伪造连接。
仍 NOT RUN：朗读发声、分享面板终态、AI 已连接/余额/402、经营 tab 截图、深色/液态/纯白+降透明度复测、源码包 SHA-256、NAV-04 点客户行穿透。

## 示例数据
SampleSeed.append(into:)->Outcome；唯一 wipe 在 ProfileView.clearAll；重复守卫；失败 undo→save→rollback。演示：待收 ¥57,755.30、逾期 4 笔；8 客户；账 15；待办 8；配送 6；备忘 6；规则 1；月预算 ¥5,000。演示 2026-12-15 20:41 载入（当天，逾期=15/6/2/1）。

## 工具坑（run）
**每请求 5 次 run 用满即拒**；先 build；每 run ≤8 步、≤3 图；tap 必须带最新元素表 id+label（完全一致）；tap 侧栏后/关闭后可直接 tap；scroll 后等 600–700ms 再 tap；元素表仅 run 结束返回，无法同 run 用新 id；LazyVStack 屏外元素不在表。
今天页：[1]打开侧边栏；[23]隐藏收款金额；[39]今日晨报 y924。
侧栏：[1]收起 [3]AI [4]工作台 [5]阅读 [6]功能介绍 [7]备忘 [8]客户簿 [9]外卖 [10]小工具 [11]晨报 [12]设置 [13]全局搜索 [14]记一笔。
备忘页：[0]Header [1]新建 [2]关闭 [3]搜索备忘 [4..9]行；编辑页 [4]返回(16,61)。
工作台：[0]Header [1]关闭工作台；1 次 scroll 后 [27]催款；2 次后 [22]催款。设置：[2]AI服务 [3]隐藏收款金额 [4]隐私显示；外观页 [2]跟随系统/[3]浅色/[4]深色、[8]液态/[9]毛玻璃、滚后[10]纯白实色。
关闭类按钮 run 点不动；末尾截图可能停启动页。

## 当前数据
演示数据已载入（seeded=true）；**金额隐藏=关**；浅色＋毛玻璃；AI 未填 Key。
