import Combine
import CoreLocation
import Foundation
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Custom Measurement Units (shared with Widgets via App Group)

enum TempUnitChoice: String, CaseIterable, Identifiable, Codable, Sendable {
    case auto, celsius, fahrenheit
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: "System"
        case .celsius: "Celsius (°C)"
        case .fahrenheit: "Fahrenheit (°F)"
        }
    }
    var shortTitle: String {
        switch self {
        case .auto: resolvedUnit == .fahrenheit ? "°F" : "°C"
        case .celsius: "°C"
        case .fahrenheit: "°F"
        }
    }
    var resolvedUnit: UnitTemperature {
        switch self {
        case .celsius: .celsius
        case .fahrenheit: .fahrenheit
        case .auto: Locale.current.measurementSystem == .us ? .fahrenheit : .celsius
        }
    }
}

enum WindUnitChoice: String, CaseIterable, Identifiable, Codable, Sendable {
    case kmh, mph, ms, knots
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .kmh: "km/h"
        case .mph: "mph"
        case .ms: "m/s"
        case .knots: "kn"
        }
    }
    func convert(kmh: Double) -> Double {
        switch self {
        case .kmh: kmh
        case .mph: kmh * 0.621_371
        case .ms: kmh / 3.6
        case .knots: kmh * 0.539_957
        }
    }
}

enum RainUnitChoice: String, CaseIterable, Identifiable, Codable, Sendable {
    case mm, inches
    var id: String { rawValue }
    var symbol: String { self == .mm ? "mm" : "in" }
    func convert(mm: Double) -> Double {
        self == .mm ? mm : mm / 25.4
    }
}

enum PressureUnitChoice: String, CaseIterable, Identifiable, Codable, Sendable {
    case kpa, hpa, inhg, mmhg
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .kpa: "kPa"
        case .hpa: "hPa"
        case .inhg: "inHg"
        case .mmhg: "mmHg"
        }
    }
    func convert(hpa: Double) -> Double {
        switch self {
        case .kpa: hpa / 10.0
        case .hpa: hpa
        case .inhg: hpa * 0.029_53
        case .mmhg: hpa * 0.750_062
        }
    }
}

enum DistanceUnitChoice: String, CaseIterable, Identifiable, Codable, Sendable {
    case km, miles
    var id: String { rawValue }
    var symbol: String { self == .km ? "km" : "mi" }
    func convert(km: Double) -> Double {
        self == .km ? km : km * 0.621_371
    }
}

enum WeightUnitChoice: String, CaseIterable, Identifiable, Codable, Sendable {
    case kg, lb
    var id: String { rawValue }
    var symbol: String { rawValue }
    func convert(kg: Double) -> Double {
        self == .kg ? kg : kg * 2.204_62
    }
    func toKilograms(_ value: Double) -> Double {
        self == .kg ? value : value / 2.204_62
    }
}

enum WaterUnitChoice: String, CaseIterable, Identifiable, Codable, Sendable {
    case ml, oz
    var id: String { rawValue }
    var symbol: String { self == .ml ? "mL" : "fl oz" }
    func convert(ml: Double) -> Double {
        self == .ml ? ml : ml / 29.573_5
    }
}

struct MeasurementPrefs: Codable, Equatable, Sendable {
    static let storageKey = "h2_measurement_prefs_v1"

    var temperature: TempUnitChoice = .auto
    var wind: WindUnitChoice = .kmh
    var rain: RainUnitChoice = .mm
    var pressure: PressureUnitChoice = .kpa
    var distance: DistanceUnitChoice = .km
    var weight: WeightUnitChoice = .kg
    var water: WaterUnitChoice = .ml

    static var current: MeasurementPrefs {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(MeasurementPrefs.self, from: data) {
            return decoded
        }
        if let shared = UserDefaults(suiteName: BudgetSharedConstants.appGroupID),
           let data = shared.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(MeasurementPrefs.self, from: data) {
            return decoded
        }
        return MeasurementPrefs()
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
        UserDefaults(suiteName: BudgetSharedConstants.appGroupID)?.set(data, forKey: Self.storageKey)
    }

