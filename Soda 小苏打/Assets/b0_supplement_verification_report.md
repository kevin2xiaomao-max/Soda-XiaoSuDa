# B0 补充验证报告（Soda 小苏打）

日期：2026-12-14　范围：B0 补充验证三项　**不进入 B1，不开发 Theme Center**

## 0. 结论速览

| # | 项目 | 判定 | 一句话 |
|---|------|------|--------|
| 1 | 反向外观验证（系统深 → App 强制浅） | **BLOCKED** | 本机当前是浅色系统，Appwright 运行环境无法切换设备系统外观；强制浅色的替代实验未执行（run 配额用尽），不出具 PASS |
| 2 | 冷启动首帧验证 | **BLOCKED** | 无法录屏/逐帧：截图最早发生在启动后 ≥2s，而开屏 1.5s 已退；另附源码级时序审计（标注为推断，非实测） |
| 3 | 壁纸生产入口复核 | **PARTIAL PASS** | 真实 ProfileView 入口实测 PASS（浅色、页面内 preferredColorScheme 生效、a11y 结构核对）；「切深色 + 退出恢复」两步**未实测**（BLOCKED，同配额原因） |

**源码修改：0 个文件。** 未新增/未改动任何 .swift，未留下任何临时探针；本次只新增本报告（非代码资产）。
**Build：** 请求开始与结束各编译一次，均 `Build succeeded`。

---

## 1. 反向外观验证 —— BLOCKED

### 计划步骤
1. 让设备系统处于深色。
2. 临时在根级接线 `preferredColorScheme(.light)`（文件与改动先声明，再执行）。
3. 同帧读取三者：SwiftUI `ColorScheme`、UIKit `traitCollection.userInterfaceStyle`、`Paper.background` 解析值。
4. 恢复 nil，确认跟随系统。

### 实际发生
- 第 1 步**做不到**：Appwright 的 `run` 只能 tap / scroll / type / back / wait / shot，**不能打开「设置」或控制中心，也不能设置系统外观**；B0 定版明确「App 完全跟随系统明暗：无 appearance 开关、无根级 preferredColorScheme、无 overrideUserInterfaceStyle」（`Perf.forcedLightScheme` 只是未接线的静态占位，nil）。
- 实测确认本机当前是**浅色系统**：本次基线运行（t≈6s）截图为暖白底 + 深墨字 + 薄荷绿壁纸（浅色槽 `moss`）。
- 因此严格的「系统深色 → App 强制浅色」在本环境**无法制造**。
- 第 2–3 步的替代实验（临时探针：把 window `overrideUserInterfaceStyle` 打成 dark 造「底层深色」，再在根级强制 light 读三者）**未执行**：本请求 `run` 配额（5 次）在探路真实壁纸入口时用尽。**不使用推测代替实测，故记 BLOCKED。**

### 已得到的实测/源码证据（不作为反向验证的 PASS 依据）
- **源码级（grep 全工程）**：`preferredColorScheme` 只有两处，都在**页面内部**，根级为零：
  - `Wallpaper.swift:85` → `WallpaperView` 的 `.preferredColorScheme(editing)`
  - `Clock.swift:570` → 整屏时钟页
  - `App.swift` / `LaunchGate.swift` / `ContentView.swift` 无任何 override。
- **浅色侧「恢复 nil 跟随系统」= PASS（间接证据）**：正式态、无探针下，`ProfileView` 的 `@Environment(\.colorScheme)` 解析为 light——三重交叉印证：
  1. 设置页小字读到的壁纸名是**浅色槽**的值（浅色槽被设为「墨绿光晕」= `moss`；深色槽默认是「墨绿光」= `glowInk`）；
  2. 壁纸页分段控件默认停在**浅色**（`onAppear { editing = scheme }`）；
  3. 壁纸页文案「现在用的是**浅色**：墨绿光晕」。
