# Soda A-2｜AI 中心页面结构重组报告

日期：2026-12-15
批次：A-2（仅 AI 中心页面结构重组；未动 A-3 配置页 / A-4 状态反馈）

## 1. 改动文件清单与原因

| 文件 | 改动 | 原因 |
| --- | --- | --- |
| `AIView.swift` | 布局重组：状态区（顶部 safeAreaInset）/ 对话区（Form 内容重排）/ 统一输入栏（底部 safeAreaInset dock）；新增 `statusBar`、`inputDock`、初始引导段、「你说的」气泡展示；`lastAsked` 仅作展示状态 | A-2 任务书：AI 中心三区结构、余额默认隐藏、统一文字/语音/图片入口、对话层次清楚 |
| 其他 111 个 Swift 文件 | 0 改动 | 冻结要求：不改解析/脱敏/OCR/语音识别链、BYOK/Keychain/配置页、A-4 反馈体系、SwiftData/Repository/保存逻辑、侧栏几何、主题令牌与旧键 |

- Swift 文件数：112（与基线一致，未新增/删除/拆分 Swift 文件）
- 行数变化：基线 `AIView.swift` 1371 行；重构后净增约 +60～+80 行（本环境无行计数工具，以源码包导出实际统计为准）；其他文件 0 行。
- 未改逻辑：`AICard` / `AICardFactory` / `AIEngine` / `AIEdit` / `EditDetector` / `saveAll` / `runOCR` / `runParse` / `runEdit` / `applyEdit` / `AIWallet` 等逐字保留；只新增展示用途赋值（`lastAsked`、`aiStatus`、`revealBalance`）。

## 2. 三区结构

1. **状态区（顶部，不随滚动）**
   - 紧凑一行：服务商 · 模型名（`AISettingsSnapshot.load()` 只读）+ 连接状态点/文案（`已连接` 或 `未填 Key · 设置 → AI 接入`）。
   - 「查看余额」按钮：余额默认隐藏，点开才显示原有 `AIWalletLine`（低 5 元转橙、低 1 元弹充值提示规则原样保留）。
   - 材质：`.themeSurface(RoundedRectangle(Radius.base), role: .normalCard)`（液态→毛玻璃、毛玻璃→毛玻璃、实色→实色、降透明度→实色）。
2. **对话区（中间 Form 滚动）**
   - 顺序：晨报（seed）→「你说的」用户输入气泡 → 改账确认卡（AIEdit）→「AI 结果」解析通道说明 →「识别到的原文」（OCR）→ 确认卡（账目/待办，逐张）→「全部记进账本 / 都不要」→ 空状态 → 首次引导 → 日常助手 → 问经营的问题。
   - 确认卡 / 取消 / 保存 / AIEdit 机制原样（`cardSection`、`entrySegments`、`editSection`、`applyEdit`、`saveAll` 零改动）。
   - 列表行仍走系统 Form 行，不套玻璃。
3. **统一输入栏（底部 dock，不随对话滚动）**
   - 常用说法/日常助手 chips（原样保留）。
   - 文字输入（原 TextField，竖向 1…4 行）+ 墨色主操作按钮「看看能记成什么」（`accessibilityLabel` 保留）。
   - 语音入口：`VoiceFill`（SpeechDictation / VoiceFlow 链原样）。
   - 图片入口：`PhotosPicker` → `runOCR`（Vision OCR 链原样），`ocrNote` 仍就地展示。
   - 材质：`.themeSurface(RoundedRectangle(Radius.card), role: .floatingCapsule)`。

## 3. 验收结果

| 项目 | 结果 | 说明 |
| --- | --- | --- |
| Build | **PASS** | `build` 返回 success，无新增 warning |
| 浅色 + 毛玻璃 AI 中心截图 | **PASS** | 首屏三区清楚：顶部状态卡（DeepSeek · deepseek-flash / 未填 Key · 设置 → AI 接入 / 查看余额）、中间引导卡、底部输入 dock（chips + 输入框 + 语音说 + 图片） |
| 深色 + 毛玻璃 AI 中心截图 | **NOT RUN** | 本请求 run 次数（5 次）用尽；当前保持浅色 + 毛玻璃，未切深色 |
| 文字输入 → 解析 → 确认卡 | **PASS** | 「进货 320」→「你说的：进货 320」→「AI 结果（本地规则认得准）」→「确认卡 · 账目」（金额 320 / 支出 / 进货 / 散客） |
| 确认写入冒烟 | **PASS（保存触发）** | 点「全部记进账本」返回 ok；保存后卡清空并退场（元素列表显示空状态 + 页面下滑退场）；落账后明细页核验 **NOT RUN** |
| 取消零写入 | **NOT RUN** | run 次数用尽；代码路径未改：「都不要」只 `cards.removeAll()`，无 `context.insert` / 无 `SaveHelper.save` |
| 语音入口可达 | **PASS（入口）** | 首屏「语音说」按钮可达（id 26）；展开后 MicControl；真机语音识别录入 **NOT RUN**（需权限，run 无法驱动系统权限/麦克风） |
| 图片入口可达 | **PASS（入口）** | 首屏「选一张单据图片，在本机识字后再记账」按钮可达（id 27）；选图 → Vision OCR **NOT RUN**（系统 PhotosPicker 无法由 run 驱动） |
| 侧栏 AI 入口回归 | **PASS** | 侧栏「AI 助手」按钮坐标 (12,146 269×47) 与 A-1 一致；点击进入 AI 中心 |
| 加号「问 Soda」同一页 | **NOT RUN（点按）** / 代码未改 | `ContentView` `.ai` → `AIView(mode: .assistant, seed: nil)` 未改 |
| 四 Tab / 其余侧栏入口回归 | **NOT RUN** | 受 run 次数限制未逐项点按；侧栏元素列表与 A-1 完全一致（12 入口 + 底部三钮 + 关闭层） |
| 浅色 + 毛玻璃恢复 | **PASS** | 全程未切换外观/材质，保持 浅色 + 毛玻璃 |
| 新发现并修复 | 已修（截图复核 NOT RUN） | 滚动时正文从透明导航栏透出：`.toolbarBackground(.hidden, for: .navigationBar)` + 状态区背景 `PageBackgroundFill().ignoresSafeArea(edges: .top)`；build 通过，滚动后截图复核未在 run 预算内 |
| 源码包导出 SHA-256 / Swift 数 | Swift 数 **112**；SHA-256 **NOT RUN** | 本环境无源码包导出/哈希工具；`list_files` 核对 Swift 文件 112 个 |

## 4. 测试数据说明

- 本轮冒烟在账本写入 1 笔测试账：**进货 320（支出 · 进货 · 散客，2026-12-15）**。这是既有保存链按用户确认写入的结果；如需清理请在今天页删除。
- 未修改任何外观/材质设置：当前仍为 **浅色 + 毛玻璃**。
- 侧栏与浮卡几何未改，无回归。

## 5. 工具限制记录

- run 5 次/请求用尽；每 run ≤8 步。
- AI 页新首屏元素 id：状态文本 [0]、查看 AI 余额 [1]、引导文本 [2]、chips [3…12]、TextField [24]、看看能记成什么 [25]、语音说 [26]、图片 [27]、关闭 [28]。
- 解析并向下滚动 1 次后：全部记进账本 [17]、都不要 [18]；输入后键盘弹起会把 dock 推高（正常）。