    func temperatureValue(_ celsius: Double) -> Double {
        Measurement(value: celsius, unit: UnitTemperature.celsius).converted(to: temperature.resolvedUnit).value
    }

    func formatTemperature(_ celsius: Double) -> String {
        let val = temperatureValue(celsius)
        return "\(Int(val.rounded()))°"
    }

    func formatTemperatureDetailed(_ celsius: Double) -> String {
        let val = temperatureValue(celsius)
        return "\(Int(val.rounded()))\(temperature.shortTitle)"
    }

    func formatWind(_ kmh: Double) -> String {
        "\(Int(wind.convert(kmh: kmh).rounded())) \(wind.symbol)"
    }

    func formatRain(_ mm: Double) -> String {
        let converted = rain.convert(mm: mm)
        let precision = rain == .mm ? (0...1) : (0...2)
        return "\(converted.formatted(.number.precision(.fractionLength(precision)))) \(rain.symbol)"
    }

    func formatPressure(_ hpa: Double) -> String {
        let converted = pressure.convert(hpa: hpa)
        let digits: Int
        switch pressure {
        case .kpa: digits = 1
        case .inhg: digits = 2
        case .hpa, .mmhg: digits = 0
        }
        return "\(converted.formatted(.number.precision(.fractionLength(digits)))) \(pressure.symbol)"
    }

    func formatDistance(_ km: Double) -> String {
        let converted = distance.convert(km: km)
        return "\(converted.formatted(.number.precision(.fractionLength(0...1)))) \(distance.symbol)"
    }

    func formatWeight(_ kg: Double) -> String {
        let converted = weight.convert(kg: kg)
        return "\(converted.formatted(.number.precision(.fractionLength(0...1)))) \(weight.symbol)"
    }

    func formatWater(_ ml: Double) -> String {
        let converted = water.convert(ml: ml)
        return "\(Int(converted.rounded())) \(water.symbol)"
    }
}

@MainActor
final class MeasurementStore: ObservableObject {
    static let shared = MeasurementStore()

    @Published var prefs: MeasurementPrefs {
        didSet {
            prefs.save()
            NotificationCenter.default.post(name: .h2MeasurementsChanged, object: nil)
            #if canImport(WidgetKit) && !os(tvOS)
            WidgetCenter.shared.reloadTimelines(ofKind: "WeatherWidget")
            WidgetCenter.shared.reloadTimelines(ofKind: "BodyWidget")
            #endif
        }
    }

    private init() {
        let loaded = MeasurementPrefs.current
        self.prefs = loaded
        if UserDefaults(suiteName: BudgetSharedConstants.appGroupID)?.data(forKey: MeasurementPrefs.storageKey) == nil {
            loaded.save()
        }
    }

    func applyMetricPreset() {
        prefs = MeasurementPrefs(temperature: .celsius, wind: .kmh, rain: .mm, pressure: .kpa, distance: .km, weight: .kg, water: .ml)
    }

    func applyImperialPreset() {
        prefs = MeasurementPrefs(temperature: .fahrenheit, wind: .mph, rain: .inches, pressure: .inhg, distance: .miles, weight: .lb, water: .oz)
    }
}

extension Notification.Name {
    static let h2MeasurementsChanged = Notification.Name("h2MeasurementsChanged")
}

// MARK: - World Weather Places

