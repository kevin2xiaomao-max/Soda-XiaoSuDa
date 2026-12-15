# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文。@main ShopkeeperApp。118 .swift。

## 交付格式
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13；ThemePalette 浅bg #FFFFFF/深 #0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 只显后4位。

## P3 导航（已完成，P3-1/2/3-NAV-REPORT.md）
PresentationGate + `.presentationBlocker`（13 处上报）；finishIntro 幂等写 seenVersion；AppShell.clearRecentSidebarEntry() 切 Tab 清高亮；NAV-03 保留不加 guard。

## P4 数据安全（已完成，P4-1..4-DATA-REPORT.md、P4-DELIVERY-REPORT.md）
- 备份 v6（BackupFile.currentVersion=6）：customers 写 uid/phone；entries 写 customerID；memos 写 updatedAt；Backup.json 用常量。
- Customer.uid: String?（init 自动 UUID）；DataSafety.CustomerMigration.backfill 在 LaunchGate 开库后执行（空补写一次落盘，失败 rollback+提示）。
- BackupFile：snapshot 删数据前 validate（duplicateCustomerID/ambiguousCustomerName/danglingCustomerID；v1–v5 同名歧义拒绝）；apply 事务+五阶段 faultStage；wipe 事务成功后 rescheduleAll([])。
- CSV 隐藏：Backup.csv(entries:maskAmounts:)，Privacy.scrubbed(_:when:)；ExportPreviewView .task(id:text) 同步重写文件。
- 清空文案含「待办提醒也会一并撤掉。AI 服务的 Key 配置会保留，不用重新填。」；取消空闭包；失败 SaveHelper.report 不置 seeded。
- DataSafetySelfCheck（-p4-tests）19/19 PASS（全内存库）；真机回填 8 位，重启回填 0 且 uid 3F860E6C-C569-4EED-92A2-6B7CF2CCCCEB 不变。
- 源码包 SHA-256 无 shell 无法算（NOT RUN）。

## 工具坑（run）
每请求 5 次 run；先 build；每 run ≤8 步且 wait ms ≤2000；tap 必须 id+label 且 label 1–80 字；元素表上限 43 项。
侧栏：[1]收起 [3]AI [7]备忘 [8]客户簿 [12]设置 [13]搜索。
设置首屏：[3]隐藏收款金额 [4]隐私显示 [8]周期提醒 [10]主题与外观；scroll down 后 [5]导出CSV [6]备份与恢复JSON [7]示例已载入 [8]清空全部数据。
CSV 预览：[1]存成文件 [2]复制 [3]关闭导出。
清空确认框：[0]标题 [1]正文 [2]全部清空（取消不入表，勿点全部清空）。
今天页：[1]打开侧边栏 [23]隐藏收款金额 [28]记收入 [29]记支出。

## 当前数据
演示数据已载入（seeded=true：8客户/15账/8待办/6配送/6备忘/1规则）；客户 uid 已回填；金额隐藏=关；浅色＋毛玻璃；AI 未填 Key；seenVersion=1.0.0；sidebar.lastOpened=workbench；UserDefaults 残留无用键 tempIntroVerifyDone=true。

## NOT RUN
源码包 SHA-256；真机清空成功执行与通知实际撤除；真机整链备份导出→杀进程→导入→滑块恢复；真机清空取消点击；CSV 复制/文件内容读取；真实旧备份导入；迁移/故障注入真机路径（仅内存库）；深色/液态/纯白复测。