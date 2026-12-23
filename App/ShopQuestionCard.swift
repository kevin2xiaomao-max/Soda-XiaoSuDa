import SwiftUI
import SwiftData
import UIKit

/// Only scalar values and chart buckets survive a read. No model crosses into the trial or the quote.
private struct ShopReadout {
    let range: Range<Date>
    let totals: Business.Summary
    let gross: Double?
    let grossHint: String
    let count: Int
    let buckets: [ReportBucket]
    let captured: Date
    var label: String {
        let a = range.lowerBound.formatted(date: .abbreviated, time: .omitted)
        let b = range.upperBound.addingTimeInterval(-1).formatted(date: .abbreviated, time: .omitted)
        return a == b ? a : a + " – " + b
    }
    var description: String {
        var text = label + "，实收 " + Money.text(totals.income) + "，支出 " + Money.text(totals.expense)
        text += "，结余 " + Money.text(totals.net)
        if let gross { text += "，估算毛利 " + Money.text(gross) + "（" + grossHint + "）" }
        return text
    }

    @MainActor static func load(container: ModelContainer, interval: Range<Date>, since: Double, now: Date) throws -> Self {
        let calendar = Calendar.current
        let db = ModelContext(container)
        db.autosaveEnabled = false
        let lower = interval.lowerBound
        let upper = min(interval.upperBound, Date(timeIntervalSinceReferenceDate: now.timeIntervalSinceReferenceDate.nextUp))
        let rows: [LedgerEntry]
        if lower < upper {
            var request = FetchDescriptor<LedgerEntry>(predicate: #Predicate<LedgerEntry> { $0.date >= lower && $0.date < upper })
            request.includePendingChanges = false
            rows = try db.fetch(request)
        } else { rows = [] }
        let totals = Business.summary(of: rows)
        let cutoff = since > 0 ? max(lower, calendar.startOfDay(for: Date(timeIntervalSince1970: since))) : lower
        let eligible = rows.filter { $0.date >= cutoff }
        let gross: Double?
        let hint: String
        if cutoff >= upper || eligible.isEmpty {
            gross = nil
            hint = "毛利统计期间暂无记录"
        } else if eligible.contains(where: { $0.isExpense && $0.category.isEmpty && $0.nature != "经营" && $0.nature != "成本" }) {
            gross = nil
            hint = "有未分类的支出，请先核对成本"
        } else {
            gross = Business.summary(of: eligible).grossProfit
            hint = (cutoff > lower ? "自" + cutoff.formatted(date: .abbreviated, time: .omitted) + "起，" : "") + "实收减成本类支出"
        }
        return Self(range: interval, totals: totals, gross: gross, grossHint: hint, count: rows.count,
                    buckets: ReportBucket.build(rows, range: interval, calendar: calendar), captured: now)
    }
}

struct ShopQuestionCard: View {
    let message: ShopQuestion
    let canQuote: Bool
    let attached: ShopQuote?
    let quote: (ShopQuote) -> Void
    let close: () -> Void
    @Environment(\.modelContext) private var db
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualQuality) private var quality
    @AppStorage("businessSinceEpoch") private var since: Double = 0
    @State private var period: ReportPeriod
    @State private var first = Date.now
    @State private var last = Date.now
    @State private var picking = false
    @State private var revision = 0
    @State private var readout: ShopReadout?
    @State private var failed = false
    @State private var simulate: Bool
    @State private var collapsed = false
    @State private var growth: Int?
    @State private var newEntry = false
    @State private var dailyDraft = TrialDraft()
    @State private var growthDraft = TrialDraft()

    init(message: ShopQuestion, canQuote: Bool, attached: ShopQuote?, quote: @escaping (ShopQuote) -> Void,
         close: @escaping () -> Void) {
        self.message = message
        self.canQuote = canQuote
        self.attached = attached
        self.quote = quote
        self.close = close
        _period = State(initialValue: message.period)
        _simulate = State(initialValue: message.kind == .estimate && message.growth == nil)
        _growth = State(initialValue: message.growth)
        if let preset = message.assumption {
            _dailyDraft = State(initialValue: TrialDraft(
                amount: String(format: "%.2f", Double(preset.dailyMinor) / 100),
                margin: String(format: "%.2f", Double(preset.marginBps) / 100),
                days: preset.days, initial: preset))
        }
    }

