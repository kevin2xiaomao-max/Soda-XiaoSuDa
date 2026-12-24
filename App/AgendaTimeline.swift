import SwiftUI
import SwiftData

// Derive from the ledger's local date convention. Midnight means an all-day task.
enum AgendaOrder {
    static func earlier(_ a: Date?, _ b: Date?) -> Bool {
        (a ?? .distantFuture) < (b ?? .distantFuture)
    }
    static func label(_ date: Date?) -> String {
        guard let date else { return "未定" }
        return date.timeSuffix.isEmpty ? "全天" : date.clockText
    }
}

struct AgendaLine<Content: View>: View {
    let item: TodoItem
    let first: Bool
    let last: Bool
    var includeDay = false
    @ViewBuilder var content: () -> Content
    @Environment(\.dynamicTypeSize) private var size
    private var ink: Color {
        if item.isDone { return ThemeSemantic.brand }
        if item.overdueDays != nil { return Warning.ink }
        return .primary
    }
    private var stamp: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if includeDay, let day = item.dueDate {
                Text(day.shortDay).font(.caption2).foregroundStyle(.secondary)
            }
            Text(AgendaOrder.label(item.dueDate))
                .font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(ink)
        }
    }
    var body: some View {
        Group {
            if size.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { stamp; content() }.padding(.vertical, 8)
            } else {
                HStack(alignment: .top, spacing: 4) {
                    stamp.frame(width: 62, height: 44, alignment: .trailing)
                        .lineLimit(1).minimumScaleFactor(0.72).padding(.top, 10)
                    Color.clear.frame(width: 12).frame(maxHeight: .infinity).overlay {
                        GeometryReader { proxy in
                            let mid: CGFloat = 32
                            Path { line in
                                line.move(to: CGPoint(x: 6, y: first ? mid : 0))
                                line.addLine(to: CGPoint(x: 6, y: last ? mid : proxy.size.height))
                            }.stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                            Circle().fill(ink).frame(width: 7, height: 7).position(x: 6, y: mid)
                        }
                    }.accessibilityHidden(true)
                    content().padding(.vertical, 10)
                }.fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    func agendaCell() -> some View {
        listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
            .listRowBackground(Paper.card)
    }
    func agendaPanel() -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .glassCard().listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
    func agendaCanvas() -> some View {
        scrollContentBackground(.hidden)
            .contentMargins(.top, 8, for: .scrollContent)
            .listSectionSpacing(SodaSpacing.module)
            .contentMargins(.bottom, 24, for: .scrollContent)
            .scrollEdgeEffectStyle(.soft, for: .top)
    }
}

struct AgendaEmpty: View {
    let title: String
    let action: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar.badge.plus").font(.title3).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(title).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("加一件", action: action).buttonStyle(InkSolidButtonStyle())
        }.agendaPanel()
    }
}
