import SwiftUI

// MARK: - 币种

/// 只放六种常用的：美元、人民币、欧元、日元、港元、英镑。
/// 基准统一用人民币（接口的 base 就是 CNY，省一次换算）。
enum Currency: String, CaseIterable, Identifiable, Codable {
    case cny, usd, eur, jpy, hkd, gbp

    var id: String { rawValue }

    var code: String { rawValue.uppercased() }

    var title: String {
        switch self {
        case .cny: "人民币"
        case .usd: "美元"
        case .eur: "欧元"
        case .jpy: "日元"
        case .hkd: "港元"
        case .gbp: "英镑"
        }
    }

    /// 两个 ¥ 得分开写：人民币 CN¥、日元 JP¥，不然一行里认不出来
    var symbol: String {
        switch self {
        case .cny: "CN¥"
        case .usd: "$"
        case .eur: "€"
        case .jpy: "JP¥"
        case .hkd: "HK$"
        case .gbp: "£"
        }
    }

    var flag: String {
        switch self {
        case .cny: "🇨🇳"
        case .usd: "🇺🇸"
        case .eur: "🇪🇺"
        case .jpy: "🇯🇵"
        case .hkd: "🇭🇰"
        case .gbp: "🇬🇧"
        }
    }
}

// MARK: - 汇率（联网 + 缓存）

/// 一份汇率快照：1 人民币 = rates[X] 个 X。
struct FXQuote: Codable {
    var rates: [String: Double]
    var updatedAt: Date
}

@MainActor
@Observable
final class CurrencyStore {
    static let shared = CurrencyStore()

    private static let key = "fx.quote"
    /// 缓存放超过这么久，进页面就自动去拉一次
    private static let staleAfter: TimeInterval = 60 * 60

    private let defaults = UserDefaults.standard
    private let endpoint = URL(string: "https://open.er-api.com/v6/latest/CNY")!

    private(set) var quote: FXQuote?
    private(set) var loading = false
    /// 上次联网的结果：nil 表示没出过错
    private(set) var failure: String?
    /// 这次显示的数是从网上刚拿的，还是缓存
    private(set) var fromNetwork = false

    init() {
        load()
    }

    var updatedAt: Date? { quote?.updatedAt }

    var isStale: Bool {
        guard let updatedAt = quote?.updatedAt else { return true }
        return Date.now.timeIntervalSince(updatedAt) > Self.staleAfter
    }

    /// 1 个 base 值多少 target
    func rate(from base: Currency, to target: Currency) -> Double? {
        guard let rates = quote?.rates else { return nil }
        guard let baseRate = rates[base.code], let targetRate = rates[target.code],
              baseRate > 0 else { return nil }
        return targetRate / baseRate
    }

    func convert(_ amount: Double, from base: Currency, to target: Currency) -> Double? {
        guard let rate = rate(from: base, to: target) else { return nil }
        return amount * rate
    }

    // MARK: 拉

    func refreshIfNeeded() async {
        guard !loading else { return }
        if quote == nil || isStale {
            await refresh()
        }
    }

    func refresh() async {
        guard !loading else { return }
        loading = true
        failure = nil
        defer { loading = false }

        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 12
        request.cachePolicy = .reloadIgnoringLocalCacheData

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                failure = "服务器回了 \(http.statusCode)（\(Date.now.clockText)）"
                fromNetwork = false
                return
            }

            let payload = try JSONDecoder().decode(Payload.self, from: data)
            guard payload.result == "success", !payload.rates.isEmpty else {
                failure = "接口这次没给数（\(Date.now.clockText)）"
                fromNetwork = false
                return
            }

            // 只留我们认识的六种，别把整张表都塞进缓存
            var trimmed: [String: Double] = [:]
            for currency in Currency.allCases {
                if let value = payload.rates[currency.code], value > 0 {
                    trimmed[currency.code] = value
                }
            }
            guard trimmed.count >= 2 else {
                failure = "接口给的币种不够用（\(Date.now.clockText)）"
                fromNetwork = false
                return
            }

