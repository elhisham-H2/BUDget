import Combine
import CoreLocation
import MapKit
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

struct WeatherDay: Identifiable, Equatable, Sendable {
    var date: Date, low: Double, high: Double, symbol: String
    /// Millimetres over the day.
    var rain: Double
    var uvPeak: Double = 0
    var windPeak: Double = 0
    var avgHumidity: Double? = nil
    var id: Date { date }

    static func days(_ hours: [HangoutWeather.Hour], calendar: Calendar = .current) -> [WeatherDay] {
        // Later on the forecast only comes every 6 hours, so each reading covers the time until the next one.
        let rain = hours.enumerated().map { index, hour in
            hour.rain * (index + 1 < hours.count ? min(6, hours[index + 1].time.timeIntervalSince(hour.time) / 3_600) : 1)
        }
        return Dictionary(grouping: hours.indices) { calendar.startOfDay(for: hours[$0].time) }
            .compactMap { day, found -> WeatherDay? in
                let temperatures = found.map { hours[$0].temperature }
                guard let low = temperatures.min(),
                      let high = temperatures.max(),
                      let noon = found.min(by: { abs(hours[$0].time.timeIntervalSince(day) - 46_800) < abs(hours[$1].time.timeIntervalSince(day) - 46_800) }) else { return nil }
                let uvPeak = found.compactMap { hours[$0].uv }.max() ?? 0
                let windPeak = found.map { hours[$0].wind }.max() ?? 0
                let humidities = found.compactMap { hours[$0].humidity }
                let avgHumidity = humidities.isEmpty ? nil : (humidities.reduce(0, +) / Double(humidities.count))
                return WeatherDay(
                    date: day,
                    low: low,
                    high: high,
                    symbol: hours[noon].symbol,
                    rain: found.reduce(0) { $0 + rain[$1] },
                    uvPeak: uvPeak,
                    windPeak: windPeak,
                    avgHumidity: avgHumidity
                )
            }
            .sorted { $0.date < $1.date }
    }
}

/// The forecast for where you are or any saved city. Only a rounded coordinate is sent to MET Norway, with no name or account.
@MainActor
final class WeatherCenter: ObservableObject {
    static let shared = WeatherCenter()

    private static let savedPlacesKey = "h2_saved_weather_places_v1"
    private static let selectedPlaceKey = "h2_selected_weather_place_v1"

    @Published private(set) var hours: [HangoutWeather.Hour] = []
    @Published private(set) var name = ""
    @Published private(set) var timeZone: TimeZone = .current
    @Published private(set) var hasLooked = false
    @Published var savedPlaces: [SavedWeatherPlace] = [] {
        didSet { persistPlaces() }
    }
    @Published var selectedPlaceID: String? {
        didSet {
            UserDefaults.standard.set(selectedPlaceID, forKey: Self.selectedPlaceKey)
        }
    }
    @Published private(set) var placeSummaries: [String: (temp: Double, symbol: String)] = [:]

