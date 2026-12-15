# Soda A-3 + A-4 合并批实施报告

基线：源码包 64fc302c / 基线提交 f05588e
范围：A-3 AI 配置整理（原生分组列表）+ A-4 状态反馈统一。A 阶段收官批次，未启动 V 阶段。

## 一、修改文件与行数（git diff --stat 口径，环境无 git，按改动块估算）

| 文件 | 动作 | 行数 |
|---|---|---|
| AISettingsSection.swift | 全量重写（原生分组列表：服务商 / API 端点 / API Key / 模型 / 余额 / 连接测试） | ~505 |
| AIView.swift | 修改（统一提醒、取消、重试、通知、确认卡容器、设置 sheet 外壳） | +~265 / -~55 |
| AIWallet.swift | 修改（AIWalletCard：只显示真实余额、低 ¥5 橙色、无快照不显示 ¥0/—） | +~18 / -~14 |
| AIConfig.swift | 修改（新增 `.aiKeyDidChange` 通知名） | +7 |
| ProfileView.swift | 修改（监听 Key 变更刷新「AI 服务」行尾） | +3 |
| AIFeedback.swift | 新增（AINoticeKind / AINotice / AIInlineNotice / AIProcessingRow / aiConfirmCardSurface） | ~232 |

精确 diff 行数、源码包 SHA-256、Swift 文件数量快照、提交记录：**NOT RUN**（本环境无 git / 打包命令，须在外部执行；Swift 文件数 = 基线 111 + 新增 1 = 112）。

## 二、A-3 配置整理

- 原生 insetGrouped 列表分 6 个分组：服务商、API 端点、API Key、模型、余额、连接测试。
- API Key 仍只用 `AIKeychain`（ThisDeviceOnly、不同步 iCloud、不进备份 JSON），界面只显示「后 4 位 XXXX」，不显示原文。
- 保存 Key 后自动拉模型列表；菜单可点选，永远保留「手动输入…」入口；手填模型名不在列表时不再被自动覆盖（只替换空值/服务商默认值）。切换服务商清空旧列表缓存。
- 余额默认折叠为「AI 余额 · 已隐藏 · 点开查看」，点击才查才显示。
- 余额低于 ¥5 用 T0 橙色警告色（`ThemeSemantic.warning`，浅深各一档），低于 ¥1 沿用 `AIWalletSnapshot.emptyThreshold` 与 `AIWallet.topUpPrompt` 一次性提示规则。
- 只有 `AIWalletAPI.isDeepSeek(base:)` 为真才显示余额数字；其他服务商折叠行直接写「不可查询」，展开写明原因，不画 ¥0 / 「—」。
- 连接测试结果用统一轻量提醒：成功（品牌绿「连接成功」+ 返回说明）/ 失败（按类别判色「连接失败」+ 原因）。
- 设置首页「AI 服务」行仍只显示「服务商 · 已配置 / 还没填 Key」，不显示余额；保存/清除 Key 时经通知刷新。

## 三、A-4 状态反馈统一

- 处理中：`AIProcessingRow` 在对话区内（ScrollView 正文），带转圈 + 一句状态 + 「取消」；不遮挡底部输入 dock。
- 取消：页面层 generation 计数 + Task 句柄取消；取消后作废异步结果、清 busy 状态、零写入，确认卡原样保留；AssistantModel 走已有 `cancel()`。
- 错误：统一 `AIInlineNotice`（图标 + 结论 + 一行原因 + 最多两个动作：重试 / 去设置 / 去充值 / 重选图片 / 知道了）。覆盖：
  - 未配置 Key / 地址 / 模型（`.config`，橙色，去设置）；
  - 余额不足 402 / 低于 ¥1 一次性提示（`.balance`，橙色，去充值 / 先不用；原 `.alert` 改为对话区轻量提醒）；
  - 网络失败、超时、限流、服务端（`.network`，重试 + 去设置）；
  - OCR 失败（`.ocr`，重选图片 + 知道了）；
  - 其它 AI 失败（`.failed`，重试 + 去设置）。
- 确认卡：改账 / 账目 / 待办统一走 `.aiConfirmCardSurface()`（`Radius.card` + `role: .normalCard`），浅色 / 深色跟主题令牌；材质：液态按主题规则降毛玻璃、毛玻璃 = 毛玻璃、实色 = 纯白/中性近黑。
- 确认、取消（不要 / 都不要）、保存（saveAll / applyEdit）逻辑原样保留，确认后才写入不变。
- 空状态保留简洁文案；成功反馈沿用 `Feedback.play(.saved)` + 关闭 + 撤销条（改账）。

## 四、技术护栏自查

- 未改：AI 解析（AIEntryParser / AICardFactory / AIGate / AIEngine）、脱敏（SearchPrivacy / BusinessDigest / AIEntryService prompt）、OCR（AIImageOCR / ImageText / OCRText）、语音处理链（Speech / AssistantModel.stream）、SwiftData Schema、Repository / 保存语义、确认后写入、现有 AI 功能、侧栏几何、主题底座（ThemeTokens / ThemePalette / 旧令牌）。
- 未引入 Agent / MCP / 第三方框架 / 服务器；未加依赖包。

