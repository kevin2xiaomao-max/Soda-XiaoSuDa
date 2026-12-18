# Windows PowerShell 与 xcross

所有命令均以包含 Package.swift 的工程目录为起点。当前主产品为 Soda，iOS 26+。保留现有 VS、Python、Swift、LLD、Darwin SDK、xcross、配对与登录，不改 PATH，不记录密码和令牌。Windows PowerShell 读取中文文件时指定 UTF8。

## 1. 核对环境和源码

~~~powershell
Set-Location -LiteralPath 'C:\Users\Administrator\Documents\ChatGPT\Soda 苏苏'
Get-Content -Encoding UTF8 -LiteralPath AGENTS.md,README.md
Get-ChildItem .\Docs -File -Recurse | ForEach-Object { Get-Content -Encoding UTF8 -LiteralPath $_.FullName }
python -B .\Tools\test_tools.py -v
if ($LASTEXITCODE -ne 0) { throw 'Check failed' }
.\Tools\Windows.ps1 -Mode Probe
~~~

如现有系统策略禁止 ps1，直接用 xcross --version 和 xcross swift build --help，再用根目录批处理。不改系统策略。对手机最新导出的每个 Swift 文件计算 SHA256，与 baseline.json 逐项比较。若有差异，在新副本三方合并手机文件、Baseline/Hotfix1.zip、App。尤其核对 ContentView、TodoListView 和签名身份。

## 2. 主应用先独立构建

~~~powershell
.\build-windows.bat
if ($LASTEXITCODE -ne 0) { throw 'Inspect compiler diagnostics' }
Get-ChildItem .\build\xcross-ios\Soda.app
~~~

批处理先进入工程目录，依次调用下列命令。call、set 属于 cmd.exe，由批处理执行。找不到 stdlib.h 时先检查 vcvars64.bat 环境。若路径中的中文触发工具错误，复制到 D:\Soda-R3.5\Soda 下的新空目录，保留原目录和所有改动。

~~~bat
call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
set "LOCALAPPDATA=D:\xcross-local"
xcross swift build
~~~

## 3. Wi-Fi 装机与 Release

管理员 PowerShell 在需要时单独执行 xcross tunnel --wifi，保持窗口打开。电脑与已解锁的 iPhone 连接同一 Wi-Fi。另开窗口在工程目录执行 xcross inspect devices。先核对实际 Team、prefixed 后的标识、已装 App 身份与数据副本，避免误覆盖。只有设备和目标身份明确时才执行 .\install-windows.bat。它会在同样的环境初始化后执行 xcross swift install。禁止卸载原应用。安装路径与归档分开记录，安装命令本身无法证明运行的是指定 SHA256 的 IPA。

~~~powershell
.\Tools\Windows.ps1 -Mode Release
~~~

先检查本机 --help。默认批处理采用 xcross swift build --configuration release --ipa。若版本仅支持 --release，按本机帮助在工作副本调整。签名前将旧 IPA 单独归档到 build 以外的新目录，不覆盖已有产物。按本机已授权设备把标识仅放入当前会话的 $env:SODA_UDID，在确认支持 --sign 和 -u 后运行以下命令。

~~~powershell
.\Tools\Windows.ps1 -Mode Signed -Device $env:SODA_UDID
~~~

脚本检测 build 内是否生成唯一的新 IPA，执行 Tools/check_ipa.py，再算 SHA256。若 xcross 输出位置不同，按当次日志找到真实产物，核对时间、版本和路径再运行 python -B .\Tools\check_ipa.py 实际文件路径 和 Get-FileHash -Algorithm SHA256。继续检查可执行文件、图标、隐私清单、签名链、描述文件、各目标有效期与实际安装版本。结构检查不验证签名。未生成 IPA 时填 NOT RUN，另记实际失败命令及原因。

## 4. 扩展独立验证

主应用构建与装机后才进入此步。未授权共享组时先验证快捷版。下面命令创建新目录，不会覆写主工程。主工程继续修改后，先归档旧变体再重新生成。

~~~powershell
python -B .\Tools\stage_widgets.py
if ($LASTEXITCODE -ne 0) { throw 'Check extension staging' }
.\Tools\Windows.ps1 -Mode Build -Project Variants\Widgets
~~~

确认双方描述文件实际授权同一 App Group 后才可加 --group $env:SODA_GROUP，副本改在 Variants\SharedWidgets。按上节在对应副本独立执行 Release、Signed 和 Install。分别核验扩展签名、嵌入路径、组权限和手机组件库。带组的包额外执行 python -B .\Tools\check_ipa.py 实际文件路径 --widgets --group $env:SODA_GROUP。若本机工具链不支持，保留错误证据，主包独立交付，受阻测试填 NOT RUN。Tools/make_project.py 仅保留为旧版 Xcode 描述生成器，主流程不用它。

## 5. 测试与交付

仅在隔离的 Debug 副本将 Fixtures/voice_tests.json 加到 swift.resources，并核实位于 Bundle.main 的资源目录。分别传入 -voice-tests、-voice-lifecycle-tests、-r34-tests、-p4-tests，记录实际执行条数、失败与跳过。测试数据不能写入真实账本。再从干净的主副本构建 Release，避免打入语料。按 04-QA.csv 执行，留脱敏截图和可复现步骤；缺证据保持 NOT RUN。核对交付包哈希、签名到期时间、实际版本及回退条件。

参考 [xcross Swift 构建配置](https://xcross.sh/docs/swift/) 和 [扩展配置](https://xcross.sh/docs/app-extensions/)。已安装的 2.3.1 可用参数以本机帮助和实际产物为准。
