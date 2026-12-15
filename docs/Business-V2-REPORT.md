# Soda V2｜经营页面视觉重组 实施报告

基线：源码包 1833cfcc（按任务书引用；本环境无 shell/git，未重新打包校验 SHA-256）
日期：2026-12-15 ｜ 批次：V2 只做经营页面，未启动 V3

## 1. 四层布局（落地顺序）

| 层 | 内容 | 卡片 |
|---|---|---|
| 1 首屏经营总览 | 月份切换 + **一张** 收入 / 支出 / 结余总览卡（首屏唯一焦点） | `BusinessMonthCard`（去玻璃的一行）+ `BusinessSummaryCard`（`.glassCard(.strong)` = keyCard） |
| 2 核心功能 | 收入趋势（近6月/近12月）、连续记账热力图（近16周）、AI 经营分析（看这 30 天的账）—— 三个独立入口，未合并未删 | `BusinessTrendEntryCard`（新，轻卡）、`HabitCard`（未改）、`BusinessInsightCard`（未改） |
| 3 经营管理 | 毛利分析、月度预算、经营结果、现金流预测（+ 原「近 7 天」深墨绿洞察卡，下沉到本层尾部） | `BentoRow{BusinessProfitCard, BusinessBudgetCard}`、`BusinessResultCard`、`BusinessForecastCard`、`BusinessInsightHero`（未改） |
| 4 账务管理 | 周期记账、收款对账、本月明细、客户簿 | `BentoRow{BusinessRecurringCard, BusinessReconciliationCard}`、`BusinessDetailCard`、`BusinessCustomerCard` |

- 分区标题 `BusinessSectionHeader`（核心功能 / 经营管理 / 账务管理）：普通文字，**不套卡、不占玻璃**。
- 月份切换 `BusinessMonthCard`：**去玻璃**（原 `BentoPanel` → 页面底上一行），翻月 / 回本月 / 补记脚注 / 44 命中区 / 无障碍标签全保留。
- 收入趋势沿用原「卡片长成整屏」实现：入口卡带 `matchedGeometryEffect(TrendMath.morphID)`，`trendOpen` 时从页面里拿掉（与 V1 `incomeSlot` 同一做法），`IncomeTrendDetail` / `TrendMath` 一行未改。
- 现金预算、毛利口径、周期生成、对账标记、删除撤销、语音记一笔、AI 分析整页、趋势整屏全部原入口可达。

### 同屏玻璃与间距
- 首屏（浅色 + 毛玻璃，375×812 可见区）：月份切换已去玻璃；首屏材质卡 = 总览卡（keyCard）+ 收入趋势入口（轻）+ 热力图卡（轻）；原先占据首屏的深墨绿洞察卡下沉到第三层。
- 页面材质卡总数 11 → 11（新增「收入趋势」独立入口卡 1 张，同时月份卡去玻璃 1 张）；分区标题 3 个不占玻璃。
- 统一节奏：新增 `BusinessLayout`（gap = `Radius.gap` 12、paddingH = 16、paddingV = 14），页面内距与卡片内距和 `TodayLayout` 同一组数值；`LazyVStack` 的 spacing 由 `Radius.gap` 改读 `BusinessLayout.gap`（同值）。
- 表面全部仍走 `.glassCard` → `.themeSurface`：三材质矩阵（液态 / 毛玻璃 / 纯白实色）与「降低透明度→实色」逻辑未改。