    private var hoursByKey: [String: [HangoutWeather.Hour]] = [:]

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.savedPlacesKey),
           let decoded = try? JSONDecoder().decode([SavedWeatherPlace].self, from: data) {
            self.savedPlaces = decoded
        } else {
            self.savedPlaces = Array(SavedWeatherPlace.presets.prefix(3))
        }
        self.selectedPlaceID = UserDefaults.standard.string(forKey: Self.selectedPlaceKey)
        if UserDefaults(suiteName: BudgetSharedConstants.appGroupID)?.data(forKey: Self.savedPlacesKey) == nil {
            persistPlaces()
        }
        applyCachedSelectionMetadata()
    }

    var activePlace: SavedWeatherPlace? {
        guard let selectedPlaceID else { return nil }
        return savedPlaces.first { $0.id == selectedPlaceID }
    }

    var spot: CLLocationCoordinate2D? {
        activePlace?.coordinate ?? LocationService.shared.currentLocation?.coordinate ?? PrayerReminders.place
    }

    var activeCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal
    }

    private func cacheKey(for coordinate: CLLocationCoordinate2D) -> String {
        String(format: "%.2f,%.2f", locale: Locale(identifier: "en_US_POSIX"), coordinate.latitude, coordinate.longitude)
    }

    private func applyCachedSelectionMetadata() {
        if let place = activePlace {
            name = place.displayName
            timeZone = place.timeZone
            let key = cacheKey(for: place.coordinate)
            if let cached = hoursByKey[key] {
                hours = cached.filter { $0.time > Date().addingTimeInterval(-3_600) }
            } else {
                hours = []
                hasLooked = false
            }
        } else {
            timeZone = .current
            if !LocationService.shared.currentPlaceName.isEmpty {
                name = LocationService.shared.currentPlaceName
            } else {
                name = ""
            }
            if let local = LocationService.shared.currentLocation?.coordinate ?? PrayerReminders.place,
               let cached = hoursByKey[cacheKey(for: local)] {
                hours = cached.filter { $0.time > Date().addingTimeInterval(-3_600) }
            } else {
                hours = []
                hasLooked = false
            }
        }
    }

    func selectPlace(_ place: SavedWeatherPlace?) {
        selectedPlaceID = place?.id
        applyCachedSelectionMetadata()
        Task { await refresh() }
    }

    func addPlace(_ place: SavedWeatherPlace) {
        if let existing = savedPlaces.first(where: {
            abs($0.latitude - place.latitude) < 0.02 && abs($0.longitude - place.longitude) < 0.02
        }) {
            selectPlace(existing)
            return
        }
        savedPlaces.append(place)
        selectPlace(place)
    }

    func removePlace(_ id: String) {
        savedPlaces.removeAll { $0.id == id }
        if selectedPlaceID == id {
            selectPlace(nil)
        }
    }

    func movePlaces(from source: IndexSet, to destination: Int) {
        savedPlaces.move(fromOffsets: source, toOffset: destination)
    }

    func renamePlace(_ id: String, nickname: String) {
        guard let index = savedPlaces.firstIndex(where: { $0.id == id }) else { return }
        let cleaned = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        savedPlaces[index].nickname = cleaned.isEmpty ? nil : cleaned
        if selectedPlaceID == id {
            name = savedPlaces[index].displayName
        }
    }

    func pinPlaceAsHome(_ id: String) {
        guard let index = savedPlaces.firstIndex(where: { $0.id == id }) else { return }
        let wasPinned = savedPlaces[index].isPinnedHome
        for idx in savedPlaces.indices {
            savedPlaces[idx].isPinnedHome = false
        }
        if !wasPinned {
            savedPlaces[index].isPinnedHome = true
            let item = savedPlaces.remove(at: index)
            savedPlaces.insert(item, at: 0)
            selectPlace(item)
        }
    }

    private func persistPlaces() {
        guard let data = try? JSONEncoder().encode(savedPlaces) else { return }
        UserDefaults.standard.set(data, forKey: Self.savedPlacesKey)
        UserDefaults(suiteName: BudgetSharedConstants.appGroupID)?.set(data, forKey: Self.savedPlacesKey)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "WeatherWidget")
        #endif
    }

    func refresh() async {
        defer { hasLooked = true }
        guard let spot else { return }
        let activeID = selectedPlaceID
        let found = await HangoutForecast.shared.hours(latitude: spot.latitude, longitude: spot.longitude)
        let filtered = found.filter { $0.time > Date().addingTimeInterval(-3_600) }
        hoursByKey[cacheKey(for: spot)] = found
        if let first = filtered.first, let activeID {
            placeSummaries[activeID] = (first.temperature, first.symbol)
        }

        // Only update visible state if user hasn't switched cities mid-request.
        guard activeID == selectedPlaceID else { return }
        if !filtered.isEmpty { hours = filtered }
        if let activePlace {
            name = activePlace.displayName
            timeZone = activePlace.timeZone
        } else {
            timeZone = .current
            if !LocationService.shared.currentPlaceName.isEmpty {
                name = LocationService.shared.currentPlaceName
            }
        }

        guard let shared = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) else { return }
        let place = [(spot.latitude * 100).rounded() / 100, (spot.longitude * 100).rounded() / 100]
        let sharedName = name
        var changed = false
        if shared.array(forKey: "h2_widget_place_v1") as? [Double] != place {
            shared.set(place, forKey: "h2_widget_place_v1")
            changed = true
        }
        if shared.string(forKey: "h2_widget_place_name_v1") != sharedName {
            shared.set(sharedName, forKey: "h2_widget_place_name_v1")
            changed = true
        }
        if shared.string(forKey: "h2_widget_timezone_v1") != timeZone.identifier {
            shared.set(timeZone.identifier, forKey: "h2_widget_timezone_v1")
            changed = true
        }
        if !filtered.isEmpty {
            let cachedHours = filtered.prefix(36).map { h in
                WidgetCachedWeatherPayload.HourPoint(
                    time: h.time,
                    temperature: h.temperature,
                    symbol: h.symbol,
                    feels: h.feelsLike,
                    windSpeedKmh: h.wind,
                    humidityPercent: h.humidity
                )
            }
            WidgetCachedWeatherPayload.save(
                WidgetCachedWeatherPayload(
                    placeName: sharedName.isEmpty ? "Current Area" : sharedName,
                    timeZoneID: timeZone.identifier,
                    latitude: spot.latitude,
                    longitude: spot.longitude,
                    hours: cachedHours,
                    updatedAt: Date()
                )
            )
            changed = true
        }
        if changed {
            #if canImport(WidgetKit) && !os(tvOS)
            WidgetCenter.shared.reloadTimelines(ofKind: "WeatherWidget")
            #endif
            NotificationCenter.default.post(name: .h2SharedTelemetryChanged, object: nil)
        }
    }

    func refreshAllSavedSummaries() async {
        for place in savedPlaces.prefix(8) {
            let found = await HangoutForecast.shared.hours(latitude: place.latitude, longitude: place.longitude)
            let upcoming = found.filter { $0.time > Date().addingTimeInterval(-3_600) }
            hoursByKey[cacheKey(for: place.coordinate)] = found
            if let first = upcoming.first {
                placeSummaries[place.id] = (first.temperature, first.symbol)
            }
        }
    }

    static func degrees(_ value: Double) -> String {
        MeasurementPrefs.current.formatTemperature(value)
    }
}

