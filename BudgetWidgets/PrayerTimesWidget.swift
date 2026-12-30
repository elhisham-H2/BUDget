import SwiftUI
import WidgetKit

/// The current & upcoming obligatory prayers, from the times BUDget worked out & saved.
struct PrayerTime: Hashable {
    static let obligatoryNames: Set<String> = ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"]
    static let obligatoryOrder: [String] = ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"]

    var name: String
    var date: Date
    var label: String? = nil

    var displayName: String {
        if let label, !label.isEmpty { return label }
        return name
    }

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
            guard let name = item["name"] as? String,
                  obligatoryNames.contains(name),
                  let time = item["time"] as? Double else { return nil }
            let label = item["label"] as? String
            return PrayerTime(name: name, date: Date(timeIntervalSince1970: time), label: label)
        }
        .sorted { $0.date < $1.date }
    }

    /// Made-up times for the widget gallery (-1..1 so a current prayer always resolves even after midnight).
    static func sample(_ now: Date) -> [PrayerTime] {
        let start = Calendar.current.startOfDay(for: now)
        return (-1..<2).flatMap { day in
            [("Fajr", 6.4), ("Dhuhr", 12.35), ("Asr", 14.55), ("Maghrib", 16.85), ("Isha", 18.3)].map { name, hour in
                PrayerTime(name: name, date: start.addingTimeInterval((Double(day) * 24 + hour) * 3600))
            }
        }
    }
}

struct PrayerEntry: TimelineEntry {
    let date: Date
    /// Most recent obligatory prayer that already started (`date <= entry.date`).
    var current: PrayerTime? = nil
    /// The next five obligatory prayers after `date`.
    let next: [PrayerTime]
    /// Today's 5 obligatory prayers (or tomorrow's 5 if today's Isha has passed).
    var daySchedule: [PrayerTime] = []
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
        let cal = Calendar.current
        let current = times.last(where: { $0.date <= date })
        let nextFive = Array(times.filter { $0.date > date }.prefix(5))
        let todayOnly = times.filter { cal.isDate($0.date, inSameDayAs: date) }
        let schedule: [PrayerTime]
        if let firstNext = nextFive.first,
           cal.isDate(firstNext.date, inSameDayAs: date),
           todayOnly.count == 5 {
            schedule = todayOnly
        } else if let firstNext = nextFive.first {
            let nextDayOnly = times.filter { cal.isDate($0.date, inSameDayAs: firstNext.date) }
            schedule = nextDayOnly.count == 5 ? nextDayOnly : nextFive
        } else {
            schedule = nextFive
        }

        if preview {
            return PrayerEntry(
                date: date,
                current: current,
                next: nextFive,
                daySchedule: schedule,
                doneToday: 3,
                streak: 7,
                hijri: Self.defaultHijri(on: date)
            )
        }
        let progress = SharedBuddy.prayerProgress(on: date)
        return PrayerEntry(
            date: date,
            current: current,
            next: nextFive,
            daySchedule: schedule,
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
            case .accessoryInline: Label("\(next.displayName) \(clock(next.date))", systemImage: next.icon)
            #endif
            case .systemMedium: medium(next)
            default: small(next)
            }
        } else {
            Label("Open BUDget", systemImage: "moon.stars.fill").font(.caption.bold()).foregroundStyle(.white)
        }
    }

    private func medium(_ next: PrayerTime) -> some View {
        let rows = entry.daySchedule.isEmpty ? entry.next : entry.daySchedule
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    if let current = entry.current {
                        Text("NOW · \(current.displayName.uppercased()) \(clock(current.date))")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(.green)
                            .lineLimit(1)
                    }
                    Text(next.displayName).font(.system(size: 30, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                    if !entry.hijri.isEmpty {
                        Text(entry.hijri).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.68)).lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 4) {
                    (Text("\(next.displayName) in ") + Text(next.date, style: .relative))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(WidgetLook.glow)
                        .multilineTextAlignment(.trailing)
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
                            .background(.white.opacity(entry.doneToday == 5 ? 0.25 : 0.12), in: .capsule)
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                ForEach(rows, id: \.self) { prayer in
                    let isNext = prayer == next
                    let isCurrent = prayer == entry.current
                    VStack(spacing: 5) {
                        Image(systemName: prayer.icon).font(.system(size: 14, weight: .bold))
                            .foregroundStyle(isNext ? WidgetLook.glow : isCurrent ? .green : .white.opacity(0.8))
                        Text(prayer.displayName).font(.system(size: 11, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(clock(prayer.date)).font(.system(size: 11, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(isNext ? WidgetLook.glow.opacity(0.20) : isCurrent ? Color.green.opacity(0.14) : Color.white.opacity(0.06))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(isNext ? WidgetLook.glow.opacity(0.55) : isCurrent ? Color.green.opacity(0.4) : Color.white.opacity(0.08), lineWidth: 1)
                    )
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
                Text(next.displayName).font(.system(size: 10, weight: .bold, design: .rounded))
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
            if let current = entry.current {
                Text("Now: \(current.displayName) \(clock(current.date))")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 4) {
                Image(systemName: next.icon)
                Text(next.displayName)
                Text(clock(next.date))
            }
            .font(.system(size: 15, weight: .heavy, design: .rounded))
            (Text("in ") + Text(next.date, style: .relative))
                .font(.system(size: 12, weight: .medium, design: .rounded))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func small(_ next: PrayerTime) -> some View {
        let rows = entry.daySchedule.isEmpty ? entry.next : entry.daySchedule
        return VStack(alignment: .leading, spacing: 3) {
            // Current prayer + its time, plus doneToday/5 badge
            HStack(spacing: 4) {
                if let current = entry.current {
                    HStack(spacing: 3) {
                        Circle().fill(.green).frame(width: 5, height: 5)
                        Text("\(current.displayName) \(clock(current.date))")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                } else {
                    Text(next.displayName)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer(minLength: 2)
                Text("\(entry.doneToday)/5")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(.white.opacity(entry.doneToday == 5 ? 0.25 : 0.12), in: .capsule)
            }

            // Countdown until next obligatory prayer
            (Text("\(next.displayName) in ") + Text(next.date, style: .relative))
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(WidgetLook.glow)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Spacer(minLength: 1)

            // All 5 obligatory prayers only (Fajr, Dhuhr, Asr, Maghrib, Isha)
            ForEach(rows, id: \.self) { prayer in
                let isNext = prayer == next
                let isCurrent = prayer == entry.current
                HStack(spacing: 5) {
                    Image(systemName: prayer.icon)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(isNext ? WidgetLook.glow : isCurrent ? .green : .white.opacity(0.62))
                        .frame(width: 14)
                    Text(prayer.displayName)
                    Spacer(minLength: 2)
                    Text(clock(prayer.date))
                }
                .font(.system(size: 12, weight: (isNext || isCurrent) ? .heavy : .medium, design: .rounded))
                .foregroundStyle(isNext ? .white : isCurrent ? Color.green.opacity(0.95) : .white.opacity(0.72))
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isNext ? WidgetLook.glow.opacity(0.18) : Color.clear)
                )
            }
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.78)
    }
}
