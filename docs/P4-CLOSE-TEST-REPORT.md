# Soda P4 收官修正 · 测试报告（剪贴板自检隔离）

定位：只修**测试副作用**与**交付报告口径**，不重新实施 P4；不改备份格式、数据模型、迁移、恢复、提醒、CSV 预览页的生产行为。
本轮起点：用户给出的当前提交 `00bac897`｜ App 版本 1.0.0 ｜ 备份格式 v6（`BackupFile.currentVersion = 6`）｜ Swift 文件 118（未增删）。
基线/起点/源码包关系见 `P4-FINAL-SUPPLEMENT-REPORT.md` 第 0 节（本轮统一口径）。

## 1 改动（源码，仅 2 个文件 + 1 处取证临时改已还原）

| 文件 | 改动 | 生产行为 |
| --- | --- | --- |
| `Business.swift` | 新增 `@MainActor protocol PasteboardBackend { write(_:); read() -> String? }` 与 `SystemPasteboardBackend`（仍写 `UIPasteboard.general`）；`Backup.copyToPasteboard(_:backend:)` 的 `backend` 为可选默认参数，`nil` 时用系统后端 | **不变**：`ProfileView.ExportPreviewView.copyText()` 仍调 `Backup.copyToPasteboard(text)`，就是 `UIPasteboard.general.string = text` |
| `DataSafetySelfCheck.swift` | 新增 `StubPasteboardBackend`（内存槽 + 写入/读回计数）；6b、6d 两项 CSV 用例改为写入 / 读回 Stub；删除自检里对 `UIPasteboard.general` 的 4 处调用与「隔离剪贴板」的错误命名 | 无（自检只在 `-p4-tests` 下跑） |
| `App.swift` | 仅取证期把 `-p4-tests` 门控临时改成无条件以抓取自检日志，取证后**已还原**；还原后 grep `TEMP-` 0 命中 | 不变 |

说明：`copyToPasteboard` 的 `backend` 用「可选 + 默认 nil、函数体内取 `SystemPasteboardBackend()`」而非常量默认值——常量默认值在 Swift 5 的非隔离上下文求值，会触发 `call to main actor-isolated initializer 'init()' in a synchronous nonisolated context` 编译错误；改为可选参数后编译通过，调用方与语义不变。

自检中现存 `UIPasteboard` 字样只在两处注释（第 15、991 行），**代码路径零调用**：不读、不写、不清空用户真实剪贴板。

## 2 剪贴板隔离验收

- 生产实现：`SystemPasteboardBackend.write` → `UIPasteboard.general.string = text`（原实现一字不差地移入）；`read()` → `UIPasteboard.general.string`。
- 自检：6b 与 6d 各建一个 `StubPasteboardBackend`，明文 CSV 与隐藏 CSV 均在 Stub 中**写入 → 读回 → 逐字比较**；6d 在「预览期间切换隐藏」前后各写一次、各读一次，核对切换前是明文、切换后是遮罩且无明文残留，并断言 Stub 写入 2 次 / 读回 2 次。
- 自检不再有「隔离剪贴板但实际操作系统剪贴板」的表述：用例名改为 `CSV 复制内容(Stub 剪贴板隔离)`，细节串写「剪贴板(Stub)」。
- 运行前真机剪贴板内容未被本自检触碰：自检全流程无任何 `UIPasteboard` 符号调用（源码 grep 仅注释 2 处；其余 `UIPasteboard` 命中都在与本轮无关的工具页代码里，运行期不执行）。
- 限制（如实）：本环境无法从系统侧审计 UIPasteboard 的读写计数，「零读写」是**源码级证明 + Stub 计数证据**，不是系统埋点证据。

## 3 自检真实输出（真机 run，内存库，未触碰真实账本）

取证方式：临时无条件 `run()` → build → run（12 秒，输出如下）→ 还原 `App.swift` → 再 build PASS。

