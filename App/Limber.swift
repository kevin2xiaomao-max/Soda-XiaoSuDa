import SwiftUI

/// Legacy simple flag wins, including during upgrades from 3601.
enum LimberStyle: String, CaseIterable {
    case lively, natural, simple
    static let key = "soda.limber.style"
    var title: String {
        switch self { case .lively: "灵动"; case .natural: "自然"; case .simple: "简约" }
    }
    static func resolve(_ raw: String, simple: Bool, reduced: Bool, saving: Bool) -> Self {
        if simple || reduced || saving { return .simple }
        return raw == Self.lively.rawValue ? .lively : .natural
    }
    var selection: Animation? {
        switch self {
        case .simple: nil
        case .natural: Motion.selection
        case .lively: .spring(response: 0.29, dampingFraction: 0.90)
        }
    }
    var panel: Animation? {
        switch self {
        case .simple: nil
        case .natural: Motion.revealDetail
        case .lively: .spring(response: 0.34, dampingFraction: 0.90)
        }
    }
    /// Local response only; never wrap an entire page or data transaction.
    var feedback: Animation? {
        self == .simple ? nil : .easeOut(duration: 0.18)
    }
    var numeric: Animation? {
        self == .simple ? nil : .easeInOut(duration: 0.24)
    }
    var detailTransition: AnyTransition {
        self == .simple ? .identity : .opacity.combined(with: .offset(y: 6))
    }
    func press(_ down: Bool) -> Animation? {
        guard self != .simple else { return nil }
        if self == .lively && !down { return .spring(response: 0.22, dampingFraction: 1) }
        return Motion.contact(down)
    }
}
private struct LimberKey: EnvironmentKey {
    static let defaultValue = LimberStyle.natural
}
extension EnvironmentValues {
    var limber: LimberStyle {
        get { self[LimberKey.self] }
        set { self[LimberKey.self] = newValue }
    }
}

// Pure gesture policy. Distances are points, velocity is in points per second.
enum LimberDrag {
    static let minimum: CGFloat = 10
    static let edge: CGFloat = 21
    static let start: CGFloat = 14
    static func rejected(dx: CGFloat, dy: CGFloat, closing: Bool) -> Bool {
        let forward = closing ? -dx : dx
        return forward < -minimum || (abs(dy) >= minimum && abs(dx) <= abs(dy) * 1.8)
    }
    static func opens(closing: Bool, dx: CGFloat, projection: CGFloat, width: CGFloat) -> Bool {
        guard width > 1 else { return closing }
        let fraction = (closing ? 1.0 : 0.0) + dx / width
        let travel = (projection - dx) / width
        let lead: CGFloat = abs(dx) > 32 ? min(0.30, max(-0.30, travel * 0.42)) : 0
        return closing ? fraction + lead >= 0.44 : fraction + lead > 0.56
    }
    static func normalized(_ speed: CGFloat, remaining: CGFloat) -> Double {
        guard abs(remaining) >= 8, speed.isFinite, remaining.isFinite else { return 0 }
        return Double(min(8, max(-4, speed / remaining)))
    }
}
extension LimberStyle {
    func settle(speed: CGFloat, remaining: CGFloat) -> Animation? {
        guard self != .simple else { return nil }
        return .interpolatingSpring(mass: 1, stiffness: 325,
            damping: self == .lively ? 32 : 35,
            initialVelocity: LimberDrag.normalized(speed, remaining: remaining))
    }
}

/// Only preview during horizontal tracking. Commit the final day on release.
struct LimberScrub: Equatable {
    var rejected = false
    var index: Int?
    mutating func track(dx: CGFloat, dy: CGFloat, x: CGFloat, width: CGFloat, count: Int) {
        guard !rejected, width.isFinite, width > 1, count > 0,
              x.isFinite, dx.isFinite, dy.isFinite else { rejected = true; return }
        if index == nil && abs(dx) <= abs(dy) * 1.8 { rejected = true; return }
        let pitch = width / CGFloat(count)
        let point = min(max(x, 0), width)
        // Stay on the current day until 12% beyond its boundary.
        if let index, abs(point - (CGFloat(index) + 0.5) * pitch) < pitch * 0.62 { return }
        index = min(count - 1, Int(point / pitch))
    }
}

/// Only the spinner is delayed. Keep the real status text and cancel action live.
struct LimberWait: View {
    @Environment(\.limber) private var style
    @State private var visible = false
    var body: some View {
        ZStack {
            if style == .simple {
                Image(systemName: "hourglass").font(.caption)
            } else if visible {
                ProgressView()
            }
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
        .task(id: style) {
            visible = false
            guard style != .simple else { return }
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            guard !Task.isCancelled else { return }
            visible = true
        }
    }
}
