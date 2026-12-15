# P1｜全局金额隐藏 留档（单独一批，不揉进 P2 提交）

基线源码包：8f7a8289（保留对照，未覆盖）。本批改动只在显示层，SwiftData / SaveHelper / 仓库层 / AI 确认写入 / 主题 / 侧栏结构一字未改。

## 一、改动清单（P1 批）

| 文件 | 改了什么 |
|---|---|
| Privacy.swift | 重写开关状态：`AmountPrivacyStore`（@Observable 单例，读写原 UserDefaults 键 `amountHidden`）；`Privacy.money / text / scrub / isHidden / setHidden / toggle / binding`；`PrivacyAmountText`、`PrivacyEyeButton` 只读这一份状态；样张 `PrivacySurfacesPreview` 默认不露营业额、离开复位、全局关时永遮罩 |
| Theme.swift | `AmountText` 改走 `Privacy.money`（列表行金额一处覆盖全局） |
| TodayView.swift | 大卡 / 当日明细 / 催款回执 / 晨报卡 / 待收卡 / 已收 toast 走 `Privacy.*` |
| TodaySummary.swift / TodayReceivables.swift | 总览与待收卡（含无障碍提示）走全局开关 |
| WeekStrip.swift | 周条金额与无障碍标签遮罩 |
| Nudge.swift | 催款全屏：总额、逐笔、无障碍标签遮罩 |
| CustomerCard.swift / CustomersView.swift | 客户欠款、已收 / 合计、无障碍读句遮罩 |
| Trend.swift | 柱图标签、涨跌额、无障碍描述遮罩（计算/排序未动） |
| CashFlow.swift | 现金流预测标签、结论句、朗读句全部过 `Privacy.text` |
| BusinessInsight.swift / BusinessInsightHero.swift / BusinessProfitCard.swift / BusinessBudgetCard.swift / BusinessReconciliationCard.swift | 毛利、预算、对账、洞察句与朗读句遮罩 |
| Workbench.swift | 工作台经营块：今日收款 / 支出 / 待收 / 预算余额与朗读句遮罩 |
| Celebrate.swift | 入账庆祝金额与无障碍标签遮罩 |
| ShareStudio.swift | 三种分享卡（经营 / 待办 / 下货）金额全部走 `Privacy.money`；开关一变即重出图（预览、导出、分享同一张） |
| ProfileView.swift | 设置首页开关改成 `Privacy.store.binding`；隐私显示页说明；材质样张金额遮罩 |
| Voice.swift | `VoiceText.money` 藏金额时只念「已隐藏」（晨报播报、卡片朗读共用） |
| Reconcile.swift / AIEdit.swift / AIView.swift / Models.swift / EntryEditor.swift | 补记回执、改账前后对比、本地问答句、AI 回复正文、待办卡余额、入账 toast 走 `Privacy.*` |

未改：SwiftData 模型字段 / 保存链 / `BackupFile` / `AIKeychain` 与 AI 请求链 / 主题令牌 / 侧栏结构 / 任何功能入口（未删功能）。

## 二、覆盖范围

Today、经营类卡与工作台、客户欠款与待收、侧栏、分享卡；收入/支出/结余/毛利/预算/现金流/欠款/待收/汇总/图表标签/明细/辅助文案/朗读与无障碍文案/工具条回执。

**故意不遮（属「用户正在输入或刚说的话」，遮了功能不可用，已在交付说明中声明）**：`AmountPad` 键盘数字与编辑框内容、语音页转写原文与刚说一句的解析行、工具页自带计算器/找零/金额大写/汇率/单位（自输自算，不读账本）、AI 发出去的汇总 prompt（`AIBusiness` 文本，不上屏）。

## 三、关键数据

- 存储键：`amountHidden`（原键未换，旧值直接沿用）；重启后保持。
- 一律由 `Privacy.isHidden` 单点读取，`@Observable` 驱动即时同步，切页/侧栏/重启读同一份值。
- 遮罩字符：`••••`；藏起来时连正负号与 ¥ 都不出。

## 四、验证

- Build：**success**（Swift 115 个 .swift 文件，未加包、未改构建设置）。
- 真机 run 截图（隐藏=开，且是**上次运行打开、冷启动后仍保持**）：
  1. 今天页：今日收款「金额已隐藏」、当日支出「金额已隐藏」、周条「••••」、待收卡「6 笔待收 · ••••」、晨报「待收 6 笔 ••••」、明细「收 •••• · 支 ••••」——无明文。
  2. 工作台：今日收款「已隐藏」、支出「已隐藏」、待收「已隐藏」、预算「已隐藏 / 已超 ••••」——无明文。
  3. 侧边栏：整列无任何金额。
  4. 小工具合页：无任何账本金额。
- 重启保持：**PASS**（run 冷启动即隐藏态）。
- 计算/排序/统计/保存：只替换显示函数，口径与写入逻辑未动（未改 `BusinessDigest` / `SaveHelper` / 排序闭包）。

## 五、NOT RUN（本轮无法在模拟器驱动，未验收）

- 隐藏=关（显示态）的逐页截图（run 配额 5 次用满）。
- 分享卡片图片预览 + 导出分享截图（`分享卡片` 按钮在 run 元素表里 stale，未能进入）。
- 客户簿页、经营 tab 页截图（底栏 tab 元素未暴露在 run 元素表里；经营类数字已在工作台验证）。
- 设置→隐私显示（小组件 / 锁屏样张）截图。
- 点击眼睛 / 折角 / 设置开关三种切换方式的逐一截图与过渡帧（无明文闪现）目视确认。

源码包 SHA-256：基线 8f7a8289 已保留对照；本批新包的 SHA-256 需在打包环境计算（Appwright 内无 shell，NOT RUN）。
