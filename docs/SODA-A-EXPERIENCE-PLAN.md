# Soda A 阶段｜AI 体验重构方案（Rio，2026-12-15）

范围裁决：本阶段只重构现有 AI 体验，不开发 Agent Loop/MCP/框架。A1–A4 Agent 方案（docs/SODA-A1-A4-PLAN.md）暂缓留档，不实施。
基线：319d72b4 / 0cf7491。护栏：保留 BYOK/Keychain/OCR/解析脱敏/AIEdit 确认写入/SwiftData/Repository；不删 AI 功能；不改数据模型与保存逻辑。

## 现有 AI 入口盘点（源码实查）

- 侧边栏：无独立 AI 入口（11 入口无 AI）；加号菜单「问 Soda 小苏打」进 AIView。
- 设置：ProfileView「AI 服务」行（只露服务商+有无 Key，不露余额）→ AISettingsSection（模型/Key/连接/余额）。
- 今天页：麦克风胶囊语音入口（VoiceFlow）；晨报播报在侧边栏。
- AIView（1371 行）：文字聊天+解析+确认卡；AIImageOCR 图片；AIBusiness 经营分析；AIWallet 余额。
问题：AI 主入口藏在加号菜单、侧边栏无 AI、语音/文字/图片三入口分散、配置与使用分离、AIView 大文件。

## 页面调整方案（分批）

批 A-1 入口统一：侧边栏新增「AI 助手」入口进 AI 中心页；加号「问 Soda」保留同目标；今天页麦克风保留。改 Sidebar.swift/ContentView.swift。验收：三入口同页、侧栏几何零回归、入口可达。
批 A-2 AI 中心页结构：顶部状态（服务商/连接/余额默认隐藏点查看）、中部对话与结果、底部统一输入栏（文字+语音+图片三合一）。改 AIView.swift（只重组布局不改解析链）。验收：三输入可用、确认卡不变、深浅三材质截图。
批 A-3 配置整理：AISettingsSection 模型/Key/连接状态/余额分组清晰，Key 只显后 4 位，探测结果明确。改 AISettingsSection.swift/ProfileView.swift。验收：填 Key/探测/余额真机、Keychain 不变。
批 A-4 状态与反馈：处理中/识别结果/错误提示/确认卡视觉统一对齐主题令牌。改 AIView/AIEdit 视觉层。验收：成功/失败/无 Key/余额不足四态截图，确认取消零写入。
每批独立实施验证提交，未验收不进下一批；报告含改动文件/视觉变化/保留功能/验证方式/NOT RUN。

## 验证不影响解析与保存

每批回归：文字记账解析→确认→写入；语音记账；图片 OCR；经营分析脱敏；取消确认零写入；冷启动配置保持。真机截图+元素表证据。
