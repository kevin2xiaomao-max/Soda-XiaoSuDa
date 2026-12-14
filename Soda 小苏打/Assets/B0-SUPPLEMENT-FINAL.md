# B0 补充验证 · 最终报告（Soda 小苏打）

文档版本：v3（合并第 1 轮、第 2 轮深色侧、第 3 轮退出恢复补测）
日期：2026-12-14
范围：B0 补充验证（反向外观 / 冷启动首帧 / 壁纸生产入口 / 深色侧外观覆盖）
状态声明：**未进入 B1，未开发正式 Theme Center，未改动正式 Swift 源码**
代码基线：三轮结束后正式源码净改动 = 0，无临时探针残留，`Build succeeded`

---

## 0. 判定总表

| 编号 | 项目 | 判定 | 一句话结果 |
|---|---|---|---|
| A1 | 反向外观（系统深 → App 强制浅） | **BLOCKED** | 运行环境无法切换设备系统外观，替代实验未授权执行 |
| A2 | 冷启动首帧（闪白 / 闪错色） | **BLOCKED** | 无录屏 / 逐帧能力，可观察窗口起点晚于开屏交班 |
| A3 | 壁纸生产入口（真实 ProfileView 链路） | **PASS** | 真实链路打通，页面按系统浅色正确渲染 |
| B1 | System → Dark：SwiftUI / UIKit trait / Paper.background | **PASS** | 五层 trait 同步转深，Paper 解析为 #061A13 |
| B2 | Dark → Light：三者同步 | **PASS** | 五层同步转浅，Paper 回 #F7F7F1 |
| B3 | Light / Dark → System：无残留强制覆盖 | **PASS** | override 回到 unspecified（真清除，非改写为 light） |
| B4 | 根级 Dark 下从真实入口进 WallpaperView | **PASS** | 整页深色，分段默认深色，槽 = glowInk |
| B5 | 页面内 `editing` 浅色/深色作用于整个壁纸页 | **PASS** | 页面内覆盖压过根级覆盖，整页翻浅 |
| B6 | 退出壁纸页后根级外观恢复、其他页面无残留 | **PASS** | presented 层 2→1，override 由 L 回 D，无残留 |

**边界声明（全文最重要的一条）**
B1–B6 验证的全部是**「App 强制外观」**链路（应用层 `preferredColorScheme`）。
设备系统外观自始至终为**浅色**（多次采样的 `uicur=L` 可证），因此**「真实系统深色跟随」仍未验证**。
不得用 B1–B6 的 PASS 推断系统深色跟随也成立。

---

## 1. 采样方法与字段定义

### 1.1 探针行格式
```
[PROBE] <tag> sw=? uicur=? win=? vc=? vcOvc=? winOvc=? top(d=n)=? topOvc=? P=<当前解析>/d<深色解析>l<浅色解析>
```

| 字段 | 含义 |
|---|---|
| `sw` | SwiftUI `@Environment(\.colorScheme)` 的读取值 |
| `uicur` | `UITraitCollection.current.userInterfaceStyle` |
| `win` | key window 的 `traitCollection.userInterfaceStyle` |
| `vc` | `window.rootViewController` 的 `traitCollection.userInterfaceStyle` |
| `vcOvc` | `window.rootViewController.overrideUserInterfaceStyle` ← **覆盖真正写在这里** |
| `winOvc` | key window 的 `overrideUserInterfaceStyle`（实测恒为 U） |
| `top(d=n)` | `d` = presented VC 的层数；`top` = 最上层 presented VC 的 trait |
| `topOvc` | 最上层 presented VC 的 `overrideUserInterfaceStyle` |
| `P` | `Paper.backgroundUIColor` 在当前 trait 下的解析值；`d…`/`l…` 为强制深色 / 强制浅色解析 |

取值：`L` = light，`D` = dark，`U` = unspecified。
采样频率 1Hz，仅在值变化时打印。

