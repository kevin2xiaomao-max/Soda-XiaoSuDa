# Soda 3.9.1（3902）· Fluid 动效与 UI 源码候选版

当前版本请先读 [本轮交接与验收](Docs/R391.md)、[检查记录](Docs/Tests-R391.txt) 与 [变更清单](Docs/Changed-R391.txt)。下文为历史版本。

# Soda 3.9.0（3901）合并源码候选版

当前版本请看 [交接与验收](Docs/R390.md)、[检查记录](Docs/Tests-R390.txt)。下文为历史版本。

# Soda 3.8.1（3802）源码候选版

本轮请看 [Muse 交接](Docs/R381.md) 和 [测试记录](Docs/Tests-R381.txt)。以下为历史资料。

# Soda 3.8.0（3801）源码候选版

请看 [Muse 交接](Docs/R380.md) 与 [工具检查](Docs/Tests-R380.txt)。以下为历史资料。

# Soda 3.7.4（3705）源码候选版

本轮请看 [Muse 交接](Docs/R374.md) 与 [静态检查记录](Docs/Tests-R374.txt)。以下为历史资料。

# Soda 3.7.3（3704）源码候选版

本轮以 [Muse 打包与验收](Docs/R373.md) 和 [检查日志](Docs/Tests-R373.txt) 为准。以下均为历史资料。

# Soda 3.7.2（3703）源码候选版

先读 [本轮 Muse 打包任务与验收清单](Docs/R372.md) 和 [检查记录](Docs/Tests-R372.txt)。下文是历史记录。

# Soda 3.7.1（3702）｜源码候选版

请先读 [Muse 打包说明与验收清单](Docs/R371.md) 及 [本次检查日志](Docs/Tests-R371.txt)。以下是历史资料，版本与状态请以 R371 为准。

# Soda 小苏打 R3.7 · Limber 1.0（3.7.0 / 3701）

请先读 [本次交付与验收](Docs/R37.md)。当前为源码候选版，以下旧版说明仅作历史参考。

# Soda 小苏打 R3.6 · 3.6.0（3601）

这是独立源码候选版。先读 [R3.6 交付报告](Docs/R36.md)、[本轮验收表](Docs/R36-QA.csv) 和 [检查日志](Docs/Tests-R36.txt)。构建、设备与共享授权均待复测。保留原有 AGENTS.md 的数据保护要求，不覆盖、不上传、不签名、不装机。R3.6 的构建号、归档名、测试结论和构建命令以本轮交付报告为准。

## R3.5 历史文档

以下记录保留给旧版排查。文中 3501 的产物、路径及测试结果仅属于旧版。

> 2026-12-17 Windows 构建结果见 Docs/08-Release.md，复现见 Docs/07-Windows-Rebuild.md。以下为原始交接记录。

# Soda 小苏打 · R3.5 开发工程

版本 3.5.0，候选构建号 3501，目标 iOS 26 及以上。当前交付含源码和构建入口，尚未取得 Windows 编译结果、真机数据与发布签名。发布状态为未放行。

## 放入 Windows Codex 的工作目录

下载 Soda-R3.5-Windows-Source.zip。包内根目录就是工程。Windows 目标为 C:\Users\Administrator\Documents\ChatGPT\Soda 苏苏。先核对外部提供的 ZIP SHA256，再在一个新的临时目录解压。要把工程放到目标目录，在临时目录打开 PowerShell，执行以下命令。脚本从当前用户 Downloads 寻找唯一匹配的源码包，逐文件校验后再复制。如有同名项会中止，不会覆盖。可用 --archive 指定下载文件。

~~~powershell
$dst = 'C:\Users\Administrator\Documents\ChatGPT\Soda 苏苏'
python -B .\Tools\Deploy.py --destination $dst
if ($LASTEXITCODE -ne 0) { throw 'Deployment stopped' }
Set-Location -LiteralPath $dst
Get-ChildItem
~~~

若已直接解压到空的工程根目录且 AGENTS.md 与 Package.swift 就在眼前，跳过部署。不要把 Baseline/Hotfix1.zip 再解压到 App。

## 接手开发

读完 AGENTS.md、README.md 和 Docs 全部文件。先看 05-Status.md 的实际进度。核对手机导出后按 03-Windows.md 操作。主应用可单独编译，扩展从单独的副本构建。生成器不写凭据，不创建 Apple ID，不接触手机。

| 路径 | 用途 |
|---|---|
| App/ | 121 个 Swift 文件，含更新中的 R3.5 主应用 |
| Baseline/Hotfix1.zip、baseline.json | 原始 118 份 Swift、Appwright 工程描述、逐文件哈希。仅作版本比对 |
| Package.swift、xcross_project.yaml | SwiftPM 可执行产品 Soda，主目标只从 App 取源码 |
| Config/ | 主程序和扩展 plist、隐私清单、图标源图与 1024px PNG |
| Extension/、Shared/ | 桌面与锁屏小组件、配送实时活动、灵动岛、共享协议镜像 |
| Tools/ | 安全部署、Windows 命令、扩展副本生成、工具测试、IPA 结构检查 |
| Fixtures/ | 仅调试使用的 300 条语音回归语料 |
| Docs/ | 基线审计、设计标准、构建步骤、38 项验收、测试记录和更新说明 |
| SHA256SUMS.txt | 本次交付文件的 SHA256 清单，不含清单本身 |

### 数据与回退

保留手机里的原 Appwright 工程和原账本。独立签名应用可能使用不同的沙盒和钥匙串。先从旧版导出并异地保留副本，只在空测试容器验证读取、恢复、重启和对账。JSON 不保证包含钥匙串、偏好或工具模块的全部数据。若发现差异，暂停新增写入，保全新旧副本，仍从原应用查账。不要卸载、清空、自动导入或将两个库直接合并。
