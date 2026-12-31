import CoreLocation
import SwiftUI

/// A plan with friends: when, where, who & how much.
struct Hangout: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var title: String
    var emoji: String = "🎉"
    var date: Date
    var place: String = ""
    var latitude: Double?
    var longitude: Double?
    /// The person's own share.
    var budget: Double = 0
    var friendIds: [UUID] = []
    var notes: String = ""
}

extension GrowthPlan {
    var plannedHangouts: [Hangout] {
        get { hangouts ?? [] }
        set { hangouts = newValue.isEmpty ? nil : newValue }
    }
}

/// Visual sky/particle atmosphere derived from live weather telemetry so dry cold weather never fakes snowfall.
nonisolated enum WeatherAtmosphere: String, Equatable, Sendable {
    case clearDay
    case clearNight
    case cloudy
    case fog
    case rain
    case thunder
    case snow
    case hailSleet
    case freezingFrost
}

/// The weather near one time. Free data from MET Norway, which covers the whole world for about nine days.
struct HangoutWeather: Equatable, Sendable {
    struct Hour: Equatable, Sendable {
        var time: Date
        var temperature: Double
        /// Kilometres an hour.
        var wind: Double
        /// Millimetres an hour.
        var rain: Double
        var symbol: String
        /// Percent, except pressure (hPa), dew point (°C), gusts (km/h) & where the wind comes from (degrees).
        var humidity: Double?, dewPoint: Double?, pressure: Double?, uv: Double?, clouds: Double?, fog: Double?, gust: Double?, windFrom: Double?, chance: Double?

        /// Wind chill & humidex, the way Environment Canada works them out.
        var feelsLike: Double {
            if temperature <= 10, wind >= 5 {
                let push = pow(wind, 0.16)
                return min(temperature, 13.12 + 0.6215 * temperature - 11.37 * push + 0.3965 * temperature * push)
            }
            if temperature >= 20, let dewPoint { return max(temperature, temperature + 0.5555 * (6.11 * exp(5_417.753 * (1 / 273.16 - 1 / (273.15 + dewPoint))) - 10)) }
            return temperature
        }

        var isWet: Bool { rain >= 0.3 || ["rain", "sleet", "snow", "thunder"].contains { symbol.contains($0) } }

        func atmosphere(isDaytime: Bool) -> WeatherAtmosphere {
            let s = symbol.lowercased()
            let night = s.hasSuffix("_night") || (!s.hasSuffix("_day") && !isDaytime)
            if s.contains("thunder") { return .thunder }
            if s.contains("sleet") || s.contains("hail") { return .hailSleet }
            if s.contains("snow") { return .snow }
            if s.contains("rain") || rain >= 0.3 { return .rain }
            if s.hasPrefix("fog") || (fog ?? 0) >= 40 { return .fog }
            if temperature <= 0 { return .freezingFrost }
            if s.hasPrefix("cloudy") || s.hasPrefix("partlycloudy") || (clouds ?? 0) >= 55 { return .cloudy }
            return night ? .clearNight : .clearDay
        }
    }
    var hour: Hour
    /// The closest dry hour that same day, when the plan looks wet.
    var dryTime: Date?

    enum Advice: String {
        case thunder = "Thunderstorms. Pick something indoors."
        case snow = "Snow. Dress warm & leave extra time to get there."
        case wet = "Rain. Bring an umbrella or plan something indoors."
        case freezing = "Very cold. An indoor spot would be better."
        case cold = "Chilly. Bring a warm jacket."
        case hot = "Hot. Bring water & find some shade."
        case windy = "Very windy. A patio might be rough."
        case good = "Good weather for being outside."
    }
    var advice: Advice {
        if hour.symbol.contains("thunder") { return .thunder }
        if hour.isWet { return hour.symbol.contains("snow") || hour.temperature <= 0 ? .snow : .wet }
        if hour.temperature <= -12 { return .freezing }
        if hour.wind >= 45 { return .windy }
        if hour.temperature <= 8 { return .cold }
        return hour.temperature >= 30 ? .hot : .good
    }
    var icon: String {
        let s = hour.symbol, night = s.hasSuffix("_night")
        if s.contains("thunder") { return "cloud.bolt.rain.fill" }
        if s.contains("snow") { return "cloud.snow.fill" }
        if s.contains("sleet") { return "cloud.sleet.fill" }
        if s.contains("rain") { return s.contains("heavy") ? "cloud.heavyrain.fill" : "cloud.rain.fill" }
        if s.hasPrefix("fog") { return "cloud.fog.fill" }
        if s.hasPrefix("clearsky") { return night ? "moon.stars.fill" : "sun.max.fill" }
        if s.hasPrefix("fair") || s.hasPrefix("partlycloudy") { return night ? "cloud.moon.fill" : "cloud.sun.fill" }
        return "cloud.fill"
    }

