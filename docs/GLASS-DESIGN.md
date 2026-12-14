# GLASS-DESIGN.md
## Soda 小苏打 · Theme Center 全局 Atmospheric Glass 主题设计规范

| 项 | 值 |
|---|---|
| 文档版本 | **v1.1.1（最终冻结版）** |
| 上一版 | v1.1（设计冻结稿，2026-12-14）；更早 v1.0（设计稿） |
| 日期 | 2026-12-14 |
| 本轮性质 | **纯文档补充修订**：冻结表、验收展开、切换与持久化口径、B6 前置审计 |
| Swift 源码改动 | **无（0 文件）** |
| B1 状态 | **未启动（仍未授权）** |
| 授权状态 | **仍未授权实施** |

> **冻结声明**：本轮只冻结设计规范。文档通过不构成开发授权；任何实施批次都需要单独的书面授权。

## 0. 阅读须知

项目显示名保持 **「Soda 小苏打」**。源码中不存在「小账房」。

现有机制不是统一 Theme Center：

| 机制 | 职责 |
|---|---|
| `WallpaperStore` | 浅/深壁纸槽、照片、`11` 种壁纸 |
| `FestivalTheme` | 节日壁纸与语气色 |
| `VisualQuality` | `full / lite / economy` |

外部 Google Atmospheric Glass 原文在此环境无法读取，因此本文只对齐任务书列出的六条核心：

1. 氛围背景融合
2. 半透明与背景模糊
3. 多级玻璃层次
4. 边缘高光
5. 柔和阴影纵深
6. 可读性与克制

不得声称已符合无法读取的 Google 原文。

## 1. 冻结约束

- 不做高斯模糊材质、不新增 `UIBlurEffect`、只用原生 Material 和实色。
- 不新建第二套背景渲染器；唯一背景来源仍是 `WallpaperBackground`。
- 不改 SwiftData 模型、导航结构、组件布局或现有公开组件签名。
- `off` 必须逐像素等价于今天的表现。
- 同屏最多一个背景层、两个实时 Material 表面、三个带阴影的表面。
- 浅色和深色分别维护参数表。

必须保护的持久化键和语义：

- `wallpaper.kind.light`
- `wallpaper.kind.dark`
- `wallpaper.paletteVersion`
- `visualQuality`
- `accent.festivalTheme`
- `accent.version`
- `festival.follow`

新增键：

| 键 | 类型 | 默认值 |
|---|---|---|
| `glassTheme` | String | `"off"` |
| `glassTheme.schemaVersion` | Int | `1` |
| `glassTheme.enabled` | Bool | `false` |

## 2. 四级玻璃

四级是视觉层级，不是透明度阶梯，即使全部关闭实时 Material 也必须可区分。

| 级别 | 语义 | 典型用途 |
|---|---|---|
| T1 Subtle | 融入背景的薄雾、弱边缘、近乎无阴影 | 标签、次容器、分控、空状态底 |
| T2 Standard | 主要内容承载面，一张有厚度的纸 | `glassCard`、`cardRow` |
| T3 Elevated | 明显悬浮于普通内容之上 | Popover、工具条、页眉、Toast、侧栏 |
| T4 Modal | 独立弹层，自带遮罩和最大纵深 | Sheet、确认卡、金额键盘 |

每级同时定义：

- D1 fill 色与 alpha
- D2 描边宽度与白色 alpha
- D3 顶部高光高度与 alpha
- D4 内暗边
- D5 外阴影
- D6 圆角与内容内边距

初始参数尚未实测，不得据此宣称已冻结为最终数值。

### 初始视觉刻度

| 参数 | T1 | T2 | T3 | T4 |
|---|---:|---:|---:|---:|
| 浅色 fill alpha | 0.30 | 0.42 | 0.55 | 0.72 |
| 深色 fill alpha | 0.26 | 0.38 | 0.52 | 0.70 |
| 描边宽度 | 0.5pt | 0.75pt | 0.75pt | 0.75pt |
| 高光高度 | 6pt | 10pt | 12pt | 14pt |
| 圆角 | 12 | 24 | 24 | 32 |
| 内边距 | 12pt | 16pt | 18pt | 20pt |
| 外阴影 | 无 | y2/b12 | y6/b22 | y10/b30 |

浅色深色曲线必须分表维护。深色 fill alpha 不超过 `0.72`。

## 3. 四级浅/深参数

### 浅色

| 参数 | T1 | T2 | T3 | T4 |
|---|---|---|---|---|
| fill | `#F8FBF6` / `#F7FAF4` / `#F6F9F3` / `#F5F8F2` | 同级独立 | 同级独立 | 同级独立 |
| 材质 | 无 | 无 | `.ultraThinMaterial` | `.regularMaterial` |
| 顶高光 alpha | 0.10 | 0.14 | 0.18 | 0.20 |
| 遮罩 | 无 | 无 | 无 | `black 0.18` |

浅色靠填充抬亮与顶部高光表达玻璃质感，避免泛白过曝。

### 深色

