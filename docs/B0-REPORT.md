 B0 三项已全部实测完毕，临时代码已清理，正式态 build 通过。

---

# B0 验证报告（Soda 小苏打 · 全局主题中心）

## 0. 开始前确认

| 项 | 结果 |
|---|---|
| 工作区源码 | **完整**：110 个 `.swift` + 8 个资产，与方案基线文件清单一致 |
| B0 所需文件 | `Perf.swift` ✅（`:73` `static var forcedLightScheme: Bool? = nil`）、`Wallpaper.swift` ✅（`:85` `.preferredColorScheme(editing)`）、`WallpaperBackground.swift` ✅、`Theme.swift` ✅（`:62-63` `darkBaseRGB=0x061A13` / `lightBaseRGB=0xF7F7F1`、`:69` `backgroundUIColor`、`:87` `background`）、`App.swift` ✅ |
| 基线 | 与方案 v2 引用的行号全部对得上（`Glass.swift:18/:310`、`Theme.swift:206/:211`、`BriefSync.swift:36/37/40/54`、`ProfileView.swift:9/132-133/422`）。**注意：我无法核对 GitHub HEAD `b424e80`，只能确认"与方案 v2 描述一致"** |
| 测试环境 | iPhone 真机 / **iOS 27.0** / 375×812pt @3x（1125×2436px）/ idiom=phone / **系统外观 = 浅色**（由 `rootScheme=nil` 时 `env.colorScheme=light` 反证） |

---

## 1. B0-A · 动态颜色 → **PASS（单方向 + 恢复，含 1 项残留）**

### 读数（同一 `Paper.backgroundUIColor` 的解析值，另打两档参照）

| 条件 | SwiftUI env | UIView trait | `UITraitCollection.current` | `Paper.background` 解析 | 判定 |
|---|---|---|---|---|---|
| 参照 light | — | — | — | **#F7F7F1** | 与基准 `0xF7F7F1` **逐位一致** |
| 参照 dark | — | — | — | **#061A13** | 与基准 `0x061A13` **逐位一致** |
| 根级强制 dark（系统 light） | **dark** | **dark** | dark | **#061A13** | **PASS** |
| 根级强制 light | **light** | **light** | light | **#F7F7F1** | PASS（但见残留①） |
| 根级 nil（恢复系统） | **light** | **light** | light | **#F7F7F1** | **PASS：回到系统外观** |

截图：强制 dark 那张是深墨绿底 + 墨绿光壁纸 + 深色玻璃卡；light 与 nil 两张是暖白底 + 晨光壁纸，两者**逐像素同款**（符合"nil = 无覆盖"）。

### 结论
1. **根级 `.preferredColorScheme` 确实驱动动态 `UIColor`**：`Paper.background` 从 `#F7F7F1` 变成 `#061A13`，SwiftUI 环境、UIKit trait、`UITraitCollection.current` 三者同步。→ **B3 不需要 `AppearanceBridge.swift`**（除非残留①翻案）。
2. 恢复 `nil` 后完全回到系统外观，无残留。→ `AppearanceMode.system` 的默认值设计成立。

### 残留①（必须在 B3 复核，不得写成已解决）
系统是**浅色**，所以"强制 light"与"跟随系统"结果相同，**这一方向不构成独立证据**。真正被证明的是"系统 light → 强制 dark 有效"。反向（系统 dark → 强制 light）**未测**——App 内无法切系统外观。机制上是同一层 `overrideUserInterfaceStyle`，置信度高，但按规矩记为**未验证**。

