import SwiftUI

// MARK: - 全局金额隐藏（P1：一个开关，全 App 即时同步）

/// 「藏金额」这一个开关的唯一状态，做成 `@Observable`：
/// 任何在 body 里读到它的视图都会被自动追踪，一点眼睛 / 一拨设置开关，
/// 今天页、经营页、客户簿、明细、图表、分享卡、弹层同时重画——不用等切页。
/// 值只存 `amountHidden` 这一个 UserDefaults 布尔，重启后还在。
@Observable
final class AmountPrivacyStore {
    static let shared = AmountPrivacyStore()
    /// 存进 UserDefaults 的键（旧版本就是这个键，不换）
    static let key = "amountHidden"

    private(set) var hidden: Bool

    private init() {
        hidden = UserDefaults.standard.bool(forKey: Self.key)
    }

    func set(_ value: Bool) {
        if hidden != value { hidden = value }
        // 每次都写一遍：旧版本或别的写入方改过的值，在这里对齐回磁盘
        UserDefaults.standard.set(value, forKey: Self.key)
    }

    func toggle() { set(!hidden) }

    /// 冷启动 / 回前台时再从磁盘对一次（保证「切页、侧栏、重启一致」）
    func reload() {
        let stored = UserDefaults.standard.bool(forKey: Self.key)
        if stored != hidden { hidden = stored }
    }

    /// 给 `Toggle` / 自定义 Binding 用
    var binding: Binding<Bool> {
        Binding(get: { self.hidden }, set: { self.set($0) })
    }
}

/// 「藏金额」这一个开关全 App 只读写这一处：
/// 今天页的大卡、经营页的收入卡、明细、客户欠款、图表、分享卡、锁屏 / 小组件预览都读同一个值，
/// 所以点一次眼睛，所有页面一起变；开关写进 UserDefaults，重启还在。
enum Privacy {
    static let key = AmountPrivacyStore.key
    static let mask = "••••"

    static var store: AmountPrivacyStore { .shared }

    static var isHidden: Bool { AmountPrivacyStore.shared.hidden }

    static func setHidden(_ hidden: Bool) { AmountPrivacyStore.shared.set(hidden) }

    static func toggle() { AmountPrivacyStore.shared.toggle() }

    static func reload() { AmountPrivacyStore.shared.reload() }

    /// 显示用的金额：藏起来时只给遮罩（连正负号都不露），没有明文可以闪出来
    static func money(_ value: Double, isExpense: Bool = false) -> String {
        isHidden ? mask : (isExpense ? "−" : "") + Money.text(value)
    }

    /// 已经拼好的整句（AI 结论、现金流估算、晨报、催款回执……）：
    /// 藏金额时把句子里的 ¥ 金额全部换成遮罩，其余文字原样保留。
    static func text(_ raw: String) -> String {
        isHidden ? scrub(raw) : raw
    }

    /// 提示条、回执这类「一次性文本」用它：藏起来时给 ••••，不把金额漏到小字里
    static func moneyText(_ raw: String) -> String { text(raw) }

    /// 把一段文字里的 ¥ 金额换成遮罩（不藏时原样返回）
    static func scrub(_ text: String) -> String {
        scrubbed(text, when: isHidden)
    }

    /// 按给定档位擦除金额（CSV 导出等需要在不改全局开关时显式指定）
    static func scrubbed(_ text: String, when hidden: Bool) -> String {
        guard hidden, !text.isEmpty else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return moneyPattern.stringByReplacingMatches(in: text, range: range, withTemplate: mask)
    }

    /// ¥1,280.00 / ¥320 / 320 元 —— 只认带币种标记的写法，不碰件数、天数、百分比
    private static let moneyPattern: NSRegularExpression = {
        let pattern = "[¥￥]\\s*[0-9][0-9,]*(?:\\.[0-9]+)?|[0-9][0-9,]*(?:\\.[0-9]+)?\\s*元"
        // 固定字面量，写错了编译期就该炸；这里不会走失败分支
        return try! NSRegularExpression(pattern: pattern)
    }()
}

/// 金额文本：藏起来时换成 ••••，眼睛点回去再滚回来。
/// 两个文本叠在同一个格子里上下滚动（不是整张卡重排），所以宽度不跳。
struct PrivacyAmountText: View {
    let value: Double
    var isExpense: Bool = false
    var font: Font = .body
    var weight: Font.Weight? = nil
    var muted: Bool = false
    var inkOverride: Color? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    /// 直接读全局那一份状态：@Observable 会在开关变化时让这里立刻重画
    private var hidden: Bool { Privacy.isHidden }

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
        .foregroundStyle(inkOverride ?? (muted ? Ink.secondary : Color.primary))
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
    var inkOverride: Color? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    private var hidden: Bool { Privacy.isHidden }

    private var still: Bool { reduceMotion || !quality.animates }

    var body: some View {
        Button {
            Haptics.tap()
            withAnimation(still ? Motion.fade : Motion.snappy) { Privacy.toggle() }
        } label: {
            Image(systemName: hidden ? "eye.slash" : "eye")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(inkOverride ?? Ink.secondary)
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
/// 这两张是同一份开关的实时样张，而且有**自己的隐私**：
/// 默认不显示营业额，只有主动点「看一眼」才露数，离开这一页再回来又是藏着的；全局开关打开时永远只给 ••••。
struct PrivacySurfacesPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 样张自己的开关：默认关（不显示营业额），不跟全局开关互相打开
    @AppStorage("widgetSampleRevealed") private var sampleRevealed = false

    private var hidden: Bool { Privacy.isHidden }
    /// 只要全局藏着、或样张没主动点开，就画遮罩
    private var masked: Bool { hidden || !sampleRevealed }

    private var amount: String { masked ? Privacy.mask : "¥8,400.00" }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                widget
                lock
            }
            .animation(Motion.fade, value: masked)

            Button {
                Haptics.tap()
                sampleRevealed.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: sampleRevealed ? "eye.slash" : "eye")
                        .font(.system(size: 11, weight: .semibold))
                    Text(sampleRevealed ? "收起样张金额" : "看一眼样张金额（默认不显示）")
                        .font(.caption)
                }
                .foregroundStyle(Ink.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(hidden)
            .opacity(hidden ? 0.45 : 1)
            .accessibilityLabel(sampleRevealed ? "收起样张金额" : "看一眼样张金额，默认不显示")
        }
        .onDisappear { sampleRevealed = false }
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
                Image(systemName: masked ? "eye.slash" : "eye")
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
                .contentTransition(reduceMotion ? .identity : .numericText(value: masked ? 0 : 8400))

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
        .accessibilityLabel("小组件样张，今日收款 \(masked ? "已隐藏" : Money.text(8400))")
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
                Image(systemName: masked ? "eye.slash" : "lock.fill")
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
        .accessibilityLabel("锁屏样张，收款 \(masked ? "已隐藏" : Money.text(8400))")
    }
}
