import SwiftUI

// MARK: - 记一笔落账的庆祝（Sipwave 飞行 + Add money 成功卡）

/// 存下一笔之后播一遍的那段回执，跨视图共享（编辑器 dismiss 之后页面才露出来）：
/// 1. 整页轻微模糊 + 顶部胶囊「已记账」淡入；
/// 2. 一张账目小卡从上方弹簧落下，金额从 0 数到实际值；
/// 3. 小卡沿一条曲线飞进底栏「经营」那颗图标，收成一颗点，然后整层收起；
/// 4. 今天页的「今日收款」本来就走 numericRoll，数字自己滚过去。
///
/// 连按不排队：每次开播递增 token，旧的等待链看到号变了立刻退出。
@MainActor
@Observable
final class EntryCelebration {
    static let shared = EntryCelebration()

    enum Stage: Equatable {
        case idle
        case counting
        case flying
    }

    private(set) var stage: Stage = .idle
    private(set) var counter: Double = 0
    private(set) var amount: Double = 0
    private(set) var title: String = ""
    private(set) var target: CGPoint = .zero

    private var token = 0

    /// 底栏「经营」那颗图标在屏幕坐标里的中心。
    /// 系统 TabView 的底栏拿不到 frame，按当前机型量过的比例落点：宽 64.1%、底上 52pt。
    private static var measuredTabBarTarget: CGPoint?
    static func updateTabBarTarget(_ point: CGPoint) { measuredTabBarTarget = point }

    static var tabBarTarget: CGPoint {
        let bounds = UIScreen.main.bounds
        return measuredTabBarTarget ?? CGPoint(x: bounds.width * 0.67, y: bounds.height - 64)
    }

    func celebrate(amount: Double, title: String, target: CGPoint) {
        token += 1
        let mine = token

        self.amount = amount
        self.title = title
        self.target = target
        counter = 0
        stage = .counting

        Task { [weak self] in
            guard let self else { return }

            // 金额从 0 数到实际值（约 0.45 秒）
            let steps = 22
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(20))
                guard mine == self.token else { return }
                self.counter = amount * Double(step) / Double(steps)
            }
            guard mine == self.token else { return }
            self.counter = amount

            // 停一下，让人看清数字
            try? await Task.sleep(for: .milliseconds(430))
            guard mine == self.token else { return }
            self.stage = .flying

            // 飞行 0.55 秒 + 落点回弹
            try? await Task.sleep(for: .milliseconds(600))
            guard mine == self.token else { return }
            Haptics.success()

            withAnimation(.easeOut(duration: 0.22)) {
                self.stage = .idle
            }
        }
    }

    /// 正在播的时候被打断（比如又存了一笔）：直接收干净
    func reset() {
        token += 1
        stage = .idle
        counter = 0
    }
}

// MARK: - 覆盖层

struct EntryCelebrationOverlay: View {
    let celebration: EntryCelebration

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0
    @State private var dropped = false

    var body: some View {
        GeometryReader { geo in
            let start = CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.40)
            let target = celebration.target == .zero
                ? CGPoint(x: geo.size.width * 0.641, y: geo.size.height - 52)
                : celebration.target
            let t = reduceMotion ? 0 : progress

            ZStack {
                card
                    .position(point(start: start, target: target, t: t))
                    .offset(y: dropped || reduceMotion ? 0 : -46)
                    .scaleEffect(scale(t), anchor: .center)
                    .opacity(cardOpacity(t))
            }
        }
        .task(id: celebration.stage) {
            switch celebration.stage {
            case .idle:
                progress = 0
                dropped = false
            case .counting:
                dropped = false
                withAnimation(Motion.snappy(reduceMotion)) { dropped = true }
            case .flying:
                guard !reduceMotion else { return }
                withAnimation(Motion.snappy) { progress = 1 }
            }
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(celebration.title.isEmpty ? "记一笔" : celebration.title)
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .lineLimit(1)

            Text(Privacy.money(celebration.counter))
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minWidth: 132, alignment: .leading)
        // 飞行中的小卡也是弹层：实色底，飞过页面时字不被叶子内容干扰
        .solidPanel(radius: Radius.sheet)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("已记账 \(Privacy.money(celebration.amount))")
    }

    /// 二次贝塞尔：起点先往上拱一下，再落到底栏那颗图标，避免直线穿过内容
    private func point(start: CGPoint, target: CGPoint, t: CGFloat) -> CGPoint {
        let control = CGPoint(
            x: (start.x + target.x) / 2 + 36,
            y: min(start.y, target.y) - 110
        )
        let mt = 1 - t
        return CGPoint(
            x: mt * mt * start.x + 2 * mt * t * control.x + t * t * target.x,
            y: mt * mt * start.y + 2 * mt * t * control.y + t * t * target.y
        )
    }

    private func scale(_ t: CGFloat) -> CGFloat { 1 - 0.72 * t }

    private func cardOpacity(_ t: CGFloat) -> Double {
        guard t > 0.9 else { return 1 }
        return Double(max(0, (1 - t) / 0.1))
    }
}