            let stamp = payload.timeLastUpdateUnix.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? .now
            let fresh = FXQuote(rates: trimmed, updatedAt: stamp)
            quote = fresh
            save(fresh)
            fromNetwork = true
        } catch {
            failure = Self.describe(error)
            fromNetwork = false
        }
    }

    private static func describe(_ error: Error) -> String {
        guard let urlError = error as? URLError else {
            return "这次没连上（\(Date.now.clockText)）"
        }
        switch urlError.code {
        case .notConnectedToInternet: return "手机现在没网（\(Date.now.clockText)）"
        case .timedOut: return "等太久没回（\(Date.now.clockText)）"
        case .cannotFindHost, .cannotConnectToHost: return "连不上汇率服务器（\(Date.now.clockText)）"
        default: return "这次没连上（\(Date.now.clockText)）"
        }
    }

    // MARK: 存

    private func save(_ quote: FXQuote) {
        guard let data = try? JSONEncoder().encode(quote) else { return }
        defaults.set(data, forKey: Self.key)
    }

    private func load() {
        guard let data = defaults.data(forKey: Self.key),
              let decoded = try? JSONDecoder().decode(FXQuote.self, from: data) else { return }
        quote = decoded
    }

    // MARK: 接口

    private struct Payload: Decodable {
        let result: String
        let timeLastUpdateUnix: Int?
        let rates: [String: Double]

        enum CodingKeys: String, CodingKey {
            case result
            case timeLastUpdateUnix = "time_last_update_unix"
            case rates
        }
    }
}

// MARK: - 数字排版

enum FXNumber {
    static func text(_ value: Double, currency: Currency) -> String {
        guard value.isFinite else { return "—" }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = AppLocale.zh
        formatter.groupingSeparator = ","
        formatter.groupingSize = 3
        formatter.minimumFractionDigits = currency == .jpy ? 0 : 2
        formatter.maximumFractionDigits = currency == .jpy ? 2 : 2
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}

// MARK: - 工具页

struct CurrencyTool: View {
    let onBack: () -> Void

    @State private var store = CurrencyStore.shared
    @State private var amount = "1000"
    @State private var base: Currency = .cny
    @State private var copied: String?
    @FocusState private var amountFocused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var value: Double {
        Double(amount.replacingOccurrences(of: ",", with: "")) ?? 0
    }

    var body: some View {
        ToolPage(title: "汇率换算", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    statusCard
                    inputCard
                    listCard

                    Text("汇率每分钟可能都在动，这里拿到的是接口那一刻的数，界面上写清了是什么时候的、是网上的还是本机缓存的。没网、服务器不通的时候不编数字：会明着说「这是缓存」，并把上次更新到几点标出来。换算只是给自己一个大概，结汇、付款还是以银行当时的价格为准。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .task { await store.refreshIfNeeded() }
    }

    // MARK: 状态（更新时间 / 缓存 / 失败）

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: statusIcon)
                    .font(.system(size: 16))
                    .foregroundStyle(statusTone == .warning ? Warning.color : Brand.color)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                Text(statusTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if store.loading {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Button {
                        Haptics.tap()
                        Task { await store.refresh() }
                    } label: {
                        Text("更新")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.primary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .background(Color.primary.opacity(0.08), in: Capsule(style: .continuous))
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
                            }
                            .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("现在更新汇率")
                }
            }

            if let updatedAt = store.updatedAt {
                Text("这一份数：\(updatedAt.fullDayText) \(updatedAt.clockText)")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Ink.secondary)
            }

