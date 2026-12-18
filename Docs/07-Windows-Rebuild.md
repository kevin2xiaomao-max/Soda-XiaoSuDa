# Windows 复现记录 · 3.5.0 (3501)

本次验收以 08-Release.md 和 04-QA.csv 为准。05-Status.md 保留接手时的历史记录。主源码保留 SwiftData 的 Apple 宏，Windows 构建必须先生成独立副本。安装前必须核对包名、签名和手机已有应用。不得自动卸载、覆盖、恢复或合并。

## 主应用

在 Windows 10 19045、Visual Studio 2022、xcross 2.3.1、Swift 6.4.3 +Asserts、iPhoneOS 27.2 SDK 下构建，目标 arm64 iOS 26.0。使用包中原有 prefixed 策略。SwiftPM 在中文工程路径生成清单失败。选择一个未使用的英文临时路径，确保 D 盘 xcross 缓存可写。以下为 PowerShell 示例。

~~~powershell
$root = $PWD.Path
$stage = Join-Path $env:TEMP ("Soda-" + [guid]::NewGuid().ToString('N'))
python -B Tools/test_tools.py -v
if ($LASTEXITCODE) { throw 'Tests failed' }
python -B Tools/stage_windows.py $stage
if ($LASTEXITCODE) { throw 'Staging failed' }
Set-Location $stage
.\release-windows.bat --sign -d "iPhone Air"
if ($LASTEXITCODE) { throw 'Build failed' }
$ipa = 'build\xcross-ios\Soda.ipa'
python -B "$root\Tools\check_ipa.py" $ipa
python -B "$root\Tools\verify_pages.py" $ipa
python -B "$root\Tools\test_resources.py" $ipa
Get-FileHash $ipa
~~~

开发描述文件、签名时间、路径与缓存会影响哈希。verify_pages.py 使用本机 Git 的 OpenSSL 检查 CMS 内容和 Mach-O 哈希，不校验 Apple 信任链或吊销状态。设备和签名身份只应选用本机已授权的值。仅编译时可以省略 --sign 及其设备参数。

## 兼容副本

Windows 缺少可执行 SwiftDataMacros 插件，FoundationMacros 生成了 Darwin 不具备的 FoundationEssentials 模块引用。Tools/stage_windows.py 只在新目录中为本次模型显式生成 PersistentModel、Observation、Schema.PropertyMetadata、Query 和 Predicate。保留七个模型、字段、默认值、客户反向关系和既有业务方法。此生成器仅适配当前版本，模型变动后需逐项复核。该路径未证实与 Apple 宏的运行时行为完全一致，不能用真实账本验证。

在上述副本根执行 python -B Tools/stage_widgets.py，再进入 Variants\Widgets 单独执行相同构建命令，检查时给 check_ipa.py 添加 --widgets。不得复用旧 IPA。当前没有双方共用的授权组，不能填入猜测的 App Group。主包和扩展版使用相同主标识，不可覆盖已有安装。

## 离线检查与回退

在 VS x64 开发终端从原工程运行 python -B Tools/test_foundation.py 及 python -B Tools/test_voice_host.py。脚本从 Swift 源码提取函数，用合成数据测试。Windows 不加载 SwiftData 库，JSON 布尔值用 NSNumber 动态类型判断，客户及持久标识采用仅测试用的轻量表示。语料和这些脚本不会进入 IPA。

旧 Appwright 和旧账本保持原样。先保全旧版导出和异地副本，确认新旧容器完全分开。仅在空测试库中导入副本，核对七块数量、客户关系和 UID、账目、待收款、周期键、临期与提醒，重启再对账。钥匙串、偏好、助手提醒及部分工具数据可能不在 JSON 中。若出现差异，停止新写入，分别保存新旧数据，回原应用查账。不要卸载、覆盖、重建或自动合并。

### xcross 2.3.1 的扩展缓存

若初次扩展构建在写入 Warmup.swift 时出现 PathNotFoundException，仅在错误给出的本次缓存路径下创建缺少的 SodaWidgets-ext\Sources\XcrossModuleWarmup 空目录，核实无旧 IPA 后重试。不要复用别的目录编号。实测重试时出现 no target named XcrossModuleWarmup，随后 wrapper 和扩展仍正常链接。检查最终链接和签名输出。本次未签名归档使用 xcross 生成的 build\xcross-ios\Soda.app，在 ZIP 内置于 Payload/Soda.app，两个可执行文件均使用 0755 权限，未修改内容。
