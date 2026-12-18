import SwiftUI
import SwiftData
import CoreLocation

// MARK: - 天气数据

/// 一天的预报
struct WeatherDay: Codable, Identifiable, Hashable {
    var date: Date
    var code: Int
    var high: Double
    var low: Double
    /// 降水概率（%），接口没给就是 nil
    var rainChance: Int?

    var id: Date { date }

    var isToday: Bool { Calendar.current.isDateInToday(date) }

    var dayName: String {
        if isToday { return "今天" }
        if Calendar.current.isDateInTomorrow(date) { return "明天" }
        if Calendar.current.isDateInYesterday(date) { return "昨天" }
        return date.weekdayShort
    }

    var rainOrSnow: Bool {
        WeatherCode.isWet(code) || (rainChance ?? 0) >= 50
    }
}

/// 一次抓回来的整份天气
struct WeatherSnapshot: Codable, Hashable {
    var city: String
    var updatedAt: Date
    var temp: Double
    var code: Int
    var days: [WeatherDay]

    var today: WeatherDay? { days.first }
}

/// WMO 天气代码 → 中文 + 图标
enum WeatherCode {
    static func isWet(_ code: Int) -> Bool {
        switch code {
        case 51...67, 71...77, 80...82, 85, 86, 95...99: return true
        default: return false
        }
    }

    static func isSnow(_ code: Int) -> Bool {
        switch code {
        case 71...77, 85, 86: return true
        default: return false
        }
    }

    static func text(_ code: Int) -> String {
        switch code {
        case 0: return "晴"
        case 1: return "晴间多云"
        case 2: return "多云"
        case 3: return "阴"
        case 45, 48: return "有雾"
        case 51, 53, 55, 56, 57: return "毛毛雨"
        case 61: return "小雨"
        case 63: return "中雨"
        case 65: return "大雨"
        case 66, 67: return "冻雨"
        case 71: return "小雪"
        case 73: return "中雪"
        case 75: return "大雪"
        case 77: return "雪粒"
        case 80, 81: return "阵雨"
        case 82: return "强阵雨"
        case 85, 86: return "阵雪"
        case 95: return "雷阵雨"
        case 96, 99: return "雷阵雨带冰雹"
        default: return "说不准"
        }
    }

    static func icon(_ code: Int) -> String {
        switch code {
        case 0: return "sun.max"
        case 1, 2: return "cloud.sun"
        case 3: return "cloud"
        case 45, 48: return "cloud.fog"
        case 51...57: return "cloud.drizzle"
        case 61, 63: return "cloud.rain"
        case 65, 66, 67, 82: return "cloud.heavyrain"
        case 71, 73, 75, 77: return "cloud.snow"
        case 80, 81: return "cloud.sun.rain"
        case 85, 86: return "cloud.snow"
        case 95, 96, 99: return "cloud.bolt.rain"
        default: return "cloud"
        }
    }
}

// MARK: - 缓存（今天页和晨报都读它）

/// 上次成功抓到的天气存在 UserDefaults 里：离线时页面上还有一份可看的旧数据，
/// 晨报也还知道「今天下不下雨」。
enum WeatherCache {
    private static let snapshotKey = "weather.snapshot"
    private static let cityKey = "weather.city"
    private static let latKey = "weather.located.latitude"
    private static let lonKey = "weather.located.longitude"

