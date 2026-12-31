import SwiftUI
import WidgetKit

private func sharedList(_ key: String) -> [[String: Any]] {
    UserDefaults(suiteName: BudgetSharedConstants.appGroupID)?.array(forKey: key) as? [[String: Any]] ?? []
}

private func activeWidgetFaiths() -> [String] {
    UserDefaults(suiteName: BudgetSharedConstants.appGroupID)?.stringArray(forKey: "h2_widget_faiths_v1") ?? []
}

private struct FaithBackground: ViewModifier {
    @Environment(\.widgetFamily) private var family

    func body(content: Content) -> some View {
        content
            .widgetURL(URL(string: "budgetapp://tab/dashboard"))
            .containerBackground(for: .widget) {
                if family == .systemSmall || family == .systemMedium {
                    BuddyHeroBackdrop(place: .prayer, buddyOpacity: 0.20, orbOpacity: 0.22)
                } else {
                    Color.clear
                }
            }
    }
}

// MARK: - Shabbat

struct ShabbatEntry: TimelineEntry {
    let date: Date
    let start: Date?
    let end: Date?

    /// Candles are lit, & it isn't nightfall yet.
    var isNow: Bool { start.map { date >= $0 } ?? false }
}

struct ShabbatProvider: TimelineProvider {
    private var isJewishEnabled: Bool {
        let faiths = activeWidgetFaiths()
        return faiths.isEmpty ? false : faiths.contains("jewish")
    }

    private func times() -> [(start: Date, end: Date)] {
        guard isJewishEnabled else { return [] }
        return sharedList(BudgetSharedConstants.shabbatKey).compactMap { item in
            guard let start = item["start"] as? Double, let end = item["end"] as? Double else { return nil }
            return (Date(timeIntervalSince1970: start), Date(timeIntervalSince1970: end))
        }
    }

    private func entry(at date: Date, _ times: [(start: Date, end: Date)]) -> ShabbatEntry {
        let next = times.first { $0.end > date }
        return ShabbatEntry(date: date, start: next?.start, end: next?.end)
    }

    private func sample() -> ShabbatEntry {
        let calendar = Calendar.current, now = Date()
        let friday = calendar.nextDate(after: now, matching: DateComponents(hour: 16, minute: 33, weekday: 6), matchingPolicy: .nextTime) ?? now
        return ShabbatEntry(date: now, start: friday, end: friday.addingTimeInterval(25.2 * 3600))
    }

    func placeholder(in context: Context) -> ShabbatEntry { sample() }

    func getSnapshot(in context: Context, completion: @escaping (ShabbatEntry) -> Void) {
        let faiths = activeWidgetFaiths()
        if !faiths.isEmpty && !faiths.contains("jewish") {
            completion(ShabbatEntry(date: Date(), start: nil, end: nil))
            return
        }
        let saved = times()
        completion(saved.isEmpty && context.isPreview && faiths.isEmpty ? sample() : entry(at: Date(), saved))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShabbatEntry>) -> Void) {
        let now = Date(), saved = times()
        let changes = saved.flatMap { [$0.start, $0.end] }.filter { $0 > now }
        completion(Timeline(entries: ([now] + changes).map { entry(at: $0, saved) }, policy: .atEnd))
    }
}

struct ShabbatWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ShabbatWidget", provider: ShabbatProvider()) { ShabbatWidgetView(entry: $0).modifier(FaithBackground()) }
            .configurationDisplayName("Shabbat Times")
            .description("Candle lighting, and when Shabbat ends. Turn on Jewish in BUDget to use it.")
            .supportedFamilies(faithFamilies)
    }
}

private var faithFamilies: [WidgetFamily] {
    #if os(iOS)
    [.accessoryRectangular, .accessoryCircular, .accessoryInline, .systemSmall]
    #else
    [.systemSmall]
    #endif
}

