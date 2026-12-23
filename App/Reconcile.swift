import SwiftUI
import SwiftData
import PhotosUI
import UIKit

// MARK: - 流水里的一笔

/// 从微信 / 支付宝流水截图上认出来的一笔：哪一天、多少钱、收还是支、那一行剩下的字。
/// 只在内存里活：对账不改账本，补记才写一条真账。
struct StatementRow: Identifiable, Hashable {
    let id = UUID()
    var date: Date
    var amount: Double
    var isExpense: Bool
    var note: String
    var raw: String

    /// 「3月5日」+「14:22」（截图上有时间才带）
    var dayLine: String {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hasTime = (comps.hour ?? 0) != 0 || (comps.minute ?? 0) != 0
        return hasTime ? date.shortDay + " " + date.clockText : date.shortDay
    }
}

// MARK: - 认字之后：把行拆成日期 / 金额 / 方向

/// 流水截图 OCR 出来是一行一行的，而且日期和金额常常不在同一行
/// （微信是「3月5日 14:22」一行、「转账-来自张三」一行、「+32.00」一行）。
/// 所以按阅读顺序扫：见到日期就记下「当前是哪一天、几点」，见到金额就配上去。
enum StatementParser {
    /// 明显是汇总/说明行的词：不算一笔账
    private static let skipWords = [
        "合计", "总计", "小计", "余额", "优惠", "手续费", "服务费",
        "账单", "笔数", "统计", "结余", "立减", "抵扣", "已省", "收支"
    ]

    private static let expenseWords = [
        "支出", "付款", "支付", "消费", "转出", "提现", "缴费", "扫码", "扣款", "还款"
    ]
    private static let incomeWords = [
        "收入", "收款", "转入", "退款", "入账", "到账", "已收", "红包"
    ]

    // MARK: 主入口

