# Soda A-2｜AI 中心页面结构与交互重构报告（第二版）

日期：2026-12-15
批次：A-2（只重构 AI 中心页面与必要 UI；未启动 A-3 / A-4）
基线：106b1b70 / cbbb9f3（本环境无 git 工具，基线号按任务书原文引用）

## 1. 修改文件清单

| 文件 | 改动 | 说明 |
| --- | --- | --- |
| `AIView.swift` | 整页结构与交互重构（唯一改动文件） | 顶部标题区 + 轻量状态行、空白欢迎与四快捷建议、对话区（气泡 / 处理行 / AI 回复 / 确认卡）、底部唯一输入 dock（加号 / 麦克风 / 图片 / 文字 / 发送）、设置与提醒 sheet、页面层意图分发 |
| 其他 111 个 Swift | 0 改动 | 解析 / 脱敏 / OCR / 语音识别 / AIEdit / SaveHelper / SwiftData / 主题令牌 / 侧栏几何 / 已冻结结构全部原样 |
| 新增资源 | `A2-AI-CENTER-V2-REPORT.md`（本报告） | Swift 文件数仍为 112 |

说明：`AssistantSection.swift`、`BusinessAskSection`（位于 `BusinessInsight.swift`）保留原文件但不再挂载到 AI 页（其内部各带一个输入框，违反「全页只保留一个主要输入栏」）。它们依赖的底层链 `AssistantModel` / `BusinessAI` / `BusinessDigest` 仍被 AIView 原样调用，能力未删。

## 2. 新旧结构对比

| 项 | 旧（第一版 A-2） | 新（第二版） |
| --- | --- | --- |
| 顶部 | NavigationStack 标题「记点什么？」+ 大状态卡（服务商/模型/状态/查看余额/AIWalletLine） | 标题「AI 助手」+ 副标题「你的经营小帮手」+ 右上角关闭 / 设置入口；状态只占一行「服务商 · 模型 · 已连接 / 未填 API Key」，异常时有「去设置」；余额与详细配置全部进入设置 sheet（复用 `AISettingsSection`） |
| 空白态 | 一张文字说明卡 + Form 引导段 | 欢迎语 + 一句用途 + 四个快捷建议（查一下今天收入 / 整理今天待办 / 识别一张小票 / 分析经营情况）+ 一句「确认才写进账本」；开始对话后自动隐藏 |
| 对话区 | Form 分组列表（你说的 / AI 结果 / 识别到的原文 / 确认卡 / 空状态 / 日常助手 / 问经营） | ScrollView 对话流：用户气泡（右）→ 处理状态行 → AI 回调 / 通道说明 / OCR 原文 / 助手回复 / 经营回复 / 确认卡（AIEdit、账目、待办，实色卡容器）→ 全部记进账本 / 都不要；长文可选中、可朗读 |
| 输入 | dock 里两排：chips + TextField + 墨色「看看能记成什么」+ VoiceFill「语音说」+ PhotosPicker「图片」；中间另有 AssistantSection 与 BusinessAskSection 两个输入框 | 全页唯一输入 dock（`.themeSurface(.floatingCapsule)`）：左侧加号（更多输入方式 / 我的提醒）、麦克风（SpeechDictation + MicControl）、图片（PhotosPicker → runOCR），中间 TextField，右侧发送；中间区域不再有任何第二个输入框 |
| 交互 | 点 chips 选助手模式 / 填一句 | 发送后按页面层规则分发：改账（EditDetector）→ 助手（提醒 / 翻译 / 天气）→ 今日待办 → 经营问答 → 查一下 → 记账解析；发出去自动收起键盘 |

## 3. 核心改动说明（仅 UI / 编排层）

- 五种状态：
  - A 初次进入：欢迎 + 四快捷建议 + 输入栏（`conversationEmpty` 判定，开始对话自动隐藏）。
  - B 对话中：用户气泡 + AI 回复 + 输入栏。
  - C AI 处理中：`busyLabel` 统一处理行（本机识字 / 找那一笔 / 让 AI 读这句 / 想 / 助手 status），自然融进对话。
  - D 等待确认：原有 AIEdit 改账卡 + 原确认卡（金额/分类/客户/已付待收/备注、待办卡）+「全部记进账本 / 都不要」，确认前仍零写入。
  - E 配置异常：状态行转警告色 + 「去设置」，不使用大面积错误卡。
- 四个快捷建议均复用现有能力：今天收入＝账本本地统计（与今天页/晨报同一口径：已收的收款）；整理今天待办＝原 `morningPlan()` 生成待办确认卡；识别一张小票＝原 `PhotosPicker → runOCR`；分析经营情况＝原 `BusinessDigest.build` + `BusinessAI.analyze`（失败或未配 Key 退回 `BusinessAI.localInsight`）。
- 统一输入：文字仍走原 `parseLedger → runParse`（`AIGate` / `AIEntryService` / `AICardFactory` / `AIEntryFactory`）、`EditDetector → runEdit / AIEditService`、`AICard` 与 `saveAll` 逐字保留；语音复用 `SpeechDictation` / `MicControl` / `TextJoin`（原 VoiceFill 同一状态机）；图片复用 `PhotosPicker` + `ImageText.recognize` + `OCRText` + `runOCR`。
- 助手与经营：`AssistantModel`（搜索/天气/翻译/提醒 + 我的提醒 sheet）与 `BusinessAI.answer/localAnswer` 原样调用；提醒列表管理搬进「加号 → 我的提醒」sheet，删除仍走 `assistant.deleteReminder`。
- 材质：输入 dock 走 `.themeSurface(.floatingCapsule)`（液态/毛玻璃/实色三档与降透明度降级由令牌解析）；确认卡 / OCR 卡走 `.listRow`（始终实色，卡内控件不套玻璃）；不新增模糊、Shader、渐变或玻璃叠玻璃。

