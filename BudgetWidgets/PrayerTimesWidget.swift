import SwiftUI
import WidgetKit

/// The next prayer, from the times BUDget worked out & saved.
struct PrayerTime: Hashable {
    var name: String
    var date: Date

    var icon: String {
        switch name {
        case "Fajr": "sunrise.fill"
        case "Dhuhr": "sun.max.fill"
        case "Asr": "sun.min.fill"
        case "Maghrib": "sunset.fill"
        default: "moon.stars.fill"
        }
    }

    static func saved() -> [PrayerTime] {
        let defaults = UserDefaults(suiteName: BudgetSharedConstants.appGroupID)
        return (defaults?.array(forKey: BudgetSharedConstants.prayerTimesKey) as? [[String: Any]] ?? []).compactMap { item in
            guard let name = item["name"] as? String, let time = item["time"] as? Double else { return nil }
            return PrayerTime(name: name, date: Date(timeIntervalSince1970: time))
        }
        .sorted { $0.date < $1.date }
    }

    /// Made-up times for the widget gallery.
    static func sample(_ now: Date) -> [PrayerTime] {
        let start = Calendar.current.startOfDay(for: now)
        return (0..<2).flatMap { day in
            [("Fajr", 6.4), ("Dhuhr", 12.35), ("Asr", 14.55), ("Maghrib", 16.85), ("Isha", 18.3)].map { name, hour in
                PrayerTime(name: name, date: start.addingTimeInterval((Double(day) * 24 + hour) * 3600))
            }
        }
    }
}

struct PrayerEntry: TimelineEntry {
    let date: Date
    /// The next five prayers after `date`.
    let next: [PrayerTime]
}

struct PrayerProvider: TimelineProvider {
    private func entry(at date: Date, from times: [PrayerTime]) -> PrayerEntry {
        PrayerEntry(date: date, next: Array(times.filter { $0.date > date }.prefix(5)))
    }

    func placeholder(in context: Context) -> PrayerEntry { entry(at: Date(), from: PrayerTime.sample(Date())) }

    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        let saved = PrayerTime.saved()
        completion(entry(at: Date(), from: saved.isEmpty && context.isPreview ? PrayerTime.sample(Date()) : saved))
    }

    /// Moves on to the next prayer the moment one begins.
    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let now = Date(), times = PrayerTime.saved()
        let changes = times.map(\.date).filter { $0 > now }.prefix(10)
        completion(Timeline(entries: ([now] + changes).map { entry(at: $0, from: times) }, policy: .atEnd))
    }
}

struct PrayerTimesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrayerTimesWidget", provider: PrayerProvider()) { PrayerTimesWidgetView(entry: $0) }
            .configurationDisplayName("Prayer Times")
            .description("The next prayer and how long until it begins. Turn on Islamic in BUDget to use it.")
            .supportedFamilies(families)
    }

    private var families: [WidgetFamily] {
        #if os(iOS)
        [.accessoryRectangular, .accessoryCircular, .accessoryInline, .systemSmall, .systemMedium]
        #else
        [.systemSmall]
        #endif
    }
}

struct PrayerTimesWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    private func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tab/dashboard"))
            .containerBackground(for: .widget) {
                if family == .systemSmall || family == .systemMedium {
                    WidgetLook.sky
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder private var content: some View {
        if let next = entry.next.first {
            switch family {
            #if os(iOS)
            case .accessoryCircular: circular(next)
            case .accessoryRectangular: rectangular(next)
            case .accessoryInline: Label("\(next.name) \(clock(next.date))", systemImage: next.icon)
            #endif
            case .systemMedium: medium(next)
            default: small(next)
            }
        } else {
            Label("Open BUDget", systemImage: "moon.stars.fill").font(.caption.bold())
        }
    }

    private func medium(_ next: PrayerTime) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(next.name).font(.system(size: 34, weight: .heavy, design: .rounded))
                Spacer()
                Text(next.date, style: .relative).font(.system(size: 15, weight: .bold, design: .rounded)).multilineTextAlignment(.trailing)
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                ForEach(entry.next, id: \.self) { prayer in
                    VStack(spacing: 5) {
                        Image(systemName: prayer.icon).font(.system(size: 15, weight: .bold))
                        Text(prayer.name).font(.system(size: 11, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(clock(prayer.date)).font(.system(size: 11, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(.white.opacity(prayer == next ? 0.3 : 0.12), in: .rect(cornerRadius: 14))
                }
            }
        }
        .foregroundStyle(.white)
    }

    private func circular(_ next: PrayerTime) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: next.icon).font(.system(size: 13, weight: .semibold))
                Text(next.name).font(.system(size: 10, weight: .bold, design: .rounded))
                Text(clock(next.date)).font(.system(size: 12, weight: .heavy, design: .rounded))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(4)
        }
        .accessibilityElement(children: .combine)
    }

    private func rectangular(_ next: PrayerTime) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: next.icon)
                Text(next.name)
                Text(clock(next.date))
            }
            .font(.system(size: 16, weight: .heavy, design: .rounded))
            Text("in \(next.date, style: .relative)").font(.system(size: 12, weight: .medium, design: .rounded))
            if entry.next.count > 1 {
                Text("then \(entry.next[1].name) \(clock(entry.next[1].date))").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func small(_ next: PrayerTime) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(entry.next, id: \.self) { prayer in
                HStack(spacing: 5) {
                    Image(systemName: prayer.icon).font(.caption2).frame(width: 16)
                    Text(prayer.name)
                    Spacer(minLength: 2)
                    Text(clock(prayer.date))
                }
                .font(.system(size: 13, weight: prayer == next ? .heavy : .medium, design: .rounded))
                .foregroundStyle(prayer == next ? .white : .white.opacity(0.7))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}