## 2. 护栏核对
- **未删任何功能 / 入口**：账本空状态（`BusinessBlankCard` + 预算 + 周期规则 + 客户簿）保留；空状态下新增显示月份切换（原空状态没有月份头），不摆 0.00。
- **未改计算口径**：收入 / 支出 / 结余直接读 `Business.summary(of: monthEntries)` 的 `income` / `expense` / `net`；毛利、经营结果、预算节奏线、现金流预测的取值一行未动。
- **未改 AI 近 30 天分析与脱敏**：`BusinessInsightCard`（文案与入口）与 `BusinessInsightSheet` / `BusinessDigest` / `BusinessAI` 未改；实测打开仍是「近 30 天汇总 + 脱敏说明 + 用本地规则分析 + 两个百分比圆环」。
- **未改 SwiftData / Repository / 保存逻辑**：`@Query`、`SaveHelper.save`、`RecurringRunner.run`、快照恢复、`markReconciled` 原样。
- **未改热力图与收入趋势统计逻辑**：`Habit.swift`、`HabitMarks`、`HabitCard`、`HabitHeatGrid`、`Trend.swift`、`TrendMath` 均未编辑。
- **未改主题底座与侧栏 / 底栏**：`ThemeTokens.swift`、`Glass.swift`、`VisualFX.swift`、`Theme.swift`、`Sidebar.swift`、`ContentView.swift` 未编辑。
- **全局金额隐藏留 P 阶段**：`Privacy.swift` 未改；总览卡的收入 / 支出沿用原有 `PrivacyAmountText`（同一全局开关），新增的「结余」行也复用同一个 `PrivacyAmountText` 以保持同一张卡一致，未做 P 阶段任何改造。
- **浅色 / 深色 + 液态 / 毛玻璃 / 实色适配**：仍由 `.themeSurface` 一处解析，未写死任何颜色或材质。
- 未引入新框架、新包、新网络请求；未新增 / 删除 Swift 文件。

## 3. 修改文件

| 文件 | 大小（字节） | 改动 |
|---|---|---|
| BusinessView.swift | 23928 | 编排改成四层：`overviewBlock` / `coreBlock` / `manageBlock` / `ledgerBlock` + `blankContent`；新增 `trendSlot`、`heroBlock`；删除原 `incomeSlot`（收入大卡不再点开趋势，趋势改由独立入口卡打开）；`matchedGeometryEffect` 从收入卡移到趋势入口卡；间距改读 `BusinessLayout`。数据查询、口径、动作、sheet、保存、撤销全部未动 |
| BusinessSummaryCard.swift | 3168 | 重写为首屏总览卡：收入（大数字）+ 支出 + 结余三行；不再是按钮、不再打开趋势；沿用 `PrivacyAmountText` / `glassCard(.strong)` |
| BusinessMonthCard.swift | 3081 | 去玻璃（`BentoPanel` → 页面底上一行）；翻月 / 本月 / 脚注 / 无障碍不变 |
| BusinessInfoCards.swift | 7791 | 新增 `BusinessLayout`、`BusinessSectionHeader`、`BusinessTrendEntryCard`；原有 `BusinessBlankCard` / `BusinessResultCard` / `BusinessCustomerCard` / `BusinessInsightCard` 未改 |
| Business-V2-REPORT.md | 本文件 | 报告（资产，不进 Swift 数） |

行数 / 逐行 diff：**NOT RUN**（本环境无 shell / wc / git；上表为 `write_file` 返回的精确字节数）。

## 4. 源码包
- 基线源码包 SHA-256：**NOT RUN**（无 shell / git / zip，无法重新打包与计算；按任务书引用 1833cfcc）。
- Swift 文件数：**113 → 113**（本批未新增、未删除 .swift 文件；113 由 `list_files` 清点）。

## 5. 验证记录（本批实测）
- **Build：PASS**（最后一次 build 成功，编译器无报错、无警告输出）。
- **浅色 + 毛玻璃 首屏截图：PASS**（设备/App 未改动：浅色 + 毛玻璃）。
  - 首屏：页眉「经营」→ 月份行（2026年12月 / 上个月 / 下个月，无玻璃卡）→ 总览卡「收入 ¥0.00 · 共 2 笔，含待收 / 支出 −¥332.34 / 结余 ¥−332.34」→ 分区「核心功能」→ 收入趋势入口 → 连续记账热力图卡。
  - 首屏唯一焦点成立：首屏只有一个金额卡（总览），趋势入口不放金额。
