# 备份：全局 Liquid Glass 定版之前（第 5 轮玻璃试做版，可跑）

本轮（第 6 轮「全局玻璃定版」）动手前的可跑版本。回滚时按块换回即可。

## 1. Wallpaper.swift — 旧的 6 张内置渐变

```swift
enum WallpaperKind: String, CaseIterable, Identifiable, Hashable {
    case sage, sand, mist, dusk, inkGreen, black, photo
    var title: String {
        switch self {
        case .sage: "鼠尾草绿"; case .sand: "暖沙"; case .mist: "雾蓝"
        case .dusk: "暮紫"; case .inkGreen: "深墨绿"; case .black: "纯黑"; case .photo: "照片"
        }
    }
    var stops: (top: UInt32, bottom: UInt32)? {
        switch self {
        case .sage: (0xF2F5EF, 0xE4EBDD)
        case .sand: (0xF7F1E7, 0xE9DCC6)
        case .mist: (0xEEF3F7, 0xDCE7F0)
        case .dusk: (0xF3EFF6, 0xE2D9EE)
        case .inkGreen: (0x0B0F0D, 0x12211A)
        case .black: (0x000000, 0x0A0A0A)
        case .photo: nil
        }
    }
    static let gradients: [WallpaperKind] = [.sage, .sand, .mist, .dusk, .inkGreen, .black]
}
```
- 默认：浅色 `.sage`、深色 `.inkGreen`；`isDefault` 判断 `lightKind == .sage && darkKind == .inkGreen`。
- 渲染：`WallpaperBackground.base` 用 LinearGradient（上下两端）+ `glow`（顶部白/绿 RadialGradient）。
- 标题底：`bandColor` 用 stops 按 t 插值再 mix 白/黑（light 阈值 0.88 / dark 0.12），照片用平均色 + 罩子 0.80 / 0.72。
- 照片：缩到 1000pt、CIGaussianBlur 26、白色 0.80 / 黑色 0.72 罩子。
- 设置页文案：`Text("浅色和深色可以各设一张：6 张内置渐变，或从相册选照片（自动模糊 + 加罩子）。只存本机。")`。

## 2. Glass.swift — GlassBackdrop 带品牌色 tint

```swift
    private var glass: Glass {
        switch strength {
        case .strong:
            return .regular.tint(Brand.color.opacity(dark ? 0.14 : 0.08))
        case .light:
            return .regular
        }
    }
```
- 边缘高光：`LinearGradient(colors: [white 0.55/0.85, white 0.08/0.18, white 0.22/0.34], startPoint: .topLeading, endPoint: .bottomTrailing)`。
- 没有 `showsTopEdge/showsBottomEdge`，列表每行的描边在行与行之间也画。

## 3. Sidebar.swift — 实色面板 + 半透明胶囊

```swift
private enum SidebarPalette {
    static let panel = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0x0B/255, green: 0x0B/255, blue: 0x0D/255, alpha: 1)
            : .white
    })
    static let line = Paper.hairline
    static let pill = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(white: 1, alpha: 0.10)
            : UIColor(white: 0, alpha: 0.05)
    })
}
...
.background(SidebarPalette.panel.ignoresSafeArea())
```

## 4. ContentView.swift — 内容区缩小时垫的是纸色

```swift
            // 内容区缩小后上下会露出缝：垫一层同色纸，缝就看不出来了
            Paper.background.ignoresSafeArea()
```

## 5. PageHeader.swift — 标题行实色底

```swift
        .background(Paper.background.ignoresSafeArea(edges: .top))
```

## 6. 其它

- Theme.swift：`RoundIconLabel` 直接 `.glassEffect(.regular.interactive(), in: Circle())`；`PageBandBackground` 是 `private`；`CardRowModifier` 的 `GlassBackdrop(shape: shape, strength: strength)` 不带边缘开关。
- Settings 展示卡已存在（`ShowcaseGlassCard`），按钮实色。
- 回滚参考：更早的实色卡版本见 `backup_v1_solid_cards.md`；第 5 轮玻璃试做见 `backup_v2_glass_cards.md`。