    static var snapshot: WeatherSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WeatherSnapshot.self, from: data)
    }

    static var cityName: String? {
        UserDefaults.standard.string(forKey: cityKey)
    }

    static func save(_ snapshot: WeatherSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: snapshotKey)
        UserDefaults.standard.set(snapshot.city, forKey: cityKey)
    }

    static func setCityName(_ name: String) {
        UserDefaults.standard.set(name, forKey: cityKey)
    }

    /// 城市名是「当前位置」时，用这一对坐标再刷新：
    /// 定位结果只拿一次，之后刷新、下次开 App 都不用再问系统要位置。
    static var locatedCoordinate: (latitude: Double, longitude: Double)? {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: latKey) != nil,
              defaults.object(forKey: lonKey) != nil else { return nil }
        return (defaults.double(forKey: latKey), defaults.double(forKey: lonKey))
    }

    static func saveLocated(latitude: Double, longitude: Double) {
        let defaults = UserDefaults.standard
        defaults.set(latitude, forKey: latKey)
        defaults.set(longitude, forKey: lonKey)
    }

    /// 今天下不下雨：缓存过期（超过 20 小时）就不吭声，免得昨天的话今天还在说
    static var todayRain: RainKind? {
        guard let snapshot, Date.now.timeIntervalSince(snapshot.updatedAt) < 20 * 3600 else { return nil }
        guard let today = snapshot.today else { return nil }
        if WeatherCode.isSnow(today.code) { return .snow }
        guard today.rainOrSnow else { return nil }
        return .rain
    }

    enum RainKind {
        case rain
        case snow
    }

    /// 晨报 / 今天页追加的那一句；没有雨就返回空串
    static var rainSentence: String {
        switch todayRain {
        case .rain: return "今天有雨，出门带把伞。"
        case .snow: return "今天有雪，路滑慢点。"
        case nil: return ""
        }
    }
}

// MARK: - 城市

/// 手动选城市用的坐标表：没有定位权限也能看天气
struct WeatherCity: Identifiable, Hashable {
    let name: String
    let latitude: Double
    let longitude: Double

    var id: String { name }

    static let all: [WeatherCity] = [
        .init(name: "北京", latitude: 39.90, longitude: 116.41),
        .init(name: "上海", latitude: 31.23, longitude: 121.47),
        .init(name: "广州", latitude: 23.13, longitude: 113.26),
        .init(name: "深圳", latitude: 22.54, longitude: 114.06),
        .init(name: "天津", latitude: 39.13, longitude: 117.20),
        .init(name: "重庆", latitude: 29.56, longitude: 106.55),
        .init(name: "成都", latitude: 30.57, longitude: 104.07),
        .init(name: "杭州", latitude: 30.27, longitude: 120.15),
        .init(name: "南京", latitude: 32.06, longitude: 118.80),
        .init(name: "武汉", latitude: 30.59, longitude: 114.31),
        .init(name: "西安", latitude: 34.34, longitude: 108.94),
        .init(name: "苏州", latitude: 31.30, longitude: 120.62),
        .init(name: "郑州", latitude: 34.75, longitude: 113.63),
        .init(name: "长沙", latitude: 28.23, longitude: 112.94),
        .init(name: "沈阳", latitude: 41.81, longitude: 123.43),
        .init(name: "大连", latitude: 38.91, longitude: 121.61),
        .init(name: "青岛", latitude: 36.07, longitude: 120.38),
        .init(name: "济南", latitude: 36.65, longitude: 117.12),
        .init(name: "厦门", latitude: 24.48, longitude: 118.09),
        .init(name: "福州", latitude: 26.07, longitude: 119.30),
        .init(name: "昆明", latitude: 25.04, longitude: 102.72),
        .init(name: "合肥", latitude: 31.86, longitude: 117.28),
        .init(name: "哈尔滨", latitude: 45.80, longitude: 126.53),
        .init(name: "长春", latitude: 43.82, longitude: 125.32),
        .init(name: "石家庄", latitude: 38.04, longitude: 114.51),
        .init(name: "太原", latitude: 37.87, longitude: 112.55),
        .init(name: "南昌", latitude: 28.68, longitude: 115.86),
        .init(name: "南宁", latitude: 22.82, longitude: 108.37),
        .init(name: "贵阳", latitude: 26.65, longitude: 106.63),
        .init(name: "兰州", latitude: 36.06, longitude: 103.83),
        .init(name: "乌鲁木齐", latitude: 43.83, longitude: 87.62),
        .init(name: "呼和浩特", latitude: 40.84, longitude: 111.75),
        .init(name: "银川", latitude: 38.49, longitude: 106.23),
        .init(name: "西宁", latitude: 36.62, longitude: 101.78),
        .init(name: "拉萨", latitude: 29.65, longitude: 91.14),
        .init(name: "海口", latitude: 20.04, longitude: 110.32),
        .init(name: "宁波", latitude: 29.87, longitude: 121.55),
        .init(name: "温州", latitude: 27.99, longitude: 120.70),
        .init(name: "无锡", latitude: 31.49, longitude: 120.31),
        .init(name: "佛山", latitude: 23.02, longitude: 113.12),
        .init(name: "东莞", latitude: 23.02, longitude: 113.75),
        .init(name: "泉州", latitude: 24.87, longitude: 118.68),
        .init(name: "烟台", latitude: 37.46, longitude: 121.45),
        .init(name: "洛阳", latitude: 34.62, longitude: 112.45),
        .init(name: "南通", latitude: 31.98, longitude: 120.89),
        .init(name: "常州", latitude: 31.81, longitude: 119.97),
        .init(name: "徐州", latitude: 34.20, longitude: 117.28)
    ]

