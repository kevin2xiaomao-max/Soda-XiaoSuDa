# Soda 小苏打 3.5.0 (3501) · Windows 验收记录

**发布未放行。** 本次测试使用 iPhone Air 和本机 Apple 开发签名。2026-12-17 18:10 北京时间，Wi-Fi 传输后 iOS 返回 ApplicationVerificationFailed，指出免费开发签名安装配额已满。23:14 后复查仍有 3 个开发应用，目标标识未安装。未卸载任何应用，未覆盖原工程或接触真实账本。禁止据此开始迁移。

## 核心版

- 原下载 ZIP SHA-256 为 843f98e369f142b3119ef4de6202fe4156d768df50ad1dfc777a0ed26981e1ff，同目录两个带序号副本哈希相同。以指定无后缀文件部署，核对内部清单。未收到外部独立哈希。118 个 Hotfix1 基线文件通过校验。D 盘旧工程和本机 P5 副本只有 33 至 38 个文件与基线相同，未认定为手机最新导出。
- 核心包为 Release 优化、Development 签名，Team 324459X5NW，主标识 XCR-324459X5NW.com.xiaozhu.Soda，描述文件有效期至北京时间 2026-12-24 18:09:33。SHA-256 为 26b97f85b6c71aa7e1aba238cda8fdfc8769ae064bd3822bf1720fd3ad0ba0e1。无共享组，无扩展。未上传商店。
- 结构检查、ARM64、7,045 页 SHA-256、资源封印、CMS 与描述文件内容、版本、标识、七个归档文件白名单、图标及三条用途说明已检查。无用户库、测试语料文件或工程快照。私钥和密钥模式扫描通过。CMS 检查不包含 Apple 信任链、吊销或设备端验证。图标在桌面的显示、隐私清单是否覆盖全部当前要求均未验收。
- 本轮修复了开屏早于迁移结束的竞态、文章摘要错误返回类型、AI 列表绑定编译器断言和语音通知的 iOS 26 兼容性。Windows 副本生成方式见 07-Windows-Rebuild.md。构建仍有 Swift 6 并发捕获、旧 API、符号链接等警告。保留 Swift 5 语言模式。

## 测试和真机证据索引

| 证据 | 范围 |
|---|---|
| comparison.csv、final-tests.log | 基线逐文件哈希及 Windows 工具测试 9/9 |
| period.log | 59 个 Swift 主机检查，含七块 JSON 序列化与解析、异常输入、UID、待收、周期键、脱敏、路由、快照过期、日期边界和报表 |
| voice.log | Windows Swift 的语料解析、记账拆分各 300/300，AI 闸门 5/5、响应解析 7/7。离线客户替身，不含麦克风、系统识别或写盘 |
| Win5.log、core-signature.txt、resources.txt | 主包 Release 编译、签名内容及资源 |
| install.txt、slots.txt | iPhone Air 无线传输、系统配额拒绝和复查 |
| widget-typecheck.log | iOS 扩展 API 限制下小组件、活动和灵动岛源码类型检查通过 |
| 截图、录屏、运行日志 | NOT RUN。iOS 未安装目标应用，无法启动或截图 |

38 项逐项范围见 04-QA.csv。仅有部分主机证据的项目保留 NOT RUN，已尝试但外部条件阻断的项目列 BLOCKED。未实测 SwiftData 关系与回滚、AI 出站拦截、锁屏与通知、界面和性能。54 项应用内自检、手机语料、语音生命周期和 P4 故障注入均 NOT RUN。回退与复现步骤见 07-Windows-Rebuild.md。

## 扩展版

SodaWidgets 单独编译、链接成功，主包包含唯一 PlugIns/SodaWidgets.appex，二进制为 ARM64。版本、嵌套标识、NSSupportsLiveActivities、WidgetKit 入口和资源检查通过。开发者服务为独立扩展申请标识时返回 HTTP 409，明确提示 7 天 10 个 App ID 上限。未生成可安装的扩展签名。由本次 xcross 输出的 Soda.app 手动按 Payload 层级封装 Widgets-UNSIGNED.ipa，仅供结构检查，不可直接安装。哈希为 c1bbd9b8a9d4375042d40504784feeda2539a2faf8c458c93b74cc2e4859765d。证据见 Widgets.log、Widgets2.log、structure-widgets.txt 和 resources-widgets.txt。未给任何目标添加共享组。组件库、锁屏、活动、灵动岛实机显示均 NOT RUN。

## 放行条件

1. 核心包安装需要设备有空余免费开发应用名额。本次无线安装失败与扩展的账号标识配额是两项独立限制。禁止为了腾名额删除承载原账本的应用。签名到期后需重新签名。
2. 扩展版还需已有授权或可创建独立标识，并分别验证主从描述文件及签名。共享计数需要两个目标已获同组授权。
3. 在独立空容器中完成迁移、故障注入、重启、通知、隐私、网络、路由、UI 和性能验证，逐项更新验收表。当前仅报表计算与核心包资源两个条目按离线范围通过，不可作为日常账本使用。
