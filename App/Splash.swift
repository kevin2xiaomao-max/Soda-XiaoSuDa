import SwiftUI

enum PaperPreferences {
    static let launchMotion = "soda.paper.launchMotion"
    static let firstAction = "soda.paper.firstAction"
}

/// 启动页与首次介绍共享字标。圆点取当前强调色，不载入图片或动画资源。
struct PaperSodaMark: View {
    let side: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: side * 0.31, style: .continuous)
                .fill(Paper.ink(for: scheme))
                .overlay(RoundedRectangle(cornerRadius: side * 0.31, style: .continuous)
                    .strokeBorder(Paper.inkLine))
            Text("S")
                .font(.system(size: side * 0.68, weight: .black, design: .rounded))
                .foregroundStyle(Paper.onInk)
                .offset(x: -side * 0.05, y: side * 0.02)
            Circle().fill(Brand.tint(for: scheme))
                .frame(width: side * 0.15, height: side * 0.15)
                .offset(x: side * 0.25, y: -side * 0.24)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

struct SplashView: View {
    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualQuality) private var quality
    @AppStorage(PaperPreferences.launchMotion) private var motion = true
    @State private var appeared = false
    @State private var finished = false

    private var animated: Bool { motion && !reduced && quality.animates }

    var body: some View {
        ZStack {
            PageBackgroundFill().ignoresSafeArea()
            VStack(spacing: 14) {
                PaperSodaMark(side: 86)
                Text(Soda.mark)
                    .font(.system(size: 48, weight: .black, design: .rounded))
                Text(Soda.markZh).font(PaperType.headline)
                    .foregroundStyle(.secondary)
            }
            .opacity(appeared || !animated ? 1 : 0.35)
            .offset(y: appeared || !animated ? 0 : 7)
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(Soda.name))
        .accessibilityHint("轻点跳过开屏")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { finish() }
        .task {
            guard !finished else { return }
            Feedback.play(.launch)
            if animated {
                withAnimation(.easeOut(duration: 0.26)) { appeared = true }
                do { try await Task.sleep(for: .milliseconds(680)) } catch { return }
            }
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func finish() {
        guard !finished else { return }
        appeared = true
        finished = true
        onFinish()
    }
}