    static func named(_ name: String) -> WeatherCity? {
        all.first { $0.name == name }
    }
}

// MARK: - 请求

enum WeatherError: LocalizedError {
    case badURL
    case http(Int)
    case decode
    case offline
    case empty

    var errorDescription: String? {
        switch self {
        case .badURL: return "坐标算出来的地址不对，换个城市试试。"
        case .http(let code): return "天气服务回了 \(code)，过一会儿再试。"
        case .decode: return "天气数据读不懂，过一会儿再试。"
        case .offline: return "连不上网：检查一下 Wi-Fi 或流量。"
        case .empty: return "这一次没拿到预报，过一会儿再试。"
        }
    }
}

enum WeatherService {
    static let host = "api.open-meteo.com"

    static func fetch(latitude: Double, longitude: Double, city: String) async throws -> WeatherSnapshot {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/v1/forecast"
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
            URLQueryItem(
                name: "daily",
                value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
            ),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "4")
        ]
        guard let url = components.url else { throw WeatherError.badURL }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError {
            throw error.code == .notConnectedToInternet || error.code == .networkConnectionLost
                ? WeatherError.offline
                : WeatherError.http(error.code.rawValue)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw WeatherError.http(http.statusCode)
        }

        // 不用 convertFromSnakeCase：它把 temperature_2m 折成 temperature2M（数字后面的字母会被 capitalize），
        // 和字段名对不上，整份就解不出来。下面就按接口原文的 snake_case 一个个映射。
        let payload: Payload
        do {
            payload = try JSONDecoder().decode(Payload.self, from: data)
        } catch {
            throw WeatherError.decode
        }

        let formatter = DateFormatter()
        // 解析用 POSIX：中文 locale 下 yyyy-MM-dd 可能被当成农历/带中文数字
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = .current

        var days: [WeatherDay] = []
        for index in payload.daily.time.indices {
            guard let date = formatter.date(from: payload.daily.time[index]) else { continue }
            let high = payload.daily.highs[safe: index] ?? nil
            let low = payload.daily.lows[safe: index] ?? nil
            days.append(
                WeatherDay(
                    date: date,
                    code: (payload.daily.codes[safe: index] ?? nil) ?? 0,
                    high: high ?? 0,
                    low: low ?? 0,
                    rainChance: payload.daily.rainChances[safe: index] ?? nil
                )
            )
        }
        guard !days.isEmpty else { throw WeatherError.empty }

        // current 缺了就用今天预报的中位数顶上，不至于整份作废
        let today = days.first
        let temp = payload.current?.temperature
            ?? today.map { ($0.high + $0.low) / 2 }
            ?? 0
        let code = payload.current?.code ?? today?.code ?? 0

        return WeatherSnapshot(
            city: city,
            updatedAt: .now,
            temp: temp,
            code: code,
            days: Array(days.prefix(4))
        )
    }

    private struct Payload: Decodable {
        struct Current: Decodable {
            let temperature: Double?
            let code: Int?

            enum CodingKeys: String, CodingKey {
                case temperature = "temperature_2m"
                case code = "weather_code"
            }
        }

        struct Daily: Decodable {
            let time: [String]
            let codes: [Int?]
            let highs: [Double?]
            let lows: [Double?]
            let rainChances: [Int?]

            enum CodingKeys: String, CodingKey {
                case time
                case codes = "weather_code"
                case highs = "temperature_2m_max"
                case lows = "temperature_2m_min"
                case rainChances = "precipitation_probability_max"
            }

            // 某一列缺了也算没错：能拿到几天画几天
            init(from decoder: Decoder) throws {
                let box = try decoder.container(keyedBy: CodingKeys.self)
                time = (try? box.decode([String].self, forKey: .time)) ?? []
                codes = (try? box.decode([Int?].self, forKey: .codes)) ?? []
                highs = (try? box.decode([Double?].self, forKey: .highs)) ?? []
                lows = (try? box.decode([Double?].self, forKey: .lows)) ?? []
                rainChances = (try? box.decode([Int?].self, forKey: .rainChances)) ?? []
            }
        }

        let current: Current?
        let daily: Daily
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - 定位

/// 用定位只是为了让「今天」对得上你站的地方；被拒了照样能手动选城市
@MainActor
@Observable
final class CityLocator: NSObject, CLLocationManagerDelegate {
    enum LocoState: Equatable {
        case idle
        case asking
        case denied
        case failed(String)
        case ready(latitude: Double, longitude: Double)
    }

    var state: LocoState = .idle

    /// 终态直接回调给页面，不靠 onChange 的状态差异：
    /// 重试时 `.failed → .idle → .asking → .failed`（同一句提示）可能在两次 body 更新之间就折回去了，
    /// onChange 一次都不触发，页面就干转 20 秒等超时。
    var onOutcome: ((LocoState) -> Void)?

    private func setState(_ next: LocoState) {
        state = next
        switch next {
        case .ready, .denied, .failed:
            onOutcome?(next)
        case .idle, .asking:
            break
        }
    }

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    var isDenied: Bool {
        if case .denied = state { return true }
        return false
    }

    func request() {
        // 先回到 idle：上一次是 .denied / .failed（同一句提示）时，
        // 再点一次也得算一次真变化。
        setState(.idle)
        switch manager.authorizationStatus {
        case .notDetermined:
            setState(.asking)
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            setState(.denied)
        default:
            setState(.asking)
            manager.requestLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let raw = manager.authorizationStatus.rawValue
        Task { @MainActor in self.handle(raw: raw) }
    }

    private func handle(raw: Int32) {
        switch CLAuthorizationStatus(rawValue: raw) {
        case .authorizedWhenInUse, .authorizedAlways:
            setState(.asking)
            manager.requestLocation()
        case .denied, .restricted:
            setState(.denied)
        case .notDetermined:
            break
        default:
            break
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        let latitude = coordinate.latitude
        let longitude = coordinate.longitude
        Task { @MainActor in self.setState(.ready(latitude: latitude, longitude: longitude)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let message = (error as? CLError)?.code == .denied ? "定位没开" : error.localizedDescription
        Task { @MainActor in self.setState(.failed(message)) }
    }
}

// MARK: - 工具页

struct WeatherTool: View {
    let onBack: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 抓完天气要重排每日通知（晨报里要带上「今天有雨」）
    @Query private var entries: [LedgerEntry]

    @State private var locator = CityLocator()
    @State private var snapshot: WeatherSnapshot?
    /// 最新一次抓取的号：只有它能把转圈关掉。旧请求还在跑不影响界面上的「在刷新」。
    @State private var loadingTicket: Int?
    /// 点了定位、还在等系统回坐标。等的时候不算「在联网」，所以不会堵住后面任何一次抓取。
    @State private var wantLocation = false
    /// 定位请求的号：超时兜底用，免得系统弹窗被划掉后一直“等定位”
    @State private var locationTicket = 0
    /// 每次抓取领一个号：只有最新那一次的结果能落到界面上
    @State private var fetchTicket = 0
    @State private var errorText: String?
    @State private var pickingCity = false
    @State private var lastCity: String = WeatherCache.cityName ?? ""

    /// 定位查出来的天气，城市名就叫这个
    private static let hereName = "当前位置"

    private static let deniedHint = "定位被拒了（系统设置 → 隐私与安全性 → 定位服务）。手动选一个城市一样能看。"

    /// 真的在联网（等定位不算）
    private var busy: Bool { loadingTicket != nil }
    /// 联网中，或者还在等定位：两种都显示「正在查天气…」
    private var isWaiting: Bool { busy || wantLocation }

    var body: some View {
        ToolPage(title: "天气", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    if let snapshot {
                        nowCard(snapshot)
                        if isWaiting { waitingLine }
                        dayList(snapshot)
                    } else if isWaiting {
                        BentoPanel {
                            CardLine(showsDivider: false) {
                                HStack(spacing: 10) {
                                    ProgressView()
                                    Text("正在查天气…")
                                        .font(.subheadline)
                                        .foregroundStyle(Ink.secondary)
                                }
                            }
                        }
                    } else {
                        BentoPanel {
                            CardLine(showsDivider: false) {
                                EmptyStateView(
                                    icon: "cloud.sun",
                                    title: "还没有天气",
                                    message: "点「用定位」按你现在的地方查，或者手动选一个城市。"
                                )
                            }
                        }
                    }

                    actionCard

                    if let errorText {
                        Text(errorText)
                            .font(.footnote)
                            .foregroundStyle(Warning.color)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                    }

                    Text("预报来自 open-meteo，只把城市坐标发出去，账本内容一概不上传。下雨或下雪时，「每日提醒」那条摘要会多一句提醒；昨晚抓到的天气超过 20 小时就不再拿来提醒。")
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
            snapshot = WeatherCache.snapshot
            lastCity = WeatherCache.cityName ?? lastCity
            // 定位结果直接从 CityLocator 回调进来，不走 onChange：
            // 重试时同一句 .failed 可能在两次界面更新之间就折回去了。
            locator.onOutcome = { state in handleLocator(state) }
            // 有缓存就顺手刷新一次，没有缓存不自己乱定位，等用户点
            if snapshot != nil { refresh() }
        }
        .sheet(isPresented: $pickingCity) {
            CityPickerSheet(current: lastCity) { city in
                pickingCity = false
                lastCity = city.name
                WeatherCache.setCityName(city.name)
                // 自己选了城市就不再等定位（迟到的坐标在 handleLocator 里会被丢掉）
                wantLocation = false
                fetch(latitude: city.latitude, longitude: city.longitude, city: city.name)
            }
        }
    }

    // MARK: 现在

    private func nowCard(_ snapshot: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(snapshot.city)
                    .font(PaperType.headline)
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                Text("更新于 " + snapshot.updatedAt.clockText)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Ink.tertiary)
            }

            HStack(alignment: .center, spacing: 14) {
                Image(systemName: WeatherCode.icon(snapshot.code))
                    .font(.system(size: 44, weight: .regular))
                    .foregroundStyle(Brand.color)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Int(snapshot.temp.rounded()))°")
                        .font(.system(size: 44, weight: .semibold, design: .rounded))
                        .monospacedDigit()

                    Text(WeatherCode.text(snapshot.code))
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                }

                Spacer(minLength: 0)
            }

            if let today = snapshot.today {
                Text("今天 \(Int(today.low.rounded()))° ~ \(Int(today.high.rounded()))°"
                     + (today.rainChance.map { " · 降水 \($0)%" } ?? ""))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Ink.secondary)
            }

            if !WeatherCache.rainSentence.isEmpty {
                Label(WeatherCache.rainSentence, systemImage: "umbrella")
                    .font(.footnote)
                    .foregroundStyle(Warning.color)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong, radius: Radius.card)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isWaiting ? "正在刷新天气" : "")
    }

    /// 刷新 / 定位中的提示单独成一个元素：上面的卡片是合并元素，
    /// 塞在里面的转圈会被 VoiceOver 吞掉，读屏用户就不知道还在加载。
    private var waitingLine: some View {
        HStack(spacing: 6) {
            ProgressView()
                .controlSize(.mini)
            Text("正在刷新天气")
                .font(.caption)
                .foregroundStyle(Ink.tertiary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("正在刷新天气")
        .accessibilityAddTraits(.updatesFrequently)
        .padding(.horizontal, 4)
    }

    // MARK: 未来三天

    private func dayList(_ snapshot: WeatherSnapshot) -> some View {
        BentoPanel(title: "今天 + 未来 3 天", note: snapshot.days.contains(where: \.rainOrSnow) ? "有雨雪" : nil) {
            ForEach(Array(snapshot.days.enumerated()), id: \.element.id) { index, day in
                CardLine(showsDivider: index < snapshot.days.count - 1) {
                    HStack(spacing: 12) {
                        Text(day.dayName)
                            .font(.body.weight(day.isToday ? .semibold : .regular))
                            .foregroundStyle(.primary)
                            .frame(width: 52, alignment: .leading)

                        Image(systemName: WeatherCode.icon(day.code))
                            .font(.system(size: 17))
                            .foregroundStyle(day.rainOrSnow ? Warning.color : Brand.color)
                            .environment(\.locale, Locale(identifier: "en_US"))
                            .frame(width: 24)
                            .accessibilityHidden(true)

                        Text(WeatherCode.text(day.code))
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                            .lineLimit(1)

                        Spacer(minLength: 8)

                        if let chance = day.rainChance, chance >= 30 {
                            Text("\(chance)%")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(Ink.tertiary)
                        }

                        Text("\(Int(day.low.rounded()))° / \(Int(day.high.rounded()))°")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(day.dayName)，\(WeatherCode.text(day.code))，\(Int(day.low.rounded())) 到 \(Int(day.high.rounded())) 度" + (day.rainChance.map { "，降水 \($0)%" } ?? ""))
                }
            }
        }
    }

    // MARK: 动作

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                Haptics.tap()
                errorText = nil
                startLocating()
            } label: {
                Label("用定位查我这儿", systemImage: "location")
                    .font(PaperType.headline)
                    .foregroundStyle(Color.primary)
                    .frame(minHeight: 48)
                    .frame(maxWidth: .infinity)
                    .glassCard(.light, radius: Radius.card)
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("用定位查天气")

            Button {
                Haptics.tap()
                pickingCity = true
            } label: {
                HStack(spacing: 8) {
                    Label(lastCity.isEmpty ? "手动选城市" : "手动选城市（现在：\(lastCity)）", systemImage: "building.2")
                        .font(PaperType.headline)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Ink.tertiary)
                }
                .frame(minHeight: 48)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .glassCard(.light, radius: Radius.card)
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("手动选城市")

            if snapshot != nil {
                Button("再刷新一次") {
                    Haptics.tap()
                    refresh()
                }
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
                .frame(minHeight: 44)
            }
        }
    }

    /// 系统弹窗被划掉 / 一直不回坐标时不能一直转圈：20 秒没动静就收手，告诉用户手动选
    private func armLocationTimeout(_ ticket: Int) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(20))
            guard wantLocation, ticket == locationTicket else { return }
            wantLocation = false
            errorText = "没等到定位结果。手机可能还没允许定位，手动选一个城市一样能看。"
        }
    }

    /// 有缓存时刷新：城市就按上次那个来；「当前位置」用存下来的那一对坐标
    private func refresh() {
        if lastCity == Self.hereName {
            if let coordinate = WeatherCache.locatedCoordinate {
                errorText = nil
                fetch(latitude: coordinate.latitude, longitude: coordinate.longitude, city: Self.hereName)
            } else {
                // 旧版本存过「当前位置」这个名字、却没存坐标：
                // WeatherCity.named("当前位置") 也查不到，什么都不做就成了「点刷新没反应」。
                // 这里直接再要一次定位，等定位时至少还有转圈可看。
                errorText = nil
                startLocating()
            }
            return
        }
        if let city = WeatherCity.named(lastCity) {
            errorText = nil
            fetch(latitude: city.latitude, longitude: city.longitude, city: city.name)
            return
        }
        // 名字认不出来（旧值 / 空值）：说清楚，别让「再刷新一次」看着没动静
        if !lastCity.isEmpty {
            errorText = "认不出「\(lastCity)」这个城市，手动选一个。"
        }
    }

    /// 要一次定位：只记「在等定位」，不算「在联网」，不会堵住后面任何一次抓取。
    /// 结果由 CityLocator.onOutcome 直接回调进 handleLocator，不赌 onChange 会触发。
    private func startLocating() {
        locationTicket += 1
        let ticket = locationTicket
        wantLocation = true
        locator.request()
        armLocationTimeout(ticket)
    }

    /// 定位的终态：拿到坐标 / 被拒 / 失败
    private func handleLocator(_ state: CityLocator.LocoState) {
        switch state {
        case .ready(let latitude, let longitude):
            // 等定位时用户已经自己选了城市：这份迟到的坐标就不要了，
            // 免得把城市列表里的选择盖掉
            guard wantLocation else { return }
            wantLocation = false
            errorText = nil
            // 坐标存下来：之后「再刷新一次」和下次开 App 都用这一对，
            // 不然城市名「当前位置」在表里查不到，缓存就再也刷不新了
            WeatherCache.saveLocated(latitude: latitude, longitude: longitude)
            lastCity = Self.hereName
            fetch(latitude: latitude, longitude: longitude, city: Self.hereName)
        case .denied:
            wantLocation = false
            errorText = Self.deniedHint
        case .failed(let message):
            wantLocation = false
            errorText = "定位没成功：\(message)。手动选城市吧。"
        case .idle, .asking:
            break
        }
    }

    private func fetch(latitude: Double, longitude: Double, city: String) {
        // 不拦新的请求：谁最后发起谁算数（ticket 决定结果落不落地），
        // 所以「等定位时又点了刷新」「刷新途中选了城市」都不会被静默丢掉。
        fetchTicket += 1
        let ticket = fetchTicket
        loadingTicket = ticket
        errorText = nil

        Task { @MainActor in
            // 只有最新那一次能把转圈关掉；先发起的旧请求晚回来也不影响界面
            defer { if loadingTicket == ticket { loadingTicket = nil } }
            do {
                let fresh = try await WeatherService.fetch(latitude: latitude, longitude: longitude, city: city)
                guard ticket == fetchTicket else { return }
                WeatherCache.save(fresh)
                withAnimation(reduceMotion ? nil : Motion.spring) { snapshot = fresh }
                Haptics.success()
                // 今天会不会下雨变了：把每日摘要重排一遍（同 id 覆盖，不会多出一条）
                MorningBrief.sync(entries: entries)
            } catch {
                guard ticket == fetchTicket else { return }
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                errorText = message
                Haptics.warning()
            }
        }
    }
}

// MARK: - 选城市

struct CityPickerSheet: View {
    let current: String
    let onPick: (WeatherCity) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var results: [WeatherCity] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return WeatherCity.all }
        return WeatherCity.all.filter { $0.name.contains(trimmed) }
    }

    var body: some View {
        NavigationStack {
            List {
                if results.isEmpty {
                    Section {
                        Text("表里没有「\(query)」，换一个字试试。")
                            .font(.subheadline)
                            .foregroundStyle(Ink.secondary)
                    }
                } else {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, city in
                        Button {
                            Haptics.tap()
                            onPick(city)
                        } label: {
                            HStack(spacing: 8) {
                                Text(city.name)
                                    .foregroundStyle(.primary)
                                Spacer(minLength: 8)
                                if city.name == current {
                                    Image(systemName: "checkmark")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Brand.color)
                                }
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .cardRow(top: index == 0, bottom: index == results.count - 1)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Radius.gap)
            .paperBackground()
            .navigationTitle("选城市")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "找城市")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}