struct ShabbatWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShabbatEntry

    private func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    var body: some View {
        if let start = entry.start, let end = entry.end {
            let time = entry.isNow ? end : start
            switch family {
            #if os(iOS)
            case .accessoryInline:
                Label("\(entry.isNow ? "Shabbat ends" : "Candles") \(clock(time))", systemImage: "flame.fill")
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "flame.fill").font(.system(size: 13, weight: .semibold))
                        Text(time.formatted(.dateTime.weekday(.abbreviated))).font(.system(size: 10, weight: .bold, design: .rounded))
                        Text(clock(time)).font(.system(size: 12, weight: .heavy, design: .rounded))
                    }
                    .lineLimit(1).minimumScaleFactor(0.7).padding(4)
                }
                .accessibilityElement(children: .combine)
            #endif
            default:
                let isHome = family == .systemSmall || family == .systemMedium
                VStack(alignment: .leading, spacing: 5) {
                    if isHome {
                        BuddyHeroEyebrow(title: entry.isNow ? "SHABBAT SHALOM" : "CANDLE LIGHTING", systemImage: "flame.fill", tint: .orange)
                    } else {
                        Label(entry.isNow ? "Shabbat shalom" : "Candle lighting", systemImage: "flame.fill")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(.primary)
                    }
                    if !entry.isNow {
                        Text("\(start.formatted(.dateTime.weekday(.abbreviated))) \(clock(start))")
                            .font(.system(size: isHome ? 18 : 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(isHome ? .white : .primary)
                    }
                    Spacer(minLength: 0)
                    if isHome {
                        BuddyHeroPill(title: "Ends \(end.formatted(.dateTime.weekday(.abbreviated))) \(clock(end))")
                    } else {
                        Text("Ends \(end.formatted(.dateTime.weekday(.abbreviated))) \(clock(end))")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            let isHome = family == .systemSmall || family == .systemMedium
            Label("Turn on Jewish in BUDget", systemImage: "flame.fill")
                .font(.caption.bold())
                .foregroundStyle(isHome ? .white.opacity(0.85) : .primary)
        }
    }
}

// MARK: - Holidays, for every faith

struct WidgetHoliday: Hashable {
    var name: String
    var date: Date
    var faith: String

    var icon: String { switch faith { case "islamic": "moon.stars.fill"; case "jewish": "flame.fill"; default: "book.closed.fill" } }

    /// Whole days from `now`, so tomorrow is 1 whatever the time.
    func days(from now: Date) -> Int {
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
    }

    func countdown(from now: Date) -> String {
        switch days(from: now) { case 0: "Today"; case 1: "Tomorrow"; case let days: "in \(days) days" }
    }

    static func saved(from now: Date) -> [WidgetHoliday] {
        let today = Calendar.current.startOfDay(for: now)
        let allowed = Set(activeWidgetFaiths())
        return sharedList(BudgetSharedConstants.holidaysKey).compactMap { item in
            guard let name = item["name"] as? String, let time = item["time"] as? Double, let faith = item["faith"] as? String else { return nil }
            if !allowed.isEmpty && !allowed.contains(faith) { return nil }
            return WidgetHoliday(name: name, date: Date(timeIntervalSince1970: time), faith: faith)
        }
        .filter { $0.date >= today }
        .sorted { $0.date < $1.date }
    }

    static func sample(from now: Date, faiths: [String] = []) -> [WidgetHoliday] {
        let base: [(String, Int, String)] = [
            ("Ramadan", 41, "islamic"),
            ("Eid al-Fitr", 71, "islamic"),
            ("Eid al-Adha", 141, "islamic"),
            ("Ash Wednesday", 43, "christian"),
            ("Purim", 84, "jewish")
        ]
        let filtered = faiths.isEmpty ? base : base.filter { faiths.contains($0.2) }
        return filtered.map { WidgetHoliday(name: $0.0, date: now.addingTimeInterval(Double($0.1) * 86_400), faith: $0.2) }
    }
}

struct HolidayEntry: TimelineEntry {
    let date: Date
    let next: [WidgetHoliday]
}

struct HolidayProvider: TimelineProvider {
    func placeholder(in context: Context) -> HolidayEntry {
        HolidayEntry(date: Date(), next: WidgetHoliday.sample(from: Date(), faiths: activeWidgetFaiths()))
    }

    func getSnapshot(in context: Context, completion: @escaping (HolidayEntry) -> Void) {
        let now = Date()
        let saved = WidgetHoliday.saved(from: now)
        let faiths = activeWidgetFaiths()
        let items = saved.isEmpty && context.isPreview ? WidgetHoliday.sample(from: now, faiths: faiths) : saved
        completion(HolidayEntry(date: now, next: Array(items.prefix(4))))
    }

    /// Counts down at midnight for a week.
    func getTimeline(in context: Context, completion: @escaping (Timeline<HolidayEntry>) -> Void) {
        let now = Date(), calendar = Calendar.current
        let midnights = (1...7).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
        completion(Timeline(entries: ([now] + midnights).map { HolidayEntry(date: $0, next: Array(WidgetHoliday.saved(from: $0).prefix(4))) }, policy: .atEnd))
    }
}

struct FaithHolidaysWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "FaithHolidaysWidget", provider: HolidayProvider()) { FaithHolidaysWidgetView(entry: $0).modifier(FaithBackground()) }
            .configurationDisplayName("Faith Holidays")
            .description("A countdown to your next holidays: Islamic, Christian or Jewish, whichever you turn on in BUDget.")
            .supportedFamilies(faithFamilies + [.systemMedium])
    }
}