    /// 一组 OCR 行 → 一笔笔流水。`now` 只用来补「截图上没写年份」的年份。
    static func rows(from lines: [String], now: Date = .now) -> [StatementRow] {
        var result: [StatementRow] = []
        var context: Date?

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            guard !skipWords.contains(where: { line.contains($0) }) else { continue }

            let dayInfo = dateAndTime(in: line, now: now)
            if let dayInfo { context = dayInfo }

            let stripped = dayInfo == nil ? line : removingDateText(from: line)
            guard let money = amount(in: stripped) else { continue }

            let date = dayInfo ?? context ?? now
            let isExpense = money.expense ?? lineDirection(line)
            let note = noteText(from: stripped)
            result.append(
                StatementRow(
                    date: date,
                    amount: money.value,
                    isExpense: isExpense,
                    note: note,
                    raw: line
                )
            )
        }
        return result
    }

    /// 截图是哪一家的：认字结果里出现「支付宝」就当支付宝，其余默认微信
    static func channel(in text: String) -> String {
        if text.contains("支付宝") { return "支付宝" }
        if text.contains("微信") { return "微信" }
        return "微信"
    }

    // MARK: 日期

    private static let fullDateRegex = try! NSRegularExpression(
        pattern: "(20\\d{2})\\s*[年\\-/.．]\\s*(\\d{1,2})\\s*[月\\-/.．]\\s*(\\d{1,2})\\s*日?",
        options: []
    )
    private static let monthDayRegex = try! NSRegularExpression(
        pattern: "(?<!\\d)(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*日?",
        options: []
    )
    private static let slashDateRegex = try! NSRegularExpression(
        pattern: "(?<![\\d:.])(\\d{1,2})\\s*[/\\-]\\s*(\\d{1,2})(?![\\d:.])",
        options: []
    )
    private static let timeRegex = try! NSRegularExpression(
        pattern: "(?<!\\d)(\\d{1,2}):(\\d{2})(?!\\d)",
        options: []
    )

    /// 这一行里的日期（有几点几分就带上）；没有日期返回 nil
    private static func dateAndTime(in line: String, now: Date) -> Date? {
        let calendar = Calendar.current
        var year: Int?
        var month: Int?
        var day: Int?

        let ns = line as NSString
        if let m = fullDateRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) {
            year = Int(ns.substring(with: m.range(at: 1)))
            month = Int(ns.substring(with: m.range(at: 2)))
            day = Int(ns.substring(with: m.range(at: 3)))
        } else if let m = monthDayRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) {
            month = Int(ns.substring(with: m.range(at: 1)))
            day = Int(ns.substring(with: m.range(at: 2)))
        } else if let m = slashDateRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) {
            month = Int(ns.substring(with: m.range(at: 1)))
            day = Int(ns.substring(with: m.range(at: 2)))
        }

        guard let month, let day, (1...12).contains(month), (1...31).contains(day) else { return nil }

        let thisYear = calendar.component(.year, from: now)
        var useYear = year ?? thisYear
        guard var date = calendar.date(from: DateComponents(year: useYear, month: month, day: day)) else { return nil }

        // 截图上没写年份：日子比今天还晚，说明是去年的流水（跨年截图）
        if year == nil, calendar.startOfDay(for: date) > calendar.startOfDay(for: now) {
            useYear -= 1
            if let earlier = calendar.date(from: DateComponents(year: useYear, month: month, day: day)) {
                date = earlier
            }
        }

        if let m = timeRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
           let hour = Int(ns.substring(with: m.range(at: 1))),
           let minute = Int(ns.substring(with: m.range(at: 2))),
           (0...23).contains(hour), (0...59).contains(minute),
           let withTime = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date) {
            date = withTime
        }

        return date
    }

    private static func removingDateText(from line: String) -> String {
        var text = line
        for regex in [fullDateRegex, monthDayRegex, slashDateRegex, timeRegex] {
            let ns = text as NSString
            text = regex.stringByReplacingMatches(
                in: text,
                range: NSRange(location: 0, length: ns.length),
                withTemplate: " "
            )
        }
        return text
    }

    // MARK: 金额

    private struct Money {
        let value: Double
        /// 带正负号才知道收还是支；没号就是 nil，交给关键词判断
        let expense: Bool?
    }

    /// 号 + 币种符号 + 数字 + 「元」：数字可以带千分位和小数
    private static let amountRegex = try! NSRegularExpression(
        pattern: "([+\\-−])?\\s*(?:[¥￥]\\s*)?([0-9][0-9,]*(?:\\.[0-9]{1,2})?)\\s*(元)?",
        options: []
    )

    /// 只认「像个金额」的数：带两位小数，或者带 ¥ / ￥ / 元。
    /// 这样「14:22」「3 笔」这类数字不会被当成钱。
    private static func amount(in line: String) -> Money? {
        let ns = line as NSString
        let whole = NSRange(location: 0, length: ns.length)

        for match in amountRegex.matches(in: line, range: whole) {
            let number = ns.substring(with: match.range(at: 2))
            let matched = ns.substring(with: match.range(at: 0))
            let hasYuan = match.range(at: 3).location != NSNotFound
            let hasMark = matched.contains("¥") || matched.contains("￥") || hasYuan

            let parts = number.split(separator: ".")
            let decimals = parts.count > 1 ? parts[1].count : 0
            guard decimals == 2 || hasMark else { continue }

            let value = Double(number.replacingOccurrences(of: ",", with: "")) ?? 0
            guard value > 0 else { continue }

            var expense: Bool?
            if match.range(at: 1).location != NSNotFound {
                let sign = ns.substring(with: match.range(at: 1))
                expense = sign == "+" ? false : true
            }
            return Money(value: value, expense: expense)
        }
        return nil
    }

    /// 「+32.00」去掉之后剩下的字就是备注
    private static func noteText(from line: String) -> String {
        let ns = line as NSString
        var text = amountRegex.stringByReplacingMatches(
            in: line,
            range: NSRange(location: 0, length: ns.length),
            withTemplate: " "
        )
        text = text.replacingOccurrences(of: "：", with: " ")
        text = text.replacingOccurrences(of: ":", with: " ")
        text = text.replacingOccurrences(of: "+", with: " ")
        text = text.replacingOccurrences(of: "-", with: " ")
        text = text.replacingOccurrences(of: "−", with: " ")
        let pieces = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return pieces.joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    /// 没有正负号时看词：支出类压过收入类
    private static func lineDirection(_ line: String) -> Bool {
        if expenseWords.contains(where: { line.contains($0) }) { return true }
        if incomeWords.contains(where: { line.contains($0) }) { return false }
        // 都对不上：小店流水多是收款，按收款摆出来，卡上还能改
        return false
    }
}

// MARK: - 同日同额对上

