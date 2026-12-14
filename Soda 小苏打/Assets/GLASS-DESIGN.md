# GLASS-DESIGN.md
## Soda 小苏打 · Theme Center 全局 Atmospheric Glass 主题设计规范

| 项 | 值 |
|---|---|
| 文档版本 | **v1.1.1（最终冻结版）** |
| 上一版 | v1.1（设计冻结稿，2026-12-14）；更早 v1.0（设计稿） |
| 日期 | 2026-12-14 |
| 本轮性质 | **纯文档补充修订**：只补记录、冻结表、验收展开、审计事项；**不改任何设计参数** |
| Swift 源码改动 | **无（0 文件）**，未创建 Swift 文件，未改数据结构 |
| B1 状态 | **未启动（仍未授权）** |
| 授权状态 | **仍未授权实施**（本文档不构成开发授权） |
| Git 提交 | **不可提供 commit SHA**（环境无 Git 工具，详见 §19.4） |

> **冻结声明**：本轮只冻结设计规范。文档通过 ≠ 批准进入开发。任何一批实施（B1–B6）都需要单独的、书面的实施授权。**B1 至今未获授权，本稿未启动 B1。**
>
> **v1.1.1 修订边界**：只新增/展开文档内容（修改记录、决策冻结表、V/F/P 验收展开、切换与持久化口径、B6 前置审计事项），**§3–§5 的全部设计参数、§8 的全部性能口径、§9–§11 的全部边界结论逐字保留**（核对表见 §17.2）。

---

## 0. 阅读须知

### 0.1 项目名称
任务书中称「小账房」。当前源码中**不存在**「小账房」字符串；App 显示名唯一来源是 `Soda.swift`，主屏名「Soda 小苏打」，`@main` 结构体为 `ShopkeeperApp`。
**决策 8（正式）：保持「Soda 小苏打」，不进行改名。** 本文档正文以「Soda」指代本项目。

### 0.2 「现有全局 Theme Center」并不存在
现状是三套**彼此独立**的机制，没有统一主题中心：

| 机制 | 职责 | 持久化键 | 位置 |
|---|---|---|---|
| `WallpaperStore` | 按浅/深两槽各存一张壁纸（11 种 `WallpaperKind`） | `wallpaper.kind.light`、`wallpaper.kind.dark`、`wallpaper.paletteVersion`(=7) | `WallpaperStore.swift:17–20` |
| `FestivalTheme` | 节日壁纸 + 节日语气色，含「自动跟节日」 | `accent.festivalTheme`、`accent.version`、`festival.follow` | `FestivalTheme.swift:143,144,230` |
| `VisualQuality` | 视觉档位 full / lite / economy | `visualQuality` | `VisualFX.swift:13–45` |

B0 阶段记录明确：**B1（正式 Theme Center）未获授权、未开始**。
→ 本任务的准确表述是：**从零建立 Theme Center，并为它增加第一个预设 Atmospheric Glass**。

### 0.3 设计参考的来源可信度（不得含糊）
`https://github.com/google-labs-code/design.md/.../atmospheric-glass/DESIGN.md` 在本环境**无法读取**：`github.com` 与 `raw.githubusercontent.com` 均被判定为私有/本地地址。
→ **我没有读过 Google 原文。**本文档的规范部分只对齐任务书列出的 6 条核心（氛围背景融合 / 半透明与背景模糊 / 多级玻璃层次 / 边缘高光 / 柔和阴影纵深 / 可读性与克制）。**任何超出这 6 条的原文要求本稿未覆盖**，属已知缺口，不得对外声称"符合 Google Atmospheric Glass 规范"。

### 0.4 与 2026-12「材质方向决定」的关系（v1.1 已定案）
既有决定：不做高斯模糊材质、不新增 `UIBlurEffect`、只用原生 Material + 实色。
任务要求：四级各自独立"模糊强度与饱和度"。
冲突实质：**原生 Material 的模糊半径与饱和度不可参数化**（只有若干系统离散点）。
**决策 1（正式，已冻结）：采用系统离散 Material 阶梯，不新增自建高斯模糊。**「模糊强度」降解为 3 个离散点（无 / `.ultraThinMaterial` / `.regularMaterial` / `.thinMaterial` 深色侧），四级层级差异主要由 **fill、边缘高光、内暗边、外阴影、圆角、内容内边距** 表达（详见 §3）。

---

## 1. 现有架构审查

### 1.1 现状地图（全部经 grep / 源码核对）

| 层 | 现有实现 | 位置 | 评价 |
|---|---|---|---|
| 背景渲染 | `WallpaperBackground` + `WallpaperSurface`（MeshGradient / halo / sheen / photo / 绿光抬升 / 条件 `compositingGroup`） | `WallpaperBackground.swift` | **已有氛围背景能力**，方案可复用的最大资产 |
| 背景存储 | `WallpaperStore`：`kind(for:)` / `photo(for:)` / `setKind` / `setPhoto` / `photoVeil` / `reset` / `resetAll` | `WallpaperStore.swift:130–200` | 持久化就绪，**键不得改** |
| 背景预设 | `WallpaperKind`：`dawn, moss, navy, aurora, sage, black, photo` + `glowInk, glowDeep, glowTeal, glowAmber`（11 种） | `WallpaperPalette.swift:13,20` | 已是一套底色主题，但**只换背景不换材质** |
| 节日主题 | `FestivalTheme`（圣诞/春节/端午/中秋）+ 语气色 + 自动跟节日 | `FestivalTheme.swift` | 与玻璃主题存在语义交叉（见 §10） |
| 玻璃材质 | `GlassBackdrop<S>`：`.glassEffect(glass, in: shape)` + 顶部 specular 渐变 + 三段 `strokeBorder` + 内暗边 + `solid` 降级 | `Glass.swift:18–115` | 骨架已接近 Atmospheric Glass，**缺分级** |
| 材质强度 | `enum GlassStrength { strong, light }` | `Glass.swift:8–10` | **仅 2 级** |
| 卡片 API | `glassCard(_:radius:)`、`GlassCard`、`solidPanel(radius:elevated:)` | `Glass.swift:132–200` | 契约稳定，扩展而非重写 |
| 列表行 | `CardRowModifier`（`listRowBackground` 铺 `GlassBackdrop`，四角按 top/bottom）+ `cardRow(top:bottom:strong:)` | `Theme.swift:564–612` | **全 App 列表行统一入口** |
| 分组标题 | `pinnedHeader()` | `Theme.swift:157` | 契约，签名不变 |
| 按钮 | `SolidCapsule` / `OutlineCapsule` / `GlassCapsule` 三个 ButtonStyle + `.solidCapsule` / `.outlineCapsule` / `.glassCapsule(tint:)` | `Glass.swift:204–305` | 已有三级，可直接挂 Tier |
| 控件底 | `GlassControlBackground` / `glassControl(_:tint:interactive:)` / `GlassCapsuleLabel` | `Glass.swift:310–390` | 输入框/分段/筛选器统一入口 |
| 页面底 | `.paperBackground()`（`scrollContentBackground(.hidden)` + 铺 `WallpaperBackground`） | `Theme.swift:127–133`，**25 个 Swift 文件引用** | 覆盖率最高的统一入口 |
| 色板 | `Paper`：动态 `backgroundUIColor`（`#F7F7F1` / `#061A13`）、`card`、`hairline`、`pageWarmBottom`、`pageGradient`、`band(_:)` | `Theme.swift:54–130` | Token 已存在，玻璃主题在其上叠加 |
| 圆角 | `Radius.base 12 / card 24 / sheet 32` | `Theme.swift:292–297` | 沿用，不新增体系 |
| 档位 | `VisualQuality`：`usesGlass != economy`、`usesTilt == full`、`animates != economy` | `VisualFX.swift:40–44` | 天然的系统级降级开关 |
| 无障碍 | `accessibilityReduceMotion` 已贯穿 20+ 文件；`reduceTransparency` 参与 `solid` 判定 | `Glass.swift:33` 等 | 降级钩子已就绪 |
| 现有 Modal 背景 | 全工程仅 **1 处** `presentationBackground`：`ContentView.swift:690: .presentationBackground(.clear)` | — | B5 的起点非常干净 |
| Sheet 数量 | `sheet(` / `fullScreenCover(` 命中 **≥40 处**（本次 grep 上限 40 已截断，实际更多） | 多文件 | **逐项接入的必要性依据** |
| 性能探针 | `Perf.swift`：`-perf`、phys_footprint、`[perf][CTX]`、`noteWallpaperSize` | `Perf.swift` | 可直接用于量化验证 |

### 1.2 能力缺口

| 任务要求 | 现状 | 缺口 |
|---|---|---|
| 玻璃作为**可切换全局主题预设** | 无主题预设概念 | 缺 ThemeCenter + `glassTheme` 键 |
| 4 级材质 | 2 级（`strong`/`light`） | 缺 2 级 + 缺参数化 |
| 层级独立参数 | 部分硬编码在 `GlassBackdrop` 内 | 需抽取为 Token |
| 组件按层级取材质 | 入口已统一，但无 Tier 绑定 | 需 Resolver |
| 弹层独立材质 | `solidPanel` 统一实色 + `Radius.sheet` | 缺 Modal Tier |
| Tab / 侧栏材质 | TabView 系统默认；侧栏自绘 | **高风险层**（见 §11.1） |
| 浅/深双表 | `Paper` 已双套，玻璃靠 `colorScheme` 分支 | 需正式双表 + 背景兼容矩阵 |
| 主题切换全局同步 | 壁纸切换已同步 | 新主题须走同一观察链，**禁止页面缓存材质** |

### 1.3 必须保护的契约（签名不改、语义不改）
- `cardRow(top:bottom:strong:)` / `cardRow(strong:)`
- `pinnedHeader()`
- `InkSolidButtonStyle`（35+ 处）
- `glassCard(_:radius:)`、`solidPanel(radius:elevated:)`、`glassControl(_:tint:interactive:)`、`.glassCapsule(tint:fullWidth:)`
- `WallpaperStore` 全部存储键、`WallpaperKind.rawValue`、`LightKindKey`/`darkKindKey`/`versionKey` 与迁移逻辑
- `VisualQuality.key = "visualQuality"` 与三档语义
- `Paper.*` 动态色语义（`#F7F7F1` / `#061A13` 不动）

---

## 2. Atmospheric Glass 适配分析

### 2.1 六条核心 → 落法映射

