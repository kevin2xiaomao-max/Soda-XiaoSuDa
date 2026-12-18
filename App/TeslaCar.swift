import SwiftUI
import Security

// MARK: - 区域

/// Fleet API 分三个区：令牌是哪个区发的，就只能问哪个区。
/// 地址是定死的几个官方域名，用户不用手打 URL，也就不可能把令牌发到别处去。
enum CarRegion: String, CaseIterable, Identifiable {
    case china
    case northAmerica
    case europe

    var id: String { rawValue }

    var title: String {
        switch self {
        case .china: "中国"
        case .northAmerica: "北美"
        case .europe: "欧洲"
        }
    }

    var host: String {
        switch self {
        case .china: "fleet-api.prd.cn.vn.cloud.tesla.cn"
        case .northAmerica: "fleet-api.prd.na.vn.cloud.tesla.com"
        case .europe: "fleet-api.prd.eu.vn.cloud.tesla.com"
        }
    }

    var base: URL { URL(string: "https://" + host)! }

    var note: String {
        switch self {
        case .china: "中国区账号（tesla.cn）发的令牌选这个"
        case .northAmerica: "北美、亚太区账号选这个"
        case .europe: "欧洲、中东、非洲区账号选这个"
        }
    }
}

// MARK: - 令牌（只进钥匙串）

