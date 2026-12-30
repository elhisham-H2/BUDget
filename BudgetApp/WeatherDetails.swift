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
    static func uvName(_ index: Double) -> String { switch index.rounded() { case ..<3: "Low"; case ..<6: "Moderate"; case ..<8: "High"; case ..<11: "Very high"; default: "Extreme" } }
    static func wind(_ degrees: Double) -> String { ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][Int((degrees / 45).rounded()) % 8] }
    /// Rising or falling over the next three hours.
    static func pressureTrend(_ hours: [HangoutWeather.Hour]) -> String {
        guard let now = hours.first?.pressure, let later = hours.dropFirst(3).first?.pressure else { return "Steady" }
        return later - now > 1 ? "Rising" : later - now < -1 ? "Falling" : "Steady"
    }
}

/// One square with a number, a few words & a small picture of it.
struct WeatherTile<Picture: View>: View {
    @EnvironmentObject private var store: AppDataStore
    let title: String, icon: String, value: String, note: String
    @ViewBuilder var picture: Picture

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(store.l(title), systemImage: icon).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(.system(size: 30, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            picture
            Text(note).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(.secondary).lineLimit(2, reservesSpace: false)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 158, alignment: .topLeading)
        .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 30, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Everything about right now, two squares to a row.
struct WeatherGrid: View {
    @EnvironmentObject private var store: AppDataStore
    let hours: [HangoutWeather.Hour]
    let sun: (rise: Date, set: Date)?

    private func percent(_ value: Double) -> String { "\(Int(value.rounded()))%" }

    var body: some View {
        if let now = hours.first {
            let next = hours.prefix(24), top = next.compactMap(\.uv).max() ?? 0, moon = WeatherMath.moon(Date())
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                WeatherTile(title: "Feels like", icon: "thermometer.medium", value: WeatherCenter.degrees(now.feelsLike), note: store.l(now.feelsLike < now.temperature - 1.5 ? "The wind makes it colder." : now.feelsLike > now.temperature + 1.5 ? "It's humid, so it feels warmer." : "About the same as it is.")) { EmptyView() }
                if let uv = now.uv {
                    WeatherTile(title: "UV index", icon: "sun.max.fill", value: "\(Int(uv.rounded()))", note: top >= 3 ? store.l("Wear sunscreen today.") : store.l(WeatherMath.uvName(uv))) { bar(uv / 11, [.green, .yellow, .orange, .pink, .purple]) }
                }
                WeatherTile(title: "Wind", icon: "wind", value: "\(Int(now.wind.rounded())) km/h", note: now.gust.map { "\(store.l("Gusts")) \(Int($0.rounded())) km/h" } ?? "") {
                    if let from = now.windFrom {
                        HStack(spacing: 8) { Image(systemName: "location.north.fill").font(.system(size: 22, weight: .bold)).rotationEffect(.degrees(from + 180)).foregroundStyle(.cyan); Text("\(store.l("From")) \(WeatherMath.wind(from))").font(.system(size: 15, weight: .heavy, design: .rounded)) }
                    }
                }
                WeatherTile(title: "Rain & snow", icon: "drop.fill", value: "\(next.reduce(0) { $0 + $1.rain }.formatted(.number.precision(.fractionLength(0...1)))) mm", note: now.chance.map { "\(percent($0)) \(store.l("chance in the next hour"))" } ?? store.l("Over the next 24 hours")) {
                    HStack(alignment: .bottom, spacing: 3) { ForEach(next.prefix(12), id: \.time) { hour in Capsule().fill(hour.rain > 0 ? Color.cyan : .primary.opacity(0.14)).frame(height: max(4, min(1, hour.rain / 3) * 30)) } }.frame(height: 30, alignment: .bottom)
                }
                if let sun {
                    let isDay = Date() > sun.rise && Date() < sun.set
                    WeatherTile(title: isDay ? "Sunset" : "Sunrise", icon: isDay ? "sunset.fill" : "sunrise.fill", value: (isDay ? sun.set : sun.rise).formatted(date: .omitted, time: .shortened), note: "\(store.l(isDay ? "Sunrise" : "Sunset")) \((isDay ? sun.rise : sun.set).formatted(date: .omitted, time: .shortened))") {
                        SunPath(part: min(1, max(0, Date().timeIntervalSince(sun.rise) / max(1, sun.set.timeIntervalSince(sun.rise)))), isUp: isDay).frame(height: 34)
                    }
                }
                WeatherTile(title: "Moon", icon: "moon.fill", value: percent((1 - cos(moon * 2 * .pi)) / 2 * 100), note: store.l(WeatherMath.moonName(moon))) { Image(systemName: WeatherMath.moonIcon(moon)).font(.system(size: 34)).foregroundStyle(.yellow) }
                if let humidity = now.humidity {
                    WeatherTile(title: "Humidity", icon: "humidity.fill", value: percent(humidity), note: now.dewPoint.map { "\(store.l("Dew point")) \(WeatherCenter.degrees($0))" } ?? "") { bar(humidity / 100, [.cyan.opacity(0.5), .blue]) }
                }
                if let pressure = now.pressure {
                    WeatherTile(title: "Pressure", icon: "gauge.with.dots.needle.50percent", value: "\((pressure / 10).formatted(.number.precision(.fractionLength(1)))) kPa", note: store.l(WeatherMath.pressureTrend(hours))) { bar((pressure - 970) / 80, [.indigo, .teal]) }
                }
                if let dew = now.dewPoint {
                    WeatherTile(title: "Dew point", icon: "drop.degreesign.fill", value: WeatherCenter.degrees(dew), note: store.l(dew >= 18 ? "The air feels sticky." : dew <= 0 ? "The air is dry. Drink some water." : "The air feels comfortable.")) { bar((dew + 15) / 40, [.orange.opacity(0.6), .green, .blue]) }
                }
                if let clouds = now.clouds {
                    WeatherTile(title: "Clouds", icon: "cloud.fill", value: percent(clouds), note: (now.fog ?? 0) >= 20 ? "\(store.l("Fog")) \(percent(now.fog ?? 0))" : store.l("No fog")) { bar(clouds / 100, [.white.opacity(0.4), .gray]) }
                }
            }
            .padding(.horizontal)
        }
    }

    private func bar(_ part: Double, _ colours: [Color]) -> some View {
        GeometryReader { box in
            let at = min(1, max(0, part)) * (box.size.width - 14)
            Capsule().fill(LinearGradient(colors: colours, startPoint: .leading, endPoint: .trailing)).frame(height: 8).offset(y: 3)
            Circle().fill(.white).frame(width: 14, height: 14).shadow(radius: 2).offset(x: at)
        }
        .frame(height: 14)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The sun on its way across the day.
struct SunPath: View {
    let part: Double
    let isUp: Bool
    var body: some View {
        Canvas { context, size in
            func spot(_ at: Double) -> CGPoint { CGPoint(x: 8 + at * (size.width - 16), y: size.height - 4 - sin(at * .pi) * (size.height - 14)) }
            var path = Path()
            path.move(to: spot(0))
            for step in 1...40 { path.addLine(to: spot(Double(step) / 40)) }
            context.stroke(path, with: .color(.primary.opacity(0.22)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            guard isUp else { return }
            let sun = spot(part)
            context.fill(Path(ellipseIn: CGRect(x: sun.x - 7, y: sun.y - 7, width: 14, height: 14)), with: .color(.yellow))
        }
        .accessibilityHidden(true)
    }
}