### 残留②（新发现，写给 B3）
强制 dark 那一次，日志顺序是：
```
[B0][SWIFTUI] env.colorScheme=light          ← 先有一次以系统外观完成的求值
[B0][TRAIT]   trait=light … Paper.bg=#F7F7F1 ← 随后才是 override 生效
[B0][TRAIT]   trait=dark  … Paper.bg=#061A13
[B0][SWIFTUI] env.colorScheme=dark
```
即**存在一次以系统外观完成的初始求值/布局**。7s 后的截图是深色，所以**没有证据说它上屏造成了闪白**；但冷启动首帧（`LaunchGate` 的 `WallpaperPlateView(light:)`）是否会有 1 帧浅底，**必须由 B3 用录屏或逐帧确认**。这是 B3 的真风险点，不是 B0 的失败。

---

## 2. B0-B · 壁纸试铺优先级 → **PASS**

### 做法
根级强制 **dark**，把**真实的** `WallpaperView(asPage: true)` 放进 `fullScreenCover` 打开（与生产同一 presentation 形态），页内 `Wallpaper.swift:85` 的 `.preferredColorScheme(editing)` 在树内更近一层。

### 实测
| 操作 | 现象 | 判定 |
|---|---|---|
| 打开（root=dark，editing 初值 = 环境 dark） | 整页深色，"现在用的是深色：墨绿光" | — |
| 点 **浅色** | 页面**整体变浅**：白玻璃卡、深墨字、浅色壁纸（晨光网格），分段控件也变浅；文案"现在用的是**浅色**：晨光网格" | **局部覆盖赢过根级 → 局部优先** |
| 点 **深色** | 整体**恢复深色**，壁纸回到墨绿光，选中态回到「墨绿光 · 正在使用」 | **退出/切回后外观正确复原** |

### 结论
1. 在 `fullScreenCover` 这种独立 presentation 里，**页内 `.preferredColorScheme(editing)` 优先于根级覆盖**。→ 生产里"全局固定深色 + 壁纸页试铺浅色"能正常工作，**不需要为它加例外**。
2. `WallpaperBackground(lightOverride: light)` 本来就跟 `editing` 走、与根级外观无关，所以壁纸那一半永远正确；被根级影响的是 `Paper/Ink` 与系统控件，而这两者也被局部覆盖拿回了。→ **试铺功能零风险**。
3. **残留**：我的挂点比生产浅一层（生产从 `ProfileView` 内的 `fullScreenCover` 打开，我挂在根上）。两者同为 cover presentation，结论应一致；B3 验收时再按生产路径复核一次。

### 副产品观察（B4 相关，非 B0 门槛）
打开壁纸页那一次 **peak +207MB**（对比首页 ~119MB）。原因结构清楚：`WallpaperView.grid` / `festivalSection` / `sceneSection` 里 16 张 `WallpaperTile` 各自渲染整张壁纸。→ **印证方案红线：主题中心只能用卡级小样张预览，绝不能把壁纸网格搬进主题中心。**

---

## 3. B0-C · 高斯 vs Material → **PASS（深色档，含 2 项残留）**

### 条件
同一 `WallpaperBackground()`（深色墨绿光晕壁纸）、两栏同尺寸（166×214pt）、同位置、同文字、同 1pt 描边，第三行是**现状 `GlassBackdrop(.strong)`** 参考。

### 观感（截图为准）

| | 左：`UIBlurEffect(.regular)` | 右：`.ultraThinMaterial` | 参考：现状液态玻璃 |
|---|---|---|---|
| 明度 | **明显更暗、更平** | **明显更亮**，透出壁纸的径向光泽 | 深底 + 亮棱 |
| 活力色/提亮 | 无，几乎纯压暗 | **有**，带一层白绿提亮（sheen） | 有系统镜面 |
| 颗粒感 | 无 | 无（Material 的"颗粒"在深色下不明显） | 无 |
| 边缘层次 | 基本没有，靠我加的外描边才看得出边界 | 有一圈自带的浅描边感 | **有棱**（高光边 + 内影） |
| 文字可读性 | 白字在暗底上**对比度最高** | 白字在亮底上，对比度仍够但有压低 | 好 |

