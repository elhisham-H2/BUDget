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
    var doneToday: Int = 0
    var streak: Int = 0
    var hijri: String = ""
}

struct PrayerProvider: TimelineProvider {
    private static func defaultHijri(on date: Date) -> String {
        var cal = Calendar(identifier: .islamicUmmAlQura)
        cal.timeZone = .current
        return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, calendar: cal))
    }

    private func entry(at date: Date, from times: [PrayerTime], preview: Bool = false) -> PrayerEntry {
        if preview {
            return PrayerEntry(
                date: date,
                next: Array(times.filter { $0.date > date }.prefix(5)),
                doneToday: 3,
                streak: 7,
                hijri: Self.defaultHijri(on: date)
            )
        }
        let progress = SharedBuddy.prayerProgress(on: date)
        return PrayerEntry(
            date: date,
            next: Array(times.filter { $0.date > date }.prefix(5)),
            doneToday: progress?.done ?? 0,
            streak: progress?.streak ?? 0,
            hijri: (progress?.hijri.isEmpty == false ? progress?.hijri : nil) ?? Self.defaultHijri(on: date)
        )
    }

    func placeholder(in context: Context) -> PrayerEntry { entry(at: Date(), from: PrayerTime.sample(Date()), preview: true) }

    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        let saved = PrayerTime.saved()
        let isPreviewSample = saved.isEmpty && context.isPreview
        completion(entry(at: Date(), from: isPreviewSample ? PrayerTime.sample(Date()) : saved, preview: isPreviewSample))
    }

    /// Moves on to the next prayer the moment one begins.
    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let now = Date(), times = PrayerTime.saved()
        let midnight = Calendar.current.startOfDay(for: now).addingTimeInterval(86_400)
        let changes = (times.map(\.date).filter { $0 > now }.prefix(10) + [midnight]).sorted()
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(next.name).font(.system(size: 32, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                    if !entry.hijri.isEmpty {
                        Text(entry.hijri).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.72)).lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(next.date, style: .relative).font(.system(size: 14, weight: .bold, design: .rounded)).multilineTextAlignment(.trailing)
                    HStack(spacing: 5) {
                        if entry.streak > 1 {
                            Label("\(entry.streak)d", systemImage: "flame.fill")
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(.orange)
                        }
                        Text("\(entry.doneToday)/5")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(.white.opacity(entry.doneToday == 5 ? 0.28 : 0.14), in: .capsule)
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                ForEach(entry.next, id: \.self) { prayer in
                    VStack(spacing: 5) {
                        Image(systemName: prayer.icon).font(.system(size: 15, weight: .bold))
                        Text(prayer.name).font(.system(size: 11, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(clock(prayer.date)).font(.system(size: 11, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 7)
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
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(next.date, style: .relative)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(WidgetLook.glow)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                Text("\(entry.doneToday)/5")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(.white.opacity(entry.doneToday == 5 ? 0.28 : 0.14), in: .capsule)
            }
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
