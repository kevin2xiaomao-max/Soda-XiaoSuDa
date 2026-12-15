# Soda P4 最终收官补充报告（含本轮剪贴板隔离修正）

App 版本：1.0.0 ｜ 备份格式：v6（`BackupFile.currentVersion = 6`）｜ Swift 文件：118（未增删）
本报告是 P4 的**最终口径**，与 `P4-DELIVERY-REPORT.md`、`P4-CLOSE-TEST-REPORT.md` 三份口径一致，覆盖 P4-1～P4-4 与 `P4-4-DATA-REPORT.md` 中被替代的条目。

## 0 版本链条与统一口径（本轮修正）

| 标识 | 含义 | 来源 |
| --- | --- | --- |
| `cbf779d7` | **原始基线**：P3 收官态、P4 任何改动之前的源码包指纹（非 Git SHA，源码包指纹前 8 位） | 项目内 P4 收官补充报告沿用的口径 |
| `19d78005` | **P4 实施起点**：P4-1～P4-4 四批实施时的源码入口快照（非 Git SHA）。P4-1～P4-4 与旧版交付报告把它称作「基线源码包」 | 项目内 P4 报告口径 |
| `00bac897` | **本轮修正起点**：用户在本轮指令中给出的当前提交标识（非本环境产生） | 用户提供 |
| `3eb0b293`（SHA-256 `3eb0b29358f11ea22f7f3d0552810e7f36fd1994579a301a1f8ddcbd21759fdc`） | **补充源码包**：P4 收官补充 + 本轮剪贴板隔离修正之后的最终源码包；SHA-256 由用户提供，前 8 位 `3eb0b293` 即其缩写 | 用户提供；**本环境未独立核实** |

链条：`cbf779d7`（P4 基线，P3 收官态）→ `19d78005`（P4 实施起点，P4-1～P4-4 输入）→ P4-1..P4-4 → `00bac897`（本轮修正起点）→ 本轮修正（剪贴板 Stub + 报告统一）→ 最终源码包（用户提供的 SHA-256 `3eb0b293…`）。
口径统一说明：此前 `P4-DELIVERY-REPORT.md` 把实施起点 `19d78005` 写作「基线源码包」，`P4-FINAL-SUPPLEMENT-REPORT.md` 把 `cbf779d7` 写作「基线」、`19d78005` 写作「实施起点」——两份对同一段起点的叫法不一致；现统一为上表口径：**基线 = cbf779d7，实施起点 = 19d78005，补充源码包 = 3eb0b293**，三者为同一条 P4 链路的不同打包时点，互不替代。三者均为**源码包指纹**，不是 Git 提交号；本环境无 Git、无 shell，无法交叉验证它们之间的内容差异。

## 1 测试精度（DataSafetySelfCheck）

| 项 | 做法 | 证据（自检输出） |
| --- | --- | --- |
| 金额精确 Double | 全字段指纹中金额改输出 `Double.bitPattern`（16 进制），逐位比较；样本含 123.45 / 234.56 / 987.65 / 96 / 2800，以及二进制不精确的 `0.1 + 0.2`（0.30000000000000004） | `导出恢复冷启动逐字段(精确Double/日期) · 金额精确=true … 逐字段差异=无` |
| 日期精确比较 | 指纹中日期改输出 `timeIntervalSinceReferenceDate.bitPattern`，逐位比较；样本含 `.125 / .25 / .5` 小数秒 | `日期精确=true 待办日期精确=true Memo.updatedAt=true`；v1–v5 恢复的账目日期与 ISO 解析期望值 `==` 精确相等 |
| 区分注入异常与真实持久化失败 | `BackupFault.injected(stage)` 归「注入异常」；其它错误归「真实持久化失败」 | 全部 9 条负向用例：`注入异常=true 真实持久化失败=false`（且 stage 与请求一致） |
| 注入后真实落盘仍健康 | 迁移注入失败后正常回填成功；连续 5 次注入失败后同一上下文整份恢复成功 | `故障注入后正常恢复 · 客户=["新客户"]` |
| 无法模拟 | 打印 NOT RUN 行，不计入 PASS | 3 条，见第 8 节 |

