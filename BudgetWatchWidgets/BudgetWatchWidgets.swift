import AppIntents
import SwiftUI
import WidgetKit

/// Non-wrapping empty slot for Watch complications across Corner, Circular, Inline & Rectangular faces.
private struct WatchComplicationEmptySlot: View {
    let family: WidgetFamily
    let icon: String
    let tint: Color
    let cornerLabel: String
    let circularShort: String
    let fullMessage: String

    var body: some View {
        switch family {
        case .accessoryCorner:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tint)
                    .widgetAccentable()
            }
            .widgetLabel {
                Text(cornerLabel)
            }
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(tint)
                    Text(circularShort)
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                .padding(3)
            }
            .widgetAccentable()
        case .accessoryInline:
            Label(cornerLabel, systemImage: icon)
        default:
            Label(fullMessage, systemImage: icon)
                .font(.caption.bold())
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
    }
}

// MARK: - 5. Watch Upcoming Bills Complication

struct WatchBillsWidget: Widget {
    let kind = "WatchBillsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchBillsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Upcoming Bills")
        .description("Countdown to your next unpaid bill and remaining monthly count.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchBillsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var nextBill: WidgetBillSnapshot? { snap.nextUnpaidBill }
    private var unpaidCount: Int { snap.upcomingBills.filter { !$0.isPaidThisMonth }.count }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    if let nextBill {
                        VStack(spacing: 0) {
                            Image(systemName: nextBill.iconName)
                                .font(.system(size: 11, weight: .bold))
                            Text("Due \(BudgetSharedBridge.ordinalDay(nextBill.dayOfMonth))")
                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            Text(BudgetSharedBridge.formatLockScreenCurrency(nextBill.netAmount, privacyHidden: hidden))
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(3)
                    } else {
                        VStack(spacing: 0) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.green)
                            Text("Paid")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        }
                    }
                }
                .widgetAccentable()
            case .accessoryCorner:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: nextBill?.iconName ?? "checkmark.seal.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(nextBill == nil ? .green : .orange)
                        .widgetAccentable()
                }
                .widgetLabel {
                    if let nextBill {
                        Text("\(nextBill.name) · Due \(BudgetSharedBridge.ordinalDay(nextBill.dayOfMonth))")
                    } else {
                        Text("Bills Clear")
                    }
                }
            case .accessoryRectangular:
                if let nextBill {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("DUE \(BudgetSharedBridge.ordinalDay(nextBill.dayOfMonth).uppercased()) · \(unpaidCount) LEFT", systemImage: "calendar.badge.clock")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(.orange)
                            .widgetAccentable()
                        Text(nextBill.name)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                        Text(BudgetSharedBridge.formatCurrency(nextBill.netAmount, privacyHidden: hidden))
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Label("All Bills Paid", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.green)
                }
            case .accessoryInline:
                if let nextBill {
                    Label("\(nextBill.name) Due \(BudgetSharedBridge.ordinalDay(nextBill.dayOfMonth)) · \(BudgetSharedBridge.formatLockScreenCurrency(nextBill.netAmount, privacyHidden: hidden))", systemImage: "calendar.badge.clock")
                } else {
                    Label("All Bills Paid", systemImage: "checkmark.seal.fill")
                }
            @unknown default:
                Text("Bills \(unpaidCount)")
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/bills"))
    }
}

// MARK: - 6. Watch Prayer Times Complication

private struct WatchPrayerItem: Hashable {
    var name: String
    var date: Date

    var icon: String {
        switch name {
        case "Fajr": return "sunrise.fill"
        case "Dhuhr": return "sun.max.fill"
        case "Asr": return "sun.min.fill"
        case "Maghrib": return "sunset.fill"
        default: return "moon.stars.fill"
        }
    }

    static func load(now: Date, isPreview: Bool) -> [WatchPrayerItem] {
        let defaults = UserDefaults(suiteName: BudgetSharedConstants.appGroupID)
        let saved: [WatchPrayerItem] = (defaults?.array(forKey: BudgetSharedConstants.prayerTimesKey) as? [[String: Any]] ?? []).compactMap { item in
            guard let name = item["name"] as? String,
                  ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"].contains(name),
                  let t = item["time"] as? Double else { return nil }
            return WatchPrayerItem(name: name, date: Date(timeIntervalSince1970: t))
        }
        .sorted { $0.date < $1.date }

        if !saved.isEmpty { return saved }
        guard isPreview else { return [] }
        let start = Calendar.current.startOfDay(for: now)
        return (0..<2).flatMap { day in
            [("Fajr", 6.2), ("Dhuhr", 12.3), ("Asr", 15.1), ("Maghrib", 17.5), ("Isha", 19.0)].map { name, hr in
                WatchPrayerItem(name: name, date: start.addingTimeInterval((Double(day) * 24 + hr) * 3600))
            }
        }
    }
}

private struct WatchPrayerEntry: TimelineEntry {
    let date: Date
    let next: WatchPrayerItem?
}

private struct WatchPrayerProvider: TimelineProvider {
    func placeholder(in context: Context) -> WatchPrayerEntry {
        let items = WatchPrayerItem.load(now: Date(), isPreview: true)
        return WatchPrayerEntry(date: Date(), next: items.first { $0.date > Date() } ?? items.first)
    }