```
[P4] PASS · 迁移回填(UUID/注入异常/重启不变) · 注入异常=true 真实失败=false 回填=1 重启后同编号=true 再跑写入=0
[P4] PASS · 导出恢复冷启动逐字段(精确Double/日期) · 版本=6/6 同名分别恢复=true 金额精确=true 日期精确=true 待办日期精确=true Memo.updatedAt=true 逐字段差异=无
[P4] PASS · 故障注入 · delete/insertCustomers/insertEntries/insertOthers/save · 注入异常=true(<stage>) 真实持久化失败=false 差分=无 残留=false
[P4] PASS · 故障注入后正常恢复 · 客户=["新客户"]
[P4] PASS · v1–v5 兼容(金额/日期精确) · v1=true v2=true v3=true v4=true v5=true
[P4] PASS · 无版本号当 v1 · version=1
[P4] PASS · 旧版同名歧义拒绝 · 这份备份里有 2 位客户都叫「同名店」，按名字恢复分不清账目归谁。现有数据没动。
[P4] PASS · v6 同名按 ID 允许 · 客户 2 位 金额精确=true 日期精确=true
[P4] PASS · v6 同名无 ID 拒绝 · 同名歧义报错
[P4] PASS · 重复客户编号报错 · 重复编号报错
[P4] PASS · 悬空 customerID 报错 · 悬空引用报错
[P4] PASS · 旧版散客兼容 · orphan=1 客户=散客
[P4] PASS · 清空事务(注入失败原样/成功清空) · 注入异常=true 真实失败=false 差分=无 成功后空库=true
[P4] PASS · CSV 隐藏不绕过 · 遮罩=true 无明文金额=true 明文档正常=true 行数一致=true
[P4] PASS · CSV 复制内容(Stub 剪贴板隔离) · 明文档一致=true 隐藏档一致=true 无明文残留=true 写入=2 读回=2
[P4] PASS · CSV 文件内容(临时文件) · 落盘=true BOM=true 内容一致=true 无明文残留=true
[P4] PASS · CSV 预览期间切换隐藏无残留 · 切换前有明文=true 明文档复制=true 同路径覆盖=true 文件无明文=true 剪贴板(Stub)无明文=true 无多余文件=true
[P4] PASS · 提醒撤除(隔离 · 仅 todo-) · 撤除=["todo-1.0", "todo-2.0"] 剩余=["morning-brief-9"] 新增=0
[P4] PASS · 清空失败不撤提醒(隔离) · 注入异常=true 真实失败=false 撤除=0 待挂=3 差分=无
[P4] PASS · 清空成功撤提醒(隔离) · 空库=true 撤除=["todo-a", "todo-b"] 剩余=["morning-brief-9"] 新增=0
[P4] PASS · 恢复重排提醒(隔离 · 授权/拒绝) · 授权撤旧排新=true 拒绝只撤不排=true
[P4] NOT RUN · 真实持久化失败(磁盘满/只读库) · 沙盒内无法可靠制造真实写盘失败；自检只验证注入异常与回滚，真实失败路径未模拟
[P4] NOT RUN · 系统通知中心待挂请求 · 自检用隔离桩后端，不触碰真实 UNUserNotificationCenter；真机通知撤除实观察未运行
[P4] NOT RUN · 真实旧库失败回滚 · 内存库构造旧行并注入失败；真机真实账本不注入、不删库
[P4] 合计 PASS 25/25 · NOT RUN 3（不计入）
```

（故障注入 5 条为节省篇幅合并成一行，实际输出是 5 行 PASS，stage 与请求一致。）

结论：**剪贴板 Stub 测试通过**（6b、6d 两项均 PASS），合计 PASS 25/25 · NOT RUN 3（不计入）；总条数与上一轮一致（没有删状或加状，只替换了测试后端）。

## 4 Build

- 取证版（`App.swift` 临时无条件）：`build` → **Build succeeded**。
- **最终源码**（`App.swift` 已还原 `if arguments.contains("-p4-tests")`，grep `TEMP-` 0 命中）：`build` → **Build succeeded**。Swift 5 模式、minimal strict concurrency、-Onone、未改任何 build setting。
- 未动：主题 / 侧栏 / 导航 / AI / 金额 UI / 备份格式 v6 / 模型 / 迁移 / 恢复 / 提醒生产后端；未执行真实账本清空；未启动 P5。

## 5 本轮 NOT RUN

- 源码包 SHA-256 独立核实（无 shell，无法打包/哈希/比对；详见最终报告第 7 节）。
- 系统侧 UIPasteboard 读写审计计数（无埋点工具；仅源码级 + Stub 计数证据）。
- CI 流水线（环境无 CI、无 shell）。
- 沿用上一轮仍为 NOT RUN 的项：真机清空成功执行与真实通知撤除；真机整链备份导出 → 杀进程 → 导入 → 滑块恢复 → 逐字段对比；真实旧备份文件导入；真实磁盘满 / 只读库；真实旧库失败回滚；真机系统通知中心（全部提醒为隔离桩）；清空确认框「算了」点击；CSV 分享面板实际操作；隐藏开关拨回后的冷启动截图复核。

## SHA-256 记录更正（Rio）
- 上一版源码包：3eb0b29358f11ea22f7f3d0552810e7f36fd1994579a301a1f8ddcbd21759fdc
- 本轮源码包：cd8477e0c40dabb7a8061ea8162b1cb6da844fb4179e20eb22efc0294fb0e145（Rio 宿主侧 sha256sum 实测）
