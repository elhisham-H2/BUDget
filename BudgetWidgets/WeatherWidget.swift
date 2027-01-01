import AppIntents
import SwiftUI
import WidgetKit

struct WeatherEntry: TimelineEntry {
    struct Hour: Hashable { var time: Date, temperature: Double, symbol: String; var feels: Double?; var windKmh: Double? = nil; var humidityPct: Double? = nil }
    struct Day: Hashable { var date: Date, low: Double, high: Double, symbol: String }
    let date: Date
    let hours: [Hour]
    var days: [Day] = []
    var isSetUp = true
    var placeName: String = ""
    var timeZoneID: String = TimeZone.current.identifier
    var unitOverride: String? = nil
    var layoutStyle: WidgetStudioConfig.WeatherStyle = WidgetStudioConfig.load().weatherStyle
    var now: Hour? { hours.first }

    var timeZone: TimeZone {
        TimeZone(identifier: timeZoneID) ?? .current
    }

    var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal
    }

    static func days(_ hours: [Hour], calendar: Calendar = .current) -> [Day] {
        Dictionary(grouping: hours) { calendar.startOfDay(for: $0.time) }.compactMap { day, found in
            guard let low = found.map(\.temperature).min(), let high = found.map(\.temperature).max(), let noon = found.min(by: { abs($0.time.timeIntervalSince(day) - 46_800) < abs($1.time.timeIntervalSince(day) - 46_800) }) else { return nil }
            return Day(date: day, low: low, high: high, symbol: noon.symbol)
        }
        .sorted { $0.date < $1.date }
    }

    /// The same sums as the Weather page.
    static func feels(_ temperature: Double, wind: Double, dewPoint: Double?) -> Double {
        if temperature <= 10, wind >= 5 { let push = pow(wind, 0.16); return min(temperature, 13.12 + 0.6215 * temperature - 11.37 * push + 0.3965 * temperature * push) }
        if temperature >= 20, let dewPoint { return max(temperature, temperature + 0.5555 * (6.11 * exp(5_417.753 * (1 / 273.16 - 1 / (273.15 + dewPoint))) - 10)) }
        return temperature
    }

    static func icon(_ symbol: String) -> String {
        let night = symbol.hasSuffix("_night")
        if symbol.contains("thunder") { return "cloud.bolt.rain.fill" }
        if symbol.contains("snow") || symbol.contains("sleet") { return "cloud.snow.fill" }
        if symbol.contains("rain") { return "cloud.rain.fill" }
        if symbol.hasPrefix("fog") { return "cloud.fog.fill" }
        if symbol.hasPrefix("clearsky") { return night ? "moon.stars.fill" : "sun.max.fill" }
        if symbol.hasPrefix("fair") || symbol.hasPrefix("partlycloudy") { return night ? "cloud.moon.fill" : "cloud.sun.fill" }
        return "cloud.fill"
    }
}

/// Gets its own forecast, so it stays right even when BUDget hasn't been opened. Only a spot about 1 km wide is sent.
struct WeatherProvider: AppIntentTimelineProvider {
    private static func sample(_ now: Date) -> [WeatherEntry.Hour] {
        let start = Calendar.current.dateInterval(of: .hour, for: now)?.start ?? now
        return (0..<8).map { .init(time: start.addingTimeInterval(Double($0) * 3_600), temperature: [2, 3, 4, 4, 3, 1, 0, -1][$0], symbol: ["partlycloudy_day", "fair_day", "clearsky_day", "clearsky_day", "cloudy", "lightsnow", "lightsnow", "cloudy"][$0]) }
    }

    private struct ResolvedTarget {
        var latitude: Double
        var longitude: Double
        var placeName: String
        var timeZoneID: String
    }

