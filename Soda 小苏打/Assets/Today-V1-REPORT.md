# Soda V1｜Today 工作台视觉整改 实施报告

基线：源码包 72e1341a / 提交 0d87905（按任务书引用；本环境无 git，未重新打包校验）
日期：2026-12-15

## 1. 实施内容（V1 只做 Today 首屏结构 + 视觉节奏）

### 首屏两个焦点
1. **收款主卡（第一焦点）**：`TodayHeroCard` + `TodayHeroActions` 原样保留：金额、眼睛/折角、本月增减胶囊、副文、当日支出、记收入/记支出；仍走 `.heroCard()`（`.keyCard` + 静态高光），未加传感器、未加高斯模糊。
2. **今日待办（第二焦点）**：`TodayAgendaCard` 升为整行普通卡片（`.glassCard(.light)` → `.normalCard`），直接展示最近 3 件待办；行内点按勾掉（复用 `toggle` 与同一颗 `CheckCircle`），抬头「查看全部」与底部「还有 N 件 · 查看全部」打开原来的放大详情（`TodayAgendaZoomRows`：逐件勾掉、全部展开、长按删除）。原来的完成/查看/全部展开/删除能力全部保留。

### 周视图降权（不删功能）
- `TodayWeekCard` 去掉玻璃卡底，直接落在页面底上；`WeekStrip` 格高 58→50，`WeekBars` 柱高 30→20。
- 周条仍支持选日、上下周、回到今天、收款柱与无障碍标签；`TodayDayCaption` 字号降为 `.caption`。
- `WeekStrip.dayHeight` / `WeekBars.barHeight` 均为带默认值的新参数，待办页 `WeekStrip` 调用不受影响。

### 其他经营卡片下沉（全部保留入口）
首屏之后顺序：待收横幅（及展开明细/催款面板）→ 晨报 + 当天明细（两列便当格）→ 今天要送 → 临期货 → 节日倒计时。`detailCard` 移入与晨报同一行 `BentoRow`，原有放大详情（`zoom.entries`）不变。

### 统一节奏与表面
- 新增 `TodayLayout`：`gap = Radius.gap (12)`、`paddingH = 16`、`paddingV = 14`；TodayView 内卡间距统一 12；卡片内距沿用 16/14（列表行 `CardLine` 仍 16/12）。
- 同屏玻璃卡数量：首屏由「周条卡 + 主卡 + 待收 + 晨报 + 待办」降为「主卡 + 待办」两张卡面（+ 卡下两颗动作胶囊），周条不再套玻璃。
- 所有表面仍走 `themeSurface` / `glassCard` / `heroCard` 统一入口，三材质映射与降透明度逻辑未改。

## 2. 修改文件

| 文件 | 大小（字节，环境无 wc，行数/diff NOT RUN） | 改动 |
|---|---|---|
| TodayView.swift | 43888 | ready 内容重排：主卡 → 今日待办 → 待收 → 晨报+明细 → 配送 → 临期 → 节日；传入待办标题/空文案/onToggle；DealIn 索引顺延；未改数据、查询、计算、状态、刷新、导航 |
| TodaySummary.swift | 9797 | 新增 `TodayLayout`；`TodayWeekCard` 去玻璃、降柱高/格高；`TodayDayCaption` 降字号；Hero/Morning/MonthDeltaPill/HeroActions 未改 |
| TodayAgenda.swift | 11479 | `TodayAgendaCard` 改为第二焦点整行卡（预览 3 件 + 行内勾选 + 查看全部入口）；新增私有 `TodayAgendaFocusRow`；`TodayZoomRow` / `TodayAgendaZoomRows` 未改 |
| WeekStrip.swift | 14112 | 仅新增默认参数 `WeekStrip.dayHeight = 58`、`WeekBars.barHeight = 30`（默认值保持待办页原样） |
| Today-V1-REPORT.md | 本文件 | 报告 |

## 3. 拆分前后文件结构
- 基线已按职责拆为 4 个 Today 文件：`TodayView.swift`（状态/查询/计算/动作/编排）、`TodayHeader.swift`（页眉）、`TodaySummary.swift`（周条/日期/主卡/晨报）、`TodayAgenda.swift`（待办卡/放大行）、`TodayReceivables.swift`（待收横幅/催款卡/明细/行）。本环境未对 `TodayView.swift` 再次拆文件（避免复制状态或改私有成员访问级别，保持纯结构）。
- V1 后职责不变，仅 `TodayAgenda.swift` 增加第二焦点卡与行视图（同一文件，不新增数据源）。未复制第二套数据源，未改 Repository/SwiftData。

## 4. 护栏核对
- 未删任何现有功能/入口；未改 SwiftData、Repository、保存逻辑；未改 AI/OCR/语音链；未改 T0–T4 主题底座（ThemeTokens/Glass/VisualFX/Theme 未改）；未改 2-C0/2-C1 侧栏几何与底栏；未改全局主题色和三材质定义；未引入新框架/服务器/Agent。
- 金额明文隐藏（P 阶段）：未修改 `Privacy.swift` 与藏金额逻辑，仅记录。

## 5. 验证记录
- Build：PASS（无报错；编译器未输出警告）。
- 浅色 + 跟随系统设备 + 毛玻璃：截图通过（首屏：周条低权重 + 收款主卡 + 动作胶囊 + 今日待办卡；待收/晨报/明细/节日位于首屏之后）。
- 切换日期：12月16日 → 标题「当日收款」、日期行、待办卡「这天待办 / 这天没有要做的事。」、回到今天按钮正常。PASS
- 今日待办查看：点「查看全部待办」→ 放大详情「要做的事 / 今天没有要做的事 / 点一下勾掉；长按可以删除。」正常。PASS
- 侧栏开合与设置导航：打开侧边栏 → 设置 → 回到今日路径可用，侧栏 78% 几何未动。PASS（未改）
- 无障碍树：首屏元素含主卡、动作、待办查看按钮、待收、晨报、当天明细（2 笔/收 ¥0.00/支 ¥332.34）、节日（还有 53 天是春节）。PASS

### NOT RUN（未实测）
- 深色模式截图与核对（设备为浅色，未改动用户持久外观设置）。
- 液态 / 纯白实色材质截图；三材质下 Today 首屏逐项核对。
- 有待办数据时的行内勾选完成 + 动画；滚动到下沉卡片并点按操作；下拉刷新/回前台跨零点；配送/临期/待收催款/放大明细交互；金额隐藏（P 阶段，不测不改）。
- 逐行 diff / 精确行数统计、源码包 zip 与 SHA-256、git 提交记录（本环境无 shell/git）。
- 真机物理滚动与 Dynamic Type 超大字号逐项核对。

## 6. 已知问题 / 待复审
- 空待办时大数字「没有」与右侧空说明同一行 baseline 对齐，可用但可再评估文案。
- 今日待办卡预览上限 3 件，超出走「查看全部」，如需更多首屏展示可调 `previewCount`。
- 未接入任何 P 阶段隐私改造；留在后续批次。