struct FaithHolidaysWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HolidayEntry

    var body: some View {
        if let next = entry.next.first {
            switch family {
            #if os(iOS)
            case .accessoryInline:
                Label("\(next.name) \(next.countdown(from: entry.date))", systemImage: next.icon)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: next.icon).font(.system(size: 12, weight: .semibold))
                        Text("\(next.days(from: entry.date))").font(.system(size: 17, weight: .heavy, design: .rounded))
                        Text("days").font(.system(size: 9, weight: .medium))
                    }
                    .minimumScaleFactor(0.7)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(next.name) \(next.countdown(from: entry.date))")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Label(next.name, systemImage: next.icon).font(.system(size: 16, weight: .heavy, design: .rounded))
                    Text(next.countdown(from: entry.date)).font(.system(size: 13, weight: .medium, design: .rounded))
                    Text(next.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            #endif
            default:
                VStack(alignment: .leading, spacing: 6) {
                    BuddyHeroEyebrow(title: "HOLIDAY COUNTDOWN", systemImage: next.icon, tint: BuddyPlace.prayer.tint)
                    ForEach(entry.next.prefix(family == .systemSmall ? 3 : 4), id: \.self) { holiday in
                        HStack(spacing: 6) {
                            Image(systemName: holiday.icon).font(.caption2).frame(width: 16).foregroundStyle(BuddyPlace.prayer.tint)
                            Text(holiday.name)
                            Spacer(minLength: 2)
                            if holiday == next {
                                BuddyHeroPill(title: family == .systemMedium ? holiday.countdown(from: entry.date) : "\(holiday.days(from: entry.date))d")
                            } else {
                                Text(family == .systemMedium ? holiday.countdown(from: entry.date) : "\(holiday.days(from: entry.date))d")
                            }
                        }
                        .font(.system(size: 12, weight: holiday == next ? .heavy : .medium, design: .rounded))
                        .foregroundStyle(holiday == next ? .white : .white.opacity(0.72))
                    }
                    Spacer(minLength: 0)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
            }
        } else {
            let isHome = family == .systemSmall || family == .systemMedium
            Label("Open BUDget", systemImage: "calendar")
                .font(.caption.bold())
                .foregroundStyle(isHome ? .white.opacity(0.85) : .primary)
        }
    }
}
