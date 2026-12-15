# P4 数据安全连续收官 · 交付报告

基线源码包：19d78005（非 Git SHA）｜ App 版本：1.0.0 ｜ 备份格式版本：v6（`BackupFile.currentVersion`）
Swift 文件：116 → **118**（新增 `DataSafety.swift`、`DataSafetySelfCheck.swift`）

## 一、四批报告索引
- P4-1 数据身份化 v6：`P4-1-DATA-REPORT.md`
- P4-2 恢复 ID 化与回滚：`P4-2-DATA-REPORT.md`
- P4-3 清空：`P4-3-DATA-REPORT.md`
- P4-4 CSV 隐藏不绕过 + 冷启动逐字段对比：`P4-4-DATA-REPORT.md`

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
- 迁移失败回滚（内存库注入）：`失败注入回滚=true 回填=1 重启后同编号=true 再跑写入=0`。
- 五阶段故障注入（delete / insertCustomers / insertEntries / insertOthers / save）：全部 `抛出=true 差分=无 残留=false`；五连败后正常恢复 PASS。
- 清空事务（内存库注入）：`失败注入回滚=true 差分=无 成功后空库=true`。
- 自检合计：**19/19 PASS**（全部内存库，不动真实账本、不删重建数据库）。

## 四、Build
- 最终 Build：**PASS**（删除临时取证打印后最后一次编译成功；118 个 .swift；Swift 5 模式、-Onone、设置未改）。
- 运行：冷启动无崩溃；迁移回填、CSV 隐藏预览、清空确认文案三项真机取证通过。

## 五、改动清单（Swift，10 文件）
1. `Models.swift`：`Customer.uid: String?` + init 自动生成；`Memo.init(updatedAt:)`。
2. `DataSafety.swift`（新）：`CustomerMigration.backfill`（回填 / 不重复写 / 失败回滚）。
3. `DataSafetySelfCheck.swift`（新）：19 项内存库自检（含故障注入、v1–v5 兼容、CSV 遮罩）。
4. `LaunchGate.swift`：开库后执行迁移回填 + 失败提示。
5. `Business.swift`：`Backup.json`（uid/phone/customerID/updatedAt/版本常量）；`Backup.csv(entries:maskAmounts:)` 隐藏遮罩。
6. `BackupFile.swift`：v6 快照行结构、`currentVersion=6`、删数据前校验（重复/歧义/悬空）、`apply` 事务+故障注入点、`wipe` 事务+`rescheduleAll([])`。
7. `Privacy.swift`：`scrubbed(_:when:)` 显式档位擦除。
8. `ProfileView.swift`：清空确认文案（保留 Key）；`ExportPreviewView` `.task(id: text)` 同步重写文件。
9. `GlobalSearchView.swift`：客户搜索含电话、地址。
10. `App.swift`：`-p4-tests` 启动参数入口（同 `-voice-tests` 模式）。
未改：底座主题/导航/金额 UI/AI/模型字段语义（金额、日期、分类等一律未动）、真实账本未删未重建。

## 六、源码包 SHA-256
- **NOT RUN（L3）**：本环境无 shell、无法读取/打包宿主源码文件，不能计算源码包 SHA-256；需宿主侧打包后计算。

## 七、NOT RUN 分级
- **L0 已完成**：Build PASS；冷启动稳定；真机迁移回填幂等（两次冷启动证据）；内存库自检 19/19；真机 CSV 隐藏预览截图；真机清空确认文案截图。
- **L1 部分/源码级**：CSV 复制与存文件读取（共用同一遮罩 text，未读剪贴板/导出文件）；清空确认框取消按钮（空闭包，按钮不入元素表未点）；`ExportPreviewView` 打开期间切换隐藏开关的实时重写。
- **L2 仅自检/未真机**：迁移失败回滚、五阶段故障注入、v1–v5 兼容、同名歧义/重复/悬空拒绝、导出恢复冷启动逐字段（均内存库）；清空失败回滚。
- **L3 未运行**：源码包 SHA-256；真机通知中心在清空成功后 `rescheduleAll([])` 撤除待挂请求的实观察；真机整链备份 JSON 导出→杀进程→冷启动→导入→滑块覆盖恢复→逐字段对比；真机清空成功执行；真实旧备份文件导入；AI Key 实际保留（当前未填 Key）。