| 规范要点 | 落法 | 复用 | 新增 |
|---|---|---|---|
| 氛围背景与玻璃融合 | 背景层唯一 `WallpaperBackground`；玻璃 fill 取"同族低饱和色"，绝不用纯白 | 整个 `WallpaperBackground` | 背景兼容矩阵（§5） |
| 半透明表面 + 背景模糊 | 表面半透明（已可）；背景模糊**只在 T3/T4** 用系统 Material | `GlassBackdrop` fill 路径 | Material 开关位 |
| 多级玻璃层次 | 2 级 → 4 级 | `GlassStrength` 兼容映射 | `GlassTier` + 参数表 |
| 细腻边缘高光 | 顶部 specular + 三段描边按 Tier 调淡；**禁止加粗白描边** | 现有 specular/edge 代码 | 按 Tier 参数化 |
| 柔和阴影与纵深 | 每 Tier 一套 `(color, y, blur)`；同屏 ≤3 处带阴影面 | `SolidPanelModifier` shadow 结构 | Token 化 |
| 可读性与克制 | 正文 ≥4.5:1、金额 ≥7:1；必要时**抬底色优先于降透明度** | `photoVeil` 的对比度思路 | `veilFloor` 参数 |

### 2.2 三条「绝不做」
1. **不做大面积纯白半透明层**：浅色 fill 用暖白 `#F8FBF6` 系、alpha ≤ 0.72，禁用 `white`。
2. **不做粗白描边 / 强发光**：描边恒 0.5–0.75pt、白 alpha ≤ 0.50；禁止 `shadow(color: .white)`。
3. **不做多层叠加阴影**：每面最多 1 条 outer shadow（另可加 0.5pt 内暗线，不算投影）。

### 2.3 复用既有实测结论（避免重犯）
B0 / 3D 系列实测：
- 1 层整屏 RGBA8 = **10.45MB**（375×812pt @3x）；
- 深色 halo 路径下整屏 `group` **不花钱**（Δ −0.15MB，噪声级）；
- **浅色 dawn（blend）路径峰值 +42MB ≈ 3.94 层整屏**，深色同段仅 +1.00MB。

→ 硬约束：**"氛围感"必须来自 1 个背景层 + 0 个逐卡实时模糊**。"每张卡各自 backdrop blur"在数据上已排除。这是本方案与"给卡片贴 `.ultraThinMaterial`"的根本分界。

---

## 3. 四级玻璃的视觉定义（v1.1 核心修订 1）

### 3.0 关键原则
**四级是视觉层级，不是透明度阶梯。**即使全部关闭实时 Material（`VisualQuality = .lite/.economy`、Reduce Transparency 开启），四级仍必须能被一眼区分。
因此每级在以下**六个维度**同时定义，任一维度的差异都必须是可感知的：

| 维度 | 说明 | 是否受 Material 关闭影响 |
|---|---|---|
| D1 fill 色与 alpha | 底色与不透明度 | 否（始终生效） |
| D2 边缘（描边宽度 + 白 alpha 三段渐变） | "玻璃有厚度"的主要来源 | 否 |
| D3 顶部/左侧高光带（specular 高度 + alpha） | 光源方向一致性 | 否 |
| D4 内暗边（内侧 0.5pt 暗线 alpha） | 面的"凹槽感" | 否 |
| D5 外阴影（color / y / blur） | 与背景的空间距离 | 否 |
| D6 内容内边距 + 圆角 | 层级越高、留白越大、圆角越大 | 否 |

### 3.1 四级视觉语义（正式定义）

**T1 · Subtle（轻薄、弱边缘、融入背景）**
- 语义：几乎不"承载"，只勾出区域边界。看着像背景上轻轻压了一层薄雾。
- 可感知特征：**近乎无阴影**、描边 0.5pt 且很淡、高光带极窄（约 6pt）、圆角 12、内边距紧凑。
- 典型用途：次要容器、行内小块、标签、空状态底、分段控件底。
- 关闭 Material 后：仍是"薄雾 + 一条细淡边"，**不得**退化成实色块。

**T2 · Standard（标准磨砂、主要内容承载面）**
- 语义：App 的"纸张"。信息都落在这一级。
- 可感知特征：中等 fill alpha、0.75pt 描边、高光带 10pt、**一层极浅外阴影**（y 2 / b12）、圆角 24。
- 典型用途：`cardRow` 列表分组、`glassCard` 主卡片、卡片内的分割容器。
- 关闭 Material 后：仍是"一张有厚度的纸"，与 T1 的差别来自阴影与描边。

**T3 · Elevated（明显悬浮、高于普通内容层）**
- 语义：浮在内容之上，用户可以感知"它离我更近"。
- 可感知特征：fill alpha 更高、**明显外阴影**（y 6 / b22）、高光带 12pt 且更亮、描边更清晰、圆角 24（与 T2 同圆角，靠阴影区分）。
- 典型用途：菜单/Popover、悬浮工具条、页眉带、Toast、侧栏面板。
- 关闭 Material 后：仍是"明显浮起"，靠阴影 + 更亮高光；**不得**与 T2 混淆。

**T4 · Modal（独立弹层、足够遮罩与纵深）**
- 语义：一个独立空间，不是"浮起的卡片"，而是"换了一层"。
- 可感知特征：**自带遮罩**（浅色 `black 0.18` / 深色 `black 0.42`）+ 最大 fill alpha + 最深外阴影（y10 / b30）+ 圆角 32 + 最大内边距 + 顶部高光带 14pt。
- 典型用途：Sheet、全屏弹层、确认卡、金额键盘。
- 关闭 Material 后：**遮罩仍然存在**（遮罩不是 Material），因此层级感保留。

### 3.2 四级 × 六维度的差异化强度（示意刻度，非最终数值）
| 维度 | T1 | T2 | T3 | T4 |
|---|---|---|---|---|
| D1 fill alpha（浅/深） | 0.30 / 0.26 | 0.42 / 0.38 | 0.55 / 0.52 | 0.72 / 0.70 |
| D2 描边宽（白 alpha） | 0.5pt (0.30/0.38) | 0.75pt (0.38/0.45) | 0.75pt (0.45/0.50) | 0.75pt (0.50/0.55) |
| D3 高光带高度 | 6pt | 10pt | 12pt | 14pt |
| D4 内暗边 alpha | 0.02 / 0.10 | 0.035 / 0.14 | 0.045 / 0.16 | 0.055 / 0.18 |
| D5 外阴影 | 无 | 0.05/y2/b12 | 0.09/y6/b22 | 0.16/y10/b30 |
| D6 圆角 / 内边距 | 12 / 12pt | 24 / 16pt | 24 / 18pt | 32 / 20pt |

> ⚠️ **上述数值为 v1.0 继承的初始设计值，未经实测校准。**必须走 §5 的五背景矩阵实测后才可冻结为正式参数（`NOT RUN`）。

### 3.3 「关闭 Material 后仍可区分」的量化验收
在 `VisualQuality = .economy`（全部实色降级）下，取四级样本做**并排截图对比**，要求：
- 任意两级在同一张图内的**边界可见性**明显不同（人工判定 + 灰度化后仍可辨）；
- 任意两级的外阴影**存在/不存在**与强度顺序必须单调（T1 无 < T2 < T3 < T4）；
- 若无法区分 → **该级定义失败**，需调整 D4/D5 而非提高 fill alpha（避免走向"越透明越高级"的错误）。
- 状态：`NOT RUN`（需 B1→B2 接线后实测）。

---

## 4. Token 体系

### 4.1 分层职责（复用优先，仅新增 1 个文件）
| 层 | 载体 | 说明 |
|---|---|---|
| ThemeTokens | `Theme.swift` 的 `Paper` / `Radius`（**沿用**） | 不新建，只补少量静态值 |
| MaterialTokens | **新增** `GlassTokens.swift`：`GlassTier`、`GlassSpec`、浅/深两张表 | 唯一新增文件（B1） |
| ComponentStyles | 现有 `cardRow` / `glassCard` / `glassControl` / 胶囊按钮 / `pinnedHeader`（**签名不变**） | 内部改读 Resolver |
| ThemeResolver | `GlassResolver`（同文件）：`tier(for: ComponentRole)` + `spec(tier, scheme)` | 纯函数、无状态、可测 |
| ThemeCenter | 扩展既有 `@Observable` 偏好载体，新增 `glassTheme` 键 | 默认 `off` = 今天的表现 |

### 4.2 Tier 枚举与兼容映射（决策 4）
```swift
enum GlassTier { case subtle, standard, elevated, modal }

// 兼容映射（绝不改 GlassStrength 的既有语义）
extension GlassStrength {
    var tier: GlassTier { self == .strong ? .elevated : .standard }
}
```
- `strong == true` → `.elevated`（原语义：更"重"的玻璃）
- `strong == false` → `.standard`
- `glassTheme == .off` → **继续走今天的 `GlassBackdrop(strength:)` 分支，逐像素等价**。

### 4.3 浅色参数表（scheme == .light）— 初始设计值，未实测
| 参数 | T1 Subtle | T2 Standard | T3 Elevated | T4 Modal |
|---|---|---|---|---|
| fill 色 | `#F8FBF6` | `#F7FAF4` | `#F6F9F3` | `#F5F8F2` |
| fill alpha | 0.30 | 0.42 | 0.55 | 0.72 |
| 材质 | 无 | 无 | `.ultraThinMaterial` | `.regularMaterial` |
| 顶高光 alpha | 0.10 | 0.14 | 0.18 | 0.20 |
| 描边（白 / 宽） | 0.30 / 0.5pt | 0.38 / 0.75pt | 0.45 / 0.75pt | 0.50 / 0.75pt |
| 内暗边（黑） | 0.02 | 0.035 | 0.045 | 0.055 |
| 外阴影 | 无 | `0.05, y2, b12` | `0.09, y6, b22` | `0.16, y10, b30` |
| 遮罩 | 无 | 无 | 无 | `black 0.18` |
| 圆角 | 12 | 24 | 24 | 32 |
| 文字策略 | `Paper` 主墨（禁改字色，只抬底色） | 同 | 同 | 同 |

### 4.4 深色参数表（scheme == .dark）— 初始设计值，未实测
| 参数 | T1 Subtle | T2 Standard | T3 Elevated | T4 Modal |
|---|---|---|---|---|
| fill 色 | `#041A12` | `#061A13` | `#04150F` | `#061A13` |
| fill alpha | 0.26 | 0.38 | 0.52 | 0.70 |
| 材质 | 无 | 无 | `.thinMaterial` | `.regularMaterial` |
| 顶高光 alpha | 0.06 | 0.10 | 0.12 | 0.14 |
| 描边（白 / 宽） | 0.14 / 0.5pt | 0.18 / 0.75pt | 0.22 / 0.75pt | 0.26 / 0.75pt |
| 内暗边（黑） | 0.10 | 0.14 | 0.16 | 0.18 |
| 外阴影 | 无 | `0.18, y2, b10` | `0.22, y6, b20` | `0.28, y10, b28` |
| 遮罩 | 无 | 无 | 无 | `black 0.42` |
| 圆角 | 12 | 24 | 24 | 32 |
| 关键约束 | **深色 alpha 不得 > 0.72**，否则玻璃退化为灰黑实心块 | — | — | — |