自检合计（真机 run，内存库，未触碰真实账本）：**PASS 25/25 · NOT RUN 3（不计入）**。
覆盖：迁移回填 1；导出恢复 1；五阶段注入 5 + 故障后正常恢复 1；v1–v5 及校验 8；清空事务 1；CSV 4；提醒隔离 4。

## 2 清空文案（ProfileView 确认框，未改）

新文案：「客户、账目、待办、备忘、周期规则、配送单和临期货这七类数据都会被删掉，没法恢复；待办提醒也会一并撤掉。AI 服务的 Key 配置、主题与外观、隐私显示这些设置会保留，不用重新设置。」
- 行为未改：`Button("全部清空", role: .destructive) { clearAll() }`、取消 `Button("算了", role: .cancel) {}` 空闭包；`clearAll()` 成功才 `seeded = false` + 成功触感，失败 `SaveHelper.report` 不置 seeded、不跳成功反馈。
- 真机（23:53:18 run）：设置 → 数据管理 → 清空全部数据，确认框元素表 `[0] 清空全部数据？ / [1] 新文案 / [2] 全部清空`；**未点「全部清空」**，真实账本与演示数据未动。

## 3 提醒测试（隔离环境，无固定 PASS）

- 固定 PASS `notifyContractNote()` 已删除；合计只统计真实执行断言的 25 项。
- `ReminderBackend` 协议 + 默认 `SystemReminderBackend`（包 `UNUserNotificationCenter.current()`，生产行为不变）；`Reminders.rescheduleAll(_:backend:)`、`BackupFile.apply/wipe(..., reminderBackend:)` 支持注入。
- 自检用 `StubReminderBackend`（内存待挂列表 + 授权状态 + 撤除 / 新增记录，带锁），**不触碰系统通知中心**：仅撤 `todo-` 前缀（晨报保留）、清空失败不撤提醒、清空成功撤提醒、恢复重排（授权排新 / 拒绝只撤不排）4 项全 PASS。

## 4 CSV 补测（复制 / 文件 / 预览期间切换隐藏）

- 预览页同一路径：`Backup.copyToPasteboard(_:backend:)`、`Backup.writePreviewFile(text:named:)`（临时目录同路径原子覆盖，CSV 带 BOM）；`ExportPreviewView` 的复制 / 写文件都改调这两处，**预览页实际复制行为不变**（默认后端仍是 `UIPasteboard.general`）。
- **本轮修正（剪贴板自检隔离）**：新增可注入 `PasteboardBackend`（生产 `SystemPasteboardBackend` 写 `UIPasteboard.general`）；自检用 `StubPasteboardBackend`，明文与隐藏 CSV 均在 Stub 中写入、读回、逐字比较；「预览期间切换隐藏」的前后两次复制也都走 Stub。自检代码路径**零 `UIPasteboard` 调用**，不读取、不覆盖、不清空用户真实剪贴板；此前「隔离剪贴板」实为操作真机剪贴板的错误实现与命名已删除。详见 `P4-CLOSE-TEST-REPORT.md`。
- `ExportPreviewView` 的 `stableFileName`：文件名只在本次预览定一次，隐藏开关切换重算 body 时仍写同一路径。
- 自检 4 项 CSV（25/25 中的 4 项）：
  1. `CSV 隐藏不绕过 · 遮罩=true 无明文金额=true 明文档正常=true 行数一致=true`
  2. `CSV 复制内容(Stub 剪贴板隔离) · 明文档一致=true 隐藏档一致=true 无明文残留=true 写入=2 读回=2`
  3. `CSV 文件内容(临时文件) · 落盘=true BOM=true 内容一致=true 无明文残留=true`（读原始字节核对 UTF-8 BOM）
  4. `CSV 预览期间切换隐藏无残留 · 切换前有明文=true 明文档复制=true 同路径覆盖=true 文件无明文=true 剪贴板(Stub)无明文=true 无多余文件=true`