### 1.2 探针与临时开关的整体说明
- 临时文件 `TempAppearanceProbe.swift`：`TempAppearanceMode{system/light/dark}`、单例 `TempAppearance`（不持久化、不写 UserDefaults / AppStorage / SwiftData、不在正式设置页露面）、`TempAppearanceRoot`（唯一职责：`content.preferredColorScheme(mode.scheme)`，`system` 传 `nil`）、`TempProbeSink` + `TempProbe`（采样）。
- `App.swift` 两行接线：`LaunchGate()` 上 `.overlay(TempProbeSink())`，链尾 `.modifier(TempAppearanceRoot())`。
- 三轮全部结束后：临时文件已删除，`App.swift` 已逐字还原。

### 1.3 可重复性
同一状态下连续两帧采样（间隔 0.6–1.2s）数值完全一致，无滞后漂移；同一链路在两次独立运行中给出相同结论（B4/B5 与 B6 的 `S0` 行一致）。

---

## 2. A1 反向外观验证（系统深 → App 强制浅）

### 2.1 定义
在当前「App 完全跟随系统明暗」的正式态下，验证**系统为深色**时若在根级强制浅色，SwiftUI `ColorScheme`、UIKit trait、`Paper.background` 解析值三者是否同步变化，以及恢复 `nil` 后是否正常跟随系统。

### 2.2 计划步骤
1. 让设备系统处于深色。
2. 临时在根级接线 `preferredColorScheme(.light)`（文件与改动先声明后执行）。
3. 同一次采样内读取三方：`@Environment(\.colorScheme)`、`UITraitCollection`、`Paper.backgroundUIColor` 解析值。
4. 恢复 `nil`，确认跟随系统。

### 2.3 实际发生
- **第 1 步无法完成**：`run` 的能力集只有 tap / scroll / type / back / wait / shot，既不能打开系统「设置」，也不能改控制中心外观，更不能设置 `UIUserInterfaceStyle` 全局偏好。
- 实测设备当前状态为**浅色系统**：基线运行（t≈6s）截图为暖白纸面 + 深墨字 + 薄荷绿壁纸（浅色槽 `moss`），与后续采样 `uicur=L` 一致。
- **第 2–3 步未执行**：为制造「底层深色」而临时把 window 打成 dark、再叠加根级 `preferredColorScheme(.light)` 的替代实验，因 `run` 配额用尽而未跑；第 3 轮授权仅覆盖「退出恢复再测 1 次」，**未授权**执行该项替代实验。
- 按「不得用推测代替实测」的硬要求，**不判 PASS，也不判 FAIL**。

### 2.4 结果
**BLOCKED。**

### 2.5 已获得的旁证（不作为 A1 的 PASS 依据）
- 源码审计：全工程 `preferredColorScheme` 只有 2 处，且都在**页面内部**——`Wallpaper.swift:85`（`WallpaperView` 的 `.preferredColorScheme(editing)`）、`Clock.swift:570`（整屏时钟页）；`App.swift` / `LaunchGate.swift` / `ContentView.swift` **根级为零**，也无 `overrideUserInterfaceStyle`。
- 浅色侧的「`nil` 跟随系统」为间接 PASS：正式态、无探针时 `ProfileView` 的 `@Environment(\.colorScheme)` 解析为 light，并通过三重独立信号交叉印证：
  1. 设置页小字读到的壁纸名是浅色槽的值（`墨绿光晕` = `moss`；深色槽默认是 `墨绿光` = `glowInk`）；
  2. 壁纸页分段控件默认停在「浅色」（`onAppear { editing = scheme }`）；
  3. 壁纸页文案「现在用的是**浅色**：墨绿光晕」。
- `Paper.background` 呈现值：浅色下页面底为暖白族（`#F7F7F1`），与截图一致。

