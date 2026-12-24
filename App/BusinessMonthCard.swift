import SwiftUI

// MARK: - 经营页 V2：月份切换（第一层：首屏经营总览）
//
// 从 BusinessView 拆出来（第 34 轮）；V2 只改「表面」：不再套玻璃卡（原先是 BentoPanel），
// 直接落在页面底上——首屏只留总览卡一张玻璃卡。
// 翻月 / 回本月 / 补记脚注、命中区（44）和无障碍标签全部原样保留。

/// 月份头：上月 / 本月标题 / 下月，翻远了给一颗「本月」。
/// 翻月、回本月都由外面做，这里只负责摆和点。
struct BusinessMonthCard: View {
    let title: String
    /// 正在看的是不是当前月（不是才给「本月」）
    let isCurrentMonth: Bool
    /// 这个月补记了几笔（没有就是 nil）
    let footnote: String?
    let onShift: (Int) -> Void
    let onBackToNow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    onShift(-1)
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: Radius.control, height: Radius.control)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Ink.secondary)
                .accessibilityLabel("上个月")

                Text(title)
                    .font(PaperType.headline)
                    .monospacedDigit()
                    .accessibilityAddTraits(.isHeader)

                Button {
                    onShift(1)
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: Radius.control, height: Radius.control)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Ink.secondary)
                .accessibilityLabel("下个月")

                Spacer(minLength: 0)

                // 翻远了能一按回来：以前只能一格一格翻回本月
                if !isCurrentMonth {
                    Button {
                        onBackToNow()
                    } label: {
                        Text("本月")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 8)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(Color.primary.opacity(0.07)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.pressScale)
                    .foregroundStyle(Ink.secondary)
                    .accessibilityLabel("回到本月")
                }
            }

            if let footnote {
                Text(footnote)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum ReportPeriod: String, CaseIterable {
    case today = "今日", week = "本周", month = "本月", custom = "自定义"

    func interval(anchor: Date, first: Date, last: Date, calendar: Calendar) -> Range<Date> {
        let day = calendar.startOfDay(for: anchor)
        let start: Date
        let unit: Calendar.Component
        let count: Int
        switch self {
        case .today:
            start = day; unit = .day; count = 1
        case .week:
            start = WeekMath.monday(of: day, calendar: calendar)
            unit = .day; count = 7
        case .month:
            start = calendar.dateInterval(of: .month, for: day)?.start ?? day
            unit = .month; count = 1
        case .custom:
            start = calendar.startOfDay(for: min(first, last))
            let end = calendar.startOfDay(for: max(first, last))
            return start..<(calendar.date(byAdding: .day, value: 1, to: end) ?? end)
        }
        return start..<(calendar.date(byAdding: unit, value: count, to: start) ?? start)
    }
}

struct ReportRail: View {
    @Environment(\.limber) private var limber
    let selected: ReportPeriod
    let historical: Bool
    let pick: (ReportPeriod) -> Void
    @Namespace private var pill
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualQuality) private var quality

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                ScrollView(.horizontal, showsIndicators: false) { options }
            } else {
                options
            }
        }
        .padding(4)
        .glassCard(.light, radius: 26)
    }

    private var options: some View {
        HStack(spacing: 4) {
            ForEach(ReportPeriod.allCases, id: \.self) { item in
                let active = item == selected
                Button { pick(item) } label: {
                    Text(item == .month && historical ? "按月" : item.rawValue)
                        .font(.subheadline.weight(active ? .semibold : .medium))
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .padding(.horizontal, typeSize.isAccessibilitySize ? 14 : 2)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(active ? Brand.foreground(for: scheme) : Color.primary)
                        .background {
                            if active {
                                Capsule().fill(Brand.tint(for: scheme))
                                    .matchedGeometryEffect(id: "period", in: pill)
                            }
                        }.contentShape(Capsule())
                }
                .buttonStyle(.pressScale)
                .accessibilityAddTraits(active ? [.isSelected] : [])
            }
        }
        .animation(reduced || !quality.animates ? nil : limber.selection, value: selected)
    }
}

struct ReportDatePicker: View {
    @State var first: Date
    @State var last: Date
    let apply: (Date, Date) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SettingsDetailShell(title: "自定义日期") {
                List {
                    Section {
                        DatePicker("开始日期", selection: $first, displayedComponents: .date).settingsRow()
                        DatePicker("结束日期", selection: $last, displayedComponents: .date).settingsRow()
                        SettingsHint("统计 " + min(first, last).formatted(date: .abbreviated, time: .omitted) + " 至 " +
                            max(first, last).formatted(date: .abbreviated, time: .omitted) + "，包含首尾两天。下滑取消。")
                    }
                    Button("应用日期范围") {
                        apply(min(first, last), max(first, last))
                        dismiss()
                    }.buttonStyle(.solidCapsule).listRowBackground(Color.clear)
                }.settingsListChrome()
            }
        }
    }
}