            if let failure = store.failure {
                Text(failure + (store.quote == nil ? "" : "，下面用的是本机缓存。"))
                    .font(.caption)
                    .foregroundStyle(Warning.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if store.quote == nil, !store.loading, store.failure == nil {
                Text("还没拿到过汇率。点「更新」联网取一次。")
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light)
        .accessibilityElement(children: .combine)
    }

    private var statusIcon: String {
        if store.loading { return "arrow.triangle.2.circlepath" }
        if store.failure != nil { return "exclamationmark.triangle" }
        return store.fromNetwork ? "antenna.radiowaves.left.and.right" : "internaldrive"
    }

    private var statusTitle: String {
        if store.loading { return "正在更新…" }
        if store.failure != nil { return store.quote == nil ? "没连上" : "用的是缓存" }
        if store.quote == nil { return "还没有数据" }
        return store.fromNetwork ? "刚从网上更新" : "本机缓存"
    }

    private var statusTone: StatusTone {
        store.failure == nil ? .success : .warning
    }

    // MARK: 金额与基准币种

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(base.symbol)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .foregroundStyle(Ink.tertiary)

                TextField("0", text: $amount)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 38, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .focused($amountFocused)
                    .foregroundStyle(.primary)
                    .accessibilityLabel("要换算的金额，\(base.title)")

                if !amount.isEmpty {
                    Button {
                        Haptics.soft()
                        amount = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Ink.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清空金额")
                }
            }

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Currency.allCases) { currency in
                        Button {
                            Haptics.tap()
                            withAnimation(reduceMotion ? nil : Motion.morph) { base = currency }
                        } label: {
                            HStack(spacing: 5) {
                                Text(currency.flag)
                                    .accessibilityHidden(true)
                                Text(currency.title)
                                    .font(.footnote.weight(.semibold))
                            }
                            .foregroundStyle(base == currency ? Color.primary : Ink.secondary)
                            .padding(.horizontal, 12)
                            .frame(height: 38)
                            .background(
                                base == currency ? Color.primary.opacity(0.10) : Color.primary.opacity(0.04),
                                in: Capsule(style: .continuous)
                            )
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        base == currency ? Color.primary.opacity(0.24) : Color.primary.opacity(0.10),
                                        lineWidth: 0.75
                                    )
                            }
                            .contentShape(Capsule(style: .continuous))
                        }
                        .buttonStyle(.pressScale)
                        .accessibilityLabel("以\(currency.title)换算")
                        .accessibilityAddTraits(base == currency ? [.isSelected] : [])
                    }
                }
                .padding(.horizontal, 1)
            }
            .scrollIndicators(.hidden)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
    }

    // MARK: 结果

    private var listCard: some View {
        BentoPanel(title: "换成别的", note: "1 \(base.code) = ?") {
            let others = Currency.allCases.filter { $0 != base }
            ForEach(Array(others.enumerated()), id: \.element.id) { index, currency in
                CardLine(showsDivider: index < others.count - 1) {
                    row(currency)
                }
            }
        }
    }

    private func row(_ currency: Currency) -> some View {
        let converted = store.convert(value, from: base, to: currency)
        let unitRate = store.rate(from: base, to: currency)

        return Button {
            guard let converted else { return }
            let text = currency.symbol + FXNumber.text(converted, currency: currency)
            UIPasteboard.general.string = text
            Haptics.success()
            withAnimation(reduceMotion ? nil : Motion.morph) { copied = currency.id }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.6))
                if copied == currency.id { withAnimation(Motion.fade) { copied = nil } }
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(currency.flag)
                    .font(.body)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(currency.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)

                    Text(unitRate.map { "1 \(base.code) ≈ \(FXNumber.text($0, currency: currency))" } ?? "还没有汇率")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Ink.secondary)
                }

                Spacer(minLength: 8)

                Text(converted.map { FXNumber.text($0, currency: currency) } ?? "—")
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                Image(systemName: copied == currency.id ? "checkmark" : "doc.on.doc")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(copied == currency.id ? Brand.color : Ink.tertiary)
                    .frame(width: 18)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(converted == nil)
        .accessibilityLabel(rowLabel(currency, converted: converted))
        .accessibilityHint("点一下复制这个数")
    }

    private func rowLabel(_ currency: Currency, converted: Double?) -> String {
        guard let converted else { return "\(currency.title)，还没有汇率" }
        return "\(currency.title) \(FXNumber.text(converted, currency: currency))"
    }
}