### 2.6 未验证的限制
- 真实系统深色下的解析结果。
- 三方**同帧**数值对照（需要探针；本轮探针在深色侧用过，但输入是应用层覆盖而非系统深色）。
- UIKit trait 在「系统深色」语境下的取值本身未被观测过。

---

## 3. A2 冷启动首帧验证

### 3.1 定义
检查根级 `preferredColorScheme` 生效之前，是否存在**按系统外观进行的初始求值**，并确认启动过程是否出现闪白或闪错颜色。重点对象：`LaunchGate` 的首帧、`WallpaperPlateView(light:)`。

### 3.2 计划步骤
1. 用录屏或逐帧截图覆盖「SwiftUI 首帧 → 开屏 → 首页」全过程。
2. 观察是否存在与目标外观不一致的帧。
3. 检查 `LaunchGate` / `WallpaperPlateView(light:)` 的首帧配色来源。

### 3.3 实际发生
- **录屏不可用**：`run` 只提供静态 `shot`。
- **逐帧不可用**：`seconds` 最小为 2s，截图落在启动后 ≥2s；而 `SplashView` 在 1.5s 就交班（0.00 图标 / 0.22 字标 / 0.48 绿线 / 1.50 交班）。开屏本身与更早的帧都落在可观察窗口之外。
- 因此**无法用实测帧判定**是否闪白/闪错色。

### 3.4 结果
**BLOCKED。**

### 3.5 源码级审计（推断，非实测；未修改任何正式代码）
- `LaunchGate` 首帧只画 `WallpaperPlateView(light: scheme != .dark)`，`scheme` 直接取自环境；根级没有任何 `preferredColorScheme`，所以不存在「先在系统外观下求值、随后被强制外观覆盖」的路径。
- 浅色系统下的时序推断：第 1 帧 = 暖白纸面渐变（`#F7F7F1 → #EFF2E9`）→ 第 2 帧 `SplashView` 盖上**写死的深墨绿**（`SplashBackdrop`，不随外观）。逻辑上存在 1 帧暖白→墨绿跳变（60Hz ≈ 16.7ms，120Hz ≈ 8.3ms）。
- 深色系统下首帧与开屏同属墨绿族，推断无跳变。
- 第 3 轮的附带发现与此相关：采样出现过 **`sw=L` 而 `uicur/win/vc=D`** 的瞬间（见 §12），说明「UIKit 已应用覆盖、SwiftUI 环境仍读旧值」的窗口客观存在；但该现象仅在**存在强制覆盖**时成立，不足以证明或否定冷启动闪色。

### 3.6 未验证的限制
- SwiftUI 首帧之前的系统 LaunchScreen 底色：Appwright 生成的启动屏无法在此环境检查。若它偏白，则浅色冷启动的「闪」会从启动屏开始 —— **这是最可能的未验证风险点**。
- 开屏内部动画的逐帧表现。
- 首页首帧与壁纸首绘的先后（T7）未取到帧级证据。

---

## 4. A3 壁纸生产入口复核

### 4.1 定义
从**真实产品入口**（`ProfileView` 的壁纸设置项）打开 `WallpaperView`，确认这是生产链路而非实验挂点，并检查页面在系统外观下的渲染。

### 4.2 操作步骤（真实点击）
今天页 →「打开侧边栏」→ 侧边栏底部「设置」→ 设置页「外观」格 → 二级页「壁纸」行 → `WallpaperView(asPage: true)`。

### 4.3 实际运行结果
- 4 次点击后出现壁纸页：页眉「壁纸」+ 右上「关闭壁纸」圆钮 + 「改哪一套」分段控件 + 壁纸网格 + 节日主题 + 场景壁纸 + 页底按钮。
- a11y 快照 29 个元素：`[1] 关闭壁纸 / [3] 浅色 / [4] 深色 / [8]–[17] 壁纸卡 / [13] 墨绿光晕 = 正在使用 / [19] 自动跟节日 / [25]–[27] 页底按钮`。
- 页面整体按**系统浅色**渲染：暖白卡片、深墨字、薄荷绿壁纸。