/// Fleet API 令牌和 AI 的 Key 一个待遇：
/// 只存这台设备的钥匙串、`ThisDeviceOnly`、不同步 iCloud、
/// 不进 UserDefaults、不进备份 JSON、不打日志，界面上只露后 4 位。
enum CarKeychain {
    private static let service = "xiaozhangfang.prototype.car"
    private static let account = "fleetToken"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    static func read() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard
            status == errSecSuccess,
            let data = item as? Data,
            let text = String(data: data, encoding: .utf8),
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return text
    }

    @discardableResult
    static func save(_ token: String) -> Bool {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return delete() }

        let data = Data(trimmed.utf8)
        let updated = SecItemUpdate(
            baseQuery as CFDictionary,
            [kSecValueData as String: data] as CFDictionary
        )
        if updated == errSecSuccess { return true }
        guard updated == errSecItemNotFound else { return false }

        var add = baseQuery
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        add[kSecAttrSynchronizable as String] = kCFBooleanFalse as Any
        add[kSecAttrLabel as String] = "\(Soda.name) · Tesla Fleet API 令牌"
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    static func delete() -> Bool {
        let status = SecItemDelete(baseQuery as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    static func last4(_ token: String) -> String {
        String(token.trimmingCharacters(in: .whitespacesAndNewlines).suffix(4))
    }
}

enum CarConfig {
    static let regionKey = "car.region"

    static var region: CarRegion {
        CarRegion(rawValue: UserDefaults.standard.string(forKey: regionKey) ?? "") ?? .china
    }

    static var token: String? { CarKeychain.read() }

    static var isConfigured: Bool { token != nil }
}

// MARK: - 一次读回来的车况

/// 只读的几项：电量、续航、锁、胎压、充电状态（外加里程和车机版本，都是随车报回来的）。
/// 没有一项是「命令」，这个 App 也不会发任何控制请求。
struct CarSnapshot: Codable, Equatable {
    var name: String
    var vin: String
    var battery: Int
    var range: Double
    /// 车机报的里程单位：公里 / 英里（按满电推算，见 `CarAPI.parse`）
    var rangeUnit: String
    var locked: Bool?
    var chargingState: String
    var chargeLimit: Int?
    var minutesToFull: Int?
    /// 左前 / 右前 / 左后 / 右后，单位 bar
    var tpms: [Double?]
    var odometer: Double?
    var carVersion: String?
    var fetchedAt: Date

    /// 30% 以下转橙：和逾期、超支同一档提醒色
    static let lowBattery: Int = 30

    var isLow: Bool { battery < Self.lowBattery }
    var isCharging: Bool {
        ["Charging", "Starting", "Supercharging"].contains(chargingState)
    }

    var batteryText: String { "\(battery)%" }

    var rangeText: String {
        let value = Int(range.rounded())
        return rangeUnit == "英里" ? "\(value) 英里" : "\(value) km"
    }

    var lockText: String {
        guard let locked else { return "没读到" }
        return locked ? "已锁" : "没锁"
    }

    var chargingText: String {
        let base: String
        switch chargingState {
        case "Charging": base = "充电中"
        case "Starting": base = "正在开始充电"
        case "Supercharging": base = "超充中"
        case "Complete": base = "已充满"
        case "Stopped": base = "停止充电"
        case "Disconnected": base = "没插枪"
        case "NoPower": base = "没接电"
        case "": base = "没读到"
        default: base = chargingState
        }
        var parts = [base]
        if let limit = chargeLimit, limit > 0, chargingState != "Disconnected" {
            parts.append("限 \(limit)%")
        }
        if let minutes = minutesToFull, minutes > 0, isCharging {
            let hour = minutes / 60
            let minute = minutes % 60
            parts.append(hour > 0 ? "还需 \(hour) 小时 \(minute) 分" : "还需 \(minute) 分钟")
        }
        return parts.joined(separator: " · ")
    }

    /// 2.9 / 2.9 / 2.8 / 2.8 bar；缺一个就整条写「没读到」
    var tpmsText: String {
        guard tpms.count == 4, tpms.allSatisfy({ $0 != nil }) else { return "没读到" }
        let values = tpms.compactMap { $0 }.map { String(format: "%.1f", $0) }
        return values.joined(separator: " / ") + " bar"
    }

    var tpmsCells: [(String, String)] {
        let labels = ["左前", "右前", "左后", "右后"]
        return (0..<4).map { index in
            let value = index < tpms.count ? tpms[index] : nil
            return (labels[index], value.map { String(format: "%.1f bar", $0) } ?? "—")
        }
    }

    var odometerText: String? {
        guard let odometer else { return nil }
        let unit = rangeUnit == "英里" ? "英里" : "km"
        return String(format: "%.0f %@", odometer, unit)
    }

    var updatedText: String {
        let seconds = Date.now.timeIntervalSince(fetchedAt)
        if seconds < 60 { return "刚刚读到" }
        if seconds < 3600 { return "\(Int(seconds / 60)) 分钟前读到" }
        if Calendar.current.isDateInToday(fetchedAt) { return "今天 \(fetchedAt.clockText) 读到" }
        return "\(fetchedAt.shortDay) \(fetchedAt.clockText) 读到"
    }

    /// 晨报要念的那一句；太旧的数据不当作现在（只说「上次看到」）
    var speechLine: String? {
        let stale = Date.now.timeIntervalSince(fetchedAt) > 6 * 3600
        if stale {
            return "上次看到车还有 \(battery)% 电"
        }
        var line = "车还有 \(battery)% 电"
        if isLow {
            line += "，电量偏低，记得充"
        } else if isCharging {
            line += "，正在充电"
        } else if locked == false {
            line += "，车还没锁"
        }
        return line
    }
}

// MARK: - 一次失败

struct CarFailure: Equatable, Error {
    var message: String
    /// 令牌过期 / 没权限：界面上明说「重新授权」，也不自动重试
    var unauthorized: Bool = false
}

// MARK: - 只读接口

enum CarAPI {
    static let timeout: TimeInterval = 18

    /// 先取车列表（拿 VIN），再读这一辆的 charge_state / vehicle_state。
    /// 全程只有两个 GET，没有任何 POST 命令。
    static func fetch(region: CarRegion, token: String) async -> Result<CarSnapshot, CarFailure> {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(CarFailure(message: "还没填 Tesla Fleet API 令牌", unauthorized: true))
        }

        let vehicles: [[String: Any]]
        switch await get(path: "/api/1/vehicles", region: region, token: trimmed) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            guard let rows = root["response"] as? [[String: Any]], !rows.isEmpty else {
                return .failure(CarFailure(message: "这个账号下没读到车（令牌可能是别的账号的）"))
            }
            vehicles = rows
        }

        // 有多辆就取在线的那辆，都在睡就取第一辆
        let vehicle = vehicles.first { ($0["state"] as? String) == "online" } ?? vehicles[0]
        let vin = (vehicle["vin"] as? String) ?? ""
        let listedName = (vehicle["display_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !vin.isEmpty else {
            return .failure(CarFailure(message: "车列表里没有 VIN，读不了车况"))
        }

        // 只要这三组，别的（位置、媒体、软件更新）一概不问
        let endpoints = "charge_state;vehicle_state;drive_state"
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "charge_state"
        let path = "/api/1/vehicles/\(vin)/vehicle_data?endpoints=\(endpoints)"

        switch await get(path: path, region: region, token: trimmed) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            guard let response = root["response"] as? [String: Any] else {
                return .failure(CarFailure(message: "车况回了看不懂的内容"))
            }
            guard let snapshot = parse(response, vin: vin, fallbackName: listedName) else {
                return .failure(CarFailure(message: "车况里没读出电量，可能车在休眠：打开 Tesla App 唤醒一下再刷"))
            }
            return .success(snapshot)
        }
    }

    private static func get(
        path: String,
        region: CarRegion,
        token: String
    ) async -> Result<[String: Any], CarFailure> {
        guard let url = URL(string: region.base.absoluteString + path) else {
            return .failure(CarFailure(message: "地址没拼对"))
        }

        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "GET"
        // 令牌只走这一个头：不拼进 URL、不写进任何日志、不落盘
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await PrivateTransport.session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failure(CarFailure(message: "对方返回的不是 HTTP 响应"))
            }
            switch http.statusCode {
            case 200..<300:
                guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    return .failure(CarFailure(message: "回来的不是 JSON"))
                }
                return .success(root)
            case 401:
                return .failure(CarFailure(
                    message: "令牌过期了（HTTP 401）：到 设置 → 车辆 重新授权，贴一枚新令牌",
                    unauthorized: true
                ))
            case 403:
                return .failure(CarFailure(
                    message: "这枚令牌没有读车况的权限（HTTP 403）：重新授权时把 vehicle_device_data 勾上",
                    unauthorized: true
                ))
            case 404:
                return .failure(CarFailure(message: "这个区找不到这辆车（HTTP 404）：核一下区域选对了没有"))
            case 408, 504:
                return .failure(CarFailure(message: "车在休眠或没连上（HTTP \(http.statusCode)）：打开 Tesla App 唤醒一下再刷"))
            case 429:
                return .failure(CarFailure(message: "问得太频繁（HTTP 429）：歇一分钟再刷"))
            case 500..<600:
                return .failure(CarFailure(message: "特斯拉服务端出问题（HTTP \(http.statusCode)）"))
            default:
                return .failure(CarFailure(message: "请求被拒（HTTP \(http.statusCode)）"))
            }
        } catch let error as URLError {
            return .failure(CarFailure(message: message(for: error)))
        } catch {
            return .failure(CarFailure(message: "连不上：\(error.localizedDescription)"))
        }
    }

    /// charge_state 里挑电量 / 续航 / 充电，vehicle_state 里挑锁 / 胎压 / 里程
    private static func parse(
        _ response: [String: Any],
        vin: String,
        fallbackName: String?
    ) -> CarSnapshot? {
        let charge = response["charge_state"] as? [String: Any] ?? [:]
        let state = response["vehicle_state"] as? [String: Any] ?? [:]

        guard let battery = number(charge["battery_level"]) else { return nil }

        let rawRange = number(charge["battery_range_km"])
            ?? number(charge["battery_range"])
            ?? number(charge["est_battery_range"])
            ?? 0
        let unit = rangeUnit(range: rawRange, battery: battery)
        let range = rawRange > 0 ? rawRange : 0

        func pressure(_ key: String) -> Double? {
            guard let raw = number(state[key]), raw > 0 else { return nil }
            // 有的车报 psi（30 多）、有的报 bar（2.9 左右）：按量级认，不假装知道
            if raw > 10 { return raw / 14.5038 }
            return raw
        }

        let name = (state["vehicle_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = (name?.isEmpty == false ? name : fallbackName) ?? "我的车"

        return CarSnapshot(
            name: displayName,
            vin: vin,
            battery: Int(battery.rounded()),
            range: range,
            rangeUnit: unit,
            locked: state["locked"] as? Bool,
            chargingState: (charge["charging_state"] as? String) ?? "",
            chargeLimit: number(charge["charge_limit_soc"]).map { Int($0) },
            minutesToFull: number(charge["minutes_to_full_charge"]).map { Int($0) },
            tpms: [
                pressure("tpms_pressure_fl"),
                pressure("tpms_pressure_fr"),
                pressure("tpms_pressure_rl"),
                pressure("tpms_pressure_rr")
            ],
            odometer: number(state["odometer"]),
            carVersion: (state["car_version"] as? String),
            fetchedAt: .now
        )
    }

    /// 车机报的里程可能是英里也可能是公里，接口不注明：
    /// 用「满电续航」的量级倒推——满电不到 480 的是英里（≈770 km），往上是公里。
    private static func rangeUnit(range: Double, battery: Double) -> String {
        guard range > 0, battery > 0 else { return "km" }
        let full = range / (battery / 100)
        return full < 480 ? "英里" : "km"
    }

    private static func number(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? Int { return Double(value) }
        if let value = value as? NSNumber { return value.doubleValue }
        if let text = value as? String { return Double(text) }
        return nil
    }

    private static func message(for error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet: "这台设备现在没网"
        case .timedOut: "读车况超时（车可能刚睡着）"
        case .cannotFindHost: "找不到特斯拉的接口域名"
        case .cannotConnectToHost: "连不上特斯拉接口"
        case .secureConnectionFailed, .serverCertificateUntrusted: "https 握手没过"
        case .appTransportSecurityRequiresSecureConnection: "系统只让连 https"
        case .networkConnectionLost: "连接中途断了，再刷一次"
        default: "连不上：\(error.localizedDescription)"
        }
    }
}

