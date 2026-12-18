import SwiftUI
import WidgetKit
import ActivityKit

struct ShopEntry: TimelineEntry {
    let date: Date
    let counts: SodaCounts?
}
struct ShopProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShopEntry { ShopEntry(date: .now, counts: nil) }
    func getSnapshot(in context: Context, completion: @escaping (ShopEntry) -> Void) {
        let now = Date.now
        completion(ShopEntry(date: now, counts: context.isPreview ? nil : SodaSurfaceStore.read(now)))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ShopEntry>) -> Void) {
        let now = Date.now
        let counts = SodaSurfaceStore.read(now)
        var entries = [ShopEntry(date: now, counts: counts)]
        if let counts {
            let midnight = Calendar.current.dateInterval(of: .day, for: now)?.end ?? counts.expiresAt
            let end = min(midnight, min(counts.expiresAt, counts.capturedAt.addingTimeInterval(3600)))
            if end > now { entries.append(ShopEntry(date: end, counts: nil)) }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}
struct ShopFace: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShopEntry
    var body: some View {
        Group {
            if family == .accessoryRectangular {
                Label("打开 Soda", systemImage: "checklist")
                    .widgetURL(SodaRoute.today.url)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Soda · 今天").font(.headline)
                    if let counts = entry.counts, counts.usable(at: .now) {
                        ViewThatFits(in: [.horizontal, .vertical]) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("今日待办 \(counts.todayTasks)").font(.system(.title3, design: .rounded, weight: .bold))
                                Text("逾期 \(counts.overdueTasks) · 待送 \(counts.pendingDeliveries)").font(.caption)
                                Text(counts.capturedAt, style: .time).font(.caption2).foregroundStyle(.secondary)
                            }.fixedSize()
                            VStack(alignment: .leading, spacing: 2) {
                                Text("待办 \(counts.todayTasks)")
                                Text("逾期 \(counts.overdueTasks)")
                                Text("待送 \(counts.pendingDeliveries)")
                            }.font(.caption).fixedSize()
                            Text("打开查看今天").font(.caption)
                        }.privacySensitive()
                    } else {
                        Text("打开查看今天").font(.subheadline)
                    }
                    if family == .systemMedium {
                        HStack(spacing: 18) {
                            if let link = SodaRoute.entry.url { Link("记一笔", destination: link) }
                            if let link = SodaRoute.todos.url { Link("待办", destination: link) }
                            if let link = SodaRoute.deliveries.url { Link("配送", destination: link) }
                        }.font(.subheadline.bold())
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                 .widgetURL(SodaRoute.today.url)
            }
        }.containerBackground(for: .widget) { Color(uiColor: .systemBackground) }
    }
}
struct ShopWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SodaToday", provider: ShopProvider()) { entry in ShopFace(entry: entry) }
            .configurationDisplayName("今天")
            .description("打开今天，快速进入记账、待办与配送。")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
struct DeliveryWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SodaDeliveryActivity.self) { context in
            VStack(alignment: .leading, spacing: 6) {
                Label(context.isStale ? "打开核对配送" : "配送进行中", systemImage: "bicycle")
                if !context.isStale {
                    Text("待送 \(context.state.pending) · 已送 \(context.state.completed)").privacySensitive()
                }
            }.padding().widgetURL(SodaRoute.deliveries.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "bicycle") }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.isStale { Text("待核对") }
                    else { Text("待送 \(context.state.pending)").privacySensitive() }
                }
                DynamicIslandExpandedRegion(.bottom) { Text("打开配送列表") }
            } compactLeading: { Image(systemName: "bicycle") }
              compactTrailing: { Text(context.isStale ? "–" : String(context.state.pending)).privacySensitive() }
              minimal: { Image(systemName: "bicycle") }
              .widgetURL(SodaRoute.deliveries.url)
        }
    }
}
@main
struct SodaWidgets: WidgetBundle {
    var body: some Widget { ShopWidget(); DeliveryWidget() }
}
