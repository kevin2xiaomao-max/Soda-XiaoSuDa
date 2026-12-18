import Foundation
import SwiftUI
import UIKit

// MARK: - 一份余额

/// DeepSeek 官方 `/user/balance` 回来的一条：单位是元，三个数分开记。
/// 金额是字符串就按字符串解析（官方给的就是 "110.00"）。
struct AIWalletSnapshot: Equatable {
    var currency: String
    var total: Double
    var granted: Double
    var toppedUp: Double
    /// 官方说这个 Key 现在能不能调用（余额耗尽或账户被停时是 false）
    var available: Bool
    var fetchedAt: Date

    /// 5 元以下界面转橙；1 元以下弹一次充值提示
    static let lowThreshold: Double = 5
    static let emptyThreshold: Double = 1

    var isLow: Bool { total < Self.lowThreshold }
    var isEmpty: Bool { total < Self.emptyThreshold }

    private var symbol: String {
        switch currency.uppercased() {
        case "CNY", "RMB", "": "¥"
        case "USD": "$"
        default: currency.uppercased() + " "
        }
    }

    func amount(_ value: Double) -> String {
        symbol + String(format: "%.2f", value)
    }

    var totalText: String { amount(total) }
    var grantedText: String { amount(granted) }
    var toppedUpText: String { amount(toppedUp) }

    /// AI 页顶部那一小行：三个数并排写清，不藏着
    var lineText: String {
        "DeepSeek 余额 \(totalText) · 赠送 \(grantedText) · 充值 \(toppedUpText)"
    }

    var updatedText: String {
        let seconds = Date.now.timeIntervalSince(fetchedAt)
        if seconds < 60 { return "刚刚刷新" }
        if seconds < 3600 { return "\(Int(seconds / 60)) 分钟前刷新" }
        if Calendar.current.isDateInToday(fetchedAt) { return "今天 \(fetchedAt.clockText) 刷新" }
        return "\(fetchedAt.shortDay) \(fetchedAt.clockText) 刷新"
    }
}

// MARK: - 拉余额

enum AIWalletOutcome {
    case ready(AIWalletSnapshot)
    /// 这个接口不是 DeepSeek：没有余额可查（不是错误，界面上说一句就够）
    case unsupported(String)
    case failed(String)
}

enum AIWalletAPI {
    static let timeout: TimeInterval = 12

    /// 官方控制台（充值页在 /top_up）
    static let consoleURL = URL(string: "https://platform.deepseek.com")!
    static let topUpURL = URL(string: "https://platform.deepseek.com/top_up")!

    /// 只有 DeepSeek 官方有 /user/balance：别的服务商不问、也不显示这一行
    static func isDeepSeek(base: String) -> Bool {
        let text = base.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let host = URL(string: text)?.host?.lowercased() else { return false }
        return host == "deepseek.com" || host.hasSuffix(".deepseek.com")
    }

    /// `{接口地址的 protocol}://{host}/user/balance`：
    /// 用户把地址写成 …/v1 或 …/chat/completions 也不会把路径拼歪
    static func balanceURL(base: String) -> URL? {
        let text = base.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let root = URL(string: text),
              let scheme = root.scheme?.lowercased(),
              scheme == "https", PrivateTransport.allowed(root),
              let host = root.host
        else { return nil }
        return URL(string: "\(scheme)://\(host)/user/balance")
    }

