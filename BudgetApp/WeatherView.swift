import Combine
import CoreLocation
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

struct WeatherDay: Identifiable, Equatable, Sendable {
    var date: Date, low: Double, high: Double, symbol: String
    /// Millimetres over the day.
    var rain: Double
    var id: Date { date }

    static func days(_ hours: [HangoutWeather.Hour], calendar: Calendar = .current) -> [WeatherDay] {
        // Later on the forecast only comes every 6 hours, so each reading covers the time until the next one.
        let rain = hours.enumerated().map { index, hour in hour.rain * (index + 1 < hours.count ? min(6, hours[index + 1].time.timeIntervalSince(hour.time) / 3_600) : 1) }
        return Dictionary(grouping: hours.indices) { calendar.startOfDay(for: hours[$0].time) }
            .compactMap { day, found -> WeatherDay? in
                let temperatures = found.map { hours[$0].temperature }
                guard let low = temperatures.min(), let high = temperatures.max(), let noon = found.min(by: { abs(hours[$0].time.timeIntervalSince(day) - 46_800) < abs(hours[$1].time.timeIntervalSince(day) - 46_800) }) else { return nil }
                return WeatherDay(date: day, low: low, high: high, symbol: hours[noon].symbol, rain: found.reduce(0) { $0 + rain[$1] })
            }
            .sorted { $0.date < $1.date }
    }
}

/// The forecast for where you are. Only a spot about 1 km wide is sent, with no name or account.
@MainActor
final class WeatherCenter: ObservableObject {
    static let shared = WeatherCenter()
    @Published private(set) var hours: [HangoutWeather.Hour] = []
    @Published private(set) var name = ""
    @Published private(set) var hasLooked = false
    var spot: CLLocationCoordinate2D? { LocationService.shared.currentLocation?.coordinate ?? PrayerReminders.place }

    func refresh() async {
        defer { hasLooked = true }
        guard let spot else { return }
        let found = await HangoutForecast.shared.hours(latitude: spot.latitude, longitude: spot.longitude)
        if !found.isEmpty { hours = found.filter { $0.time > Date().addingTimeInterval(-3_600) } }
        if !LocationService.shared.currentPlaceName.isEmpty { name = LocationService.shared.currentPlaceName }
        guard let shared = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) else { return }
        let place = [(spot.latitude * 100).rounded() / 100, (spot.longitude * 100).rounded() / 100]
        guard shared.array(forKey: "h2_widget_place_v1") as? [Double] != place else { return }
        shared.set(place, forKey: "h2_widget_place_v1")
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "WeatherWidget")
        #endif
    }

    static func degrees(_ value: Double) -> String {
        Measurement(value: value, unit: UnitTemperature.celsius).formatted(.measurement(width: .narrow, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))))
    }
}

