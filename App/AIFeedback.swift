import SwiftUI

// MARK: - A-4 统一状态反馈（页面层：只做展示与动作入口，不碰任何解析 / OCR / 存储链）

/// 一条轻量提醒的种类：决定图标、颜色与默认动作倾向。
enum AINoticeKind: Equatable {
    /// 未配置 / Key 无效 / 地址或模型名有问题：去设置
    case config
    /// 余额不足或低于阈值：橙色提醒（ThemeSemantic.warning）
    case balance
    /// 网络失败、超时、限流、服务端错误：重试
    case network
    /// OCR 失败：重选图片
    case ocr
    /// 其它 AI 失败：重试 / 去设置
    case failed
    /// 中性信息（已取消、提示）
    case info
    /// 完成（连接成功）
    case success

    var icon: String {
        switch self {
        case .config: "key"
        case .balance: "creditcard"
        case .network: "wifi.exclamationmark"
        case .ocr: "text.viewfinder"
        case .failed: "exclamationmark.triangle.fill"
        case .info: "info.circle"
        case .success: "checkmark.circle.fill"
        }
    }

    /// 语义色：余额 / 配置用 T0 的橙色警告色，失败用现有朱砂红，完成用品牌绿，信息用次墨色。
    /// 全部是随外观明暗变化的语义色，不在浅色 / 深色各写一套十六进制。
    var tint: Color {
        switch self {
        case .config, .balance: ThemeSemantic.warning
        case .network, .ocr, .failed: Warning.color
        case .info: Ink.secondary
        case .success: Brand.color
        }
    }

    /// 从 AI 链返回的那句人话判断问题类别。
    /// 只读字符串，不改解析 / 请求 / 存储链；认不出来就按通用失败处理。
    static func classify(_ message: String) -> AINoticeKind {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .failed }

        if text.contains("API Key") || text.contains("Key 没被认") || text.contains("还没填")
            || text.contains("没填") || text.contains("接口地址") || text.contains("模型名")
            || text.contains("没配 AI") {
            return .config
        }
        if text.contains("余额") || text.contains("402") {
            return .balance
        }
        let networkWords = [
            "没网", "网络", "连不上", "超时", "找不到", "域名", "握手", "只让连",
            "限流", "429", "服务端", "请求被拒", "中途断", "HTTP 5"
        ]
        if networkWords.contains(where: { text.contains($0) }) { return .network }
        return .failed
    }
}

/// 页面里的一条轻量提醒数据（文案 + 可选主次动作）。
struct AINotice: Identifiable, Equatable {
    enum Action: Equatable {
        case retry
        case settings
        case topUp
        case pickPhoto
        case dismiss
    }

    let id = UUID()
    var kind: AINoticeKind
    var message: String
    var detail: String? = nil
    var primary: Action? = nil
    var secondary: Action? = nil
}

/// 统一的轻量提醒条：左边一颗小图标，中间一句结论（可选一行原因），下面最多两个动作。
/// 不用弹窗、不遮挡输入栏；浅色 / 深色跟随语义色，材质不套玻璃（轻量）。
struct AIInlineNotice: View {
    let kind: AINoticeKind
    let message: String
    var detail: String? = nil
    var primaryTitle: String? = nil
    var primaryAction: (() -> Void)? = nil
    var secondaryTitle: String? = nil
    var secondaryAction: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: kind.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(kind.tint)
                    .frame(width: 18)
                    .padding(.top, 2)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    if let detail, !detail.isEmpty {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(Ink.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 0)
            }