### 4.4 结果
**PASS**（入口链路 + 系统浅色下的页面渲染）。

### 4.5 证据
- 入口源码：`ProfileView.swift:132` 的 `fullScreenCover` → `ProfileView.swift:133` `WallpaperView(asPage: true)`；不是此前根级 `fullScreenCover` 实验挂点。
- 截图 2 张（浅色壁纸页全屏、含「现在用的是浅色：墨绿光晕」文案）。
- 元素树坐标范围覆盖整屏 375×812pt（页面为全屏态）。

### 4.6 未验证的限制
- 当时未测「切深色 + 退出恢复」（后续由 B4/B5/B6 补齐）。
- 浅色槽内容与更早记录不一致（见 §13.2）。

---

## 5. B1 System → Dark

### 5.1 定义
在 `TempAppearance = system` 起始态下切到 `dark`，验证 SwiftUI `ColorScheme`、UIKit trait、`Paper.background` 解析值三者是否同步进入深色。

### 5.2 操作步骤
临时开关固定为轮转模式（不改代码即可完成三段切换，单次运行、零点击）：
`A0(system)` → `B(dark，两帧)` → `C(light，两帧)` → `D(system，两帧)`，1Hz 采样，值变即打印。

### 5.3 实际运行结果（逐字）
```
[PROBE] A0-system sw=L uicur=L win=L vc=L vcOvc=U winOvc=U top=L topOvc=U P=F7F7F1/d061A13lF7F7F1
[PROBE] sink sw=D
[PROBE] B1-dark   sw=D uicur=D win=D vc=D vcOvc=D winOvc=U top=D topOvc=D P=061A13/d061A13lF7F7F1
[PROBE] B2-dark   sw=D uicur=D win=D vc=D vcOvc=D winOvc=U top=D topOvc=D P=061A13/d061A13lF7F7F1
```

### 5.4 结果
**PASS（App 强制深色）。**

### 5.5 证据与机制
- 五个层面同时转深：`sw / uicur / win / vc / top` 全部 `L → D`。
- `Paper.backgroundUIColor` 由 `F7F7F1` 解析为 `061A13`，即笔记中的 `darkBaseRGB`；同一 color 双向解析 `d061A13/lF7F7F1` 全程不变 ⇒ 是动态色，随 trait 变化。
- **机制细节**：`vcOvc` 由 `U → D`，而 `winOvc` **始终为 `U`**。即 SwiftUI 把强制外观写在 **hosting rootViewController 的 `overrideUserInterfaceStyle`** 上，**不写 UIWindow**；window 的 trait 是从 VC 传播而来的。→ 任何只读 `UIWindow.overrideUserInterfaceStyle` 的代码都看不到这层覆盖，不能拿它当判据。
- 两帧重复完全一致 ⇒ 无二次求值、无滞后漂移。

### 5.6 未验证的限制
- 此处深色来自**应用层覆盖**，不是系统深色；不能替代 A1 中「系统深 → 强制浅」的验证。
- 切换的先后顺序 / 耗时未测（1Hz 只能证明数百毫秒内已收敛）。
- 深色下各页面的对比度、深色壁纸渲染质量不在本轮范围（仅 1 张截图）。

---

## 6. B2 Dark → Light

### 6.1 定义
从 `dark` 切到 `light`，验证三者是否同步回浅色，且无「SwiftUI 变了、UIKit 没变」的错位。

### 6.2 操作步骤
同 B1 的轮转，`B(dark) → C(light)`，采样两帧。

### 6.3 实际运行结果（逐字）
```
[PROBE] sink sw=L
[PROBE] C1-light sw=L uicur=L win=L vc=L vcOvc=L winOvc=U top=L topOvc=L P=F7F7F1/d061A13lF7F7F1
[PROBE] C2-light sw=L uicur=L win=L vc=L vcOvc=L winOvc=U top=L topOvc=L P=F7F7F1/d061A13lF7F7F1
```