    static func fetch(base: String, key: String) async -> AIWalletOutcome {
        let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { return .failed("还没填 API Key") }
        guard isDeepSeek(base: base) else {
            return .unsupported("余额只查 DeepSeek 官方接口；当前接口不是 api.deepseek.com，没有余额可查。")
        }
        guard let url = balanceURL(base: base) else {
            return .failed("接口地址不像一个网址，去设置页核一下")
        }

        guard await PrivateTransport.confirmKey(url, purpose: "查询账户余额") else { return .failed(SodaCopy.localOnly) }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "GET"
        // Key 只走这一个头：不拼进 URL、不写进任何日志、不落盘
        request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await PrivateTransport.session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failed("对方返回的不是 HTTP 响应")
            }
            switch http.statusCode {
            case 200..<300:
                return parse(data)
            case 401, 403:
                return .failed("Key 没被认（HTTP \(http.statusCode)），到设置页核一下")
            case 404:
                return .failed("地址上没有 /user/balance（HTTP 404）")
            case 429:
                return .failed("被限流了（HTTP 429），过一会儿再刷")
            case 500..<600:
                return .failed("DeepSeek 服务端出问题（HTTP \(http.statusCode)）")
            default:
                return .failed("请求被拒（HTTP \(http.statusCode)）")
            }
        } catch let error as URLError {
            return .failed(message(for: error))
        } catch {
            return .failed("连不上：\(error.localizedDescription)")
        }
    }

    /// `{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"110.00",…}]}`
    private static func parse(_ data: Data) -> AIWalletOutcome {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .failed("余额回了看不懂的内容")
        }
        let available = root["is_available"] as? Bool ?? true
        guard let rows = root["balance_infos"] as? [[String: Any]], !rows.isEmpty else {
            return .failed("余额里没有这个账户的数")
        }

        // 有人民币就用人民币，没有就取第一条（别的币种也不假装是人民币）
        let row = rows.first { ($0["currency"] as? String)?.uppercased() == "CNY" } ?? rows[0]

        func number(_ name: String) -> Double? {
            if let value = row[name] as? Double { return value }
            if let value = row[name] as? Int { return Double(value) }
            if let value = row[name] as? NSNumber { return value.doubleValue }
            if let text = row[name] as? String {
                return Double(text.replacingOccurrences(of: ",", with: ""))
            }
            return nil
        }

        guard let total = number("total_balance") else {
            return .failed("余额里没读出总额")
        }

        return .ready(
            AIWalletSnapshot(
                currency: row["currency"] as? String ?? "CNY",
                total: total,
                granted: number("granted_balance") ?? 0,
                toppedUp: number("topped_up_balance") ?? 0,
                available: available,
                fetchedAt: .now
            )
        )
    }

    private static func message(for error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet: "这台设备现在没网"
        case .timedOut: "查余额超时"
        case .cannotFindHost: "找不到 api.deepseek.com"
        case .cannotConnectToHost: "连不上 api.deepseek.com"
        case .secureConnectionFailed, .serverCertificateUntrusted: "https 握手没过"
        case .appTransportSecurityRequiresSecureConnection: "系统只让连 https"
        case .networkConnectionLost: "连接中途断了，再刷一次"
        default: "连不上：\(error.localizedDescription)"
        }
    }
}

// MARK: - 余额的账（一个单例，页面和设置都读它）

@MainActor
@Observable
final class AIWallet {
    static let shared = AIWallet()

    private(set) var snapshot: AIWalletSnapshot?
    /// 拉失败的原因（成功就清掉）：界面照原样写出来，不静默
    private(set) var failure: String?
    /// 这个服务商不查余额（只支持 DeepSeek 官方）
    private(set) var unsupported: String?
    private(set) var loading = false
    private(set) var lastTry: Date?

    /// 低于 1 元时弹一次充值提示；余额回到 1 元以上才重新武装
    var topUpPrompt = false

    @ObservationIgnored private var armed = true
    /// 30 秒内不重复拉：打开页面会调一次，别每按一下都发请求
    private static let quietInterval: TimeInterval = 30

    var current: AIWalletSnapshot? { snapshot }
    func invalidate() {
        snapshot = nil
        failure = nil
        unsupported = nil
        topUpPrompt = false
        lastTry = nil
    }

    func refresh(force: Bool = false) async {
        guard force, !loading else { return }
        if !force, let lastTry, Date.now.timeIntervalSince(lastTry) < Self.quietInterval { return }

        let config = AISettingsSnapshot.load()
        loading = true
        lastTry = .now
        defer { loading = false }

        guard let key = config.key,
              !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            snapshot = nil
            unsupported = nil
            failure = "还没填 API Key（设置 → AI 接入）"
            return
        }

        let outcome = await AIWalletAPI.fetch(base: config.base, key: key)
        let freshConfig = AISettingsSnapshot.load()
        guard freshConfig.base == config.base, freshConfig.key == config.key else { invalidate(); return }
        switch outcome {
        case .ready(let fresh):
            snapshot = fresh
            failure = nil
            unsupported = nil
            armIfNeeded(fresh)
        case .unsupported(let message):
            snapshot = nil
            failure = nil
            unsupported = message
        case .failed(let message):
            failure = message
            unsupported = nil
        }
    }

    /// AI 调用回来顺手刷一次：花掉的钱马上反映到顶部那行字上
    func noteUsed() {
        lastTry = nil
    }

    private func armIfNeeded(_ fresh: AIWalletSnapshot) {
        if fresh.isEmpty {
            guard armed else { return }
            armed = false
            topUpPrompt = true
        } else {
            armed = true
        }
    }
}

/// 每发完一次真 AI 请求就喊一声（四个地方调：解析、改账/问答、翻译流、文章摘要）。
/// 不阻塞调用方，失败也不打扰用户。
enum AIUsage {
    static func note() {
        Task { @MainActor in
            AIWallet.shared.noteUsed()
        }
    }
}

// MARK: - AI 页顶部那一小行

struct AIWalletLine: View {
    @State private var wallet = AIWallet.shared
    /// P2：余额默认只给遮罩，主动点一下才露数字；离开这一页又藏回去
    @State private var revealed = false