struct WeatherView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @ObservedObject private var weather = WeatherCenter.shared
    @ObservedObject private var location = LocationService.shared
    @ObservedObject private var measurements = MeasurementStore.shared

    @State private var day: Date?
    @State private var selectedHour: Date?
    @State private var expandedDay: Date?
    @State private var showingPlaces = false
    @State private var showingUnits = false
    @State private var activeReadinessID: String?

    private func formatHour(_ date: Date) -> String {
        var style = Date.FormatStyle.dateTime.hour().locale(store.activeAppLocale)
        style.timeZone = weather.timeZone
        return date.formatted(style)
    }

    private func formatClock(_ date: Date) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute().locale(store.activeAppLocale)
        style.timeZone = weather.timeZone
        return date.formatted(style)
    }

    private func formatDayName(_ date: Date) -> String {
        if weather.activeCalendar.isDateInToday(date) { return store.l("Today") }
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated).locale(store.activeAppLocale)
        style.timeZone = weather.timeZone
        return date.formatted(style)
    }

    private func heroSkyEffect(_ now: HangoutWeather.Hour) -> BuddyPlace {
        if now.symbol.contains("snow") || now.symbol.contains("sleet") { return .snow }
        if now.isWet { return .rain }
        if now.symbol.hasSuffix("_night") { return .night }
        return .prayer
    }

    private func place(_ advice: HangoutWeather.Advice) -> BuddyPlace {
        switch advice {
        case .snow: .snow
        case .wet, .thunder: .rain
        case .freezing, .cold, .hot, .windy, .good: .travel
        }
    }

    var body: some View {
        let prefs = measurements.prefs
        ToolPage(title: "Weather") {
            worldPlacesBar

            if let now = weather.hours.first {
                let look = HangoutWeather(hour: now)
                let cal = weather.activeCalendar
                let days = WeatherDay.days(weather.hours, calendar: cal)
                let todaySun = weather.spot.flatMap { PrayerMath.daylight(on: Date(), latitude: $0.latitude, longitude: $0.longitude, calendar: cal) }
                let tomorrowDate = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()
                let tomorrowSun = weather.spot.flatMap { PrayerMath.daylight(on: tomorrowDate, latitude: $0.latitude, longitude: $0.longitude, calendar: cal) }

                ZStack {
                    BuddyHero(
                        label: weather.name.isEmpty ? store.l("Right now") : weather.name,
                        amount: prefs.formatTemperature(now.temperature),
                        note: "\(store.l("Feels like")) \(prefs.formatTemperatureDetailed(now.feelsLike))\n\(store.l(look.advice.rawValue))",
                        place: place(look.advice)
                    ) {
                        HStack(spacing: 10) {
                            if let today = days.first {
                                Label(
                                    "H: \(prefs.formatTemperature(today.high))  L: \(prefs.formatTemperature(today.low))",
                                    systemImage: look.icon
                                )
                                .font(.system(.caption, design: .rounded, weight: .heavy))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(.white.opacity(0.14), in: .capsule)
                            }

                            TimelineView(.periodic(from: Date(), by: 60)) { context in
                                Label(formatClock(context.date), systemImage: "clock.fill")
                                    .font(.system(.caption, design: .rounded, weight: .heavy))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(.white.opacity(0.14), in: .capsule)
                            }

                            Spacer(minLength: 0)

                            Button {
                                H2Haptic.tap()
                                showingUnits = true
                            } label: {
                                Text(prefs.temperature.shortTitle)
                                    .font(.system(.caption, design: .rounded, weight: .black))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(.white.opacity(0.2), in: .capsule)
                            }
                            .buttonStyle(.h2Press)
                            .accessibilityLabel(store.l("Measurement units"))
                        }
                    }
                    .overlay {
                        AirAround(place: heroSkyEffect(now), ink: .white, isOn: !reducesMotion, atmosphere: now.atmosphere(isDaytime: !now.symbol.hasSuffix("_night")))
                            .clipShape(.rect(cornerRadius: 40, style: .continuous))
                    }
                }
                .padding(.horizontal)

                outdoorReadinessStrip(for: now)

                HalalCard {
                    HStack {
                        Text(store.l("Hour by hour")).h2Heading()
                        Spacer()
                        if selectedHour != nil {
                            Button(store.l("Clear")) {
                                withAnimation { selectedHour = nil }
                            }
                            .font(.caption.bold())
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(weather.hours.prefix(24).enumerated()), id: \.element.time) { index, hour in
                                let isSelected = selectedHour.map { abs($0.timeIntervalSince(hour.time)) < 1_800 } ?? (index == 0)
                                Button {
                                    withAnimation(reducesMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8)) {
                                        selectedHour = hour.time
                                    }
                                    H2Haptic.tap()
                                } label: {
                                    VStack(spacing: 8) {
                                        Text(index == 0 ? store.l("Now") : formatHour(hour.time))
                                            .font(.caption.bold())
                                            .foregroundStyle(isSelected ? store.activeAccent.inkHighlight : .secondary)
                                        Image(systemName: HangoutWeather(hour: hour).icon)
                                            .symbolRenderingMode(.multicolor)
                                            .font(.title3)
                                            .frame(height: 26)
                                        Text(prefs.formatTemperature(hour.temperature))
                                            .font(.system(.headline, design: .rounded, weight: .heavy))
                                        Text(hour.rain >= 0.1 ? prefs.formatRain(hour.rain) : " ")
                                            .font(.caption2.bold())
                                            .foregroundStyle(.cyan)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 10)
                                    .background(
                                        isSelected ? store.activeAccent.primary.opacity(0.22) : Color.clear,
                                        in: .rect(cornerRadius: 18, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .stroke(isSelected ? store.activeAccent.inkHighlight.opacity(0.6) : .clear, lineWidth: 1.5)
                                    )
                                    .accessibilityElement(children: .combine)
                                }
                                .buttonStyle(.h2Press)
                            }
                        }
                    }
                }

                WeatherChart(
                    hours: weather.hours,
                    day: $day,
                    selectedHour: $selectedHour,
                    timeZone: weather.timeZone
                )

                HalalCard {
                    Text(store.l("This week")).h2Heading()
                    let low = days.map(\.low).min() ?? 0
                    let high = max((days.map(\.high).max() ?? 1), low + 1)

                    ForEach(days) { weekDay in
                        let isExpanded = expandedDay == weekDay.date
                        let isChartSelected = day.map { cal.isDate($0, inSameDayAs: weekDay.date) } ?? false
                        VStack(spacing: 8) {
                            Button {
                                withAnimation(reducesMotion ? nil : .spring(response: 0.36, dampingFraction: 0.84)) {
                                    self.day = weekDay.date
                                    self.expandedDay = isExpanded ? nil : weekDay.date
                                }
                                H2Haptic.tap()
                            } label: {
                                HStack(spacing: 10) {
                                    Text(formatDayName(weekDay.date))
                                        .frame(width: 58, alignment: .leading)
                                    Image(systemName: HangoutWeather(hour: .init(time: weekDay.date, temperature: weekDay.high, wind: 0, rain: weekDay.rain, symbol: weekDay.symbol)).icon)
                                        .symbolRenderingMode(.multicolor)
                                        .frame(width: 28)
                                    Text(prefs.formatTemperature(weekDay.low))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 42, alignment: .trailing)
                                    GeometryReader { box in
                                        let width = max(16, box.size.width)
                                        let from = (weekDay.low - low) / (high - low) * width
                                        let to = (weekDay.high - low) / (high - low) * width
                                        Capsule().fill(.primary.opacity(0.12))
                                        Capsule()
                                            .fill(LinearGradient(colors: [.cyan, H2Theme.pop(.orange)], startPoint: .leading, endPoint: .trailing))
                                            .frame(width: max(8, to - from))
                                            .offset(x: min(from, width - 8))
                                    }
                                    .frame(height: 8)
                                    Text(prefs.formatTemperature(weekDay.high))
                                        .frame(width: 42, alignment: .trailing)
                                    Image(systemName: "chevron.down")
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                                }
                                .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                .padding(.vertical, 6)
                                .padding(.horizontal, 6)
                                .background(
                                    isChartSelected ? store.activeAccent.primary.opacity(0.12) : .clear,
                                    in: .rect(cornerRadius: 14, style: .continuous)
                                )
                                .frame(minHeight: 40)
                                .contentShape(.rect)
                                .accessibilityElement(children: .combine)
                            }
                            .buttonStyle(.h2Press)

                            if isExpanded {
                                dayExpandedDrawer(for: weekDay, prefs: prefs, cal: cal)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }
                    }
                }

                WeatherGrid(
                    hours: weather.hours,
                    sun: todaySun,
                    tomorrowSun: tomorrowSun,
                    timeZone: weather.timeZone,
                    placeName: weather.name
                )

                Link(store.l("Weather from MET Norway"), destination: HangoutForecast.source)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                HalalCard {
                    if weather.spot == nil {
                        Text(store.l("Allow location to see the weather where you are.")).font(.headline)
                        Button { location.requestPermissionIfNeeded() } label: {
                            Text(store.l("Use my location")).frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                    } else if weather.hasLooked {
                        Text(store.l("No forecast right now. Check your internet.")).font(.headline)
                        Button(store.l("Try again")) { Task { await weather.refresh() } }.buttonStyle(.bordered)
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .h2Trailing) {
                Button {
                    H2Haptic.tap()
                    showingUnits = true
                } label: {
                    Image(systemName: "ruler")
                }
                .accessibilityLabel(store.l("Measurement units"))

                Button {
                    H2Haptic.tap()
                    showingPlaces = true
                } label: {
                    Image(systemName: "globe")
                }
                .accessibilityLabel(store.l("World places"))
            }
        }
        .sheet(isPresented: $showingPlaces) {
            WorldPlacesSheet(weather: weather)
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
        }
        .sheet(isPresented: $showingUnits) {
            MeasurementSettingsSheet(measurements: measurements)
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
        }
        .task(id: location.currentLocation == nil) {
            await weather.refresh()
        }
        .task {
            await weather.refreshAllSavedSummaries()
        }
    }

    private var worldPlacesBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                let isLocalSelected = weather.selectedPlaceID == nil
                Button {
                    withAnimation { weather.selectPlace(nil) }
                    H2Haptic.tap()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "location.fill")
                            .font(.caption.bold())
                        Text(location.currentPlaceName.isEmpty ? store.l("Here") : location.currentPlaceName)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                    }
                    .foregroundStyle(isLocalSelected ? H2Theme.obsidianBlack : H2Theme.primaryText)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 38)
                    .background(isLocalSelected ? H2Theme.primaryText : H2Theme.obsidianElevated, in: .capsule)
                }
                .buttonStyle(.h2Press)

                ForEach(weather.savedPlaces) { city in
                    let isOn = weather.selectedPlaceID == city.id
                    let summary = weather.placeSummaries[city.id]
                    Button {
                        withAnimation { weather.selectPlace(city) }
                        H2Haptic.tap()
                    } label: {
                        HStack(spacing: 6) {
                            if city.isPinnedHome {
                                Image(systemName: "star.fill")
                                    .font(.caption2.bold())
                                    .foregroundStyle(isOn ? H2Theme.obsidianBlack : Color.yellow)
                            }
                            Text(city.displayName)
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                            if let summary {
                                Text(measurements.prefs.formatTemperature(summary.temp))
                                    .font(.caption.weight(.heavy))
                                    .opacity(isOn ? 0.85 : 0.7)
                            }
                        }
                        .foregroundStyle(isOn ? H2Theme.obsidianBlack : H2Theme.primaryText)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 38)
                        .background(isOn ? H2Theme.primaryText : H2Theme.obsidianElevated, in: .capsule)
                    }
                    .buttonStyle(.h2Press)
                    .contextMenu {
                        Button {
                            weather.pinPlaceAsHome(city.id)
                            H2Haptic.tap()
                        } label: {
                            Label(store.l(city.isPinnedHome ? "Unpin Home" : "Pin as Home"), systemImage: city.isPinnedHome ? "star.slash" : "star.fill")
                        }
                        Button {
                            showingPlaces = true
                        } label: {
                            Label(store.l("Edit Locations"), systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            weather.removePlace(city.id)
                        } label: {
                            Label(store.l("Remove"), systemImage: "trash")
                        }
                    }
                }

                Button {
                    H2Haptic.tap()
                    showingPlaces = true
                } label: {
                    Label(store.l("Places"), systemImage: "plus")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 38)
                        .background(store.activeAccent.primary.opacity(0.18), in: .capsule)
                }
                .buttonStyle(.h2Press)
            }
            .padding(.horizontal)
        }
    }

    private func outdoorReadinessStrip(for now: HangoutWeather.Hour) -> some View {
        let items = WeatherProMath.outdoorReadiness(for: now)
        return VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(items) { item in
                        let isSelected = activeReadinessID == item.id
                        let tone: Color = item.score >= 75 ? .green : item.score >= 45 ? .orange : .red
                        Button {
                            withAnimation(reducesMotion ? nil : .spring(response: 0.34, dampingFraction: 0.8)) {
                                activeReadinessID = isSelected ? nil : item.id
                            }
                            H2Haptic.tap()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(tone)
                                    .frame(width: 32, height: 32)
                                    .background(tone.opacity(0.16), in: .circle)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(store.l(item.title))
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                    Text("\(item.score)%")
                                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                        .foregroundStyle(H2Theme.primaryText)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(H2Theme.obsidianSurface, in: .capsule)
                            .overlay(
                                Capsule().stroke(isSelected ? tone : H2Theme.primaryText.opacity(0.08), lineWidth: isSelected ? 1.5 : 1)
                            )
                        }
                        .buttonStyle(.h2Press)
                    }
                }
                .padding(.horizontal)
            }

            if let selected = items.first(where: { $0.id == activeReadinessID }) {
                HalalCard {
                    HStack {
                        Label(store.l(selected.title), systemImage: selected.icon)
                            .font(.headline.bold())
                        Spacer()
                        Text("\(selected.score)%")
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(selected.score >= 75 ? .green : selected.score >= 45 ? .orange : .red)
                    }
                    Text(store.l(selected.verdict))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    @ViewBuilder
    private func dayExpandedDrawer(for weekDay: WeatherDay, prefs: MeasurementPrefs, cal: Calendar) -> some View {
        let daySun = weather.spot.flatMap {
            PrayerMath.daylight(on: weekDay.date, latitude: $0.latitude, longitude: $0.longitude, calendar: cal)
        }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                if weekDay.rain > 0.05 {
                    Label(prefs.formatRain(weekDay.rain), systemImage: "drop.fill")
                        .foregroundStyle(.cyan)
                } else {
                    Label(store.l("Dry"), systemImage: "sun.max.fill")
                        .foregroundStyle(.yellow)
                }
                Label("\(store.l("Wind")) \(prefs.formatWind(weekDay.windPeak))", systemImage: "wind")
                    .foregroundStyle(.mint)
                if weekDay.uvPeak >= 1 {
                    Label("UV \(Int(weekDay.uvPeak.rounded()))", systemImage: "sun.min.fill")
                        .foregroundStyle(.orange)
                }
            }
            .font(.caption.bold())

            HStack(spacing: 12) {
                if let daySun {
                    Label("\(store.l("Sunrise")) \(formatClock(daySun.rise))", systemImage: "sunrise.fill")
                    Label("\(store.l("Sunset")) \(formatClock(daySun.set))", systemImage: "sunset.fill")
                }
                if let humidity = weekDay.avgHumidity {
                    Label("\(Int(humidity.rounded()))%", systemImage: "humidity.fill")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 16, style: .continuous))
    }
}