### 6.4 结果
**PASS。**

### 6.5 证据
`sw / uicur / win / vc / top` 全部 `D → L`；`vcOvc`、`topOvc` 由 `D → L`（注意：此处 override 仍是 **L 而非 U** —— 因为强制目标是 light，属于「改写为 light」而不是「清除」）；`P` 回到 `F7F7F1`。两帧一致。

### 6.6 未验证的限制
同 B1（应用层覆盖语境；无耗时曲线）。

---

## 7. B3 Light / Dark → System（无残留覆盖）

### 7.1 定义
从强制 light / 强制 dark 回到 `system`，确认强制覆盖被**真正清除**（回到 `unspecified`），而不是被改写为某个固定外观。

### 7.2 操作步骤
轮转最后一段：`C(light) → D(system)`，采样两帧。

### 7.3 实际运行结果（逐字）
```
[PROBE] D1-system sw=L uicur=L win=L vc=L vcOvc=U winOvc=U top=L topOvc=U P=F7F7F1/d061A13lF7F7F1
[PROBE] D2-system sw=L uicur=L win=L vc=L vcOvc=U winOvc=U top=L topOvc=U P=F7F7F1/d061A13lF7F7F1
[PROBE] CYCLE-DONE
```

### 7.4 结果
**PASS（就本链路而言）。**

### 7.5 证据
- `vcOvc`、`topOvc` 由 `L / D` 回到 **`U`（unspecified）** ⇒ 是**真清除**，不是「被写成 light」。
- `win / vc / top` 全部回到 `L`，与设备系统浅色一致；`P` 回到 `F7F7F1`。
- 与 B2 对照：B2 的 `vcOvc=L`（强制浅）、B3 的 `vcOvc=U`（跟随系统），两者在同一字段上可区分 —— 这是「真清除」的直接证据。

### 7.6 未验证的限制
- 「回到 system」的实际跟随行为只在本机浅色下验证过；系统切深色后的跟随未验证（属 A1/暂缓项）。

---

## 8. B4 根级 Dark 下从真实入口进 WallpaperView

### 8.1 定义
在根级强制 `dark` 生效的前提下，从真实 `ProfileView` 壁纸入口打开 `WallpaperView`，检查页面是否继承深色、分段控件初值、以及入口是否有外观归属错误。

### 8.2 操作步骤
临时开关固定 `dark` 启动 → 今天页「打开侧边栏」→「设置」→ 等 2000ms →「外观，墨绿光」→「壁纸、墨绿光」→ 等 1400ms → 截图。

### 8.3 实际运行结果
- 壁纸页整体**深墨绿底 + 深色卡片 + 白字**，页眉「壁纸」正常。
- 「改哪一套」分段默认停在 **深色**（`editing` 初值 = 环境 scheme = dark）。
- 文案「现在用的是深色：墨绿光。」= 深色槽默认值 `glowInk`；设置页卡片标题同步为「外观，墨绿光」。
- 采样全程：`sw=D uicur=D win=D vc=D vcOvc=D top=D topOvc=D P=061A13` **稳定不变**。

### 8.4 结果
**PASS。**

### 8.5 证据
- 同次运行的采样行（进入壁纸页前后一致，页面未改动根级外观）。
- 截图 1 张：深色壁纸页全屏。
- 元素树：`[0] 壁纸 页眉 / [1] 关闭壁纸 / [3] 浅色 / [4] 深色 / [6] 墨绿光 = 正在使用`。

### 8.6 未验证的限制
- 深色下壁纸网格缩略图的色彩准确性未逐张核对（只做了整页判读）。

---

## 9. B5 页面内 `editing` 作用于整个壁纸页

