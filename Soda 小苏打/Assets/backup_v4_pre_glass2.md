# 备份 v4：液态玻璃加强 + 便当格 之前的可跑版本

回滚按小节换回即可。此版之前的状态 = 「玻璃卡 .regular 无色玻璃 + 12 张等大卡」。

## 1. Glass.swift — GlassBackdrop 的玻璃与边缘

```swift
/// 定版：无色 tint，折射与亮度全部交还给系统原生玻璃
private var glass: Glass { .regular }

var body: some View {
    ZStack {
        if reduceTransparency {
            shape.fill(Paper.card)
        } else {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .glassEffect(glass, in: shape)
        }
        // 内侧阴影
        shape.fill(LinearGradient(colors: [.clear, Color.black.opacity(dark ? 0.20 : 0.045)],
                                  startPoint: .center, endPoint: .bottom))
        if !reduceTransparency {
            shape.fill(LinearGradient(
                colors: [Color.white.opacity(strength == .strong ? 0.34 : 0.22), Color.white.opacity(0.005)],
                startPoint: .topLeading, endPoint: .center))
            shape.strokeBorder(LinearGradient(stops: [
                .init(color: .white.opacity(edgeTopLeading), location: 0),
                .init(color: .white.opacity(edgeMiddle), location: 0.55),
                .init(color: .white.opacity(edgeBottomTrailing), location: 1)
            ], startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: strength == .strong ? 1 : 0.8)
        }
        if reduceTransparency { shape.strokeBorder(Paper.hairline, lineWidth: 0.75) }
    }
}

private var edgeTopLeading: Double { if dark { return strength == .strong ? 0.72 : 0.52 }; return strength == .strong ? 0.98 : 0.78 }
private var edgeMiddle: Double { dark ? 0.12 : 0.22 }
private var edgeBottomTrailing: Double { if dark { return strength == .strong ? 0.24 : 0.14 }; return strength == .strong ? 0.38 : 0.26 }
```

## 2. Wallpaper.swift — 网格色板（没有 glows / sheen 字段）

```swift
struct WallpaperSpec {
    let top: UInt32
    let bottom: UInt32
    let cells: [UInt32]
    var points: [SIMD2<Float>] { [...] }
}

static let dawn = WallpaperSpec(top: 0xF5F7FA, bottom: 0xF5F7FA, cells: [
    0xF5F7FA, 0xFAEEE2, 0xFFD9B8,
    0xEFF5F4, 0xF5F7FA, 0xD6E4F5,
    0xC8E6D5, 0xDCEEDC, 0xE3EDF7
])

static let navy = WallpaperSpec(top: 0x141B2A, bottom: 0x141B2A, cells: [
    0x1A2540, 0x172033, 0x141B2A,
    0x161F2E, 0x161C2A, 0x161B2B,
    0x141B2A, 0x191D2D, 0x221E33
])

static let aurora = WallpaperSpec(top: 0x0B1120, bottom: 0x0B1120, cells: [
    0x0B1B30, 0x0C1E32, 0x101A2C,
    0x0C1C2F, 0x0E1A2C, 0x0F1929,
    0x0B1120, 0x121B2E, 0x2E2547
])
```

WallpaperBackground 的光晕（单一径向白雾）：

```swift
RadialGradient(
    colors: [Color.white.opacity(light ? 0.06 : 0.045), Color.clear],
    center: .init(x: 0.5, y: -0.05),
    startRadius: 0,
    endRadius: size.height * 0.62
)
.blendMode(.plusLighter)
```

WallpaperPreview 里同一道光晕是 `Color.white.opacity(light ? 0.08 : 0.07)`。

PageBandBackground 顶部的白光补丁：`Color.white.opacity(scheme == .dark ? 0.03 : 0.05)`。

## 3. Theme.swift — 文字层次与圆角

```swift
static let tertiary = Color(uiColor: UIColor { trait in
    trait.userInterfaceStyle == .dark
        ? UIColor(red: 0xA9/255, green: 0xA8/255, blue: 0xA2/255, alpha: 1)   // #A9A8A2
        : UIColor(red: 0x6E/255, green: 0x6C/255, blue: 0x66/255, alpha: 1)   // #6E6C66
})

enum Radius {
    static let base: CGFloat = 12
    static let card: CGFloat = 20
    static let control: CGFloat = 44
}

struct CardBlock<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: () -> Content
    // 卡底固定 .strong
    VStack(spacing: 0) { content() }.glassCard(.strong)
}
```

各页卡片间距当时：`.listSectionSpacing(16)`（8 处）、BusinessView `LazyVStack(spacing: 22)`、GuideView/WallpaperView `VStack(spacing: 16)`。

## 4. BusinessView.swift — 改之前的卡片划分

- `monthBlock`（一张 `.strong` 卡）：月份左右箭头 + 本月 + 收入行 + 支出行
- `profitBlock`（一张 `.strong` 卡）：毛利大数字 + 收入−成本 + 经营净额 + 经营费用 + 启用/撤销口径 + 「口径说明 ›」折叠全文
- `budgetBlock` / `reconciliationBlock` / `recurringBlock` / `detailBlock` / `customerBlock`
- 排列：`LazyVStack(alignment: .leading, spacing: 22)`

## 5. BackupFile.swift — 恢复分区（改之前的行）

```swift
Section {
    Button("从文件导入…") { showingImporter = true }
        .foregroundStyle(.primary)
        .cardRow(top: true, bottom: exportedURL == nil && note == nil)

    if exportedURL != nil {
        Button("用刚导出的文件恢复") { restoreExportedFile() }
            .foregroundStyle(.primary)
            .cardRow(bottom: note == nil)
    }

    if let note {
        Text(note).font(.footnote).foregroundStyle(Ink.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .cardRow(bottom: true)
    }

    Text("导入会先问一句，确认后才覆盖现在这份账本；文件读不出来时，现有数据一点都不会动。")
        .sectionNote()
} header: { Text("恢复").pinnedHeader() }
```
（没有 `contentMargins` 的底部留白，最后一行贴在 sheet 底边被裁掉。）
