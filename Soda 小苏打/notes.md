# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。@main ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13 只读；ThemePalette 浅bg #FFFFFF/深#0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface`：liquid→keyCard liquid、normalCard frosted、floatingCapsule liquid、listRow solid；frosted→除listRow全frosted；solid→全solid；降透明度→全solid。冻结骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill不套玻璃；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 在 AIKeychain 只显后4位。

## 已验收
V1 Today / V2 经营 / V3 待办 / V4 日历（报告在 assets/*-REPORT.md）；Swift 113。

## V5 四模块改造（本批，待复审）
基线 55270501；Swift 113→114（新增 ModuleLists.swift）；SHA-256 NOT RUN（无 shell，无法打包）。
- A `MemoListView.swift`：搜索行、置顶/全部备忘分组(件数胶囊)、标题→摘要→时间三层、空态入卡、脚注；置顶/删除撤销/语音/编辑保留。
- B `CustomersView.swift`：搜索行、还欠着/已结清分组(逾期→欠款排)、往来分组标题带件数、空态入卡、搜索无结果卡；删户头不删账、客户卡四动作保留。
- C `Delivery.swift`：搜索行、待送(有迟到→橙胶囊)/已送达分组、空态入卡、脚注；送达/删除/撤回/反馈/电话地图不变，guestName 客户关联未动。
- D `Tools.swift`：ToolGroup 五组（算钱收钱6/账目与提醒3/日子与天气4/屏幕与手感5/车况1），19 入口全留，车况整行卡入末组。
- 共用 `ModuleLists.swift`：ModuleGroupHeader / ModuleSearchField / ModuleSearchEmptyCard。
实测 PASS：Build succeeded 且无警告输出（4 批）；浅色+毛玻璃；备忘空态、新建、搜索框、分组标题、重启后数据仍在；小工具五组与 19 入口渲染。
NOT RUN：客户/配送运行期截图与带数据分组、搜索过滤结果、无结果卡、深色/液态/实色、删除置顶交互、工具下半屏滚动、SHA-256。主题设置未改。

## 工具坑
run 5次/请求用满即拒；每 run ≤8步、≤3图；点按后约1秒才生效，弹层要先 wait 再取 id；grep_files 本环境不可用（返回空）。路径：侧栏[1]→备忘[7]/客户簿[8]/外卖配送[9]/小工具[10]，关页按钮[2]。

## 当前数据
备忘 1 条「冰柜保修电话」；待办 1 条已完成；账本 2 笔（支¥332.34）；预算¥5,000；客户与配送空；金额隐藏关；设备 浅色＋毛玻璃。