### 9.1 定义
在根级强制 `dark` 保持不变的情况下，用页面内 `.preferredColorScheme(editing)` 把页面切到浅色，验证①页面内覆盖能否压过根级覆盖，②作用范围是否覆盖整页（而非只换壁纸）。

### 9.2 操作步骤
同 B4 链路进入壁纸页 → 点分段「浅色」→ 等 800ms。

### 9.3 实际运行结果（逐字）
```
[PROBE] S sw=D uicur=D win=D vc=D vcOvc=D winOvc=U top=L topOvc=L P=061A13/d061A13lF7F7F1
```

### 9.4 结果
**PASS。**

### 9.5 证据
- `top` / `topOvc` 由 `D → L`，而 `sw`（根）与 `vcOvc`（根 VC）仍为 `D` ⇒ **页面内覆盖压过根级覆盖，且覆盖只落在被 present 的那个 VC 上**。
- 视觉：整页同时翻浅 —— 背景浅绿壁纸、卡片浅色、文字转深墨、页眉「壁纸」转黑、分段落回「浅色」。不是只换壁纸，也不是部分元素跟随。
- `P` 仍为 `061A13` ⇒ 根级 trait 未被页面污染。
- 截图 1 张（浅色壁纸页，含「现在用的是浅色：端午」文案）。
- 元素树：`[5]` 文案由「深色：墨绿光」变为「浅色：端午」；页底按钮由 `[25] 恢复默认壁纸` 变为 `[25] 换一张照片 / [26] 移除照片 / [27] 恢复默认壁纸`（浅色槽存在照片相关内容）。

### 9.6 未验证的限制
- 浅色槽内容与本轮更早记录不一致（`端午` vs `墨绿光晕`），原因未查明（见 §13.2）。
- 根级 Dark + 页面浅色时，退场帧可见页面背景未覆盖到状态栏区域（顶部露出约 20–55pt 深墨绿）。属呈现层边界，非外观覆盖失效；仅记录，未改代码。

---

## 10. B6 退出壁纸页后根级外观恢复

### 10.1 定义
在根级强制 `dark`、页面内已切浅色的状态下关闭壁纸页，验证①根级外观是否恢复为强制深色，②presented 覆盖是否随之销毁，③返回其他页面后是否残留浅色覆盖。

### 10.2 历史
- 第 2 轮首次尝试判 **BLOCKED**：关闭那一步回报 `no effect`，最后截图停在**退场动画中间**（顶端露出约 20–55pt 深墨绿、页眉整体下移约 20pt），未取到退出后的稳定采样。
- 第 3 轮获授权补测 1 次，本次通过。

### 10.3 操作步骤（一次运行，8 步）
1. 今天页 →「打开侧边栏」
2. →「设置」
3. →「外观，墨绿光」
4. 等 900ms
5. →「壁纸、墨绿光」
6. →「浅色」
7. →「关闭壁纸」
8. 等 1600ms

### 10.4 实际运行结果（逐字）
```
[PROBE] S0        sw=L uicur=L win=D vc=D vcOvc=D top(d=0)=D topOvc=D P=061A13/d061A13lF7F7F1
[PROBE] sink      sw=D uicur=D win=D vc=D vcOvc=D top(d=0)=D topOvc=D P=061A13/d061A13lF7F7F1
[PROBE] S         sw=D uicur=D win=D vc=D vcOvc=D top(d=1)=D topOvc=D P=061A13/d061A13lF7F7F1   ← 进入壁纸页前
[PROBE] S         sw=D uicur=D win=D vc=D vcOvc=D top(d=2)=L topOvc=L P=061A13/d061A13lF7F7F1   ← 页内选浅色
[PROBE] S         sw=D uicur=D win=D vc=D vcOvc=D top(d=1)=D topOvc=D P=061A13/d061A13lF7F7F1   ← 关闭后
```

### 10.5 结果
**PASS**（原 BLOCKED 已闭合）。