    private static func resolveTarget(for configuration: WeatherWidgetConfigIntent) -> ResolvedTarget? {
        if let loc = configuration.location, loc.id != "__current__" {
            return ResolvedTarget(
                latitude: loc.latitude,
                longitude: loc.longitude,
                placeName: loc.name,
                timeZoneID: loc.timeZoneIdentifier
            )
        }
        if let current = BudgetSharedBridge.currentWidgetWeatherPlace() {
            return ResolvedTarget(
                latitude: current.latitude,
                longitude: current.longitude,
                placeName: current.displayName == "Current Area" ? "" : current.displayName,
                timeZoneID: current.resolvedTimeZoneIdentifier
            )
        }
        return nil
    }

    private static func load(latitude: Double, longitude: Double) async -> [WeatherEntry.Hour]? {
        guard let url = URL(string: "https://api.met.no/weatherapi/locationforecast/2.0/complete?" + String(format: "lat=%.2f&lon=%.2f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue("BUDget/1.0 https://github.com/elhisham-H2/BUDget", forHTTPHeaderField: "User-Agent")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        struct Reply: Decodable {
            struct Properties: Decodable { var timeseries: [Step] }
            struct Step: Decodable { var time: Date; var data: Values }
            struct Values: Decodable { var instant: Instant; var next_1_hours: Next?; var next_6_hours: Next? }
            struct Instant: Decodable { var details: Details }
            struct Details: Decodable { var air_temperature, wind_speed, dew_point_temperature, relative_humidity: Double? }
            struct Next: Decodable { var summary: Summary }
            struct Summary: Decodable { var symbol_code: String }
            var properties: Properties
        }
        guard let (data, _) = try? await URLSession.shared.data(for: request), let reply = try? decoder.decode(Reply.self, from: data) else { return [] }
        return reply.properties.timeseries.compactMap { step in
            let details = step.data.instant.details
            guard let temperature = details.air_temperature, let symbol = (step.data.next_1_hours ?? step.data.next_6_hours)?.summary.symbol_code else { return nil }
            let windKmh = (details.wind_speed ?? 0) * 3.6
            return .init(
                time: step.time,
                temperature: temperature,
                symbol: symbol,
                feels: WeatherEntry.feels(temperature, wind: windKmh, dewPoint: details.dew_point_temperature),
                windKmh: windKmh,
                humidityPct: details.relative_humidity
            )
        }
    }

    private static func resolvedLayout(for configuration: WeatherWidgetConfigIntent) -> WidgetStudioConfig.WeatherStyle {
        switch configuration.layout {
        case .studioDefault: return WidgetStudioConfig.load().weatherStyle
        case .appleDetailed: return .appleDetailed
        case .buddyAtmosphere: return .buddyAtmosphere
        case .minimalAir: return .minimalAir
        }
    }

    func placeholder(in context: Context) -> WeatherEntry {
        WeatherEntry(
            date: Date(),
            hours: Self.sample(Date()),
            days: (0..<5).map { .init(date: Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double($0) * 86_400), low: [-2, -4, -1, 0, 2][$0], high: [4, 1, 3, 5, 7][$0], symbol: ["partlycloudy_day", "lightsnow", "cloudy", "fair_day", "clearsky_day"][$0]) },
            placeName: "Toronto",
            layoutStyle: WidgetStudioConfig.load().weatherStyle
        )
    }