    private func reload() { readout = nil; failed = false; revision += 1 }
    private func apply(_ next: ReportPeriod) {
        if next == .custom { picking = true }
        else if next != period { period = next; reload() }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: SodaSpacing.module) {
            HStack {
                Button { collapsed.toggle() } label: {
                    Label(simulate ? "增收试算" : "本机查账", systemImage: collapsed ? "chevron.right" : "chevron.down")
                        .font(.headline).frame(minHeight: 44)
                }.buttonStyle(.plain)
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("移除这张卡片")
            }
            if !collapsed {
                if simulate {
                    if message.assumption != nil {
                        Text("AI 提供的可编辑假设，未读取店铺实际毛利率。").font(.caption)
                    }
                    ShopTrial(owner: message.id, canQuote: canQuote, attached: attached, quote: quote,
                              basis: nil, draft: $dailyDraft)
                    Button("返回查账") { simulate = false }.frame(minHeight: 44)
                } else {
                    review
                }
            }
        }
        .padding(.horizontal, SodaSpacing.cardPadding).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Paper.card, in: RoundedRectangle(cornerRadius: SodaRadius.cardOuter))
        .privacySensitive()
        .animation(reduced || !quality.animates ? nil : .easeOut(duration: 0.18), value: collapsed)
        .sheet(isPresented: $picking) {
            ReportDatePicker(first: first, last: last) { a, b in
                first = a; last = b; period = .custom; reload()
            }
        }
        .sheet(isPresented: $newEntry) { AddEntryView(draft: EntryDraft(date: .now)) }
        .onChange(of: since) { _, _ in reload() }
        .onChange(of: scene) { _, next in
            if next == .active && !simulate && !collapsed { reload() }
        }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave).receive(on: RunLoop.main)) { notice in
            guard let source = notice.object as? ModelContext, source.container === db.container else { return }
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in reload() }
    }

    @ViewBuilder private var review: some View {
        ReportRail(selected: period, historical: false, pick: apply)
        Group {
            if let data = readout {
                Text(data.label).font(.subheadline.bold())
                if data.range.lowerBound > data.captured {
                    Text("日期尚未到来，请换一个时间段。")
                } else if data.count == 0 {
                    Text("所选日期还没有账目。")
                    Button("记一笔") { newEntry = true }.buttonStyle(.bordered)
                } else {
                    figures(data)
                }
                if let growth, data.totals.income > 0 {
                    if growthDraft.stamp != nil {
                        ShopTrial(owner: message.id, canQuote: canQuote, attached: attached, quote: quote,
                                  basis: data.label + "实收提高 \(growth)%", draft: $growthDraft)
                    } else { Text("增量超出试算范围，请改用每日增量。") }
                }
                ViewThatFits(in: .horizontal) {
                    HStack { reviewActions(data) }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading) { reviewActions(data) }
                }
            } else if failed {
                Button("读取失败，点此重试") { reload() }.buttonStyle(.bordered)
            } else {
                ProgressView("正在读取所选日期的账目")
            }
        }
        .task(id: revision) { @MainActor in
            let token = revision
            guard readout == nil, !Privacy.isHidden else { return }
            await Task.yield()
            guard !Task.isCancelled, token == revision, readout == nil, !failed, !Privacy.isHidden else { return }
            let now = Date.now
            let range = period.interval(anchor: now, first: first, last: last, calendar: .current)
            do {
                let result = try ShopReadout.load(container: db.container, interval: range, since: since, now: now)
                guard !Task.isCancelled, token == revision, !Privacy.isHidden else { return }
                if let growth, result.totals.income > 0 {
                    let cents = (result.totals.income * 100).rounded()
                    if cents.isFinite, cents <= Double(ShopScenario.maximumMinor * 100) {
                        let next = (Int64(cents) * Int64(growth) + 50) / 100
                        let stamp = result.label + ":" + String(next)
                        if next > ShopScenario.maximumMinor { growthDraft = TrialDraft() }
                        else if growthDraft.stamp != stamp {
                            growthDraft = TrialDraft(amount: String(format: "%.2f", Double(next) / 100), stamp: stamp)
                        }
                    } else { growthDraft = TrialDraft() }
                }
                readout = result
            } catch { if !Task.isCancelled && token == revision { failed = true } }
        }
    }

    @ViewBuilder private func figures(_ data: ShopReadout) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("实收 · 不含待收").font(.caption).foregroundStyle(.secondary)
            PrivacyAmountText(value: data.totals.income, font: PaperType.number)
            Text(data.totals.net < 0 ? "本期支出高于实收" : "本期实收已覆盖支出").font(.subheadline)
        }
        VStack(spacing: 8) {
            LabeledContent("支出", value: Privacy.money(data.totals.expense))
            LabeledContent("结余", value: Privacy.money(data.totals.net))
            LabeledContent("估算毛利", value: data.gross.map { Privacy.money($0) } ?? "暂不可算")
            Text(data.grossHint).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        }.monospacedDigit()
        ReportIncomeBars(rows: [], range: data.range, calendar: .current, snapshot: data.buckets)
    }

    @ViewBuilder private func reviewActions(_ data: ShopReadout) -> some View {
        Button(growth == nil ? "试算增收" : "按每日增量试算") { simulate = true }.buttonStyle(.bordered)
        if data.count > 0 {
            let item = ShopQuote(owner: message.id, label: data.label, detail: data.description)
            Button(attached?.owner == message.id ? "更新引用" : "引用追问") { quote(item) }
                .buttonStyle(.bordered).disabled(!canQuote)
        }
        Button { reload() } label: {
            Image(systemName: "arrow.clockwise").frame(width: 44, height: 44)
        }.accessibilityLabel("重新查账")
    }
}