    var body: some View {
        Button {
            Haptics.tap()
            revealed.toggle()
            if revealed { Task { await wallet.refresh(force: true) } }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)

                Text(text)
                    .font(.caption2.weight(wallet.snapshot?.isEmpty == true ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 6)

                if wallet.loading {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Text("刷新")
                        .font(.caption2)
                        .foregroundStyle(Ink.tertiary)
                }
            }
            .frame(minHeight: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("点一下显示或藏起 DeepSeek 余额")
        .task { await wallet.refresh() }
        .onDisappear { revealed = false }
    }

    private var icon: String {
        if wallet.snapshot?.isEmpty == true { return "exclamationmark.triangle.fill" }
        return "creditcard"
    }

    private var text: String {
        if wallet.loading, wallet.snapshot == nil { return "正在查 DeepSeek 余额…" }
        if let snapshot = wallet.snapshot {
            guard revealed else {
                return snapshot.isEmpty ? "DeepSeek 余额 •••• · 不足 1 元（点开查看）" : "DeepSeek 余额 •••• · 点开查看"
            }
            var line = snapshot.lineText
            if snapshot.isEmpty {
                line += " · 不足 1 元"
            } else if snapshot.isLow {
                line += " · 不足 5 元"
            }
            return line
        }
        if let unsupported = wallet.unsupported { return unsupported }
        if let failure = wallet.failure { return "余额没读到：\(failure)" }
        return "正在查 DeepSeek 余额…"
    }

    private var tint: Color {
        if let snapshot = wallet.snapshot {
            return snapshot.isLow ? Warning.ink : Ink.secondary
        }
        if wallet.failure != nil { return Warning.ink }
        return Ink.tertiary
    }

    private var accessibilityText: String {
        if let snapshot = wallet.snapshot {
            guard revealed else { return "DeepSeek 余额，已隐藏，点开查看" }
            var line = "DeepSeek 余额 \(snapshot.totalText)，赠送 \(snapshot.grantedText)，充值 \(snapshot.toppedUpText)"
            if snapshot.isEmpty { line += "，不足一元，点充值" }
            else if snapshot.isLow { line += "，不足五元" }
            return line
        }
        return text
    }
}

// MARK: - 设置页「AI 接入」里的余额块

struct AIWalletCard: View {
    @Environment(\.openURL) private var openURL
    @State private var wallet = AIWallet.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label("DeepSeek 余额", systemImage: "creditcard")
                    .font(.subheadline)
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                Button {
                    Haptics.tap()
                    Task { await wallet.refresh(force: true) }
                } label: {
                    HStack(spacing: 5) {
                        if wallet.loading {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        Text("刷新")
                            .font(.footnote)
                    }
                    .foregroundStyle(Ink.secondary)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(wallet.loading)
                .accessibilityLabel("刷新 DeepSeek 余额")
            }

            // 只有真的拿到快照才摆数字：没查到、不支持查询都不画「—」或 ¥0 冒充余额
            if let snapshot = wallet.snapshot {
                HStack(alignment: .top, spacing: 0) {
                    stat("总余额", snapshot.totalText, highlight: snapshot.isLow)
                    stat("赠送", snapshot.grantedText, highlight: false)
                    stat("充值", snapshot.toppedUpText, highlight: false)
                }
            }

            Text(detail)
                .font(.caption)
                .foregroundStyle(detailTint)
                .fixedSize(horizontal: false, vertical: true)

            if wallet.snapshot == nil || (wallet.snapshot?.isLow ?? false) {
                Button {
                    Haptics.tap()
                    openURL(AIWalletAPI.topUpURL)
                } label: {
                    HStack(spacing: 4) {
                        Text("去 platform.deepseek.com 充值")
                            .font(.footnote)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Ink.secondary)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("在 platform.deepseek.com 充值")
            }
        }
        .task { await wallet.refresh() }
    }

    private func stat(_ title: String, _ value: String, highlight: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Ink.tertiary)

            Text(value)
                .font(PaperType.action)
                .monospacedDigit()
                // 低于 ¥5 用 T0 的橙色警告色（浅深各一档，不改旧 Warning 朱砂红）
                .foregroundStyle(highlight ? ThemeSemantic.warning : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(value)")
    }

    private var detail: String {
        if let snapshot = wallet.snapshot {
            var parts: [String] = [snapshot.updatedText]
            if snapshot.isEmpty {
                parts.append("不足 1 元，请尽快充值（低于 1 元提示充值）")
            } else if snapshot.isLow {
                parts.append("低于 5 元，记得充值")
            }
            if !snapshot.available {
                parts.append("这个 Key 现在不能调用")
            }
            return parts.joined(separator: " · ")
        }
        if wallet.loading { return "正在查余额…" }
        if let failure = wallet.failure { return "没读到：\(failure)" }
        if let unsupported = wallet.unsupported { return unsupported }
        return "正在查余额…"
    }

    private var detailTint: Color {
        // 低于 ¥5 转橙；拉失败用现有警告红；其余中性
        if wallet.snapshot?.isLow == true { return ThemeSemantic.warning }
        if wallet.failure != nil { return Warning.ink }
        return Ink.tertiary
    }
}