- 真机（23:53:05 run，隐藏=开）：设置 → 导出 CSV，预览标题「CSV 预览」，页眉 `[1] 把 CSV 存成文件 / [2] 复制 / [3] 关闭导出`，截图金额列全部 `••••`；存文件按钮出现（稳定文件名落盘成功）。

## 5 本轮改动（只修测试副作用，不重新实施 P4）

1. `Business.swift`：新增 `PasteboardBackend` / `SystemPasteboardBackend`；`Backup.copyToPasteboard(_:backend:)` 可注入（默认系统剪贴板）。
2. `DataSafetySelfCheck.swift`：新增 `StubPasteboardBackend`；6b / 6d 改用 Stub 写入、读回、比较；删掉 4 处 `UIPasteboard.general` 调用与「隔离剪贴板」错误命名。
3. `App.swift`：仅取证期临时无条件跑自检，**已还原**。
4. 未改：备份格式 v6、数据模型、迁移、恢复、提醒生产后端、主题 / 侧栏 / 导航 / AI / 金额 UI；未执行真实账本清空；未启动 P5。

## 6 Build 与 CI

- **Build PASS**：最终源码（`App.swift` 已还原 `-p4-tests` 门控，grep `TEMP-` 0 命中）本地 build 工具编译通过（Swift 5 模式、minimal strict concurrency、-Onone、未改 build setting）。取证版（临时无条件）同样 Build PASS。
- **CI：NOT RUN**（环境无流水线、无 shell）。

## 7 源码包 SHA-256 核实结论（NOT RUN）

- 用户提供的值：`3eb0b29358f11ea22f7f3d0552810e7f36fd1994579a301a1f8ddcbd21759fdc`（64 位十六进制，格式合法）。
- **对应源码包文件**：**无法确认**。本环境无 shell、不能读取宿主源码目录或打包；项目 assets 内只有 `.md` 报告与 `voice_tests.json`，**不存在任何源码归档文件可供哈希**；该值也未附带文件名、打包命令或时间戳。
- **对应版本**：**无法绑定**。项目版本口径（App 1.0.0 / 备份 v6 / 118 个 .swift）只能说明内容构成的预期，不能证明与该哈希的源码包一一对应；本轮修正后的最终源码包尚未被任何一方重新哈希。
- **计算环境**：**未知**（用户侧计算；非本环境计算）。
- **结论**：**NOT RUN（独立核实）**。本报告只把该值记录为「用户提供的 SHA-256」，**不把它冒充独立验证结果**；独立核实需宿主侧对最终源码包计算哈希并回传。

## 8 NOT RUN 全列（含分级）

- **L3（宿主/环境不可得）**：源码包 SHA-256 独立核实（见第 7 节）；CI 流水线。
- **L3（本轮新增）**：系统侧 UIPasteboard 读写审计计数（无埋点工具；剪贴板零读写为源码级 + Stub 计数证据，见 `P4-CLOSE-TEST-REPORT.md` 第 2 节）。
- **L3（真机路径，护栏不执行）**：真机「全部清空」成功执行与系统通知中心待挂请求实际撤除；真机整链 备份 JSON 导出 → 杀进程冷启动 → 导入 → 覆盖恢复 → 逐字段对比；真实旧备份文件导入；AI Key 实际保留（当前未填 Key）。
- **L2（仅内存库/隔离桩）**：真实磁盘满 / 只读库导致的真实持久化失败；真实旧库失败回滚；系统通知中心（全部提醒测试为隔离桩）；清空写盘失败真机弹窗。
- **L1（系统弹层不可驱动）**：清空确认框「算了」按钮点击；CSV「把 CSV 存成文件」分享面板实际分享；预览打开期间在真机 UI 切换隐藏（由隔离自检 `CSV 预览期间切换隐藏无残留` 覆盖）。
- **L1（run 配额）**：隐藏开关拨回关后的冷启动今天页截图复核（拨回已在步骤元素表确认 `隐藏收款金额 = "0"` 并写入 UserDefaults）。
- 自检副作用：只在 `-p4-tests` 启动参数下运行；**本轮起不再触碰真实剪贴板 / 系统通知中心**；仓库内无临时取证代码。