### 10.6 逐条对照验证要求
1. **根级强制 Dark 进入** —— `S0` 已 `win=D vc=D vcOvc=D`，进入壁纸页先前根级即为深色。
2. **页面内部外观选择** —— `top(d=2)=L topOvc=L`：壁纸页 VC 的 override 变为 light，整页翻浅；同一行 `sw=D`、`vcOvc=D` 未变。
3. **关闭后根级恢复** —— `top(d=1)=D topOvc=D`：presented 层数 2→1，最上层 override 回到 **D**（= 根级强制值），**无残留 light 覆盖**。
4. **其他页面无残留** —— 步骤 8 的元素列表为 `外观` 页（`[0] 外观 / [1] 返回设置 / [2] 壁纸、墨绿光`），壁纸页已消失；收尾截图另见 `今天` 页（深墨绿背景、白色大标题、深色卡片、底栏完整），**无任何浅色块或浅色控件残留**。
5. **UI 未受污染** —— `vcOvc` 全程 `D`，说明退出只销毁了 presented 层的覆盖，没有反向改写到根 VC。

### 10.7 证据
- 上述 5 行采样（含 `d=0/1/2` 层数变化，可直接读出「覆盖随 presented VC 生灭」）。
- 截图：深色壁纸页（B4）、浅色壁纸页（B5）、`外观` 页深色、`今天` 页深色。

### 10.8 未验证的限制
- 退出**动画期间**的逐帧外观（只取到动画结束后的稳定态）。
- 退出后 **SwiftUI 环境**是否与 UIKit 同步立刻回位：采样只有 1Hz，`sw` 与 `top` 在同一行更新，无法区分先后。
- 步骤 7「关闭壁纸」仍回报 `no effect: the action did nothing visible`：检查器**元素列表滞后一帧**的已知怪癖，实际点击已生效（步骤 8 已回到 `外观` 页）。不是 App 缺陷。
- 收尾截图落在 `今天` 页（设置面板已关），与步骤 8 元素列表（`外观` 页）不同步；按截图所见记录，成因不作解释、不作为判据。

---

## 11. 材质方向核对（只核对现状，未改动）

产品决定（已生效）：不再开发高斯模糊材质；只保留**原生 iOS 毛玻璃 Material** 与**实色**两种；不再做 Gaussian vs Material 对照；不新增 `UIBlurEffect` 高斯实现。

现状核对（全工程 grep）：
- **无 `UIBlurEffect`，无任何高斯材质实现。**
- 原生 Material 仅 2 处：`Clock.swift:653`（`.ultraThinMaterial` 圆角卡）、`Intro.swift:38`（`SodaGlassMark` 非 flat 时）。
- 主玻璃路径：`Glass.swift` 的 `.glassEffect`（系统液态玻璃）+ `solid` 实色降级分支（降低透明度 / 省电档 / AB 实验开关）。
- `.blur(radius:)` 的十余处均为**装饰性光晕 / 柔光**（VoiceGlow、LiquidGlassRecorder、IslandToast、Privacy、TodoProgressCard 等），不是材质候选。
- B0-C 关于 `.ultraThinMaterial` 的观察按指示保留为「毛玻璃候选的初步证据」；本轮未做任何对照实验。

---

## 12. 附带发现（如实记录，均未修改代码）