> 两表刻意使用不同曲线：浅色靠 **fill 抬亮 + 顶高光**（避免泛白过曝）；深色靠 **低 alpha + 顶高光 + 描边**（避免变实心）。不是同一套数值换色。

### 4.5 氛围背景 Token
| Token | 值 | 说明 |
|---|---|---|
| `atmos.background.wallpaper` | 复用 `WallpaperStore` 当前槽 | **不覆盖**用户壁纸（决策 2） |
| `atmos.background.fallbackLight` | `Paper.pageGradient`（`#F7F7F1 → #EFF2E9`） | 首次开启且用户未设壁纸时 |
| `atmos.background.fallbackDark` | `#061A13 → #0A231A` | 同上 |
| `atmos.saturationCap` | 浅 0.55 / 深 0.70 | 仅作用于**新 atmos 背景**，不动用户壁纸 |
| `atmos.blendBudget` | 1 层 | 硬上限（§8） |

---

## 5. 浅色玻璃过曝风险与背景兼容性验证（v1.1 核心修订 2）

### 5.1 风险陈述
浅色玻璃最典型的失败是**泛白过曝**：玻璃 fill + 顶高光叠加在**本身偏亮的背景**上，导致表面接近纯白，边缘消失、文字变糊、金额对比度崩塌。
**浅色参数（§4.3）是 v1.0 继承的初始设计值，本轮不因"看起来可能过曝"而擅自改写**——必须先用下面的矩阵实测取证，再据证据调整。

### 5.2 强制背景矩阵（必须五背景 × 双模式全测）

| # | 背景 | 为何必须测 | 重点风险 |
|---|---|---|---|
| 1 | **Dawn（晨光网格）** | 浅色默认槽（`fallback: .dawn`），且是 3D-2 记录中 **+42MB** 的高开销路径 | **最高优先级**：既测过曝，也测内存 |
| 2 | **Moss（墨绿光晕）** | 曾作为浅色槽默认值，中低饱和 | 玻璃边缘在绿色上是否发灰 |
| 3 | **Navy（深海蓝）** | 冷色深底，浅色玻璃对比反差最大 | 是否出现"白块"、文字泛灰 |
| 4 | **Aurora（深海极光）** | 多色混合，局部高亮区 | 玻璃跨明暗分界时的一致性 |
| 5 | **Photo（照片壁纸）** | 内容不可控，且已有 `photoVeil` 压暗/提亮机制 | **最高优先级**：复杂背景下的金额可读性与边缘表现 |

### 5.3 每背景 × 每模式必须记录的 5 项指标
| 指标 | 采集方式 | 门槛 |
|---|---|---|
| 泛白程度 | 四级样本表面中心区域平均亮度 | 浅色下不得 > 0.90（归一化）；不得与纯白难以区分 |
| 正文对比度 | 取样文字与其下方玻璃 fill 的 WCAG 对比度 | **≥ 4.5:1** |
| 金额对比度 | 同上，取 `Privacy.money` 输出的大数字 | **≥ 7:1** |
| 边缘表现 | 目视：描边是否可见、是否被背景同类色吞掉 | 必须可辨 |
| 内存增量 | `Perf` 探针 `[perf][CTX]` + 12s 稳态 | 见 §8 设计目标 |

### 5.4 判定规则
- **不得凭单一背景的截图判定方案通过**。五背景中任一未达门槛 → 该级参数需调整，方案整体不得判 PASS。
- 浅色 **Dawn** 与 **Photo** 为"一票否决"项：两者未通过，浅色方案不得冻结。
- 状态：**全部 `NOT RUN`**（设计阶段，未实现，无法采集）。

---

## 6. 全局组件覆盖清单

| # | 组件面 | 现有入口 | 目标 Tier | 批次 |
|---|---|---|---|---|
| 1 | 首页 / 经营页卡片 | `glassCard(_:radius:)`、Bento 系 | T2 | B2 |
| 2 | 列表分组行 | `cardRow(top:bottom:strong:)` | T2（`strong`→T3） | B2 |
| 3 | 分组标题 | `pinnedHeader()` | 无面（仅字色） | — |
| 4 | 待办 / 日历 / 备忘 | `.paperBackground()` + `cardRow` | 背景 1 层 + 行 T2 | B2 |
| 5 | 客户 / 配送 / 侧栏页 | 同上 | 同上 | B2 |
| 6 | 顶部导航（页眉带） | `PageHeader` / `PageBandBackground` | T3 | B4 |
| 7 | 底部 Tab | 系统 TabView | **保持原生**（决策 5） | B4（仅评估） |
| 8 | 侧边栏 | `Sidebar.swift` 平铺面板 | T3（**独立评估**） | B4 |
| 9 | 按钮（主/次/玻璃） | `.solidCapsule` / `.outlineCapsule` / `.glassCapsule` | T1（次）/ T2（玻璃） | B3 |
| 10 | 输入框 / 搜索框 | `glassControl(_:tint:)` | T1 | B3 |
| 11 | 分段 / 筛选器 / 标签 | `GlassCapsuleLabel` + 胶囊 | T1 | B3 |
| 12 | Sheet / 弹窗 / 菜单 | `solidPanel(radius:elevated:)` | T4（**逐个接入**） | B5 |
| 13 | Toast | `IslandToast` | T3 | B4 |
| 14 | 空状态 / 加载态 | `ContentUnavailableView` 包装 | T1 底 | B3 |
| 15 | 选中态 | `Brand.color` tint（现有） | 不变，仅确保玻璃上达标 | B3 |
| 16 | 金额 / 数字 | `Privacy.money` + 等宽数字 | **不玻璃化**，强制 `veilFloor` | B2 |

> 覆盖口径：`.paperBackground()` 出现在 **25 个 Swift 文件**，`cardRow` 覆盖 **150+ 调用点**。改 2 个 Modifier + 1 个 Resolver 即可覆盖大部分面——这是"最小侵入"的依据。

---

## 7. Appwright Guest + SwiftUI 实现策略

### 7.1 注入链（与现有 `visualQuality` 同构）
```
App.swift   .environment(\.glassTheme, store.glassTheme)      // 与 .environment(\.visualQuality,…) 并列
            .environment(\.glassSpec, resolver.spec(scheme, tier))  // 单值下传，页面零缓存
```
- `@Observable` + `@AppStorage("glassTheme")` 双写：读走 Environment，写走 AppStorage。
- **`scheme` 变化必须重新解析**：Resolver 是 `func(scheme, tier) -> GlassSpec`，非存储值，切浅/深自动重算，**不存在旧材质残留**（满足"主题切换后无需重新进入页面"）。

### 7.2 与现有 API 的映射（契约不变）
```swift
func cardRow(top: Bool = false, bottom: Bool = false, strong: Bool = false) -> some View  // 签名不变
// 内部：CardRowModifier 的 strength → tier
// glassTheme == .off → 走今天的 GlassBackdrop(strength:) 分支（逐像素等价）
```

### 7.3 明确不做的三件事
1. 不新增 `UIBlurEffect` / 不自建 backdrop blur / 不用 CIFilter 实时模糊。
2. 不建第二套背景渲染器（氛围背景只有 `WallpaperBackground` 一个来源）。
3. 不改页面布局、不改导航结构、不重命名现有组件。

### 7.4 平台限制下的应对
| 限制 | 应对 |
|---|---|
| 系统 TabView 外观不易逐像素控制 | 保持系统组件 + `tint`，只调 `.toolbarBackground`（决策 5） |
| Sheet 需 `presentationBackground` | T4 按 Sheet 逐个接入（决策 6） |
| 无独立 Info.plist / 工程配置 | 只引入纯 SwiftUI + 既有框架能力 |

### 7.5 「主题切换无需重新进入页面」的正式口径（v1.1.1 补充）
本条是**实现约束**，也是 F7 的判据来源。
1. **材质来源唯一**：任何视图的 fill / 描边 / 高光 / 阴影 / 圆角都必须来自「当前偏好 + 当前 `colorScheme`」的实时解析结果；**禁止** `@State` 缓存 `GlassSpec`、禁止在 `onAppear` 里一次性快照材质、禁止把 Tier 结果存进 View 的存储属性。
2. **切换不依赖页面生命周期**：`glassTheme` 改变（off ↔ atmos）、`colorScheme` 改变（浅 ↔ 深）、`visualQuality` 改变（full/lite/economy）、`reduceTransparency` 改变，都必须让**已经显示在屏幕上的页面**在当帧/下一帧重绘为新材料；不得要求用户 pop/push、切 Tab、`.id()` 重挂载或重启 App。
3. **不得出现混用态**：不允许同屏一半新材质一半旧材质，也不允许 off 与 atmos 的 Token 混用。
4. **跨 Tab / 跨 Sheet 一致**：Tab 切换回来后、Sheet 关闭后，材质必须与当前偏好一致，不依赖重新出现时重建。
5. **状态**：设计约束（§7.1 已规定 Environment 驱动 + 页面零缓存）；实测 `NOT RUN`（见 F7）。

### 7.6 持久化与冷启动口径（v1.1.1 补充）
1. **写入即持久**：`glassTheme`、`glassTheme.enabled`、`glassTheme.schemaVersion` 三键走 `@AppStorage`/UserDefaults，写入与 UI 变更同一次交互内完成，**不依赖** App 退到后台或退出。
2. **冷启动首帧即为目标状态**：冷启动读取顺序为「读取键 → 解析 Token → 首帧渲染」，中间不得先渲染 `off` 再切到 `atmos`（禁止可见闪变）。这与「杀进程重启后主题有效」是同一验收的两面（F8）。
3. **旧数据默认安全**：历史版本没有 `glassTheme` 键 → 读出默认 `off`；`schemaVersion` 缺失时按 1 处理，不做破坏性迁移。
4. **不改既有键**：`wallpaper.kind.light` / `wallpaper.kind.dark` / `wallpaper.paletteVersion` / `visualQuality` / `accent.festivalTheme` / `accent.version` / `festival.follow` 一律沿用（§9.4）。
5. **状态**：设计约束；键未建，实测 `NOT RUN`（见 F8）。

---

## 8. 性能与降级（v1.1 核心修订 3）

### 8.1 关键更正：Material 数量 ≠ 离屏合成次数
v1.0 使用"同屏实时材质 ≤2 处"作为预算，但**把 Material 的"处数"当成了性能等价物，这是不严谨的**。必须明确：
- 一个 `Material` 表面**可能**触发一次离屏 blur（取决于是否有可采样背景、是否被 `compositingGroup` 合并、系统是否复用缓存）；
- 多个相邻玻璃**可能**被合并成一次合成，也可能各算一次；
- 阴影、`strokeBorder`、specular 渐变各自都可能引入离屏 pass；
- 因此 **"≤2 处 Material"只是设计约束，不是"≤2 次离屏合成"的证明**。

### 8.2 设计目标（**全部为设计目标，NOT RUN，不是已验证事实**）

