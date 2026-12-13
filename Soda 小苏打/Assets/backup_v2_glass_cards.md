# 备份：全局玻璃改版之前（第 5 轮「玻璃卡试做版」，可跑）

改这一轮之前的可跑版本，回滚时按下面对应块换回即可（这些是本轮要动的全部位置）。

## 1. Theme.swift — paperBackground()
```swift
    func paperBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Paper.pageGradient.ignoresSafeArea())
            .scrollEdgeEffectStyle(.hard, for: .top)
            .scrollEdgeEffectHidden(true, for: .bottom)
    }
```

## 2. Theme.swift — pinnedHeader()
```swift
    func pinnedHeader() -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.top, 6)
            .padding(.bottom, 6)
            .background { PageBandBackground() }
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
```

## 3. Theme.swift — CardRowModifier.body（每行一张玻璃卡，透明玻璃替实色）
```swift
    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets(top: 10, leading: 32, bottom: 10, trailing: 32))
            .listRowSeparator(.hidden)
            .listRowBackground(
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .glassEffect(.regular, in: shape)
                    .overlay(alignment: .bottom) {
                        if !bottom {
                            Rectangle().fill(Paper.hairline.opacity(0.6))
                                .frame(height: 0.5).padding(.horizontal, 16)
                        }
                    }
                    .padding(.horizontal, 16)
            )
    }
```

## 4. Theme.swift — CardBlock 卡底
```swift
            VStack(spacing: 0) { content() }
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
```

## 5. Theme.swift — SettleGlassCapsule（玻璃胶囊，卡内玻璃）
```swift
struct SettleGlassCapsule: View {
    let text: String
    var settled: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    private var tintAmount: Double { scheme == .dark ? 0.30 : 0.45 }
    var body: some View {
        if settled {
            capsule.glassEffect(.regular, in: Capsule())
        } else {
            capsule.glassEffect(.regular.tint(Brand.color.opacity(tintAmount)).interactive(), in: Capsule())
        }
    }
    private var capsule: some View {
        Text(text)
            .font(.footnote.weight(.semibold)).monospacedDigit()
            .foregroundStyle(settled ? Ink.secondary : StatusTone.success.ink)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .animation(Motion.pill(reduceMotion), value: settled)
            .animation(Motion.pill(reduceMotion), value: text)
    }
}
```

## 6. Motion.swift — 弹簧参数（旧）
- pressAnimation = .spring(response: 0.28, dampingFraction: 0.72)
- morph = .spring(response: 0.38, dampingFraction: 0.86)

## 7. ContentView.swift — CreateMenuSheet
行卡片底是 `Paper.card` 实色 + `Paper.hairline` 描边，sheet 背景 `Paper.background`。

## 8. ProfileView.swift — 没有壁纸入口、没有展示卡

## 其它分支（更早的实色卡版本）见 backup_v1_solid_cards.md
