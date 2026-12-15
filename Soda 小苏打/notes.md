# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
旧 Paper light `#F7F7F1`/dark `#061A13` 只读保留；新 ThemePalette light bg `#FFFFFF`/dark `#0B0F0E`，surface `#FFFFFF`/`#161B19`；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。ThemeTokens.swift `.themeSurface` 唯一材质入口；liquid→keyCard liquid/normalCard frosted/capsule liquid/listRow solid；frosted→除 listRow 全 frosted；solid→全 solid；降透明度→全 solid。旧键 visualQuality/glassTheme 只读不动。Reduce Transparency 真机未测。

## 2-C0 冻结骨架（禁止改）
整窗卡 375×812、侧栏宽 78%（292.5）、scale 0.92、重叠 10、卡左缘≈282.5、上缘留白 32.5；侧栏沉底固定、浮卡缩小右移；关闭条带只盖 x≥卡左缘；唯一原生 TabView + prominent「＋」；Spring 0.42/0.86 与跟手手势不变。

## 2-C1（2C1-SIDEBAR-REPORT / 2C1-SPECULAR-SAFEAREA-REPORT / 2C1-FINAL-ACCEPTANCE-REPORT）
Sidebar.swift：面板底=PageBackgroundFill 不套玻璃；菜单行不套玻璃（选中 `.listRow` 实色 + 左 3pt 品牌绿竖条）；玻璃仅 4 浮动胶囊。HeroSpecular 固定对角渐变（无传感器）。侧栏标题 `SidebarTopSafeAreaProbe` + `.padding(.top, 6 + topSafeInset)` → 标题 y=77、关闭钮 y=67。

## A-1 侧栏 AI 入口（A1-SIDEBAR-AI-ENTRY-REPORT.md，2026-12-15）
Sidebar.swift +14 行（905→919）：`SidebarSheet.case ai`；`SidebarEntry.case ai` 标题「AI 助手」图标 sparkles、sheet `.ai`、`.common` 第一行；SidebarSheetHost/SidebarPageHost `.ai` → `AIView(mode:.assistant, seed:nil)`（与 ContentView createAI「问 Soda 小苏打」同一视图同参数）。ContentView/AIView 未改。侧栏现 12 入口：AI 助手(146)、工作台 195、阅读 244、功能介绍 294、备忘 343、客户簿 392、外卖 442、小工具 491、晨报 540；底部 设置[12] 全局搜索[13] 记一笔[14]；关闭层[15]。`lastOpened = "ai"` 持久化。
实测 PASS：侧栏 AI 助手→AI 中心（back 可关）、标题 y=77/几何/胶囊零回归、「进货 320」→确认卡（¥320 支出 进货 散客）。NOT RUN：确认写入（R5 滚不动+stale 未写）、取消零写入、深色侧栏截图、加号问 Soda 点按、其余入口/四 Tab 点按、源码包 SHA。

## 当前设置
设备 = **浅色 + 毛玻璃**（A-1 全程未离开；未写入任何账目测试数据，今天页仍「当天明细、没有」）。

## 工具坑（重要）
run 5 次/请求（第 6 次被拒），每 run ≤8 步（shot/wait/scroll 计步），总图片 12/请求（含开局图；每 run 约 2–3 图）。**tap 必须带 id**（只给 label 被校验拒绝）。**CreateMenuSheet 弹层元素表不可用**（无法点菜单行，只能截图）。**AI 页（AIView，全屏或 sheet）**：首屏 ids `[1]` TextField、`[6]` 填一句：进货 320、`[9]` 打车 18、`[13]` 看看能记成什么、`[11]` 语音说、`[22]` 关闭；确认卡在首屏下方需 scroll（Form 懒加载，未滚动不实例化）；点「看看能记成什么」当步报 no effect 属正常；**wait ≥900ms 再 scroll**（R5 解析动画中连滚 3 次全 no effect）；滚 3 次到底：`[17]` 全部记进账本、`[18]` 都不要；卡片字段 `[8]` TextField 320。写冒烟需 open(1)+AI 助手(2)+填句(3)+看看(4)+wait(5)+scroll(6,7,8)+tap(9) 超出 8 步 → 需拆两次 run（先取证 ids，再执行）或用「填一句」后先 scroll 再等。外观/材质切换：侧栏→设置→scroll→[6] 主题与外观→wait→[4] 深色/[3] 浅色/[8] 液态/[9] 毛玻璃（需 6 步，切换后须另起 run 才能截侧栏深色图）。