/// Worldwide city search & saved weather locations manager.
struct WorldPlacesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject var weather: WeatherCenter
    @ObservedObject private var measurements = MeasurementStore.shared

    @State private var query = ""
    @State private var searchResults: [SavedWeatherPlace] = []
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?
    @State private var editingPlace: SavedWeatherPlace?
    @State private var nicknameDraft = ""
    #if os(iOS)
    @State private var editMode: EditMode = .inactive
    #endif

    var body: some View {
        NavigationStack {
            List {
                if !searchResults.isEmpty {
                    Section(store.l("Search results")) {
                        ForEach(searchResults) { place in
                            Button {
                                weather.addPlace(place)
                                H2Haptic.tap()
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(place.name)
                                            .font(.headline.bold())
                                            .foregroundStyle(H2Theme.primaryText)
                                        if !place.subtitle.isEmpty {
                                            Text(place.subtitle)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                }
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                } else if isSearching {
                    Section {
                        HStack {
                            ProgressView()
                            Text(store.l("Searching cities…")).foregroundStyle(.secondary)
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }

                Section {
                    Button {
                        weather.selectPlace(nil)
                        dismiss()
                    } label: {
                        HStack {
                            Label(store.l("Current location"), systemImage: "location.fill")
                            Spacer()
                            if weather.selectedPlaceID == nil {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                        }
                    }

                    ForEach(weather.savedPlaces) { city in
                        HStack(spacing: 10) {
                            Button {
                                weather.selectPlace(city)
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 5) {
                                            if city.isPinnedHome {
                                                Image(systemName: "star.fill")
                                                    .font(.caption2.bold())
                                                    .foregroundStyle(Color.yellow)
                                            }
                                            Text(city.displayName)
                                                .font(.headline.bold())
                                                .foregroundStyle(H2Theme.primaryText)
                                        }
                                        let subLabel = city.displayName != city.name ? "\(city.name) · \(city.subtitle)" : city.subtitle
                                        Text("\(subLabel) · \(localClock(for: city))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if let summary = weather.placeSummaries[city.id] {
                                        HStack(spacing: 6) {
                                            Image(systemName: HangoutWeather(hour: .init(time: Date(), temperature: summary.temp, wind: 0, rain: 0, symbol: summary.symbol)).icon)
                                                .symbolRenderingMode(.multicolor)
                                            Text(measurements.prefs.formatTemperature(summary.temp))
                                                .font(.headline.weight(.heavy))
                                        }
                                    }
                                    if weather.selectedPlaceID == city.id {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(store.activeAccent.inkHighlight)
                                    }
                                }
                            }
                            .buttonStyle(.plain)

                            Button {
                                weather.pinPlaceAsHome(city.id)
                                H2Haptic.tap()
                            } label: {
                                Image(systemName: city.isPinnedHome ? "star.fill" : "star")
                                    .font(.subheadline)
                                    .foregroundStyle(city.isPinnedHome ? Color.yellow : Color.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(store.l(city.isPinnedHome ? "Unpin Home" : "Pin as Home"))

                            Button {
                                editingPlace = city
                                nicknameDraft = city.nickname ?? city.name
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.subheadline)
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(store.l("Rename Location"))
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                weather.pinPlaceAsHome(city.id)
                                H2Haptic.tap()
                            } label: {
                                Label(store.l(city.isPinnedHome ? "Unpin" : "Pin"), systemImage: "star.fill")
                            }
                            .tint(.yellow)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                weather.removePlace(city.id)
                            } label: {
                                Label(store.l("Delete"), systemImage: "trash")
                            }
                        }
                    }
                    .onDelete { indices in
                        for index in indices {
                            weather.removePlace(weather.savedPlaces[index].id)
                        }
                    }
                    .onMove { source, destination in
                        weather.movePlaces(from: source, to: destination)
                    }
                } header: {
                    Text(store.l("Saved places"))
                } footer: {
                    Text(store.l("Tap the pencil to set a custom label, star to pin your home spot, or swipe to remove."))
                }
                .listRowBackground(H2Theme.obsidianSurface)

                let quickPresets = SavedWeatherPlace.presets.filter { preset in
                    !weather.savedPlaces.contains { $0.id == preset.id }
                }
                if !quickPresets.isEmpty {
                    Section(store.l("World presets")) {
                        ForEach(quickPresets) { preset in
                            Button {
                                weather.addPlace(preset)
                                H2Haptic.tap()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(preset.name).foregroundStyle(H2Theme.primaryText)
                                        Text(preset.subtitle).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle")
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                }
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("World places"))
            .h2InlineNavigationTitle()
            .searchable(text: $query, prompt: store.l("Search any city"))
            .onChange(of: query) { _, newValue in
                scheduleSearch(newValue)
            }
            #if os(iOS)
            .environment(\.editMode, $editMode)
            #endif
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) {
                    Button(editMode.isEditing ? store.l("Done Editing") : store.l("Edit")) {
                        withAnimation {
                            editMode = editMode.isEditing ? .inactive : .active
                        }
                    }
                }
                #endif
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }.fontWeight(.bold)
                }
            }
            .alert(
                store.l("Rename Location"),
                isPresented: Binding(get: { editingPlace != nil }, set: { if !$0 { editingPlace = nil } })
            ) {
                TextField(store.l("Custom nickname"), text: $nicknameDraft)
                Button(store.l("Save")) {
                    if let place = editingPlace {
                        weather.renamePlace(place.id, nickname: nicknameDraft)
                        H2Haptic.success()
                    }
                    editingPlace = nil
                }
                Button(store.l("Reset to City Name")) {
                    if let place = editingPlace {
                        weather.renamePlace(place.id, nickname: "")
                    }
                    editingPlace = nil
                }
                Button(store.l("Cancel"), role: .cancel) {
                    editingPlace = nil
                }
            } message: {
                if let place = editingPlace {
                    Text("\(place.name) (\(place.subtitle))")
                }
            }
        }
    }

    private func localClock(for place: SavedWeatherPlace) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute().locale(store.activeAppLocale)
        style.timeZone = place.timeZone
        return Date().formatted(style)
    }

    private func scheduleSearch(_ raw: String) {
        searchTask?.cancel()
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            searchResults = []
            isSearching = false
            return
        }
        isSearching = true
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = trimmed
            request.resultTypes = .address
            do {
                let response = try await MKLocalSearch(request: request).start()
                guard !Task.isCancelled else { return }
                searchResults = response.mapItems.prefix(8).map { item in
                    let coord = item.location.coordinate
                    let subtitle = item.addressRepresentations?.fullAddress(includingRegion: true, singleLine: true)
                        ?? item.address?.shortAddress
                        ?? ""
                    return SavedWeatherPlace(
                        id: String(format: "city-%.3f-%.3f", locale: Locale(identifier: "en_US_POSIX"), coord.latitude, coord.longitude),
                        name: item.name ?? trimmed,
                        subtitle: subtitle,
                        latitude: coord.latitude,
                        longitude: coord.longitude,
                        timeZoneIdentifier: item.timeZone?.identifier
                    )
                }
            } catch {
                if !Task.isCancelled { searchResults = [] }
            }
            isSearching = false
        }
    }
}

