# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。@main ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13 只读；ThemePalette 浅bg #FFFFFF/深#0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface`：liquid→keyCard liquid、normalCard frosted、floatingCapsule liquid、listRow solid；frosted→除listRow全frosted；solid→全solid；降透明度→全solid。冻结骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill不套玻璃；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 在 AIKeychain 只显后4位。

## 已验收
V1 Today / V2 经营 / V3 待办 / V4 日历（报告 assets/*-REPORT.md）。
V5 四模块 + V5 修正（客户搜索汇总口径）+ 演示数据重写：报告 `V5-Customers-REPORT.md`（终版）。

## V5 修正｜客户搜索汇总口径（五项全 PASS）
- `CustomersView.swift`：`totalDebt`/`overdueCount` 统计 `found`；`customers.isEmpty`→空态卡，`found.isEmpty`→ModuleSearchEmptyCard（无汇总/无脚注/带「清空搜索」按钮），否则汇总+分组；提示「搜店名、地址、结算约定、电话」。
- 实测：全体 ¥57,755.30/逾期 4 笔；「半月结」¥1,280.00/1 笔；「老周」¥42,800.00/1 笔；「zzzz」无结果卡且无汇总无脚注；清空回全体。截图 5 张已交。

## 演示数据（SampleSeed.swift）
待收 ¥57,755.30、逾期 4 笔；8 客户：小陈水果摊 96/15天、王家阿婆小卖部(半月结)1280/6天、老周批发部(月结)42800/2天、张阿姨豆制品摊(周结)358.8/1天、南桥中学食堂(月结)12600/未到期、刘记面馆 620.5/未到期、锦绣花园便利店(现结,已结清8400)、幸福里超市(季结,已结清2330)。
账 15（今日支 3,343.50）、待办 8、配送 6（待送4含2迟到/已送达2）、备忘 6（置顶2）、规则 1。
`sampleLoaded = seeded && customers.contains{ SampleSeed.customerNames.contains($0.name) }`；载入＝wipe→write→seeded=true（无弹层）。

## 工具坑
run 5次/请求用满即拒；必须先 build 才能 run（上一轮最后跑过 build 也可能提示，直接再 build 一次）；每 run ≤8步、≤3图；tap 必须带 id；确认弹层/alert 按钮对 run 无效；设置页滚动后 id：导出CSV[5] 备份[6] 示例[7] 清空[8] 脚注[9]。路径：侧栏[1]→客户簿[8]/备忘录[7]/配送[9]/工具[10]/设置[12]。客户簿：搜索框[3]，搜索后出现清除按钮[4]。

## 当前数据
演示数据已载入（8 客户/15 账/8 待办/6 配送/6 备忘/1 规则）；sampleSeeded=true；金额隐藏关；设备 浅色＋毛玻璃；今天 支出 −¥3,343.50。