- **月份切换：PASS**。点「上个月」→ 标题「2026年11月」、出现「回到本月」、总览变「收入 ¥0.00 / 这个月还没有记账。/ 支出 −¥0.00 / 结余 ¥0.00」，下面毛利、预算、经营结果同步变 0。切回本月未单独点按（见 NOT RUN）。
- **三核心可达可用：PASS（结构 + 两件实点）**
  - 收入趋势：点「打开收入趋势」→ 整屏「收入趋势 / 近6月 · 近12月 / 近 6 个月合计 / 柱状图 7月–12月 / 按住图表横滑看每个月，往下拖收起 / 收起收入趋势」，与 V1 一致。
  - 连续记账热力图：卡片在页面中正常绘制（无障碍文本「连续记账 0 天，最近 16 周有 1 天记了账，最多的一天记了 2 笔」）。
  - AI 经营分析：点「打开 AI 经营分析」→「AI 经营分析」整页：这 30 天（收款 / 已收 / 待收 / 逾期）、脱敏说明、用本地规则分析、毛利率 / 待收回收率圆环。
- **四层卡片齐全：PASS**（滚动无障碍树逐项核对：核心功能 3 件、经营管理 毛利分析 / 月度预算 / 经营结果 / 现金流预测(+近7天洞察卡)、账务管理 周期记账 / 收款对账 / 本月明细(2 笔) / 客户簿）。
- **底栏无回归：PASS**（截图可见 今天 / 待办 / 日历 / 经营 + 新建，选中态在「经营」）。
- **侧栏：NOT RUN（本批未点开；`Sidebar.swift` / `ContentView.swift` 未编辑，仅页眉「打开侧边栏」按钮在位）**。

### NOT RUN（如实列出）
- 深色模式截图与核对（设备为浅色，本批未改动用户外观设置；结束时仍为浅色）。
- 液态 / 纯白实色材质截图；三材质下经营页逐项核对（本批未改动材质设置；结束时仍为毛玻璃）。
- 侧栏开合与侧栏→设置路径（本批未点按）。
- 「回到本月」按钮点按、下个月点按（只验证了上个月方向）。
- 账本全空状态（`isBlank`）实测：当前账本有 2 笔、预算 ¥5,000，无法回到空状态。
- 有待核销 / 有周期规则时展开「收款对账」「周期记账」面板；本月明细「全部展开」；删除与撤销；语音记一笔；预算 sheet。
- 三核心中的 AI 联网路径（当前未配 Key，走本地规则，与 V1 一致）。
- 逐行 diff / 精确行数统计、源码包 zip 与 SHA-256、git 提交（无 shell / git）。
- 真机物理滚动、Dynamic Type 超大字号、减弱动效与降低透明度开关下的逐项核对。
- 金额隐藏开关（P 阶段，按护栏不测不改）。

## 6. 决策与已知问题（待复审）
- 收入趋势从「收入大卡点开」改为「核心功能里的独立入口卡」：任务书要求三核心独立入口；总览卡因此不再是按钮，首屏只讲收入 / 支出 / 结余。
- 「近 7 天」深墨绿洞察卡不在四层清单里，按「不删任何功能」下沉到经营管理层尾部（现金流预测之后），内容与口径未动；如希望它回到首屏更上面，可单独指示。
- 趋势入口目前仍是一张轻玻璃卡；曾试做「去玻璃的纯文字入口」（可让首屏材质卡 3 → 2），但本次请求的 5 次运行额度已用完、无法截图复核，故**已回退**到已截图的版本，留待下批评估。
- 「结余」为负时显示「¥−332.34」（`Money.text` 现有格式，与经营结果卡一致），未改金额格式器。
- 空状态（`isBlank`）下现在也显示月份切换，其余与原空状态一致（空状态卡 + 预算 / 周期记账 + 客户簿），未加分区标题。
