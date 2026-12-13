# 备份：玻璃卡之前的一版（实色卡）

改玻璃前（2026-12-13，第 4 轮全局可读性修复之后）的原始代码。
出问题就按下面对应块换回去：其它文件本轮没动，只需要还原下面这 6 处。

## 1. Theme.swift — Paper 页面底（无渐变）
```swift
    static let background = Color(uiColor: backgroundUIColor)
```
（没有 pageTopUIColor / pageBottomUIColor / pageGradient）

## 2. Theme.swift — paperBackground()
```swift
    func paperBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Paper.background)
            .scrollEdgeEffectStyle(.hard, for: .top)
            .scrollEdgeEffectHidden(true, for: .bottom)
    }
```

## 3. Theme.swift — Radius（没有 card）
```swift
enum Radius {
    static let base: CGFloat = 12
    /// 圆形小控件的直径（加号、设置这类圆钮）
    static let control: CGFloat = 44
}
```

## 4. Theme.swift — CardRowModifier.body（实色 + 圆角 base）
```swift
    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets(top: 10, leading: 32, bottom: 10, trailing: 32))
            .listRowSeparator(.hidden)
            .listRowBackground(
                shape
                    .fill(Paper.card)
                    .overlay(alignment: .bottom) {
                        if !bottom {
                            Rectangle()
                                .fill(Paper.hairline)
                                .frame(height: 0.5)
                                .padding(.horizontal, 16)
                        }
                    }
                    .padding(.horizontal, 16)
            )
    }
```
shape 用 `Radius.base`（12）。

## 5. Theme.swift — CardBlock 的卡底
```swift
            VStack(spacing: 0) { content() }
                .background(Paper.card)
                .clipShape(RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
```

## 6. Theme.swift — Ink.secondary（未加深一档）
浅 #5B5953 / 深 #B3B2AC。

## 7. Theme.swift — InlineActionLabel（带下划线）
```swift
            Text(text)
                .font(.caption)
                .foregroundStyle(tint)
                .underline(true, color: tint.opacity(0.55))
                .lineLimit(lineLimit)
```

## 8. Delivery.swift — DeliveryRow 行（无图标行、行高较高）
原结构：header / statusLine（胶囊 + 「说好 hh:mm」）/ items 单独一行 / addressButton / phoneButton /
feedback 单独一行，VStack spacing 5，字体 caption，两个按钮各占 44 高。
