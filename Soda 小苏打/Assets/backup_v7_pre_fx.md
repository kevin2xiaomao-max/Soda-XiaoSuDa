# backup v7 —— 陀螺仪高光 / 预算水位 / 视觉效果三档 / 壁纸选择器 之前

第 15 轮结束时的状态。要回滚本轮（第 16 轮）改动，按下面对应的片段恢复即可。
本轮新增文件：`VisualFX.swift`（可整体删掉）。本轮改动的文件：`TodayView.swift`、`BusinessView.swift`、
`ProfileView.swift`、`Wallpaper.swift`、`Glass.swift`、`App.swift`。

---

## 1. App.swift（本轮之前）

```swift
var body: some Scene {
    WindowGroup {
        ContentView()
            .tint(.primary)
    }
    .modelContainer(for: [Customer.self, LedgerEntry.self, TodoItem.self, Memo.self, RecurringRule.self, Delivery.self])
}
```

## 2. Glass.swift —— GlassBackdrop 的降级口径（本轮之前）

```swift
@Environment(\.accessibilityReduceTransparency) private var reduceTransparency
@Environment(\.colorScheme) private var scheme

private var dark: Bool { scheme == .dark }
private var glass: Glass { .clear }
private var scrim: Color { dark ? Color.black.opacity(0.24) : Color.white.opacity(0.18) }

var body: some View {
    ZStack {
        if reduceTransparency {
            shape.fill(Paper.card)
        } else {
            shape.fill(scrim)
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .glassEffect(glass, in: shape)
        }
        // 内侧阴影 / 上沿高光 / 边缘描边（略，见 Glass.swift）
        if reduceTransparency { shape.strokeBorder(Paper.hairline, lineWidth: 0.75) }
    }
}
```

## 3. TodayView.swift —— 收款大卡 heroBlock（本轮之前，无陀螺仪高光）

```swift
private var heroBlock: some View {
    VStack(alignment: .leading, spacing: 12) {
        VStack(alignment: .leading, spacing: 6) {
            Text(isToday ? "今日收款" : "当日收款")
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)

            Text(Money.text(dayIncome))
                .font(.largeTitle.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .numericRoll(dayIncome, reduceMotion: reduceMotion)

            Text(hasAnything ? deltaText : emptyCardLine)
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)

        Rectangle().fill(Paper.hairline).frame(height: 0.5)

        HStack(alignment: .firstTextBaseline) {
            Text("当日支出").font(.subheadline).foregroundStyle(Ink.secondary)
            Spacer(minLength: 8)
            AmountText(value: dayExpense, isExpense: true)
        }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .glassCard(.strong)
}
```

## 4. BusinessView.swift —— 预算小卡（本轮之前，无水位）

```swift
private var budgetCard: some View {
    BentoStatCard(
        label: "月度预算",
        value: budget > 0 ? "\(Int((budgetRatio * 100).rounded()))%" : "未设",
        sentence: budget > 0
            ? "已用 \(Money.text(summary.expense)) / \(Money.text(budget))"
            : "设一个数，才有节奏线和超支提醒。",
        icon: "gauge.with.dots.needle.33percent",
        status: overPace
            ? StatusDescriptor(
                text: overBudget ? "超出预算" : "比节奏多",
                tone: .warning,
                icon: "exclamationmark"
            )
            : nil,
        accessory: "chevron.right"
    ) {
        showingBudget = true
    }
}
```

`budgetRatio`（已用比例，不截断）：

```swift
private var budgetRatio: Double {
    guard budget > 0 else { return 0 }
    return summary.expense / budget
}
```

## 5. Bento.swift —— BentoStatCard 的卡底（本轮之前）

```swift
.padding(.horizontal, 16)
.padding(.vertical, 14)
.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
.glassCard(strength)
```

## 6. ProfileView.swift —— 分区顺序（本轮之前）

外观 → 介绍 → 示例数据 → 清空全部数据 → 版本。「外观」分区里只有一行「壁纸」+ 一条 sectionNote。
本轮在「外观」和「介绍」之间插入「视觉效果」分区。

## 7. Wallpaper.swift —— WallpaperView（本轮之前）

- 顶部一张 `GlassCard(.strong)`：图标 + 「壁纸」+ 说明 + 浅/深分段控件。
- 中段一张高 210 的预览卡（浮一张玻璃小卡「今天 ¥1,280.00」）+ 一句「当前：浅色 · 晨光网格」。
- 然后 3 列小缩略图（`WallpaperSwatch`，六张内置网格，选中绿描边 + 勾）。
- 然后「照片」一张 PhotosPicker 大卡。
- 最后「恢复默认壁纸」玻璃胶囊 + 一行「壁纸只存在这台手机里」。
- 点缩略图**立即生效**（`store.setKind` 直接写盘），没有「确认」这一步。
- 整页 `.preferredColorScheme(editing)`；背景用 `.paperBackground()`（即 store 里已存的那张壁纸）。
- 页眉：`.pageChrome("壁纸", enabled: asPage, closeLabel: "关闭壁纸")`。

`WallpaperFill`（本轮之前）：

```swift
struct WallpaperFill: View {
    var size: CGSize
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var store = WallpaperStore.shared
    // base: store.kind(for: scheme) → 网格或照片；glow: store.kind(for: scheme).spec
}
```

## 8. 参考：第 15 轮定型的其它规则（本轮不动）

- 绿 `Brand.color` 只给图标 / 选中态 / 主按钮 / 对勾 / 标记已收；橙 `Warning.color` 只给逾期 / 超支 / 临期。
- 便当格：两列同高、间距 12、内距 16、圆角 20；大字号落整行。
- 次级文字只用 `Ink.secondary` / `Ink.tertiary`；正文对比 ≥4.5:1。
- 玻璃卡内禁玻璃叠玻璃。