### 判定
1. **三者肉眼可分**，且差异是**机制差异**（压暗 / 提亮 / 折射+棱），不是"透明度不同"。→ **Gaussian 值得作为独立材质保留**。
2. **高斯的观感是"哑光压暗"**，比液态玻璃朴素，但不劣化可读性，反而更稳。→ 满足"真实不同"的验收口径。
3. **不满足"明显更漂亮"**——如果产品预期高斯是"高级感更强的模糊"，实测结果会让人意外。建议 B4 的文案直接写清这是"哑光、压暗、不带反光"的一档，别暗示它是液态玻璃的升级。

### 性能（`phys_footprint`，本屏无 SwiftData/首页/长列表，故绝对值低）
| 相位 | 内存 |
|---|---|
| 三档同在 | **18.60 MB** |
| 仅高斯 + Material（移除液态卡） | **18.52 MB** |
| 仅液态（移除两张模糊板） | **18.44 MB** |
| 恢复三档 | **18.39 MB** |

**差异 ≤0.21MB，落在噪声内**：三档在本屏都不产生可测的内存层。**GPU/离屏合成次数无法用现有仪器测**（没有 Instruments/FPS 采样；`-perf` 需 `Perf.forcedPerf=true` 且只能给内存），所以"三材质的真实 GPU 成本"仍是**未验证项**，必须留给 B6 的 9 组矩阵。

### 残留
1. **只验了深色**。浅色下 `UIBlurEffect(.regular)` 会不会显得发灰（深色下它已经很暗，浅色下可能偏灰且与 Material 更像）**未验**——run 配额已用尽。
2. `UIBlurEffect` 的半径不可调（无公开 API），实测也确认不了"模糊强度"，只能确认观感档位。

---

## 4. B0-D · 可选记录 → **未做（明确公告）**

| 原因 | 说明 |
|---|---|
| run 配额 | 本请求 5 次 `run` 已全部用于 A/B/C，无剩余 |
| perf 开关 | `Perf.forcedPerf` 是 `static let = nil`（`Perf.swift:23`），开 `-perf` 必须改源码；且 `run` 不能传启动参数 |
| 因此未测 | `PageBandBackground`（`Theme.swift:206/211`，4 处调用含 `ReadingViews.swift:1026/1038` 双层）的**实际内存量级**；`FestivalThemeStore` 的 `reconcile/refreshAuto/syncAccent` 方法体细节 |

**V4、V5 在本轮仍为未验证。** 我只补到了它们的**结构性事实**（调用点行号、`PageHeader.band` 默认 `.wallpaper` 这一点在 B0 里也没跑），量级一律没有。

---

## 5. 编译与运行

| 构建 | 结果 | 用途 |
|---|---|---|
| B-1（第一次挂探针） | **失败 2 错**：`Perf.footprintBytes` / `Perf.mb` 不在 `Perf` 上（它们在 `PerfRecorder` 上）→ 已改为 `PerfRecorder.footprintBytes()` | — |
| B-2 及之后 | 全部 **Build succeeded** | A(dark) / B / A(light) / A(nil) / C |
| 清理后 build | **Build succeeded**（证明无悬挂引用） | 正式态 |

运行：5 次 `run` 全部 `outcome: running`，**无崩溃、无 launch_failed**。

---

## 6. 关键实验代码（已随文件删除，此处为存档）