## 五、真机测试结果（iPhone，run 工具）

| 项目 | 结果 | 证据 |
|---|---|---|
| Build | PASS（无新增 warning） | build 返回 success |
| AI 设置浅色分组列表 | PASS | run 截图：服务商 / API 端点 / API Key / 模型 四个分组头与行底正常 |
| 文字解析 → 确认卡（浅色 + 毛玻璃） | PASS | 「测试进货 12.34」→ 用户气泡 + 本地规则说明 + 确认卡（12.34 / 支出 / 进货 / 散客）；截图 |
| 确认前零写入 | PASS（间接） | 解析后未点确认，账本无新增；保存前当日明细仍为 1 笔 |
| 确认后成功保存 | PASS | 点「全部记进账本」→ 关闭 AI，今天「当日明细 2 笔 · 支 ¥332.34」（原 320 + 新 12.34） |
| 设置页滚动到余额/模型/连接测试 | **NOT RUN** | run 工具 scroll 无 id 未生效，元素表不变 |
| 深色模式设置页 / 确认卡真机截图 | **NOT RUN** | 切换外观需 6 步 + 另起 run，本轮 run 次数用尽；全部新颜色均为动态语义色 |
| 三材质确认卡检查（液态 / 实色） | **NOT RUN** | 同上，设备保持浅色 + 毛玻璃 |
| API Key 后四位显示 & Keychain 存储验证 | **NOT RUN** | 需真实 Key 输入并核 Keychain；代码仍走 AIKeychain 原链 |
| 模型列表选择 / 手动输入验证 | **NOT RUN** | 无可用 Key 拉列表；代码路径保留手填兜底 |
| 连接成功测试 | **NOT RUN** | 无有效 Key |
| 连接失败测试 | **NOT RUN**（未点按） | 分类逻辑按返回文案判色，未真机点「测试连接」 |
| 余额隐藏 / 主动查看 / 不可查询 | **NOT RUN**（未点按） | 布局与逻辑已实现，折叠行在首屏下方 |
| 处理中 & 取消操作 | **NOT RUN** | 无 Key 未触发慢请求；OCR 选择器不可驱动 |
| 网络 / 余额 / Key / OCR 错误反馈真机点按 | **NOT RUN** | 代码路径覆盖，未逐项真机点按 |
| 取消后零写入 | **NOT RUN** | 「都不要」在屏外未点按 |
| 恢复浅色 + 毛玻璃 | PASS | 本轮未改外观/材质，截图均为浅色 + 毛玻璃 |

## 六、现有 AI 功能保留清单

- 记账解析：VoiceEntryParser / AICardFactory / AIEngine.split / AIGate / AIEntryService / AIEntryFactory
- 改账：EditDetector / EditRules / AIEditService / EditApplier / UndoBanner
- 经营分析 / 问答 / 脱敏汇总：BusinessDigest / BusinessAI / BusinessInsight / AIChat / localInsight / localAnswer
- 日常助手：AssistantModel（查一下 / 天气 / 翻译改文 / 提醒）、WebSearch、WeatherQuick、ReminderParser、AssistantReminders
- OCR：PhotosPicker → ImageText（Vision）→ OCRText → 同一条解析
- 语音：SpeechDictation / MicControl / SpeakButton / VoiceReader
- 配置与余额：AIKeychain / AISettingsSnapshot / AIConnection.probe / fetchModels / AIWallet / AIWalletSnapshot / AIWalletAPI
- 写入：SaveHelper / SwiftData 模型与确认机制未动

## 七、已知问题与回退方案

- 已知：非 DeepSeek 服务商余额一律「不可查询」（既有规则）；液态档下确认卡按主题规则降为毛玻璃（普通卡片不吸液态）；低余额橙色用 T0 `ThemeSemantic.warning`（旧 `Warning` 朱砂红未改）；OCR 取消后 Vision 后台调用会自然跑完再被丢弃（结果零写入、不上屏）；设置首页 Key 状态靠 `.aiKeyDidChange` 通知刷新。
- 回退：还原 AIConfig.swift / AISettingsSection.swift / AIWallet.swift / AIView.swift / ProfileView.swift 至 f05588e，删除 AIFeedback.swift 与 A3-A4-REPORT.md；无 SwiftData 变更，无需数据迁移。

## 八、交付物状态

- 修改文件及行数：见上表（精确 diff 行数 NOT RUN）。
- 新旧界面对比：旧 = 单 Section 混排；新 = 6 组原生分组 + 统一提醒 + 确认卡统一容器。
- 真机截图：有 3 张（AI 设置浅色分组、文字解析确认卡、保存后今天明细）；深色 / 三材质截图 NOT RUN。
- 源码包 / SHA-256 / Swift 文件数 / 提交记录：**NOT RUN**（须在外部 git 环境生成；Swift 文件数 112）。
