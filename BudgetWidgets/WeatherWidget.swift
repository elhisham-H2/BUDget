import SwiftUI
import WidgetKit

struct WeatherEntry: TimelineEntry {
    struct Hour: Hashable { var time: Date, temperature: Double, symbol: String }
    let date: Date
    let hours: [Hour]
    var isSetUp = true
    var now: Hour? { hours.first }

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
struct WeatherProvider: TimelineProvider {
    private static func sample(_ now: Date) -> [WeatherEntry.Hour] {
        let start = Calendar.current.dateInterval(of: .hour, for: now)?.start ?? now
        return (0..<8).map { .init(time: start.addingTimeInterval(Double($0) * 3_600), temperature: [2, 3, 4, 4, 3, 1, 0, -1][$0], symbol: ["partlycloudy_day", "fair_day", "clearsky_day", "clearsky_day", "cloudy", "lightsnow", "lightsnow", "cloudy"][$0]) }
    }

    private static func load() async -> [WeatherEntry.Hour]? {
        struct Reply: Decodable {
            struct Properties: Decodable { var timeseries: [Step] }
            struct Step: Decodable { var time: Date; var data: Values }
            struct Values: Decodable { var instant: Instant; var next_1_hours: Next?; var next_6_hours: Next? }
            struct Instant: Decodable { var details: Details }
            struct Details: Decodable { var air_temperature: Double? }
            struct Next: Decodable { var summary: Summary }
            struct Summary: Decodable { var symbol_code: String }
            var properties: Properties
        }
        guard let place = UserDefaults(suiteName: BudgetSharedConstants.appGroupID)?.array(forKey: "h2_widget_place_v1") as? [Double], place.count == 2,
              let url = URL(string: "https://api.met.no/weatherapi/locationforecast/2.0/compact?" + String(format: "lat=%.2f&lon=%.2f", locale: Locale(identifier: "en_US_POSIX"), place[0], place[1])) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue("BUDget/1.0 https://github.com/elhisham-H2/BUDget", forHTTPHeaderField: "User-Agent")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let (data, _) = try? await URLSession.shared.data(for: request), let reply = try? decoder.decode(Reply.self, from: data) else { return [] }
        return reply.properties.timeseries.prefix(36).compactMap { step in
            guard let temperature = step.data.instant.details.air_temperature, let symbol = (step.data.next_1_hours ?? step.data.next_6_hours)?.summary.symbol_code else { return nil }
            return .init(time: step.time, temperature: temperature, symbol: symbol)
        }
    }

    func placeholder(in context: Context) -> WeatherEntry { WeatherEntry(date: Date(), hours: Self.sample(Date())) }

    func getSnapshot(in context: Context, completion: @escaping (WeatherEntry) -> Void) { completion(placeholder(in: context)) }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherEntry>) -> Void) {
        nonisolated(unsafe) let done = completion
        Task {
            let now = Date()
            guard let hours = await Self.load() else {
                done(Timeline(entries: [WeatherEntry(date: now, hours: [], isSetUp: false)], policy: .after(now.addingTimeInterval(6 * 3_600))))
                return
            }
            guard !hours.isEmpty else {
                done(Timeline(entries: [WeatherEntry(date: now, hours: [])], policy: .after(now.addingTimeInterval(1_800))))
                return
            }
            // One entry for each hour, then a fresh forecast after three.
            let starts = [now] + hours.map(\.time).filter { $0 > now }.prefix(5)
            done(Timeline(entries: starts.map { start in WeatherEntry(date: start, hours: Array(hours.filter { $0.time > start.addingTimeInterval(-3_600) }.prefix(8))) }, policy: .after(now.addingTimeInterval(3 * 3_600))))
        }
    }
}

struct WeatherWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeatherWidget", provider: WeatherProvider()) { entry in
            WeatherWidgetView(entry: entry).widgetURL(URL(string: "budgetapp://tool/weather"))
        }
        .configurationDisplayName("Weather")
        .description("The temperature now and the next few hours. Open Weather in BUDget once to set your area.")
        .supportedFamilies(families)
    }

    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline]
        #else
        [.systemSmall, .systemMedium]
        #endif
    }
}

struct WeatherWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WeatherEntry

    private func degrees(_ value: Double) -> String { Measurement(value: value, unit: UnitTemperature.celsius).formatted(.measurement(width: .narrow, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0)))) }

    var body: some View {
        content.containerBackground(for: .widget) { if family == .systemSmall || family == .systemMedium { WidgetLook.sky } else { Color.clear } }
    }

    @ViewBuilder private var content: some View {
        if let now = entry.now {
            let range = "↑\(degrees(entry.hours.map(\.temperature).max() ?? 0)) ↓\(degrees(entry.hours.map(\.temperature).min() ?? 0))"
            switch family {
            #if os(iOS)
            case .accessoryInline: Label(degrees(now.temperature), systemImage: WeatherEntry.icon(now.symbol))
            case .accessoryCircular:
                ZStack { AccessoryWidgetBackground(); VStack(spacing: 1) { Image(systemName: WeatherEntry.icon(now.symbol)).font(.system(size: 15)); Text(degrees(now.temperature)).font(.system(size: 17, weight: .heavy, design: .rounded)) } }
                    .accessibilityElement(children: .combine)
            case .accessoryRectangular:
                HStack { Image(systemName: WeatherEntry.icon(now.symbol)).font(.title2); VStack(alignment: .leading) { Text(degrees(now.temperature)).font(.system(size: 20, weight: .heavy, design: .rounded)); Text(range).font(.system(size: 12, weight: .medium, design: .rounded)) }; Spacer(minLength: 0) }
            #endif
            case .systemMedium:
                HStack(spacing: 14) {
                    big(now, range)
                    Spacer(minLength: 0)
                    ForEach(entry.hours.dropFirst().prefix(4), id: \.self) { hour in
                        VStack(spacing: 6) {
                            Text(hour.time.formatted(.dateTime.hour())).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                            Image(systemName: WeatherEntry.icon(hour.symbol)).symbolRenderingMode(.multicolor).font(.system(size: 17)).frame(height: 20)
                            Text(degrees(hour.temperature)).font(.system(size: 15, weight: .heavy, design: .rounded))
                        }
                    }
                }
                .foregroundStyle(.white)
            default: big(now, range).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else {
            Label(entry.isSetUp ? "No forecast" : "Open Weather in BUDget", systemImage: "cloud.sun.fill").font(.caption.bold())
        }
    }

    private func big(_ now: WeatherEntry.Hour, _ range: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: WeatherEntry.icon(now.symbol)).symbolRenderingMode(.multicolor).font(.system(size: 28))
            Text(degrees(now.temperature)).font(.system(size: 46, weight: .heavy, design: .rounded)).tracking(-1.5).minimumScaleFactor(0.7)
            Text(range).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.75))
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
