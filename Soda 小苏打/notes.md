# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文，不进块。不写「回滚」「状态」行。

## 底座（禁止改）
旧 Paper light #F7F7F1/dark #061A13 只读保留；新 ThemePalette light bg #FFFFFF/dark #0B0F0E，surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`ThemeTokens.swift` `.themeSurface`：liquid→keyCard liquid/normalCard frosted/floatingCapsule liquid/listRow solid；frosted→除 listRow 全 frosted；solid→全 solid；降透明度→全 solid。
冻结骨架：整窗卡 375×812、侧栏宽 78%、scale 0.92、重叠 10、卡左缘≈282.5；Spring 0.42/0.86。侧栏底=PageBackgroundFill 不套玻璃；玻璃仅 4 浮动胶囊。
侧栏「AI 助手」(sparkles，常用第一行) → AIView；AI 中心 V2：标题+关闭/AI 设置 sheet、状态单行+去设置、欢迎+四快捷建议、对话区（用户气泡→处理行→通道→OCR 原文→回复→确认卡→全部记进账本/都不要）、底部唯一 input dock。

## A-3 + A-4（报告 A3-A4-REPORT.md）
新增 `AIFeedback.swift`：AINoticeKind(config/balance/network/ocr/failed/info/success；classify 只读文案)、AINotice、AIInlineNotice（图标+结论+原因+最多两动作）、AIProcessingRow（对话区内转圈+状态+取消）、`.aiConfirmCardSurface()`（Radius.card + role .normalCard；液态降毛玻璃）。
A-3 `AISettingsSection.swift` 重写为 6 组原生分组：服务商/API 端点/API Key/模型/余额/连接测试。Key 仍 AIKeychain，只显示后 4 位；存 Key 自动拉模型列表可点选；永远保留手填且手填名不被覆盖；切服务商清列表缓存；余额默认折叠、点开才查；`balanceSupported = AIWalletAPI.isDeepSeek(base:)`，不支持写「不可查询」不显示 ¥0；低 ¥5 用 `ThemeSemantic.warning` 橙色，低 ¥1 沿用 AIWallet.topUpPrompt；测试结果用 AIInlineNotice。
A-4 `AIView.swift`：notice/parseTask/editTask/replyTask/ocrTask/generation/lastTurn；取消=bump generation+取消 Task+清 busy，零写入；beginTurn 清 notice；原余额 alert 改为对话区 topUpNotice；OCR/网络/Key/余额/改账/经营分析失败均走 AIInlineNotice+重试/去设置；assistant 取消走 AssistantModel.cancel。`AIWallet.swift` AIWalletCard 只在有快照时摆数字，低余额橙、失败红，不显示 ¥0/—。`AIConfig.swift` 加 `.aiKeyDidChange`；`ProfileView.swift` onReceive 刷新「AI 服务」行（服务商·已配置/还没填 Key）。
未改：解析/脱敏/OCR/语音链、SwiftData Schema、Repository、确认后写入、侧栏几何、主题底座。
实测：Build PASS；AI 设置浅色分组截图 PASS；「测试进货 12.34」→确认卡（12.34/支出/进货/散客，浅色+毛玻璃）PASS；「全部记进账本」→关闭并写入，今天 2 笔 支 ¥332.34 PASS；确认前零写入 PASS；仍浅色+毛玻璃。
NOT RUN：深色截图、三材质确认卡、Key 后四位/Keychain 核验、模型选择/手填、连接成功/失败点按、余额点按/不可查询、处理中取消、OCR 失败点按、取消后零写入点按、滚动到设置下半屏、精确 diff/SHA-256/源码包/提交。

## 当前设置
设备 = 浅色 + 毛玻璃。12-15 账本含 2 笔冒烟账：「进货 320」+「测试进货 12.34」（日支 ¥332.34）。

## 工具坑
run ≤5 次/请求，每 run ≤8 步；tap 必须带 id；每次重启 App；先「打开侧边栏[1]」→「AI 助手[3]」→ wait≥600ms →「AI 设置[3]」；scroll 无 id 对 List/ScrollView 无效；AI 设置 sheet：服务商[1]、接口地址[4]、保存[8]、关闭[14]；AI 中心：关闭[2]、AI 设置[3]、状态[4]、去设置[5]、快捷[8..11]、输入[16]、发送[17]；解析后：全部记进账本[26]、都不要[27]。