nonisolated struct SavedWeatherPlace: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String
    var name: String
    var subtitle: String
    var latitude: Double
    var longitude: Double
    var timeZoneIdentifier: String?
    var nickname: String? = nil
    var isPinnedHome: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, name, subtitle, latitude, longitude, timeZoneIdentifier, nickname, isPinnedHome
    }

    init(
        id: String,
        name: String,
        subtitle: String,
        latitude: Double,
        longitude: Double,
        timeZoneIdentifier: String? = nil,
        nickname: String? = nil,
        isPinnedHome: Bool = false
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.latitude = latitude
        self.longitude = longitude
        self.timeZoneIdentifier = timeZoneIdentifier
        self.nickname = nickname
        self.isPinnedHome = isPinnedHome
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        latitude = try c.decode(Double.self, forKey: .latitude)
        longitude = try c.decode(Double.self, forKey: .longitude)
        timeZoneIdentifier = try c.decodeIfPresent(String.self, forKey: .timeZoneIdentifier)
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
        isPinnedHome = try c.decodeIfPresent(Bool.self, forKey: .isPinnedHome) ?? false
    }

    var displayName: String {
        let trimmed = (nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? name : trimmed
    }

    var timeZone: TimeZone {
        if let timeZoneIdentifier, let tz = TimeZone(identifier: timeZoneIdentifier) {
            return tz
        }
        return .current
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    static let presets: [SavedWeatherPlace] = [
        SavedWeatherPlace(id: "preset-toronto", name: "Toronto", subtitle: "Canada", latitude: 43.6532, longitude: -79.3832, timeZoneIdentifier: "America/Toronto"),
        SavedWeatherPlace(id: "preset-makkah", name: "Makkah", subtitle: "Saudi Arabia", latitude: 21.4225, longitude: 39.8262, timeZoneIdentifier: "Asia/Riyadh"),
        SavedWeatherPlace(id: "preset-madinah", name: "Madinah", subtitle: "Saudi Arabia", latitude: 24.4672, longitude: 39.6112, timeZoneIdentifier: "Asia/Riyadh"),
        SavedWeatherPlace(id: "preset-dubai", name: "Dubai", subtitle: "United Arab Emirates", latitude: 25.2048, longitude: 55.2708, timeZoneIdentifier: "Asia/Dubai"),
        SavedWeatherPlace(id: "preset-london", name: "London", subtitle: "United Kingdom", latitude: 51.5072, longitude: -0.1276, timeZoneIdentifier: "Europe/London"),
        SavedWeatherPlace(id: "preset-newyork", name: "New York", subtitle: "United States", latitude: 40.7128, longitude: -74.0060, timeZoneIdentifier: "America/New_York"),
        SavedWeatherPlace(id: "preset-tokyo", name: "Tokyo", subtitle: "Japan", latitude: 35.6762, longitude: 139.6503, timeZoneIdentifier: "Asia/Tokyo"),
        SavedWeatherPlace(id: "preset-cairo", name: "Cairo", subtitle: "Egypt", latitude: 30.0444, longitude: 31.2357, timeZoneIdentifier: "Africa/Cairo"),
        SavedWeatherPlace(id: "preset-istanbul", name: "Istanbul", subtitle: "Türkiye", latitude: 41.0082, longitude: 28.9784, timeZoneIdentifier: "Europe/Istanbul"),
        SavedWeatherPlace(id: "preset-sydney", name: "Sydney", subtitle: "Australia", latitude: -33.8688, longitude: 151.2093, timeZoneIdentifier: "Australia/Sydney")
    ]
}

// MARK: - Rich Weather Calculations & Detail Models

nonisolated enum WeatherDetailMetric: String, Identifiable, CaseIterable, Sendable {
    case feelsLike, uv, wind, rain, sun, moon, humidity, pressure, dewPoint, clouds
    var id: String { rawValue }

    var title: String {
        switch self {
        case .feelsLike: "Feels like"
        case .uv: "UV index"
        case .wind: "Wind"
        case .rain: "Rain & snow"
        case .sun: "Sun & daylight"
        case .moon: "Moon & sky"
        case .humidity: "Humidity"
        case .pressure: "Pressure"
        case .dewPoint: "Dew point"
        case .clouds: "Clouds & fog"
        }
    }

    var icon: String {
        switch self {
        case .feelsLike: "thermometer.medium"
        case .uv: "sun.max.fill"
        case .wind: "wind"
        case .rain: "drop.fill"
        case .sun: "sunrise.fill"
        case .moon: "moon.stars.fill"
        case .humidity: "humidity.fill"
        case .pressure: "gauge.with.dots.needle.50percent"
        case .dewPoint: "drop.degreesign.fill"
        case .clouds: "cloud.fill"
        }
    }

    var tint: Color {
        switch self {
        case .feelsLike: .orange
        case .uv: .yellow
        case .wind: .mint
        case .rain: .cyan
        case .sun: .orange
        case .moon: .yellow
        case .humidity: .blue
        case .pressure: .purple
        case .dewPoint: .teal
        case .clouds: .gray
        }
    }
}

nonisolated struct SolarSchedule: Equatable, Sendable {
    var dawn: Date
    var sunrise: Date
    var goldenMorningEnd: Date
    var solarNoon: Date
    var goldenEveningStart: Date
    var sunset: Date
    var dusk: Date
    var daylightSeconds: TimeInterval
    var deltaVsTomorrowSeconds: TimeInterval

    static func compute(
        sunrise: Date,
        sunset: Date,
        tomorrowSunrise: Date?,
        tomorrowSunset: Date?
    ) -> SolarSchedule {
        let daylight = max(0, sunset.timeIntervalSince(sunrise))
        let noon = sunrise.addingTimeInterval(daylight / 2)
        let golden: TimeInterval = min(48 * 60, daylight * 0.14)
        let twilight: TimeInterval = 32 * 60
        let delta: TimeInterval
        if let tr = tomorrowSunrise, let ts = tomorrowSunset {
            delta = ts.timeIntervalSince(tr) - daylight
        } else {
            delta = 0
        }
        return SolarSchedule(
            dawn: sunrise.addingTimeInterval(-twilight),
            sunrise: sunrise,
            goldenMorningEnd: sunrise.addingTimeInterval(golden),
            solarNoon: noon,
            goldenEveningStart: sunset.addingTimeInterval(-golden),
            sunset: sunset,
            dusk: sunset.addingTimeInterval(twilight),
            daylightSeconds: daylight,
            deltaVsTomorrowSeconds: delta
        )
    }
}

nonisolated struct LunarDayPoint: Identifiable, Equatable, Sendable {
    var dayOffset: Int
    var date: Date
    var illuminationPercent: Double
    var phaseFraction: Double
    var id: Int { dayOffset }
}

nonisolated struct OutdoorReadinessItem: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var icon: String
    var score: Int
    var verdict: String
}