| 项 | 设计目标 | 状态 |
|---|---|---|
| 背景层数 | 1 | 设计目标（单层 10.45MB 为实测） |
| 同屏实时材质处数 | ≤ 2 | **设计目标，未验证** |
| 同屏离屏合成次数 | ≤ 3 | **设计目标，需 Instruments 实测** |
| 带 outer shadow 的表面 | ≤ 3 | 设计目标 |
| 稳态内存增量 | ≤ +12MB | **设计目标** |
| 切换主题瞬间峰值 | ≤ +20MB | **设计目标**（低于已知 dawn +42MB 异常路径） |
| 长列表滚动 | 无持续掉帧（主观 + 无 >100ms 长任务） | 设计目标 |

> **纪律**：在拿到 Instruments（Animation Hitches / GPU 采样）与 `Perf` 探针数据之前，**任何文档、汇报、提交信息都不得声称性能已通过**。

### 8.3 必测 6 场景（每个 × 浅色 / 深色）
| # | 场景 | 采集内容 |
|---|---|---|
| 1 | 首页稳态 | 12s `[perf][CTX]`、峰值/稳态 footprint |
| 2 | 侧栏展开 | 展开前后差值、侧栏面板是否引入额外离屏 pass |
| 3 | 长列表滚动 | Hitches 率、是否出现随滚动增长的内存 |
| 4 | Sheet 弹出 | T4 材质 + 遮罩的增量、关闭后是否回落 |
| 5 | 主题切换（off ↔ atmos） | 切换瞬间峰值、是否回落、是否有残留 |
| 6 | 浅色 ↔ 深色切换 | 双表重解析开销、有无错色帧 |

**浅色 Dawn 必须单独复测**（既有的 +42MB 路径），并记录是否与玻璃主题叠加后进一步抬升。

### 8.4 降级矩阵（优先级从高到低）
| 触发条件 | 降级动作 |
|---|---|
| `accessibilityReduceTransparency` | 全部 Tier → 实色 `Paper.card`（沿用现有 `solid` 逻辑） |
| `VisualQuality == .economy` | 全部 Tier → 实色（`usesGlass == false`） |
| `VisualQuality == .lite` | 关 T3/T4 的 Material，保留 fill + 描边 + 阴影；关倾斜高光 |
| `accessibilityReduceMotion` | 关主题切换过渡、关背景 sheen 位移（现有 `Motion.*(reduceMotion)` 链路） |
| 同屏材质 > 2 | T4 → T3 → T2 逐级降级（最近优先） |
| 低电量 | 仅手动 `economy` 档，不做自动开关 |

### 8.5 层预算的自我约束（写进代码注释）
`【B2 起生效】glassTheme != .off 时，本页最多 1 个背景层 + 2 个 Material 表面 + 3 个阴影面；超出视为设计违约，必须在评审中说明。`

---

## 9. Theme Center 预留扩展能力（v1.1 核心修订 4）

### 9.1 第一期范围（不扩大）
第一期**只有一个预设**：`atmos`（Atmospheric Glass）。不做多主题并列、不做主题包导入、不做插件系统、不做主题编辑器。

### 9.2 内部主题模型字段（预留，非本期功能）
```swift
struct GlassThemeRecord: Codable, Equatable {   // 内部模型，不暴露 UI
    var themeID: String          // "off" | "atmos"
    var schemaVersion: Int       // 迁移用，初始 1
    var enabled: Bool            // 与 themeID 解耦：可"保留选择但关闭"
    var appearancePolicy: GlassAppearancePolicy  // .followSystem / .preferLight / .preferDark
}
enum GlassAppearancePolicy: String, Codable { case followSystem, preferLight, preferDark }
```
| 字段 | 目的 | 本期是否使用 |
|---|---|---|
| `themeID` | 将来多预设的唯一标识 | 仅存 `off` / `atmos` |
| `schemaVersion` | 将来参数表变更时做迁移，避免旧值错读 | 存 1，仅写不读 |
| `enabled` | 支持"记住选过 atmos 但暂时关掉" | 参与 `off` 判定 |
| `appearancePolicy` | 将来若允许主题偏好浅/深，不必改存储结构 | **本期恒 `followSystem`** |

**明确不做**：不建 Registry、不建插件加载器、不建主题 DSL、不做网络主题。

### 9.3 默认值与等价性（硬要求）
- **默认 `glassTheme = off`**。
- `off` 时必须**逐像素等价于今天的表现**：走原 `GlassBackdrop(strength:)` 全路径，不套任何新 fill/阴影/描边。
- `appearancePolicy == .followSystem`（本期唯一取值）→ 完全沿用现有 `@Environment(\.colorScheme)`，**不引入任何根级 `preferredColorScheme`**（与 B0 结论一致：根级覆盖会污染全局，见 B0 报告）。

### 9.4 存储键（决策 3，待实施）
| 键 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `glassTheme` | String | `"off"` | 当前预设 ID |
| `glassTheme.schemaVersion` | Int | `1` | 迁移版本 |
| `glassTheme.enabled` | Bool | `false` | 与 ID 解耦的开关 |

**不改动**：`wallpaper.kind.light`、`wallpaper.kind.dark`、`wallpaper.paletteVersion`、`visualQuality`、`accent.festivalTheme`、`accent.version`、`festival.follow`。

---

## 10. 四系统职责与优先级（v1.1 核心修订 5）

### 10.1 职责边界（正式）
| 系统 | 唯一职责 | 不得越界 |
|---|---|---|
| `WallpaperStore` | 管理用户背景壁纸（浅/深两槽 + 照片） | 不管理材质、不管理语气色 |
| `FestivalTheme` | 管理节日壁纸与节日语气色 | **不得**擅自覆盖用户手动选择的玻璃材质 |
| `GlassTheme` | 管理玻璃材质与视觉层级（fill/描边/高光/阴影/圆角） | 不管理背景内容、不改背景色板 |
| `ColorScheme`（系统） | 决定浅色或深色参数表 | 不由主题强制改写（本期） |

### 10.2 推荐优先级（自上而下）
1. **用户主动设置的壁纸优先保留。**
2. `FestivalTheme` 负责节日背景与节日语气色，**不得擅自覆盖用户手动选择的玻璃材质**。
3. `GlassTheme` 决定表面材质。
4. `ColorScheme` 决定对应的浅色或深色 Token。

### 10.3 现状审计结论（**重要：当前源码不支持上述优先级 1–2**）

经源码核对，`FestivalTheme` 的应用路径**直接改写两个壁纸槽**：

```swift
// FestivalTheme.swift ≈260–268（应用节日）
let store = WallpaperStore.shared
store.setKind(theme.kind, for: .light)     // ← 覆盖浅色槽
store.setKind(theme.kind, for: .dark)      // ← 覆盖深色槽
ThemeAccent.shared.set(theme)

// FestivalTheme.swift ≈279–292（离开节日窗口/恢复）
store.setKind(.dawn, for: .light)          // ← 写回"默认值"
store.setKind(.glowInk, for: .dark)        // ← 而非"用户原来的选择"
```
`FestivalTheme.swift:252` 的自动跟随入口为 `guard follow else { return }`，一旦放行即走上面同一路径。

**结论（必须如实标注）：**
| 要求 | 现状 | 标记 |
|---|---|---|
| 节日结束/关闭后恢复用户原壁纸 | **未实现**：回退写的是 `.dawn` / `.glowInk` 默认值 | **待审计 / 未实现** |
| 节日应用不覆盖用户手动选择 | **未实现**：`setKind` 直接覆盖两槽 | **待审计 / 未实现** |
| 玻璃材质不被节日覆盖 | 当前不存在玻璃材质，**无冲突可言**；新增 `glassTheme` 后需**主动保证**节日路径不触碰它 | **设计约束，待实施验证** |

→ **在实施 B6 之前必须先做一次"节日 × 壁纸 × 玻璃"三方优先级审计**，否则 §10.2 只是纸面优先级。**不得假定已实现。**
→ v1.1.1 起，该审计已升级为 **B6 的正式前置闸门事项 A1**，见 §14.2。

### 10.4 与 B0 遗留异常的关联（假设，未验证）
B0 记录中「壁纸页浅色槽显示为**端午**，与更早的 `moss` 记录不符，且 `自动跟节日 = 0`」的异常，与上述代码行为**存在合理因果**：`dragonBoat`（端午）是 `WallpaperKind` 的一个合法值，节日应用会把它写进浅色槽；而回退路径受 `if ThemeAccent.shared.theme == nil` 等条件限制，可能未执行，导致槽位长期停留在节日色板。
**标记为待验证假设，不据此修改任何代码，也不据此关闭该遗留项。**（验证动作见 §14.2 A3）

### 10.5 自动跟随的硬约束（写进实施清单）
- 自动跟随**不得**在 `glassTheme != .off` 时静默改变材质层级；
- 自动跟随**不得**清除 `ThemeAccent` 之外的用户偏好；
- 任何"恢复默认"行为必须显式询问或至少可撤销（现有 `reset` 语义保持不动）。

---

## 11. B4 / B5 实施边界（v1.1 核心修订 6）

### 11.1 B4 · 导航 / 侧栏 / Tab / Toast
| 约束 | 内容 |
|---|---|
| 系统 TabView | **暂时保持原生**。不接管、不改结构、不自定义布局 |
| 浮动底栏 | **不创建**任何自定义浮动底栏（与现有 `safeAreaInset(.bottom,62)` + 系统 TabView 的结构冲突风险高） |
| 侧栏 | **单独评估**，不与 Tab 同批决策。评估产出：接 / 不接 / 部分接（仅面板底） |
| 系统导航行为 | 不因追求玻璃效果破坏：滑动返回、Tab 切换、`ToolbarItem` 布局、安全区、`TabBarHider` 行为 |
| **已知风险：淡青色污染** | `Sidebar.swift:145` 注释记录："不再用系统玻璃（`glassEffect` 取的是窗口外观，深色下会被洗成淡青）"。B4 **必须重点验证该问题是否复现**：深色下侧栏目视 + 采样，若再次泛青 → 侧栏判定"不接入"，保持自绘 |
| 验收 | 侧栏开合 × 浅/深 = 4 张截图 + 深色下色相采样；Tab 区域仅做"未改动"声明 |

### 11.2 B5 · Sheet / 弹窗 / 金额键盘
| 约束 | 内容 |
|---|---|
| `presentationBackground` | **不对所有 Sheet 强制统一**。按具体 Sheet **逐项接入** |
| 存量盘点 | 全工程 `sheet(` / `fullScreenCover(` **≥40 处**（grep 上限截断）；现有 `presentationBackground` 仅 1 处（`ContentView.swift:690: .clear`） |
| 每项必须独立验证 | ①文字/金额可读性（4.5:1 / 7:1）②遮罩是否足够 ③点击外部与关闭按钮的行为不变 ④滚动/键盘交互 ⑤内存增量 |
| 关闭行为 | **不得影响**原有 dismiss 手势、`onDismiss` 回调、`runPendingCreate` 之类串联逻辑 |
| 金额键盘 | `AmountPad` 单独验证数字可读性与按键命中区 |
| 禁止 | 一刀切的全局 modifier；未验证即批量接入 |