/// 按日历日分桶。单日按三小时展示，长区间合并相邻日期，最多 31 个柱。
struct ReportBucket: Identifiable {
    let id: Date
    let last: Date
    var total = 0.0

    static func build(_ rows: [LedgerEntry], range: Range<Date>, calendar: Calendar) -> [ReportBucket] {
        let start = range.lowerBound
        let days = max(1, calendar.dateComponents([.day], from: start, to: range.upperBound).day ?? 1)
        let stride = (days + 30) / 31
        let count = days == 1 ? 8 : (days + stride - 1) / stride
        var result = (0..<count).map { index -> ReportBucket in
            if days == 1 {
                let hour = calendar.date(bySettingHour: index * 3, minute: 0, second: 0, of: start) ?? start
                return ReportBucket(id: hour, last: hour)
            }
            let a = calendar.date(byAdding: .day, value: index * stride, to: start) ?? start
            let b = calendar.date(byAdding: .day, value: min(days, (index + 1) * stride) - 1, to: start) ?? a
            return ReportBucket(id: a, last: b)
        }
        for row in rows where !row.isExpense && row.isSettled && range.contains(row.date) {
            let index = days == 1 ? calendar.component(.hour, from: row.date) / 3 :
                (calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: row.date)).day ?? 0) / stride
            if result.indices.contains(index) { result[index].total += row.amount }
        }
        return result
    }
}

struct ReportIncomeBars: View {
    let rows: [LedgerEntry]
    let range: Range<Date>
    let calendar: Calendar
    var snapshot: [ReportBucket]? = nil
    @State private var picked: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualQuality) private var quality
    @Environment(\.limber) private var limber

    private func caption(_ bucket: ReportBucket, index: Int) -> String {
        if calendar.isDate(range.lowerBound, inSameDayAs: range.upperBound.addingTimeInterval(-1)) {
            return String(format: "%02d:00 – %02d:00", index * 3, (index + 1) * 3)
        }
        let first = bucket.id.formatted(date: .abbreviated, time: .omitted)
        return bucket.last == bucket.id ? first : first + " – " + bucket.last.formatted(date: .abbreviated, time: .omitted)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("已收收入趋势").font(PaperType.headline)
            if Privacy.isHidden {
                Label("金额已隐藏", systemImage: "eye.slash").foregroundStyle(.secondary)
            } else {
                let buckets = snapshot ?? ReportBucket.build(rows, range: range, calendar: calendar)
                let peak = buckets.map(\.total).max() ?? 0
                let index = min(picked ?? (buckets.firstIndex(where: { $0.total == peak }) ?? 0), buckets.count - 1)
                if peak > 0 {
                    Text(caption(buckets[index], index: index) + "  ·  " + Privacy.money(buckets[index].total))
                        .font(PaperType.action).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                    bars(buckets, peak: peak, selected: index)
                    Text("峰值 " + Privacy.money(peak)).font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Text(caption(buckets[0], index: 0))
                        Spacer()
                        Text(caption(buckets[buckets.count - 1], index: buckets.count - 1))
                    }.font(.caption2).foregroundStyle(.secondary)
                } else {
                    Text("所选日期暂无已收收入").font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .padding(snapshot == nil ? SodaSpacing.cardPadding : 0).frame(maxWidth: .infinity, alignment: .leading)
        .background(snapshot == nil ? Paper.card : Color.clear, in: RoundedRectangle(cornerRadius: Radius.card))
        .onChange(of: range) { _, _ in picked = nil }
        .onChange(of: Privacy.isHidden) { _, hidden in if hidden { picked = nil } }
    }

    private func bars(_ buckets: [ReportBucket], peak: Double, selected: Int) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width / CGFloat(buckets.count)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(buckets.indices, id: \.self) { i in
                    Capsule()
                        .fill(i == selected ? Brand.color : Color.primary.opacity(0.32))
                        .frame(width: max(1, min(22, width * 0.66)),
                               height: max(2, 86 * CGFloat(buckets[i].total / peak)))
                        .frame(width: width, height: 90, alignment: .bottom)
                }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { value in
                guard width > 0, abs(value.translation.width) > abs(value.translation.height) * 1.3 else { return }
                let next = min(buckets.count - 1, max(0, Int(value.location.x / width)))
                if picked != next { picked = next }
            })
            .gesture(SpatialTapGesture().onEnded { value in
                guard width > 0 else { return }
                picked = min(buckets.count - 1, max(0, Int(value.location.x / width)))
            })
            .animation(reduced || !quality.animates ? nil : limber.feedback, value: selected)
            .animation(reduced || !quality.animates ? nil : limber.numeric, value: buckets.map(\.total))
        }
        .frame(height: 90)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("收入趋势")
        .accessibilityValue(Text(caption(buckets[selected], index: selected) + Privacy.money(buckets[selected].total)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: picked = min(selected + 1, buckets.count - 1)
            case .decrement: picked = max(selected - 1, 0)
            @unknown default: break
            }
        }
    }
}
