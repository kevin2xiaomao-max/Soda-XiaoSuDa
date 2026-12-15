# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文，不进块。不写「回滚」「状态」行。

## 底座（禁止改）
旧 Paper light #F7F7F1/dark #061A13 只读保留；新 ThemePalette light bg #FFFFFF/dark #0B0F0E，surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`ThemeTokens.swift` `.themeSurface`：liquid→keyCard liquid/normalCard frosted/floatingCapsule liquid/listRow solid；frosted→除 listRow 全 frosted；solid→全 solid；降透明度→全 solid。
冻结骨架：整窗卡 375×812、侧栏宽 78%、scale 0.92、重叠 10、卡左缘≈282.5；Spring 0.42/0.86。侧栏底=PageBackgroundFill 不套玻璃；玻璃仅 4 浮动胶囊。
侧栏「AI 助手」(sparkles，常用第一行) → AIView；AI 中心：标题+关闭/AI 设置 sheet、状态单行+去设置、欢迎+四快捷建议、对话区（用户气泡→处理行→通道→OCR 原文→回复→确认卡→全部记进账本/都不要）、底部唯一 input dock。
AI 设置 6 组：服务商/端点/API Key/模型/余额/连接测试；Key 仍 AIKeychain 只显后 4 位；余额默认折叠、DeepSeek 才可查；失败用 AIInlineNotice。

## V1 Today 工作台（本次完成，待 ChatGPT 复审）
- 首屏两焦点：① `TodayHeroCard`+`TodayHeroActions` 原样（keyCard+静态高光，不改传感器/模糊）；② `TodayAgendaCard` 升整行普通卡片：最近 3 件行内勾选（复用 `toggle`/`CheckCircle`）+「查看全部」/「还有 N 件」打开原放大详情（全部展开/长按删除不变）。
- 周条降权不删功能：`TodayWeekCard` 去玻璃，`WeekStrip.dayHeight=50`、`WeekBars.barHeight=20`（参数默认值 58/30，待办页不受影响）；`TodayDayCaption` .caption。
- 下沉顺序：待收横幅/明细 → 晨报+当天明细 BentoRow → 配送 → 临期 → 节日；全部保留入口。`TodayLayout`：gap=Radius.gap(12)、paddingH=16、paddingV=14。
- 改动文件：TodayView.swift、TodaySummary.swift、TodayAgenda.swift、WeekStrip.swift（仅默认参数）、assets/Today-V1-REPORT.md。未改 ThemeTokens/Glass/VisualFX/Theme、Sidebar/ContentView、SwiftData/Repository/SaveHelper、AI/OCR/语音、Privacy（金额明文隐藏属 P 阶段只记录）。
- 实测：Build PASS；浅色+毛玻璃首屏截图 PASS；切日期 12-16 PASS；待办查看详情 PASS；侧栏→设置 PASS。NOT RUN：深色/液态/实色截图、真实待办勾选、物理滚动、刷新、精确行数/diff、SHA-256/zip/提交。

## 当前设置
设备/App = 浅色（外观跟随系统）+ 毛玻璃；未改动用户外观/材质设置。12-15 账本 2 笔冒烟账（支 ¥332.34，金额隐藏开关仍开）。

## 工具坑
run ≤5 次/请求，每 run ≤8 步；tap 必须带 id 且 label 要逐字一致（含顿号「、」）；每次重启 App。侧栏：打开[1]→设置[12]（列表项：AI 服务[2]、主题与外观[10]）；设置页里滚动区外元素可点但 label 需精确。scroll 无 id 对 List/ScrollView 无效。AI 设置 sheet：服务商[1]、接口地址[4]、保存[8]、关闭[14]；AI 中心：关闭[2]、AI 设置[3]、状态[4]、去设置[5]、快捷[8..11]、输入[16]、发送[17]；解析后：全部记进账本[26]、都不要[27]。