### 11.3 B4/B5 共同的失败预案
任一批若出现以下情况，**整批回滚**（不回滚其他批次）：
- 深色下出现淡青/灰白污染且无法通过参数修正；
- 关闭行为、Tab 切换、滑动返回出现异常；
- 任意 Sheet 出现文字或金额不可读。

---

## 12. 八项设计决策 · 正式冻结表（v1.1.1 定稿）

### 12.1 冻结表

| # | 决策项 | 冻结取值（正式） | 冻结状态 | 不可逾越的边界 | 关联验收 | 落地阶段 |
|---|---|---|---|---|---|---|
| **1** | 模糊方式 | **系统离散 Material**（无 / `.ultraThinMaterial` / `.thinMaterial` / `.regularMaterial`）；**不新增自建高斯模糊、不新增 `UIBlurEffect`、不用 CIFilter 实时模糊** | **已冻结** | Material 只出现在 **T3/T4**；浅色 T3 `.ultraThinMaterial`、T4 `.regularMaterial`；深色 T3 `.thinMaterial`、T4 `.regularMaterial`；T1/T2 无 Material | V3 / V7 / P4 | B1、B2 |
| **2** | 壁纸关系 | **优先保留用户当前壁纸**；玻璃主题**不改写** `WallpaperStore` | **已冻结** | `atmos.background.wallpaper` 只读；不调用 `setKind`/`setPhoto`；节日路径同样不得借玻璃主题之名改写壁纸（冲突见 §10.3 → 闸门 A1） | V1 / V10 / F3 | B2、B6 |
| **3** | 持久化 | **新增 `glassTheme`，默认 `off`**；`off` 逐像素等价于今天 | **已冻结（待实施）** | 新增仅 3 键（`glassTheme` / `glassTheme.schemaVersion` / `glassTheme.enabled`）；既有 7 键零改动；冷启动首帧即为目标状态 | F7 / F8 | B6（键）、B1（读取） |
| **4** | Tier 体系 | **新增 `GlassTier`（4 级）**，保留 `GlassStrength` 兼容映射（strong→elevated，light→standard） | **已冻结** | 不改 `GlassStrength` 语义与现有签名；四级六维度 D1–D6 同定义；关闭 Material 后仍须可辨 | V3 | B1、B2 |
| **5** | 导航 | **TabView 保持系统原生**；**侧栏独立评估**；**不建浮动底栏** | **已冻结** | 不动 `safeAreaInset(.bottom,62)`、不改 Tab 结构、不动 `TabBarHider`；侧栏深色淡青污染复现即判"不接入" | §11.1 侧栏 4 图 | B4 |
| **6** | Modal | **逐个 Sheet 接入**，不全局强制 `presentationBackground` | **已冻结** | 存量 ≥40 处逐项验证；现有唯一 1 处（`ContentView.swift:690`）保持；不得影响 dismiss/`onDismiss` 串联逻辑 | V4 / V5 / §11.2 | B5 |
| **7** | 性能门槛 | 数值为**暂定设计目标**：≤2 处实时材质 / ≤3 离屏合成 / ≤3 阴影面 / 稳态 +≤12MB / 峰值 +≤20MB | **未冻结（待实测）** | 不得以"处数"替代"离屏次数"结论；未拿 Instruments / `Perf` 原始数据前不得宣称通过 | P1–P5 | B2 起持续 |
| **8** | App 名称 | **保持「Soda 小苏打」，不改名** | **已冻结** | 不改显示名、不改 `ShopkeeperApp`、不引入「小账房」 | — | 全期 |

> **结论**：决策 1–6、8 为**设计冻结**；决策 7 **明确未冻结**。冻结 ≠ 授权实施。

### 12.2 冻结的效力与解冻条件
| 项 | 规则 |
|---|---|
| 冻结的含义 | 取值已定，后续实施**不得**在未走变更流程的情况下改动 |
| 解冻条件（决策 1–6、8） | 必须同时具备：① 验收证据（V/F/P 对应项）② 书面说明改动理由与影响面 ③ 用户书面批准 ④ 文档升版（≥ v1.2） |
| 解冻条件（决策 7） | 只需实测数据即可把**设计目标**转成**正式门槛**；数值上调/下调记录在文档变更记录中 |
| 冻结 ≠ 授权 | 本表全部条目**不构成** B1–B6 任一批的实施授权 |
| 参数表冻结状态 | §4.3/§4.4 的数值为"初始设计值，未实测"，属**参数级未冻结**；实测校准后需在 §17 追加记录 |

---

## 13. 验收规范（V1–V10 / F1–F8 / P1–P5 完整展开）

### 13.0 状态词表与执行前提
| 标记 | 含义 |
|---|---|
| `NOT RUN` | 尚未执行。**设计阶段全部验收项的默认状态**；不得被读成"通过"，也不得被读成"失败" |
| `PARTIAL` | 只有静态证据（源码/grep），没有运行时实测 |
| `PASS` | 已执行，且达到通过条件，附证据 |
| `FAIL` | 已执行，未达通过条件 |
| `BLOCKED` | 因前置未满足（如 B1 未授权）无法执行 |
| `设计约束` | 不是可测指标，而是"不得改动"的硬性约束，可静态核对 |

**执行前提**：V 组与 P 组依赖 B1→B2 接线完成；F1–F8 依赖对应批次；A 组（§14.2）为前置审计。**当前 B1 未授权，故 23 项全部为 `NOT RUN` / `PARTIAL` / `设计约束`，无一为 `PASS`。**

### 13.1 视觉验收 V1–V10

**V1 · 五种背景兼容性全测** — 阶段 B2 · 状态 `NOT RUN`
- 测试方法：浅/深两槽依次设为 Dawn → Moss → Navy → Aurora → Photo；每个「背景 × 模式」组合采集：四级（T1–T4）样本并排 1 张 + 正文样本 1 张 + 金额样本 1 张（共 5 × 2 × 3 = 30 张），并附中心区亮度采样与 `[perf][CTX]`。
- 通过条件：§5.3 五项指标（泛白 ≤0.90、正文 ≥4.5:1、金额 ≥7:1、边缘可辨、内存见 P 组）在 5 × 2 全部组合上达标。
- 否决条件：任一背景任一模式未达标 → 方案整体不得判 PASS；Dawn 或 Photo 单项未过 → 浅色方案不得冻结（一票否决，§5.4）。
- 证据形式：30 张截图 + 对比度采样表 + 场景 1 的 perf 原始输出。
- 备注：**不得凭单一背景的截图判定通过。**

**V2 · 浅色 / 深色分别验证** — 阶段 B2 · 状态 `NOT RUN`
- 测试方法：V4/V5/V6 的采样在 `.light` 与 `.dark` 下**分别独立执行**、分别出具结论；并记录一次浅↔深切换的错色帧检查（场景 6）。
- 通过条件：两模式各自满足 §4.3 / §4.4 参数表与 V4–V6 门槛，各附一张模式表。
- 否决条件：只测单一模式，或把两模式结论合并成一条"总体通过"，即视为该项未完成。
- 证据形式：浅色表 + 深色表 + 切换录屏/帧记录。

**V3 · 四级材质可明确区分** — 阶段 B2/B3 · 状态 `NOT RUN`
- 测试方法：① `VisualQuality = .economy`（全部实色降级）下把 T1–T4 样本并排同图；② 对同一张图做灰度化；③ 打开 Reduce Transparency 重复一次。
- 通过条件：任意两级边界可见性明显不同；外阴影"有无 + 强度"单调（T1 无 < T2 < T3 < T4）；灰度化后仍可辨（§3.3）。
- 否决条件：任两级无法区分 → 该级定义失败，须调 D4/D5，**不得**靠提高 fill alpha 补救；Material 关闭后退化成实色块亦判失败。
- 证据形式：并排彩图 + 灰度图 + economy 档截图各 1 组。

**V4 · 正文对比度 ≥ 4.5:1** — 阶段 B2–B5 · 状态 `NOT RUN`
- 测试方法：每页取 3 处正文（`Paper` 主墨、次要说明、按钮文字），采样其正下方玻璃 fill 平均色，按 WCAG 2.x 相对亮度公式计算；跨 5 背景 × 2 模式。
- 通过条件：全部样本 ≥ 4.5:1，含 Photo 最不利样本。
- 否决条件：任一样本 < 4.5:1；或以"看起来清楚"替代数值。
- 证据形式：采样表（文字色 / 底色 / 比值）+ 对应截图。

**V5 · 金额对比度 ≥ 7:1** — 阶段 B2/B5 · 状态 `NOT RUN`
- 测试方法：取 `Privacy.money` 输出的大号等宽数字（经营页金额、`AmountPad` 键盘数字、T4 确认卡金额），同 V4 方式采样；跨 5 背景 × 2 模式。
- 通过条件：全部 ≥ 7:1；等宽数字在玻璃上不糊边、不重影、不被高光带压低。
- 否决条件：任一 < 7:1。
- 证据形式：采样表 + 金额区放大截图。

**V6 · 无大面积泛白** — 阶段 B2 · 状态 `NOT RUN`
- 测试方法：四级样本表面中心区域平均亮度（归一化 0–1）+ 与纯白并排目视比对；重点覆盖浅色 Dawn / Navy / Photo。
- 通过条件：≤ 0.90，且不与纯白难以区分（§5.3）。
- 否决条件：> 0.90，或出现"白块"吞掉描边。
- 证据形式：亮度数值 + 截图。

**V7 · 无粗白描边 / 廉价发光** — 阶段 B1–B5 · 状态 `NOT RUN`（静态约束已写入 §2.2）
- 测试方法：静态核对 — `strokeBorder` 宽恒 0.5–0.75pt、白 alpha ≤ 0.50、无 `shadow(color: .white)`、每面 ≤1 条 outer shadow；再以深色放大截图目视复核。
- 通过条件：三项静态约束全部为真 + 目视无发光边缘、无"贴纸感"。
- 否决条件：任一处越界（描边 ≥1pt、白 alpha >0.50、白色阴影、多层投影）。
- 证据形式：grep 清单 + 深色放大截图。

**V8 · 玻璃不遮挡重要信息** — 阶段 B2–B5 · 状态 `NOT RUN`
- 测试方法：逐页核对关键数据（金额、待办首行、客户名、日期）是否落在 D3 高光带最强处或 T4 遮罩边缘；含滚动到列表首/末位置后复查。
- 通过条件：关键信息不与高光最强区重叠；高光带内不承载"唯一关键值"。
- 否决条件：任一处关键值可读性被高光/遮罩压低。
- 证据形式：逐页标注截图。

