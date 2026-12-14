# B0 补充验证 · 最终报告（Soda 小苏打）

日期：2026-12-14　范围：B0 补充验证（含深色侧与退出恢复）　**未进入 B1，未开发 Theme Center**
本报告合并三轮：`b0_supplement_verification_report.md`（第 1 轮）、`b0_dark_side_report.md`（第 2 轮）、本轮第①项补测。

## 一、总结论

| 编号 | 项目 | 判定 |
|---|---|---|
| A1 | 反向外观（系统深 → App 强制浅） | **BLOCKED**（设备系统无法切换，见 §3） |
| A2 | 冷启动首帧（闪白/闪错色） | **BLOCKED**（无录屏/逐帧，见 §3） |
| A3 | 壁纸生产入口（真实链路） | **PASS** |
| B1 | System → Dark：SwiftUI/UIKit/Paper 同步 | **PASS**（App 强制深色） |
| B2 | Dark → Light：三者同步 | **PASS** |
| B3 | Light/Dark → System：无残留覆盖 | **PASS** |
| B4 | 根级 Dark 下进真实壁纸页 | **PASS** |
| B5 | 页面内 editing 作用于整页 | **PASS** |
| B6 | 退出壁纸页后根级恢复、其他页面无残留 | **PASS**（本轮补测，原 BLOCKED → PASS） |

**边界声明（必须区分）**：B1–B6 全部是**「App 强制外观」**链路。设备系统始终为浅色，`preferredColorScheme` 是应用层覆盖，**「真实系统深色跟随」仍未验证**（按授权暂缓）。

**源码净改动 = 0**，无任何临时探针残留（见 §6）。

## 二、B6 退出恢复补测（本轮唯一授权项）—— PASS

### 临时接线（已移除）
| 文件 | 改动 |
|---|---|
| `TempAppearanceProbe.swift` | 新增：`TempAppearance.mode = .dark`（**固定值，不持久化、不在任何页面露面**）、`TempAppearanceRoot`（根级 `.preferredColorScheme(.dark)`）、`TempProbeSink` + `TempProbe`（1Hz 采样，值变才打印） |
| `App.swift` | 2 行：`LaunchGate()` 上 `.overlay(TempProbeSink())`；链尾 `.modifier(TempAppearanceRoot())` |

### 操作步骤（一次运行，8 步）
今天页 →`打开侧边栏` →`设置` →`外观，墨绿光` → 等 900ms →`壁纸、墨绿光` →`浅色` →`关闭壁纸` → 等 1600ms。

### 真实运行结果（逐字采样）
```
[PROBE] S0 sw=L uicur=L win=D vc=D vcOvc=D top(d=0)=D topOvc=D P=061A13/d061A13lF7F7F1
[PROBE] sink sw=D uicur=D win=D vc=D vcOvc=D top(d=0)=D topOvc=D P=061A13/d061A13lF7F7F1
[PROBE] S sw=D uicur=D win=D vc=D vcOvc=D top(d=1)=D topOvc=D P=061A13/d061A13lF7F7F1
[PROBE] S sw=D uicur=D win=D vc=D vcOvc=D top(d=2)=L topOvc=L P=061A13/d061A13lF7F7F1   ← 壁纸页 + 页面内选浅色
[PROBE] S sw=D uicur=D win=D vc=D vcOvc=D top(d=1)=D topOvc=D P=061A13/d061A13lF7F7F1   ← 关闭后
```
字段：`d`=presented VC 层数；`topOvc`=最上层 VC 的 overrideUserInterfaceStyle；`vcOvc`=根 VC 的 override。

### 逐条对照验证要求
1. **根级强制 Dark 进入** —— `S0`：`win=D vc=D vcOvc=D`，即进入壁纸页之前根级已是深色。
2. **页面内部外观选择** —— `top(d=2)=L topOvc=L`：壁纸页被 present 后其 VC override 变为 light，整页翻浅（同一行 `sw=D`、`vcOvc=D` 未变）。
3. **关闭后根级恢复** —— `top(d=1)=D topOvc=D`：presented 层数由 2 回落到 1，最上层 override 回到 **D**（= 根级强制值），**没有残留 light 覆盖**。步骤 8 的元素列表＝`外观` 页（壁纸页已消失），截图显示该页**深墨绿底 + 白字 + 壁纸行「墨绿光」**。
4. **其他页面无残留** —— 收尾截图（本次运行第二张）为 `今天` 页：深墨绿背景、白色大标题、深色卡片、底栏齐全，**没有任何浅色块或浅色控件残留**。
5. **证据** —— 上述 5 行采样 + 1 张壁纸页深色截图（第 2 轮）+ 1 张壁纸页浅色截图（第 2 轮）+ 本轮 `外观` 页深色截图 + 本轮 `今天` 页深色截图。

