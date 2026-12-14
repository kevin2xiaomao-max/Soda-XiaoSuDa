 补充验证已经做完，但**实测能力先耗尽**：`run` 在本请求有 5 次硬上限，我把其中 4 次花在“真实 ProfileView 壁纸入口”的逐层探路上（每次运行都会重启 App，元素 id 只能靠上一层运行学到），第 5 次想做的“点深色 + 关闭恢复”被配额拦下。所以我不拿推测充当实测，逐项如实标注。

## 1. 反向外观验证 — **BLOCKED**
- 计划：设备系统置深色 → 根级临时 `preferredColorScheme(.light)` → 同帧读 SwiftUI ColorScheme / UIKit trait / `Paper.background` → 恢复 nil。
- 实际：**第 1 步做不到**。`run` 只能 tap/scroll/type/back/wait/shot，无法进入“设置”改系统外观；本机实测是**浅色系统**（基线截图 warm-white 底 + 薄荷绿 `moss` 壁纸）。B0 定版本身也没有 app 内 appearance 开关（`Perf.forcedLightScheme` 是未接线占位、nil）。替代实验（window 打 dark 造“底层深色”）**未执行**——配额用尽。
- 已获得（不作为反向验证依据）：全工程 `preferredColorScheme` 只有 2 处且都在页面内部（`Wallpaper.swift:85`、`Clock.swift:570`），根级为零；浅色侧“nil 跟随系统”= 间接 PASS（设置页读到浅色槽名、壁纸页默认停在“浅色”、文案“现在用的是浅色”，三重交叉）。
- 未验证：真实系统深色下的解析、三方同帧数值、UIKit trait（无探针读不到）。

## 2. 冷启动首帧验证 — **BLOCKED**
- 计划：录屏或逐帧截图查 LaunchGate / `WallpaperPlateView(light:)`。
- 实际：`shot` 只有静态图，且截图只能落在启动后 ≥2s，而开屏 1.5s 就交班（0.00 图标/0.22 字标/0.48 绿线/1.50 交班）——开屏与更早的帧都在可观察窗口之外。**不伪造 PASS。**
- 源码审计（标注为推断）：根级无 preferredColorScheme ⇒ 不存在“先在系统外观求值再被覆盖”的路径；浅色系统下第 1 帧是暖白纸面 → 第 2 帧盖上写死的深墨绿开屏，逻辑上有 1 帧跳变（60Hz≈16.7ms / 120Hz≈8.3ms）。深色系统下同为墨绿族、无跳变。按规则未以“消闪”为由改任何正式代码。
- 未验证：SwiftUI 首帧之前的系统 LaunchScreen 底色（最可能的风险点）。

## 3. 壁纸生产入口复核 — **PARTIAL PASS**
- 实点链路：今天页“打开侧边栏”→“设置”→“外观”→“壁纸”→ `WallpaperView(asPage: true)`（真实 `ProfileView.swift:132` 的 fullScreenCover，不是根级实验挂点）。a11y 快照 29 项，页眉“壁纸”+关闭圆钮+“改哪一套”分段+13 张卡+“[13] 墨绿光晕=正在使用”。
- 页面内 `.preferredColorScheme(editing)` 生效：`editing` 初值=系统浅色，整页按浅色渲染（暖白卡 + 薄荷绿 `moss` lightCells 壁纸）。
- 根级 vs 页面内：根级本就没有 override，所以这次呈现里页面内偏好是唯一来源、作用域仅此一次全屏呈现；**冲突场景下的优先级没有测到**（要测必须临时接线）。
- N 未测：点“深色”转深、关闭后恢复、冲突优先级 —— 配额拦下，记 BLOCKED。

## 4. 材质方向核对（只核对，不改）
全工程无 `UIBlurEffect`、无高斯实现；Material 只在 `Clock.swift:653`（`.ultraThinMaterial`）与 `Intro.swift:38`（`SodaGlassMark`）；主路径是 `Glass.swift` 的 `.glassEffect` + solid 降级。其余 `.blur(radius:)` 是装饰光晕，不是材质候选。B0-C 的 `.ultraThinMaterial` 观察按指示保留。

报告已存工作区：`b0_supplement_verification_report.md`（10 KB）。**Swift 源码 0 改动、0 探针**，末尾重新 Build：`Build succeeded`。

```
改动文件：仅新增 b0_supplement_verification_report.md（文档资产）；.swift 0 改动
实测：本机系统=浅色；浅色槽壁纸=moss(墨绿光晕)；preferredColorScheme 仅 Wallpaper.swift:85、Clock.swift:570
实测：真实入口 侧栏→设置→外观→壁纸 打通，页面按浅色渲染（2 张截图 + 29 项 a11y）
结论 1：反向外观 BLOCKED——run 无法切系统外观，替代实验未跑
结论 2：冷启动首帧 BLOCKED——截图最早 t≥2s，开屏 1.5s 已退，无录屏/逐帧
结论 3：壁纸入口 PARTIAL PASS——深色切换与退出恢复未实测（run 5 次配额用尽）
材质：无 UIBlurEffect；Material 仅 Clock.swift:653 / Intro.swift:38；主路径 .glassEffect + solid
未验证：系统深色解析、三方同帧数值、LaunchScreen 底色、页面内 vs 根级冲突优先级
待批准：①设备切系统深色后重跑深色侧 ②批一次只打印的临时探针（跑完即删）③是否接受源码级结论代替帧证据
```