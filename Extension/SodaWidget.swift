import SwiftUI
import WidgetKit
import ActivityKit

struct ShopEntry: TimelineEntry {
    let date: Date
    let counts: SodaCounts?
}

struct ShopProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShopEntry { ShopEntry(date: .now, counts: nil) }
    private func home(_ family: WidgetFamily) -> Bool {
        family == .systemSmall || family == .systemMedium || family == .systemLarge
    }
    func getSnapshot(in context: Context, completion: @escaping (ShopEntry) -> Void) {
        let now = Date.now
        let counts = home(context.family) && !context.isPreview ? SodaSurfaceStore.read(now) : nil
        completion(ShopEntry(date: now, counts: counts))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ShopEntry>) -> Void) {
        let now = Date.now
        let desktop = home(context.family)
        let counts = desktop && !context.isPreview ? SodaSurfaceStore.read(now) : nil
        var entries = [ShopEntry(date: now, counts: counts)]
        if let counts, let cutoff = counts.cutoff(at: now) {
            entries.append(ShopEntry(date: cutoff, counts: nil))
            completion(Timeline(entries: entries, policy: .after(cutoff)))
        } else {
            // Never busy-loop an empty timeline. A protected file can be readable after unlock.
            let retry = desktop && SodaSurfaceStore.location != nil
            completion(Timeline(entries: entries, policy: retry ? .after(now.addingTimeInterval(1800)) : .never))
        }
    }
}

private struct ShopFace: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode
    let entry: ShopEntry
    private var accent: Color {
        guard mode == .fullColor else { return .primary }
        return scheme == .dark ? Color(red: 0.18, green: 0.75, blue: 0.44)
                               : Color(red: 0.08, green: 0.42, blue: 0.32)
    }
    private var counts: SodaCounts? {
        guard let data = entry.counts, data.usable(at: .now) else { return nil }
        return data
    }
    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "square.and.pencil").font(.title2).widgetAccentable()
                }
                .widgetURL(SodaRoute.entry.url).accessibilityLabel("Soda，记一笔")
            case .accessoryInline:
                Label("Soda 待办", systemImage: "checklist").widgetURL(SodaRoute.todos.url)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 3) {
                    Label("Soda", systemImage: "bicycle").font(.headline).widgetAccentable()
                    Text("打开配送列表").font(.caption)
                }.widgetURL(SodaRoute.deliveries.url)
            default:
                desktop.widgetURL(SodaRoute.today.url)
            }
        }
        .containerBackground(for: .widget) { Color(uiColor: .systemBackground) }
    }

    private var desktop: some View {
        let large = family == .systemLarge
        let small = family == .systemSmall
        return VStack(alignment: .leading, spacing: large ? 14 : 6) {
            HStack(spacing: 6) {
                Image(systemName: "circle.grid.2x2.fill").foregroundStyle(accent).widgetAccentable()
                Text("Soda").font(.headline)
                Spacer(minLength: 0)
                if !small { Text("今天").font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            if let data = counts {
                ViewThatFits(in: [.horizontal, .vertical]) {
                    if family == .systemMedium {
                        HStack(spacing: 8) {
                            Text("待办 \(data.todayTasks) · 逾期 \(data.overdueTasks) · 待送 \(data.pendingDeliveries)")
                                .font(.subheadline.bold())
                            Text(data.capturedAt, style: .time).font(.caption2).foregroundStyle(.secondary)
                        }.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("今日待办 \(data.todayTasks)").font(.system(.title3, design: .rounded, weight: .bold))
                        Text("逾期 \(data.overdueTasks) · 待送 \(data.pendingDeliveries)").font(.caption)
                        HStack(spacing: 4) {
                            Text("更新于")
                            Text(data.capturedAt, style: .time)
                        }.font(.caption2).foregroundStyle(.secondary)
                    }.fixedSize()
                    HStack {
                        Text("待办 \(data.todayTasks)").font(.caption.bold())
                        Text(data.capturedAt, style: .time).font(.caption2)
                    }.fixedSize()
                    Text("查看今日安排").font(.caption)
                }.monospacedDigit().privacySensitive()
            } else {
                Label("查看今日安排", systemImage: "arrow.up.right")
                    .font(small ? .subheadline : .headline).fixedSize(horizontal: false, vertical: true)
            }
            if !small {
                Spacer(minLength: 0)
                if large {
                    shortcut(.entry, "记一笔", "square.and.pencil")
                    shortcut(.todos, "查看待办", "checklist")
                    shortcut(.deliveries, "查看配送", "bicycle")
                } else {
                    HStack(spacing: 8) {
                        shortcut(.entry, "记账", "square.and.pencil")
                        shortcut(.todos, "待办", "checklist")
                        shortcut(.deliveries, "配送", "bicycle")
                    }
                }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder private func shortcut(_ route: SodaRoute, _ title: String, _ icon: String) -> some View {
        if let url = route.url {
            Link(destination: url) {
                ViewThatFits(in: .horizontal) {
                    Label(title, systemImage: icon).fixedSize()
                    Image(systemName: icon)
                }
                .font(.subheadline.bold()).foregroundStyle(accent).widgetAccentable()
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
            }.accessibilityLabel(Text(title))
        }
    }
}

struct ShopWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SodaToday", provider: ShopProvider()) { ShopFace(entry: $0) }
            .configurationDisplayName("Soda · 今天")
            .description("桌面查看今日安排。锁屏快捷打开记账、待办或配送。")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                                .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

private struct DeliveryProgress: View {
    let state: SodaDeliveryActivity.ContentState
    var body: some View {
        ProgressView(value: Double(state.completed), total: max(1, Double(state.pending) + Double(state.completed)))
            .progressViewStyle(.linear)
            .accessibilityLabel("本批配送进度")
            .accessibilityValue("已送 \(state.completed)，待送 \(state.pending)")
            .privacySensitive()
    }
}

struct DeliveryWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SodaDeliveryActivity.self) { context in
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Soda · 配送", systemImage: "bicycle").font(.headline)
                    Spacer()
                    if !context.isStale {
                        Text(context.attributes.beganAt, style: .time).font(.caption).foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                }
                if context.isStale {
                    Text("进度待更新，打开配送列表核对").font(.subheadline)
                } else {
                    ViewThatFits(in: .horizontal) {
                        Text("待送 \(context.state.pending) 单 · 已送 \(context.state.completed) 单").fixedSize()
                        Text("待送 \(context.state.pending) 单")
                    }.font(.headline).monospacedDigit().privacySensitive()
                    DeliveryProgress(state: context.state)
                }
            }
            .padding(16)
            .widgetURL(SodaRoute.deliveries.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Label("配送", systemImage: "bicycle") }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.isStale { Text("待核对") }
                    else { Text("待送 \(context.state.pending)").monospacedDigit().privacySensitive() }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.isStale {
                        Text("打开配送列表更新进度")
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            DeliveryProgress(state: context.state)
                            Text("已送 \(context.state.completed) 单 · 查看配送").font(.caption).privacySensitive()
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: "bicycle")
            } compactTrailing: {
                Text(context.isStale ? "–" : (context.state.pending > 99 ? "99+" : String(context.state.pending)))
                    .monospacedDigit().privacySensitive()
            } minimal: {
                Image(systemName: context.isStale ? "clock" : "bicycle")
            }.widgetURL(SodaRoute.deliveries.url)
        }
    }
}

@main
struct SodaWidgets: WidgetBundle {
    var body: some Widget { ShopWidget(); DeliveryWidget() }
}
