> 2026-12-17 Windows 构建结果见 Docs/08-Release.md，复现见 Docs/07-Windows-Rebuild.md。以下为原始交接记录。

# Soda 3.5.0 · 当前交付与测试记录

2026-12-17 · 候选构建号 3501 · 未达到发布条件

## 已实现的源码改动

- 保留原 Hotfix1 的 118 个 Swift 文件路径。新增 PrivateTransport、SodaSurface、SurfaceBridge。根工程为单一可执行产品。签名、真机反馈及扩展编译尚未验证。
- 原有未命名持久化配置继续使用，明确禁止将主库放入 App Group。打不开账本时暂停写入，可重试。v6 导出写入七块计数，恢复前检查七块完整性和已有计数，兼容缺少计数的完整旧 v6。保持 v1 至 v5 的解析分支。恢复和清空成功后才处理活动及组件。
- 移除发给模型的整份客户名单，识别、助手、摘要、在线朗读等路径增加接收方确认与本地文本遮挡。外发请求使用临时会话并拒绝重定向。余额、测试连接与模型列表增加单次确认。AI 确认卡增加重复提示。通知改用通用内容，后台添加隐私遮罩。
- 修改更新介绍、浮动控件、侧栏手势和快捷面板，收紧重复操作。原有首页、经营报表、待办备忘、客户配送等功能保留在主目标内。仍需检查全局中文文案、动态字号和手势冲突。
- 小组件使用只读路由与可选匿名计数。锁屏矩形仅作入口。配送批次只由用户主动发起，活动及灵动岛只显示进度。保留本机批次标识，组件不接触 SwiftData。快照最多一小时且不跨本地日。合并短时间内的更新，无活动时对待送单使用计数查询。未测性能提升。
- 版本 3.5.0、构建号 3501、候选图标、权限说明和隐私清单均写入工程。正式标识、签名身份、隐私清单完整性和图标实机显示仍需核对。

## 实际测试

| 项目 | 结果 | 范围 |
|---|---|---|
| 原始基线核对 | PASS | Hotfix1 中 118 个 Swift 与 baseline.json 逐一匹配。手机后续导出未知 |
| Python 工程工具 | PASS 9/9 | Linux 临时目录执行 python -B Tools/test_tools.py -v，原始输出见 06-ToolTests.txt |
| 其中的归档检查 | 仅结构 | 对脚本生成的最小测试 ZIP 做正反例，不含可执行 iOS 二进制，不能据此认定 IPA 成功 |
| 手机最新源码比对、Swift 类型检查、Windows xcross 主应用构建 | NOT RUN | 目前执行环境无此 Windows 盘及工具链，尚无新版手机导出 |
| 54 项应用内自检、300 条语音、生命周期及 P4 注入 | NOT RUN | 仅核对测试入口与资源，未在调试应用内运行 |
| 38 项发布验收 | NOT RUN | 见 04-QA.csv，0 项获得正式验收证据 |
| 扩展编译、组授权、实时活动与灵动岛 | NOT RUN | 仅验证副本生成、配置分离与文件结构 |
| Release IPA、签名验证、Wi-Fi 装机、性能、真机截图 | NOT RUN | 无可交付 IPA、IPA 哈希或截图 |

## 不能跳过的后续核对

首先比较最新手机导出和 Hotfix1。已核对截图所示的减少动态效果拼写与待办列表括号，不能通过截图还原其他手机变更。主程序单独编译，先修复真实诊断，再在空测试库核对升级、回退与故障补偿。外发遮挡使用本地匹配和规则，仍须通过请求拦截验证自由输入、别名、多图、日志及取消场景。不能以静态扫描代替 P0 验收。检查旧通知触发时间和撤回、后台快照、待收归属、业务口径、分享与朗读遮挡。扩展和普通签名必须独立核验。不得使用真实账本进行破坏性测试。

## 版本更新说明草稿

- 打开账本失败后可重试，恢复前会检查备份完整性。
- 使用在线 AI 前可核对接收方和待发送内容，确认记账前可检查疑似重复的记录。
- 浮动控件提供原生玻璃开关，简化动效和降低透明度时减少视觉干扰。
- 仅在包含已验证扩展的版本发布时列出以下内容。桌面和锁屏提供常用入口，配送中可在锁屏和灵动岛查看进度。匿名计数需要双方具备共享权限并由用户主动开启。

## 变更清单

App/ 中原有 118 个文件，改动 27 个，新增 3 个，删除 0 个。

修改文件包括 AIBusiness.swift、AIConfig.swift、AIEntryParser.swift、AISettingsSection.swift、AIView.swift、AIWallet.swift、App.swift、Assistant.swift、BackupFile.swift、Business.swift、BusinessInsight.swift、ContentView.swift、Countdown.swift、DataSafetySelfCheck.swift、Delivery.swift、Glass.swift、Intro.swift、LaunchGate.swift、MorningBrief.swift、ProfileView.swift、Reading.swift、Soda.swift、TeslaCar.swift、Theme.swift、ThemeTokens.swift、Voice.swift、WebSearch.swift。

新增文件包括 PrivateTransport.swift、SodaSurface.swift、SurfaceBridge.swift。

工程及辅助文件见根目录 SHA256SUMS.txt。Baseline/Hotfix1.zip 为按源码重打包的比对档，排除了旧会话和历史报告。原始完整导出包哈希见 01-Audit.md。

## 2026-12-20 P1 综合整改与 QA 回写机制（P1-07）

- 备份升 v7：九区块（新增助手提醒、倒数日）；v7 必需九区块+counts，v6 必需七账本区块，v1–v5 缺失区块恢复时保留现有、present 空块才清空；恢复失败整事务回滚。提醒/倒数日恢复后撤旧通知前缀再重排，防重复/遗留。清空（wipe）仍只删七表、不清助手提醒/倒数日，待裁决。
- 性能：删 BriefSync 两条死全表 @Query；Today/Business/BusinessInsightHero body 聚合快照单遍；HabitMarks 只数 16 周窗口；OCR 长边降采样 2500px。全表 @Query 谓词下推未做（排序/实时性风险，单独评估）。
- 材质：外观页恢复三档入口，三档真生效（solid 实色 / frosted 毛玻璃+薄罩 / liquid 液态玻璃，列表行与降低透明度落 solid）；默认 frosted，观感变化待真机确认。浅色暖灰冻结未改。
- CI 门禁（P1-06）：主机 test_tools/test_foundation/test_voice_host + IPA check_ipa --widgets + 模拟器 Debug 四组自检（-r34-tests/-voice-tests/-voice-lifecycle-tests/-p4-tests，Tools/run_sim_selfchecks.py 断言汇总标记、失败非零退出），日志随 artifact 保存。test_resources.py 未纳入门禁（与现包图标口径不一致，待对齐）。
- QA 回写规则：每次出包/CI/真机验证后凭 run 号、artifact 日志或真机回告手工回写 04-QA.csv 对应行（结果+构建号+证据）；只有证据真覆盖验收条件才翻 PASS，模拟器/主机证据不翻真机行，未验保持 NOT RUN 只追加证据。CI 不自动回写（只读权限且会自触发）。