private struct TrialDraft {
    var amount = ""
    var margin = ""
    var days = 1
    var initial: ShopScenario? = nil
    var compare = false
    var stamp: String? = nil
}

private struct ShopTrial: View {
    let owner: UUID
    let canQuote: Bool
    let attached: ShopQuote?
    let quote: (ShopQuote) -> Void
    let basis: String?
    @Binding var draft: TrialDraft

    private var scenario: ShopScenario? {
        guard let cents = ShopScenario.hundredths(draft.amount),
              let rate = ShopScenario.hundredths(draft.margin) else { return nil }
        return ShopScenario(dailyMinor: cents, days: draft.days, marginBps: rate)
    }
    private func money(_ cents: Int64) -> String { Money.text(Double(cents) / 100) }
    private func rate(_ plan: ShopScenario) -> String { String(format: "%.2f%%", Double(plan.marginBps) / 100) }
    private func describe(_ plan: ShopScenario) -> String {
        let sales = basis == nil ? "每天增加 \(money(plan.dailyMinor)) × \(plan.days) 天" : "期间增量 \(money(plan.sales))"
        return "\(sales)，假设毛利率 \(rate(plan))，预计新增毛利 \(money(plan.gross))。未扣新增费用。"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("仅试算，不计入账本", systemImage: "function").font(.subheadline.bold())
            if let basis { Text("起算依据 · " + basis + "。增量可修改。").font(.caption).foregroundStyle(.secondary) }
            field(basis == nil ? "每日新增销售额（元）" : "期间新增销售额（元）", value: $draft.amount,
                  maximum: ShopScenario.maximumMinor, step: 10)
            if basis == nil {
                Stepper("营业天数  \(draft.days) 天", value: $draft.days, in: 1...31).frame(minHeight: 44)
            }
            field("假设毛利率（%）", value: $draft.margin, maximum: 10000, step: 1)
            if let plan = scenario {
                result(plan)
            } else {
                Text("请输入非负金额和 0–100% 的毛利率，最多两位小数，金额上限 9,999,999 元。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func field(_ title: String, value: Binding<String>, maximum: Int64, step: Double) -> some View {
        let current = Double(ShopScenario.hundredths(value.wrappedValue) ?? 0) / 100
        let limit = Double(maximum) / 100
        let high = maximum == 10000 ? 100.0 : min(limit, max(2000, (current / 1000).rounded(.up) * 1000))
        return VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline)
            TextField("输入数值", text: value)
                .keyboardType(.decimalPad).monospacedDigit().textFieldStyle(.roundedBorder)
                .frame(minHeight: 44).accessibilityLabel(Text(title))
            Slider(value: Binding(get: { min(current, high) }, set: { next in
                value.wrappedValue = String(format: "%.0f", next)
            }), in: 0...high, step: step)
                .tint(Brand.color).frame(minHeight: 44).accessibilityLabel(Text(title + "，滑动调节"))
        }
    }

    @ViewBuilder private func result(_ plan: ShopScenario) -> some View {
        LabeledContent("新增销售额", value: money(plan.sales)).monospacedDigit()
        VStack(alignment: .leading, spacing: 5) {
            Text("预计新增毛利").font(.caption).foregroundStyle(.secondary)
            PrivacyAmountText(value: Double(plan.gross) / 100, font: .title2, weight: .bold)
            Text("尚未扣除新增人力、水电等费用。").font(.caption).foregroundStyle(.secondary)
        }
        if let initial = draft.initial {
            Button(draft.compare ? "收起对比" : "对比初始方案") { draft.compare.toggle() }
                .buttonStyle(.bordered)
            if draft.compare {
                Text("A · " + describe(initial))
                Text("B · " + describe(plan))
                Text("毛利差额（B − A）" + money(plan.gross - initial.gross)).font(.headline).monospacedDigit()
            }
        } else {
            Button("保存为初始方案 A") { draft.initial = plan; draft.compare = true }.buttonStyle(.bordered)
        }
        let item = ShopQuote(owner: owner, label: "增收试算", detail: describe(plan))
        if attached?.owner == owner && attached != item {
            Text("输入栏保留了上次引用。可以更新，也可以继续用原值。").font(.caption)
        }
        Button(attached?.owner == owner ? "更新引用" : "引用追问") { quote(item) }
            .buttonStyle(.bordered).disabled(!canQuote)
    }
}
