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
        if (current?.title == toast.title && current?.subtitle == toast.subtitle)
            || queue.contains(where: { $0.title == toast.title && $0.subtitle == toast.subtitle }) {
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

/// Visible app-only receipt. No fake system island morph, blur, or animated hit target.
struct IslandToastOverlay: View {
    @State private var center = IslandToastCenter.shared
    @Environment(\.limber) private var limber
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var visible = false

    var body: some View {
        GeometryReader { geo in
            if let toast = center.current {
                capsule(toast, maxWidth: max(1, min(340, geo.size.width - 32)))
                    .padding(.top, 4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .opacity(visible ? 1 : 0)
                    .offset(y: visible || limber == .simple ? 0 : -6)
                    .allowsHitTesting(visible)
                    .accessibilityHidden(!visible)
            }
        }
        .allowsHitTesting(center.current != nil && visible)
        .task(id: center.current?.id) { await play() }
        .accessibilityHidden(center.current == nil)
    }

    @MainActor
    private func play() async {
        guard let toast = center.current else { visible = false; return }
        visible = false
        withAnimation(limber.feedback) { visible = true }
        do { try await Task.sleep(for: .seconds(2)) } catch { return }
        guard !Task.isCancelled, center.current?.id == toast.id else { return }
        withAnimation(limber.feedback) { visible = false }
        if limber != .simple {
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
        }
        guard !Task.isCancelled, center.current?.id == toast.id else { return }
        center.finish(toast.id)
    }

    private func capsule(_ toast: IslandToast, maxWidth: CGFloat) -> some View {
        Button {
            guard center.current?.id == toast.id else { return }
            Haptics.tap()
            toast.action?()
            center.finish(toast.id)
        } label: {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: toast.icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(toast.icon.hasPrefix("exclamationmark") ? Warning.ink : Success.ink)
                    .frame(width: 26)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Privacy.moneyText(toast.title)).font(.subheadline.weight(.semibold))
                    if !toast.subtitle.isEmpty {
                        Text(Privacy.moneyText(toast.subtitle)).font(.caption).foregroundStyle(Ink.secondary)
                    }
                }
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: toast.action == nil ? "xmark" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Ink.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, SodaSpacing.cardPadding)
            .padding(.vertical, SodaSpacing.group)
            .frame(maxWidth: maxWidth, minHeight: 44)
            .paperFloat(RoundedRectangle(cornerRadius: Radius.card, style: .continuous), solid: Paper.card)
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("\(Privacy.moneyText(toast.title))，\(Privacy.moneyText(toast.subtitle))")
        .transaction { transaction in
            if Privacy.isHidden { transaction.animation = nil; transaction.disablesAnimations = true }
        }
        .accessibilityHint(toast.action == nil ? "关闭提示" : "打开对应记录")
    }
}
