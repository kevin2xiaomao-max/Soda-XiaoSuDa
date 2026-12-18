import SwiftUI

// MARK: - 节日

struct Festival: Identifiable, Hashable {
    let name: String
    let date: Date
    /// 还有几天：0 就是今天
    let daysLeft: Int

    var id: String { name }

    var dayText: String {
        if daysLeft == 0 { return "就是今天" }
        if daysLeft == 1 { return "就是明天" }
        return "还有 \(daysLeft) 天"
    }

    var icon: String {
        switch name {
        case "春节": "house"
        case "中秋": "moon.stars"
        case "国庆": "flag"
        default: "party.popper"
        }
    }
}

enum FestivalMath {
    /// 春节、中秋按农历算，国庆按公历；往后扫一年就一定能凑齐三个
    static func upcoming(from now: Date = .now, limit: Int = 400) -> [Festival] {
        let gregorian = Calendar.current
        var lunar = Calendar(identifier: .chinese)
        lunar.timeZone = .current

        let today = gregorian.startOfDay(for: now)
        var found: [String: Date] = [:]

        for offset in 0...limit {
            guard let date = gregorian.date(byAdding: .day, value: offset, to: today) else { break }

            if found["春节"] == nil || found["中秋"] == nil {
                let comps = lunar.dateComponents([.month, .day], from: date)
                if comps.isLeapMonth != true {
                    if comps.month == 1, comps.day == 1, found["春节"] == nil {
                        found["春节"] = date
                    }
                    if comps.month == 8, comps.day == 15, found["中秋"] == nil {
                        found["中秋"] = date
                    }
                }
            }

            if found["国庆"] == nil {
                let comps = gregorian.dateComponents([.month, .day], from: date)
                if comps.month == 10, comps.day == 1 {
                    found["国庆"] = date
                }
            }

            if found.count == 3 { break }
        }

        return found
            .map { name, date in
                Festival(name: name, date: date, daysLeft: -date.overdueDays)
            }
            .sorted { $0.date < $1.date }
    }
}

// MARK: - 工具页

struct FestivalTool: View {
    let onBack: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var festivals: [Festival] = []

    var body: some View {
        ToolPage(title: "节日倒计时", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    if let first = festivals.first {
                        heroCard(first)
                    }

                    BentoPanel(title: "三个大节", note: festivals.isEmpty ? nil : "\(festivals.count) 个") {
                        if festivals.isEmpty {
                            CardLine(showsDivider: false) {
                                HStack(spacing: 10) {
                                    ProgressView()
                                    Text("正在按农历算日子…")
                                        .font(.subheadline)
                                        .foregroundStyle(Ink.secondary)
                                }
                            }
                        } else {
                            ForEach(Array(festivals.enumerated()), id: \.element.id) { index, festival in
                                CardLine(showsDivider: index < festivals.count - 1) {
                                    row(festival)
                                }
                            }
                        }
                    }

                    Text("春节、中秋按农历算（系统农历，自动避开闰月），国庆按公历 10 月 1 日。只算最近一次；哪天到了，今天页那张小卡也会换到下一个节。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear {
            guard festivals.isEmpty else { return }
            withAnimation(reduceMotion ? nil : Motion.spring) {
                festivals = FestivalMath.upcoming()
            }
        }
    }

    private func heroCard(_ festival: Festival) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: festival.icon)
                    .font(.system(size: 15))
                    .foregroundStyle(Brand.color)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                Text("下一个：\(festival.name)")
                    .font(PaperType.headline)

                Spacer(minLength: 8)

                Text(festival.date.fullDayText)
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(festival.daysLeft == 0 ? "今天" : "\(festival.daysLeft)")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.primary)

                if festival.daysLeft > 0 {
                    Text("天")
                        .font(.title3)
                        .foregroundStyle(Ink.secondary)
                }
            }

            Text(festival.daysLeft == 0 ? "就是今天。" : "离\(festival.name)\(festival.dayText)。")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong, radius: Radius.card)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("下一个节日，\(festival.name)，\(festival.date.shortDay)，\(festival.dayText)")
    }

    private func row(_ festival: Festival) -> some View {
        HStack(spacing: 12) {
            Image(systemName: festival.icon)
                .font(.system(size: 17))
                .foregroundStyle(festival.daysLeft <= 30 ? Brand.color : Ink.tertiary)
                .frame(width: 24)
                .environment(\.locale, Locale(identifier: "en_US"))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(festival.name)
                    .font(.body.weight(.semibold))

                Text(festival.date.fullDayText)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
            }

            Spacer(minLength: 8)

            Text(festival.dayText)
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(festival.daysLeft <= 7 ? Warning.color : .primary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 今天页小卡

/// 今天页那一条：下一个节日还有几天，后面两个折成一行小字。
struct FestivalTodayCard: View {
    @State private var festivals: [Festival] = []

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: festivals.first?.icon ?? "party.popper")
                .font(.system(size: 20))
                .foregroundStyle(Brand.color)
                .frame(width: 26, height: 26)
                .environment(\.locale, Locale(identifier: "en_US"))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(titleLine)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .monospacedDigit()

                    Spacer(minLength: 8)

                    if let first = festivals.first {
                        Text(first.date.shortDay)
                            .font(.caption)
                            .foregroundStyle(Ink.tertiary)
                    }
                }

                Text(tailLine)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.light, radius: Radius.card)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(festivals.first.map { "节日，还有 \($0.daysLeft) 天是\($0.name)" } ?? "节日倒计时")
        .onAppear {
            guard festivals.isEmpty else { return }
            festivals = FestivalMath.upcoming()
        }
    }

    private var titleLine: String {
        guard let first = festivals.first else { return "节日倒计时" }
        if first.daysLeft == 0 { return "今天就到了 · \(first.name)" }
        if first.daysLeft == 1 { return "还有 1 天 · \(first.name)" }
        return "还有 \(first.daysLeft) 天 · \(first.name)"
    }

    private var tailLine: String {
        guard festivals.count > 1 else {
            return "春节、中秋、国庆的日子会自动算好。"
        }
        return festivals
            .dropFirst()
            .map { "\($0.name) \($0.daysLeft) 天" }
            .joined(separator: " · ")
    }
}
