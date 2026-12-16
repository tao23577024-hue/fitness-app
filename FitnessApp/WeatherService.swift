import Foundation
import CoreLocation

// MARK: - 自动天气（CoreLocation 定位 + Open-Meteo，无手动选择、无需 API Key）
//
// 流程：请求定位授权 → 一次性定位 → 逆地理取城市名 →
// GET https://api.open-meteo.com/v1/forecast?latitude=&longitude=
//     &current=temperature_2m,weather_code,precipitation,wind_speed_10m&timezone=auto
// weather_code / 降水 / 风速映射到 晴 / 多云 / 雨小中大 / 雪小中大 / 风小中大 / 夜晚，
// 对应动画编号 7 / 8 / 9 / 10 / 11 / 12。
// 定位拒绝、失败或网络失败：state = .unavailable(小字提示)，首页回退日常动画轮播。
// 注意：Info.plist 需有 NSLocationWhenInUseUsageDescription，否则系统直接拒绝授权。

/// 天气类别（与动画编号一一对应）
enum BuddyWeatherKind: Equatable {
    case sunny                  // 7 晴
    case cloudy                 // 8 多云
    case rain(BuddyIntensity)   // 9 雨 小/中/大
    case snow(BuddyIntensity)   // 10 雪 小/中/大
    case wind(BuddyIntensity)   // 11 风 小/中/大
    case night                  // 12 夜晚

    var anim: BuddyAnim {
        switch self {
        case .sunny: return .qing
        case .cloudy: return .duoyun
        case .rain: return .yu
        case .snow: return .xue
        case .wind: return .feng
        case .night: return .yewan
        }
    }

    var intensity: BuddyIntensity? {
        switch self {
        case .rain(let tier), .snow(let tier), .wind(let tier): return tier
        case .sunny, .cloudy, .night: return nil
        }
    }

    var label: String {
        switch self {
        case .sunny: return "晴"
        case .cloudy: return "多云"
        case .rain(let tier): return "\(tier.label)雨"
        case .snow(let tier): return "\(tier.label)雪"
        case .wind(let tier): return "\(tier.label)风"
        case .night: return "夜晚"
        }
    }

    var symbol: String {
        switch self {
        case .sunny: return "sun.max.fill"
        case .cloudy: return "cloud.fill"
        case .rain: return "cloud.rain.fill"
        case .snow: return "cloud.snow.fill"
        case .wind: return "wind"
        case .night: return "moon.stars.fill"
        }
    }
}

struct BuddyWeatherSnapshot: Equatable {
    var city: String
    var temperatureC: Double
    var kind: BuddyWeatherKind
    var weatherCode: Int
    var precipitationMm: Double
    var windKmh: Double
    var updatedAt: Date

    /// 顶部显示：「阜阳 · 晴 24°」
    var headline: String {
        "\(city) · \(kind.label) \(Int(temperatureC.rounded()))°"
    }
}

