# 备份 v5：浅色「朝白兑」之前的可跑版本

第 10 轮的玻璃（`.clear` + scrim + 光晕）保持不动，只记录第 11 轮改掉的壁纸浅色口径，
想回到「深藏青在浅色下是荧光青、右下是品红」那一版，按下面换回即可。

## Wallpaper.swift — 旧的浅色提亮（按色相乘系数）

```swift
static func tonedComponents(_ startR: CGFloat, _ startG: CGFloat, _ startB: CGFloat, light: Bool) -> (CGFloat, CGFloat, CGFloat) {
    // 浅色：亮度不够时按**同一色相整体提亮**（乘系数），不是朝白里混。
    if light {
        if luminance(startR, startG, startB) >= 0.72 { return (startR, startG, startB) }
        return lifted(startR, startG, startB, target: 0.72)
    }
    // …深色分支不变
}

/// 保住色相提亮到指定亮度：纯黑无色相可保，给中性灰
private static func lifted(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, target: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
    if r + g + b < 0.03 {
        let grey = 1.055 * pow(target, 1 / 2.4) - 0.055
        return (grey, grey, grey)
    }
    var low: CGFloat = 1
    var high: CGFloat = 96
    for _ in 0..<22 {
        let k = (low + high) / 2
        if luminance(min(1, r * k), min(1, g * k), min(1, b * k)) >= target {
            high = k
        } else {
            low = k
        }
    }
    return (min(1, r * high), min(1, g * high), min(1, b * high))
}
```

`averageComponents` 里同口径：

```swift
if light {
    if luminance(average.0, average.1, average.2) < 0.72 {
        average = lifted(average.0, average.1, average.2, target: 0.72)
    }
}
```

## 第 11 轮现在的写法

```swift
if light { return softenToPaper(startR, startG, startB) }

/// 朝白里兑，兑到亮度刚过 0.80（兑到头是纯白，一定有解）
private static func softenToPaper(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
    let target: CGFloat = 0.80
    if luminance(r, g, b) >= target { return (r, g, b) }
    var low: CGFloat = 0
    var high: CGFloat = 1
    for _ in 0..<20 {
        let k = (low + high) / 2
        let rr = r + (1 - r) * k
        let gg = g + (1 - g) * k
        let bb = b + (1 - b) * k
        if luminance(rr, gg, bb) >= target { high = k } else { low = k }
    }
    let k = high
    return (r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k)
}
```
