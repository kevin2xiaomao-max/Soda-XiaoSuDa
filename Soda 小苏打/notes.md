# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。@main ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13 只读；ThemePalette 浅bg #FFFFFF/深#0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface`：liquid→keyCard liquid、normalCard frosted、floatingCapsule liquid、listRow solid；frosted→除listRow全frosted；solid→全solid；降透明度→全solid。冻结骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill不套玻璃；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 在 AIKeychain 只显后4位。

## 已验收
V1 Today / V2 经营 / V3 待办 / V4 日历（assets/*-REPORT.md）。
V5 四模块 + 客户搜索汇总口径 + 演示数据重写：`V5-Customers-REPORT.md`；示例数据载入安全：`V5-SeedSafety-REPORT.md`。
P1 全局金额隐藏 / P2 AI 配置隐私：`P1-Privacy-REPORT.md`、`P2-AI-Privacy-REPORT.md`。
P1+P2 补测轮：`P1-P2-SUPPLEMENT-REPORT.md`（今天/工作台/客户簿 隐藏+恢复、分享卡隐藏态预览、AI 服务页 Key/余额/连接三态；NOT RUN 清单见该文件）。

## 隐私层现状（P1/P2）
- 唯一开关：`AmountPrivacyStore`（@Observable 单例，UserDefaults 键 `amountHidden`）＋ `Privacy.money/text/scrub/isHidden/setHidden/binding`；body 读 `Privacy.*` 即自动刷新。
- `PrivacyAmountText` / `AmountText` / `PrivacyEyeButton` 读这一份；`ShareStudio` 三卡走 `Privacy.money`，`onChange(Privacy.isHidden)` 重出图，预览/导出/分享同一 UIImage。
- 补测轮最小修复：`AIView.morningBanner(seed)` → `Text(Privacy.text(text))`；`VoiceText.clean` 把 `Privacy.mask` 念「已隐藏」，`VoiceReader.speak` 先 `Privacy.text` 再洗句。
- 故意不遮：AmountPad 键盘/编辑框、语音转写原文与解析行、工具页自算工具、AIBusiness 发给 AI 的 prompt。
- P2：Key 只显后 4 位（`AIKeychain.last4`，SecureField）；余额折叠「已隐藏 · 点开查看」；未配 Key 时测试连接显示「连接失败 / 还没填 API Key。」（不伪造）。

## 当前实现（示例数据 · 追加制）
`SampleSeed.append(into:) -> Outcome`；唯一 wipe 在 ProfileView.clearAll；重复守卫（42800 或演示客户名 ≥2）；失败 undo → save → rollback。`ProfileView.seedSample()`：added/alreadyThere→seeded=true；failed 不动标记；有数据先弹 confirmationDialog。

## 演示数据（未改字段）
待收 ¥57,755.30、逾期 4 笔；8 客户；账 15（今日支 3,343.50）；待办 8；配送 6；备忘 6；规则 1；月预算 ¥5,000（已用 ¥9,589.50，超 ¥4,589.50）。

## 工具坑（run）
5 次/请求用满即拒；必须先 build；每 run ≤8 步、≤3 图；tap 必须带 id。底栏 tab 不在元素表（用侧栏/工作台验证）。
侧栏 id：AI助手[3] 工作台[4] 阅读[5] 功能介绍[6] 备忘[7] 客户簿[8] 外卖[9] 小工具[10] 晨报[11] 设置[12]。
小工具合页：计算器[4] 找零[5] 收款码[6] 单位[7] 大写[8] 汇率[9] 对账[11] 分享卡片[12]（分享卡片可 tap，已验证）。
设置页：AI 服务[2] 隐藏收款金额[3] 隐私显示[4]；AI 服务页滚一屏后：余额[12] 测试连接[13]。
关闭类按钮（关闭客户簿等）run 里点不动（no effect）；run 末尾自动截图有时停在启动页，以 step 截图/元素表为准。

## 当前数据
演示数据已载入（seeded=true）；**金额隐藏当前为关**；浅色＋毛玻璃；AI 未填 Key。