| 参数 | T1 | T2 | T3 | T4 |
|---|---|---|---|---|
| fill | `#041A12` / `#061A13` / `#04150F` / `#061A13` | 同级独立 | 同级独立 | 同级独立 |
| 材质 | 无 | 无 | `.thinMaterial` | `.regularMaterial` |
| 顶高光 alpha | 0.06 | 0.10 | 0.12 | 0.14 |
| 遮罩 | 无 | 无 | 无 | `black 0.42` |

深色靠低透明度、顶部高光与描边表达玻璃质感，避免退化为灰黑实心块。

## 4. 组件映射

| 组件 | 目标层级 |
|---|---|
| 首页卡片、经营卡片、列表分组行 | T2 |
| `strong` 列表行 | T3 |
| 分组标题 | 无面，仅字色 |
| 顶部页眉、侧栏面板、Toast、菜单 | T3 |
| 主按钮 | T2；次按钮和玻璃胶囊可用 T1 |
| 输入框、分段、筛选器、标签 | T1 |
| Sheet、弹窗、金额键盘 | T4 |
| 金额数字 | 不玻璃化，强制可读性底色 |

现有入口保持签名：

- `glassCard(_:radius:)`
- `solidPanel(radius:elevated:)`
- `cardRow(top:bottom:strong:)`
- `pinnedHeader()`
- `glassControl(_:tint:interactive:)`
- `.glassCapsule(tint:fullWidth:)`

兼容映射：

```swift
enum GlassTier { case subtle, standard, elevated, modal }

extension GlassStrength {
    var tier: GlassTier {
        self == .strong ? .elevated : .standard
    }
}
```

## 5. Theme Center 模型

一期只有一个预设：

- `off`
- `atmos`

内部预留记录：

```swift
struct GlassThemeRecord: Codable, Equatable {
    var themeID: String
    var schemaVersion: Int
    var enabled: Bool
    var appearancePolicy: GlassAppearancePolicy
}

enum GlassAppearancePolicy: String, Codable {
    case followSystem, preferLight, preferDark
}
```

一期只使用 `followSystem`，不引入插件、主题 DSL、主题商店或根级 `preferredColorScheme` 强制覆盖。

注入链：

```swift
App.swift
    .environment(\.glassTheme, store.glassTheme)
    .environment(\.glassSpec, resolver.spec(scheme, tier))
```

主题切换由 Environment 驱动，不允许页面缓存旧材质。

## 6. 节日与壁纸优先级

1. 用户主动设置的壁纸优先保留。
2. `FestivalTheme` 管理节日背景与语气色，不覆盖用户玻璃主题。
3. `GlassTheme` 决定表面材质。
4. `ColorScheme` 决定浅色或深色参数表。

源码审计发现：当前 `FestivalTheme` 会直接覆盖浅/深壁纸槽，离开节日窗口时可能写回默认壁纸而非恢复用户原选择。该问题在 B6 前必须审计，不得假定已修复。

自动跟随不得修改玻璃层级，不得清除 `ThemeAccent` 外的用户偏好。

## 7. 背景兼容矩阵

必须逐项实测以下背景的浅/深表现：

| 背景 | 重点 |
|---|---|
| Dawn | 泛白、内存峰值 |
| Moss | 深绿色上的边缘可见性 |
| Navy | 冷色深底上的对比 |
| Aurora | 明暗交界的一致性 |
| Photo | 照片不可控性、可读性、`photoVeil` |

门槛：

- 浅色表面中心归一化亮度不超过 `0.90`
- 正文 WCAG 对比度至少 `4.5:1`
- `Privacy.money` 金额至少 `7:1`
- 描边必须可辨
- Dawn 与 Photo 为一票否决项

全部状态目前为 `NOT RUN`。

## 8. 限制与降级

降级优先级：

| 条件 | 动作 |
|---|---|
| Reduce Transparency | 全部 Tier → `Paper.card` 实色 |
| Economy | 全部 Tier → 实色 |
| Lite | 关闭 T3/T4 Material，保留 fill、描边、阴影 |
| Reduce Motion | 关闭主题过渡和背景 sheen 位移 |
| 同屏材质超过 2 处 | T4 → T3 → T2 最近优先降级 |
| 低电量 | 不自动切档，仅保留用户手动 Economy |

性能目标全部未实测：

| 项目 | 设计目标 |
|---|---|
| 背景层数 | `1` |
| 实时 Material 表面 | 同屏 `<= 2` |
| 离屏合成 | 同屏 `<= 3` |
| outer shadow 表面 | 同屏 `<= 3` |
| 稳态内存增量 | `<= +12MB` |
| 主题切换瞬时峰值 | `<= +20MB` |

Material 数量不等于离屏合成次数，文档不得据此宣称性能已通过。

## 9. 导航、侧栏和弹层

- TabView 保持系统原生，不接管布局、不创建浮动底栏。
- 侧栏独立评估，尤其验证深色下淡青色污染；若污染无法修正，保持自绘。
- 不对所有 Sheet 强制统一 `presentationBackground`。
- Sheet/弹窗逐项验证可读性、遮罩、dismiss、滚动、键盘和内存。
- 金额键盘需单独验证数字可读性和按键命中区。