1. **`sw` 与 `uicur` 的瞬间错位**：B6 的 `S0` 行出现 `sw=L` 而 `uicur/win/vc=D`，下一行 `sink` 才转为 `D`。说明存在「UIKit 已应用覆盖、`@Environment(\.colorScheme)` 仍读旧值」的瞬间。仅在有强制覆盖时成立，不足以判定 A2 的闪色问题，但将来排查冷启动值得盯这里。
2. **浅色槽内容与更早记录不一致**：更早的 B0 记录浅色槽 = `moss（墨绿光晕）`；B5 中壁纸页「浅色」显示为 **`端午`**（叶片/三角纹样场景壁纸），`自动跟节日 = 0`，文案亦称「现在不在节日窗口里」。本轮未点击任何壁纸卡、未点「恢复默认壁纸」，未改 `WallpaperStore`／存储键／壁纸数据。**原因未查明，按授权暂缓排查。**
3. **覆盖机制的判据陷阱**：`winOvc` 恒为 `U`，只看窗口 override 会得出「没有覆盖」的错误结论。
4. **`run` 自动化陷阱**：设置页「DeepSeek 余额」异步刷新会把元素 id 整体位移一位（「外观」15→14），自动化必须先等刷新落定或直接使用未位移时的 id。
5. **退场帧的状态栏带**：根级深 + 页面浅时，退场帧能看到页面背景未覆盖状态栏区域（顶部一条深墨绿露出）。属呈现层边界，仅记录。

---

## 13. 源码修改与终态核对

### 13.1 三轮累计触碰的文件
| 文件 | 改动性质 | 现状 |
|---|---|---|
| `App.swift` | 临时 2 行接线（`.overlay(TempProbeSink())`、`.modifier(TempAppearanceRoot())`） | **已逐字还原** |
| `TempAppearanceProbe.swift` | 临时新增（开关 + 探针） | **已删除** |

### 13.2 终态核对
- **正式 Swift 源码净改动 = 0。**
- `grep TEMP-B0-PROBE|TempAppearance|TempProbeSink|TempProbe` 全工程 **0 命中**。
- `App.swift` 结构核对（还原后）：`29: WindowGroup {` / `30: LaunchGate()` / `31–32: 注释 + .tint(.primary)` / `33–34: 注释 + .environment(\.visualQuality, …)`，与改动前逐字一致。
- **未改动**：`Glass.swift`、`Theme.swift`、`Wallpaper*.swift`、`WallpaperStore`、SwiftData / Repository / AI 链路、存储键、TabView、侧边栏、Splash / LaunchGate 本体、任何页面布局；**未新增** `UIBlurEffect` 或高斯实现。
- 临时开关**不持久化**（无 UserDefaults / AppStorage / SwiftData 写入），App 重启即回 `System`。
- **Build：临时态 3 次 `Build succeeded`；每轮清理后再 Build，均 `Build succeeded`。**

### 13.3 仅新增的文档资产（非代码、不参与渲染）
- `b0_supplement_verification_report.md`（第 1 轮）
- `b0_dark_side_report.md`（第 2 轮）
- `B0-SUPPLEMENT-FINAL.md`（本文件，v3 合并版）

---

## 14. 未验证清单与待批准事项

### 14.1 未验证（BLOCKED 或暂缓）
1. **真实系统深色跟随**（需把设备系统切到深色；本机恒浅色）— 按授权**暂缓**。
2. **A2 冷启动帧证据**（需录屏或更早帧捕获能力；含 LaunchScreen 底色）。
3. **A1 的替代实验**（底层打 dark + 顶层强制 light 的三方同帧对照）— 未授权。
4. **浅色槽「端午」异常**（与更早 `moss` 记录不符）— 按授权**暂缓排查**。
5. 退出动画期间逐帧外观；退出后 SwiftUI 环境与 UIKit 回位的先后顺序。

### 14.2 授权边界
- **B1 未获授权，未开始。**
- **正式 Theme Center 未获授权，未开发。**
- 临时开关、探针、测试代码**已全部移除**，未留下任何调试入口。

### 14.3 若要继续，需要什么
1. 一次运行：进页 → 浅色 → 关闭 → 等 1.5s 后采样（若需再确认，B6 已闭合，此项可选）。
2. 真实系统深色跟随：需人工把设备切深色后重跑 B1–B6 同套采样。
3. 冷启动：需要录屏或更早的帧捕获能力，否则只能保留源码级结论。
