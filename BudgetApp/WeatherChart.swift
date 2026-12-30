import Charts
import SwiftUI

/// One chart for everything in the forecast. Slide a finger across it to read any hour, or toggle 9-day outlook.
struct WeatherChart: View {
    enum Kind: String, CaseIterable, Identifiable {
        case temperature, feelsLike, rain, chance, wind, uv, humidity, dewPoint, pressure, clouds
        var id: String { rawValue }

        var title: String {
            switch self {
            case .temperature: "Temperature"
            case .feelsLike: "Feels like"
            case .rain: "Rain & snow"
            case .chance: "Rain chance"
            case .wind: "Wind"
            case .uv: "UV index"
            case .humidity: "Humidity"
            case .dewPoint: "Dew point"
            case .pressure: "Pressure"
            case .clouds: "Clouds"
            }
        }

        var tint: Color {
            switch self {
            case .temperature: H2Theme.pop(.orange)
            case .feelsLike: .red
            case .rain: .cyan
            case .chance: .blue
            case .wind: .mint
            case .uv: .yellow
            case .humidity: .blue
            case .dewPoint: .teal
            case .pressure: .purple
            case .clouds: .gray
            }
        }

        func value(_ hour: HangoutWeather.Hour, prefs: MeasurementPrefs) -> Double? {
            switch self {
            case .temperature: prefs.temperatureValue(hour.temperature)
            case .feelsLike: prefs.temperatureValue(hour.feelsLike)
            case .rain: prefs.rain.convert(mm: hour.rain)
            case .chance: hour.chance
            case .wind: prefs.wind.convert(kmh: hour.wind)
            case .uv: hour.uv
            case .humidity: hour.humidity
            case .dewPoint: hour.dewPoint.map { prefs.temperatureValue($0) }
            case .pressure: hour.pressure.map { prefs.pressure.convert(hpa: $0) }
            case .clouds: hour.clouds
            }
        }

        func words(_ value: Double, prefs: MeasurementPrefs) -> String {
            switch self {
            case .temperature, .feelsLike, .dewPoint:
                return "\(Int(value.rounded()))°"
            case .rain:
                let precision = prefs.rain == .mm ? (0...1) : (0...2)
                return "\(value.formatted(.number.precision(.fractionLength(precision)))) \(prefs.rain.symbol)"
            case .wind:
                return "\(Int(value.rounded())) \(prefs.wind.symbol)"
            case .uv:
                return "\(Int(value.rounded()))"
            case .humidity, .clouds, .chance:
                return "\(Int(value.rounded()))%"
            case .pressure:
                let digits = prefs.pressure == .kpa ? 1 : prefs.pressure == .inhg ? 2 : 0
                return "\(value.formatted(.number.precision(.fractionLength(digits)))) \(prefs.pressure.symbol)"
            }
        }
    }

    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var measurements = MeasurementStore.shared
    let hours: [HangoutWeather.Hour]
    /// `nil` shows the next 24 hours (unless `showAllDays` is toggled on).
    @Binding var day: Date?
    @Binding var selectedHour: Date?
    var timeZone: TimeZone = .current

    @State private var kind = Kind.temperature
    @State private var showAllDays = false

    /// The hours of one day, or the next 24.
    static func pick(_ hours: [HangoutWeather.Hour], day: Date?, calendar: Calendar = .current) -> [HangoutWeather.Hour] {
        guard let day else {
            return hours.first.map { first in hours.filter { $0.time < first.time.addingTimeInterval(25 * 3_600) } } ?? []
        }
        return hours.filter { calendar.isDate($0.time, inSameDayAs: day) }
    }

