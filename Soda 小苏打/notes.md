# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。@main ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13 只读；ThemePalette 浅bg #FFFFFF/深#0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface`：liquid→keyCard liquid、normalCard frosted、floatingCapsule liquid、listRow solid；frosted→除listRow全frosted；solid→全solid；降透明度→全solid。冻结骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill不套玻璃；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 在 AIKeychain 只显后4位。

## 已验收
V1 Today / V2 经营 / V3 待办 / V4 日历（报告在 assets/*-REPORT.md）。

## V5 四模块改造（待复审，本批）
基线 55270501；Swift 114（含 ModuleLists.swift）。
- A `MemoListView.swift` 搜索行+置顶/全部分组；B `CustomersView.swift` 搜索行+还欠着/已结清；C `Delivery.swift` 待送/已送达；D `Tools.swift` 五组 19 入口；共用 `ModuleLists.swift`。
- 曾因 Models.swift 里被误粘进任务书正文导致 Build 挂 4 次（`Customer.worstOverdueDays` 中间），已删回 `let days = outstanding.compactMap…; return days.max()`，逻辑未改。

## V5 修正｜客户搜索汇总口径（本批，待复审）
- `CustomersView.swift`：`totalDebt` / `overdueCount` 由 `customers` 改为 `found`（未搜索时 found==customers，即全体）；无结果走 ModuleSearchEmptyCard，不显示汇总；搜索框提示「搜店名、地址、结算约定、电话」。欠款算法/SwiftData/Repository/保存逻辑未动。
- 实测 PASS：Build succeeded 无警告；客户簿页渲染正确，TextField「搜索客户」= 搜店名、地址、结算约定、电话；空态卡正常。
- NOT RUN：五项带数据验证（客户为空）；截图仅空态；深色/液态/实色；SHA-256（无 shell）。

## 验证带数据的配方（下次照此跑）
设置＝侧栏[12]；「载入示例数据」在 设置→数据管理（首屏看不全，需 scroll down 一次），确认弹层按钮「载入」。载入后 4 位客户：王家阿婆(term 半月结，欠 1280，逾期 6 天)、老周(月结，欠 42800，逾期 2 天)、刘记面馆(欠 620.5，未逾期)、锦绣花园(已结清)。期望：全体 待收 ¥44,700.50／逾期 2 笔；搜「半月结」¥1,280.00／1 笔；搜「老周」¥42,800.00／1 笔（注意「月结」会同时命中半月结）；搜「zzzz」无结果卡且无汇总；点 x 清空恢复全体。

## 工具坑
run 5次/请求用满即拒；每 run ≤8步、≤3图；tap 必须带 id（label-only 报错且不启动）；点按后约1秒才生效。路径：侧栏[1]→客户簿[8]/备忘[7]/配送[9]/小工具[10]/设置[12]；客户簿页：搜索框[3]、加客户[1]、关闭[2]。

## 当前数据
客户仍为空（示例数据未载入）；备忘 1 条；待办 1 条已完成；账本 2 笔（支¥332.34）；预算¥5,000；金额隐藏关；设备 浅色＋毛玻璃。