@MainActor
final class WeatherService: NSObject, ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case ready(BuddyWeatherSnapshot)
        /// 定位拒绝/失败/网络失败：小字提示，动画回退日常轮播
        case unavailable(String)
    }

    @Published private(set) var state: State = .idle

    var snapshot: BuddyWeatherSnapshot? {
        if case .ready(let snap) = state { return snap }
        return nil
    }

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var lastFetchAt: Date?
    private var timeoutTask: Task<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    /// 首页出现时调用：已授权直接定位，未决定则弹系统授权框；
    /// 30 分钟内已有结果不重复请求。
    func start() {
        if case .ready = state,
           let last = lastFetchAt, Date().timeIntervalSince(last) < 30 * 60 {
            return
        }
        if case .loading = state { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            state = .loading
            manager.requestWhenInUseAuthorization()
            armTimeout()
        case .authorizedWhenInUse, .authorizedAlways:
            state = .loading
            manager.requestLocation()
            armTimeout()
        case .denied, .restricted:
            state = .unavailable("定位未开启，显示日常动画")
        @unknown default:
            state = .unavailable("定位不可用，显示日常动画")
        }
    }

    /// 定位迟迟不回（室内弱信号等）时超时回退，不让顶部一直转圈
    private func armTimeout() {
        timeoutTask?.cancel()
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled, let self else { return }
            if case .loading = self.state {
                self.state = .unavailable("定位超时，显示日常动画")
            }
        }
    }

    private func fetchWeather(at location: CLLocation) async {
        // 城市名（逆地理）与天气请求并行，互不阻塞
        async let cityTask = cityName(for: location)
        do {
            let snap = try await requestOpenMeteo(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude)
            let city = await cityTask
            timeoutTask?.cancel()
            lastFetchAt = Date()
            state = .ready(BuddyWeatherSnapshot(
                city: city,
                temperatureC: snap.temperature,
                kind: Self.kind(weatherCode: snap.code,
                                precipitationMm: snap.precipitation,
                                windKmh: snap.windKmh,
                                temperatureC: snap.temperature,
                                hour: snap.hour),
                weatherCode: snap.code,
                precipitationMm: snap.precipitation,
                windKmh: snap.windKmh,
                updatedAt: Date()))
        } catch {
            timeoutTask?.cancel()
            state = .unavailable("天气获取失败，显示日常动画")
        }
    }

    private func cityName(for location: CLLocation) async -> String {
        let placemarks = try? await geocoder.reverseGeocodeLocation(
            location, preferredLocale: Locale(identifier: "zh_CN"))
        guard let place = placemarks?.first else { return "当前位置" }
        return place.locality ?? place.subLocality
            ?? place.administrativeArea ?? "当前位置"
    }

    private struct OpenMeteoCurrent: Decodable {
        struct Current: Decodable {
            var time: String
            var temperature_2m: Double
            var weather_code: Int
            var precipitation: Double
            var wind_speed_10m: Double
        }
        var current: Current
    }

    private func requestOpenMeteo(latitude: Double, longitude: Double) async throws
        -> (temperature: Double, code: Int, precipitation: Double, windKmh: Double, hour: Int)
    {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current",
                         value: "temperature_2m,weather_code,precipitation,wind_speed_10m"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        guard let url = components.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        let decoded = try JSONDecoder().decode(OpenMeteoCurrent.self, from: data)
        let current = decoded.current
        // current.time 形如 "2026-12-16T19:30"（定位地时区），取小时判夜晚
        let hour = current.time.split(separator: "T").last
            .flatMap { Int($0.prefix(2)) }
            ?? Calendar.current.component(.hour, from: Date())
        return (current.temperature_2m, current.weather_code,
                current.precipitation, current.wind_speed_10m, hour)
    }

    // MARK: - 映射：weather_code（WMO）/ 降水 / 风速 → 类别与三档强度
    //
    // 优先级：雪 > 雨 > 风（≥20km/h 才算风）> 夜晚 > 晴/多云。
    // 即夜里下雨播雨天动画，夜里无特殊天气播夜晚动画。
    static func kind(weatherCode code: Int, precipitationMm precip: Double,
                     windKmh wind: Double, temperatureC temp: Double,
                     hour: Int) -> BuddyWeatherKind {
        let snowCodes: Set<Int> = [71, 73, 75, 77, 85, 86]
        let rainCodes: Set<Int> = [51, 53, 55, 56, 57, 61, 63, 65, 66, 67,
                                   80, 81, 82, 95, 96, 99]
        let isNight = hour < 6 || hour >= 19

        if snowCodes.contains(code) {
            return .snow(snowTier(code: code, precipitationMm: precip))
        }
        if rainCodes.contains(code) {
            return .rain(rainTier(code: code, precipitationMm: precip))
        }
        // code 说没雨但实际有降水（数据不一致时以降水为准）
        if precip >= 0.1 {
            if temp <= 1 {
                return .snow(snowTier(code: code, precipitationMm: precip))
            }
            return .rain(rainTier(code: code, precipitationMm: precip))
        }
        if wind >= 20 {
            return .wind(windTier(windKmh: wind))
        }
        if isNight { return .night }
        // 0 晴，1 大部晴 → 晴；2 局部多云，3 阴，45/48 雾 → 多云
        return (code == 0 || code == 1) ? .sunny : .cloudy
    }

    /// 雨档：取 code 档与降水量档的较高者
    private static func rainTier(code: Int, precipitationMm precip: Double) -> BuddyIntensity {
        let codeTier: BuddyIntensity
        switch code {
        case 65, 67, 82, 96, 99: codeTier = .large      // 大雨/暴雨/冰雹雷暴
        case 53, 55, 57, 63, 66, 81, 95: codeTier = .medium // 中雨/毛毛雨偏大/雷暴
        default: codeTier = .small                       // 51/56/61/80 小雨
        }
        let precipTier: BuddyIntensity = precip >= 4 ? .large
            : (precip >= 1 ? .medium : .small)
        return maxTier(codeTier, precipTier)
    }

    /// 雪档：同上（降水为融雪水当量，阈值更低）
    private static func snowTier(code: Int, precipitationMm precip: Double) -> BuddyIntensity {
        let codeTier: BuddyIntensity
        switch code {
        case 75, 86: codeTier = .large   // 大雪
        case 73: codeTier = .medium      // 中雪
        default: codeTier = .small       // 71/77/85 小雪/雪粒
        }
        let precipTier: BuddyIntensity = precip >= 1.5 ? .large
            : (precip >= 0.5 ? .medium : .small)
        return maxTier(codeTier, precipTier)
    }

    /// 风档（km/h）：小风 20–34，中风 35–54，大风 ≥55
    private static func windTier(windKmh wind: Double) -> BuddyIntensity {
        if wind >= 55 { return .large }
        if wind >= 35 { return .medium }
        return .small
    }

    private static func maxTier(_ a: BuddyIntensity, _ b: BuddyIntensity) -> BuddyIntensity {
        let order: [BuddyIntensity] = [.small, .medium, .large]
        return order[max(order.firstIndex(of: a) ?? 0,
                         order.firstIndex(of: b) ?? 0)]
    }
}

// MARK: - CLLocationManagerDelegate（回调在主线程，类本身 @MainActor）

extension WeatherService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                if case .loading = self.state {
                    self.manager.requestLocation()
                }
            case .denied, .restricted:
                self.timeoutTask?.cancel()
                self.state = .unavailable("定位未开启，显示日常动画")
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            await self.fetchWeather(at: location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didFailWithError error: Error) {
        Task { @MainActor in
            // 授权阶段的失败已由 authorization 回调处理，这里只处理定位本身失败
            if case .loading = self.state {
                self.timeoutTask?.cancel()
                self.state = .unavailable("定位失败，显示日常动画")
            }
        }
    }
}