/// 拿流水和账本对：同一天、同一个数就当同一笔。
/// 三个结果：对上了、账本缺（流水有账本没记）、流水缺（账本记了流水里没有）。
enum ReconcileEngine {
    struct Pair: Identifiable {
        let id = UUID()
        let row: StatementRow
        let entry: LedgerEntry
        /// 收支方向对不上的那种「金额撞上了」：列出来但标一句
        let directionMismatch: Bool
    }

    struct Report {
        var pairs: [Pair] = []
        var missingInLedger: [StatementRow] = []
        var missingInStatement: [LedgerEntry] = []
        var statementTotal: Double = 0
        var ledgerTotal: Double = 0
        var firstDay: Date?
        var lastDay: Date?

        var rangeText: String {
            guard let firstDay, let lastDay else { return "还没有流水" }
            if Calendar.current.isDate(firstDay, inSameDayAs: lastDay) { return firstDay.shortDay }
            return firstDay.shortDay + " – " + lastDay.shortDay
        }
    }

    /// 容差：金额都是两位小数，差半分钱以内算同一个数
    private static let tolerance = 0.005

    static func build(rows: [StatementRow], entries: [LedgerEntry]) -> Report {
        var report = Report()
        guard !rows.isEmpty else { return report }

        let calendar = Calendar.current
        let days = rows.map { calendar.startOfDay(for: $0.date) }.sorted()
        guard let first = days.first, let last = days.last else { return report }
        report.firstDay = first
        report.lastDay = last
        report.statementTotal = rows.reduce(0) { $0 + $1.amount }

        // 只看截图这段日子里的账：时间之外的不掺和
        let inRange = entries.filter { entry in
            let day = calendar.startOfDay(for: entry.date)
            return day >= first && day <= last
        }
        report.ledgerTotal = inRange.reduce(0) { $0 + ($1.isExpense ? 0 : $1.amount) }

        var used = Set<PersistentIdentifier>()

        // 先配「同一天 + 同金额 + 同方向」，再补「同一天 + 同金额」
        for row in rows {
            let sameDay = inRange.filter { calendar.isDate($0.date, inSameDayAs: row.date) }
            let exact = sameDay.first {
                !used.contains($0.persistentModelID)
                    && abs($0.amount - row.amount) < tolerance
                    && $0.isExpense == row.isExpense
            }
            if let exact {
                used.insert(exact.persistentModelID)
                report.pairs.append(Pair(row: row, entry: exact, directionMismatch: false))
                continue
            }

            let loose = sameDay.first {
                !used.contains($0.persistentModelID) && abs($0.amount - row.amount) < tolerance
            }
            if let loose {
                used.insert(loose.persistentModelID)
                report.pairs.append(Pair(row: row, entry: loose, directionMismatch: true))
                continue
            }

            report.missingInLedger.append(row)
        }

        report.missingInStatement = inRange.filter { !used.contains($0.persistentModelID) }

        report.pairs.sort { $0.row.date > $1.row.date }
        report.missingInLedger.sort { $0.date > $1.date }
        report.missingInStatement.sort { $0.date > $1.date }
        return report
    }
}

// MARK: - 对账页

