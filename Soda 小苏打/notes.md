# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文。@main ShopkeeperApp。118 .swift。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13；ThemePalette 浅bg #FFFFFF/深 #0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 只显后4位。

## P3 导航（已完成，P3-1/2/3-NAV-REPORT.md）
PresentationGate + `.presentationBlocker`（13 处上报）；finishIntro 幂等写 seenVersion；AppShell.clearRecentSidebarEntry() 切 Tab 清高亮；NAV-03 保留不加 guard。

## P4 数据安全（已完成；最终口径 P4-FINAL-SUPPLEMENT-REPORT.md）
- 备份 v6 currentVersion=6；Customer.uid 回填（LaunchGate 开库后）；删数据前校验（重复/歧义/悬空）；apply/wipe 事务。
- 收官补充：金额 Double.bitPattern、日期 timeIntervalSinceReferenceDate.bitPattern 逐位比较；BackupFault=注入异常 vs 其它=真实持久化失败分开输出（全部 注入=true 真实=false）；删除固定 PASS。
- 提醒：`ReminderBackend`/`SystemReminderBackend`，`Reminders.rescheduleAll(_:backend:)`、`BackupFile.apply/wipe(reminderBackend:)`；自检用 StubReminderBackend 隔离，4 项（仅撤 todo-、失败不撤、成功撤、恢复重排）。
- CSV：`Backup.copyToPasteboard` / `Backup.writePreviewFile`；ExportPreviewView 用共享入口 + `@State stableFileName`（同路径覆盖防残留）。
- 清空文案：七类数据（客户/账目/待办/备忘/周期规则/配送单/临期货）+ 提醒撤除 + 保留 AI Key、主题与外观、隐私显示。
- 自检：`-p4-tests` 触发（取证时临时无条件后已还原），真机 run 输出 PASS 25/25 · NOT RUN 3（不计入）。真机 CSV 隐藏预览 23:53:05；清空确认新文案 23:53:18（未点全部清空）。

## 工具坑（run）
每请求 5 次 run；先 build；每 run ≤8 步且 wait ms ≤2000；tap id+label 1–80 字；元素表上限 43 项；run 不能传启动参数（自检需临时改 App.swift 无条件后还原）。
侧栏：[1]收起 [3]AI [7]备忘 [8]客户簿 [12]设置 [13]搜索。
设置首屏：[3]隐藏收款金额 [4]隐私显示 [8]周期提醒 [10]主题与外观；scroll down 后 [5]导出CSV [6]备份恢复JSON [7]示例已载入 [8]清空全部数据。
CSV 预览：[1]存成文件 [2]复制 [3]关闭导出。清空确认框：[0]标题 [1]正文 [2]全部清空（取消不入表，勿点全部清空）。
今天页：[1]打开侧边栏 [23]隐藏金额 [28]记收入 [29]记支出。

## 当前数据
演示数据已载入（seeded=true：8客户/15账/8待办/6配送/6备忘/1规则）；客户 uid 已回填；金额隐藏=关（23:53:18 步骤 5 拨回）；浅色＋毛玻璃；AI 未填 Key；seenVersion=1.0.0；sidebar.lastOpened=workbench；UserDefaults 残留 tempIntroVerifyDone=true。

## NOT RUN
源码包 SHA-256、CI（无 shell）；真机清空成功执行与通知真实撤除；真机整链备份导出→杀进程→导入→滑块恢复；真实旧备份导入；真实磁盘失败/只读库；真机系统通知中心（全部提醒为隔离桩）；清空取消点击；真机复制/分享面板动作；隐藏拨回后冷启动截图（run 5/5）。