**V9 · 浅色 Dawn 单独复测** — 阶段 B2/B6 · 状态 `NOT RUN`
- 测试方法：浅色 Dawn 单页分别以 `glassTheme = off` 与 `= atmos` 各跑一次 12s `[perf][CTX]`，记录峰值与稳态，与既有 dawn +42MB 基线并排比对（场景 1 + 场景 5）。
- 通过条件：峰值 ≤ +20MB（P3），且相对 dawn 基线**不再进一步抬升**。
- 否决条件：叠加后进一步抬升，或超出 P3 门槛。
- 证据形式：两条 `[perf][CTX]` 原始序列 + 差值表。

**V10 · 照片壁纸单独复测** — 阶段 B2 · 状态 `NOT RUN`
- 测试方法：选高亮 / 中调 / 暗调 3 张照片，浅深各一轮；检查 `photoVeil` 与玻璃 fill 叠加后的文字、金额、边缘表现，并确认 veil 抬底色优先于降透明度。
- 通过条件：V4/V5/V6 全达标 + 描边不被照片同类色吞掉 + `veilFloor` 生效。
- 否决条件：任一照片下金额不可读，或描边消失。
- 证据形式：3 × 2 截图 + 采样表。

### 13.2 功能验收 F1–F8

**F1 · 原有页面功能不变** — 阶段 B2–B6 · 状态 `NOT RUN`（基线当前可用：Build succeeded）
- 测试方法：按功能清单逐页回归 — 今天 / 经营 / 待办 / 日历 / 备忘 / 客户 / 配送 / 小工具 / AI / 设置 / 全局搜索，各完成"创建 + 编辑 + 删除 + 返回"一轮；对照 `glassTheme = off` 基线行为。
- 通过条件：与基线逐项一致，无崩溃、无错写、无重复写入、无导航断裂。
- 否决条件：任一功能回归失败 → 该批次整批回滚（§11.3）。
- 证据形式：逐页操作记录 + 截图 + 崩溃日志（若有）。

**F2 · 原有数据结构不变** — 阶段 全期 · 状态 `设计约束（静态可核对）`
- 测试方法：静态核对 `Models.swift` / `Business.swift` / `Habit.swift` 等的 SwiftData `@Model` 定义与迁移逻辑，与 v1.1 基线逐行比对。
- 通过条件：模型字段、关系、迁移逻辑 **0 改动**。
- 否决条件：出现任何字段增删、类型变更或迁移路径变化。
- 证据形式：文件级 diff 清单（empty diff）。

**F3 · `WallpaperStore` 持久化键不变** — 阶段 B2/B6 · 状态 `设计约束（静态可核对）`
- 测试方法：grep 三键与迁移函数；实际读写一次浅/深槽与照片，确认能读回旧数据。
- 通过条件：`wallpaper.kind.light` / `wallpaper.kind.dark` / `wallpaper.paletteVersion`(=7) 键名与迁移逻辑零改动；旧数据可正常读出。
- 否决条件：键名变更、`paletteVersion` 语义变化、旧数据读出异常。
- 证据形式：grep 清单 + 读回截图。

**F4 · `VisualQuality` 三档语义不变** — 阶段 B2/B4 · 状态 `设计约束（静态可核对）`
- 测试方法：grep `usesGlass` / `usesTilt` / `animates` 的判定处；切换 full/lite/economy 三档各看一页。
- 通过条件：三档语义不变（`usesGlass != economy`、`usesTilt == full`、`animates != economy`）；`visualQuality` 键不变。
- 否决条件：任一半档位语义被改写。
- 证据形式：grep 清单 + 三档截图。

**F5 · Reduce Motion 正常** — 阶段 B2–B5 · 状态 `PARTIAL（现有链路有代码证据）` + 新动效 `NOT RUN`
- 测试方法：打开系统「减弱动态效果」，逐项检查主题切换过渡、背景 sheen 位移、T4 弹出动画是否全部走 `Motion.*(reduceMotion)`。
- 通过条件：无位移/缩放类动画、无卡死、层级感不丢失；新动效全部接入该链路。
- 否决条件：任一新增动效绕过 `Motion.*`，或在 Reduce Motion 下出现跳变/闪烁。
- 证据形式：代码路径清单 + 开关前后录屏。

**F6 · Reduce Transparency 正常** — 阶段 B2–B5 · 状态 `PARTIAL（现有 solid 路径已存在）` + 新 Tier `NOT RUN`
- 测试方法：打开系统「降低透明度」，检查 T1–T4 是否全部转实色 `Paper.card`，并在该状态下重跑 V3。
- 通过条件：无半透明残留；实色下 V3 判据（四层仍可辨）仍成立。
- 否决条件：出现残留半透明面，或四层在实色下无法区分。
- 证据形式：开关前后同页截图对照。

**F7 · 主题切换后无需重进页面** — 阶段 B6 · 状态 `NOT RUN`（设计约束见 §7.5）
- 定义：材质与背景的最终渲染只依赖「当前偏好 + 当前 `colorScheme`」，**不依赖页面生命周期**。
- 测试方法：① 停在某一页（如经营页），进设置把 `glassTheme` off→atmos→off，返回该页观察，**不退出页面栈、不重建页面**；② 同一会话内切换系统浅/深（App 不退出）；③ 依次切过各 Tab 回到原页，确认材质一致；④ 开关 Reduce Transparency / 切换 visualQuality 各一次，观察是否即时生效。
- 通过条件：返回后**首帧**即为新材质（无旧材质残留、无 >1 帧空窗）；全程无需 pop/push、无需 `.id()` 重挂载、无需重启；所有已打开页面与 Sheet 表现一致；无 off 与 atmos 混用态。
- 否决条件：需要重新进入页面才刷新；出现黑帧/白帧闪变；同屏新旧材质混用。
- 证据形式：切换过程录屏（逐帧核对）+ 首帧截图。
- 备注：本条与 F8 是同一链路的两个环节——F7 管"运行中即时生效"，F8 管"重启后仍然有效"。

**F8 · 杀进程重启后主题有效** — 阶段 B6 · 状态 `NOT RUN`（键未建）
- 测试方法：① 设为 atmos + 浅槽 Dawn / 深槽 Photo + `visualQuality = lite`、Reduce Transparency 关；② 上滑杀掉进程；③ 冷启动；④ 读回 `glassTheme` / `glassTheme.enabled` / `glassTheme.schemaVersion` / `wallpaper.kind.light` / `wallpaper.kind.dark` / `visualQuality` 六项；⑤ 设回 `off` 再重复一次；⑥ 用旧版本数据（无新键）重复一次。
- 通过条件：六项读回值与杀进程前完全一致；冷启动**首帧即为 atmos**（无先 off 后切 atmos 的闪变，§7.6）；`off` 时冷启动不残留 atmos 材质；旧数据默认回落 `off` 且不崩溃。
- 否决条件：任一键丢失或被改写；首帧闪变；旧数据读出异常或触发迁移破坏。
- 证据形式：冷启动录屏首 3 帧 + 键值读数截图 + 两次（atmos / off）对照。
- 备注：键尚未建立，故当前状态只能是 `NOT RUN`，不得写成"已通过"。

### 13.3 性能验收 P1–P5（**全部为设计目标，NOT RUN**）

**P1 · 主题切换无明显卡顿** — 状态 `NOT RUN`
- 测试方法：Instruments（Time Profiler + Animation Hitches）或 `Perf` 长任务日志，采集 off↔atmos 与浅↔深 各 5 次切换（场景 5 + 场景 6）。
- 通过条件：无 >100ms 主线程长任务；主观无可感知卡顿。
- 否决条件：出现 >100ms 长任务或可感知卡顿。
- 证据形式：Instruments 截图或 `[perf]` 原始表。

**P2 · 无持续性内存增长** — 状态 `NOT RUN`
- 测试方法：12s 稳态 `[perf][CTX]` 连续采样，覆盖首页停留 + 长列表滚动 + Sheet 开合各一轮。
- 通过条件：稳态斜率 ≈ 0（≤0.5MB 视为噪声）；Sheet 关闭后回落到基线附近。
- 否决条件：单调增长或关闭后不回落。
- 证据形式：`[perf][CTX]` 序列 + 斜率计算。

**P3 · 浅色 Dawn 峰值 ≤ +20MB** — 状态 `NOT RUN`
- 测试方法：同 V9（off / atmos 各一次 12s），并与既有 dawn +42MB 异常路径并排比对。
- 通过条件：峰值增量 ≤ +20MB。
- 否决条件：> +20MB，或比 dawn 基线进一步抬升。
- 证据形式：峰值/稳态对照表。

**P4 · 同屏实时 Material ≤ 2 处** — 状态 `NOT RUN`
- 测试方法：① 静态清点每个页面同屏的 Material 表面数；② Instruments GPU / 离屏合成计数取动态值。
- 通过条件：处数 ≤ 2 **且**离屏合成 ≤ 3。
- 否决条件：任一超限。**只报"处数 ≤2"不构成通过**（§8.1：处数 ≠ 离屏次数）。
- 证据形式：静态清点表 + Instruments 采样。

**P5 · 长列表滚动** — 状态 `NOT RUN`
- 测试方法：构造 1000 条待办 / 客户长列表，滚动 30s，采集 Hitches 率与内存曲线。
- 通过条件：无持续掉帧、无 >100ms 长任务、内存不随滚动增长。
- 否决条件：出现持续性掉帧或滚动内存爬升。
- 证据形式：Hitches 报告 + 滚动内存曲线。

### 13.4 汇总状态表（23 项 · 当前口径）

| # | 项 | 阶段 | 当前状态 |
|---|---|---|---|
| V1 | 五背景兼容性全测 | B2 | `NOT RUN` |
| V2 | 浅色/深色分别验证 | B2 | `NOT RUN` |
| V3 | 四级材质可区分（含关闭 Material） | B2/B3 | `NOT RUN` |
| V4 | 正文对比度 ≥4.5:1 | B2–B5 | `NOT RUN` |
| V5 | 金额对比度 ≥7:1 | B2/B5 | `NOT RUN` |
| V6 | 无大面积泛白 | B2 | `NOT RUN` |
| V7 | 无粗白描边/廉价发光 | B1–B5 | `NOT RUN`（静态约束已定） |
| V8 | 玻璃不遮挡重要信息 | B2–B5 | `NOT RUN` |
| V9 | 浅色 Dawn 单独复测 | B2/B6 | `NOT RUN` |
| V10 | 照片壁纸单独复测 | B2 | `NOT RUN` |
| F1 | 原有页面功能不变 | B2–B6 | `NOT RUN`（基线可用） |
| F2 | 数据结构不变 | 全期 | `设计约束`（可静态核对） |
| F3 | WallpaperStore 键不变 | B2/B6 | `设计约束`（可静态核对） |
| F4 | VisualQuality 三档语义不变 | B2/B4 | `设计约束`（可静态核对） |
| F5 | Reduce Motion 正常 | B2–B5 | `PARTIAL` + 新动效 `NOT RUN` |
| F6 | Reduce Transparency 正常 | B2–B5 | `PARTIAL` + 新 Tier `NOT RUN` |
| F7 | 切换后无需重进页面 | B6 | `NOT RUN` |
| F8 | 杀进程重启后有效 | B6 | `NOT RUN`（键未建） |
| P1 | 切换无明显卡顿 | B2/B6 | `NOT RUN` |
| P2 | 无持续性内存增长 | B2 起 | `NOT RUN` |
| P3 | 浅色 Dawn 峰值 ≤+20MB | B2/B6 | `NOT RUN` |
| P4 | 同屏实时材质 ≤2 处 | B2 起 | `NOT RUN` |
| P5 | 长列表滚动 | B2 起 | `NOT RUN` |