## 4. 功能保留清单

| 能力 | 保留方式 | 结论 |
| --- | --- | --- |
| BYOK 配置 / Keychain / 兼容端点 | 设置 sheet 复用 `AISettingsSection` | PASS（编译；sheet 点按 NOT RUN） |
| 现有 AI 请求与解析链 | `AIGate` / `AIEntryService` / `AICardFactory` / `AIEntryFactory` 未改 | PASS |
| AIEntryParser 脱敏等 | `AIEntryParser.swift` 未改 | PASS |
| AIBusiness 脱敏分析 | `BusinessDigest.build` + `BusinessAI.analyze` 原样调用 | PASS（编译；真机点按 NOT RUN） |
| 文字解析 / 改账 | `runParse` / `runEdit` / `applyEdit` / `EditApplier` 未改 | PASS（文字解析实测） |
| 语音识别 | `SpeechDictation` 状态机 + `MicControl` 复用 | 入口可达 PASS；真机识别 NOT RUN |
| 图片 OCR | `PhotosPicker` + `runOCR` 原链 | 入口可达 PASS；真机选图 NOT RUN |
| AIEdit 确认卡 | 内容与动作逐字保留，仅换容器 | PASS（编译；实测 NOT RUN） |
| 确认后才写 SwiftData | `saveAll` / `SaveHelper.save` 未改；本轮未点保存，无新增写入 | 机制未改 PASS；取消零写入运行时 NOT RUN |
| 历史对话与错误处理 | 保留单轮「你说的 → 回复 → 确认卡」；余额不足提示、通道说明、OCR 错误提示原样 | PASS |
| 主题令牌 / 侧栏几何 / 冻结骨架 | 未改任何主题、侧栏或几何文件 | PASS |

## 5. 验证结果

| 项目 | 结果 | 证据 |
| --- | --- | --- |
| Build | **PASS** | `build` 返回 success（本轮 3 次均通过，无新增 warning） |
| 初次进入（状态 A/E）截图 | **PASS** | 浅色 + 毛玻璃：标题「AI 助手」/「你的经营小帮手」、右上关闭与设置、状态行「DeepSeek · deepseek-flash · 没填 API Key」+ 去设置、欢迎语、四快捷建议、底部唯一 dock |
| 有对话 + 确认卡（状态 B/D） | **PASS** | 侧栏「AI 助手」→ AI 页 → 输入「进货 320」→ 发送：用户气泡「你说的：进货 320」、通道「本地规则认得准」、「确认卡 · 账目」（金额 320 / 支出 / 进货 / 散客 / 备注）、「全部记进账本」「都不要」 |
| 处理中（状态 C） | **NOT RUN（截图）** | 代码路径：`busyLabel` 处理行；本地规则解析瞬间完成，未捕获到截图 |
| 深色对比 | **NOT RUN** | 本请求 run 次数（5 次）用尽，当前设备仍为浅色 + 毛玻璃 |
| 三种材质检查 | **NOT RUN** | 同上，未切换材质 |
| 文字输入全链路 | **PASS（至确认卡）** | 输入 → 解析 → 确认卡，界面未保存、未退场（确认前零写入） |
| 确认后保存 | **NOT RUN（本批）** | 未点「全部记进账本」；`saveAll` 与上一批逐字一致（上一批实测保存通过并写入 1 笔冒烟账「进货 320」） |
| 取消零写入 | **NOT RUN（运行时）** | 「都不要」只 `cards.removeAll()`，无 insert / save；未点按实测 |
| 语音 / 图片 OCR 实测 | **NOT RUN** | 系统权限与 PhotosPicker 无法由 run 驱动；入口元素可达 |
| 快捷建议点按 | **NOT RUN** | run 次数用尽；四个按钮元素存在且均调用现有能力 |
| 设置入口 / 我的提醒 sheet | **NOT RUN（点按）** | 元素「AI 设置」「更多输入方式」存在；sheet 内容复用既有组件 |
| 源码包 SHA-256 | **NOT RUN** | 本环境无源码包导出 / 哈希工具 |
| GitHub 提交 | **NOT RUN** | 本环境无 git / 推送工具，需在本地提交推送 |

## 6. 测试数据说明

- 本批运行未点确认保存，未新增写入。账本仍含上一批冒烟测试写入的 1 笔：**进货 320（支出 · 进货 · 散客，2026-12-15）**。
- 未修改任何外观 / 材质设置：当前仍为**浅色 + 毛玻璃**。

## 7. 已知问题 / 限制 / 回退方式

- 限制：`AssistantSection`、`BusinessAskSection` 不再挂载（为满足「全页唯一输入栏」）；对应能力经统一输入与加号菜单保留。
- 限制：输入分发是页面层关键词规则（改账优先，其次提醒/翻译/天气、今日待办、经营问句、查一下，其余按记账解析）；含金额的非问句一律先走记账解析，避免误把「老周欠 500」当问答。
- 限制：新增的今日收入 / 经营分析 / 经营问答为页面内单轮回复，不落库、不进备份。
- 回退方式：将 `AIView.swift` 恢复为基线提交 `cbbb9f3` 的版本即可；本轮未改其他 Swift 文件、未改数据模型，无数据迁移。
- 元素 id（本版首屏）：关闭[2]、AI 设置[3]、状态[4]、去设置[5]、快捷[8..11]、更多输入方式[13]、语音输入[14]、图片[15]、输入[16]、发送[17]；解析后：全部记进账本[26]、都不要[27]。
