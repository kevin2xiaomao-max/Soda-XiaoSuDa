# Soda AI 中心升级｜A0 现状审计报告（Rio，2026-12-15）

依据：源码包 58b78a87（112 Swift）实查；框架资料为 2026-12 公开对比（见文末）。只审计，未改代码。

## 1. 现有 AI 架构

- 入口层：AIView.swift（1371 行）聊天界面；Voice.swift/VoiceFlow.swift 语音输入与播报；AIImageOCR.swift（144 行）本地 Vision OCR。
- 解析层：AIEntryParser.swift（448 行）规则优先、拿不准送模型 chat/completions 解析记账；AIBusiness.swift（600 行）经营分析（脱敏客户代号）。
- 配置层：AIConfig.swift（300 行）AIProvider 枚举、AIKeychain（read/save/delete/last4）、AIConnection（endpoint/models/probe）；AISettingsSection.swift 设置与余额；AIWallet.swift 余额查询。
- 编辑层：AIEdit.swift（472 行）AI 编辑确认卡。
- 调用方式：URLSession 直连 OpenAI 兼容 chat/completions，无 tools/function calling、无流式 Agent Loop、无多步骤编排。每次请求单轮：输入→解析/回答→确认卡→用户确认→写入。

## 2. 功能清单与位置

文字记账解析 AIEntryParser；语音记账 Voice+VoiceFlow；图片欠账 AIImageOCR+AI 解析；经营分析 AIBusiness；日常助手（联网搜索/天气新闻/翻译改文/定时提醒）在 AIView 及相关文件；BYOK Keychain AIConfig.AIKeychain，只显后 4 位；模型列表拉取与连通性探测 AIConnection.fetchModels/probe；余额 AIWallet。

## 3. 可复用与问题

可复用：BYOK+Keychain、OpenAI 兼容端点抽象、规则优先+AI 兜底、确认卡机制、脱敏分析、OCR 链。
问题：无工具调用协议（模型不能主动查账目/待办，只能靠提示词塞数据）；无任务状态保存（多步骤中断即丢）；AIView 1371 行大文件；数据读取靠各页面 @Query，未抽象成 Agent 可调用的只读工具；写入路径分散，Agent 化前须统一走确认卡。

## 4. 开源框架对比（2026-12 公开资料）

| 框架 | 语言 | 许可证 | 强项 | 与 Soda 兼容性 |
|---|---|---|---|---|
| LangGraph | Python/TS | MIT | 状态图、检查点、interrupt 人工确认 | 无 Swift 版；须自建服务器跑 Python，部署/运维成本高，数据出设备 |
| OpenAI Agents SDK | Python/TS | MIT | 工具调用、handoff、护栏 | 无 Swift 版；绑定 OpenAI 生态，与 BYOK DeepSeek 冲突 |
| Google ADK | Python/TS/Go/Java/Kotlin | Apache-2.0 | 多 Agent、MCP/A2A | 无 Swift 版；偏 Google Cloud |
| MCP | 协议（JSON-RPC） | 开放标准 | 外部工具连接 | 协议层可自实现客户端子集（Streamable HTTP），不引入框架 |

结论：四者均无原生 Swift/iOS 实现。硬引入等于新增一台服务器+数据出境+运维，与 Soda 本地优先、BYOK、确认写入的护栏冲突。不推荐引入任何框架本体；借鉴 LangGraph 的「状态检查点+人工确认中断」思想、OpenAI 的工具定义格式、MCP 的工具描述协议，在 Swift 内自研轻量 Agent Loop。

## 5. 最简升级架构

用户输入（文字/语音/图片）
→ Agent Loop（Swift，App 内）：组装上下文 → 调模型（现有 AIConnection）→ 模型返回工具调用或答复
→ 工具注册表（只读工具直接执行：查账目/待办/日历/余额；写工具只生成确认卡）
→ 确认卡（现有 AIEdit 机制）→ 用户确认 → 现有保存路径写入
→ 任务状态存本地（SwiftData 新增独立表或文件，不动现有模型）
→ MCP 客户端（后期）：连接用户授权的外部工具，同样过确认卡

## 6. 分阶段建议

A1 工具层：把账目/待办/日历查询抽象为只读工具，模型可主动调用（function calling 格式，兼容 DeepSeek/OpenAI）。
A2 Agent Loop：多步骤执行+状态保存+中断恢复，写操作全走确认卡。
A3 AI 中心界面：侧边栏入口、余额默认隐藏、任务过程可见。
A4 MCP 客户端：授权外部工具，白名单+确认。
每阶段独立验收，不删现有功能。

## 7. 成本与运行要求

无新增服务器、无新依赖（URLSession+Codable 即可）；新增成本主要是模型 token（多步骤调用次数增加，须设步数上限与余额提醒）；运行要求不变，Keychain/BYOK 沿用。

资料来源：agentsfordevs.com、output.ai、shortstackdaily.com 2026-12 框架对比（语言/许可证/MCP 支持）。
