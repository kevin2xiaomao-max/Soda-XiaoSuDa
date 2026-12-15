# P4 数据安全连续收官 · 交付报告（口径已与最终补充报告统一）

App 版本：1.0.0 ｜ 备份格式版本：v6（`BackupFile.currentVersion = 6`）｜ Swift 文件：116 → **118**（P4 新增 `DataSafety.swift`、`DataSafetySelfCheck.swift`，此后未再增删）

## 〇、版本链条与统一口径（本轮修正）

- `cbf779d7`：**原始基线**（P3 收官态、P4 改动之前，源码包指纹，非 Git SHA）。
- `19d78005`：**P4 实施起点**（P4-1～P4-4 的源码入口快照，非 Git SHA）。本报告旧版把 `19d78005` 叫作「基线源码包」，与 `P4-FINAL-SUPPLEMENT-REPORT.md` 的叫法不一致；现统一为 **基线 = cbf779d7，实施起点 = 19d78005**。
- `00bac897`：本轮收官修正的起点提交（用户提供）。
- `3eb0b293`：**补充源码包**（收官补充 + 剪贴板隔离修正后的最终源码包）；完整 SHA-256 为 `3eb0b29358f11ea22f7f3d0552810e7f36fd1994579a301a1f8ddcbd21759fdc`，**由用户提供，本环境未独立核实**，见第六节。

最终口径文件：`P4-FINAL-SUPPLEMENT-REPORT.md`（最终补充）、`P4-CLOSE-TEST-REPORT.md`（本轮剪贴板隔离测试报告）。本报告与二者一致。

## 一、四批报告索引
- P4-1 数据身份化 v6：`P4-1-DATA-REPORT.md`
- P4-2 恢复 ID 化与回滚：`P4-2-DATA-REPORT.md`
- P4-3 清空：`P4-3-DATA-REPORT.md`
- P4-4 CSV 隐藏不绕过 + 冷启动逐字段对比：`P4-4-DATA-REPORT.md`（其中「隔离剪贴板」措辞已由收官补充与本轮修正作废，见 `P4-CLOSE-TEST-REPORT.md`）

## 二、字段映射（v5 → v6）
| 区块.字段 | v1–v5 | v6 | 恢复处理 |
| --- | --- | --- | --- |
| customers[].uid | 无 | 客户持久 UUID 字符串 | 空 → init 生成新 UUID；非空原样；重复 → 删数据前拒绝 |
| customers[].phone | 无 | 联系电话（空串） | 空 → nil |
| entries[].customerID | 无 | 客户 uid（空串=散客） | 非空按 uid 挂账；悬空 → 拒绝；空 → 退回按名字（旧版规则） |
| entries[].customer | 客户名 | 仍写（兼容旧版读者） | 无 ID 且同名多客户 → 拒绝；查无此人 → 散客计数 |
| memos[].updatedAt | 无 | 最后修改时间 | 空 → 取 createdAt |
| 根 version | 1–5（无写按 1） | `BackupFile.currentVersion`(6) | >6 拒绝；导出与校验同一常量 |
| recurringRules[].uid / 其余字段 | 已有 | 不变 | 原样 |

## 三、迁移与回滚证据
- 真机旧库回填：首次冷启动回填 8 位客户，最小 createdAt 客户 uid `3F860E6C-C569-4EED-92A2-6B7CF2CCCCEB`；再次冷启动回填 0 条、同一 uid 不变（重启不变、幂等）。
- 迁移失败回滚（内存库注入）PASS；五阶段故障注入（delete / insertCustomers / insertEntries / insertOthers / save）全部 `注入异常=true 真实持久化失败=false 差分=无 残留=false`；五连败后正常恢复 PASS。
- 清空事务（内存库注入）PASS；成功后空库 PASS。提醒隔离 4 项与 CSV 4 项见 `P4-FINAL-SUPPLEMENT-REPORT.md` 第 3、4 节。
- 自检合计：P4-1～P4-4 轮次记录为 **19/19 PASS**（旧口径，已被替代）；收官补充后为 **PASS 25/25 · NOT RUN 3（不计入）**，本轮剪贴板隔离修正后再次真机 run 仍为 **PASS 25/25 · NOT RUN 3**。全部内存库，不动真实账本、不删重建数据库。

## 四、Build
- P4-1～P4-4 轮次：Build PASS；真机冷启动无崩溃；迁移回填、CSV 隐藏预览、清空确认文案三项真机取证通过。
- 收官补充轮次：Build PASS（临时无条件取证已还原）。
- **本轮修正（剪贴板隔离）**：取证版 Build PASS；**最终源码（`App.swift` 已还原 `-p4-tests` 门控，grep `TEMP-` 0 命中）本地 Build PASS**；Swift 5 模式、minimal strict concurrency、-Onone、未改任何 build setting。

