import Charts
import SwiftUI

enum WeatherMath {
    /// 0 & 1 are a new moon, 0.5 is full. Counted from a new moon that's known to the minute.
    static func moon(_ date: Date) -> Double {
        let turns = date.timeIntervalSince1970 - 947_182_440, month = 29.530_588_853 * 86_400
        let part = (turns / month).truncatingRemainder(dividingBy: 1)
        return part < 0 ? part + 1 : part
    }

    static func moonName(_ part: Double) -> String {
        ["New moon", "Waxing crescent", "First quarter", "Waxing gibbous", "Full moon", "Waning gibbous", "Last quarter", "Waning crescent"][Int((part * 8).rounded()) % 8]
    }

    static func moonIcon(_ part: Double) -> String {
        ["moonphase.new.moon", "moonphase.waxing.crescent", "moonphase.first.quarter", "moonphase.waxing.gibbous", "moonphase.full.moon", "moonphase.waning.gibbous", "moonphase.last.quarter", "moonphase.waning.crescent"][Int((part * 8).rounded()) % 8]
    }

    /// Health Canada's groups.
    static func uvName(_ index: Double) -> String {
        switch index.rounded() {
        case ..<3: "Low"
        case ..<6: "Moderate"
        case ..<8: "High"
        case ..<11: "Very high"
        default: "Extreme"
        }
    }

    static func wind(_ degrees: Double) -> String {
        ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][Int((degrees / 45).rounded()) % 8]
    }

    /// Rising or falling over the next three hours.
    static func pressureTrend(_ hours: [HangoutWeather.Hour]) -> String {
        guard let now = hours.first?.pressure, let later = hours.dropFirst(3).first?.pressure else { return "Steady" }
        return later - now > 1 ? "Rising" : later - now < -1 ? "Falling" : "Steady"
    }
}

/// One square with a number, a few words & a small interactive picture of it.
struct WeatherTile<Picture: View>: View {
    @EnvironmentObject private var store: AppDataStore
    let title: String, icon: String, value: String, note: String
    var action: (() -> Void)? = nil
    @ViewBuilder var picture: Picture

    var body: some View {
        let card = VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Label(store.l(title), systemImage: icon)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                if action != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary.opacity(0.65))
                        .accessibilityHidden(true)
                }
            }
            Text(value)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            Spacer(minLength: 0)
            picture
            Text(note)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: false)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 162, alignment: .topLeading)
        .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(H2Theme.primaryText.opacity(0.06), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)

        if let action {
            Button(action: action) { card }
                .buttonStyle(.h2Press)
                .accessibilityHint(store.l("Tap for full chart and details"))
        } else {
            card
        }
    }
}