    static func decode(_ data: Data) -> [Hour] {
        struct Reply: Decodable {
            struct Properties: Decodable { var timeseries: [Step] }
            struct Step: Decodable { var time: Date; var data: Values }
            struct Values: Decodable { var instant: Instant; var next_1_hours: Next?; var next_6_hours: Next? }
            struct Instant: Decodable { var details: Details }
            struct Details: Decodable { var air_temperature, wind_speed, relative_humidity, dew_point_temperature, air_pressure_at_sea_level, ultraviolet_index_clear_sky, cloud_area_fraction, fog_area_fraction, wind_speed_of_gust, wind_from_direction: Double? }
            struct Next: Decodable { var summary: Summary; var details: Amount? }
            struct Summary: Decodable { var symbol_code: String }
            struct Amount: Decodable { var precipitation_amount, probability_of_precipitation: Double? }
            var properties: Properties
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let reply = try? decoder.decode(Reply.self, from: data) else { return [] }
        return reply.properties.timeseries.compactMap { step in
            guard let temperature = step.data.instant.details.air_temperature, let next = step.data.next_1_hours ?? step.data.next_6_hours else { return nil }
            let hours = step.data.next_1_hours == nil ? 6.0 : 1
            let now = step.data.instant.details
            var hour = Hour(time: step.time, temperature: temperature, wind: (now.wind_speed ?? 0) * 3.6, rain: (next.details?.precipitation_amount ?? 0) / hours, symbol: next.summary.symbol_code)
            (hour.humidity, hour.dewPoint, hour.pressure, hour.uv) = (now.relative_humidity, now.dew_point_temperature, now.air_pressure_at_sea_level, now.ultraviolet_index_clear_sky)
            (hour.clouds, hour.fog, hour.windFrom, hour.gust) = (now.cloud_area_fraction, now.fog_area_fraction, now.wind_from_direction, now.wind_speed_of_gust.map { $0 * 3.6 })
            hour.chance = next.details?.probability_of_precipitation
            return hour
        }
    }

    static func at(_ date: Date, in hours: [Hour], calendar: Calendar = .current) -> HangoutWeather? {
        func gap(_ hour: Hour) -> TimeInterval { abs(hour.time.timeIntervalSince(date)) }
        guard let hour = hours.min(by: { gap($0) < gap($1) }), gap(hour) <= 3.5 * 3_600 else { return nil }
        var weather = HangoutWeather(hour: hour)
        if hour.isWet {
            weather.dryTime = hours
                .filter { !$0.isWet && calendar.isDate($0.time, inSameDayAs: date) && (9...22).contains(calendar.component(.hour, from: $0.time)) }
                .min { gap($0) < gap($1) }?.time
        }
        return weather
    }
}

/// Asks for the forecast of an area about 1 km wide. No name, plan or account is sent.
@MainActor
final class HangoutForecast {
    static let shared = HangoutForecast()
    static let source = URL(string: "https://www.met.no/en")!
    private var saved: [String: (Date, [HangoutWeather.Hour])] = [:]

    func weather(latitude: Double, longitude: Double, on date: Date, now: Date = Date()) async -> HangoutWeather? {
        guard date > now.addingTimeInterval(-3_600), date < now.addingTimeInterval(9.5 * 86_400) else { return nil }
        return HangoutWeather.at(date, in: await hours(latitude: latitude, longitude: longitude, now: now))
    }

