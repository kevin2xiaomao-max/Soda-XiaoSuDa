# 2-C1 收尾实施报告 · 主卡静态高光（C 方案）+ 侧栏标题安全区修复

日期：2026-12-15　基线与文件数：112 Swift（本批未增删文件）。工作区按用户给定基线 c44601c / 725710d0 内容进行（本环境无 git，无法读 HEAD / 上传 GitHub / 导出源码包或算 SHA-256，见文末）。

---

## 1. 修改文件清单

| 文件 | 修改原因 | 行数变化（约） |
|---|---|---|
| `VisualFX.swift` | 任务 A：删掉陀螺仪动态高光（`DeviceTilt` 类 + 20Hz `CMMotionManager` 监听、`TiltSpecular`、`TiltSpecularLayer` 的传感器启停），换成固定角度、低强度的静态高光 `HeroSpecular` / `HeroSpecularLayer`；`heroCard()` 仍走 `themeSurface(.keyCard)` 并保持「材质 → 高光 → 内容」层次；顺带把 `VisualQuality` 里提到陀螺仪的三处说明文字改成「静态高光」（旧键 `visualQuality` 与 `usesTilt` 名字、语义不动） | 339 → 约 288（−51） |
| `Sidebar.swift` | 任务 B：新增 `SidebarTopSafeAreaProbe`（UIViewRepresentable，读面板真实 UIKit `safeAreaInsets.top`）与 `@State topSafeInset`；标题行 `padding(.top, 6 + topSafeInset)` | 835 → 约 905（+70） |

未改动：`ContentView.swift` / `TabCardHost.swift` / `ThemeTokens.swift` / `Motion.swift` / `TodaySummary.swift` / SwiftData / Repository / AI 链 / Keychain / 全部主题配置。Build：`Build succeeded`（诊断 print 已全部移除，无新增 warning）。

---

## 2. 任务 A：静态高光实现

### 2.1 传感器监听是否完全移除

**是。** `VisualFX.swift` 已删除：
- `import CoreMotion`（VisualFX.swift 内不再有 CoreMotion / CMMotionManager 引用；全项目 grep `DeviceTilt|TiltSpecular|CMMotion` 只在 VisualFX 的说明注释里出现旧名字）；
- `@Observable final class DeviceTilt`（唯一的 `CMMotionManager` 持有者与 `startDeviceMotionUpdates` 调用）；
- `TiltSpecular` 的 `rotationEffect(-24°)/offset(tilt)/animation(easeOut 0.18)` 以及 `TiltSpecularLayer` 的 `onAppear/onDisappear/onChange` 启停。

新代码没有任何计时器、动画、传感器或状态。

### 2.2 新实现（`HeroSpecular`，方案 C）

- 固定角度斜向柔光：`LinearGradient`，`startPoint` (0.14, 0) → `endPoint` (0.72, 0.92)，**只占卡面左上那一段**，0.46 之前白就归零（不是一条横穿卡面的亮带：无对称明暗条）。
- 峰值：深色 `0.10`（旧动态亮带 0.16）；浅色 `0.34`（旧 0.55）。浅色另在底缘压 `0.022` 的近白白灰（深色 0），让纯白实色卡也有一点点体积；纯白卡上白叠白几乎看不见，不破坏白底。
- 层位置与旧实现完全一致：`heroCard()` 里 `ZStack { themeSurface(.keyCard); HeroSpecularLayer }`——**页底 → 材质 → 高光 → 内容**，折角 overlay 在内容之后；`clipShape` 卡圆角、`allowsHitTesting(false)`、`accessibilityHidden(true)`。不绕过 ThemeTokens / themeSurface / 材质矩阵。
- 档位：`active = quality.usesTilt && !reduceMotion`（只有完整档画；精简 / 省电 / Reduce Motion 整层不画，与旧行为一致）。
- 未改：主卡尺寸、布局、金额显示、折角手势、其他卡片、`VisualFX.swift` 里的水位（`CardLiquidLevel` / `liquidCard`）等无关效果。

### 2.3 验收测试（六种材质组合）

| 组合 | 结果 | 说明 |
|---|---|---|
| 浅色 + 毛玻璃 | **PASS（本轮新图）** | 17:27 那轮开局截图：今天页收款大卡整面干净、左上极淡柔光，无亮带；金额 •••• 与文字清晰。 |
| 浅色 + 液态 | 代码路径已切到（17:27 那轮结束状态 = 浅色+液态，外观页图显示 浅色✓ / 当前样张：液态✓）；**主卡截图 NOT RUN** | run 配额已用尽（见 §5） |
| 浅色 + 纯白实色 | NOT RUN | 同上 |
| 深色 + 毛玻璃 | NOT RUN | 同上 |
| 深色 + 纯白实色 | NOT RUN | 同上 |
| 深色 + 液态 | NOT RUN | 同上 |
| 不随倾斜变化 | 代码级 PASS（已无传感器、无动画） | 运行态人工倾斜 NOT RUN |
| 传感器监听移除 | PASS（grep 证据见 2.1） | — |
| Reduce Motion | 代码级 PASS（`!reduceMotion` 门控不变）；运行态 NOT RUN（工具改不了系统开关） | — |
| 降低透明度 | 沿用既有矩阵（.themeSurface 落 solid）；按任务书不重测 | — |

---

## 3. 任务 B：侧栏标题安全区

### 3.1 根因（实测数据）

