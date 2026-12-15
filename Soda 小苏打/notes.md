# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。@main ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13 只读；ThemePalette 浅bg #FFFFFF/深#0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface`：liquid→keyCard liquid、normalCard frosted、floatingCapsule liquid、listRow solid；frosted→除listRow全frosted；solid→全solid；降透明度→全solid。冻结骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill不套玻璃；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 在 AIKeychain 只显后4位。

## 已验收
V1 Today / V2 经营 / V3 待办 / V4 日历（assets/*-REPORT.md）。
V5 四模块 + 客户搜索汇总口径（五项全 PASS）+ 演示数据重写：`V5-Customers-REPORT.md`。
V5 修复｜示例数据载入安全（P0）：`V5-SeedSafety-REPORT.md`。
P1 全局金额隐藏 / P2 AI 配置隐私（本轮补充护栏版，待复审）：`P1-Privacy-REPORT.md`、`P2-AI-Privacy-REPORT.md`（两批分开留档）。

## 隐私层现状（P1/P2）
- 唯一开关：`AmountPrivacyStore`（@Observable 单例，UserDefaults 键 `amountHidden`，旧键未换）＋ `Privacy.money/text/scrub/isHidden/setHidden/binding`。视图只要在 body 读 `Privacy.*` 就自动刷新。
- `PrivacyAmountText` / `AmountText` / `PrivacyEyeButton` 都读这一份；`ShareStudio` 三个卡片走 `Privacy.money` 并在开关变化时重出图。
- 故意不遮：AmountPad 键盘与编辑框、语音转写原文与刚说一句的解析行、工具页自算工具（计算器/找零/金额大写/汇率/单位）、AIBusiness 发给 AI 的 prompt。
- P2：Key 只显后 4 位（`AIKeychain.last4`，SecureField 输入，更换/清除/取消在）；余额 `revealBalance` / `revealed` 默认 false、`onDisappear` 复位；`AIConnection` 只回状态码级结论；`AIWalletCard` 仅展开时渲染。AIView 低余额提醒不再写具体数字。

## 当前实现（示例数据 · 追加制）
`SampleSeed.append(into:) -> Outcome { added / alreadyThere / failed }`；全项目唯一 wipe 调用在 ProfileView.clearAll；重复守卫（特征账目 42800 或演示客户名命中 ≥2）；失败 undo → save → rollback。
`ProfileView.seedSample()`：added/alreadyThere→seeded=true；failed 不动标记；有数据先弹 confirmationDialog。

## 演示数据（未改字段）
待收 ¥57,755.30、逾期 4 笔；8 客户；账 15（今日支 3,343.50）；待办 8；配送 6；备忘 6；规则 1。

## 工具坑（run）
5 次/请求用满即拒；必须先 build；每 run ≤8 步、≤3 图；tap 必须带 id。
**底栏 tab 按钮不在元素表里**（用侧栏/工作台验证）。
**小工具合页里的「分享卡片」在 run 里 tap 报 stale**（step 4 后 id 重排）⇒ 分享卡截图 NOT RUN。
侧栏 id：AI助手[3] 工作台[4] 阅读[5] 功能介绍[6] 备忘[7] 客户簿[8] 外卖[9] 小工具[10] 晨报[11] 设置[12]。
小工具合页 id：计算器[4] 找零[5] 收款码[6] 单位[7] 大写[8] 汇率[9] 对账[11] 分享卡片[12]。

## 当前数据
演示数据已载入（seeded=true）；**金额隐藏开**（上一轮 run 打开，冷启动后仍隐藏）；浅色＋毛玻璃。