    func snapshot(for configuration: WeatherWidgetConfigIntent, in context: Context) async -> WeatherEntry {
        let unitOverride = configuration.tempUnit == .system ? nil : configuration.tempUnit.rawValue
        let target = Self.resolveTarget(for: configuration)
        return WeatherEntry(
            date: Date(),
            hours: Self.sample(Date()),
            days: (0..<5).map { .init(date: Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double($0) * 86_400), low: [-2, -4, -1, 0, 2][$0], high: [4, 1, 3, 5, 7][$0], symbol: ["partlycloudy_day", "lightsnow", "cloudy", "fair_day", "clearsky_day"][$0]) },
            placeName: target?.placeName ?? "Toronto",
            timeZoneID: target?.timeZoneID ?? TimeZone.current.identifier,
            unitOverride: unitOverride,
            layoutStyle: Self.resolvedLayout(for: configuration)
        )
    }

    func timeline(for configuration: WeatherWidgetConfigIntent, in context: Context) async -> Timeline<WeatherEntry> {
        let now = Date()
        let unitOverride = configuration.tempUnit == .system ? nil : configuration.tempUnit.rawValue
        let layoutStyle = Self.resolvedLayout(for: configuration)
        let target = Self.resolveTarget(for: configuration) ?? BudgetSharedBridge.savedWeatherPlaces().first.map {
            ResolvedTarget(latitude: $0.latitude, longitude: $0.longitude, placeName: $0.displayName, timeZoneID: $0.resolvedTimeZoneIdentifier)
        }
        guard let target else {
            return Timeline(
                entries: [WeatherEntry(date: now, hours: [], isSetUp: false, placeName: "", timeZoneID: TimeZone.current.identifier, unitOverride: unitOverride, layoutStyle: layoutStyle)],
                policy: .after(now.addingTimeInterval(3_600))
            )
        }
        var hours = await Self.load(latitude: target.latitude, longitude: target.longitude) ?? []
        if hours.isEmpty, let cached = WidgetCachedWeatherPayload.load(), !cached.hours.isEmpty {
            hours = cached.hours.map {
                WeatherEntry.Hour(time: $0.time, temperature: $0.temperature, symbol: $0.symbol, feels: $0.feels, windKmh: $0.windSpeedKmh, humidityPct: $0.humidityPercent)
            }
        }
        guard !hours.isEmpty else {
            return Timeline(
                entries: [WeatherEntry(date: now, hours: [], placeName: target.placeName, timeZoneID: target.timeZoneID, unitOverride: unitOverride, layoutStyle: layoutStyle)],
                policy: .after(now.addingTimeInterval(1_800))
            )
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: target.timeZoneID) ?? .current
        let days = WeatherEntry.days(hours, calendar: cal)
        let starts = [now] + hours.map(\.time).filter { $0 > now }.prefix(5)
        let entries = starts.map { start in
            WeatherEntry(
                date: start,
                hours: Array(hours.filter { $0.time > start.addingTimeInterval(-3_600) }.prefix(8)),
                days: Array(days.prefix(6)),
                placeName: target.placeName,
                timeZoneID: target.timeZoneID,
                unitOverride: unitOverride,
                layoutStyle: layoutStyle
            )
        }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(3 * 3_600)))
    }
}

struct WeatherWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "WeatherWidget", intent: WeatherWidgetConfigIntent.self, provider: WeatherProvider()) { entry in
            WeatherWidgetView(entry: entry).widgetURL(URL(string: "budgetapp://tool/weather"))
        }
        .configurationDisplayName("Weather")
        .description("Live temperature, hourly forecast & 6-day outlook. Long-press and tap Edit Widget to pick any city or °C/°F.")
        .supportedFamilies(families)
    }

    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular, .accessoryInline]
        #else
        [.systemSmall, .systemMedium, .systemLarge]
        #endif
    }
}