    /// Every hour the forecast has, soonest first. Empty when it can't be reached.
    func hours(latitude: Double, longitude: Double, now: Date = Date()) async -> [HangoutWeather.Hour] {
        let spot = String(format: "lat=%.2f&lon=%.2f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)
        if let (time, hours) = saved[spot], now.timeIntervalSince(time) < 3_600 { return hours }
        guard let url = URL(string: "https://api.met.no/weatherapi/locationforecast/2.0/complete?\(spot)") else { return [] }
        var request = URLRequest(url: url, timeoutInterval: 12)
        // MET Norway asks every app to say who it is & where to reach its developer.
        request.setValue("BUDget/1.0 https://github.com/elhisham-H2/BUDget", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 else { return saved[spot]?.1 ?? [] }
        let hours = HangoutWeather.decode(data)
        guard !hours.isEmpty else { return saved[spot]?.1 ?? [] }
        saved[spot] = (now, hours)
        return hours
    }
}

struct HangoutWeatherRow: View {
    @EnvironmentObject private var store: AppDataStore
    let latitude: Double?
    let longitude: Double?
    let date: Date
    var pickTime: ((Date) -> Void)?
    @State private var weather: HangoutWeather?
    @State private var hasLooked = false

    var body: some View {
        Group {
            if let weather {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Image(systemName: weather.icon).symbolRenderingMode(.multicolor).font(.title2).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Measurement(value: weather.hour.temperature, unit: UnitTemperature.celsius).formatted(.measurement(width: .abbreviated, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0)))))
                                .font(.system(.headline, design: .rounded, weight: .heavy))
                            Text(store.l(weather.advice.rawValue)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if let dry = weather.dryTime {
                        if let pickTime {
                            Button { pickTime(dry) } label: { Label("\(store.l("Drier at")) \(dry.formatted(date: .omitted, time: .shortened))", systemImage: "arrow.right.circle.fill") }
                                .font(.caption.bold()).buttonStyle(.plain).foregroundStyle(store.activeAccent.inkHighlight)
                        } else {
                            Text("\(store.l("Drier at")) \(dry.formatted(date: .omitted, time: .shortened))").font(.caption.bold())
                        }
                    }
                    Link(store.l("Weather from MET Norway"), destination: HangoutForecast.source).font(.caption).foregroundStyle(.secondary)
                }
            } else if latitude == nil {
                Label(store.l("Pick a place on the map to see the weather."), systemImage: "cloud.sun").font(.caption).foregroundStyle(.secondary)
            } else if date > Date().addingTimeInterval(9.5 * 86_400) {
                Label(store.l("The forecast shows up nine days before."), systemImage: "cloud.sun").font(.caption).foregroundStyle(.secondary)
            } else if hasLooked {
                Label(store.l("No forecast right now. Check your internet."), systemImage: "wifi.slash").font(.caption).foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
        .task(id: "\(latitude ?? 0),\(longitude ?? 0),\(date.timeIntervalSince1970)") {
            hasLooked = false
            weather = nil
            guard let latitude, let longitude else { return }
            let found = await HangoutForecast.shared.weather(latitude: latitude, longitude: longitude, on: date)
            guard !Task.isCancelled else { return }
            weather = found
            hasLooked = true
        }
    }
}

/// The plans that are coming up, shown in Friends & Going Out.
struct HangoutSection: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var editing: Hangout?