/// 小工具里的「对账匹配」：发一张流水截图 → 本地识字 → 同日同额对账 → 缺的补记进确认卡。
/// 图不上传（走 ImageText 的本机 Vision），只有补记那一刻才往账本里写一条。
struct ReconcileTool: View {
    let onBack: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: [SortDescriptor(\LedgerEntry.date, order: .reverse)]) private var entries: [LedgerEntry]

    @State private var picked: PhotosPickerItem?
    @State private var busy = false
    @State private var failure: String?
    @State private var rows: [StatementRow] = []
    @State private var channel = "微信"
    @State private var confirm: StatementRow?
    @State private var undo: UndoBanner?

    private var report: ReconcileEngine.Report {
        ReconcileEngine.build(rows: rows, entries: entries)
    }

    var body: some View {
        ToolPage(title: "对账匹配", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    sourceCard

                    if !rows.isEmpty {
                        summaryCard
                        missingInLedgerSection
                        missingInStatementSection
                        matchedSection
                    }

                    Text("只按「同一天 + 同一个数」对：同额同日就算同一笔，方向对不上的会单独标一句。补记走确认卡，确认才写进账本，写完还能撤销。截图在这台手机上认字，图不上传。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .undoInset($undo)
        .sheet(item: $confirm) { row in
            ReconcileConfirmCard(row: row, channel: channel) { entry in
                undo = UndoBanner(message: "已补记 \(Privacy.money(entry.amount))") {
                    SaveHelper.transaction(context, "撤销补记") { context.delete(entry) }
                }
                Feedback.play(.saved)
            }
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            read(item)
        }
    }

    // MARK: 发图

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("发一张微信 / 支付宝的流水截图")
                .font(PaperType.headline)

            Text("认字在本机做，认出逐笔的日期和金额，再和账本对。同一天同一个数算对上；流水里有、账本没记的，逐条补记。")
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)

            PhotosPicker(selection: $picked, matching: .images, photoLibrary: .shared()) {
                HStack(spacing: 8) {
                    Image(systemName: "text.viewfinder")
                    Text(rows.isEmpty ? "选流水截图" : "换一张截图")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                }
                .font(PaperType.action)
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .frame(maxWidth: .infinity)
                .background(Color.primary.opacity(0.06), in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75))
                .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel(rows.isEmpty ? "选流水截图" : "换一张截图")

            if busy {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在认字…")
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                }
            }

            if let failure {
                Text(failure)
                    .font(.footnote)
                    .foregroundStyle(Warning.color)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !rows.isEmpty {
                HStack(spacing: 8) {
                    StatusPill(text: "\(rows.count) 笔", tone: .neutral, icon: "checkmark")
                    Text(report.rangeText)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)

                    Spacer(minLength: 8)

                    Button("清空") {
                        Haptics.soft()
                        withAnimation(reduceMotion ? nil : Motion.spring) {
                            rows = []
                            failure = nil
                        }
                    }
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: 44)
                    .accessibilityLabel("清空这次的对账结果")
                }

                Picker("哪一家的流水", selection: $channel) {
                    Text("微信").tag("微信")
                    Text("支付宝").tag("支付宝")
                    Text("现金").tag("现金")
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("这是哪一家的流水")
                .accessibilityHint("补记时按这一家记渠道")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong, radius: Radius.card)
    }

    private func read(_ item: PhotosPickerItem) {
        busy = true
        failure = nil
        Task { @MainActor in
            defer {
                busy = false
                picked = nil
            }
            guard
                let data = try? await item.loadTransferable(type: Data.self),
                let image = UIImage(data: data)
            else {
                failure = "这张图读不出来，换一张试试。"
                return
            }

            do {
                let recognized = try await ImageText.recognize(image: image)
                let parsed = StatementParser.rows(from: recognized.lines)
                guard !parsed.isEmpty else {
                    failure = "图里没认出像流水的一笔：要能看到日期和金额（比如「3月5日」「+32.00」）。"
                    return
                }
                withAnimation(reduceMotion ? nil : Motion.spring) {
                    rows = parsed
                }
                channel = StatementParser.channel(in: recognized.joined)
                Haptics.success()
            } catch {
                failure = error.localizedDescription
            }
        }
    }

    // MARK: 概览

    private var summaryCard: some View {
        HStack(spacing: 12) {
            stat(title: "已对上", value: "\(report.pairs.count)", unit: "笔", tone: .success)
            stat(title: "账本缺", value: "\(report.missingInLedger.count)", unit: "笔", tone: report.missingInLedger.isEmpty ? .neutral : .warning)
            stat(title: "流水缺", value: "\(report.missingInStatement.count)", unit: "笔", tone: .neutral)
        }
    }

    private func stat(title: String, value: String, unit: String, tone: StatusTone) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)

                Text(unit)
                    .font(.caption2)
                    .foregroundStyle(Ink.secondary)
            }

            Rectangle()
                .fill(tone.ink.opacity(0.35))
                .frame(height: 2)
                .clipShape(Capsule())
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light, radius: Radius.card)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(value) \(unit)")
    }

    // MARK: 三段

    @ViewBuilder
    private var missingInLedgerSection: some View {
        if !report.missingInLedger.isEmpty {
            section(
                title: "账本缺",
                note: "流水里有，账本没记 · \(report.missingInLedger.count) 笔"
            ) {
                ForEach(Array(report.missingInLedger.enumerated()), id: \.element.id) { index, row in
                    CardLine(showsDivider: index < report.missingInLedger.count - 1) {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.dayLine)
                                    .font(PaperType.action)
                                    .monospacedDigit()

                                Text(row.note.isEmpty ? (row.isExpense ? "流水支出" : "流水收款") : row.note)
                                    .font(.caption)
                                    .foregroundStyle(Ink.secondary)
                                    .lineLimit(2)
                            }

                            Spacer(minLength: 8)

                            AmountText(value: row.amount, isExpense: row.isExpense, font: .subheadline, weight: .medium, muted: true)

                            Button("补记") {
                                Haptics.tap()
                                confirm = row
                            }
                            .font(.footnote.weight(.semibold))
                            .frame(minHeight: 44)
                            .padding(.horizontal, 6)
                            .accessibilityLabel("补记 \(row.dayLine) \(Privacy.money(row.amount))")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var missingInStatementSection: some View {
        if !report.missingInStatement.isEmpty {
            section(
                title: "流水缺",
                note: "账本记了，截图里没有 · \(report.missingInStatement.count) 笔"
            ) {
                ForEach(Array(report.missingInStatement.enumerated()), id: \.element.persistentModelID) { index, entry in
                    CardLine(showsDivider: index < report.missingInStatement.count - 1) {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.displayTitle)
                                    .font(PaperType.action)
                                    .lineLimit(2)

                                Text(entry.date.shortDay + " · " + entry.channel + (entry.isSettled ? "" : " · 还没收"))
                                    .font(.caption)
                                    .foregroundStyle(Ink.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 8)

                            AmountText(value: entry.amount, isExpense: entry.isExpense, font: .subheadline, weight: .medium, muted: true)

                            if entry.isReconciled {
                                StatusPill(text: "对过账", tone: .success, icon: "checkmark")
                            } else {
                                Button("标记已对账") {
                                    markReconciled(entry)
                                }
                                .font(.footnote.weight(.semibold))
                                .frame(minHeight: 44)
                                .accessibilityLabel("把「\(entry.displayTitle)」标记为已对账")
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var matchedSection: some View {
        if !report.pairs.isEmpty {
            section(
                title: "已对上",
                note: "同一天、同一个数 · \(report.pairs.count) 笔"
            ) {
                ForEach(Array(report.pairs.enumerated()), id: \.element.id) { index, pair in
                    CardLine(showsDivider: index < report.pairs.count - 1) {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(pair.entry.displayTitle)
                                    .font(PaperType.action)
                                    .lineLimit(1)

                                Text(pair.row.date.shortDay + " · " + (pair.row.note.isEmpty ? pair.entry.channel : pair.row.note))
                                    .font(.caption)
                                    .foregroundStyle(Ink.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 8)

                            AmountText(value: pair.entry.amount, isExpense: pair.entry.isExpense, font: .subheadline, weight: .medium, muted: true)

                            if pair.directionMismatch {
                                StatusPill(text: "收支不一致", tone: .warning)
                            } else {
                                StatusPill(text: "已对上", tone: .success, icon: "checkmark")
                            }
                        }
                    }
                }
            }
        }
    }

    private func section<Content: View>(
        title: String,
        note: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(PaperType.action)

                Text(note)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) { content() }
                .glassCard(.light, radius: Radius.card)
        }
    }

    // MARK: 标记已对账

    private func markReconciled(_ entry: LedgerEntry) {
        let title = entry.displayTitle
        withAnimation(reduceMotion ? nil : Motion.spring) {
            entry.isReconciled = true
        }
        guard SaveHelper.save(context, "标记已对账") else { entry.isReconciled = false; return }
        Haptics.tap()
        undo = UndoBanner(message: "已把「\(title)」标成对过账") {
            entry.isReconciled = false
            guard SaveHelper.save(context, "撤销对账标记") else { entry.isReconciled = true; return false }
            return true
        }
    }
}

// MARK: - 补记确认卡

/// 缺的那一笔摆成一张确认卡：金额、收/支、分类、客户、渠道都能改，日期按流水那一天。
/// 按「记进账本」才写，写完父页面给一条撤销回执。
struct ReconcileConfirmCard: View {
    let row: StatementRow
    let onCommit: (LedgerEntry) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Customer.name) private var customers: [Customer]

    @State private var amountText: String
    @State private var isExpense: Bool
    @State private var category: String
    @State private var note: String
    @State private var channelText: String
    @State private var customer: Customer?

    init(row: StatementRow, channel: String, onCommit: @escaping (LedgerEntry) -> Void) {
        self.row = row
        self.onCommit = onCommit
        _amountText = State(initialValue: row.amount.plainAmount)
        _isExpense = State(initialValue: row.isExpense)
        _category = State(initialValue: row.isExpense ? Categories.expense[0] : Categories.income[0])
        _note = State(initialValue: row.note.isEmpty ? "对账补记" : row.note)
        _channelText = State(initialValue: channel)
    }

    private var amountValue: Double {
        Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
    }

    private var valid: Bool { amountValue.isFinite && amountValue > 0 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("补记这一笔")
                        .font(PaperType.headline)

                    Spacer(minLength: 8)

                    Text(row.dayLine)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .monospacedDigit()
                }

                // 金额
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("¥")
                        .font(.title3)
                        .foregroundStyle(Ink.secondary)

                    TextField("0.00", text: $amountText)
                        .font(.system(size: 34, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .keyboardType(.decimalPad)
                        .accessibilityLabel("补记金额")
                }

                Picker("收还是支", selection: $isExpense) {
                    Text("收款").tag(false)
                    Text("支出").tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: isExpense) { _, expense in
                    // 换了方向，分类自动落到那一套的第一项
                    category = Categories.list(isExpense: expense)[0]
                }
                .accessibilityLabel("这一笔是收款还是支出")

                VStack(spacing: 0) {
                    Menu {
                        ForEach(Categories.list(isExpense: isExpense), id: \.self) { name in
                            Button(name) { category = name }
                        }
                    } label: {
                        menuRow(title: "分类", value: category)
                    }
                    .frame(minHeight: 44)
                    .accessibilityLabel("分类，\(category)")

                    Rectangle()
                        .fill(Paper.hairline)
                        .frame(height: 0.5)

                    Menu {
                        ForEach(ChannelOptions.all, id: \.self) { name in
                            Button(name) { channelText = name }
                        }
                    } label: {
                        menuRow(title: "渠道", value: channelText)
                    }
                    .frame(minHeight: 44)
                    .accessibilityLabel("渠道，\(channelText)")

                    if !customers.isEmpty {
                        Rectangle()
                            .fill(Paper.hairline)
                            .frame(height: 0.5)

                        Menu {
                            Button("散客") { customer = nil }
                            ForEach(customers) { person in
                                Button(person.nameLine) { customer = person }
                            }
                        } label: {
                            menuRow(title: "客户", value: customer?.nameLine ?? "散客")
                        }
                        .frame(minHeight: 44)
                        .accessibilityLabel("客户，\(customer?.nameLine ?? "散客")")
                    }

                    Rectangle()
                        .fill(Paper.hairline)
                        .frame(height: 0.5)

                    HStack(spacing: 12) {
                        Text("备注")
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                            .frame(width: 52, alignment: .leading)

                        TextField("备注", text: $note)
                            .font(.subheadline)
                            .submitLabel(.done)
                            .accessibilityLabel("备注")
                    }
                    .frame(minHeight: 44)

                    Rectangle()
                        .fill(Paper.hairline)
                        .frame(height: 0.5)

                    HStack(spacing: 12) {
                        Text("日期")
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                            .frame(width: 52, alignment: .leading)

                        Text(row.date.fullDayText + " " + row.date.clockText)
                            .font(.subheadline)
                            .monospacedDigit()

                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44)
                }

                Text("日期按截图上那一天记，改不了：对账要对的就是那一天。写进账本之后还能撤销。")
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 12) {
                    Button {
                        dismiss()
                    } label: {
                        Text("先不记")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.outlineCapsule)

                    Button {
                        commit()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.bold))
                            Text("记进账本")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.solidCapsule)
                    .disabled(!valid)
                    .opacity(valid ? 1 : 0.45)
                }
            }
            .padding(16)
            .solidPanel(radius: Radius.sheet)
            .padding(16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .tint(.primary)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.clear)
    }

    private func menuRow(title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
                .frame(width: 52, alignment: .leading)

            Text(value)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Image(systemName: "chevron.up.chevron.down")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Ink.tertiary)
        }
        .contentShape(Rectangle())
    }

    private func commit() {
        guard valid else {
            Haptics.warning()
            return
        }
        let entry = LedgerEntry(
            amount: amountValue,
            isExpense: isExpense,
            category: category,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            date: row.date,
            isSettled: true,
            customer: customer,
            channel: channelText
        )
        context.insert(entry)
        guard SaveHelper.save(context, "补记对账") else { context.delete(entry); return }
        onCommit(entry)
        dismiss()
    }
}

/// 收款渠道：账本里就这三个
private enum ChannelOptions {
    static let all = ["微信", "支付宝", "现金"]
}