// MARK: - 车况的账

/// 一个单例：格子、详情页、设置页、晨报播报都读它。
/// 只在前台、只在人打开这一页时读一次；没有后台轮询，也不取位置。
@MainActor
@Observable
final class CarStore {
    static let shared = CarStore()

    private(set) var snapshot: CarSnapshot?
    private(set) var failure: CarFailure?
    private(set) var loading = false
    private(set) var lastTry: Date?
    /// 令牌过期/没权限：置上之后自动刷新一律不再发请求，只能人手动点「重新读」
    private(set) var needsAuth = false

    @ObservationIgnored private var quietSeconds: TimeInterval = 60

    private static let cacheKey = "car.snapshot.cache"

    init() {
        snapshot = Self.loadCache()
    }

    var isConfigured: Bool { CarConfig.isConfigured }

    /// 打开小工具页时调：60 秒内不重复发请求，令牌过期了也不再自动试
    func refreshIfNeeded() async {
        guard isConfigured, !needsAuth else { return }
        if let lastTry, Date.now.timeIntervalSince(lastTry) < quietSeconds { return }
        await refresh()
    }

    /// 人手动点：无论上次是过期还是没网，都真发一次
    func refresh() async {
        guard !loading else { return }

        let token = CarKeychain.read()
        guard let token else {
            snapshot = nil
            failure = CarFailure(message: "还没填 Tesla Fleet API 令牌：到 设置 → 车辆 填一枚", unauthorized: true)
            needsAuth = true
            return
        }

        loading = true
        lastTry = .now
        defer { loading = false }

        switch await CarAPI.fetch(region: CarConfig.region, token: token) {
        case .success(let fresh):
            snapshot = fresh
            failure = nil
            needsAuth = false
            Self.saveCache(fresh)
        case .failure(let problem):
            failure = problem
            needsAuth = problem.unauthorized
        }
    }

    /// 开着的车况可能已经旧了：切回前台时顺手刷新一次（仍然 60 秒节流）
    func refreshOnForeground() {
        Task { await refreshIfNeeded() }
    }

    // MARK: 缓存（只存读数，不存令牌）

    private static func loadCache() -> CarSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let value = try? JSONDecoder().decode(CarSnapshot.self, from: data)
        else { return nil }
        // 三天前的读数不再当作「现在」
        guard Date.now.timeIntervalSince(value.fetchedAt) < 3 * 24 * 3600 else { return nil }
        return value
    }

    private static func saveCache(_ value: CarSnapshot) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: cacheKey)
    }
}
