# 发布前静态审计 · 2026-12-17

**这是 R3.4 Hotfix1 进入开发前的静态审计，行号属于旧版。改动和待验证项见 05-Status.md。** 已核对源码清单、关键路径和既有构建反馈。下表区分源码事实和待验证风险。未逐个运行 118 个文件覆盖的所有功能。

## 版本与来源

- 原始输入 Soda-Paper-R3.4-Hotfix1-Appwright-source.zip，SHA-256 为 d113315f312bb2652b49a6d39b347ca7ecf36bf21796d348fe07c284279bfbf4。Baseline/Hotfix1.zip 内 118 个 Swift 文件逐字保留，baseline.json 收录各文件哈希。原 manifest 是 Swift 5、minimal、debug、SDK 27.2、单一 Appwright guest。正式签名前确认实际 SDK 支持，禁止直接沿用 guest 标识。
- 原 Assets 为 127 个 Markdown 和 3 个 JSON。剔除历史报告、工程快照、会话文件和 notes.md。仅保留 Fixtures/voice_tests.json 的 300 条测试语料供测试，Release 不打包。未发现可直接交付的正式图标集。
- 用户截图显示手机工程经过代理修正后 App Built，亦有 App stopped 状态，无法据此判断停止原因、长时间稳定性或本机代码与热修包等同。原待办搜索括号位置已在 Hotfix1 修正，ContentView 两个 accessibilityReduceMotion 拼写在包内均正确。不要机械再加括号。
- [GitHub main 快照](https://github.com/kevin2xiaomao-max/Soda-XiaoSuDa/commit/c1a2273ad6a77a741718472799bfdc01d3f9d341) 的 Soda.version 仍为 1.0.0。该提交六个文件中 Assistant、DataSafetySelfCheck、Reading、SampleSeed 与热修包 Git blob 一致；Countdown、BackupFile 存在差异。后两者逐段对照，保留热修包日期校验和文件保护。未向远端写入。

## P0 · 有一项失败就暂缓日常使用

| 源码定位 | 事实与风险 | 要求与证据 |
|---|---|---|
| App.swift 84–100、LaunchGate.swift 29–35、ContentView.swift 175 | 持久化失败可创建内存库，页面只检查 container，临时提示可关闭。可能误以为新记录已保存。 | 正式模式开库失败时停在恢复页，允许安全重试和诊断。禁止自动重建、周期记账、写入、同步、导出空库覆盖备份。模拟失败、重试恢复，原账不变。 |
| AIView.swift 2425、AIEntryParser.swift 382–386 | 解析会传入客户姓名，提示词最多拼接 40 个真实姓名。图片识字后可能把文字交给远端。 | 删除全名单外发，客户匹配本地完成。按服务商和用途明确告知发送内容、接收方及撤回方式。屏蔽电话、地址、姓名、密钥等，识别失败不上传原图。用户拒绝时仅本地处理。保存前再确认，联网同意和入账确认分开。用模拟请求断言没有标记字符串，日志不留请求体。 |
| AIConfig.swift 147–163、AIWallet、Voice、Assistant、WebSearch | 地址校验容许 http；打开 AI 中心会尝试刷新余额。需核对真实网络触发条件。 | 正式版带密钥请求只走 HTTPS，拦跨域重定向、URL 凭证和非预期主机。自定义地址变更后重新确认密钥归属与同意范围。联网朗读、检索和余额独立授权。离线测试确认零敏感出站。 |
| Business.swift 401–402、Assistant.swift 122、Countdown.swift 200、MorningBrief.swift 170 | 通知直接使用用户文本或动态内容，可能泄漏姓名与金额。 | 锁屏默认仅通用文案。改隐私设置后重排旧通知并清理已送达敏感通知。不能让组件、实时活动、朗读、分享、切后台截图绕过隐私。确认隐藏状态下原始 OCR、卡片、复制也有防护。 |
| BackupFile.swift 231–390、391 起，App.swift、Models.swift | v6 仍允许缺少部分块，合法子集可能被当作整库恢复。只在保存事务前校验格式还不够。 | 版本分流。保留合法老格式兼容；新导出必须核对七块及计数。缺块须明确拒绝覆盖或走专用迁移路径。故障注入确认全部回滚。迁移前用测试副本备份，验证客户 UID、账目关系、周期键、待收、临期和提醒。 |
| AIView.saveAll、AIEdit、SaveHelper、Undo、SampleSeed、Business.RecurringRunner | 原有补偿与周期键路径需回归，跨图重复与快速连点有风险。 | 多图按张显示解析与失败，疑似重复提示人工核对。双击只写一次，失败保留草稿，重试不重复，不能撤销其他未保存编辑。跨月、月末、闰日、时区变化及清空再恢复测试。 |

## P1 · 正式版体验与兼容

- 跨沙盒不能假设自动迁移。Appwright 里先导出 JSON，另存副本，核对能解析后导入独立 App。备份不含 Keychain、完整偏好与全部工具数据；Assistant 提醒单独存储，切换前列明丢失范围。旧版保留到对账成功。发现遗失时冻结写入，先保全新旧数据，禁止直接覆盖。
- 逐项检查连接、设置、余额和充值入口，不在日志中记录车机令牌、地址、API Key 或请求正文。若以后上商店，另审第三方服务、付费链接与隐私披露。
- DataSafetySelfCheck 中的 try! 建库仅测试用。把语音、故障注入和调试参数入口隔离到测试构建，保留正式版安全离线自检。不得直接移除被 App.swift 引用的类型。资源按白名单构建。
- 扫描 UserDefaults、文件时间戳、空间等 API 的实际使用，按 Apple 当期清单核对 PrivacyInfo.xcprivacy，不能伪填理由。检查 AppIcon、显示名、启动屏、权限用途、缺网、通知拒绝和权限撤回。
- 以同一设备相同数据量比较热修版与 RC，冷启动 5 次，100/1万/5万条账测首屏、滚动、侧栏 20 次、十次切 Tab、5 图 OCR、报告生成。记录中位数、最大值、内存峰值和回落。定位全量 @Query 和过滤，不改账务口径。未测不宣称变快。
