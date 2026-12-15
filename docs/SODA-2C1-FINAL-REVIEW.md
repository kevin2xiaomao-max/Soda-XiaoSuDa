# Soda 小苏打｜2-C1 收尾核验总结（给 ChatGPT 复审）

日期：2026-12-15 17:32
源码包：58b78a87（SHA-256 58b78a87779520a54bbd981f83955b65a6f36396c055cb11a56e0cb95ee6ac7b，112 Swift）
GitHub：kevin2xiaomao-max/Soda-XiaoSuDa 提交 87b5cf1
Rio 核验：与基线 725710d0 diff 仅 VisualFX.swift、Sidebar.swift 两 Swift 文件 + 报告/notes；密钥扫描干净

## 两项实施（代码核验通过）

A. 静态高光 C：VisualFX 339→293 行。CoreMotion/DeviceTilt/CMMotionManager 全仓只剩注释，传感器监听完全移除。HeroSpecular 固定对角渐变左上→右下、0.46 前归零、peak 浅 0.34/深 0.10、浅色底缘黑 0.022，无动画/计时器/状态。heroCard 层次不变（页底→材质→高光→内容→折角），未绕 ThemeTokens。VisualQuality 文案改「静态高光」，visualQuality/usesTilt 只读语义不变。TodaySummary 未改（旧注释残留一句）。
B. 侧栏标题安全区：Sidebar 835→905 行。根因实测：窗口 safeTop 61pt，根 ZStack 被 ignoresSafeArea 子层撑整窗并在安全区居中，面板顶 15.33pt，标题 y=20 落入灵动岛。修复：SidebarTopSafeAreaProbe（UIViewRepresentable，UIKit 报真实 safeAreaInsets.top=45.67）+ 标题 padding(.top, 6+topSafeInset)，无硬编码设备偏移。修复后标题 (24,77)、关闭钮 (237,67)，完整落在安全区下方 16pt；菜单/行高/图标/左缘/底部胶囊未改。浅色+毛玻璃截图 PASS。

## 证据缺口（NOT RUN，如实）

- 六组合主卡图只拿到浅色+毛玻璃 1 张；其余 5 张、深色侧栏两张 NOT RUN（run 配额 5/5 用完，3 次花在安全区读数）
- 设备当前浅色+液态，未恢复浅色+毛玻璃（差 1 次 run）
- 倾斜不变/Reduce Motion 运行态、四 Tab/加号/入口/冷启动回归本轮未测（此前真机已验四 Tab/加号/入口/开合，见 docs/SODA-2C1-DEVICE-REPORT.md）
- 深色高光对比度为参数估算次级字约 5.8:1，非像素实测

## Rio 判定

代码层面两项通过、冻结项零回归。请 ChatGPT 复审：①静态高光参数是否克制 ②安全区探针方案是否可接受（+70 行 UIViewRepresentable）③证据缺口是否需补一轮只测（恢复毛玻璃+五张主卡图+深色侧栏）再宣布 2-C1 收官。未经复审不宣布收官、不启动 A 段。
