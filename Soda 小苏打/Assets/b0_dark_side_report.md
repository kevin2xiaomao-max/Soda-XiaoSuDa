# B0 深色侧补充验证报告（Soda 小苏打）

日期：2026-12-14　目标：在不改系统外观的前提下，用一个**临时**App 内 Light/Dark/System 切换验证根级外观覆盖、三者同步、壁纸页内部覆盖与退出恢复。
**不进入 B1，不做 Theme Center，不碰 Glass 主路径。**

## 0. 结论速览

| # | 项目 | 判定 |
|---|------|------|
| 1 | System → Dark：SwiftUI / UIKit trait / Paper.background | **PASS（App 强制深色）** |
| 2 | Dark → Light：三者同步 | **PASS** |
| 3 | Light / Dark → System：恢复系统、无残留覆盖 | **PASS** |
| 4 | 根级 Dark 下从真实 ProfileView 壁纸入口进 WallpaperView | **PASS** |
| 5 | 页面内 editing 浅色/深色作用于整个壁纸页 | **PASS** |
| 6 | 退出壁纸页后根级外观恢复、不影响其他页面 | **BLOCKED**（关闭动作已触发但画面停在退场动画，未取到退出后的稳定采样） |

**必要条件提醒：本轮 1–5 证明的是「App 强制外观」链路，不等于「真实系统深色跟随」。** 本机系统仍是浅色，`preferredColorScheme` 是应用层覆盖；真实系统深色下的跟随行为**未验证**。

## 1. 临时接线（已全部移除）

| 文件 | 改动 | 现状 |
|---|---|---|
| `TempAppearanceProbe.swift` | 新增：`TempAppearanceMode{system/light/dark}`、单例 `TempAppearance`（**不持久化、不写 UserDefaults、不进设置页**）、`TempAppearanceRoot`（唯一职责：`content.preferredColorScheme(mode.scheme)`，system 传 nil）、`TempProbeSink`（读 `@Environment(\.colorScheme)` 并驱动采样） | **已删除** |
| `App.swift` | 2 行插入：`LaunchGate()` 上挂 `.overlay(TempProbeSink())`；链尾挂 `.modifier(TempAppearanceRoot())` | **已还原**（grep `TEMP\|TempAppearance\|TempProbeSink` 全工程 0 命中；第 29–34 行结构与本轮开始前逐字一致） |

未改动：`Glass.swift`、`Theme.swift`、`Wallpaper.swift`、`WallpaperStore.swift`、`WallpaperBackground.swift`、Splash/LaunchGate、TabView、侧边栏、任何布局；未新增 UIBlurEffect 或高斯实现。

## 2. 采样方法与探针行格式
1Hz 采样（仅值变化时打印），字段：
`sw`=SwiftUI 环境 ColorScheme｜`uicur`=`UITraitCollection.current`｜`win`=key window trait｜`vc`=rootViewController trait｜`vcOvc`=rootVC.overrideUserInterfaceStyle｜`winOvc`=window.overrideUserInterfaceStyle｜`top`/`topOvc`=最上层 presented VC｜`P`=`Paper.backgroundUIColor` 在当前 trait 下的解析值，附 `d…/l…` 双向解析。`L/D/U`=light/dark/unspecified。

## 3. 项目 1–3：一轮 System → Dark → Light → System（单次运行，无点击）