```swift
// B0 挂点（App.swift，两处，均已还原）
B0.prepare()                       // init 里：Perf.forcedLightScheme = schemeFlag + 打环境
B0Root { LaunchGate() }            // body 里：包一层根级 preferredColorScheme

// 根级接线（B3 将来要写的就是这一行）
.preferredColorScheme(B0.rootScheme)   // nil → 完全跟随系统
static var rootScheme: ColorScheme? { schemeFlag.map { $0 ? .light : .dark } }

// 动态色探针（判定 B0-A 的核心）
let resolved = Paper.backgroundUIColor.resolvedColor(with: traitCollection)   // 真实解析值
let refLight = Paper.backgroundUIColor.resolvedColor(with: .init(userInterfaceStyle: .light))
let refDark  = Paper.backgroundUIColor.resolvedColor(with: .init(userInterfaceStyle: .dark))
print("[B0][TRAIT] trait=\(style) current=\(UITraitCollection.current.userInterfaceStyle) Paper.bg=#\(hex)")

// B0-C 高斯板（B2 的候选实现，此处仅样张）
struct B0BlurPlate: UIViewRepresentable {
    let style: UIBlurEffect.Style
    func makeUIView(context: Context) -> UIVisualEffectView {
        let v = UIVisualEffectView(effect: UIBlurEffect(style: style))
        v.isUserInteractionEnabled = false      // 不吞手势
        v.backgroundColor = .clear              // 不叠不透明底
        return v
    }
}
```

---

## 7. 最终回答：能否进入 B1？

**技术条件满足（三项均 PASS），但有两处必须先挂账，且这不构成 B1 授权。**

| 闸门 | 结论 | 依据强度 |
|---|---|---|
| B0-A 动态色 | **PASS** | 强制 dark 时 `Paper.bg=#061A13`（系统为 light），三处 trait 同步；nil 完全复原。**反向未验**；冷启动首帧顺序待 B3 复核 |
| B0-B 试铺优先级 | **PASS** | 局部覆盖赢、壁纸跟着编辑目标、切回复原；**生产路径差一层，B3 再复核** |
| B0-C 高斯独立档 | **PASS** | 三者肉眼可分且为机制差异；内存差 ≤0.21MB；**浅色档与 GPU 成本未验** |

**给 B1 的三条硬约束（来自本轮实测，不要当成建议）**
1. `AppearanceBridge.swift` **不要提前做**——B0-A 证明根级 `preferredColorScheme` 已经能驱动动态 `UIColor`；只有反向验证失败才需要。
2. 冷启动首帧必须单独验收：日志已证明"先有一帧按系统外观求值"，B3 要用录屏确认这个 App 会不会闪。
3. 主题中心的预览**只能做卡级样张**：壁纸页实测 peak +207MB，把壁纸网格搬进主题中心等于把最贵的屏搬进设置。

---

```
改动文件：无（B0 探针 B0Probe.swift 已删除；App.swift 已逐字还原；Perf.swift 未编辑，:73 仍为 nil；清理后 build 通过）
B0-A：PASS —— 系统 light 下强制 dark，env/trait/current 全 dark，Paper.bg=#061A13（参照 light=#F7F7F1 逐位吻合）；nil 完全复原
B0-A 残留：反向（系统 dark→强制 light）未验；首帧先按系统外观求值一次，是否上屏闪一下交 B3 录屏
B0-B：PASS —— fullScreenCover 内 Wallpaper.swift:85 局部覆盖赢过根级 dark，切浅色整页变浅、切深色完全复原
B0-C：PASS —— UIBlurEffect(.regular) 暗/平/无提亮，.ultraThinMaterial 亮/有 sheen，现状液态玻璃有棱，三者肉眼可分
B0-C 内存：18.60 / 18.52 / 18.44 / 18.39MB（三档 / 仅两模糊板 / 仅液态 / 复原）→ 差 ≤0.21MB＝噪声
B0-C 残留：只验深色（run 配额用尽）；GPU 与离屏次数无仪器可测，留 B6 九组矩阵
B0-D：未做 —— 5 次 run 用尽 + forcedPerf 是 static let 需改源码；V4/V5 仍为未验证
副产品：打开壁纸页 peak +207MB（16 张 tile 各渲染整张壁纸）⇒ 主题中心预览只能卡级样张
环境：iPhone / iOS 27.0 / 375×812@3x / 系统外观 = 浅色
结论：B0 三项闸门通过，具备进入 B1 的技术条件；但 B1 授权未获得，不自动开工
```