/// One line on Home. It stays away until there's a forecast.
struct WeatherStrip: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var weather = WeatherCenter.shared
    var open: () -> Void

    var body: some View {
        Group {
            if let now = weather.hours.first, let today = WeatherDay.days(weather.hours).first {
                let look = HangoutWeather(hour: now)
                Button(action: open) {
                    HStack(spacing: 14) {
                        Image(systemName: look.icon).symbolRenderingMode(.multicolor).font(.system(size: 30)).frame(width: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(WeatherCenter.degrees(now.temperature)).font(.system(.title2, design: .rounded, weight: .heavy))
                            Text(store.l(look.advice.rawValue)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Text("↑\(WeatherCenter.degrees(today.high)) ↓\(WeatherCenter.degrees(today.low))").font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(H2Theme.primaryText)
                    .padding(.horizontal, 20).padding(.vertical, 14)
                    .h2ObsidianCard(cornerRadius: 32, accent: store.activeAccent)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.horizontal)
                .accessibilityElement(children: .combine)
            }
        }
        .task(id: scenePhase) { if scenePhase == .active { await weather.refresh() } }
    }
}

struct WeatherView: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var weather = WeatherCenter.shared
    @ObservedObject private var location = LocationService.shared

    var body: some View {
        ToolPage(title: "Weather") {
            if let now = weather.hours.first {
                let look = HangoutWeather(hour: now), days = WeatherDay.days(weather.hours)
                BuddyHero(label: weather.name.isEmpty ? store.l("Right now") : weather.name, amount: WeatherCenter.degrees(now.temperature), note: store.l(look.advice.rawValue), place: place(look.advice))
                    .padding(.horizontal)
                HalalCard {
                    Text(store.l("Hour by hour")).h2Heading()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 18) {
                            ForEach(weather.hours.prefix(24), id: \.time) { hour in
                                VStack(spacing: 8) {
                                    Text(hour.time.formatted(.dateTime.hour().locale(store.activeAppLocale))).font(.caption.bold()).foregroundStyle(.secondary)
                                    Image(systemName: HangoutWeather(hour: hour).icon).symbolRenderingMode(.multicolor).font(.title3).frame(height: 26)
                                    Text(WeatherCenter.degrees(hour.temperature)).font(.system(.headline, design: .rounded, weight: .heavy))
                                    Text(hour.rain >= 0.1 ? "\(hour.rain.formatted(.number.precision(.fractionLength(1)))) mm" : " ").font(.caption2.bold()).foregroundStyle(.cyan)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
                HalalCard {
                    Text(store.l("This week")).h2Heading()
                    let low = days.map(\.low).min() ?? 0, high = max((days.map(\.high).max() ?? 1), low + 1)
                    ForEach(days) { day in
                        HStack(spacing: 10) {
                            Text(Calendar.current.isDateInToday(day.date) ? store.l("Today") : day.date.formatted(.dateTime.weekday(.abbreviated).locale(store.activeAppLocale))).frame(width: 58, alignment: .leading)
                            Image(systemName: HangoutWeather(hour: .init(time: day.date, temperature: day.high, wind: 0, rain: day.rain, symbol: day.symbol)).icon).symbolRenderingMode(.multicolor).frame(width: 28)
                            Text(WeatherCenter.degrees(day.low)).foregroundStyle(.secondary).frame(width: 42, alignment: .trailing)
                            GeometryReader { box in
                                let width = box.size.width, from = (day.low - low) / (high - low) * width, to = (day.high - low) / (high - low) * width
                                Capsule().fill(.primary.opacity(0.12))
                                Capsule().fill(LinearGradient(colors: [.cyan, .orange], startPoint: .leading, endPoint: .trailing)).frame(width: max(8, to - from)).offset(x: min(from, width - 8))
                            }
                            .frame(height: 8)
                            Text(WeatherCenter.degrees(day.high)).frame(width: 42, alignment: .trailing)
                        }
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .accessibilityElement(children: .combine)
                    }
                }
                HalalCard {
                    HStack { HealthNumber("Wind", "\(Int(now.wind.rounded())) km/h"); HealthNumber("Rain today", "\((days.first?.rain ?? 0).formatted(.number.precision(.fractionLength(1)))) mm") }
                    if let spot = weather.spot, let sun = PrayerMath.daylight(on: Date(), latitude: spot.latitude, longitude: spot.longitude) {
                        HStack { HealthNumber("Sunrise", sun.rise.formatted(date: .omitted, time: .shortened)); HealthNumber("Sunset", sun.set.formatted(date: .omitted, time: .shortened)) }
                    }
                    Link(store.l("Weather from MET Norway"), destination: HangoutForecast.source).font(.caption).foregroundStyle(.secondary)
                }
            } else {
                HalalCard {
                    if weather.spot == nil {
                        Text(store.l("Allow location to see the weather where you are.")).font(.headline)
                        Button { location.requestPermissionIfNeeded() } label: { Text(store.l("Use my location")).frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.borderedProminent)
                    } else if weather.hasLooked {
                        Text(store.l("No forecast right now. Check your internet.")).font(.headline)
                        Button(store.l("Try again")) { Task { await weather.refresh() } }.buttonStyle(.bordered)
                    } else { ProgressView().frame(maxWidth: .infinity) }
                }
            }
        }
        .task(id: location.currentLocation == nil) { await weather.refresh() }
    }

    private func place(_ advice: HangoutWeather.Advice) -> BuddyPlace {
        switch advice { case .snow, .freezing, .cold: .snow; case .wet, .thunder: .rain; case .hot, .windy, .good: .travel }
    }
}
