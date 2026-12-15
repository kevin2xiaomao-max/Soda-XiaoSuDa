# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp；不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
旧 Paper light #F7F7F1/dark #061A13 只读保留；新 ThemePalette light bg #FFFFFF/dark #0B0F0E，surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。ThemeTokens.swift `.themeSurface` 唯一入口：liquid→keyCard liquid/normalCard frosted/floatingCapsule liquid/listRow solid；frosted→除 listRow 全 frosted；solid→全 solid；降透明度→全 solid。旧键只读。

## 2-C0 冻结骨架（禁止改）
整窗卡 375×812、侧栏宽 78%（292.5）、scale 0.92、重叠 10、卡左缘≈282.5、上缘留白 32.5；侧栏沉底固定、浮卡缩小右移；关闭条带只盖 x≥卡左缘；唯一原生 TabView + prominent「＋」；Spring 0.42/0.86 与跟手手势不变。

## 2-C1 侧栏
面板底=PageBackgroundFill 不套玻璃；菜单行不套玻璃（选中 .listRow+左 3pt 品牌绿竖条）；玻璃仅 4 浮动胶囊。标题 `SidebarTopSafeAreaProbe` + `.padding(.top, 6 + topSafeInset)`。

## A-1 侧栏 AI 入口
SidebarSheet/SidebarEntry `.ai`「AI 助手」sparkles，`.common` 第一行；SidebarPageHost .ai → AIView(mode:.assistant, seed:nil)。

## A-2 AI 中心页（第二版，A2-AI-CENTER-V2-REPORT.md）
只改 `AIView.swift`。顶部：标题「AI 助手」+副标题「你的经营小帮手」+右上关闭/AI 设置（sheet 复用 AISettingsSection）；状态轻量单行「服务商 · 模型 · 已连接/未填 API Key」，异常显示「去设置」。空白对话：欢迎+用途+四快捷建议（查一下今天收入/整理今天待办/识别一张小票/分析经营情况，均接现有链）。对话区：用户气泡→处理行→通道说明→OCR 原文→助手/经营回复→确认卡（AIEdit/账目/待办，`.listRow` 实色卡）→全部记进账本/都不要。底部唯一输入 dock（floatingCapsule）：加号（更多输入方式/我的提醒）/麦克风（SpeechDictation+MicControl）/图片（PhotosPicker→runOCR）/TextField/发送；发送后收键盘。意图路由仅页面层：改账→提醒/翻译/天气→今日待办→经营问答→查一下→记账解析。未改解析/OCR/语音/AIEdit/SaveHelper/SwiftData/主题令牌/侧栏；AssistantSection、BusinessAskSection 文件保留但不再挂载（底层 AssistantModel/BusinessAI 仍用）。
实测：Build PASS；浅色+毛玻璃（A/E）首屏截图 PASS；侧栏 AI→AI 中心 PASS；「进货 320」→发送→用户气泡+本地规则说明+确认卡（320/支出/进货/散客）+全部记进账本/都不要 PASS（未点保存，无新增写入）。NOT RUN：深色、三材质、语音、选图 OCR、快捷建议/设置/提醒 sheet 点按、取消零写入、保存复核、SHA-256、GitHub 提交。
本版首屏 ids：关闭[2]、AI 设置[3]、状态[4]、去设置[5]、快捷[8..11]、更多输入方式[13]、语音输入[14]、图片[15]、输入[16]、发送[17]；解析后：全部记进账本[26]、都不要[27]。

## 当前设置
设备 = 浅色 + 毛玻璃。账本含 1 笔上批冒烟账「进货 320」（12-15）。

## 工具坑
run 5 次/请求，每 run ≤8 步，图片 12/请求；tap 必须带 id；run 每次重启 App，需同 run 内先点「打开侧边栏[1]」再点「AI 助手[3]」；CreateMenuSheet 元素表不可用。切外观/材质需 6 步并另起 run 截图。