/// Interactive unit configurator shared across Weather, Body & Health widgets.
struct MeasurementSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject var measurements: MeasurementStore

    var body: some View {
        NavigationStack {
            Form {
                Section(store.l("Quick presets")) {
                    HStack(spacing: 12) {
                        Button {
                            measurements.applyMetricPreset()
                            H2Haptic.tap()
                        } label: {
                            Text(store.l("Metric (°C, km/h, mm, kg)")).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)

                        Button {
                            measurements.applyImperialPreset()
                            H2Haptic.tap()
                        } label: {
                            Text(store.l("Imperial (°F, mph, in, lb)")).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l("Weather units")) {
                    Picker(store.l("Temperature"), selection: $measurements.prefs.temperature) {
                        ForEach(TempUnitChoice.allCases) { unit in
                            Text(store.l(unit.title)).tag(unit)
                        }
                    }
                    Picker(store.l("Wind speed"), selection: $measurements.prefs.wind) {
                        ForEach(WindUnitChoice.allCases) { unit in
                            Text(unit.symbol).tag(unit)
                        }
                    }
                    Picker(store.l("Rain & snow"), selection: $measurements.prefs.rain) {
                        ForEach(RainUnitChoice.allCases) { unit in
                            Text(unit.symbol).tag(unit)
                        }
                    }
                    Picker(store.l("Pressure"), selection: $measurements.prefs.pressure) {
                        ForEach(PressureUnitChoice.allCases) { unit in
                            Text(unit.symbol).tag(unit)
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l("Health & body units")) {
                    Picker(store.l("Distance"), selection: $measurements.prefs.distance) {
                        ForEach(DistanceUnitChoice.allCases) { unit in
                            Text(unit.symbol).tag(unit)
                        }
                    }
                    Picker(store.l("Weight"), selection: $measurements.prefs.weight) {
                        ForEach(WeightUnitChoice.allCases) { unit in
                            Text(unit.symbol).tag(unit)
                        }
                    }
                    Picker(store.l("Water"), selection: $measurements.prefs.water) {
                        ForEach(WaterUnitChoice.allCases) { unit in
                            Text(unit.symbol).tag(unit)
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Measurement units"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }.fontWeight(.bold)
                }
            }
        }
    }
}
