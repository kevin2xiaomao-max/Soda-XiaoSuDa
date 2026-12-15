# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文。@main ShopkeeperApp。118 .swift。

## 本轮：侧栏对齐修复（基准 0c29307）
- 只改 ContentView.swift / Sidebar.swift：侧栏整窗对齐 + 安全区让位。主题、导航、数据、AI 链、底栏未动。
- 根因（真机 375×812 实测）：根层 ZStack 被 ignoresSafeArea 背景撑高并在安全区居中（原点 y≈15.33，侧栏挂载后 835）；面板随之偏移 → 底排沉出屏、开合上下与浮卡不对齐、关钮贴主卡。
- 修法：ContentView 加 `WindowMetrics/WindowSafeAreaProbe`（UIWindow.safeAreaInsets+bounds）+ `rootOrigin` 几何实测；`sidebarStage` 锁真实窗口高并 `.offset(-rootOrigin)`。`SidebarView(windowInsets:)` + `SidebarSafeAreaProbe`；`safeTop/safeBottom = max(传入, 实测)`；标题 `.padding(.top, 6+safeTop)`、`.padding(.trailing, 20)`（关钮右缘 272.5，浮卡左缘 282.5，留 10）；底排 `.padding(.bottom, 18+safeBottom)`；`panelBackground` 不再 ignoresSafeArea。
- 验证（2026-12-16 02:06，真机）：build PASS，run 5/5 健康、0 崩溃、0 业务写入、0 print/DBG。
  浅色：关钮 (229,63 44×44)、标题 y73、列表 y141 起、底排 设置/搜索/记一笔 (16|70|233, 716, 44 高，底 760)；深色同坐标，截图确认三胶囊完整在小白条上、关钮离开浮卡、标题在灵动岛下。
  未验证：左滑开/左滑关真机（不可拖拽，静态：面板固定整窗层，开合只有浮卡变换）；横屏/分屏。
- 副作用：外观设置被验证改成「深色」（原为浅色），run 配额已用尽未改回；需批准后改回或保留。
- 未调 set_build_setting。无 git/shell：SHA NOT RUN。

## 上轮验收基线（第五轮 测试数据环境）
- 0c29307 / 报告 e476108。数据：8 客 / 16 账（6 带约定收款日）/ 8 待办 / 6 备忘 / 1 规则 / 6 配送 / 0 临期；隐藏金额=1、每日摘要 8:00、周期提醒 1 条、示例已载入、毛玻璃、声音 纯净·选择。
- 矩阵：PASS 3（4/5/9）·部分 PASS 4（2/3/6/8）·NOT RUN 3（1/7/10）。

## 工具事实
- 侧栏（当前坐标）：[1] 收起 [3] AI助手 [4] 工作台 [5] 阅读 [6] 功能介绍 [7] 备忘 [8] 客户簿 [9] 外卖配送 [10] 小工具 [11] 晨报播报 [12] 设置(16,716) [13] 全局搜索(70,716) [14] 记一笔(233,716) [15] 点浮卡收起；开侧栏无需 wait。
- 设置→主题与外观→外观：[3] 浅色 [4] 深色（选后立刻生效并持久化，但 tap 回报 no effect）。
- 设置首屏 [1] 关闭设置 [2] AI 服务 [3] 隐藏收款金额 [5] 每日摘要 [7] 时间 8:00 AM [8] 周期提醒 [9] 声音与触感 [10] 主题与外观(浅色)；scroll down 后 [4] 主题与外观 [5] 导出 CSV [6] 备份与恢复 JSON [7] 示例数据已载入 [8] 清空全部数据。
- 备份 JSON 页 scroll down 无效；确认框按钮不可驱动；选择器/分享面板/拖拽不可驱动；run 不支持拖拽；每请求 5 run、每 run ≤8 步、wait ≤2000；run 末自动截图回今天页。

## 剩余 NOT RUN（不得升级）
Tab 清高亮真机；JSON 解析/写回；清空真实通知；-p4-tests；真实磁盘失败；UUID 核对；深色液态/纯白实色；AI 四路写入；CSV 复制/存文件；SHA/CI；本轮左滑开合真机。

## 硬约定（禁止改）
结尾 ``` 块 ≤15 行：改动文件／关键数据／结论／待批准。Paper 浅#F7F7F1/深#061A13；ThemePalette 浅 #FFFFFF/深 #0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32；底栏＝唯一原生 TabView；材质 液态/毛玻璃/纯白实色；外观 系统/浅/深；骨架 375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86；玻璃仅 4 浮动胶囊。