诊断 print（已删）在侧栏面板背景 GeometryReader 与 UIKit 同时读数（375×812）：
- `UIWindow.bounds = (0,0,375,812)`，`window.safeAreaInsets.top = 61.0`、`bottom = 30.33`（灵动岛区域到 61pt）；
- 面板实际 frame：`size = (292.5, 812)`，`frame(in: .global).minY = 15.33`；面板背景上 SwiftUI `GeometryReader.safeAreaInsets.top = 15.33`；
- 修复前标题：`Header "Soda 小苏打" (24, 20 113×24)`，关闭钮 (237, 10 44×44)——落在 0–61pt 灵动岛区域内。

机制：根层 `ContentView` ZStack 里有 `ignoresSafeArea` 的背景（页底、浮卡），把 ZStack 撑成整窗 812 高；系统再把它在安全区（61…781.67）里垂直居中，于是 ZStack 顶边落在 61 − (812−720.67)/2 = **15.33pt**。所有忽略安全区的子层（侧栏面板就是其中之一）都从 15.33pt 起画；面板只加了 6pt 顶部内让 → 标题进入灵动岛区域。SwiftUI 自己的 safeAreaInsets 只报 15.33pt，不够让开灵动岛。

### 3.2 修复（不写死偏移、不改 2-C0 几何）

- 新增 `SidebarTopSafeAreaProbe: UIViewRepresentable`（`Sidebar.swift` 私有）：作为面板背景挂在 `frame(width: 292.5)` 之后，UIKit 按这个 UIView 在窗口里的真实位置给 `safeAreaInsets` → 面板压进顶部安全区多少就报多少（本机 **45.67pt** = 61 − 15.33）；`safeAreaInsetsDidChange / layoutSubviews / didMoveToWindow` 时回传（async，不触发 SwiftUI 更新期改状态）。
- 标题行：`.padding(.top, 6 + topSafeInset)`。面板顶边已在安全区下时 `topSafeInset = 0`，标题仍在安全区下 6pt。
- 未动：侧栏宽 292.5（78%）、分组、行高 52、图标 24×24、左缘 24、行间距、底部三胶囊、`.frame(width:)` 与外层几何。只在 `SidebarView` 内部把「标题顶距」换成实测值，菜单列表随之下移同一段。

### 3.3 验证

| 项 | 结果 | 证据 |
|---|---|---|
| 浅色 + 毛玻璃 打开侧栏 | **PASS（本轮新图）** | 修复后元素表：`Header "Soda 小苏打" (24, 77 113×24)`、`Button "收起侧边栏" (237, 67 44×44)`；截图可见标题完整、在灵动岛区域（≤61）之下 16pt，`常用` 123、首行 146…末行「晨报播报」491，底部 设置/全局搜索/记一笔 777 未动 |
| 深色 + 毛玻璃 打开侧栏 | NOT RUN | run 配额用尽，未切到深色 |
| 不同屏幕尺寸 / 横屏 / 分屏 | 未逐项实测；机制由系统 safeAreaInsets 给，不含硬编码 | — |

---

## 4. 回归测试

| 项 | 结果 |
|---|---|
| 侧栏打开（[1] 打开侧边栏） | PASS（本轮多次，元素表 + 截图） |
| 侧栏 → 设置 → 滚动 → 主题与外观 | PASS（本轮 2 次完整路径） |
| 外观/材质即时切换（浅色+毛玻璃 → 浅色+液态） | PASS（外观页「当前样张：液态」+ 勾选；本轮新图） |
| 侧栏关闭 / 边缘右滑 / 左滑 / 四 Tab 点按 / 加号新建菜单 / 其余入口点按 | NOT RUN（本批未做，属于不重做已 PASS 项 + 配额） |
| 冷启动保持 | NOT RUN（仅 1 轮切换后未再冷启动验证） |
| SwiftData / AI 写入 | 未触碰；未实测 NOT RUN |
| Build | PASS（`Build succeeded`，无新增 print/warning） |

---

## 5. 本轮未完成 / 待下一步（重要）

**run 配额 5/5 已用尽**（3 次诊断读数 + 1 次修复验证 + 1 次主题切换）。因此：

1. **当前设备设置 = 浅色 + 液态，尚未恢复浅色 + 毛玻璃**。下一步只需一次 run：打开侧边栏 → [11] 设置 → 向下滚 → [6]「主题与外观、浅色」→ 点 [9]「毛玻璃，原生 Material 磨砂，卡面通透。」
2. 六组合主卡截图缺 5 张；深色侧栏两张（毛玻璃、实色）未拍；深色下静态高光观感未人工确认（从参数推算：深色峰值 0.10，次级文字 #A7B0AB 在被提亮的最亮处约 #2D3230 上对比度约 5.8:1，仍 > 4.5:1）。
3. 陀螺仪「不随倾斜变化」、Reduce Motion 开关、降低透明度实机：运行态 NOT RUN（工具不能倾斜设备 / 改系统开关 / 按任务书不重测）。
4. GitHub 上传、提交号、源码包导出与 SHA-256：本环境没有 git / 打包 / 上传工具，无法完成，需由有仓库权限的一方从工作区文件导出。

---

## 6. 说明 · 未扩大范围

- `TodaySummary.swift` 里第 120 行附近还有一句旧注释「强玻璃 + 陀螺仪高光」——该文件不在本批允许改动清单内，未动；只是注释，不影响行为，可下次顺手改。
- `VisualQuality.caption` 的三句文案（"收款大卡的静态高光"）仍在 `VisualFX.swift` 内，随高光实现一起改，避免设置页还写「随倾斜流动的高光」；未增删任何设置开关或持久化键。