/// Everything about right now, two squares to a row. Every tile opens a rich detail view.
struct WeatherGrid: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @ObservedObject private var measurements = MeasurementStore.shared
    let hours: [HangoutWeather.Hour]
    let sun: (rise: Date, set: Date)?
    var tomorrowSun: (rise: Date, set: Date)? = nil
    var timeZone: TimeZone = .current
    var placeName: String = ""

    @State private var selectedMetric: WeatherDetailMetric?

    private func percent(_ value: Double) -> String { "\(Int(value.rounded()))%" }

    private func formatTime(_ date: Date) -> String {
        var format = Date.FormatStyle.dateTime.hour().minute().locale(store.activeAppLocale)
        format.timeZone = timeZone
        return date.formatted(format)
    }

    private func open(_ metric: WeatherDetailMetric) {
        H2Haptic.tap()
        selectedMetric = metric
    }

    var body: some View {
        if let now = hours.first {
            let prefs = measurements.prefs
            let next = Array(hours.prefix(24))
            let topUV = next.compactMap(\.uv).max() ?? 0
            let moon = WeatherMath.moon(Date())
            let rain24 = next.reduce(0.0) { $0 + $1.rain }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                WeatherTile(
                    title: "Feels like",
                    icon: "thermometer.medium",
                    value: prefs.formatTemperature(now.feelsLike),
                    note: store.l(now.feelsLike < now.temperature - 1.5 ? "The wind makes it colder." : now.feelsLike > now.temperature + 1.5 ? "It's humid, so it feels warmer." : "About the same as it is."),
                    action: { open(.feelsLike) }
                ) {
                    bar((now.feelsLike + 20) / 60, [.cyan, .mint, .orange, .red])
                }

                if let uv = now.uv {
                    WeatherTile(
                        title: "UV index",
                        icon: "sun.max.fill",
                        value: "\(Int(uv.rounded()))",
                        note: topUV >= 3 ? store.l("Wear sunscreen today.") : store.l(WeatherMath.uvName(uv)),
                        action: { open(.uv) }
                    ) {
                        bar(uv / 11, [.green, .yellow, .orange, .pink, .purple])
                    }
                }

                WeatherTile(
                    title: "Wind",
                    icon: "wind",
                    value: prefs.formatWind(now.wind),
                    note: now.gust.map { "\(store.l("Gusts")) \(prefs.formatWind($0))" } ?? store.l(WeatherProMath.beaufort(kmh: now.wind).title),
                    action: { open(.wind) }
                ) {
                    if let from = now.windFrom {
                        HStack(spacing: 8) {
                            Image(systemName: "location.north.fill")
                                .font(.system(size: 20, weight: .bold))
                                .rotationEffect(.degrees(from + 180))
                                .foregroundStyle(.cyan)
                                .animation(reducesMotion ? nil : .spring(response: 0.55, dampingFraction: 0.7), value: from)
                            Text("\(store.l("From")) \(WeatherMath.wind(from))")
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                        }
                    }
                }

                WeatherTile(
                    title: "Rain & snow",
                    icon: "drop.fill",
                    value: prefs.formatRain(rain24),
                    note: now.chance.map { "\(percent($0)) \(store.l("chance in the next hour"))" } ?? store.l("Over the next 24 hours"),
                    action: { open(.rain) }
                ) {
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(next.prefix(12), id: \.time) { hour in
                            Capsule()
                                .fill(hour.rain > 0 ? Color.cyan : .primary.opacity(0.14))
                                .frame(height: max(4, min(1, hour.rain / 3) * 30))
                        }
                    }
                    .frame(height: 30, alignment: .bottom)
                }

                if let sun {
                    let isDay = Date() > sun.rise && Date() < sun.set
                    WeatherTile(
                        title: isDay ? "Sunset" : "Sunrise",
                        icon: isDay ? "sunset.fill" : "sunrise.fill",
                        value: formatTime(isDay ? sun.set : sun.rise),
                        note: "\(store.l(isDay ? "Sunrise" : "Sunset")) \(formatTime(isDay ? sun.rise : sun.set))",
                        action: { open(.sun) }
                    ) {
                        SunPath(part: min(1, max(0, Date().timeIntervalSince(sun.rise) / max(1, sun.set.timeIntervalSince(sun.rise)))), isUp: isDay)
                            .frame(height: 34)
                    }
                }

                WeatherTile(
                    title: "Moon",
                    icon: "moon.fill",
                    value: percent(WeatherProMath.moonIlluminationPercent(phase: moon)),
                    note: store.l(WeatherMath.moonName(moon)),
                    action: { open(.moon) }
                ) {
                    HStack(spacing: 8) {
                        Image(systemName: WeatherMath.moonIcon(moon))
                            .font(.system(size: 30))
                            .foregroundStyle(.yellow)
                            .symbolEffect(.pulse, options: .repeating.speed(0.35), isActive: !reducesMotion)
                        Text("\(Int(WeatherProMath.daysUntilFullMoon().rounded()))d \(store.l("to full"))")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                }

                if let humidity = now.humidity {
                    WeatherTile(
                        title: "Humidity",
                        icon: "humidity.fill",
                        value: percent(humidity),
                        note: now.dewPoint.map { "\(store.l("Dew point")) \(prefs.formatTemperature($0))" } ?? "",
                        action: { open(.humidity) }
                    ) {
                        bar(humidity / 100, [.cyan.opacity(0.5), .blue])
                    }
                }

                if let pressure = now.pressure {
                    WeatherTile(
                        title: "Pressure",
                        icon: "gauge.with.dots.needle.50percent",
                        value: prefs.formatPressure(pressure),
                        note: store.l(WeatherMath.pressureTrend(hours)),
                        action: { open(.pressure) }
                    ) {
                        bar((pressure - 970) / 80, [.indigo, .teal])
                    }
                }

                if let dew = now.dewPoint {
                    WeatherTile(
                        title: "Dew point",
                        icon: "drop.degreesign.fill",
                        value: prefs.formatTemperature(dew),
                        note: store.l(dew >= 18 ? "The air feels sticky." : dew <= 0 ? "The air is dry. Drink some water." : "The air feels comfortable."),
                        action: { open(.dewPoint) }
                    ) {
                        bar((dew + 15) / 40, [.orange.opacity(0.6), .green, .blue])
                    }
                }

                if let clouds = now.clouds {
                    WeatherTile(
                        title: "Clouds",
                        icon: "cloud.fill",
                        value: percent(clouds),
                        note: (now.fog ?? 0) >= 20 ? "\(store.l("Fog")) \(percent(now.fog ?? 0))" : store.l("No fog"),
                        action: { open(.clouds) }
                    ) {
                        bar(clouds / 100, [.white.opacity(0.4), .gray])
                    }
                }
            }
            .padding(.horizontal)
            .sheet(item: $selectedMetric) { metric in
                WeatherDetailSheet(
                    metric: metric,
                    hours: hours,
                    sun: sun,
                    tomorrowSun: tomorrowSun,
                    timeZone: timeZone,
                    placeName: placeName
                )
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
            }
        }
    }

    private func bar(_ part: Double, _ colours: [Color]) -> some View {
        GeometryReader { box in
            let at = min(1, max(0, part)) * max(0, box.size.width - 14)
            Capsule().fill(LinearGradient(colors: colours, startPoint: .leading, endPoint: .trailing)).frame(height: 8).offset(y: 3)
            Circle().fill(.white).frame(width: 14, height: 14).shadow(radius: 2).offset(x: at)
        }
        .frame(height: 14)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Interactive deep-dive sheet opened by tapping any tile in WeatherGrid.
struct WeatherDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var measurements = MeasurementStore.shared

    let metric: WeatherDetailMetric
    let hours: [HangoutWeather.Hour]
    let sun: (rise: Date, set: Date)?
    let tomorrowSun: (rise: Date, set: Date)?
    let timeZone: TimeZone
    let placeName: String

    @State private var showFullWeek = false
    @State private var touchedTime: Date?
    @State private var selectedMetric: WeatherDetailMetric

    init(
        metric: WeatherDetailMetric,
        hours: [HangoutWeather.Hour],
        sun: (rise: Date, set: Date)?,
        tomorrowSun: (rise: Date, set: Date)?,
        timeZone: TimeZone,
        placeName: String
    ) {
        self.metric = metric
        self.hours = hours
        self.sun = sun
        self.tomorrowSun = tomorrowSun
        self.timeZone = timeZone
        self.placeName = placeName
        _selectedMetric = State(initialValue: metric)
    }

    private var shownHours: [HangoutWeather.Hour] {
        if showFullWeek { return hours }
        guard let first = hours.first else { return [] }
        return hours.filter { $0.time <= first.time.addingTimeInterval(25 * 3_600) }
    }

    private func formatClock(_ date: Date) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute().locale(store.activeAppLocale)
        style.timeZone = timeZone
        return date.formatted(style)
    }

    private func formatHourDay(_ date: Date) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated).hour().locale(store.activeAppLocale)
        style.timeZone = timeZone
        return date.formatted(style)
    }

    private func metricValue(_ hour: HangoutWeather.Hour) -> Double? {
        let prefs = measurements.prefs
        switch selectedMetric {
        case .feelsLike: return prefs.temperatureValue(hour.feelsLike)
        case .uv: return hour.uv
        case .wind: return prefs.wind.convert(kmh: hour.wind)
        case .rain: return prefs.rain.convert(mm: hour.rain)
        case .sun: return hour.uv ?? (100 - (hour.clouds ?? 50))
        case .moon: return nil
        case .humidity: return hour.humidity
        case .pressure: return hour.pressure.map { prefs.pressure.convert(hpa: $0) }
        case .dewPoint: return hour.dewPoint.map { prefs.temperatureValue($0) }
        case .clouds: return hour.clouds
        }
    }

    private func formatMetricValue(_ value: Double) -> String {
        let prefs = measurements.prefs
        switch selectedMetric {
        case .feelsLike, .dewPoint:
            return "\(Int(value.rounded()))\(prefs.temperature.shortTitle)"
        case .uv:
            return "\(Int(value.rounded()))"
        case .wind:
            return "\(Int(value.rounded())) \(prefs.wind.symbol)"
        case .rain:
            let p = prefs.rain == .mm ? (0...1) : (0...2)
            return "\(value.formatted(.number.precision(.fractionLength(p)))) \(prefs.rain.symbol)"
        case .pressure:
            let digits = prefs.pressure == .kpa ? 1 : prefs.pressure == .inhg ? 2 : 0
            return "\(value.formatted(.number.precision(.fractionLength(digits)))) \(prefs.pressure.symbol)"
        case .humidity, .clouds, .sun, .moon:
            return "\(Int(value.rounded()))%"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    metricPickerStrip
                    heroSummaryCard
                    if selectedMetric == .wind {
                        windCompassAndBeaufortCard
                    }
                    if selectedMetric == .sun {
                        solarScheduleCard
                    }
                    if selectedMetric == .moon {
                        lunarCycleCard
                    } else {
                        hourlyTrendChartCard
                    }
                    if selectedMetric == .uv, let uv = hours.first?.uv {
                        uvAdviceCard(uv: uv)
                    }
                    if selectedMetric == .dewPoint || selectedMetric == .humidity, let dew = hours.first?.dewPoint {
                        dewComfortCard(dew: dew)
                    }
                    if selectedMetric == .feelsLike, let now = hours.first {
                        feelsComparisonCard(now: now)
                    }
                    if selectedMetric == .rain {
                        rainSummaryCard
                    }
                    if selectedMetric == .pressure {
                        pressureBarometerCard
                    }
                    if selectedMetric == .clouds {
                        cloudVisibilityCard
                    }
                }
                .padding(.vertical, 16)
            }
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l(selectedMetric.title))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !placeName.isEmpty {
                        Text(placeName)
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }.fontWeight(.bold)
                }
            }
        }
    }

    private var metricPickerStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(WeatherDetailMetric.allCases) { item in
                    let isOn = item == selectedMetric
                    Button {
                        withAnimation(reducesMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) {
                            selectedMetric = item
                            touchedTime = nil
                        }
                        H2Haptic.tap()
                    } label: {
                        Label(store.l(item.title), systemImage: item.icon)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(isOn ? H2Theme.obsidianBlack : H2Theme.primaryText)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 38)
                            .background(isOn ? item.tint : H2Theme.obsidianElevated, in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
        }
    }

    @ViewBuilder
    private var heroSummaryCard: some View {
        let now = hours.first
        let prefs = measurements.prefs
        HalalCard {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(selectedMetric.tint.opacity(0.18))
                        .frame(width: 56, height: 56)
                    Image(systemName: selectedMetric.icon)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(selectedMetric.tint)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(heroHeadline(now: now, prefs: prefs))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                    Text(heroSubtitle(now: now, prefs: prefs))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func heroHeadline(now: HangoutWeather.Hour?, prefs: MeasurementPrefs) -> String {
        switch selectedMetric {
        case .feelsLike:
            return now.map { prefs.formatTemperatureDetailed($0.feelsLike) } ?? "--"
        case .uv:
            return now?.uv.map { "\(Int($0.rounded())) · \(store.l(WeatherMath.uvName($0)))" } ?? "--"
        case .wind:
            return now.map { prefs.formatWind($0.wind) } ?? "--"
        case .rain:
            let sum = hours.prefix(24).reduce(0.0) { $0 + $1.rain }
            return prefs.formatRain(sum)
        case .sun:
            if let sun {
                let mins = Int(sun.set.timeIntervalSince(sun.rise) / 60)
                return "\(mins / 60)h \(mins % 60)m"
            }
            return "--"
        case .moon:
            let m = WeatherMath.moon(Date())
            return "\(Int(WeatherProMath.moonIlluminationPercent(phase: m).rounded()))%"
        case .humidity:
            return now?.humidity.map { "\(Int($0.rounded()))%" } ?? "--"
        case .pressure:
            return now?.pressure.map { prefs.formatPressure($0) } ?? "--"
        case .dewPoint:
            return now?.dewPoint.map { prefs.formatTemperatureDetailed($0) } ?? "--"
        case .clouds:
            return now?.clouds.map { "\(Int($0.rounded()))%" } ?? "--"
        }
    }

    private func heroSubtitle(now: HangoutWeather.Hour?, prefs: MeasurementPrefs) -> String {
        switch selectedMetric {
        case .feelsLike:
            return now.map { "\(store.l("Actual")): \(prefs.formatTemperatureDetailed($0.temperature))" } ?? ""
        case .uv:
            let peak = hours.prefix(24).compactMap(\.uv).max() ?? 0
            return "\(store.l("24h peak UV")): \(Int(peak.rounded()))"
        case .wind:
            if let from = now?.windFrom {
                return "\(store.l("From")) \(WeatherMath.wind(from)) · \(store.l(WeatherProMath.beaufort(kmh: now?.wind ?? 0).title))"
            }
            return store.l(WeatherProMath.beaufort(kmh: now?.wind ?? 0).title)
        case .rain:
            return now?.chance.map { "\(Int($0.rounded()))% \(store.l("chance in the next hour"))" } ?? store.l("Total over next 24h")
        case .sun:
            if let sun {
                return "\(store.l("Sunrise")) \(formatClock(sun.rise)) · \(store.l("Sunset")) \(formatClock(sun.set))"
            }
            return ""
        case .moon:
            return store.l(WeatherMath.moonName(WeatherMath.moon(Date())))
        case .humidity:
            return now?.dewPoint.map { "\(store.l("Dew point")): \(prefs.formatTemperatureDetailed($0))" } ?? ""
        case .pressure:
            return "\(store.l("Trend")): \(store.l(WeatherMath.pressureTrend(hours)))"
        case .dewPoint:
            return now?.dewPoint.map { store.l(WeatherProMath.dewComfort(celsius: $0).zone) } ?? ""
        case .clouds:
            return (now?.fog ?? 0) >= 15 ? "\(store.l("Fog")): \(Int((now?.fog ?? 0).rounded()))%" : store.l("Clear visibility")
        }
    }

    @ViewBuilder
    private var hourlyTrendChartCard: some View {
        let points = shownHours.compactMap { hour -> (hour: HangoutWeather.Hour, val: Double)? in
            guard let v = metricValue(hour) else { return nil }
            return (hour, v)
        }
        let near = touchedTime.flatMap { at in points.min { abs($0.hour.time.timeIntervalSince(at)) < abs($1.hour.time.timeIntervalSince(at)) } }
        let values = points.map(\.val)
        let extraValues: [Double] = {
            let prefs = measurements.prefs
            if selectedMetric == .feelsLike {
                return shownHours.map { prefs.temperatureValue($0.temperature) }
            }
            if selectedMetric == .wind {
                return shownHours.compactMap(\.gust).map { prefs.wind.convert(kmh: $0) }
            }
            return []
        }()
        let allVals = values + extraValues
        let pad = selectedMetric == .pressure ? 0.4 : 2.0
        let low = (selectedMetric == .rain || selectedMetric == .uv || selectedMetric == .humidity || selectedMetric == .clouds) ? 0 : ((allVals.min() ?? 0) - pad)
        let high = max((allVals.max() ?? 10) + pad, low + 1)

        HalalCard {
            HStack {
                Text(store.l(showFullWeek ? "9-day outlook" : "Next 24 hours")).h2Heading()
                Spacer()
                Picker("", selection: $showFullWeek) {
                    Text(store.l("24h")).tag(false)
                    Text(store.l("9d")).tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 112)
            }

            if let near {
                Text("\(formatMetricValue(near.val)) · \(formatHourDay(near.hour.time))")
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .foregroundStyle(selectedMetric.tint)
            } else if let minVal = values.min(), let maxVal = values.max() {
                Text("\(store.l("Range")): \(formatMetricValue(minVal)) – \(formatMetricValue(maxVal))")
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
            }

            if !points.isEmpty {
                Chart {
                    ForEach(points, id: \.hour.time) { pt in
                        if selectedMetric == .rain {
                            BarMark(
                                x: .value("Time", pt.hour.time),
                                y: .value("Value", pt.val),
                                width: .ratio(0.68)
                            )
                            .foregroundStyle(selectedMetric.tint.gradient)
                            .cornerRadius(4)
                        } else {
                            AreaMark(
                                x: .value("Time", pt.hour.time),
                                yStart: .value("Low", low),
                                yEnd: .value("Value", pt.val)
                            )
                            .interpolationMethod(.monotone)
                            .foregroundStyle(LinearGradient(colors: [selectedMetric.tint.opacity(0.42), selectedMetric.tint.opacity(0.03)], startPoint: .top, endPoint: .bottom))

                            LineMark(
                                x: .value("Time", pt.hour.time),
                                y: .value("Value", pt.val),
                                series: .value("Series", "Primary")
                            )
                            .interpolationMethod(.monotone)
                            .foregroundStyle(selectedMetric.tint)
                            .lineStyle(StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        }

                        if selectedMetric == .feelsLike {
                            let actual = measurements.prefs.temperatureValue(pt.hour.temperature)
                            LineMark(
                                x: .value("Time", pt.hour.time),
                                y: .value("Value", actual),
                                series: .value("Series", "Actual")
                            )
                            .interpolationMethod(.monotone)
                            .foregroundStyle(.white.opacity(0.75))
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [3, 5]))
                        } else if selectedMetric == .wind, let gust = pt.hour.gust {
                            let gVal = measurements.prefs.wind.convert(kmh: gust)
                            LineMark(
                                x: .value("Time", pt.hour.time),
                                y: .value("Value", gVal),
                                series: .value("Series", "Gusts")
                            )
                            .interpolationMethod(.monotone)
                            .foregroundStyle(.white.opacity(0.72))
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [3, 5]))
                        }
                    }

                    if let near {
                        RuleMark(x: .value("Selected", near.hour.time))
                            .foregroundStyle(.white.opacity(0.55))
                        PointMark(x: .value("Selected", near.hour.time), y: .value("Value", near.val))
                            .foregroundStyle(.white)
                            .symbolSize(110)
                    }
                }
                .chartYScale(domain: low...high)
                .chartXSelection(value: $touchedTime)
                .chartYAxis {
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { mark in
                        AxisGridLine()
                        AxisValueLabel {
                            if let v = mark.as(Double.self) { Text(formatMetricValue(v)) }
                        }
                    }
                }
                .frame(height: 220)
                .animation(.snappy, value: showFullWeek)
                .animation(.snappy, value: selectedMetric)
            }
        }
    }

    @ViewBuilder
    private var windCompassAndBeaufortCard: some View {
        if let now = hours.first {
            let b = WeatherProMath.beaufort(kmh: now.wind)
            HalalCard {
                Text(store.l("Wind compass & Beaufort scale")).h2Heading()
                HStack(spacing: 18) {
                    ZStack {
                        Circle()
                            .stroke(H2Theme.primaryText.opacity(0.14), lineWidth: 2)
                            .frame(width: 98, height: 98)
                        ForEach(["N", "E", "S", "W"], id: \.self) { dir in
                            Text(dir)
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(.secondary)
                                .offset(
                                    x: dir == "E" ? 39 : dir == "W" ? -39 : 0,
                                    y: dir == "S" ? 39 : dir == "N" ? -39 : 0
                                )
                        }
                        if let from = now.windFrom {
                            Image(systemName: "location.north.fill")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(.mint)
                                .rotationEffect(.degrees(from + 180))
                                .animation(reducesMotion ? nil : .spring(response: 0.6, dampingFraction: 0.68), value: from)
                        }
                    }
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(store.l("Beaufort")) \(b.level) · \(store.l(b.title))")
                            .font(.system(.headline, design: .rounded, weight: .heavy))
                            .foregroundStyle(.mint)
                        Text(store.l(b.note))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let from = now.windFrom {
                            Text("\(store.l("Bearing")): \(Int(from.rounded()))° (\(WeatherMath.wind(from)))")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    @ViewBuilder
    private var solarScheduleCard: some View {
        if let sun {
            let schedule = SolarSchedule.compute(
                sunrise: sun.rise,
                sunset: sun.set,
                tomorrowSunrise: tomorrowSun?.rise,
                tomorrowSunset: tomorrowSun?.set
            )
            let isUp = Date() > sun.rise && Date() < sun.set
            let progress = min(1, max(0, Date().timeIntervalSince(sun.rise) / max(1, sun.set.timeIntervalSince(sun.rise))))

            HalalCard {
                Text(store.l("Solar arc & golden hour")).h2Heading()
                SunPath(part: progress, isUp: isUp)
                    .frame(height: 82)
                    .padding(.vertical, 6)

                let rows: [(String, String, String)] = [
                    ("Dawn", "twilight", formatClock(schedule.dawn)),
                    ("Sunrise", "sunrise.fill", formatClock(schedule.sunrise)),
                    ("Morning golden hour", "sun.haze.fill", "\(formatClock(schedule.sunrise)) – \(formatClock(schedule.goldenMorningEnd))"),
                    ("Solar noon", "sun.max.fill", formatClock(schedule.solarNoon)),
                    ("Evening golden hour", "sun.horizon.fill", "\(formatClock(schedule.goldenEveningStart)) – \(formatClock(schedule.sunset))"),
                    ("Sunset", "sunset.fill", formatClock(schedule.sunset)),
                    ("Dusk", "moon.haze.fill", formatClock(schedule.dusk))
                ]
                ForEach(rows, id: \.0) { row in
                    HStack {
                        Label(store.l(row.0), systemImage: row.1)
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(row.2)
                            .font(.subheadline.weight(.heavy))
                            .monospacedDigit()
                    }
                }
                if abs(schedule.deltaVsTomorrowSeconds) >= 10 {
                    let deltaMin = Int((schedule.deltaVsTomorrowSeconds / 60).rounded())
                    Text(deltaMin > 0 ? "\(store.l("Tomorrow is")) +\(deltaMin)m \(store.l("longer"))" : "\(store.l("Tomorrow is")) \(abs(deltaMin))m \(store.l("shorter"))")
                        .font(.caption.bold())
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    @ViewBuilder
    private var lunarCycleCard: some View {
        let nowPhase = WeatherMath.moon(Date())
        let curve = WeatherProMath.lunarCycleCurve(days: 30)
        HalalCard {
            Text(store.l("30-day lunar cycle")).h2Heading()
            HStack(spacing: 16) {
                MoonPhaseDisc(phase: nowPhase)
                    .frame(width: 68, height: 68)
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.l(WeatherMath.moonName(nowPhase)))
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                    Text("\(store.l("Full moon in")) \(Int(WeatherProMath.daysUntilFullMoon().rounded())) \(store.l("days"))")
                        .font(.subheadline.bold())
                        .foregroundStyle(.yellow)
                    Text("\(store.l("New moon in")) \(Int(WeatherProMath.daysUntilNewMoon().rounded())) \(store.l("days"))")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            Chart(curve) { point in
                AreaMark(
                    x: .value("Date", point.date),
                    y: .value("Illumination", point.illuminationPercent)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(LinearGradient(colors: [.yellow.opacity(0.45), .yellow.opacity(0.03)], startPoint: .top, endPoint: .bottom))

                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Illumination", point.illuminationPercent)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(.yellow)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            .chartYScale(domain: 0...100)
            .frame(height: 180)
        }
    }

    private func uvAdviceCard(uv: Double) -> some View {
        let info = WeatherProMath.uvAdvice(uv: uv)
        return HalalCard {
            Text(store.l("Sun safety")).h2Heading()
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.l("Unprotected exposure"))
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text(info.safeMinutes)
                        .font(.system(.title2, design: .rounded, weight: .heavy))
                        .foregroundStyle(.yellow)
                }
                Spacer()
                Text(store.l(info.label))
                    .font(.headline.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.yellow.opacity(0.18), in: .capsule)
            }
            Text(store.l(info.tip))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func dewComfortCard(dew: Double) -> some View {
        let info = WeatherProMath.dewComfort(celsius: dew)
        return HalalCard {
            Text(store.l("Air comfort")).h2Heading()
            Text(store.l(info.zone))
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .foregroundStyle(.teal)
            Text(store.l(info.note))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func feelsComparisonCard(now: HangoutWeather.Hour) -> some View {
        let prefs = measurements.prefs
        let diff = Int((prefs.temperatureValue(now.feelsLike) - prefs.temperatureValue(now.temperature)).rounded())
        return HalalCard {
            Text(store.l("Wind chill & heat index")).h2Heading()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Actual")).font(.caption.bold()).foregroundStyle(.secondary)
                    Text(prefs.formatTemperatureDetailed(now.temperature)).font(.title2.bold())
                }
                Spacer()
                VStack(alignment: .center, spacing: 2) {
                    Text(store.l("Difference")).font(.caption.bold()).foregroundStyle(.secondary)
                    Text(diff == 0 ? "0°" : (diff > 0 ? "+\(diff)°" : "\(diff)°"))
                        .font(.title2.bold())
                        .foregroundStyle(diff < 0 ? .cyan : diff > 0 ? .orange : .primary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(store.l("Feels like")).font(.caption.bold()).foregroundStyle(.secondary)
                    Text(prefs.formatTemperatureDetailed(now.feelsLike)).font(.title2.bold()).foregroundStyle(.orange)
                }
            }
        }
    }

    private var rainSummaryCard: some View {
        let prefs = measurements.prefs
        let sum24 = hours.prefix(24).reduce(0.0) { $0 + $1.rain }
        let sumWeek = WeatherDay.days(hours).reduce(0.0) { $0 + $1.rain }
        return HalalCard {
            Text(store.l("Precipitation totals")).h2Heading()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Next 24 hours")).font(.caption.bold()).foregroundStyle(.secondary)
                    Text(prefs.formatRain(sum24)).font(.title2.bold()).foregroundStyle(.cyan)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(store.l("9-day total")).font(.caption.bold()).foregroundStyle(.secondary)
                    Text(prefs.formatRain(sumWeek)).font(.title2.bold()).foregroundStyle(.blue)
                }
            }
        }
    }

    private var pressureBarometerCard: some View {
        let trend = WeatherMath.pressureTrend(hours)
        let tip: String = switch trend {
        case "Rising": "Rising air pressure usually brings clearer, calmer skies."
        case "Falling": "Falling air pressure often signals clouds, wind, or rain moving in."
        default: "Steady pressure points to little weather change right ahead."
        }
        return HalalCard {
            Text(store.l("Barometer outlook")).h2Heading()
            Text(store.l(trend))
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .foregroundStyle(.purple)
            Text(store.l(tip))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var cloudVisibilityCard: some View {
        let clouds = hours.first?.clouds ?? 50
        let fog = hours.first?.fog ?? 0
        let clear = max(0, Int((100 - clouds).rounded()))
        return HalalCard {
            Text(store.l("Sky & visibility")).h2Heading()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Clear sky")).font(.caption.bold()).foregroundStyle(.secondary)
                    Text("\(clear)%").font(.title2.bold()).foregroundStyle(.cyan)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(store.l("Fog cover")).font(.caption.bold()).foregroundStyle(.secondary)
                    Text("\(Int(fog.rounded()))%").font(.title2.bold()).foregroundStyle(.gray)
                }
            }
        }
    }
}

/// Custom-rendered 2D lunar illumination disc matching `phase` in 0...1 (0 = new, 0.5 = full).
struct MoonPhaseDisc: View {
    let phase: Double

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
            context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(0.14)))
            context.stroke(Path(ellipseIn: rect), with: .color(.yellow.opacity(0.45)), lineWidth: 1.5)

            let r = rect.width / 2
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let steps = 40
            let waxing = phase <= 0.5
            let illumination = (1 - cos(phase * 2 * .pi)) / 2
            let innerRadiusScale = abs(2 * illumination - 1)
            let bulgeRight = phase < 0.25 || phase > 0.75

            var lit = Path()
            for step in 0...steps {
                let angle = -Double.pi / 2 + Double(step) / Double(steps) * Double.pi
                let xOffset = cos(angle) * r * (waxing ? 1 : -1)
                let pt = CGPoint(x: center.x + xOffset, y: center.y + sin(angle) * r)
                if step == 0 { lit.move(to: pt) } else { lit.addLine(to: pt) }
            }
            for step in stride(from: steps, through: 0, by: -1) {
                let angle = -Double.pi / 2 + Double(step) / Double(steps) * Double.pi
                let sign: Double = bulgeRight ? (waxing ? 1 : -1) : (waxing ? -1 : 1)
                let xOffset = cos(angle) * r * innerRadiusScale * sign
                let pt = CGPoint(x: center.x + xOffset, y: center.y + sin(angle) * r)
                lit.addLine(to: pt)
            }
            lit.closeSubpath()
            context.fill(lit, with: .color(.yellow))
        }
        .accessibilityHidden(true)
    }
}

/// The sun on its way across the day.
struct SunPath: View {
    let part: Double
    let isUp: Bool

    var body: some View {
        Canvas { context, size in
            func spot(_ at: Double) -> CGPoint {
                CGPoint(x: 8 + at * (size.width - 16), y: size.height - 6 - sin(at * .pi) * (size.height - 16))
            }
            let horizonY = size.height - 6
            var horizon = Path()
            horizon.move(to: CGPoint(x: 8, y: horizonY))
            horizon.addLine(to: CGPoint(x: size.width - 8, y: horizonY))
            context.stroke(horizon, with: .color(.primary.opacity(0.14)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))

            var path = Path()
            path.move(to: spot(0))
            for step in 1...40 { path.addLine(to: spot(Double(step) / 40)) }
            context.stroke(path, with: .color(.primary.opacity(0.24)), style: StrokeStyle(lineWidth: 4, lineCap: .round))

            guard isUp else { return }
            var traversed = Path()
            traversed.move(to: spot(0))
            let endStep = max(1, Int((part * 40).rounded()))
            for step in 1...endStep { traversed.addLine(to: spot(Double(step) / 40 * part)) }
            context.stroke(traversed, with: .color(.orange.opacity(0.85)), style: StrokeStyle(lineWidth: 4, lineCap: .round))

            let sun = spot(part)
            context.fill(Path(ellipseIn: CGRect(x: sun.x - 10, y: sun.y - 10, width: 20, height: 20)), with: .color(.yellow.opacity(0.25)))
            context.fill(Path(ellipseIn: CGRect(x: sun.x - 6, y: sun.y - 6, width: 12, height: 12)), with: .color(.yellow))
        }
        .accessibilityHidden(true)
    }
}