    private var activeCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal
    }

    private func formatAxisHour(_ date: Date) -> String {
        var style = Date.FormatStyle.dateTime.hour().locale(store.activeAppLocale)
        style.timeZone = timeZone
        return date.formatted(style)
    }

    private func formatScrubTime(_ date: Date) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated).hour().locale(store.activeAppLocale)
        style.timeZone = timeZone
        return date.formatted(style)
    }

    private func formatDayHeading(_ date: Date) -> String {
        if activeCalendar.isDateInToday(date) { return store.l("Today") }
        var style = Date.FormatStyle.dateTime.weekday(.wide).locale(store.activeAppLocale)
        style.timeZone = timeZone
        return date.formatted(style)
    }

    var body: some View {
        let prefs = measurements.prefs
        let shown = showAllDays && day == nil ? hours : Self.pick(hours, day: day, calendar: activeCalendar)
        let kinds = Kind.allCases.filter { candidate in shown.contains { candidate.value($0, prefs: prefs) != nil } }
        let near = selectedHour.flatMap { at in shown.min { abs($0.time.timeIntervalSince(at)) < abs($1.time.timeIntervalSince(at)) } }
        let primaryValues = shown.compactMap { kind.value($0, prefs: prefs) }
        let extraValues: [Double] = {
            if kind == .temperature { return shown.map { prefs.temperatureValue($0.feelsLike) } }
            if kind == .wind { return shown.compactMap(\.gust).map { prefs.wind.convert(kmh: $0) } }
            return []
        }()
        let values = primaryValues + extraValues
        let isZeroFloor = kind == .rain || kind == .chance || kind == .uv || kind == .humidity || kind == .clouds
        let pad = kind == .pressure ? 0.3 : 2.0
        let low = isZeroFloor ? 0 : ((values.min() ?? 0) - pad)
        let high = max((values.max() ?? 1) + (kind == .temperature || kind == .feelsLike ? 2 : kind == .pressure ? 0.3 : 0), low + (kind == .rain ? 2 : kind == .uv ? 4 : 1))

        HalalCard {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(day.map(formatDayHeading) ?? store.l(showAllDays ? "9-day outlook" : "Next 24 hours"))
                    .h2Heading()
                Spacer()
                if day != nil {
                    Button(store.l("Next 24 hours")) {
                        withAnimation { day = nil }
                    }
                    .font(.subheadline.bold())
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                } else {
                    Picker("", selection: $showAllDays) {
                        Text(store.l("24h")).tag(false)
                        Text(store.l("9d")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 108)
                }
            }

            VStack(alignment: .leading, spacing: 1) {
                if let near, let value = kind.value(near, prefs: prefs) {
                    let suffix: String = {
                        if kind == .temperature {
                            return " · \(store.l("Feels")) \(prefs.formatTemperature(near.feelsLike))"
                        }
                        if kind == .wind, let gust = near.gust {
                            return " · \(store.l("Gusts")) \(prefs.formatWind(gust))"
                        }
                        return ""
                    }()
                    Text("\(kind.words(value, prefs: prefs))\(suffix)")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(kind.tint)
                    Text(formatScrubTime(near.time))
                        .font(.subheadline.bold())
                        .foregroundStyle(.secondary)
                } else {
                    let headline: String = {
                        if kind == .rain {
                            return "\(kind.words(primaryValues.reduce(0, +), prefs: prefs)) \(store.l("in total"))"
                        }
                        return "\(kind.words(primaryValues.min() ?? 0, prefs: prefs)) – \(kind.words(primaryValues.max() ?? 0, prefs: prefs))"
                    }()
                    Text(headline)
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                    Text(store.l("Slide your finger across to see any hour."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 50, alignment: .topLeading)

            Chart {
                ForEach(shown, id: \.time) { hour in
                    if let value = kind.value(hour, prefs: prefs) {
                        if kind == .rain {
                            BarMark(
                                x: .value("Time", hour.time, unit: .hour),
                                y: .value(kind.title, value),
                                width: .ratio(0.7)
                            )
                            .foregroundStyle(kind.tint.gradient)
                            .cornerRadius(5)
                        } else {
                            AreaMark(
                                x: .value("Time", hour.time),
                                yStart: .value("Low", low),
                                yEnd: .value(kind.title, value)
                            )
                            .interpolationMethod(.monotone)
                            .foregroundStyle(LinearGradient(colors: [kind.tint.opacity(0.45), kind.tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))

                            LineMark(
                                x: .value("Time", hour.time),
                                y: .value(kind.title, value),
                                series: .value("Line", "Main")
                            )
                            .interpolationMethod(.monotone)
                            .foregroundStyle(kind.tint)
                            .lineStyle(StrokeStyle(lineWidth: 4, lineCap: .round))
                        }

                        if let other: Double = {
                            if kind == .temperature { return prefs.temperatureValue(hour.feelsLike) }
                            if kind == .wind, let gust = hour.gust { return prefs.wind.convert(kmh: gust) }
                            return nil
                        }() {
                            LineMark(
                                x: .value("Time", hour.time),
                                y: .value(kind.title, other),
                                series: .value("Line", "Other")
                            )
                            .interpolationMethod(.monotone)
                            .foregroundStyle(.white.opacity(0.75))
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [2, 6]))
                        }
                    }
                }

                if let near, let value = kind.value(near, prefs: prefs) {
                    RuleMark(x: .value("Time", near.time))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 2))
                    PointMark(x: .value("Time", near.time), y: .value(kind.title, value))
                        .foregroundStyle(.white)
                        .symbolSize(130)
                }
            }
            .chartYScale(domain: low...high)
            .chartXSelection(value: $selectedHour)
            .chartXAxis {
                if showAllDays && day == nil {
                    AxisMarks(values: .stride(by: .day, count: 2)) { mark in
                        AxisGridLine()
                        AxisValueLabel {
                            if let d = mark.as(Date.self) {
                                Text(d.formatted(.dateTime.weekday(.abbreviated).locale(store.activeAppLocale)))
                            }
                        }
                    }
                } else {
                    AxisMarks(values: .stride(by: .hour, count: 6)) { mark in
                        AxisGridLine()
                        AxisValueLabel {
                            if let d = mark.as(Date.self) {
                                Text(formatAxisHour(d))
                            }
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { mark in
                    AxisGridLine()
                    AxisValueLabel {
                        if let value = mark.as(Double.self) { Text(kind.words(value, prefs: prefs)) }
                    }
                }
            }
            .frame(height: 220)
            .animation(.snappy, value: kind)
            .animation(.snappy, value: day)
            .animation(.snappy, value: showAllDays)
            .onChange(of: near?.time) { _, time in if time != nil { H2Haptic.tap() } }

            if kind == .temperature || kind == .wind {
                Text(store.l(kind == .wind ? "The dotted line is gusts." : "The dotted line is what it feels like."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            PillPicker(selection: $kind, options: kinds.map { ($0, store.l($0.title)) })
                .padding(.horizontal, -18)
        }
    }
}