- **Paper.background 呈现值**：浅色下页面底为暖白族（`#F7F7F1`，卡片 `#FCFDF8`；见 `Theme.swift` 的 `Paper.backgroundUIColor`），与截图一致；壁纸页背景是 `moss` 的 `lightCells` 薄荷绿。
- **UIKit trait：未直接测量**（没有探针就读不到），故三者「同步」这一条只完成了「SwiftUI ↔ 视觉结果」两方对照。

### 未验证的限制
- 系统深色下的实际解析（真实系统 trait，而不是 window override 模拟）。
- 三者同帧数值对照（需要临时探针）。
- 若日后要补齐：先 `set_build_setting` 之外什么都不用改，只做两件事——把设备切到深色（人工），或临时接线 `Perf.forcedLightScheme`；两种都必须在下一轮获得 `run` 配额后再做。

---

## 2. 冷启动首帧验证 —— BLOCKED

### 计划步骤
1. 录屏或逐帧截图覆盖「SwiftUI 首帧 → 开屏 → 首页」。
2. 检查根级 preferredColorScheme 生效前是否存在系统外观下的初始求值。
3. 重点看 `LaunchGate` 与 `WallpaperPlateView(light:)`。

### 实际发生
- **录屏不可用**，`run` 只有静态 `shot`。
- **逐帧不可用**：`seconds` 最小 2s，截图发生在启动后 ≥2s，而 `SplashView` 1.5s 就交班（`Splash.swift`：0.00 图标 / 0.22 字标 / 0.48 绿线 / 1.50 交班）——开屏本身和更早的帧都落在可观察窗口之外。
- 结论：**无法用实测帧判定「是否闪白/闪错颜色」→ BLOCKED。**

### 源码级审计（推断，非实测；按规则未修改任何正式代码）
- `LaunchGate` 首帧只画 `WallpaperPlateView(light: scheme != .dark)`；`scheme` 直接取自环境，**根级没有任何 preferredColorScheme**，所以不存在「先在系统外观下求值、随后被强制外观覆盖」的路径。
- 浅色系统下的时序：第 1 帧 = 暖白纸面渐变（`#F7F7F1 → #EFF2E9`）→ 第 2 帧 `SplashView` 盖上**写死的深墨绿**（`SplashBackdrop`，不随外观）。逻辑上存在 1 帧暖白→墨绿的跳变（60Hz ≈ 16.7ms，120Hz ≈ 8.3ms）。深色系统下首帧与开屏同属墨绿族，无跳变。
- 上述 1 帧是**读代码得到的时序推断**，未逐帧实测；且规则禁止以「消闪」为由改正式代码，故本轮只记录不动手。

### 未验证的限制
- SwiftUI 首帧之前的系统启动屏（Appwright 生成的 LaunchScreen 底色）无法在此环境检查，若它偏白，则浅色冷启动的「闪」会从启动屏开始——**这是最可能的未验证风险点**。
- 开屏内部动画的逐帧表现、首页首帧与壁纸首绘的先后（`T7`）都未取到帧级证据。

---

## 3. 壁纸生产入口复核 —— PARTIAL PASS

### 实际操作步骤（真实点击，非实验挂点）
今天页 → `打开侧边栏` → 侧边栏底部 `设置` → 设置页 `外观` 格 → 二级页 `壁纸` 行 → `WallpaperView(asPage: true)` 全屏页 →（目标 4）点 `深色` → 关闭 → 观察恢复。

