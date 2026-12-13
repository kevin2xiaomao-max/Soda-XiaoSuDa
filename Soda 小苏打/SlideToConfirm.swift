import SwiftUI

// MARK: - 滑动确认（Sipwave 式「拖到最右才动手」）

/// 墨色滑块拖到最右才认：防误点，撤销不回来的动作（覆盖账本）用它。
/// 拖到底：整条变绿、滑块换成白勾、成功震动，再回调。
/// 减弱动效时上层直接换成普通按钮，这个控件不出现。
struct SlideToConfirm: View {
    var title: String
    var onConfirm: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offset: CGFloat = 0
    @State private var completed = false

    private let knob: CGFloat = 52

    var body: some View {
        GeometryReader { geo in
            let travel = max(1, geo.size.width - knob - 8)
            let progress = min(1, offset / travel)

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.09))

                // 拖出来的墨色进程；认了以后整条变绿
                Capsule(style: .continuous)
                    .fill(completed ? Brand.color : Color.primary.opacity(0.24))
                    .frame(width: min(geo.size.width, offset + knob + 8))

                Text(completed ? "已确认" : title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(completed ? Color.white : Ink.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .padding(.leading, knob * 0.8)
                    .padding(.trailing, 8)
                    .opacity(1 - progress * 0.9)

                knobView
                    .offset(x: offset + 4)
            }
            .contentShape(Capsule(style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard !completed else { return }
                        offset = min(max(0, value.translation.width), travel)
                    }
                    .onEnded { _ in
                        guard !completed else { return }
                        if offset > travel * 0.82 {
                            finish(travel: travel)
                        } else {
                            withAnimation(Motion.snappy(reduceMotion)) { offset = 0 }
                        }
                    }
            )
        }
        .frame(height: 56)
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("向右滑动到底才会执行")
        .accessibilityAction { finish(travel: 1) }
    }

    private var knobView: some View {
        ZStack {
            Circle()
                .fill(completed ? Brand.color : Color.primary)

            Image(systemName: completed ? "checkmark" : "arrow.right")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color(uiColor: .systemBackground))
        }
        .frame(width: knob, height: knob)
    }

    private func finish(travel: CGFloat) {
        guard !completed else { return }
        Haptics.success()
        completed = true
        withAnimation(Motion.snappy(reduceMotion)) { offset = travel }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(520))
            onConfirm()
        }
    }
}

// MARK: - 恢复备份的确认卡

/// 覆盖恢复前的最后一道：一张玻璃卡压在页面上，底下是滑动确认。
/// 减弱动效时滑块换成普通墨色按钮（位移一律不做）。
struct RestoreConfirmCard: View {
    let localSummary: String
    let snapshot: BackupSnapshot
    let reduceMotion: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Warning.color)
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("覆盖并恢复？")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("这一步撤不回来")
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                }

                Spacer(minLength: 8)
            }

            // 恢复前先把「要被覆盖多少」摆清楚：两个数字都在眼前，而不是只说一句「会被替换」
            VStack(alignment: .leading, spacing: 8) {
                overwriteRow(title: "现在这份，会被覆盖", body: localSummary)
                overwriteRow(title: "备份文件里，写进来", body: snapshot.summaryLine)
            }

            Text("先导出一份会更稳；恢复失败时会整份回滚，现在这份不会变。")
                .font(.caption)
                .foregroundStyle(Ink.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            if reduceMotion {
                Button {
                    onConfirm()
                } label: {
                    Text("覆盖并恢复")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(InkSolidButtonStyle())
            } else {
                SlideToConfirm(title: "拖到最右，覆盖这份账本", onConfirm: onConfirm)
            }

            Button {
                onCancel()
            } label: {
                Text("算了，先不动")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        // 弹层统一实色：底下的备份文本不再透上来
        .solidPanel(radius: Radius.sheet)
        .accessibilityElement(children: .contain)
    }

    private func overwriteRow(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Ink.tertiary)
            Text(body)
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
