import Foundation
import ActivityKit

// App and widget targets only. No SwiftData model, names, text, amounts or identifiers.
struct SodaCounts: Codable, Equatable, Sendable {
    let schema: Int
    let capturedAt: Date
    let expiresAt: Date
    let todayTasks: Int
    let overdueTasks: Int
    let pendingDeliveries: Int

    func cutoff(at now: Date, calendar: Calendar = .current) -> Date? {
        guard schema == 1, capturedAt <= now,
              todayTasks >= 0, overdueTasks >= 0, pendingDeliveries >= 0,
              let day = calendar.dateInterval(of: .day, for: capturedAt) else { return nil }
        let end = min(day.end, min(expiresAt, capturedAt.addingTimeInterval(3600)))
        return now < end ? end : nil
    }

    func usable(at now: Date, calendar: Calendar = .current) -> Bool {
        cutoff(at: now, calendar: calendar) != nil
    }
}

enum SodaRoute: String, CaseIterable {
    case today, todos, deliveries, entry
    var url: URL? { URL(string: "sodashop://" + rawValue) }
    init?(url: URL) {
        guard let route = Self.allCases.first(where: { $0.url?.absoluteString == url.absoluteString }) else { return nil }
        self = route
    }
}

enum SodaSurfaceStore {
    static var location: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupId") as? String,
              group.hasPrefix("group."), !group.contains("$"),
              let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        else { return nil }
        return root.appendingPathComponent("soda-counts-v1.json")
    }
    static func read(_ now: Date) -> SodaCounts? {
        guard let file = location, let data = try? Data(contentsOf: file),
              data.count < 2048, let result = try? JSONDecoder().decode(SodaCounts.self, from: data),
              result.usable(at: now) else { return nil }
        return result
    }
}

// Only one active batch. The device owns its Activity.id. No order details cross the boundary.
struct SodaDeliveryActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let pending: Int
        let completed: Int
    }
    let beganAt: Date
}
