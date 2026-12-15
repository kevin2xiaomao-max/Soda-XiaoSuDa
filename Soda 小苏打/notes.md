# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp；不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
旧 Paper light `#F7F7F1`/dark `#061A13` 只读保留；新 ThemePalette light bg `#FFFFFF`/dark `#0B0F0E`，surface `#FFFFFF`/`#161B19`；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。ThemeTokens.swift `.themeSurface` 唯一材质入口：liquid→keyCard liquid/normalCard frosted/capsule liquid/listRow solid；frosted→除 listRow 全 frosted；solid→全 solid；降透明度→全 solid。旧键 visualQuality/glassTheme 只读不动。Reduce Transparency 真机未测。

## 2-C0 冻结骨架（禁止改）
整窗卡 375×812、侧栏宽 78%（292.5）、scale 0.92、重叠 10、卡左缘≈282.5、上缘留白 32.5；侧栏沉底固定、浮卡缩小右移；关闭条带只盖 x≥卡左缘；唯一原生 TabView + prominent「＋」；Spring 0.42/0.86 与跟手手势不变。

## 2-C1（2C1 系列报告）
Sidebar：面板底=PageBackgroundFill 不套玻璃；菜单行不套玻璃（选中 `.listRow` 实色 + 左 3pt 品牌绿竖条）；玻璃仅 4 浮动胶囊。侧栏标题 `SidebarTopSafeAreaProbe` + `.padding(.top, 6 + topSafeInset)` → 标题 y=77、关闭钮 y=67。

## A-1 侧栏 AI 入口（A1-SIDEBAR-AI-ENTRY-REPORT.md）
Sidebar +14 行：`SidebarSheet.case ai`；`SidebarEntry.case ai`「AI 助手」sparkles、sheet `.ai`、`.common` 第一行；SidebarPageHost `.ai` → `AIView(mode:.assistant, seed:nil)`。12 入口：AI 助手(12,146)、工作台 195、阅读 244、功能介绍 294、备忘 343、客户簿 392、外卖 442、小工具 491、晨报 540；设置[12]/搜索[13]/记一笔[14]/关闭层[15](283,4 92×835)。

## A-2 AI 中心结构重组（2026-12-15，A2-AI-CENTER-REFACTOR-REPORT.md）
只改 `AIView.swift`（其余 111 Swift 零改，Swift 数 112）。三区：顶部 `safeAreaInset(.top)` 状态卡（服务商·模型 + 已连接/未填 Key + 「查看余额」默认隐藏 AIWalletLine，themeSurface(.normalCard)，bg ignoresSafeArea(.top) 遮导航栏透字）；中间 Form 对话区（晨报→「你说的」→AIEdit→「AI 结果」→「识别到的原文」→确认卡→全部记进账本/都不要→空态/引导→AssistantSection→BusinessAskSection）；底部 `safeAreaInset(.bottom)` dock（chips+TextField+墨色「看看能记成什么」+VoiceFill「语音说」+PhotosPicker「图片」，themeSurface(.floatingCapsule)）。导航标题仍「记点什么？」改 inline + toolbarBackground hidden。`lastAsked` 仅展示；解析/OCR/语音/AIEdit/saveAll/SwiftData/主题令牌/侧栏未动。
实测：Build PASS 无新增 warning；侧栏 AI→AI 中心 PASS；浅色+毛玻璃首屏截图 PASS；「进货 320」→解析→确认卡→「全部记进账本」保存并退场 PASS（明细页复核 NOT RUN）。**已写入测试账 1 笔：进货 320（支出·进货·散客，12-15）**。NOT RUN：深色截图、取消零写入运行时、语音识别、选图 OCR、加号问 Soda 点按、四 Tab 其余入口、源码包 SHA-256（无工具）。

## 当前设置
设备 = **浅色 + 毛玻璃**（A-2 未切换）。账本含 1 笔冒烟测试账「进货 320」。

## 工具坑
run 5 次/请求，每 run ≤8 步，图片 12/请求；tap 必须带 id；CreateMenuSheet 元素表不可用。A-2 后 AIView 首屏 ids：状态[0]、查看余额[1]、引导[2]、输入 TextField[24]、看看能记成什么[25]、语音说[26]、图片[27]、关闭[28]；解析后下滚 1 次：全部记进账本[17]、都不要[18]。type 后键盘弹起推高 dock；保存后 dismiss 中途会露今天页。切外观/材质需 6 步并另起 run 截图。