> **纪律重申**：设计阶段不允许宣称性能已通过。任何"性能 OK"的表述必须附带 Instruments 截图或 `Perf` 原始表。

---

## 14. 七阶段实施路线（每阶段独立验证、独立回滚）

### 14.1 阶段表

| 阶段 | 范围 | 修改面 | 风险 | 验证方式 | 授权状态 |
|---|---|---|---|---|---|
| **B0** | 设计冻结与基线审计 | 仅文档 | — | 本文档 | **已完成** |
| **B1** | `GlassTokens`：只新增 Token 与 Resolver，**不接线** | +1 文件 | 极低（无调用方） | 编译 + Resolver 输出打印 | **未授权（未启动）** |
| **B2** | 核心卡片与列表 | `Glass.swift`、`Theme.swift` | 中（150+ 调用点） | 浅/深 × 5 背景截图；`off` 与 `atmos` A/B；`[perf]` | **未授权** |
| **B3** | 按钮、输入框及交互控件 | `Glass.swift`、`Bento.swift` | 中低 | 设置页/搜索页/编辑器逐控件截图 | **未授权** |
| **B4** | 导航、侧栏、Tab、Toast | `PageChrome.swift`、`Sidebar.swift`、`IslandToast.swift` | **高**（淡青色污染） | 侧栏开合 × 浅/深 4 图 + 色相采样 | **未授权** |
| **B5** | Sheet、弹窗、金额键盘 | `Glass.swift`、`AmountPad.swift`、`EntryEditor.swift`、各 Sheet 宿主 | 中高（≥40 处存量） | 每个 Sheet 单独 4 项验证 | **未授权** |
| **B6** | 正式 Theme Center UI、持久化、跟随系统 | `ProfileView.swift` + 新键 | 中（偏好持久化） | 切换→杀进程→重启（F8）；A1 审计闭环；节日×壁纸×玻璃三方验证 | **未授权 · 前置闸门 A1 未闭环** |

**纪律**：不得将多个阶段合并为一次未经授权的大改造；每批失败只回滚该批。

### 14.2 B6 前置审计事项（A 组 · **闸门**）

> 本节在 v1.1.1 新增。A 组是**审计**，不是实施批次；A 组本身也**不构成** B1–B6 的授权。

#### A1 · 节日 × 壁纸 × 玻璃 三方优先级审计（**重点：FestivalTheme 覆盖用户壁纸 / 节日结束后未恢复原壁纸**）
- **状态**：`NOT RUN`（未执行）｜**闸门规则**：**A1 未出具结论文档前，B6 不得启动。**
- **为何是 B6 的前置**：B6 要落地「Theme Center UI + 持久化 + 跟随系统」，其全部承诺建立在决策 2「优先保留用户当前壁纸」之上；而 §10.3 的源码审计显示当前**不支持**该优先级。若先做 B6，用户在新 UI 里做出的壁纸/主题选择会被节日路径静默覆盖，然后被写回默认值 —— UI 的"用户选择"形同虚设。
- **已确认的现状证据（不重复核对源码，见 §10.3 / §18）**：
  - `FestivalTheme.swift:260–268` 应用节日时 `store.setKind(theme.kind, for: .light)` + `.dark` → **覆盖用户两槽**；
  - `FestivalTheme.swift:279–292` 离开节日窗口时 `setKind(.dawn, for: .light)` + `setKind(.glowInk, for: .dark)` → **写回默认值，而非用户原选择**；
  - `FestivalTheme.swift:252` `guard follow else { return }` 是自动跟随入口，放行后走同一路径。
- **审计必须回答的 6 个问题**：
  1. 节日应用前是否保存用户原选择（浅槽 / 深槽 / photo）？—— **现状：无任何快照机制**。
  2. 节日结束后应恢复"用户原选择"还是"默认值"？—— **现状：默认值**；需给出正式结论。
  3. `festival.follow = off` 时是否仍会改写槽位？（需枚举除 `:252` 以外的所有写入调用点）
  4. 用户手动选择与节日自动应用冲突时，优先级如何判定（"谁后设置谁生效" vs "用户永远优先"）？需与 §10.2 对齐。
  5. `glassTheme` 是否**完全不受**节日路径影响？需列出所有节日写入点并确认无一处触碰新键。
  6. "恢复"行为是否可撤销？（现有 `reset` / `resetAll` 语义保持不动）
- **允许的产出**：仅「现状确认 + 优先级规则建议 + 影响面评估 + 修复方案（单独立项）」；**本审计内不得改代码**。
- **必交产出物**：① 写入点全量清单（grep 证据，含行号）② 优先级判定规则建议 ③ 快照/恢复机制的影响面评估 ④ 与 B0「浅色槽 = 端午」假设（§10.4）的关系说明 ⑤ 是否需要独立迁移方案的结论。
- **关联**：决策 2、§10.2、§10.3、F3、F8、B6。若审计结论要求改动壁纸存储语义，**必须先升版本文档**（≥ v1.2）并另行授权。

#### A2 · 冷启动首帧证据（关联 F8，非本轮新增结论）
- 方法：录屏冷启动首 3 帧，确认首帧即目标主题、无 `off`→`atmos` 闪变。
- 状态：`NOT RUN`。

#### A3 · 「浅色槽 = 端午」异常验证（关联 §10.4 假设）
- 方法：清空 `wallpaper.kind.light` 后触发一次节日跟随/关闭，读回键值；对照 A1 的写入点清单。
- 状态：`NOT RUN`。**标记为待验证假设，不据此修改任何代码，也不据此关闭该遗留项。**

### 14.3 闸门与授权规则（v1.1.1 新增）
1. **A1 未闭环 → B6 不得启动**；A1 的结论文档是 B6 的入场券。
2. A2/A3 可与 B4/B5 并行取证，但**不得**作为 B6 免检理由。
3. A 组属审计，不属任何实施批次；**审计执行本身也需要用户明确点头**。
4. B4/B5 可各自独立授权，但**不得**在其中实现 §10.2 的优先级修复（属于 A1 结论之后的事）。
5. **本轮（v1.1.1）未启动 B1**，未创建任何 Swift 文件，未改动任何源码与数据结构。

---

## 15. 验证清单（10 项，沿用 v1.0 口径）

| # | 项目 | 本轮状态 | 证据 / 说明 |
|---|---|---|---|
| 1 | 主要页面响应主题切换 | **NOT RUN** | 设计阶段；判据见 F7 |
| 2 | 浅色 + 深色完整 | **NOT RUN** | 双表已定义（§4.3/4.4），未实现 |
| 3 | 页面遗漏 / 旧样式残留 | **PARTIAL（静态审计）** | 2 个 Modifier + 25 处 `.paperBackground()`；`Sidebar` 为已知高风险 |
| 4 | 材质层级一致 | **NOT RUN** | 4 级定义已出，未接线 |
| 5 | 文字与金额清晰 | **NOT RUN** | 门槛已定（4.5:1 / 7:1），未采集 |
| 6 | 主题切换持久化 | **PARTIAL** | 现有 `visualQuality`/壁纸槽持久化正常；`glassTheme` 未建（判据见 F8） |
| 7 | 原有功能正常 | **PARTIAL（基线）** | 当前正式态 `Build succeeded`，功能未改动 |
| 8 | 滚动与切换流畅 | **NOT RUN** | 需 `[perf]` + Instruments |
| 9 | Reduce Motion 有效 | **PARTIAL（代码证据）** | `Motion.*(reduceMotion)` 遍布 20+ 文件；新动效未加入 |
| 10 | Guest 环境可编译运行 | **PASS（基线）** | 当前源码编译通过；本轮未新增依赖 |

---

## 16. v1.0 → v1.1 修改记录

| # | 修订项 | v1.0 | v1.1 |
|---|---|---|---|
| 1 | 四级视觉定义 | 只有"透明度/模糊不同"的隐含表达 | 新增 §3：**六维度（D1–D6）**定义 + 四级视觉语义 + **"关闭 Material 仍可区分"**的量化判据（§3.3） |
| 2 | 浅色过曝风险 | 未涉及背景差异 | 新增 §5：**五背景 × 双模式矩阵**，Dawn/Photo 一票否决；明确"不得凭单一背景判定通过"；**保留原参数为初始设计值不擅改** |
| 3 | Material 性能预算 | "同屏 ≤2 处" 易被读成已验证性能 | 新增 §8.1：**明确 Material 处数 ≠ 离屏合成次数**；§8.2 全部改标 **设计目标**；§8.3 新增 **6 个必测场景**（含浅色 Dawn 单独复测） |
| 4 | Theme Center 扩展 | 仅提"新增 glassTheme 键" | 新增 §9：内部模型四字段（`themeID`/`schemaVersion`/`enabled`/`appearancePolicy`）+ **明确不建插件系统** + `off` 逐像素等价硬要求 |
| 5 | 四系统优先级 | 仅写"须定义优先级" | 新增 §10：职责边界 + 优先级 1–4 + **源码审计结论：当前不支持（节日 `setKind` 覆盖两槽、回退写默认值）→ 标注待审计/未实现**；并关联 B0「端午」异常为**假设** |
| 6 | B4/B5 边界 | "高风险，需评估" | 新增 §11：TabView 保持原生 / 不建浮动底栏 / 侧栏独立评估 / **淡青色污染专项验证**；B5 **逐个 Sheet 接入**（存量 ≥40 处，现有仅 1 处 `presentationBackground`） |
| 7 | 设计决策 | 8 条"待确认问题" | §12 转为**正式决策表**（1–6、8 冻结；7 明确未冻结） |
| 8 | 验收规范 | 10 项验证清单 | 新增 §13 **三组验收**（视觉 V1–V10 / 功能 F1–F8 / 性能 P1–P5），全部带状态标记 |
| 9 | 实施阶段 | B1–B6 六批 | §14 扩为 **B0–B6 七阶段**，B0 = 设计冻结与基线审计（本稿），并逐阶段标注授权状态 |
| 10 | 表述严谨性 | 部分目标被写得像事实 | 全文统一：未实测标 `NOT RUN`；性能一律标"设计目标"；明确"未读 Google 原文"；不声称已符合外部规范 |