    func getSnapshot(in context: Context, completion: @escaping (WatchPrayerEntry) -> Void) {
        let now = Date()
        let items = WatchPrayerItem.load(now: now, isPreview: context.isPreview)
        completion(WatchPrayerEntry(date: now, next: items.first { $0.date > now }))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchPrayerEntry>) -> Void) {
        let now = Date()
        let items = WatchPrayerItem.load(now: now, isPreview: false)
        let upcoming = items.filter { $0.date > now }
        let entries = [WatchPrayerEntry(date: now, next: upcoming.first)] + upcoming.prefix(4).enumerated().map { idx, item in
            let nextAfter = upcoming.dropFirst(idx + 1).first
            return WatchPrayerEntry(date: item.date, next: nextAfter)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct WatchPrayerWidget: Widget {
    let kind = "WatchPrayerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchPrayerProvider()) { entry in
            WatchPrayerView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Prayer Times")
        .description("Next obligatory prayer time and live relative countdown.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchPrayerView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchPrayerEntry

    private func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    var body: some View {
        Group {
            if let next = entry.next {
                switch family {
                case .accessoryCircular:
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 0) {
                            Image(systemName: next.icon)
                                .font(.system(size: 12, weight: .bold))
                            Text(next.name)
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                            Text(clock(next.date))
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .padding(3)
                    }
                    .widgetAccentable()
                case .accessoryCorner:
                    ZStack {
                        AccessoryWidgetBackground()
                        Image(systemName: next.icon)
                            .font(.system(size: 16, weight: .bold))
                            .widgetAccentable()
                    }
                    .widgetLabel {
                        Text("\(next.name) \(clock(next.date))")
                    }
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 2) {
                        Label("NEXT PRAYER", systemImage: next.icon)
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(.orange)
                            .widgetAccentable()
                        HStack(spacing: 5) {
                            Text(next.name)
                                .font(.system(size: 16, weight: .heavy, design: .rounded))
                            Text(clock(next.date))
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        Text("in \(next.date, style: .relative)")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                case .accessoryInline:
                    Label("\(next.name) \(clock(next.date))", systemImage: next.icon)
                @unknown default:
                    Text("\(next.name) \(clock(next.date))")
                }
            } else {
                Label("Open BUDget", systemImage: "moon.stars.fill")
                    .font(.caption.bold())
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/prayer"))
    }
}

// MARK: - 9. Watch Interactive Tasbih Counter Complication

struct WatchTasbihWidget: Widget {
    let kind = "WatchTasbihWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchTasbihView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Tasbih Counter")
        .description("Live Dhikr counter with a +1 tap button on your Watch face or Smart Stack.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchTasbihView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var phrase: String { entry.snapshot.tasbihPhrase ?? "SubhanAllah" }
    private var count: Int { entry.snapshot.tasbihCount ?? 0 }
    private var goal: Int { max(1, entry.snapshot.tasbihGoal ?? 33) }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                Gauge(value: min(1.0, Double(count % goal) / Double(goal))) {
                    Image(systemName: "hands.and.sparkles.fill")
                } currentValueLabel: {
                    Text("\(count)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(WatchWidgetLook.glow)
                .widgetAccentable()
            case .accessoryCorner:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "hands.and.sparkles.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(WatchWidgetLook.glow)
                        .widgetAccentable()
                }
                .widgetLabel {
                    Text("\(count)/\(goal)")
                }
            case .accessoryRectangular:
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("TASBIH", systemImage: "hands.and.sparkles.fill")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(WatchWidgetLook.glow)
                            .widgetAccentable()
                        Text("\(count) / \(goal)")
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                        Text(phrase)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Button(intent: WatchIncrementTasbihIntent()) {
                        Text("+1")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                    }
                    .buttonStyle(.borderedProminent)
                }
            case .accessoryInline:
                Label("Tasbih \(count)/\(goal)", systemImage: "hands.and.sparkles.fill")
            default:
                Text("\(count)")
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/tasbih"))
    }
}

// MARK: - 7. Watch Planner & Reminders Complication

private struct WatchPlannerEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetPlannerSnapshot
}

private struct WatchPlannerProvider: TimelineProvider {
    func placeholder(in context: Context) -> WatchPlannerEntry {
        WatchPlannerEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (WatchPlannerEntry) -> Void) {
        let saved = PlannerSharedBridge.load()
        completion(WatchPlannerEntry(date: Date(), snapshot: saved ?? (context.isPreview ? .placeholder : WidgetPlannerSnapshot(openCount: 0, urgentCount: 0, tasks: [], updatedAt: Date()))))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchPlannerEntry>) -> Void) {
        let snap = PlannerSharedBridge.load() ?? WidgetPlannerSnapshot(openCount: 0, urgentCount: 0, tasks: [], updatedAt: Date())
        let refresh = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [WatchPlannerEntry(date: Date(), snapshot: snap)], policy: .after(refresh)))
    }
}

struct WatchPlannerWidget: Widget {
    let kind = "WatchPlannerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchPlannerProvider()) { entry in
            WatchPlannerView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Reminders & Planner")
        .description("Open reminders count and your highest-priority task.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchPlannerView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchPlannerEntry

    private var topTask: WidgetPlannerTaskPayload? { entry.snapshot.tasks.first }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "checklist")
                            .font(.system(size: 11, weight: .bold))
                        Text(entry.snapshot.openCount == 1 ? "Task" : "Tasks")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        Text("\(entry.snapshot.openCount)")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(3)
                }
                .widgetAccentable()
            case .accessoryCorner:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "checklist")
                        .font(.system(size: 16, weight: .bold))
                        .widgetAccentable()
                }
                .widgetLabel {
                    Text("\(entry.snapshot.openCount) Open")
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("\(entry.snapshot.openCount) REMINDERS", systemImage: "checklist")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(.teal)
                        .widgetAccentable()
                    if let topTask {
                        Text(topTask.title)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .lineLimit(2)
                        if let due = topTask.dueDate {
                            Text(due.formatted(date: .omitted, time: .shortened))
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("All Caught Up!")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.green)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                if let topTask {
                    Label("\(entry.snapshot.openCount) due · \(topTask.title)", systemImage: "checklist")
                } else {
                    Label("All tasks clear", systemImage: "checkmark.circle.fill")
                }
            @unknown default:
                Text("\(entry.snapshot.openCount)")
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/planner"))
    }
}

// MARK: - 8. Watch Configurable World Clock & Live Timer Complication

private struct WatchClockEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetClockSnapshot
    var configuredCity: WidgetClockCityPayload? = nil
}

private struct WatchClockProvider: AppIntentTimelineProvider {
    private func resolvedCity(from config: WatchClockWidgetConfigIntent) -> WidgetClockCityPayload? {
        guard let picked = config.city, picked.id != "__featured__" else { return nil }
        return WidgetClockCityPayload(name: picked.name, identifier: picked.identifier)
    }

    func placeholder(in context: Context) -> WatchClockEntry {
        WatchClockEntry(date: Date(), snapshot: .placeholder)
    }

    func snapshot(for configuration: WatchClockWidgetConfigIntent, in context: Context) async -> WatchClockEntry {
        let saved = ClockSharedBridge.load()
        return WatchClockEntry(
            date: Date(),
            snapshot: saved ?? .placeholder,
            configuredCity: resolvedCity(from: configuration)
        )
    }

    func recommendations() -> [AppIntentRecommendation<WatchClockWidgetConfigIntent>] {
        [
            AppIntentRecommendation(intent: WatchClockWidgetConfigIntent(), description: "App Featured City"),
            AppIntentRecommendation(
                intent: WatchClockWidgetConfigIntent(city: WatchClockCityEntity(id: "Toronto|America/Toronto", name: "Toronto", identifier: "America/Toronto")),
                description: "Toronto"
            ),
            AppIntentRecommendation(
                intent: WatchClockWidgetConfigIntent(city: WatchClockCityEntity(id: "Makkah|Asia/Riyadh", name: "Makkah", identifier: "Asia/Riyadh")),
                description: "Makkah"
            ),
            AppIntentRecommendation(
                intent: WatchClockWidgetConfigIntent(city: WatchClockCityEntity(id: "Dubai|Asia/Dubai", name: "Dubai", identifier: "Asia/Dubai")),
                description: "Dubai"
            )
        ]
    }

    func timeline(for configuration: WatchClockWidgetConfigIntent, in context: Context) async -> Timeline<WatchClockEntry> {
        let now = Date()
        let snap = ClockSharedBridge.load() ?? .placeholder
        let picked = resolvedCity(from: configuration)
        let cal = Calendar.current
        let dates = (0..<12).compactMap { cal.date(byAdding: .minute, value: $0 * 5, to: now) }
        return Timeline(
            entries: dates.map { WatchClockEntry(date: $0, snapshot: snap, configuredCity: picked) },
            policy: .atEnd
        )
    }
}

