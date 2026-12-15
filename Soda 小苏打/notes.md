# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。@main ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13 只读；ThemePalette 浅bg #FFFFFF/深#0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface`：liquid→keyCard liquid、normalCard frosted、floatingCapsule liquid、listRow solid；frosted→除listRow全frosted；solid→全solid；降透明度→全solid。冻结骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill不套玻璃；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 在 AIKeychain 只显后4位。

## 已验收
V1 Today / V2 经营 / V3 待办 / V4 日历；V5 四模块+客户搜索+演示数据重写；P1 全局金额隐藏 / P2 AI 配置隐私（报告见 assets：*-REPORT.md）。
P1/P2 补测第2轮（P1-P2-SUPPLEMENT2-REPORT.md）：分享卡「今日待办」「下货提醒」隐藏态、晨报横幅遮罩上屏、恢复显示均 PASS。
复审修复：ModuleSearchField `.accessibilityLabel(label)` 从容器移到 TextField 本身；实测输入框「搜索备忘」+ 清空按钮「清空搜索」各自独立。

## 隐私层现状
唯一开关 AmountPrivacyStore（UserDefaults `amountHidden`）+ Privacy.money/text/scrub/isHidden/setHidden/binding。PrivacyAmountText/AmountText/PrivacyEyeButton 读同一份；ShareStudio 三卡走 Privacy.money，onChange(Privacy.isHidden) 重出图。AIView.morningBanner 走 Privacy.text；VoiceText.clean 把 •••• 念「已隐藏」，VoiceReader.speak 先 Privacy.text。故意不遮：AmountPad、语音转写原文与解析行、工具页自算工具、发给 AI 的 prompt。P2：Key 只显后4位、余额折叠、未配 Key 测试连接失败不伪造。
仍 NOT RUN：朗读实际发声、分享面板终态、AI 已连接/余额/402、经营 tab 截图、深色/液态/纯白实色+降低透明度复测、源码包 SHA-256。

## 示例数据
SampleSeed.append(into:)->Outcome；唯一 wipe 在 ProfileView.clearAll；重复守卫；失败 undo→save→rollback。seedSample()：added/alreadyThere→seeded=true；failed 不动标记；有数据先 confirmationDialog。演示：待收 ¥57,755.30、逾期 4 笔；8 客户；账 15（今日支 3,343.50）；待办 8；配送 6；备忘 6；规则 1；月预算 ¥5,000（已用 ¥9,589.50）。

## 工具坑（run）
5 次/请求用满即拒；先 build；每 run ≤8 步、≤3 图、每请求 ≤12 图；**tap 的 label 必须与元素表完全一致**（短标签点到同名 Header 报 no effect）；**scroll 后等 600–700ms 再 tap**（设置页滚后「主题与外观、浅色」=[4]）。
今天页：打开侧边栏[1]；眼睛[23] 标签「显示收款金额/隐藏收款金额」；今日晨报[39] 在 y≈946，先 scroll down 再点；back 关 AI sheet。
备忘页：搜索框[3]「搜索备忘」；有字时清空按钮[4]「清空搜索」。
侧栏：AI助手[3] 工作台[4] 阅读[5] 功能介绍[6] 备忘[7] 客户簿[8] 外卖[9] 小工具[10] 晨报[11] 设置[12]。
小工具：对账[11] 分享卡片[12]（label「分享卡片，三张图，发群发朋友圈」）；分享页分段[2]今日经营/[3]今日待办/[4]下货提醒。
设置：[2]AI服务 [3]隐藏收款金额 [4]隐私显示；AI服务页滚后 余额[12] 测试连接[13]。外观页：[2]跟随系统/[3]浅色/[4]深色、[8]液态/[9]毛玻璃、滚后[10]纯白实色。
关闭类按钮 run 点不动；末尾自动截图有时停启动页，以 step 截图/元素表为准。

## 当前数据
演示数据已载入（seeded=true）；**金额隐藏=关**；浅色＋毛玻璃；AI 未填 Key。