enum WeatherProMath {
    static let synodicMonthDays = 29.530_588_853

    static func moonIlluminationPercent(phase: Double) -> Double {
        (1 - cos(phase * 2 * .pi)) / 2 * 100
    }

    static func daysUntilFullMoon(from date: Date = Date()) -> Double {
        let p = WeatherMath.moon(date)
        let delta = p <= 0.5 ? (0.5 - p) : (1.5 - p)
        return delta * synodicMonthDays
    }

    static func daysUntilNewMoon(from date: Date = Date()) -> Double {
        let p = WeatherMath.moon(date)
        return (1.0 - p) * synodicMonthDays
    }

    static func lunarCycleCurve(from start: Date = Date(), days: Int = 30) -> [LunarDayPoint] {
        (0..<days).map { offset in
            let date = start.addingTimeInterval(Double(offset) * 86_400)
            let phase = WeatherMath.moon(date)
            return LunarDayPoint(
                dayOffset: offset,
                date: date,
                illuminationPercent: moonIlluminationPercent(phase: phase),
                phaseFraction: phase
            )
        }
    }

    static func beaufort(kmh: Double) -> (level: Int, title: String, note: String) {
        switch kmh {
        case ..<2: (0, "Calm", "Smoke rises straight up")
        case ..<6: (1, "Light air", "Direction shown by smoke drift")
        case ..<12: (2, "Light breeze", "Felt gently on your face")
        case ..<20: (3, "Gentle breeze", "Leaves & small twigs in motion")
        case ..<29: (4, "Moderate breeze", "Raises dust & loose paper")
        case ..<39: (5, "Fresh breeze", "Small leafy trees sway")
        case ..<50: (6, "Strong breeze", "Umbrellas hard to hold")
        case ..<62: (7, "High wind", "Whole trees sway; effort to walk")
        case ..<75: (8, "Gale", "Twigs break off trees")
        default: (9, "Storm wind", "Outdoor structures feel strong gusts")
        }
    }

