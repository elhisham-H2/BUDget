import Charts
import SwiftUI

/// One chart for everything in the forecast. Slide a finger across it to read any hour.
struct WeatherChart: View {
    enum Kind: String, CaseIterable, Identifiable {
        case temperature, rain, wind, uv, humidity, clouds, pressure
        var id: String { rawValue }
        var title: String { switch self { case .temperature: "Temperature"; case .rain: "Rain & snow"; case .wind: "Wind"; case .uv: "UV index"; case .humidity: "Humidity"; case .clouds: "Clouds"; case .pressure: "Pressure" } }
        var tint: Color { switch self { case .temperature: H2Theme.pop(.orange); case .rain: .cyan; case .wind: .mint; case .uv: .yellow; case .humidity: .blue; case .clouds: .gray; case .pressure: .purple } }
        func value(_ hour: HangoutWeather.Hour) -> Double? {
            switch self { case .temperature: hour.temperature; case .rain: hour.rain; case .wind: hour.wind; case .uv: hour.uv; case .humidity: hour.humidity; case .clouds: hour.clouds; case .pressure: hour.pressure.map { $0 / 10 } }
        }
        func words(_ value: Double) -> String {
            switch self {
            case .temperature: WeatherCenter.degrees(value)
            case .rain: "\(value.formatted(.number.precision(.fractionLength(0...1)))) mm"
            case .wind: "\(Int(value.rounded())) km/h"
            case .uv: "\(Int(value.rounded()))"
            case .humidity, .clouds: "\(Int(value.rounded()))%"
            case .pressure: "\(value.formatted(.number.precision(.fractionLength(1)))) kPa"
            }
        }
    }

    @EnvironmentObject private var store: AppDataStore
    let hours: [HangoutWeather.Hour]
    /// `nil` shows the next 24 hours.
    @Binding var day: Date?
    @State private var kind = Kind.temperature
    @State private var touched: Date?

    /// The hours of one day, or the next 24.
    static func pick(_ hours: [HangoutWeather.Hour], day: Date?, calendar: Calendar = .current) -> [HangoutWeather.Hour] {
        guard let day else { return hours.first.map { first in hours.filter { $0.time < first.time.addingTimeInterval(25 * 3_600) } } ?? [] }
        return hours.filter { calendar.isDate($0.time, inSameDayAs: day) }
    }

    var body: some View {
        let shown = Self.pick(hours, day: day), kinds = Kind.allCases.filter { kind in shown.contains { kind.value($0) != nil } }
        let near = touched.flatMap { at in shown.min { abs($0.time.timeIntervalSince(at)) < abs($1.time.timeIntervalSince(at)) } }
        let values = shown.compactMap(kind.value) + (kind == .temperature ? shown.map(\.feelsLike) : []) + (kind == .wind ? shown.compactMap(\.gust) : [])
        let low = kind == .temperature || kind == .pressure ? (values.min() ?? 0) - (kind == .pressure ? 0.3 : 2) : 0
        let high = max((values.max() ?? 1) + (kind == .temperature ? 2 : kind == .pressure ? 0.3 : 0), low + (kind == .rain ? 2 : kind == .uv ? 4 : 1))
        HalalCard {
            HStack(alignment: .firstTextBaseline) {
                Text(day.map { Calendar.current.isDateInToday($0) ? store.l("Today") : $0.formatted(.dateTime.weekday(.wide).locale(store.activeAppLocale)) } ?? store.l("Next 24 hours")).h2Heading()
                Spacer()
                if day != nil { Button(store.l("Next 24 hours")) { withAnimation { day = nil } }.font(.subheadline.bold()).buttonStyle(.plain).foregroundStyle(.secondary) }
            }
            VStack(alignment: .leading, spacing: 1) {
                if let near, let value = kind.value(near) {
                    Text("\(kind.words(value))\(kind == .temperature ? " · \(store.l("Feels")) \(WeatherCenter.degrees(near.feelsLike))" : kind == .wind ? near.gust.map { " · \(store.l("Gusts")) \(kind.words($0))" } ?? "" : "")").font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(kind.tint)
                    Text(near.time.formatted(.dateTime.weekday(.abbreviated).hour().locale(store.activeAppLocale))).font(.subheadline.bold()).foregroundStyle(.secondary)
                } else {
                    Text(kind == .rain ? "\(kind.words(values.reduce(0, +))) \(store.l("in total"))" : "\(kind.words(values.min() ?? 0)) – \(kind.words(values.max() ?? 0))").font(.system(size: 22, weight: .heavy, design: .rounded))
                    Text(store.l("Slide your finger across to see any hour.")).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 50, alignment: .topLeading)
            Chart {
                ForEach(shown, id: \.time) { hour in
                    if let value = kind.value(hour) {
                        if kind == .rain {
                            BarMark(x: .value("Time", hour.time, unit: .hour), y: .value(kind.title, value), width: .ratio(0.7)).foregroundStyle(kind.tint.gradient).cornerRadius(5)
                        } else {
                            AreaMark(x: .value("Time", hour.time), yStart: .value("Low", low), yEnd: .value(kind.title, value)).interpolationMethod(.monotone).foregroundStyle(LinearGradient(colors: [kind.tint.opacity(0.45), kind.tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                            LineMark(x: .value("Time", hour.time), y: .value(kind.title, value), series: .value("Line", "Main")).interpolationMethod(.monotone).foregroundStyle(kind.tint).lineStyle(StrokeStyle(lineWidth: 4, lineCap: .round))
                        }
                        if let other = kind == .temperature ? hour.feelsLike : kind == .wind ? hour.gust : nil {
                            LineMark(x: .value("Time", hour.time), y: .value(kind.title, other), series: .value("Line", "Other")).interpolationMethod(.monotone).foregroundStyle(.white.opacity(0.75)).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [2, 6]))
                        }
                    }
                }
                if let near, let value = kind.value(near) {
                    RuleMark(x: .value("Time", near.time)).foregroundStyle(.white.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 2))
                    PointMark(x: .value("Time", near.time), y: .value(kind.title, value)).foregroundStyle(.white).symbolSize(130)
                }
            }
            .chartYScale(domain: low...high)
            .chartXSelection(value: $touched)
            .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 6)) { _ in AxisGridLine(); AxisValueLabel(format: .dateTime.hour()) } }
            .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { mark in AxisGridLine(); AxisValueLabel { if let value = mark.as(Double.self) { Text(kind.words(value)) } } } }
            .frame(height: 220)
            .animation(.snappy, value: kind).animation(.snappy, value: day)
            .onChange(of: near?.time) { _, time in if time != nil { H2Haptic.tap() } }
            if kind == .temperature || kind == .wind { Text(store.l(kind == .wind ? "The dotted line is gusts." : "The dotted line is what it feels like.")).font(.caption).foregroundStyle(.secondary) }
            PillPicker(selection: $kind, options: kinds.map { ($0, store.l($0.title)) }).padding(.horizontal, -18)
        }
    }
}