## 五、改动清单（Swift）

**P4 本体（10 文件）**
1. `Models.swift`：`Customer.uid: String?` + init 自动生成；`Memo.init(updatedAt:)`。
2. `DataSafety.swift`（新）：`CustomerMigration.backfill`（回填 / 不重复写 / 失败回滚）。
3. `DataSafetySelfCheck.swift`（新）：内存库自检。
4. `LaunchGate.swift`：开库后执行迁移回填 + 失败提示。
5. `Business.swift`：`Backup.json`（uid/phone/customerID/updatedAt/版本常量）；`Backup.csv(entries:maskAmounts:)` 隐藏遮罩。
6. `BackupFile.swift`：v6 快照行结构、`currentVersion=6`、删数据前校验、`apply` 事务+故障注入点、`wipe` 事务+`rescheduleAll([])`。
7. `Privacy.swift`：`scrubbed(_:when:)` 显式档位擦除。
8. `ProfileView.swift`：清空确认文案；`ExportPreviewView` `.task(id: text)` 同步重写文件。
9. `GlobalSearchView.swift`：客户搜索含电话、地址。
10. `App.swift`：`-p4-tests` 启动参数入口。

**收官补充（4 文件）**
1. `Business.swift`：`ReminderBackend`/`SystemReminderBackend`、`Reminders.rescheduleAll(_:backend:)`、`Backup.copyToPasteboard`、`Backup.writePreviewFile`。
2. `BackupFile.swift`：`apply`/`wipe` 增加 `reminderBackend`（默认系统后端）。
3. `ProfileView.swift`：清空文案（七类 + 提醒 + 保留 Key/主题/隐私）；`ExportPreviewView` 共享入口 + `stableFileName`。
4. `DataSafetySelfCheck.swift`：位精确金额/日期、注入异常与真实失败分类、CSV 复制/文件/切换、隔离提醒桩 4 项、3 条 NOT RUN、删除固定 PASS。

**本轮修正（2 文件 + 1 处已还原）**
1. `Business.swift`：新增 `PasteboardBackend` / `SystemPasteboardBackend`；`Backup.copyToPasteboard(_:backend:)` 可注入（默认仍写 `UIPasteboard.general`，预览页复制行为不变）。
2. `DataSafetySelfCheck.swift`：新增 `StubPasteboardBackend`；CSV 复制与预览切换隐藏用例改为 Stub 写入/读回/比较；删除 `UIPasteboard.general` 调用与「隔离剪贴板」错误实现。
3. `App.swift`：仅取证期临时无条件跑自检，已还原（最终与基线一致）。

**未改**：备份格式、数据模型、迁移、恢复、提醒生产后端、主题 / 侧栏 / 导航 / AI / 金额 UI；未执行真实账本清空；未启动 P5。

## 六、源码包 SHA-256
- 用户提供值：`3eb0b29358f11ea22f7f3d0552810e7f36fd1994579a301a1f8ddcbd21759fdc`（64 位十六进制）。
- **核实：NOT RUN（L3）**。本环境无 shell，无法读取宿主源码目录打包或计算哈希；项目 assets 内不存在源码归档文件；该值未附带源码包文件名、打包命令或计算时间，**对应源码包文件 / 版本 / 计算环境无法确认**。只记为「用户提供的 SHA-256」，不当作独立验证结果。
- 旧版本节的「NOT RUN：需宿主侧计算」结论不变，只是补上用户提供值并明确未核实。

## 七、NOT RUN 分级（与最终补充报告第 8 节一致）
- **L0 已完成**：最终源码 Build PASS；冷启动稳定；真机迁移回填幂等；内存库自检 PASS 25/25（含剪贴板 Stub 2 项）；真机 CSV 隐藏预览截图；真机清空确认文案截图。
- **L1 部分/源码级**：清空确认框取消按钮（空闭包，不入元素表未点）；`ExportPreviewView` 打开期间真机 UI 切换隐藏（由隔离自检覆盖）；CSV 分享面板实际分享。
- **L2 仅自检/隔离桩**：迁移失败回滚、五阶段故障注入、v1–v5 兼容、同名歧义/重复/悬空拒绝、导出恢复冷启动逐字段、清空失败回滚（内存库）；真实磁盘满 / 只读库；系统通知中心（全部提醒为隔离桩）。
- **L3 未运行**：源码包 SHA-256 独立核实（宿主侧）；CI 流水线；真机通知中心撤除实观察；真机整链备份导出→杀进程→导入→滑块恢复→逐字段对比；真机清空成功执行；真实旧备份文件导入；真实旧库失败回滚；AI Key 实际保留（未填 Key）；系统侧 UIPasteboard 读写审计计数。
