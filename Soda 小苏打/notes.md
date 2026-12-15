# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文。@main ShopkeeperApp。118 .swift。

## 本轮：侧栏对齐返工（照 Muse 侧栏，基准 0c29307）
- 只改 ContentView.swift / Sidebar.swift / TabCardHost.swift 的侧栏布局几何；主题令牌、导航、数据、AI 链、TabView 结构未动。
- 几何（真机 375×812，安全区 top 61 / bottom 30.33）：侧栏 78% = 292.5；浮卡左缘 = 侧栏宽 − 10 = 282.5；浮卡上留边 = 6+safeTop = 67（= 侧栏标题行顶）；下留边 = 18+safeBottom = 48.33（= 底排底 764）→ 终点缩放 = (812−67−48.33)/812 = 0.858（**不再固定 0.92**，由窗口高与侧栏让位算出），终点垂直偏移 = (上−下)/2 = +9.33。
- ContentView：windowWidth/Height、cardTopInset/cardBottomInset/cardEndScale/cardEndOffsetY（单一来源，读 WindowMetrics）；sidebarStage 面板高 = windowHeight + offset(−rootOrigin)；cardDismissStrip 只盖浮卡露出矩形 (282.5…375 × 67…764)，同样按 rootOrigin 校准。
- Sidebar：header 与 bottomBar 右缘都让 30（右缘 262.5，距浮卡左缘 20pt，X 与记一笔右缘对齐）；safeTop/safeBottom 优先 windowInsets，measuredInsets 仅兜底。
- TabCardHost：CardMetrics 新增 offsetY；MuseCardSurface `.offset(x: offsetX, y: offsetY − pageTop)`；TabBarCardSync.apply 的 m41/m42 先 ÷s 再写 —— iOS 27 真机实测：底栏承载层的位移会在缩放坐标系里再乘一次 s（有效位置 = s·原点 + s·写入位移），不除则底栏胶囊左移 ~30pt 挤住侧栏「记一笔」。
- 真机（build PASS，0 print/DBG，5/5 run 健康、0 崩溃、零业务写入）：浅色打开态 关钮(219,67 44×44)、底排 设置(16,720)/搜索(70,720 139×44)/记一笔(219,720)、浮卡条带(283,67 92×697)；截图确认浮卡顶=X顶=67、浮卡底=底排底=764、X 与记一笔距浮卡 20pt、底栏胶囊随卡同缩右移（左缘≈300，不再挤侧栏）。
- NOT VERIFIED：深色两态截图（改深色后已达 12 张图/请求上限）；左滑开/关真机（run 不可拖拽）。
- 副作用：验证深色时点了「深色」，run 5/5 用尽**未能切回浅色**（用户要求改回浅色）→ 下轮第一件事改回，或请用户手动 设置→主题与外观→浅色。
- 未调 set_build_setting；无 git/shell：SHA NOT RUN。

## 工具事实
- 侧栏：[1] 收起(219,67) [3] AI助手 [4] 工作台 [5] 阅读 [6] 功能介绍 [7] 备忘 [8] 客户簿 [9] 外卖配送 [10] 小工具 [11] 晨报播报 [12] 设置(16,720) [13] 全局搜索(70,720) [14] 记一笔(219,720) [15] 点浮卡收起(283,67 92×697)；开侧栏无需 wait。
- 设置首屏 [1] 关闭设置 [2] AI 服务 [3] 隐藏收款金额 [5] 每日摘要 [7] 时间 8:00 AM [8] 周期提醒 [9] 声音与触感 [10] 主题与外观(行尾=当前外观)；scroll down 后 [4] 主题与外观 [5] 导出 CSV [6] 备份与恢复 JSON [7] 示例数据已载入 [8] 清空全部数据。外观页：[1] 返回设置 [3] 浅色 [4] 深色（tap 报 no effect 但生效并持久化）。
- 每请求 5 run / 12 张图；每 run ≤8 步、wait ≤2000；tap 需 id+完整 label；拖拽/选择器/分享面板/确认框按钮不可驱动；run 不能切系统外观。
- 设备设置现状（02:28 用户改过）：隐藏收款金额=0、声音与触感=强烈。

## 剩余 NOT RUN（不得升级）
深色侧栏截图（本轮）；左滑开合真机；横屏/分屏；Tab 清高亮；JSON 解析/写回；清空真实通知；-p4-tests；真实磁盘失败；UUID 核对；深色液态/纯白实色；AI 四路写入；CSV 复制/存文件；SHA/CI。

## 硬约定（禁止改）
结尾 ``` 块 ≤15 行：改动文件／关键数据／结论／待批准。
Paper 浅#F7F7F1/深#061A13；ThemePalette 浅 #FFFFFF/深 #0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32；底栏＝唯一原生 TabView；材质 液态/毛玻璃/纯白实色；外观 系统/浅/深；骨架 375×812、侧栏78%、重叠10；Spring 0.42/0.86；玻璃仅 4 浮动胶囊；侧栏底=PageBackgroundFill。