原始输出（逐字）：
```
[PROBE] A0-system  sw=L uicur=L win=L vc=L vcOvc=U winOvc=U top=L topOvc=U P=F7F7F1/d061A13lF7F7F1
[PROBE] sink sw=D
[PROBE] B1-dark    sw=D uicur=D win=D vc=D vcOvc=D winOvc=U top=D topOvc=D P=061A13/d061A13lF7F7F1
[PROBE] B2-dark    sw=D uicur=D win=D vc=D vcOvc=D winOvc=U top=D topOvc=D P=061A13/d061A13lF7F7F1
[PROBE] sink sw=L
[PROBE] C1-light   sw=L uicur=L win=L vc=L vcOvc=L winOvc=U top=L topOvc=L P=F7F7F1/d061A13lF7F7F1
[PROBE] C2-light   sw=L uicur=L win=L vc=L vcOvc=L winOvc=U top=L topOvc=L P=F7F7F1/d061A13lF7F7F1
[PROBE] D1-system  sw=L uicur=L win=L vc=L vcOvc=U winOvc=U top=L topOvc=U P=F7F7F1/d061A13lF7F7F1
[PROBE] D2-system  sw=L uicur=L win=L vc=L vcOvc=U winOvc=U top=L topOvc=U P=F7F7F1/d061A13lF7F7F1
[PROBE] CYCLE-DONE
```

### 1. System → Dark：PASS
- `sw/L → D`、`uicur/L → D`、`win/L → D`、`vc/L → D`、`top/L → D`：SwiftUI 与 UIKit **五个层面同时转深**。
- `Paper.backgroundUIColor` 由 `F7F7F1`（#F7F7F1 暖白）解析为 `061A13`（#061A13 深墨绿）＝笔记中的 `darkBaseRGB`；同一 color 双向解析 `d061A13/lF7F7F1` 全程不变 ⇒ 是动态色，随 trait 走。
- 机制细节（重要）：`vcOvc` 由 **U → D**，而 `winOvc` **始终 U**。即 SwiftUI 把强制外观写在 **hosting rootViewController 的 overrideUserInterfaceStyle** 上，**不写 window**；window 的 trait 是从 VC 传播来的。→ 任何只读 `UIWindow.overrideUserInterfaceStyle` 的代码看不到这层覆盖，别拿它当判据。
- 两帧重复（间隔 0.6s）数值完全一致 ⇒ 无二次求值/无滞后漂移。

### 2. Dark → Light：PASS
`sw=D→L`、`uicur=D→L`、`win=D→L`、`vc=D→L`、`top=D→L`，`P` 回到 `F7F7F1`，同样两帧一致。三者同步变化，无「SwiftUI 变了 UIKit 没变」的错位。

### 3. Light/Dark → System：PASS（就本链路而言）
`vcOvc`、`topOvc` 由 `L/D` 回到 **U（unspecified）**，`win/vc/top` 全部回 `L`（= 本机系统浅色），`P` 回 `F7F7F1`。**没有残留强制覆盖**（override 已清除，不是被改写成 light）。

### 未验证的限制（项目 1–3）
- **真实系统深色**：无法制造，故「系统深色 → App 跟随」整体 **未验证**。上面 D 段只证明「应用层强制深色等价地把 SwiftUI+UIKit+Paper 全部带入深色」。
- 三者切换的**先后顺序/耗时**未测（采样间隔 700–1200ms，只能证明几百毫秒内已收敛）。
- 深色下的对比度、深色壁纸渲染质量不在本轮（仅一张截图）。

## 4. 项目 4：根级 Dark → 真实 ProfileView 壁纸入口：PASS
链路（真实点击，非实验挂点）：今天页 → `打开侧边栏` → `设置` → `外观` → `壁纸` → `ProfileView.swift:132` 的 `fullScreenCover` → `WallpaperView(asPage: true)`。
- 页眉「壁纸」正常显示，整页**深墨绿底 + 深色卡片 + 白字**（截图 1）。
- 分段控件默认停在 **深色**（`editing` 初值 = 环境 scheme = dark）。
- 文案「现在用的是深色：墨绿光。」＝深色槽默认值 `glowInk`，与笔记一致；设置页卡片标题也随之为「外观，墨绿光」。
- 采样：整个过程中 `sw=D uicur=D win=D vc=D vcOvc=D top=D topOvc=D P=061A13` 稳定不变 ⇒ 页面没有把根级外观改掉。