            if primaryTitle != nil || secondaryTitle != nil {
                HStack(spacing: 8) {
                    if let primaryTitle, let primaryAction {
                        Button(action: primaryAction) {
                            Text(primaryTitle)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(kind.tint)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(kind.tint.opacity(0.14), in: Capsule(style: .continuous))
                                .overlay {
                                    Capsule(style: .continuous)
                                        .strokeBorder(kind.tint.opacity(0.28), lineWidth: 0.75)
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(primaryTitle)
                    }

                    if let secondaryTitle, let secondaryAction {
                        Button(action: secondaryAction) {
                            Text(secondaryTitle)
                                .font(.footnote)
                                .foregroundStyle(Ink.secondary)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(secondaryTitle)
                    }

                    Spacer(minLength: 0)
                }
                .padding(.leading, 28)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            kind.tint.opacity(0.10),
            in: RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                .strokeBorder(kind.tint.opacity(0.26), lineWidth: 0.75)
        }
        .accessibilityElement(children: .contain)
    }
}

enum SodaOperationPhase {
    case idle, working, succeeded, failed, cancelled
    var canStart: Bool { self != .working && self != .succeeded }
}

struct AIProcessingRow: View {
    @Environment(\.limber) private var limber
    let text: String
    let finished: [String]
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: SodaSpacing.group) {
            HStack(alignment: .center, spacing: 10) {
                LimberWait().controlSize(.small).frame(width: 22).accessibilityHidden(true)
                Text(text)
                    .font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !finished.isEmpty {
                    Button {
                        Haptics.tap()
                        withAnimation(limber.panel) { expanded.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text("\(finished.count) 步").font(.caption.weight(.medium))
                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.semibold))
                                .rotationEffect(.degrees(expanded ? 180 : 0))
                        }
                        .foregroundStyle(Ink.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("已完成 \(finished.count) 步")
                    .accessibilityValue(expanded ? "已展开" : "已收起")
                }
            }
            .frame(minHeight: 44)

            if expanded && !finished.isEmpty {
                ForEach(finished, id: \.self) { step in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Success.ink)
                            .frame(width: 22)
                            .accessibilityHidden(true)
                        Text(step).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(step + "，已完成"))
                }
                .transition(limber.detailTransition)
            }
        }
        .padding(.horizontal, SodaSpacing.actions)
        .padding(.vertical, SodaSpacing.iconText)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Paper.card, in: RoundedRectangle(cornerRadius: Radius.base))
    }
}

/// Compact AI-only voice surface. Audio level comes from the existing SpeechDictation,
/// never from a synthetic timer. Other forms keep their original MicControl.
struct AIInlineVoiceControl: View {
    let dictation: SpeechDictation
    let onToggle: () -> Void
    @Environment(\.limber) private var limber
    @Environment(\.scenePhase) private var scene
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var activeMeter: Bool {
        dictation.isListening && scene == .active && limber != .simple
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SodaSpacing.group) {
            HStack(spacing: SodaSpacing.group) {
                Button(action: onToggle) {
                    Image(systemName: dictation.isActive ? "stop.fill" : "mic.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(dictation.isActive ? Brand.foreground(for: scheme) : Color.primary)
                        .contentTransition(limber == .simple ? .identity : .symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .background(dictation.isActive ? Brand.tint(for: scheme) : Color.primary.opacity(0.07), in: Circle())
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel(dictation.isActive ? "停止语音输入" : "开始语音输入")

                Text(dictation.statusText)
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize && activeMeter {
                    HStack(spacing: 3) {
                        ForEach(0..<5, id: \.self) { index in
                            let weight = CGFloat(3 - abs(index - 2)) / 3
                            Capsule()
                                .fill(Brand.tint(for: scheme))
                                .frame(width: 3, height: 4 + 18 * CGFloat(min(1, max(0, dictation.level))) * weight)
                        }
                    }
                    .frame(height: 24)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                }
            }
            if dictation.needsSettings { SpeechSettingsButton() }
        }
        .padding(.horizontal, SodaSpacing.group)
        .padding(.vertical, SodaSpacing.iconText)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: Radius.base))
    }
}

// MARK: - 确认卡统一容器

extension View {
    /// 确认卡（改账 / 账目 / 待办）统一视觉：同一圆角、同一材质档（确认区固定实色）、
    /// 同一描边与明暗适配。确认、取消、保存逻辑仍由页面原来的代码负责。
    func aiConfirmCardSurface() -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .themeSurface(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous),
                role: .normalCard, material: .solid
            )
    }
}