struct WatchClockWidget: Widget {
    let kind = "WatchClockWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: WatchClockWidgetConfigIntent.self, provider: WatchClockProvider()) { entry in
            WatchClockView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("World Clock & Timer")
        .description("Pick a world city clock, live timer countdown, and next alarm on Apple Watch.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchClockView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchClockEntry

    private var city: WidgetClockCityPayload {
        if let configured = entry.configuredCity { return configured }
        let list = entry.snapshot.cities
        guard !list.isEmpty else { return WidgetClockCityPayload(name: "Toronto", identifier: "America/Toronto") }
        let idx = ClockSharedBridge.featuredCityIndex() % list.count
        return list[idx]
    }

    private func cityClock(_ date: Date) -> String {
        let tz = TimeZone(identifier: city.identifier) ?? .current
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.timeZone = tz
        return date.formatted(style)
    }

    private var activeEndDate: Date? {
        guard let t = entry.snapshot.activeTimer, t.isRunning, let end = t.endDate, end > entry.date else { return nil }
        return end
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: activeEndDate != nil ? "timer" : "clock.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text(activeEndDate != nil ? "Timer" : BudgetSharedBridge.shortCityCode(city.name))
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        if let activeEndDate {
                            Text(timerInterval: entry.date...activeEndDate, countsDown: true)
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                        } else {
                            Text(cityClock(entry.date))
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(3)
                }
                .widgetAccentable()
            case .accessoryCorner:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: activeEndDate != nil ? "timer" : "clock.fill")
                        .font(.system(size: 15, weight: .bold))
                        .widgetAccentable()
                }
                .widgetLabel {
                    if let activeEndDate {
                        Text(timerInterval: entry.date...activeEndDate, countsDown: true)
                    } else {
                        Text("\(BudgetSharedBridge.shortCityCode(city.name)) \(cityClock(entry.date))")
                    }
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    if let activeEndDate, let timer = entry.snapshot.activeTimer {
                        HStack {
                            Label(timer.label.uppercased(), systemImage: "timer")
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(.green)
                                .widgetAccentable()
                            Spacer()
                            Button(intent: WatchStart5MinTimerIntent()) {
                                Text("+5m")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                            }
                            .buttonStyle(.bordered)
                        }
                        Text(timerInterval: entry.date...activeEndDate, countsDown: true)
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                        Text("\(city.name) \(cityClock(entry.date))")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    } else {
                        HStack {
                            if entry.configuredCity == nil {
                                Button(intent: WatchCycleCityIntent()) {
                                    Label(city.name.uppercased(), systemImage: "globe")
                                        .font(.system(size: 10, weight: .black, design: .rounded))
                                        .foregroundStyle(.orange)
                                }
                                .buttonStyle(.plain)
                                .widgetAccentable()
                            } else {
                                Label(city.name.uppercased(), systemImage: "globe")
                                    .font(.system(size: 10, weight: .black, design: .rounded))
                                    .foregroundStyle(.orange)
                                    .widgetAccentable()
                            }
                            Spacer()
                            Button(intent: WatchStart5MinTimerIntent()) {
                                Text("5m")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                            }
                            .buttonStyle(.bordered)
                        }
                        Text(cityClock(entry.date))
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                        if let alarm = entry.snapshot.nextAlarmDate {
                            Text("Alarm \(alarm.formatted(date: .omitted, time: .shortened))")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                if activeEndDate != nil, let timer = entry.snapshot.activeTimer {
                    Label("\(timer.label) running", systemImage: "timer")
                } else {
                    Label("\(city.name) \(cityClock(entry.date))", systemImage: "clock.fill")
                }
            @unknown default:
                Text(cityClock(entry.date))
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/clock"))
    }
}

// MARK: - 10. Watch Configurable Weather Complication

private struct WatchWeatherEntry: TimelineEntry {
    let date: Date
    let temperatureCelsius: Double?
    let feelsCelsius: Double?
    let lowCelsius: Double?
    let highCelsius: Double?
    let symbol: String
    let placeName: String
    let unitOverride: String?
}

private struct WatchWeatherProvider: AppIntentTimelineProvider {
    private static func resolveTarget(_ config: WatchWeatherWidgetConfigIntent) -> (lat: Double, lon: Double, name: String, tzID: String)? {
        if let loc = config.location, loc.id != "__current__" {
            return (loc.latitude, loc.longitude, loc.name, loc.timeZoneIdentifier)
        }
        if let current = BudgetSharedBridge.currentWidgetWeatherPlace() {
            return (current.latitude, current.longitude, current.displayName == "Current Area" ? "Local" : current.displayName, current.resolvedTimeZoneIdentifier)
        }
        if let cached = WidgetCachedWeatherPayload.load() {
            return (cached.latitude, cached.longitude, cached.placeName, cached.timeZoneID)
        }
        if let fallback = BudgetSharedBridge.savedWeatherPlaces().first {
            return (fallback.latitude, fallback.longitude, fallback.displayName, fallback.resolvedTimeZoneIdentifier)
        }
        return nil
    }

    private static func fetchWeather(lat: Double, lon: Double, name: String, tzID: String) async -> (temp: Double, feels: Double, low: Double, high: Double, symbol: String)? {
        struct Reply: Decodable {
            struct Properties: Decodable { var timeseries: [Step] }
            struct Step: Decodable { var time: Date; var data: Values }
            struct Values: Decodable { var instant: Instant; var next_1_hours: Next?; var next_6_hours: Next? }
            struct Instant: Decodable { var details: Details }
            struct Details: Decodable { var air_temperature, wind_speed, dew_point_temperature, relative_humidity: Double? }
            struct Next: Decodable { var summary: Summary }
            struct Summary: Decodable { var symbol_code: String }
            var properties: Properties
        }
        guard let url = URL(string: "https://api.met.no/weatherapi/locationforecast/2.0/complete?" + String(format: "lat=%.2f&lon=%.2f", locale: Locale(identifier: "en_US_POSIX"), lat, lon)) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("BUDget/1.0 https://github.com/elhisham-H2/BUDget", forHTTPHeaderField: "User-Agent")
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let reply = try? dec.decode(Reply.self, from: data),
              let first = reply.properties.timeseries.first,
              let temp = first.data.instant.details.air_temperature else { return nil }
        let symbol = (first.data.next_1_hours ?? first.data.next_6_hours)?.summary.symbol_code ?? "partlycloudy_day"
        func computeFeels(_ t: Double, windKmH: Double, dew: Double?) -> Double {
            if t <= 10, windKmH >= 5 {
                let p = pow(windKmH, 0.16)
                return min(t, 13.12 + 0.6215 * t - 11.37 * p + 0.3965 * t * p)
            }
            if t >= 20, let dew {
                return max(t, t + 0.5555 * (6.11 * exp(5_417.753 * (1 / 273.16 - 1 / (273.15 + dew))) - 10))
            }
            return t
        }
        let windKmH = (first.data.instant.details.wind_speed ?? 0) * 3.6
        let feels = computeFeels(temp, windKmH: windKmH, dew: first.data.instant.details.dew_point_temperature)
        let next24 = reply.properties.timeseries.prefix(24).compactMap(\.data.instant.details.air_temperature)
        let low = next24.min() ?? temp
        let high = next24.max() ?? temp

        let cachedHours: [WidgetCachedWeatherPayload.HourPoint] = reply.properties.timeseries.prefix(24).compactMap { step in
            guard let t = step.data.instant.details.air_temperature else { return nil }
            let sym = (step.data.next_1_hours ?? step.data.next_6_hours)?.summary.symbol_code ?? "partlycloudy_day"
            let w = (step.data.instant.details.wind_speed ?? 0) * 3.6
            return WidgetCachedWeatherPayload.HourPoint(
                time: step.time,
                temperature: t,
                symbol: sym,
                feels: computeFeels(t, windKmH: w, dew: step.data.instant.details.dew_point_temperature),
                windSpeedKmh: w,
                humidityPercent: step.data.instant.details.relative_humidity
            )
        }
        if !cachedHours.isEmpty {
            WidgetCachedWeatherPayload.save(
                WidgetCachedWeatherPayload(
                    placeName: name,
                    timeZoneID: tzID,
                    latitude: lat,
                    longitude: lon,
                    hours: cachedHours,
                    updatedAt: Date()
                )
            )
        }
        return (temp, feels, low, high, symbol)
    }

    private static func cachedFallback(for target: (lat: Double, lon: Double, name: String, tzID: String)?, at now: Date, unitOverride: String?) -> WatchWeatherEntry? {
        guard let cached = WidgetCachedWeatherPayload.load(), !cached.hours.isEmpty else { return nil }
        let matched = cached.hours.min(by: { abs($0.time.timeIntervalSince(now)) < abs($1.time.timeIntervalSince(now)) }) ?? cached.hours.first
        guard let current = matched else { return nil }
        let temps = cached.hours.prefix(24).map(\.temperature)
        return WatchWeatherEntry(
            date: now,
            temperatureCelsius: current.temperature,
            feelsCelsius: current.feels ?? current.temperature,
            lowCelsius: temps.min() ?? current.temperature,
            highCelsius: temps.max() ?? current.temperature,
            symbol: current.symbol,
            placeName: target?.name ?? cached.placeName,
            unitOverride: unitOverride
        )
    }

    func placeholder(in context: Context) -> WatchWeatherEntry {
        WatchWeatherEntry(
            date: Date(),
            temperatureCelsius: 2,
            feelsCelsius: -1,
            lowCelsius: -2,
            highCelsius: 5,
            symbol: "partlycloudy_day",
            placeName: "Toronto",
            unitOverride: nil
        )
    }

    func snapshot(for configuration: WatchWeatherWidgetConfigIntent, in context: Context) async -> WatchWeatherEntry {
        let unitOverride = configuration.tempUnit == .system ? nil : configuration.tempUnit.rawValue
        let target = Self.resolveTarget(configuration)
        return WatchWeatherEntry(
            date: Date(),
            temperatureCelsius: 2,
            feelsCelsius: -1,
            lowCelsius: -2,
            highCelsius: 5,
            symbol: "partlycloudy_day",
            placeName: target?.name ?? "Toronto",
            unitOverride: unitOverride
        )
    }

    func recommendations() -> [AppIntentRecommendation<WatchWeatherWidgetConfigIntent>] {
        [
            AppIntentRecommendation(intent: WatchWeatherWidgetConfigIntent(), description: "App Location Weather"),
            AppIntentRecommendation(
                intent: WatchWeatherWidgetConfigIntent(
                    location: WatchWeatherLocationEntity(id: "preset-toronto", name: "Toronto", subtitle: "Canada", latitude: 43.6532, longitude: -79.3832, timeZoneIdentifier: "America/Toronto")
                ),
                description: "Toronto Weather"
            ),
            AppIntentRecommendation(
                intent: WatchWeatherWidgetConfigIntent(
                    location: WatchWeatherLocationEntity(id: "preset-makkah", name: "Makkah", subtitle: "Saudi Arabia", latitude: 21.4225, longitude: 39.8262, timeZoneIdentifier: "Asia/Riyadh")
                ),
                description: "Makkah Weather"
            )
        ]
    }

    func timeline(for configuration: WatchWeatherWidgetConfigIntent, in context: Context) async -> Timeline<WatchWeatherEntry> {
        let now = Date()
        let unitOverride = configuration.tempUnit == .system ? nil : configuration.tempUnit.rawValue
        let target = Self.resolveTarget(configuration)
        if let target, let live = await Self.fetchWeather(lat: target.lat, lon: target.lon, name: target.name, tzID: target.tzID) {
            return Timeline(
                entries: [WatchWeatherEntry(
                    date: now,
                    temperatureCelsius: live.temp,
                    feelsCelsius: live.feels,
                    lowCelsius: live.low,
                    highCelsius: live.high,
                    symbol: live.symbol,
                    placeName: target.name,
                    unitOverride: unitOverride
                )],
                policy: .after(now.addingTimeInterval(2 * 3600))
            )
        }
        if let cachedEntry = Self.cachedFallback(for: target, at: now, unitOverride: unitOverride) {
            return Timeline(entries: [cachedEntry], policy: .after(now.addingTimeInterval(1800)))
        }
        return Timeline(
            entries: [WatchWeatherEntry(date: now, temperatureCelsius: nil, feelsCelsius: nil, lowCelsius: nil, highCelsius: nil, symbol: "cloud.sun.fill", placeName: target?.name ?? "Weather", unitOverride: unitOverride)],
            policy: .after(now.addingTimeInterval(1800))
        )
    }
}

struct WatchWeatherWidget: Widget {
    let kind = "WatchWeatherWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: WatchWeatherWidgetConfigIntent.self, provider: WatchWeatherProvider()) { entry in
            WatchWeatherView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Weather")
        .description("Live temperature, feels like & range for your chosen city on Apple Watch.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchWeatherView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchWeatherEntry

    private func icon(for sym: String) -> String {
        let night = sym.hasSuffix("_night")
        if sym.contains("thunder") { return "cloud.bolt.rain.fill" }
        if sym.contains("snow") || sym.contains("sleet") { return "cloud.snow.fill" }
        if sym.contains("rain") { return "cloud.rain.fill" }
        if sym.hasPrefix("fog") { return "cloud.fog.fill" }
        if sym.hasPrefix("clearsky") { return night ? "moon.stars.fill" : "sun.max.fill" }
        if sym.hasPrefix("fair") || sym.hasPrefix("partlycloudy") { return night ? "cloud.moon.fill" : "cloud.sun.fill" }
        return "cloud.fill"
    }

    private func deg(_ c: Double) -> String {
        BudgetSharedBridge.formatTemperature(c, unitOverride: entry.unitOverride)
    }

    var body: some View {
        Group {
            if let temp = entry.temperatureCelsius {
                let low = entry.lowCelsius ?? temp
                let high = entry.highCelsius ?? temp
                let feels = entry.feelsCelsius ?? temp
                let symIcon = icon(for: entry.symbol)
                switch family {
                case .accessoryCircular:
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 0) {
                            Image(systemName: symIcon)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.cyan)
                            Text(BudgetSharedBridge.shortCityCode(entry.placeName))
                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            Text(deg(temp))
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(3)
                    }
                    .widgetAccentable()
                case .accessoryCorner:
                    ZStack {
                        AccessoryWidgetBackground()
                        Image(systemName: symIcon)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.cyan)
                            .widgetAccentable()
                    }
                    .widgetLabel {
                        Gauge(value: temp, in: min(low, temp)...max(high, temp + 0.5)) {
                            Text(BudgetSharedBridge.shortCityCode(entry.placeName))
                        } currentValueLabel: {
                            Text(deg(temp))
                        } minimumValueLabel: {
                            Text(deg(low))
                        } maximumValueLabel: {
                            Text(deg(high))
                        }
                        .tint(.cyan)
                    }
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Label(entry.placeName.uppercased(), systemImage: symIcon)
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(.cyan)
                                .lineLimit(1)
                            Spacer()
                            Text("↑\(deg(high)) ↓\(deg(low))")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                        Text(deg(temp))
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                        Text("Feels \(deg(feels))")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                case .accessoryInline:
                    Label("\(BudgetSharedBridge.shortCityCode(entry.placeName)) \(deg(temp)) · Feels \(deg(feels))", systemImage: symIcon)
                @unknown default:
                    Text(deg(temp))
                }
            } else {
                WatchComplicationEmptySlot(
                    family: family,
                    icon: "cloud.sun.fill",
                    tint: .cyan,
                    cornerLabel: "Weather · Open",
                    circularShort: "Sky",
                    fullMessage: "Open Weather in BUDget"
                )
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/weather"))
    }
}

// MARK: - 11. Watch Savings Goals Complication (with Bud `¢`)

struct WatchSavingsGoalsWidget: Widget {
    let kind = "WatchSavingsGoalsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchSavingsGoalsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Savings Goals & Bud")
        .description("Bud cheers your top savings goal progress across every Apple Watch slot.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchSavingsGoalsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var goal: WidgetGoalSnapshot? { snap.savingsGoals.first }

    var body: some View {
        Group {
            if let goal {
                let pct = Int(goal.progress * 100)
                let savedText = BudgetSharedBridge.formatLockScreenCurrency(goal.currentAmount, privacyHidden: hidden)
                switch family {
                case .accessoryCircular:
                    Gauge(value: goal.progress) {
                        WatchBudBadge(mood: goal.progress >= 0.75 ? .hype : .cheer)
                            .frame(width: 14, height: 14)
                    } currentValueLabel: {
                        Text(savedText)
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .minimumScaleFactor(0.6)
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .tint(.mint)
                    .widgetAccentable()
                case .accessoryCorner:
                    ZStack {
                        AccessoryWidgetBackground()
                        WatchBudBadge(mood: goal.progress >= 0.75 ? .hype : .cheer)
                            .padding(5)
                    }
                    .widgetLabel {
                        Gauge(value: goal.progress, in: 0...1) {
                            Text(String(goal.name.prefix(8)))
                        } currentValueLabel: {
                            Text("\(pct)%")
                        }
                        .tint(.mint)
                    }
                case .accessoryRectangular:
                    HStack(spacing: 8) {
                        WatchBudBadge(mood: goal.progress >= 0.75 ? .hype : .cheer)
                            .frame(width: 32, height: 32)
                            .widgetAccentable()
                        VStack(alignment: .leading, spacing: 2) {
                            Text(goal.name.uppercased())
                                .font(.system(size: 9.5, weight: .black, design: .rounded))
                                .foregroundStyle(.mint)
                                .lineLimit(1)
                            Text("\(savedText) / \(BudgetSharedBridge.formatLockScreenCurrency(goal.targetAmount, privacyHidden: hidden))")
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            ProgressView(value: goal.progress)
                                .tint(.mint)
                        }
                    }
                case .accessoryInline:
                    Label("\(goal.name) \(pct)% (\(savedText))", systemImage: goal.iconName)
                @unknown default:
                    Text("\(pct)%")
                }
            } else {
                WatchComplicationEmptySlot(
                    family: family,
                    icon: "star.fill",
                    tint: .mint,
                    cornerLabel: "Goal · Add",
                    circularShort: "Goal",
                    fullMessage: "Add Savings Goal"
                )
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/goals"))
    }
}

// MARK: - 12. Watch 7-Day Spending Pulse Complication

struct WatchSpendingPulseWidget: Widget {
    let kind = "WatchSpendingPulseWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchSpendingPulseView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("7-Day Spending Pulse")
        .description("Today's spend vs safe limit plus a 7-day bar pulse on your Watch Smart Stack.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchSpendingPulseView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var points: [WidgetDailySpendPoint] { Array(snap.dailySpendSeries.suffix(7)) }
    private var today: Double { snap.todaySpend }
    private var safe: Double { snap.safeToSpendToday }
    private var overPace: Bool { safe > 0 && today > safe }
    private var maxSpend: Double { max(1, points.map(\.amount).max() ?? 1, safe) }

    var body: some View {
        let todayCompact = BudgetSharedBridge.formatLockScreenCurrency(today, privacyHidden: hidden)
        let safeCompact = BudgetSharedBridge.formatLockScreenCurrency(safe, privacyHidden: hidden)
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(overPace ? .orange : .green)
                        Text("Today")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        Text(todayCompact)
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(3)
                }
                .widgetAccentable()
            case .accessoryCorner:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(overPace ? .orange : .green)
                        .widgetAccentable()
                }
                .widgetLabel {
                    Gauge(value: min(1, max(0, today / max(1, safe))), in: 0...1) {
                        Text("Today \(todayCompact)")
                    } currentValueLabel: {
                        Text(todayCompact)
                    }
                    .tint(overPace ? .orange : .green)
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Label("7-DAY PULSE", systemImage: "waveform.path.ecg")
                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                            .foregroundStyle(overPace ? .orange : .green)
                        Spacer()
                        Text("Safe \(safeCompact)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    HStack(alignment: .bottom, spacing: 4) {
                        Text(todayCompact)
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        HStack(alignment: .bottom, spacing: 2.5) {
                            ForEach(Array(points.enumerated()), id: \.offset) { idx, pt in
                                let ratio = min(1, max(0.15, pt.amount / maxSpend))
                                RoundedRectangle(cornerRadius: 2, style: .continuous)
                                    .fill(idx == points.count - 1 ? (overPace ? Color.orange : Color.green) : Color.white.opacity(0.45))
                                    .frame(width: 5, height: max(4, 20 * ratio))
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("Today \(todayCompact) · Safe \(safeCompact)", systemImage: "waveform.path.ecg")
            @unknown default:
                Text(todayCompact)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/pulse"))
    }
}

// MARK: - 13. Watch Subscriptions Radar Complication

struct WatchSubscriptionsComplication: Widget {
    let kind = "WatchSubscriptionsComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchSubscriptionsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Subscription Radar")
        .description("Monthly recurring burn, hikes, and ending trials on your wrist.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchSubscriptionsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var monthly: Double { snap.subscriptionMonthlyTotal ?? 0 }
    private var count: Int { snap.subscriptionCount ?? 0 }

    var body: some View {
        let compactAmt = BudgetSharedBridge.formatLockScreenCurrency(monthly, privacyHidden: hidden)
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.purple)
                        Text("\(count) sub")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        Text(compactAmt)
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(3)
                }
                .widgetAccentable()
            case .accessoryCorner:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.purple)
                        .widgetAccentable()
                }
                .widgetLabel {
                    Text("\(count) subs · \(compactAmt)")
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("SUBSCRIPTIONS (\(count))", systemImage: "dot.radiowaves.left.and.right")
                        .font(.system(size: 9.5, weight: .black, design: .rounded))
                        .foregroundStyle(.purple)
                    Text("\(BudgetSharedBridge.formatCurrency(monthly, privacyHidden: hidden))/mo")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                    Text(snap.upcomingTrialAlert ?? snap.subscriptionAlertSummary ?? "No hikes spotted")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle((snap.upcomingTrialAlert != nil || snap.subscriptionAlertSummary != nil) ? .orange : .secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("\(count) subs · \(compactAmt)/mo", systemImage: "dot.radiowaves.left.and.right")
            @unknown default:
                Text(compactAmt)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/bills"))
    }
}

// MARK: - 14. Watch Best Card Perks Complication

private struct WatchCardPerksEntry: TimelineEntry {
    let date: Date
    let category: WatchPerkCategoryChoice
    let perks: [WidgetCardPerkSummary]
}

private struct WatchCardPerksProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WatchCardPerksEntry {
        WatchCardPerksEntry(date: Date(), category: .everyday, perks: WidgetBudgetSnapshot.placeholder.bestCardPerks ?? [])
    }

    func snapshot(for configuration: WatchCardPerksConfigIntent, in context: Context) async -> WatchCardPerksEntry {
        let saved = BudgetSharedBridge.loadSnapshot()
        let perks = (saved.bestCardPerks?.isEmpty == false ? saved.bestCardPerks : WidgetBudgetSnapshot.placeholder.bestCardPerks) ?? []
        return WatchCardPerksEntry(date: Date(), category: configuration.category, perks: perks)
    }

    func recommendations() -> [AppIntentRecommendation<WatchCardPerksConfigIntent>] {
        [
            AppIntentRecommendation(intent: WatchCardPerksConfigIntent(category: .everyday), description: "Everyday Card"),
            AppIntentRecommendation(intent: WatchCardPerksConfigIntent(category: .groceries), description: "Groceries Card"),
            AppIntentRecommendation(intent: WatchCardPerksConfigIntent(category: .dining), description: "Dining Card"),
            AppIntentRecommendation(intent: WatchCardPerksConfigIntent(category: .gas), description: "Gas & EV Card")
        ]
    }

    func timeline(for configuration: WatchCardPerksConfigIntent, in context: Context) async -> Timeline<WatchCardPerksEntry> {
        let saved = BudgetSharedBridge.loadSnapshot()
        let now = Date()
        let next = Calendar.current.date(byAdding: .minute, value: 45, to: now) ?? now.addingTimeInterval(2700)
        return Timeline(entries: [WatchCardPerksEntry(date: now, category: configuration.category, perks: saved.bestCardPerks ?? [])], policy: .after(next))
    }
}

struct WatchCardPerksComplication: Widget {
    let kind = "WatchCardPerksComplication"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: WatchCardPerksConfigIntent.self, provider: WatchCardPerksProvider()) { entry in
            WatchCardPerksView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Best Card to Swipe")
        .description("Check which wallet card earns the top cashback or points before you tap.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchCardPerksView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchCardPerksEntry

    private var pick: WidgetCardPerkSummary? {
        entry.perks.first(where: { $0.category.localizedCaseInsensitiveContains(entry.category.rawValue) })
            ?? entry.perks.first
    }

    var body: some View {
        Group {
            if let pick {
                let pct = String(format: "%.1f%%", pick.cashbackPercent)
                let tint = pick.color
                let badgeEmoji = (pick.customEmoji?.isEmpty == false) ? pick.customEmoji : nil
                switch family {
                case .accessoryCircular:
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 0) {
                            if let badgeEmoji {
                                Text(badgeEmoji).font(.system(size: 11))
                            } else {
                                Image(systemName: pick.customIcon ?? "creditcard.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(tint)
                            }
                            Text(pct)
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                            Text(pick.last4.isEmpty ? "Card" : "•\(pick.last4)")
                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        }
                        .minimumScaleFactor(0.6)
                        .padding(3)
                    }
                    .widgetAccentable()
                case .accessoryCorner:
                    ZStack {
                        AccessoryWidgetBackground()
                        if let badgeEmoji {
                            Text(badgeEmoji).font(.system(size: 15))
                        } else {
                            Image(systemName: pick.customIcon ?? "creditcard.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(tint)
                                .widgetAccentable()
                        }
                    }
                    .widgetLabel {
                        Text("\(pick.cardName) \(pct)")
                    }
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            if let badgeEmoji { Text(badgeEmoji).font(.caption2) }
                            Text("BEST · \(entry.category.rawValue.uppercased())")
                                .font(.system(size: 9.5, weight: .black, design: .rounded))
                                .foregroundStyle(tint)
                            Spacer()
                            if let tag = pick.accentTagText, !tag.isEmpty {
                                Text(tag)
                                    .font(.system(size: 8.5, weight: .black, design: .rounded))
                                    .foregroundStyle(tint)
                            }
                        }
                        Text(pick.cardName)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                        Text("\(pct) back · •••• \(pick.last4)")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                case .accessoryInline:
                    Label("\(pick.cardName) (\(pct))", systemImage: pick.customIcon ?? "creditcard.fill")
                @unknown default:
                    Text(pct)
                }
            } else {
                WatchComplicationEmptySlot(
                    family: family,
                    icon: "creditcard",
                    tint: .purple,
                    cornerLabel: "Card · Add",
                    circularShort: "Card",
                    fullMessage: "Add Card in BUDget"
                )
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/cards"))
    }
}

// MARK: - 15. Watch Quick FX Rate Complication

private struct WatchFXEntry: TimelineEntry {
    let date: Date
    let base: WatchFXCurrencyChoice
    let target: WatchFXCurrencyChoice
    let rates: [String: Double]
}

private struct WatchFXProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WatchFXEntry {
        WatchFXEntry(date: Date(), base: .cad, target: .usd, rates: WidgetBudgetSnapshot.defaultFXRatesVsCAD)
    }

    func snapshot(for configuration: WatchFXWidgetConfigIntent, in context: Context) async -> WatchFXEntry {
        WatchFXEntry(
            date: Date(),
            base: configuration.baseCurrency,
            target: configuration.targetCurrency,
            rates: BudgetSharedBridge.resolvedFXRatesVsCAD()
        )
    }

    func recommendations() -> [AppIntentRecommendation<WatchFXWidgetConfigIntent>] {
        [
            AppIntentRecommendation(intent: WatchFXWidgetConfigIntent(baseCurrency: .cad, targetCurrency: .usd), description: "CAD → USD"),
            AppIntentRecommendation(intent: WatchFXWidgetConfigIntent(baseCurrency: .cad, targetCurrency: .omr), description: "CAD → OMR"),
            AppIntentRecommendation(intent: WatchFXWidgetConfigIntent(baseCurrency: .cad, targetCurrency: .eur), description: "CAD → EUR"),
            AppIntentRecommendation(intent: WatchFXWidgetConfigIntent(baseCurrency: .usd, targetCurrency: .cad), description: "USD → CAD")
        ]
    }

    func timeline(for configuration: WatchFXWidgetConfigIntent, in context: Context) async -> Timeline<WatchFXEntry> {
        let now = Date()
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now.addingTimeInterval(3600)
        return Timeline(
            entries: [WatchFXEntry(date: now, base: configuration.baseCurrency, target: configuration.targetCurrency, rates: BudgetSharedBridge.resolvedFXRatesVsCAD())],
            policy: .after(next)
        )
    }
}

struct WatchFXQuickComplication: Widget {
    let kind = "WatchFXQuickComplication"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: WatchFXWidgetConfigIntent.self, provider: WatchFXProvider()) { entry in
            WatchFXQuickView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Live Currency FX")
        .description("Live cached currency exchange pair right on your Apple Watch face.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchFXQuickView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchFXEntry

    private var unitRate: Double {
        BudgetSharedBridge.convertFX(1.0, from: entry.base.rawValue, to: entry.target.rawValue, ratesVsCAD: entry.rates)
    }
    private var rateText: String {
        unitRate >= 10 ? String(format: "%.2f", unitRate) : String(format: "%.3f", unitRate)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Text("\(entry.base.rawValue)→\(entry.target.rawValue)")
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                        Text(rateText)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(.green)
                    }
                    .minimumScaleFactor(0.6)
                    .padding(3)
                }
                .widgetAccentable()
            case .accessoryCorner:
                ZStack {
                    AccessoryWidgetBackground()
                    Text(entry.target.rawValue)
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundStyle(.green)
                        .widgetAccentable()
                }
                .widgetLabel {
                    Text("1 \(entry.base.rawValue) = \(rateText)")
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("\(entry.base.rawValue) → \(entry.target.rawValue) FX", systemImage: "dollarsign.arrow.circlepath")
                        .font(.system(size: 9.5, weight: .black, design: .rounded))
                        .foregroundStyle(.green)
                    Text("1 = \(rateText) \(entry.target.rawValue)")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                    Text("100 = \(String(format: "%.2f", unitRate * 100)) \(entry.target.rawValue)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("1 \(entry.base.rawValue) = \(rateText) \(entry.target.rawValue)", systemImage: "dollarsign.arrow.circlepath")
            @unknown default:
                Text(rateText)
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/fx"))
    }
}

// MARK: - 16. Watch No-Spend Streak & Badges Complication

struct WatchStreakComplication: Widget {
    let kind = "WatchStreakComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchStreakView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Streaks & Badges")
        .description("Zero-spend day streak, monthly quiet days, and unlocked BUDget badges.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchStreakView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var streak: Int { snap.activeStreakDays ?? 0 }
    private var quiet: Int { snap.noSpendDaysThisMonth ?? 0 }
    private var earned: Int { snap.earnedBadgesCount ?? 0 }
    private var total: Int { max(1, snap.totalBadgesCount ?? 8) }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                Gauge(value: min(1, Double(earned) / Double(total))) {
                    Image(systemName: "flame.fill")
                } currentValueLabel: {
                    Text("\(streak)d")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(.orange)
                .widgetAccentable()
            case .accessoryCorner:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "flame.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.orange)
                        .widgetAccentable()
                }
                .widgetLabel {
                    Text("\(streak)d streak · \(earned)/\(total)")
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("STREAK · \(streak) DAYS", systemImage: "flame.fill")
                        .font(.system(size: 9.5, weight: .black, design: .rounded))
                        .foregroundStyle(.orange)
                    Text("\(quiet) quiet days this mo")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                    Text("\(earned)/\(total) Badges Unlocked")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("\(streak)d streak · \(earned)/\(total) badges", systemImage: "flame.fill")
            @unknown default:
                Text("\(streak)d")
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/streak"))
    }
}

// MARK: - 17. Watch Health Steps & Move Rings Complication

private struct WatchHealthEntry: TimelineEntry {
    let date: Date
    let steps: Double?
    let stepsGoal: Double
    let move: Double?
    let moveGoal: Double
    var exercise: Double? = nil
    var exerciseGoal: Double = 30
    var activityStyle: WidgetStudioConfig.ActivityStyle = .ringsAndNumbers
}

private struct WatchHealthProvider: TimelineProvider {
    private static func makeEntry(at now: Date, isPreview: Bool) -> WatchHealthEntry {
        let defaults = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        let style = WidgetStudioConfig.load(defaultsOverride: defaults).activityStyle
        guard let saved = defaults.dictionary(forKey: "h2_widget_body_v1") else {
            if isPreview {
                return WatchHealthEntry(date: now, steps: 6_240, stepsGoal: 8_000, move: 320, moveGoal: 400, exercise: 26, exerciseGoal: 30, activityStyle: style)
            }
            return WatchHealthEntry(date: now, steps: nil, stepsGoal: 8_000, move: nil, moveGoal: 400, exercise: nil, exerciseGoal: 30, activityStyle: style)
        }
        let isToday = (saved["day"] as? Double).map {
            Calendar.current.isDate(Date(timeIntervalSince1970: $0), inSameDayAs: now)
        } ?? false
        let stepsPair = saved["steps"] as? [Double] ?? []
        let movePair = saved["move"] as? [Double] ?? []
        let exPair = saved["exercise"] as? [Double] ?? []
        return WatchHealthEntry(
            date: now,
            steps: isToday ? (stepsPair.first ?? 0) : 0,
            stepsGoal: max(1, stepsPair.last ?? 8_000),
            move: isToday ? (movePair.first ?? 0) : 0,
            moveGoal: max(1, movePair.last ?? 400),
            exercise: isToday ? (exPair.first ?? 0) : 0,
            exerciseGoal: max(1, exPair.last ?? 30),
            activityStyle: style
        )
    }

    func placeholder(in context: Context) -> WatchHealthEntry {
        Self.makeEntry(at: Date(), isPreview: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (WatchHealthEntry) -> Void) {
        completion(Self.makeEntry(at: Date(), isPreview: context.isPreview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchHealthEntry>) -> Void) {
        let now = Date()
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        completion(Timeline(entries: [Self.makeEntry(at: now, isPreview: false)], policy: .after(next)))
    }
}

struct WatchHealthStepsComplication: Widget {
    let kind = "WatchHealthStepsComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchHealthProvider()) { entry in
            WatchHealthStepsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Steps, Move & Numbers")
        .description("Daily steps, move kcal & exercise minutes with clear numbers and progress.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchHealthStepsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchHealthEntry

    private func num(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }

    private func compactSteps(_ steps: Double) -> String {
        steps >= 1000 ? String(format: "%.1fk", steps / 1000) : num(steps)
    }

    var body: some View {
        Group {
            if let steps = entry.steps {
                let share = min(1.0, max(0.0, steps / max(1, entry.stepsGoal)))
                let moveVal = entry.move ?? 0
                let exVal = entry.exercise ?? 0
                let numbersFirst = entry.activityStyle == .numbersFirst
                switch family {
                case .accessoryCircular:
                    if numbersFirst {
                        ZStack {
                            AccessoryWidgetBackground()
                            VStack(spacing: 0) {
                                Text(compactSteps(steps))
                                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                                Text("STEPS")
                                    .font(.system(size: 7.5, weight: .black, design: .rounded))
                                    .foregroundStyle(.green)
                                Text("\(num(moveVal)) kcal")
                                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(.orange)
                            }
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(3)
                        }
                        .widgetAccentable()
                    } else {
                        Gauge(value: share) {
                            Image(systemName: "shoeprints.fill")
                        } currentValueLabel: {
                            Text(compactSteps(steps))
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                        }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(.green)
                        .widgetAccentable()
                    }
                case .accessoryCorner:
                    ZStack {
                        AccessoryWidgetBackground()
                        if numbersFirst {
                            VStack(spacing: -1) {
                                Text(compactSteps(steps))
                                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.green)
                                Text("\(num(moveVal))c")
                                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(.orange)
                            }
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(2)
                        } else {
                            Image(systemName: "shoeprints.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.green)
                                .widgetAccentable()
                        }
                    }
                    .widgetLabel {
                        if numbersFirst {
                            Text("\(num(steps)) stp · \(num(moveVal)) kcal · \(num(exVal))m")
                        } else {
                            Gauge(value: share, in: 0...1) {
                                Text("Steps")
                            } currentValueLabel: {
                                Text(num(steps))
                            }
                            .tint(.green)
                        }
                    }
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Label("ACTIVITY", systemImage: "flame.fill")
                                .font(.system(size: 9.5, weight: .black, design: .rounded))
                                .foregroundStyle(.orange)
                            Spacer()
                            Text("\(Int((share * 100).rounded()))%")
                                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                .foregroundStyle(.green)
                        }
                        HStack(spacing: 8) {
                            Text("\(num(steps)) stp")
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                            Text("\(num(moveVal)) kcal")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(.orange)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        Text("Exercise \(num(exVal))/\(num(entry.exerciseGoal))m")
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                case .accessoryInline:
                    Label("\(num(steps)) steps · \(num(moveVal)) kcal", systemImage: "shoeprints.fill")
                @unknown default:
                    Text(num(steps))
                }
            } else {
                WatchComplicationEmptySlot(
                    family: family,
                    icon: "heart.fill",
                    tint: .green,
                    cornerLabel: "Health · Open",
                    circularShort: "Health",
                    fullMessage: "Turn on in iPhone Health"
                )
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/health"))
    }
}

// MARK: - 18. Watch Quick Passes & Loyalty Points Complication

struct WatchPassesPointsComplication: Widget {
    let kind = "WatchPassesPointsComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchPassesPointsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Passes & Points")
        .description("Loyalty points progress, gift card balances, and top customized passes right on your watch face.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchPassesPointsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var topPass: WatchPassCardPayload? {
        let list = snap.openPasses ?? []
        return list.first(where: { $0.pointsProgressFraction != nil }) ?? list.first
    }

    var body: some View {
        Group {
            if let pass = topPass {
                let tint = Color(hexString: pass.colorHex) ?? .purple
                switch family {
                case .accessoryCircular:
                    if let frac = pass.pointsProgressFraction {
                        Gauge(value: frac) {
                            Text(pass.customEmoji?.isEmpty == false ? (pass.customEmoji ?? "★") : "★")
                                .font(.system(size: 11))
                        } currentValueLabel: {
                            Text("\(Int((frac * 100).rounded()))%")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                        }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(tint)
                        .widgetAccentable()
                    } else {
                        ZStack {
                            AccessoryWidgetBackground()
                            VStack(spacing: 0) {
                                Text(pass.customEmoji?.isEmpty == false ? (pass.customEmoji ?? "🎟️") : "🎟️")
                                    .font(.system(size: 12))
                                Text(hidden ? "••••" : (pass.secondaryValue ?? pass.label))
                                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.55)
                            }
                            .padding(3)
                        }
                        .widgetAccentable()
                    }
                case .accessoryCorner:
                    ZStack {
                        AccessoryWidgetBackground()
                        if let e = pass.customEmoji, !e.isEmpty {
                            Text(e).font(.system(size: 15))
                        } else {
                            Image(systemName: pass.customIcon ?? "wallet.pass.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(tint)
                                .widgetAccentable()
                        }
                    }
                    .widgetLabel {
                        if let frac = pass.pointsProgressFraction {
                            Gauge(value: frac, in: 0...1) {
                                Text(pass.label)
                            } currentValueLabel: {
                                Text("\(Int((frac * 100).rounded()))%")
                            }
                            .tint(tint)
                        } else {
                            Text("\(pass.label) \(hidden ? "••••" : (pass.secondaryValue ?? ""))")
                        }
                    }
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            if let e = pass.customEmoji, !e.isEmpty { Text(e).font(.caption2) }
                            Text(pass.label.uppercased())
                                .font(.system(size: 9.5, weight: .black, design: .rounded))
                                .foregroundStyle(tint)
                                .lineLimit(1)
                            Spacer()
                            if let tier = pass.tierBadge, !tier.isEmpty {
                                Text(tier)
                                    .font(.system(size: 8.5, weight: .black, design: .rounded))
                                    .foregroundStyle(tint)
                            }
                        }
                        Text(hidden ? "••••" : (pass.secondaryValue ?? (pass.issuer.isEmpty ? "Pass Ready" : pass.issuer)))
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                        if let frac = pass.pointsProgressFraction, let goal = pass.pointsGoal {
                            ProgressView(value: frac)
                                .tint(tint)
                            Text("Goal \(goal.formatted()) pts · \(Int((frac * 100).rounded()))%")
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                        } else {
                            Text(pass.issuer.isEmpty ? "Tap to scan" : pass.issuer)
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                case .accessoryInline:
                    Label("\(pass.label) · \(hidden ? "••••" : (pass.secondaryValue ?? "Ready"))", systemImage: pass.customIcon ?? "wallet.pass.fill")
                @unknown default:
                    Text(pass.label)
                }
            } else {
                WatchComplicationEmptySlot(
                    family: family,
                    icon: "wallet.pass",
                    tint: .purple,
                    cornerLabel: "Pass · Add",
                    circularShort: "Pass",
                    fullMessage: "Add Pass in BUDget"
                )
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/passes"))
    }
}


