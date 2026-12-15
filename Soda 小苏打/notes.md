# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。主屏名 `Soda 小苏打`，@main 是 ShopkeeperApp；决策 8：不改名。

## 交付格式（硬约定）
结尾一个 ``` 块，**≤15 行**：改动文件／关键数据／结论／待批准。原始表写正文，不进块。不写「回滚」「状态」行。

## 品牌/结构
旧 Paper light `#F7F7F1`/dark `#061A13` 只读保留；新 ThemePalette light bg `#FFFFFF`/dark `#0B0F0E`，surface `#FFFFFF`/`#161B19`；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。ThemeTokens.swift `.themeSurface` 唯一材质入口；liquid→keyCard liquid/normalCard frosted/capsule liquid/listRow solid；frosted→除 listRow 全 frosted；solid→全 solid；降透明度→全 solid。旧键 visualQuality/glassTheme 只读不动。Reduce Transparency 真机未测。

## 2-C0 冻结骨架（禁止改）
整窗卡 375×812、侧栏宽 78%（292.5）、scale 0.92、重叠 10、卡左缘≈282.5、上缘留白 32.5；侧栏沉底固定、浮卡缩小右移；关闭条带只盖 x≥卡左缘；唯一原生 TabView + prominent「＋」；Spring 0.42/0.86 与跟手手势不变。

## 2-C1 侧栏皮肤（2C1-SIDEBAR-REPORT.md）
Sidebar.swift：SidebarPalette 走 ThemePalette.of(scheme)；面板底=PageBackgroundFill，不套玻璃；菜单行不套玻璃（选中 `.listRow` 实色 + 左 3pt 品牌绿竖条）；玻璃仅 4 浮动胶囊（顶栏关闭 + 设置/搜索/记一笔）。

## 2-C1 收尾实施（2C1-SPECULAR-SAFEAREA-REPORT.md）
- 高光 C：VisualFX.swift 删 CoreMotion/Tilt 传感器；`HeroSpecular` 固定对角渐变（白 0.46 前归零；peak 浅 0.34/深 0.10，浅底缘黑 0.022）+ `HeroSpecularLayer`（full && !reduceMotion）。层次：页底→themeSurface(.keyCard)→高光→内容→折角。
- 侧栏标题：私有 `SidebarTopSafeAreaProbe`(UIKit safeAreaInsets.top=45.67) + 标题 `.padding(.top, 6 + topSafeInset)`；标题 y=77、关闭钮 y=67；几何不变。

## 最终验收补测（2026-12-15，2C1-FINAL-ACCEPTANCE-REPORT.md，只测不改）
0 Swift 改动；run 5/5；设备已恢复 **浅色+毛玻璃**（R5 收尾 浅色 ✓/当前样张：毛玻璃/毛玻璃 ✓，UserDefaults 已写；恢复后冷启动 NOT RUN）。实测：材质即时切换 5/5、冷启动保持 4/4；侧栏几何 5 次一致（标题 (24,77 113×24)、收起 (237,67)、行 146…491、底部胶囊 y=777、关闭层 (283,4 92×835)）。截图已得：浅色+纯白实色主卡(R2)、深色+液态主卡+侧栏(R3)、深色+毛玻璃主卡+侧栏(R4)、外观页对勾(R1/R4/R5)；浅色+毛玻璃主卡沿用上一轮。

## 待补（NOT RUN）
浅色+液态主卡截图（R1 初始未回传）；浅色侧栏截图（R1 步骤2 未回传）；深色+纯白实色主卡/侧栏截图（R5 被 12 图上限省略，状态已实测）；真机倾斜、Reduce Motion；四 Tab 逐格点按、加号五项菜单、侧栏其余 10 入口点按；恢复后冷启动核对；降低透明度（不重测）；GitHub 上传/源码包 SHA-256（无 git）。

## 工具坑
run 5 次/请求（第 6 次被拒），每 run ≤8 步（shot/wait 计步）≤3 图，**12 图/请求**（超出后图被省略）。tap=id+完整 label；外观页 push 后立刻 scroll no effect，先 wait 500–700ms；外观切换常报 no effect 但下一帧生效（截图可能仍旧色板）；`back` 后设置页自动收起（终表=今天页）。侧栏 [1] 收起/[3..10] 八项/[11] 设置/[12] 全局搜索/[13] 记一笔/[14] 点浮卡；设置滚动后 [6]「主题与外观、<浅色/深色>」；外观页 [3] 浅色/[4] 深色/[8] 液态/[9] 毛玻璃（[10] 纯白实色需 wait→scroll）。今天页 [1] 打开侧边栏/[35] 新建/[36]-[39] 四 Tab。