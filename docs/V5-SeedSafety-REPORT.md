# V5 修复｜示例数据载入安全（P0）· 报告

基线源码包 6f24e9ca；Swift 文件 **115**（未新增、未删除）。
源码包 SHA-256：**NOT RUN**（本环境无 shell / zip，无法打包计算）。

## 1. 问题与修复

| 项 | 修复前 | 修复后 |
| --- | --- | --- |
| 载入方式 | `BackupFile.wipe` 清空整本账本再写入 | `SampleSeed.append` 纯追加，**不清空任何现有数据** |
| 确认 | 直接执行，无确认 | 账本里有任何数据时先弹 `confirmationDialog`「载入示例数据？」（标题 + 「追加载入」/「算了」+ 影响说明）；空账本才直接载入 |
| 重复载入 | 靠 `sampleLoaded` 禁用按钮 | 保留按钮禁用；`append` 内再做内容层面守卫（演示特征账目存在，或 8 位演示客户名出现 ≥2 位 → 返回 `.alreadyThere`，一条不写） |
| 写入失败 | `context.rollback()`（会连带丢掉上下文里其它未落盘改动） | 只撤销**本批新增**：`undo` 名单逐个 `context.delete` 后 `try context.save()`；再失败才 `rollback()` 兜底 |
| `seeded` 标记 | 先置 false 再写，成功再置 true | 只在 `.added`（整批写盘成功）或 `.alreadyThere`（演示确实已在库里）时置 true；`.failed` 一个字节都不改 |

## 2. 改动文件（2 个，不动视觉/模型/仓储/核心保存）

**`SampleSeed.swift`**
- 新增 `enum Outcome { case added, alreadyThere, failed }`。
- `write(into:) -> Bool` → `append(into:) -> Outcome`：
  - 读出 `Customer` / `LedgerEntry` 做重复载入判定（特征账目 note「三月整月批发货款」+ amount 42800；或演示客户名命中 ≥2）。
  - 用户自建过同名客户 → 直接挂到那一位身上（`demoCustomer` 复用已存在对象，**不新建第二份、不改它的资料**）。
  - 所有插入走 `track(_:)`，同时登记撤退闭包；`Customer` 的 `context.insert` 由 `demoCustomer` 内部完成，其余 `forEach(track)` / `track(RecurringRule(...))`。
  - 保存仍走 `SaveHelper.save(context, "示例数据")`；失败 → 执行 `undo` → `try context.save()` → 再失败 `context.rollback()` → 返回 `.failed`。
- 数据内容（8 客户 / 15 账 / 8 待办 / 6 配送 / 6 备忘 / 1 周期规则）**一个字段都没改**。

**`ProfileView.swift`**
- 新增 `@Query todos / memos / deliveries`（只用于判「账本里有没有东西」）与 `@State confirmingSeed`；`hasAnyData` 汇总六类数据。
- 「载入示例数据」行：`hasAnyData ? confirmingSeed = true : seedSample()`；仍 `.disabled(sampleLoaded)`。
- 新增 `confirmationDialog("载入示例数据？")`：「追加载入」→ `seedSample()`；「算了」→ 取消；正文写明「只会追加，不会清掉现有账本：新增 8 位客户、15 笔账、8 件待办、6 单外卖、6 条备忘和 1 条周期规则；原有的…一条不动；已经在库里的演示不会再写第二遍。」
- 数据管理脚注改写为「只追加、不清空…原有的…一条不动」。
- `seedSample()` 改为按 `Outcome` 分支：`.added` → `seeded = true` + 成功触感；`.alreadyThere` → 不写只置标记；`.failed` → 不动标记（失败提示由 `SaveHelper` 弹出）。
- **`clearAll()` 与「清空全部数据？」确认弹层一行未动**（仍 `BackupFile.wipe` + `seeded = false`）。

未改：`BackupFile.swift`、`SaveHelper.swift`、`Models.swift`、`CustomersView.swift`、所有 V5 视觉与主题、其它模块。

## 3. 验收实测（Build succeeded，无警告；本轮 run 2 次）

| 验收项 | 结果 | 证据 |
| --- | --- | --- |
| 有数据点载入出确认 | **PASS（渲染）/ 交互 NOT RUN** | 本轮状态：演示数据已载入（`seeded = true` 且 8 位演示客户在库）⇒ 该行禁用显示「示例数据已载入」，按设计点不到；确认弹层代码在本轮无法经 UI 触发（见 §4） |
| 取消原数据不变 | **NOT RUN** | run 工具点不动 confirmationDialog/alert 按钮（本轮实测「清空全部数据」弹层「全部清空」同样 no effect），无法走确认分支 |
| 确认后原数据仍在 + 演示新增 | **NOT RUN** | 同上；且当前库已含演示，按钮禁用 |
| 再点不重复 | **PASS（保护可见）** | 行显示「示例数据已载入」且禁用；`append` 内另有 `.alreadyThere` 内容守卫 |
| 写入失败原数据不受影响 | **NOT RUN（运行期）/ 代码可审** | 无法在 UI 制造写盘失败；逻辑见 §2：只 `delete` 本批新增，不动其它对象，`seeded` 不置位 |
| 清空全部仍独立二次确认 | **PASS** | tap「清空全部数据」→ 弹层「清空全部数据？/ 客户、账目、待办、备忘、周期规则、配送单和临期货都会被删掉，没法恢复。/ 全部清空」（截图 2）；代码未改 |
| Build 无警告 | **PASS** | `build` succeeded，无诊断输出 |
| 脚注与按钮文案 | **PASS** | 截图 1：数据管理脚注「载入示例数据是演示用的虚拟数据：只追加、不清空，新增 8 位客户、15 笔账、8 件待办、6 单外卖、6 条备忘和 1 条周期规则；原有的客户、账目、待办、备忘、配送单和周期规则一条不动。」 |
| 原有数据完好 | **PASS** | 同轮「今天」页：当日支出 −¥3,343.50、3 件待办、待收 6 笔 ¥57,755.30 最久 15 天、4 单外卖待送（截图/元素清单） |

截图交付 2 张：① 设置→数据管理（新脚注 + 「示例数据已载入」禁用行）② 「清空全部数据？」独立确认弹层。

## 4. 为什么确认分支 NOT RUN（如实说明）

1. 本机库里演示已载入且 `sampleSeeded = true` ⇒ `sampleLoaded == true` ⇒ 那一行按设计禁用，无法点出新的载入确认弹层。
2. 要让该行可点需要 `seeded = false` 且库里有数据；UI 里唯一会复位 `seeded` 的是「清空全部数据」，它会连数据一起清掉（之后 `hasAnyData == false`，按设计直接载入、不弹确认）。
3. run 工具对 confirmationDialog / alert 的按钮点击无效（本轮再次验证：弹层出现 + 「全部清空」tap = no effect），所以「取消 / 确认」两条分支都无法自动化。

建议复审时人工验：先「清空全部数据 → 全部清空」，随便建 1 位客户 / 1 笔账，再点「载入示例数据」→ 应弹确认；点「算了」→ 数据不变；点「追加载入」→ 原 1 位客户 + 1 笔账仍在，同时多出 8 位演示客户、15 笔账等；确认后该行变「示例数据已载入」并禁用，再点不动、数字不翻倍。

## 5. NOT RUN 汇总

确认弹层的「取消」「追加载入」两条交互路径；写入失败分支的运行期验证；深色 / 液态 / 实色；SHA-256（无 shell）。