### 顺带发现（如实记录，未下结论）
- `S0` 行里 **SwiftUI 环境 `sw=L` 而 UIKit 已是 `D`**：`sink` 行随后才变 `D`。说明**存在一个「UIKit 已应用覆盖、`@Environment(\.colorScheme)` 仍读旧值」的瞬间**。这条只对「有强制覆盖」的情形成立（nil 时无覆盖可滞后），也不足以证明或否定 A2 的闪色问题。若日后做 A2，这是值得盯的一个点。
- 步骤 7「关闭壁纸」仍回报 `no effect: the action did nothing visible`：这是检查器**元素列表滞后**的已知怪癖，实际点击已生效（步骤 8 已回到 `外观` 页）。不是 App 缺陷。
- 收尾截图落在 `今天` 页（设置面板已关），与步骤 8 元素列表（`外观` 页）不同步；我按截图所见记录，成因不解释、不作为判据。

### 未验证的限制
- 退出**动画期间**的逐帧外观（只取到动画结束后的稳定态）。
- 退出后 **SwiftUI 环境**是否也立刻回 D：采样只有 1Hz，且行内 `sw` 与 `top` 同时更新，无法区分先后（约 1s 分辨率）。
- 真实系统深色跟随（暂缓）。
- 壁纸页「浅色」槽仍显示 `端午`（第 2 轮已记，排查暂缓）。

## 三、A1 / A2 为何仍是 BLOCKED（结论不变）
- **A1**：`run` 只能 tap/scroll/type/back/wait/shot，无法改系统外观，也无法进系统「设置」；本轮授权只覆盖第①项，未再用临时开关做「底层深色 + 顶层强制浅色」的替代实验。设备全程浅色（`S0` 的 `uicur=L` 可证）。
- **A2**：`shot` 是静态图，最早截图落在启动后 ≥2s，而开屏 1.5s 交班；无录屏、无逐帧能力。源码级推断（浅色下首帧暖白纸面 → 开屏墨绿，约 1 帧跳变）仅作记录，**不作 PASS 依据**；LaunchScreen 底色仍未验证。

## 四、B1–B5 证据摘要（第 2 轮，原文见 `b0_dark_side_report.md`）
- 轮转原始行（单次运行、零点击）：`A0 sw=L…P=F7F7F1` → `B1/B2 sw=D uicur=D win=D vc=D vcOvc=D P=061A13` → `C1/C2 sw=L…P=F7F7F1` → `D1/D2 vcOvc=U topOvc=U sw=L P=F7F7F1`。
- 机制：`.preferredColorScheme` 写在 **hosting rootViewController.overrideUserInterfaceStyle**，**UIWindow 的 override 恒为 U**；`nil` 时根 VC override 回到 `U`（真清除）。
- 入口与页面内覆盖：`ProfileView.swift:132` 的 `fullScreenCover` → `WallpaperView(asPage: true)`；页面内点浅色后 `topOvc=L` 而根 `vcOvc=D`。

## 五、材质方向（不变）
不做高斯模糊材质；只用原生 Material + 实色；无 `UIBlurEffect`；主路径仍是 `Glass.swift` 的 `.glassEffect` + solid 降级（本轮未改动）。B0-C 关于 `.ultraThinMaterial` 的观察保留为毛玻璃候选初步证据。

## 六、源码与终态核对
- 三轮累计改动过 2 个文件：`App.swift`（临时 2 行，已逐字还原）、`TempAppearanceProbe.swift`（临时新增，已删除）。
- **正式 Swift 源码净改动 0**：`grep TEMP-B0-PROBE|TempAppearance|TempProbeSink|TempProbe` 全工程 **0 命中**；
- `App.swift` 结构核对（还原后）：`29: WindowGroup {` / `30: LaunchGate()` / `32: .tint(.primary)` / `34: .environment(\.visualQuality, …)`，与改动前一致。
- 未改动：`Glass.swift`、`Theme.swift`、`Wallpaper*.swift`、`WallpaperStore`、SwiftData/Repository/AI、TabView、侧边栏、Splash/LaunchGate 本体、任何布局；未新增 UIBlurEffect/高斯实现。
- 临时开关**不持久化**（无 UserDefaults/AppStorage/SwiftData 写入），重启即回系统外观。
- **Build：临时态 3 次 `Build succeeded`；清理后再 Build `Build succeeded`。**

## 七、仍未验证 / 待批准
1. 真实系统深色跟随（需人工把设备切成深色）— **暂缓**。
2. 壁纸页「浅色」槽＝端午、与更早记录（墨绿光晕 moss）不一致 — **暂缓排查**。
3. 冷启动首帧闪色（需录屏或更早帧捕获能力）。
4. B1 / 正式 Theme Center：**未获授权，未开始**。