## 5. 项目 5：页面内 editing 作用于整个壁纸页：PASS
在根级 Dark 保持不变的前提下点**浅色**：
```
[PROBE] S sw=D uicur=D win=D vc=D vcOvc=D winOvc=U top=L topOvc=L P=061A13/d061A13lF7F7F1
```
- `top`/`topOvc` 由 **D → L**，而 `sw`（根）、`vcOvc`（根 VC）仍是 **D** ⇒ **页面内 `.preferredColorScheme(editing)` 覆盖了根级强制外观，且覆盖只落在被 present 的那个 VC 上**。
- 视觉：整页同时翻浅——背景浅绿壁纸、卡片浅色、文字转深墨、页眉「壁纸」转黑、分段落回「浅色」（截图 2）。不是只换壁纸、也不是只有部分元素跟随。
- `P` 仍是 `061A13`：根级 trait 没被页面污染（正确——页面用的是它自己 VC 的 trait）。

## 6. 项目 6：退出恢复：BLOCKED
- 操作：同链路进入 → 点「浅色」→ 点「关闭壁纸」。
- 结果：关闭那一步回报 `no effect: the action did nothing visible`，元素列表没变；最后一张截图里页面仍占满屏幕，但**顶端露出约 20–55pt 的深墨绿条**、且页眉整体下移约 20pt ⇒ 判读为**退场动画进行中**（正在揭开下面的深色根页面），而不是"关闭没生效"。
- 因此：**没有取到退出后稳定态的三方采样，也没有退出后的设置页截图 ⇒ 记 BLOCKED，不判定 PASS。**
- 代码层推理（未实测，不作 PASS 依据）：页面覆盖写在被 present 的 VC 上（已由 `topOvc=L / vcOvc=D` 证明），dismiss 时该 VC 销毁，理论无残留。**这仍需一次实测确认。**

## 7. 附带发现（如实记录，均不在本轮修改范围）
1. **浅色槽内容与上一轮记录不一致**：上一轮 B0 记录浅色槽＝`moss(墨绿光晕)`；本轮壁纸页内「浅色」显示为 **`端午`**（截图 2 的叶片/三角纹样即端午场景壁纸），节日自动开关 `自动跟节日 = 0`、文案也说「现在不在节日窗口里」。本轮未点击任何壁纸卡、未点「恢复默认壁纸」，未改 `WallpaperStore`／存储键／壁纸数据。**原因未查明，标记为待排查项，不在本轮下结论。**
2. 根级深 + 页面浅时，退场帧能看到页面背景**没有覆盖到状态栏区域**（顶部一条深墨绿露出）。这是呈现层的边界，不是外观覆盖失效；仅记录，未改代码。
3. `run` 的元素 id 会因设置页「DeepSeek 余额」异步刷新而整体位移一位（外观 15→14、壁纸行 2 稳定）。以后自动化要先等刷新落定。

## 8. 源码修改与最终状态
- 本轮改动过 **2 个文件**：`App.swift`（2 行插入，已还原）、`TempAppearanceProbe.swift`（新增，已删除）。
- **正式 Swift 源码净改动 = 0**：`grep TEMP|TempAppearance|TempProbeSink` 全工程 0 命中；`App.swift` 第 29–34 行与改动前逐字一致（`WindowGroup {` / `LaunchGate()` / `.tint(.primary)` / `.environment(\.visualQuality, …)`）。
- 无持久化残留：临时开关不写 UserDefaults / AppStorage / SwiftData；App 重启即回 `System`。
- Build：临时态 2 次 `Build succeeded`；清理后**再 Build 1 次 `Build succeeded`**。
- 未做清理后运行验证（本请求 `run` 配额 5 次已用尽：①System→Dark→Light→System 轮转 ②导航失败重试 ③深色壁纸页 ④页面内浅色 ⑤关闭退场）。静态等价性由「逐字还原 + 编译通过」保证。

## 9. 要把 BLOCKED 转成 PASS 需要什么
1. 项目 6：再跑 1 次（进页 → 浅色 → 关闭 → 等 1.5s → 采样/截图）。
2. 真实系统深色跟随：需要把设备系统切到深色（人工），或用系统级 override 在测试专用进程里模拟——后者会改变「系统深色」语义，必须单独标注。
