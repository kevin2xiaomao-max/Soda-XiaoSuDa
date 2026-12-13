import SwiftUI

// MARK: - 收款金额隐私（第 20 轮，借 Kites 简报）

/// 「藏金额」这一个开关全 App 只读写这一处：
/// 今天页的大卡、经营页的收入卡、锁屏 / 小组件的预览都读同一个键，
/// 所以点一次眼睛，三处一起变；开关写进 UserDefaults，重启还在。
enum Privacy {
    static let key = "amountHidden"
    static let mask = "••••"

    static var isHidden: Bool {
        UserDefaults.standard.bool(forKey: key)
    }

    static func setHidden(_ hidden: Bool) {
        UserDefaults.standard.set(hidden, forKey: key)
    }

    /// 提示条、回执这类「一次性文本」用它：藏起来时给 ••••，不把金额漏到小字里
    static func money(_ value: Double, isExpense: Bool = false) -> String {
        isHidden ? mask : Money.text(value)
    }
}

/// 金额文本：藏起来时换成 ••••，眼睛点回去再滚回来。
/// 两个文本叠在同一个格子里上下滚动（不是整张卡重排），所以宽度不跳。
struct PrivacyAmountText: View {
    let value: Double
    var isExpense: Bool = false
    var font: Font = .body
    var weight: Font.Weight? = nil
    var muted: Bool = false

    @AppStorage(Privacy.key) private var hidden = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    private var still: Bool { reduceMotion || !quality.animates }

    private var moneyText: String {
        (isExpense ? "−" : "") + Money.text(value)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Text(moneyText)
                .opacity(hidden ? 0 : 1)
                .offset(y: hidden && !still ? -13 : 0)
                .contentTransition(still ? .identity : .numericText(value: value))

            Text(Privacy.mask)
                .opacity(hidden ? 1 : 0)
                .offset(y: hidden || still ? 0 : 13)
        }
        .font(weight.map { font.weight($0) } ?? font)
        .monospacedDigit()
        .foregroundStyle(muted ? Ink.secondary : Color.primary)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .animation(still ? nil : Motion.snappy, value: hidden)
        .animation(still ? nil : Motion.spring, value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hidden ? "金额已隐藏" : moneyText)
    }
}

/// 大卡右上角的眼睛：44 的命中区，只画一颗 15pt 的小图标。
/// 点一下金额滚成 ••••，再点滚回来；开启减弱动效时只是淡变。
struct PrivacyEyeButton: View {
    @AppStorage(Privacy.key) private var hidden = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    private var still: Bool { reduceMotion || !quality.animates }

    var body: some View {
        Button {
            Haptics.tap()
            withAnimation(still ? Motion.fade : Motion.snappy) { hidden.toggle() }
        } label: {
            Image(systemName: hidden ? "eye.slash" : "eye")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Ink.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(hidden ? "显示收款金额" : "隐藏收款金额")
        .accessibilityHint("点一下把金额藏起来或放出来")
    }
}

// MARK: - 卡角折起

/// 折角的三角：直角贴在左上角，斜边带一点弧度，才像纸被折过去而不是一条直线
struct FoldTriangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY),
            control: CGPoint(
                x: rect.minX + rect.width * 0.14,
                y: rect.minY + rect.height * 0.14
            )
        )
        path.closeSubpath()
        return path
    }
}

/// 折起的卡角：纸角随拖动变大、绕左上角折起（rotation3DEffect），
/// 下面压一层阴影，卡面才有被掀起的感觉。减弱动效时不转 3D，只跟着大小淡入。
struct FoldCorner: View {
    var progress: CGFloat
    var size: CGFloat = 54

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let p = min(max(progress, 0), 1)
        let edge = max(9, size * p)

        ZStack(alignment: .topLeading) {
            // 掀起来之后卡面上留下的一道暗影
            FoldTriangleShape()
                .fill(Color.black.opacity(0.13 * p))
                .frame(width: edge, height: edge)
                .blur(radius: 4)

            FoldTriangleShape()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(uiColor: .systemBackground),
                            Color(uiColor: .tertiarySystemFill)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    FoldTriangleShape()
                        .stroke(Paper.hairline, lineWidth: 0.75)
                }
                .frame(width: edge, height: edge)
                // 折页沿左上角翻过去：角度随拖动加深，松手后停在折好的样子
                .rotation3DEffect(
                    .degrees(reduceMotion ? 0 : Double(-62 * p)),
                    axis: (x: 1, y: 0.85, z: 0),
                    anchor: .topLeading,
                    perspective: 0.6
                )
                .shadow(color: .black.opacity(0.22 * p), radius: 7 * p, x: 2, y: 3)
        }
        .frame(width: size, height: size, alignment: .topLeading)
        .opacity(p > 0.02 ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - 小组件 / 锁屏预览（设置页）

/// 这个 App 没有扩展，做不出真正的 Widget / 锁屏组件；
/// 这两张是同一份开关的实时样张：切开关、点眼睛，它们跟着一起藏。
struct PrivacySurfacesPreview: View {
    @AppStorage(Privacy.key) private var hidden = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var amount: String { hidden ? Privacy.mask : "¥8,400.00" }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            widget
            lock
        }
        .animation(Motion.fade, value: hidden)
    }

    private var widget: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Brand.color)
                Text(Soda.name)
                    .font(.caption2)
                    .foregroundStyle(Ink.secondary)
                Spacer(minLength: 4)
                Image(systemName: hidden ? "eye.slash" : "eye")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Ink.tertiary)
            }

            Spacer(minLength: 6)

            Text(amount)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(reduceMotion ? .identity : .numericText(value: hidden ? 0 : 8400))

            Text("今日收款")
                .font(.caption2)
                .foregroundStyle(Ink.secondary)
                .padding(.top, 1)

            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Paper.card)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Paper.hairline, lineWidth: 0.6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("小组件样张，今日收款 \(hidden ? "已隐藏" : Money.text(8400))")
    }

    private var lock: some View {
        VStack(spacing: 3) {
            Text("9:41")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)

            Text("3月14日 周四")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.7))

            Spacer(minLength: 2)

            HStack(spacing: 4) {
                Image(systemName: hidden ? "eye.slash" : "lock.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text("收款 \(amount)")
                    .font(.caption2.weight(.medium))
                    .monospacedDigit()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.16), in: Capsule())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 96)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(rgb: 0x24384A), Color(rgb: 0x0C1016)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("锁屏样张，收款 \(hidden ? "已隐藏" : Money.text(8400))")
    }
}