    static func uvAdvice(uv: Double) -> (label: String, safeMinutes: String, tip: String) {
        switch uv.rounded() {
        case ..<3: ("Low", "60+ min", "Minimal protection needed.")
        case ..<6: ("Moderate", "35–45 min", "Wear SPF 30+ & sunglasses around midday.")
        case ..<8: ("High", "20–30 min", "Seek shade midday; SPF 30+, hat & sleeves.")
        case ..<11: ("Very high", "10–15 min", "Avoid direct midday sun; reapply SPF 50+.")
        default: ("Extreme", "<10 min", "Unprotected skin burns rapidly; stay indoors midday.")
        }
    }

    static func dewComfort(celsius: Double) -> (zone: String, note: String) {
        switch celsius {
        case ..<0: ("Very dry", "Crisp winter air. Hydrate & use moisturizer.")
        case ..<10: ("Dry & fresh", "Fresh air with almost no mugginess.")
        case ..<16: ("Comfortable", "Ideal moisture balance outdoors.")
        case ..<20: ("Slightly humid", "Warm air feels noticeably softer.")
        default: ("Muggy", "High moisture slows cooling sweat.")
        }
    }

    static func outdoorReadiness(for hour: HangoutWeather.Hour) -> [OutdoorReadinessItem] {
        var runScore = 95
        if hour.rain >= 0.4 { runScore -= 35 }
        if hour.temperature < -10 || hour.temperature > 30 { runScore -= 30 }
        if hour.wind > 35 { runScore -= 20 }
        if (hour.humidity ?? 50) > 85 && hour.temperature > 22 { runScore -= 15 }
        runScore = max(10, min(100, runScore))

        var hangoutScore = 95
        if hour.isWet { hangoutScore -= 45 }
        if hour.temperature < 4 || hour.temperature > 33 { hangoutScore -= 25 }
        if hour.wind > 30 { hangoutScore -= 20 }
        hangoutScore = max(10, min(100, hangoutScore))

        let clouds = hour.clouds ?? 50
        let fog = hour.fog ?? 0
        let skyScore = max(10, min(100, Int((100 - clouds * 0.85 - fog * 0.4).rounded())))

        var roadScore = 98
        if hour.rain > 1.2 || hour.symbol.contains("snow") || hour.symbol.contains("sleet") { roadScore -= 40 }
        else if hour.rain > 0.1 { roadScore -= 15 }
        if fog > 25 { roadScore -= 25 }
        if hour.wind > 50 { roadScore -= 15 }
        roadScore = max(15, min(100, roadScore))

        return [
            OutdoorReadinessItem(
                id: "run",
                title: "Outdoor run",
                icon: "figure.run",
                score: runScore,
                verdict: runScore >= 75 ? "Great pace conditions" : runScore >= 45 ? "Dress for the weather" : "Better indoors"
            ),
            OutdoorReadinessItem(
                id: "hangout",
                title: "Patio & walk",
                icon: "cup.and.saucer.fill",
                score: hangoutScore,
                verdict: hangoutScore >= 75 ? "Comfortable outside" : hangoutScore >= 45 ? "Bring a layer" : "Pick an indoor spot"
            ),
            OutdoorReadinessItem(
                id: "sky",
                title: "Clear sky",
                icon: "sparkles",
                score: skyScore,
                verdict: skyScore >= 70 ? "Wide open visibility" : skyScore >= 40 ? "Broken cloud cover" : "Mostly overcast"
            ),
            OutdoorReadinessItem(
                id: "road",
                title: "Road grip",
                icon: "car.fill",
                score: roadScore,
                verdict: roadScore >= 80 ? "Dry pavement ahead" : roadScore >= 55 ? "Watch wet spots" : "Leave extra stopping room"
            )
        ]
    }
}