    private var upcoming: [Hangout] {
        store.growth.plannedHangouts.filter { $0.date > Date().addingTimeInterval(-12 * 3_600) }.sorted { $0.date < $1.date }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.l("Plans").uppercased())
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Spacer()
                Button { editing = Hangout(title: "", date: Self.nextEvening()) } label: { Label(store.l("Plan a Hangout"), systemImage: "calendar.badge.plus") }
                    .font(.caption.bold()).buttonStyle(.plain).foregroundStyle(store.activeAccent.inkHighlight)
            }
            if upcoming.isEmpty {
                Text(store.l("Pick a time, a place & a budget. You'll see the weather & can send the plan to your friends."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(upcoming) { plan in
                Button { editing = plan } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("\(plan.emoji) \(plan.title)").font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(H2Theme.primaryText)
                            Spacer()
                            if plan.budget > 0 { Text(plan.budget.formattedCurrency(privacyHidden: store.isPrivacyMode)).font(.subheadline.bold().monospacedDigit()).foregroundStyle(H2Theme.primaryText) }
                        }
                        Text([plan.date.formatted(.dateTime.weekday().month().day().hour().minute()), plan.place].filter { !$0.isEmpty }.joined(separator: " • ")).font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                HangoutWeatherRow(latitude: plan.latitude, longitude: plan.longitude, date: plan.date)
                HStack {
                    ShareLink(item: Self.invite(plan, store: store)) { Label(store.l("Send"), systemImage: "paperplane.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered)
                    Button {
                        store.startOuting(title: plan.title, budget: plan.budget, emoji: plan.emoji, friendIds: plan.friendIds)
                        store.growth.plannedHangouts.removeAll { $0.id == plan.id }
                    } label: { Label(store.l("Start Now"), systemImage: "play.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).tint(store.activeAccent.primary).disabled(plan.budget <= 0)
                }
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                Divider()
            }
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
        .sheet(item: $editing) { HangoutEditor(plan: $0).environmentObject(store) }
    }

    static func nextEvening(now: Date = Date(), calendar: Calendar = .current) -> Date {
        calendar.nextDate(after: now, matching: DateComponents(hour: 19), matchingPolicy: .nextTime) ?? now
    }

    /// Leaves the budget out. It's the person's own business.
    static func invite(_ plan: Hangout, store: AppDataStore) -> String {
        var lines = ["\(plan.emoji) \(plan.title)", "🗓️ \(plan.date.formatted(.dateTime.weekday(.wide).month().day().hour().minute()))"]
        if !plan.place.isEmpty { lines.append("📍 \(plan.place)") }
        if !plan.notes.isEmpty { lines.append(plan.notes) }
        return (lines + [store.l("You in?")]).joined(separator: "\n")
    }
}

struct HangoutEditor: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppDataStore
    @State var plan: Hangout
    @State private var place = PlaceSelection()
    @State private var budgetText = ""

    private let emojis = ["🎉", "🍽️", "☕️", "🎬", "🎳", "🏀", "🏒", "🎤", "🏕️", "🏖️", "🛍️", "✈️"]
    private var exists: Bool { store.growth.plannedHangouts.contains { $0.id == plan.id } }
    private var budget: Double { AppDataStore.parseIncomingAmount(budgetText) ?? 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("What's the plan?"), text: $plan.title)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(emojis, id: \.self) { emoji in
                                Button(emoji) { plan.emoji = emoji }
                                    .font(.title2).padding(6)
                                    .background(plan.emoji == emoji ? store.activeAccent.primary.opacity(0.35) : .clear)
                                    .clipShape(Circle()).buttonStyle(.plain)
                                    .accessibilityAddTraits(plan.emoji == emoji ? .isSelected : [])
                            }
                        }
                    }
                    DatePicker(store.l("When"), selection: $plan.date, in: Date()...)
                    PlacePickerField(place: $place, placeholder: store.l("Where"))
                    HangoutWeatherRow(latitude: place.coordinate?.latitude, longitude: place.coordinate?.longitude, date: plan.date) { plan.date = $0 }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    TextField(store.l("Your budget"), text: $budgetText).h2DecimalKeyboard()
                    if budget > 0 {
                        let check = store.affordabilityCheck(amount: budget)
                        Label(check.verdictHeadline, systemImage: check.canAffordSafely ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                            .font(.caption.weight(.bold)).foregroundStyle(check.canAffordSafely ? .green : .orange)
                    }
                    TextField(store.l("Notes"), text: $plan.notes, axis: .vertical)
                } footer: {
                    Text(store.l("Your budget is never in the message you send."))
                }
                .listRowBackground(H2Theme.obsidianSurface)

                if !store.friends.isEmpty {
                    Section(store.l("Who's coming")) {
                        ForEach(store.friends) { friend in
                            Toggle("\(friend.emoji) \(friend.name)", isOn: Binding(
                                get: { plan.friendIds.contains(friend.id) },
                                set: { on in if on { plan.friendIds.append(friend.id) } else { plan.friendIds.removeAll { $0 == friend.id } } }
                            ))
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                if exists {
                    Button(store.l("Delete"), role: .destructive) {
                        store.growth.plannedHangouts.removeAll { $0.id == plan.id }
                        dismiss()
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Plan a Hangout"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Save"), action: save).fontWeight(.bold).disabled(plan.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                place = PlaceSelection(name: plan.place, latitude: plan.latitude, longitude: plan.longitude)
                if plan.budget > 0 { budgetText = String(format: "%g", plan.budget) }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func save() {
        plan.place = place.trimmedName
        (plan.latitude, plan.longitude) = (place.coordinate?.latitude, place.coordinate?.longitude)
        plan.budget = budget
        // Plans that are long over are cleared out here, so the list never piles up.
        var plans = store.growth.plannedHangouts.filter { $0.id != plan.id && $0.date > Date().addingTimeInterval(-7 * 86_400) }
        plans.append(plan)
        store.growth.plannedHangouts = plans
        dismiss()
    }
}
