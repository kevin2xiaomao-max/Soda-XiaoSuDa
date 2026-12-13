import SwiftUI

// MARK: - 灵动岛式提示条（第 20 轮）

/// 一条提示：左边图标、粗体标题（品牌绿）、灰色副文、右边对勾。
/// `action` 是点胶囊要做的事（跳到那笔账 / 去待办页）。
struct IslandToast: Identifiable {
    let id = UUID()
    var icon: String
    var title: String
    var subtitle: String
    var action: (() -> Void)?
}

/// 提示条的队列：一次只播一条，播完 2 秒才收缩，再换下一条。
/// 连点不会堆：同标题同副文的重复条目直接丢掉，队列最多留 3 条。
@MainActor
@Observable
final class IslandToastCenter {
    static let shared = IslandToastCenter()

    private(set) var current: IslandToast?
    private var queue: [IslandToast] = []
    private var playing = false

    func show(_ toast: IslandToast) {
        if queue.contains(where: { $0.title == toast.title && $0.subtitle == toast.subtitle }) {
            return
        }
        queue.append(toast)
        if queue.count > 3 { queue.removeFirst(queue.count - 3) }
        if !playing { pump() }
    }

    /// 播完（或点掉）当前这条：留 140ms 的空档再拉下一条
    func finish(_ id: UUID) {
        guard current?.id == id else { return }
        current = nil
        playing = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(140))
            pump()
        }
    }

    func finishCurrent() {
        guard let id = current?.id else { return }
        finish(id)
    }

    private func pump() {
        guard !playing, !queue.isEmpty else { return }
        playing = true
        current = queue.removeFirst()
    }
}

/// 点胶囊之后要去哪：ContentView 读这两个值来弹「改这一笔」或切到待办页
@MainActor
@Observable
final class IslandRouter {
    static let shared = IslandRouter()

    /// 跳去的那笔账（ContentView 收到后弹编辑页，再自己清空）
    var entry: LedgerEntry?
    /// 切到待办页的计数（每加一就切一次，不需要先归零）
    var todosAt = 0

    func open(_ entry: LedgerEntry) { self.entry = entry }
    func openTodos() { todosAt += 1 }
}

// MARK: - 覆盖层

/// 从灵动岛的位置拉伸滴落成 300×44 的白色胶囊：
/// 起始时窄、矮、微微发虚（像液体被拉出来），弹簧到满形后内容才淡入；
/// 停 2 秒，黏性收缩回原状并消失。减弱动效时不做形变，只淡入淡出。
struct IslandToastOverlay: View {
    @State private var center = IslandToastCenter.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    /// 0 = 灵动岛那一小条，1 = 摊开的胶囊
    @State private var stretch: CGFloat = 0
    /// 内容（图标、字、对勾）的透明度，比外形晚一拍
    @State private var content: Double = 0
    /// 刚开始那一层液体般的模糊
    @State private var blur: CGFloat = 4

    private var still: Bool { reduceMotion || !quality.animates }
    private var shape: Animation? {
        still ? Motion.fade : .spring(response: 0.45, dampingFraction: 0.7)
    }

    var body: some View {
        GeometryReader { geo in
            let maxWidth = min(300, geo.size.width - 32)
            VStack(spacing: 0) {
                if let toast = center.current {
                    capsule(toast, maxWidth: maxWidth)
                        .padding(.top, 4)
                        .transition(.opacity)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .allowsHitTesting(center.current != nil)
        .task(id: center.current?.id) { await play() }
        .accessibilityHidden(center.current == nil)
    }

    // MARK: 一条的时间线

    /// 钉在 `@MainActor`：下面的 `Task.sleep` 之后要改 `@State`，
    /// 不显式回到主线程就是后台线程改 SwiftUI 状态（和开屏那个崩是同一类）。
    @MainActor
    private func play() async {
        guard let toast = center.current else {
            stretch = 0
            content = 0
            blur = 0
            return
        }

        // 起始：藏在灵动岛里的一小条
        stretch = still ? 1 : 0
        content = 0
        blur = still ? 0 : 4
        Haptics.tap()

        if still {
            withAnimation(Motion.fade) { content = 1 }
        } else {
            withAnimation(shape) {
                stretch = 1
                blur = 0
            }
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(.easeOut(duration: 0.22)) { content = 1 }
        }

        // 停 2 秒
        try? await Task.sleep(for: .seconds(2))
        guard center.current?.id == toast.id else { return }

        // 黏性收缩：外形先缩回去，内容跟着收
        withAnimation(shape) {
            if !still { stretch = 0 }
            content = 0
        }
        try? await Task.sleep(for: .milliseconds(380))
        guard center.current?.id == toast.id else { return }
        withAnimation(Motion.fade) { center.finish(toast.id) }
    }

    // MARK: 胶囊

    private func capsule(_ toast: IslandToast, maxWidth: CGFloat) -> some View {
        let width = still ? maxWidth : 96 + (maxWidth - 96) * stretch
        let height = still ? 44 : 16 + 28 * stretch
        let radius = height / 2

        return Button {
            Haptics.tap()
            toast.action?()
            withAnimation(Motion.fade) { center.finishCurrent() }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Paper.card)
                    .overlay {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(Paper.hairline, lineWidth: 0.5)
                    }
                    .shadow(color: .black.opacity(0.16), radius: 12, y: 5)

                row(toast, maxWidth: maxWidth)
                    .opacity(content)
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .blur(radius: blur)
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(toast.title)，\(toast.subtitle)")
        .accessibilityHint("双击跳到对应的账目")
    }

    private func row(_ toast: IslandToast, maxWidth: CGFloat) -> some View {
        HStack(spacing: 10) {
            Image(systemName: toast.icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Brand.color)
                .frame(width: 26, height: 26)
                .background(Brand.color.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(toast.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Brand.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(toast.subtitle)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 4)

            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Brand.color)
                .frame(width: 22, height: 22)
                .background(Brand.color.opacity(0.12), in: Circle())
        }
        .padding(.horizontal, 12)
        .frame(width: maxWidth, height: 44)
    }
}