### 实测结果
1. **入口链路 PASS**：4 次点击后出现 `WallpaperView`——页眉「壁纸」+ 右上「关闭壁纸」圆钮 + 「改哪一套」分段控件 + 壁纸网格 + 节日主题 + 场景壁纸 + 页底按钮，a11y 快照 29 个元素（`[1] 关闭壁纸 / [3] 浅色 / [4] 深色 / [8]–[17] 壁纸卡 / [13] 墨绿光晕=正在使用 / [19] 自动跟节日 / [25]–[27] 页底`）。这是**真实 ProfileView 壁纸入口**（`ProfileView.swift:132` 的 `fullScreenCover` → `WallpaperView(asPage: true)`），不是之前根级 fullScreenCover 的实验挂点。
2. **页面内 preferredColorScheme 生效 PASS**：窗口系统外观=浅色，`editing` 初值 = `scheme` = 浅色，页面整体按浅色渲染（暖白卡片 + 深墨字 + 薄荷绿壁纸；截图）。
3. **根级与页面内的优先级**：本工程根级**没有** preferredColorScheme/override，所以在这次呈现里「页面内 `.preferredColorScheme(editing)`」是唯一的外观来源，作用域只覆盖这一次全屏呈现；不存在与根级的冲突，也就**没有在冲突场景下测到优先级**（要在冲突下测必须临时接线，未做）。
4. **切换与退出恢复：未实测（BLOCKED）**：第 4 次运行本计划在 `tap 深色` 后截图再 `关闭壁纸` 看恢复，**该次运行被配额拦下**（`You've run the app 5 times in this request`）。代码层预期：`editing` 变 .dark → 整页转深、壁纸换深色槽（`glowInk`）；`onDisappear` 清 `draft.kind / previewing`；关闭后回到设置页（系统浅色）。**这只是预期，不作 PASS。**

### 未验证的限制
- 深色切换、退出恢复、以及「页面内覆盖 vs 根级覆盖」的冲突优先级。
- 驱动的一个已知怪癖：第 4 步 `tap 壁纸` 回报「no effect（元素列表未变）」，等待 900ms 后页面其实已经打开——元素列表滞后一帧，后续判断以最新列表为准。

---

## 4. 材质方向变更（本轮只核对现状，不改）

产品决定：不再开发高斯模糊材质，只保留**原生 iOS 毛玻璃 Material** 与**实色**；不做 Gaussian vs Material 对照；不新增 UIBlurEffect 实现。

现状核对（grep 全工程）：
- **没有 UIBlurEffect / 没有高斯材质实现**。
- 原生毛玻璃 Material 存在于：`Clock.swift:653`（`.ultraThinMaterial` 圆角卡）、`Intro.swift:38`（`SodaGlassMark` 非 flat 时的 `.ultraThinMaterial`）。
- 主玻璃路径：`Glass.swift` 的 `.glassEffect`（系统液态玻璃）+ `solid` 实色降级分支（降低透明度 / 省电档 / AB 实验）。
- `.blur(radius:)` 的十余处都是**装饰性光晕/柔光**（VoiceGlow、LiquidGlassRecorder、IslandToast、Privacy、TodoProgressCard 等），不是材质候选，不在「高斯材质」讨论范围。
- 之前 B0-C 关于 `.ultraThinMaterial` 的观察按指示保留为「毛玻璃候选的初步证据」，本轮**未**做任何对照实验，也未改 `Glass.swift`。

---

## 5. 源码修改与文件清单

- **Swift 源码修改：无（0 个文件）**。`Glass.swift`、SwiftData、Repository、AI 链路、壁纸数据、存储键、页面布局、TabView、侧边栏、壁纸功能全部未动。
- **临时探针：无**（本来计划的强制外观探针因无法实测而未接线，因此也不需要回滚）。
- 新增文件（仅文档资产，不进代码、不进渲染）：`b0_supplement_verification_report.md`（本文件）。
- Build：请求开始 `Build succeeded`；报告落地后再次 `Build succeeded`。

## 6. 下一轮要补齐的三件事（等批准，不自动开始）
1. 把设备切到**系统深色**后重跑三项的深色侧（或批准临时接线 `Perf.forcedLightScheme` + 一个只打印的探针，跑完即删）。
2. 用探针在同一帧打印 `ColorScheme / trait.userInterfaceStyle / Paper.background` 三者。
3. 冷启动：需要录屏或更早的帧捕获能力；否则只能保留源码级结论。