---

## 17. v1.1 → v1.1.1 修改记录（本轮，纯文档）

### 17.1 修订项

| # | 修订项 | v1.1 | v1.1.1 |
|---|---|---|---|
| 1 | 文档版本 | v1.1（设计冻结稿） | **v1.1.1（最终冻结版）**，表头增列"本轮性质 / Git 提交"两行 |
| 2 | 版本记录完整性 | 只有 §16（v1.0→v1.1） | **保留 §16 原文不改**，新增本节 §17（v1.1→v1.1.1），形成可追溯的两级记录 |
| 3 | 设计决策表形式 | §12 单表 5 列（编号/决策/取值/状态） | §12 升级为**正式冻结表**：7 列（+ 不可逾越的边界 / 关联验收 / 落地阶段）；新增 **§12.2 冻结效力与解冻条件**（含"冻结 ≠ 授权"） |
| 4 | 决策 7 表述 | "待实测" | 明确写为**未冻结**，并区分"设计目标值"与"正式门槛值"；解冻只需实测数据 → §12.2 |
| 5 | 验收展开度 | §13 三张表，每项 1 行"门槛 + 状态" | **23 项全部展开**：每项给出「测试方法 / 通过条件 / 否决条件 / 证据形式 / 阶段 / 状态」；新增 **§13.0 状态词表**（`NOT RUN` / `PARTIAL` / `PASS` / `FAIL` / `BLOCKED` / `设计约束`）与 **§13.4 汇总状态表** |
| 6 | 「无需重进页面」 | 仅 F7 一行"Environment 驱动，无页面缓存" | 新增 **§7.5** 五条实现约束（材质来源唯一 / 不依赖页面生命周期 / 无混用态 / 跨 Tab-Sheet 一致 / 状态）+ **F7 四步测试法**（含首帧判据） |
| 7 | 杀进程持久化 | 仅 F8 一行"AppStorage 持久化" | 新增 **§7.6** 五条持久化口径（写入即持久 / 冷启动首帧 / 旧数据默认 off / 既有键不动 / 状态）+ **F8 六步测试法**（含读回六键、旧数据、off 复测） |
| 8 | 节日×壁纸×玻璃 | §10.3 只写"B6 之前必须先做审计"（正文一句话） | **升级为正式闸门**：新增 **§14.2 A1**（6 个必答问题、必交产出物、闸门规则）+ **§14.3 闸门与授权规则**；B6 行验证方式同步标注"A1 审计闭环" |
| 9 | B6 阶段行 | 验证方式："切换→杀进程→重启；节日×壁纸×玻璃三方审计" | 授权状态明确为"**未授权 · 前置闸门 A1 未闭环**"，避免被读成"只等授权即可开工" |
| 10 | 关联补充 | §10.3 未指向闸门 | §10.3 增加一句指向 §14.2 A1；§14.2 A3 反向指向 §10.4 假设 |
| 11 | 交付限制 | §18（3 条 + Git 说明） | 迁到 §19 并扩为 6 条，明确"无 Git 工具 → 无法给 commit SHA"，且替代锚点写清 |
| 12 | 参数与结论 | — | **§3–§5 全部参数、§8 全部口径、§9–§11 全部边界逐字保留**（核对表见 §17.2） |

### 17.2 参数不变性核对表（v1.1 = v1.1.1）

| 参数组 | 值（两版一致） | 位置 |
|---|---|---|
| 浅色 fill alpha（T1–T4） | 0.30 / 0.42 / 0.55 / 0.72 | §3.2、§4.3 |
| 深色 fill alpha（T1–T4） | 0.26 / 0.38 / 0.52 / 0.70 | §3.2、§4.4 |
| 浅色 fill 色 | `#F8FBF6` / `#F7FAF4` / `#F6F9F3` / `#F5F8F2` | §4.3 |
| 深色 fill 色 | `#041A12` / `#061A13` / `#04150F` / `#061A13` | §4.4 |
| 材质映射 | 浅 T3 `.ultraThinMaterial`、T4 `.regularMaterial`；深 T3 `.thinMaterial`、T4 `.regularMaterial`；T1/T2 无 | §4.3、§4.4 |
| 顶高光 alpha | 浅 0.10/0.14/0.18/0.20；深 0.06/0.10/0.12/0.14 | §4.3、§4.4 |
| 描边（白 alpha / 宽） | 浅 0.30/0.5、0.38/0.75、0.45/0.75、0.50/0.75；深 0.14/0.5、0.18/0.75、0.22/0.75、0.26/0.75 | §3.2、§4.3、§4.4 |
| 内暗边 alpha | 浅 0.02/0.035/0.045/0.055；深 0.10/0.14/0.16/0.18 | §3.2、§4.3、§4.4 |
| 外阴影 | 浅 无 / 0.05 y2 b12 / 0.09 y6 b22 / 0.16 y10 b30；深 无 / 0.18 y2 b10 / 0.22 y6 b20 / 0.28 y10 b28 | §3.2、§4.3、§4.4 |
| 高光带高度 | 6 / 10 / 12 / 14 pt | §3.2 |
| 圆角 / 内边距 | 12/12、24/16、24/18、32/20 | §3.2、§4.3、§4.4 |
| 遮罩 | 浅 `black 0.18`、深 `black 0.42` | §4.3、§4.4 |
| 深色 alpha 上限 | 不得 > 0.72 | §4.4 |
| 六维度 | D1 fill / D2 边缘 / D3 高光带 / D4 内暗边 / D5 外阴影 / D6 内边距+圆角 | §3.0 |
| 五背景矩阵 | Dawn / Moss / Navy / Aurora / Photo（Dawn、Photo 一票否决） | §5.2、§5.4 |
| 对比度门槛 | 正文 ≥4.5:1、金额 ≥7:1、泛白 ≤0.90 | §5.3 |
| 性能设计目标 | 1 背景层 / ≤2 材质处 / ≤3 离屏 / ≤3 阴影面 / 稳态 +≤12MB / 峰值 +≤20MB | §8.2 |
| 必测场景 | 6 个（首页稳态 / 侧栏 / 长列表 / Sheet / 主题切换 / 浅深切换） | §8.3 |
| 降级矩阵 | 6 条（ReduceTransparency / economy / lite / ReduceMotion / 超限逐级 / 低电量） | §8.4 |
| 存储键 | 新增 3 键 + 既有 7 键不动 | §9.4 |
| 阶段 | B0–B6（七阶段） | §14.1 |
| 决策 | 8 条（1–6、8 冻结；7 未冻结） | §12.1 |

> 核对结论：**未删除、未改动、未新增任何设计参数**；v1.1.1 仅在文档层补充记录、展开验收、明确口径与闸门。

---

## 18. 附录：源码证据（可复核）

```
Glass.swift:8-10        enum GlassStrength { case strong; case light }
Glass.swift:18          struct GlassBackdrop<S: InsettableShape>: View
Glass.swift:33          solid = reduceTransparency || !quality.usesGlass || PerfExperiment.solidGlass
Glass.swift:86-91       strokeBorder 三段白描边（0.75pt 级）
Glass.swift:132-182     GlassCardModifier / glassCard / SolidPanelModifier / solidPanel
Glass.swift:204-305     SolidCapsule / OutlineCapsule / GlassCapsule
Glass.swift:310-390     GlassControlBackground / glassControl / GlassCapsuleLabel
Theme.swift:54-130      Paper 动态色（#F7F7F1 / #061A13）、pageGradient
Theme.swift:127-133     paperBackground()（25 个文件引用）
Theme.swift:157         pinnedHeader()
Theme.swift:292-297     Radius.base 12 / card 24 / sheet 32
Theme.swift:564-612     CardRowModifier + cardRow(top:bottom:strong:)
VisualFX.swift:13-45    VisualQuality full/lite/economy；usesGlass/usesTilt/animates
WallpaperPalette.swift:13,20   WallpaperKind 11 种
WallpaperStore.swift:17-20     lightKindKey / darkKindKey / versionKey(=7)；fallback dawn / glowInk
WallpaperStore.swift:130-200   kind(for:) / setKind / setPhoto / photoVeil / reset / resetAll
FestivalTheme.swift:143,144,230  accent.festivalTheme / accent.version / festival.follow
FestivalTheme.swift:252         guard follow else { return }（自动跟节日入口）
FestivalTheme.swift:260-268     store.setKind(theme.kind, for: .light/.dark)  ← 覆盖两槽（A1）
FestivalTheme.swift:279-292     store.setKind(.dawn/.glowInk)                ← 回退写默认值（A1）
FestivalTheme.swift:300-301     由当前壁纸反推 ThemeAccent
Sidebar.swift:145               注释：系统玻璃在深色下会被洗成淡青 → B4 专项
ContentView.swift:690           .presentationBackground(.clear)（全工程唯一一处）
Clock.swift:653 / Intro.swift:38  现有 Material 使用点（仅 2 处）
Perf.swift:73                   forcedLightScheme（未接线，nil）
实测：1 层整屏 RGBA8 = 10.45MB；浅色 dawn 路径峰值 +42MB；深色 halo 路径 group ≈ 0
grep 计数：sheet(/fullScreenCover( ≥40 处（上限截断）；.paperBackground() 25 文件；cardRow 150+ 调用点
```

---

## 19. 本轮交付限制（如实声明）

1. **Google 原文未读取**（`github.com` / `raw.githubusercontent.com` 被环境拦截），本文档只对齐任务书列出的 6 条核心；不得对外声称"符合 Google Atmospheric Glass 规范"。
2. **无任何 Swift 源码改动**：未创建 Swift 文件、未编辑既有源文件、未改数据结构、未启动 B1、未接线。
3. **全部未实测内容均标 `NOT RUN`**；性能项一律标注"设计目标"。本文档中**没有**任何一项视觉/功能/性能验收为 `PASS`。
4. **Git commit SHA 不可提供**：当前 Appwright 环境**不提供任何 Git 工具**（无 shell、无版本库命令、无法访问 Git 远端），因此**无法执行 `git commit`，无法产出真实 commit SHA**。本稿的版本锚点为：
   - 资产名 `GLASS-DESIGN.md`（扁平文件名，本环境**不支持 `docs/` 子目录**）；
   - 文档内部版本 **v1.1.1（最终冻结版）**；
   - 变更报告见 **§17**。
   → 需要在具备 Git 的环境中另行提交并回填 SHA（建议提交信息：`docs(glass): v1.1.1 文档补充——冻结表/验收展开/切换与持久化口径/B6 前置审计 A1`）。
5. **B1–B6 全部仍未授权**；A1 闸门未闭环前 B6 不得启动；本轮不构成任何开发授权。
6. **参数零改动**：全部设计参数与 v1.1 一致，核对表见 §17.2。