任一批出现淡青污染、导航异常、关闭行为回归或关键文字不可读，应整批回滚，不影响其他批次。

## 10. 实施阶段

| 阶段 | 范围 | 授权状态 |
|---|---|---|
| B0 | 设计冻结与基线审计 | 已完成 |
| B1 | 新增 Token 与 Resolver，不接线 | 未授权 |
| B2 | 核心卡片与列表 | 未授权 |
| B3 | 按钮、输入框、交互控件 | 未授权 |
| B4 | 导航、侧栏、Tab、Toast | 未授权 |
| B5 | Sheet、弹窗、金额键盘 | 未授权 |
| B6 | Theme Center UI、持久化、节日/壁纸审计 | 未授权 |

不得合并阶段实施，任何阶段都要独立验证和回滚。

## 11. 验收状态

视觉、功能、持久化、性能验收目前均未全部完成：

- V1–V10：`NOT RUN`
- F1–F8：多项 `NOT RUN`，只有现有基线和部分代码证据
- P1–P5：`NOT RUN`

基线源码仍通过构建，但本轮没有添加依赖、没有修改 Swift 源码。

---

# 12. v1.1.1 补充冻结与验收口径

## 12.1 冻结声明

本节只补充记录、冻结表、验收展开、切换与持久化口径及 B6 前置审计事项；不改动 §1–§10 的任何设计参数。

- 冻结含义：后续实施不得在未走变更流程的情况下改动。
- 解冻要求：需有验收证据、书面影响说明、用户书面批准和文档升版（至少 v1.2）。
- 冻结不构成 B1–B6 的实施授权。

决策 1–6 与决策 8 已冻结；决策 7（性能门槛）明确为待实测的设计目标，未冻结为正式门槛。

## 12.2 切换与持久化口径

1. 材质来源必须唯一：任何视图的 fill、描边、高光、阴影和圆角都来自当前偏好与当前 `colorScheme` 的实时解析结果。
2. 禁止用 `@State` 缓存 `GlassSpec`、在 `onAppear` 中快照材质、把 Tier 结果存进 View 属性，或通过重挂载页面来刷新主题。
3. `glassTheme`、`colorScheme`、`visualQuality` 和 `reduceTransparency` 的变化必须让已显示页面在当帧或下一帧更新，且不得出现新旧 Token 混用。
4. 新增键仅为 `glassTheme`、`glassTheme.schemaVersion` 和 `glassTheme.enabled`；历史版本无键时默认 `off`，缺少 `schemaVersion` 时按 `1` 处理。
5. 冷启动读取顺序为“读取键 → 解析 Token → 首帧渲染”，不得先渲染 `off` 后闪切为 `atmos`。
6. 既有壁纸、节日、语气色和 `VisualQuality` 键不得改名或改语义。

## 12.3 前置审计闸门 A1

A1 是 B6 的正式前置闸门：节日 × 壁纸 × 玻璃三方优先级审计未闭环，B6 不得启动。

审计必须确认：

1. 节日应用前是否保存用户浅色、深色和照片壁纸选择。
2. 节日结束后恢复用户原选择还是默认值。
3. `festival.follow = off` 时是否仍可能改写壁纸槽。
4. 用户手动选择与节日自动应用冲突时由何者优先。
5. 所有节日写入点是否完全不触碰 `glassTheme`。
6. “恢复默认”行为是否可撤销。

源码审计已确认现状：`FestivalTheme.swift:260-268` 应用节日时覆盖浅/深槽，`:279-292` 离开节日窗口时回退写 `.dawn` 与 `.glowInk`，而非保存的用户选择。该结果标记为待审计／未实现，不据此修改代码。

## 12.4 完整验收口径摘要

- **F7**：运行中切换主题后无需 pop/push、切 Tab 重建或重启；切换浅/深、档位和透明度降级时已显示页面即时一致。
- **F8**：杀进程重启后，atmos/off、三键及既有壁纸/档位读回一致；冷启动首帧即目标状态；旧数据安全回落到 `off`。
- **V1/V10**：五背景 × 双模式完成对比度、泛白、边缘和内存记录；Dawn 与 Photo 为浅色一票否决项。
- **V3/V7**：关闭实时 Material 后四级仍可区分；描边、发光、阴影和透明度约束不得越界。
- **P1-P5**：切换、稳态、Dawn 峰值、实时材质和长列表仍是未验证的设计目标，未经 Instruments 与 `Perf` 原始证据不得宣称通过。

当前状态：

| 组 | 状态 |
|---|---|
| V1–V10 | `NOT RUN` |
| F1–F8 | `NOT RUN` / 部分基线或代码证据 |
| P1–P5 | `NOT RUN` |
| A1–A3 | `NOT RUN` |

本轮未创建或修改 Swift 文件，未改动数据结构，未启动 B1；文档版本锚点为 `docs/GLASS-DESIGN.md` 和内部版本 v1.1.1。