struct WeatherWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WeatherEntry

    private func degrees(_ value: Double) -> String {
        BudgetSharedBridge.formatTemperature(value, unitOverride: entry.unitOverride)
    }

    private func hourLabel(_ date: Date) -> String {
        var style = Date.FormatStyle.dateTime.hour()
        style.timeZone = entry.timeZone
        return date.formatted(style)
    }

    private func dayLabel(_ date: Date) -> String {
        if entry.calendar.isDate(date, inSameDayAs: entry.date) { return "Today" }
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated)
        style.timeZone = entry.timeZone
        return date.formatted(style)
    }

    private var localClockSuffix: String? {
        guard entry.timeZone.secondsFromGMT(for: entry.date) != TimeZone.current.secondsFromGMT(for: entry.date) else { return nil }
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.timeZone = entry.timeZone
        return entry.date.formatted(style)
    }

    private var weatherPlace: BuddyPlace {
        let sym = entry.now?.symbol ?? ""
        if sym.contains("snow") || sym.contains("sleet") { return .snow }
        if sym.contains("rain") || sym.contains("thunder") { return .rain }
        if sym.hasSuffix("_night") { return .night }
        return .travel
    }

    private var weatherWear: BuddyWear? {
        let sym = entry.now?.symbol ?? ""
        if (entry.now?.temperature ?? 15) <= 4 || sym.contains("snow") { return .chilly }
        if sym.contains("clearsky_day") || sym.contains("fair_day") { return .sunglasses }
        return nil
    }

    private var ink: Color { WidgetLook.ink(lightCapable: true) }
    private var secondaryInk: Color { WidgetLook.secondaryInk(lightCapable: true) }

    private func conditionName(_ sym: String) -> String {
        let s = sym.lowercased()
        if s.contains("thunder") { return "Thunderstorm" }
        if s.contains("snow") { return "Snow" }
        if s.contains("sleet") { return "Sleet" }
        if s.contains("heavyrain") { return "Heavy Rain" }
        if s.contains("rain") { return "Rain" }
        if s.hasPrefix("fog") { return "Fog" }
        if s.hasPrefix("clearsky") { return s.hasSuffix("_night") ? "Clear Night" : "Sunny" }
        if s.hasPrefix("fair") { return "Mostly Clear" }
        if s.hasPrefix("partlycloudy") { return "Partly Cloudy" }
        return "Cloudy"
    }

    var body: some View {
        content.containerBackground(for: .widget) {
            if family == .systemSmall || family == .systemMedium || family == .systemLarge {
                BuddyHeroBackdrop(
                    place: weatherPlace,
                    wear: weatherWear,
                    showBuddy: entry.layoutStyle == .buddyAtmosphere,
                    buddyOpacity: 0.22,
                    orbOpacity: entry.layoutStyle == .minimalAir ? 0.08 : 0.24,
                    lightCapable: true
                )
            } else {
                Color.clear
            }
        }
    }

    @ViewBuilder private var content: some View {
        if let now = entry.now {
            let feels = now.feels.map { "Feels \(degrees($0))" } ?? ""
            let highVal = max(entry.days.first?.high ?? entry.hours.map(\.temperature).max() ?? now.temperature, now.temperature)
            let lowVal = min(entry.days.first?.low ?? entry.hours.map(\.temperature).min() ?? now.temperature, now.temperature)
            let range = "H:\(degrees(highVal))  L:\(degrees(lowVal))"
            switch family {
            #if os(iOS)
            case .accessoryInline:
                Label(
                    entry.placeName.isEmpty
                        ? degrees(now.temperature)
                        : "\(BudgetSharedBridge.shortCityCode(entry.placeName)) \(degrees(now.temperature))",
                    systemImage: WeatherEntry.icon(now.symbol)
                )
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: WeatherEntry.icon(now.symbol))
                            .font(.system(size: 13, weight: .semibold))
                        if !entry.placeName.isEmpty {
                            Text(BudgetSharedBridge.shortCityCode(entry.placeName))
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                        }
                        Text(degrees(now.temperature))
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(4)
                }
                .accessibilityElement(children: .combine)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Image(systemName: WeatherEntry.icon(now.symbol))
                            .font(.subheadline.weight(.semibold))
                        Text(degrees(now.temperature))
                            .font(.system(size: 19, weight: .heavy, design: .rounded))
                        if !entry.placeName.isEmpty {
                            Text(entry.placeName)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    if !feels.isEmpty {
                        Text(feels)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    HStack(spacing: 6) {
                        Text("H:\(degrees(highVal))")
                        Text("L:\(degrees(lowVal))")
                    }
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            #endif
            case .systemMedium: top(now, feels, range).foregroundStyle(ink)
            case .systemLarge:
                let low = entry.days.map(\.low).min() ?? 0, high = max(entry.days.map(\.high).max() ?? 1, low + 1)
                VStack(spacing: 9) {
                    top(now, feels, range)
                    BuddyHeroCard(cornerRadius: 14, lightCapable: true) {
                        VStack(spacing: 7) {
                            ForEach(entry.days, id: \.self) { day in
                                HStack(spacing: 10) {
                                    Text(dayLabel(day.date)).frame(width: 48, alignment: .leading)
                                    Image(systemName: WeatherEntry.icon(day.symbol)).symbolRenderingMode(.multicolor).frame(width: 24)
                                    Text(degrees(day.low)).foregroundStyle(secondaryInk).frame(width: 36, alignment: .trailing)
                                    GeometryReader { box in
                                        let from = (day.low - low) / (high - low) * box.size.width, to = (day.high - low) / (high - low) * box.size.width
                                        Capsule().fill(ink.opacity(0.14))
                                        Capsule().fill(LinearGradient(colors: [.cyan, WidgetLook.isPlainBlack || WidgetLook.isPlainWhite ? .orange : WidgetLook.glow], startPoint: .leading, endPoint: .trailing)).frame(width: max(8, to - from)).offset(x: min(from, box.size.width - 8))
                                    }
                                    .frame(height: 7)
                                    Text(degrees(day.high)).frame(width: 36, alignment: .trailing)
                                }
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                            }
                        }
                    }
                }
                .foregroundStyle(ink)
            default: big(now, feels, range).foregroundStyle(ink).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else {
            let isHome = family == .systemSmall || family == .systemMedium || family == .systemLarge
            Label(entry.isSetUp ? "No forecast" : "Open Weather in BUDget", systemImage: "cloud.sun.fill")
                .font(.caption.bold())
                .foregroundStyle(isHome ? ink.opacity(0.85) : .primary)
        }
    }

    private func top(_ now: WeatherEntry.Hour, _ feels: String, _ range: String) -> some View {
        HStack(spacing: 12) {
            big(now, feels, range)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 6) {
                if entry.layoutStyle == .appleDetailed {
                    HStack(spacing: 6) {
                        if let humidity = now.humidityPct {
                            BuddyHeroPill(title: "\(Int(humidity.rounded()))%", systemImage: "humidity.fill", tint: .cyan, fill: Color.cyan.opacity(0.16))
                        }
                        if let wind = now.windKmh, wind >= 1 {
                            BuddyHeroPill(title: "\(Int(wind.rounded())) km/h", systemImage: "wind", tint: ink, fill: WidgetLook.cardFill(lightCapable: true))
                        }
                    }
                }
                BuddyHeroCard(cornerRadius: 14, lightCapable: true) {
                    HStack(spacing: 8) {
                        ForEach(entry.hours.dropFirst().prefix(4), id: \.self) { hour in
                            VStack(spacing: 5) {
                                Text(hourLabel(hour.time)).font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(secondaryInk)
                                Image(systemName: WeatherEntry.icon(hour.symbol)).symbolRenderingMode(.multicolor).font(.system(size: 16)).frame(height: 18)
                                Text(degrees(hour.temperature)).font(.system(size: 14, weight: .heavy, design: .rounded))
                            }
                        }
                    }
                }
            }
        }
    }

    private func big(_ now: WeatherEntry.Hour, _ feels: String, _ range: String) -> some View {
        VStack(alignment: .leading, spacing: 2.5) {
            HStack(spacing: 5) {
                Image(systemName: WeatherEntry.icon(now.symbol)).symbolRenderingMode(.multicolor).font(.system(size: 20))
                if !entry.placeName.isEmpty {
                    Text(localClockSuffix.map { "\(entry.placeName) · \($0)" } ?? entry.placeName)
                        .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(ink)
                }
            }
            Text(degrees(now.temperature)).font(.system(size: 38, weight: .heavy, design: .rounded)).tracking(-1.5).minimumScaleFactor(0.7)
            if entry.layoutStyle == .appleDetailed {
                Text(conditionName(now.symbol))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(secondaryInk)
            } else if !feels.isEmpty {
                Text(feels).font(.system(size: 12.5, weight: .heavy, design: .rounded))
            }
            Text(entry.layoutStyle == .appleDetailed && !feels.isEmpty ? "\(range) · \(feels)" : range)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(secondaryInk)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
