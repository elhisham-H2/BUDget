import AppIntents
import SwiftUI
import WidgetKit

// MARK: - 5. Watch Upcoming Bills Ring Complication

struct WatchBillsWidget: Widget {
    let kind = "WatchBillsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchBillsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Upcoming Bills Ring")
        .description("Monthly bill clearance ring, next due countdown & amount.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchBillsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var nextBill: WidgetBillSnapshot? { snap.nextUnpaidBill }
    private var totalBills: Int { max(1, snap.upcomingBills.count) }
    private var paidBills: Int { snap.upcomingBills.filter(\.isPaidThisMonth).count }
    private var unpaidCount: Int { max(0, snap.upcomingBills.count - paidBills) }
    private var paidFraction: Double { Double(paidBills) / Double(totalBills) }

    var body: some View {
        let amtText = nextBill.map { BudgetSharedBridge.formatLockScreenCurrency($0.netAmount, privacyHidden: hidden) } ?? "Paid"
        let dueRing = WatchRingMetric(
            label: "PAID",
            valueText: "\(paidBills)/\(snap.upcomingBills.count)",
            progress: snap.upcomingBills.isEmpty ? 1.0 : paidFraction,
            startColor: nextBill == nil ? .green : .orange,
            endColor: nextBill == nil ? .mint : .yellow
        )
        Group {
            switch family {
            case .accessoryCircular:
                if let nextBill {
                    WatchConcentricRingsDial(
                        metrics: [dueRing],
                        centerTitle: amtText,
                        centerSubtitle: BudgetSharedBridge.ordinalDay(nextBill.dayOfMonth).uppercased()
                    )
                } else {
                    WatchConcentricRingsDial(
                        metrics: [dueRing],
                        centerTitle: "Clear",
                        centerIcon: "checkmark.seal.fill"
                    )
                }
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: [dueRing],
                    centerIcon: nextBill?.iconName ?? "checkmark.seal.fill",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: dueRing.progress, in: 0...1) {
                        Text(nextBill.map { String($0.name.prefix(8)) } ?? "Bills")
                    } currentValueLabel: {
                        Text(nextBill != nil ? amtText : "Clear")
                    }
                    .tint(nextBill == nil ? .green : .orange)
                }
            case .accessoryRectangular:
                if let nextBill {
                    WatchRectangularDialTelemetry(
                        headerTitle: "DUE \(BudgetSharedBridge.ordinalDay(nextBill.dayOfMonth).uppercased()) · \(unpaidCount) LEFT",
                        headerTint: .orange,
                        metrics: [
                            WatchRingMetric(label: String(nextBill.name.prefix(8)), valueText: amtText, progress: max(0.15, 1.0 - Double(max(0, nextBill.daysUntilDue())) / 30.0), startColor: .orange, endColor: .red),
                            WatchRingMetric(label: "Cleared", valueText: "\(paidBills)/\(snap.upcomingBills.count)", progress: paidFraction, startColor: .green, endColor: .mint),
                            WatchRingMetric(label: "Fixed", valueText: BudgetSharedBridge.formatLockScreenCurrency(snap.planFixedBills, privacyHidden: hidden), progress: 0.65, startColor: WatchWidgetLook.fill, endColor: WatchWidgetLook.glow)
                        ],
                        centerTitle: BudgetSharedBridge.ordinalDay(nextBill.dayOfMonth)
                    )
                } else {
                    WatchRingEmptySlot(
                        family: family,
                        icon: "checkmark.seal.fill",
                        startColor: .green,
                        endColor: .mint,
                        cornerTitle: "Clear",
                        circularShort: "Paid",
                        fullTitle: "BILLS CLEAR",
                        fullSubtitle: "All bills settled this month"
                    )
                }
            case .accessoryInline:
                if let nextBill {
                    Label("\(nextBill.name) Due \(BudgetSharedBridge.ordinalDay(nextBill.dayOfMonth)) · \(amtText)", systemImage: "calendar.badge.clock")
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

// MARK: - 6. Watch Prayer Times Ring Complication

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
    let completedToday: Int
    let streak: Int
    let cycleFraction: Double
}

private struct WatchPrayerProvider: TimelineProvider {
    private static func makeEntry(at now: Date, items: [WatchPrayerItem], next: WatchPrayerItem?) -> WatchPrayerEntry {
        let defaults = UserDefaults(suiteName: BudgetSharedConstants.appGroupID)
        let progDict = defaults?.dictionary(forKey: BudgetSharedConstants.prayerProgressKey) ?? [:]
        let isToday = (progDict["day"] as? Double).map {
            Calendar.current.isDate(Date(timeIntervalSince1970: $0), inSameDayAs: now)
        } ?? false
        let done = isToday ? min(5, max(0, progDict["done"] as? Int ?? 0)) : 0
        let streak = max(0, progDict["streak"] as? Int ?? 0)
        var frac = Double(done) / 5.0
        if let next {
            let prev = items.last { $0.date <= now }
            let span = max(60, next.date.timeIntervalSince(prev?.date ?? now.addingTimeInterval(-3 * 3600)))
            frac = max(0.08, min(1.0, 1.0 - (next.date.timeIntervalSince(now) / span)))
        }
        return WatchPrayerEntry(date: now, next: next, completedToday: done, streak: streak, cycleFraction: frac)
    }

    func placeholder(in context: Context) -> WatchPrayerEntry {
        let items = WatchPrayerItem.load(now: Date(), isPreview: true)
        return Self.makeEntry(at: Date(), items: items, next: items.first { $0.date > Date() } ?? items.first)
    }

    func getSnapshot(in context: Context, completion: @escaping (WatchPrayerEntry) -> Void) {
        let now = Date()
        let items = WatchPrayerItem.load(now: now, isPreview: context.isPreview)
        completion(Self.makeEntry(at: now, items: items, next: items.first { $0.date > now }))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchPrayerEntry>) -> Void) {
        let now = Date()
        let items = WatchPrayerItem.load(now: now, isPreview: false)
        let upcoming = items.filter { $0.date > now }
        let entries = [Self.makeEntry(at: now, items: items, next: upcoming.first)]
            + upcoming.prefix(4).enumerated().map { idx, item in
                let nextAfter = upcoming.dropFirst(idx + 1).first
                return Self.makeEntry(at: item.date, items: items, next: nextAfter)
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
        .configurationDisplayName("Prayer Times Ring")
        .description("Next obligatory prayer time, interval ring, and daily prayer progress.")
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
                let outer = WatchRingMetric(
                    label: "NEXT",
                    valueText: clock(next.date),
                    progress: entry.cycleFraction,
                    startColor: .orange,
                    endColor: .yellow
                )
                let inner = WatchRingMetric(
                    label: "DAILY",
                    valueText: "\(entry.completedToday)/5",
                    progress: Double(entry.completedToday) / 5.0,
                    startColor: .mint,
                    endColor: .green
                )
                switch family {
                case .accessoryCircular:
                    WatchConcentricRingsDial(
                        metrics: [outer, inner],
                        centerTitle: clock(next.date),
                        centerSubtitle: next.name.uppercased()
                    )
                case .accessoryCorner:
                    WatchConcentricRingsDial(
                        metrics: [outer, inner],
                        centerIcon: next.icon,
                        isCornerGlyph: true
                    )
                    .padding(2)
                    .widgetLabel {
                        Gauge(value: entry.cycleFraction, in: 0...1) {
                            Text(next.name)
                        } currentValueLabel: {
                            Text(clock(next.date))
                        }
                        .tint(.orange)
                    }
                case .accessoryRectangular:
                    WatchRectangularDialTelemetry(
                        headerTitle: "NEXT · \(next.name.uppercased())",
                        headerTint: .orange,
                        metrics: [
                            WatchRingMetric(label: next.name, valueText: clock(next.date), progress: entry.cycleFraction, startColor: .orange, endColor: .yellow),
                            WatchRingMetric(label: "Prayed", valueText: "\(entry.completedToday)/5", progress: Double(entry.completedToday) / 5.0, startColor: .green, endColor: .mint),
                            WatchRingMetric(label: "Streak", valueText: "\(entry.streak)d", progress: min(1, Double(entry.streak) / 30.0), startColor: .cyan, endColor: .blue)
                        ],
                        centerIcon: next.icon
                    )
                case .accessoryInline:
                    Label("\(next.name) \(clock(next.date)) · \(entry.completedToday)/5", systemImage: next.icon)
                @unknown default:
                    Text("\(next.name) \(clock(next.date))")
                }
            } else {
                WatchRingEmptySlot(
                    family: family,
                    icon: "moon.stars.fill",
                    startColor: .orange,
                    endColor: .yellow,
                    cornerTitle: "Prayer",
                    circularShort: "Prayer",
                    fullTitle: "PRAYER TIMES",
                    fullSubtitle: "Enable Faith in BUDget"
                )
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/prayer"))
    }
}

// MARK: - 9. Watch Interactive Tasbih Counter Ring Complication

struct WatchTasbihWidget: Widget {
    let kind = "WatchTasbihWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchTasbihView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Tasbih Counter Ring")
        .description("Live Dhikr ring with +1 tap button on your Watch face or Smart Stack.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchTasbihView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var phrase: String { entry.snapshot.tasbihPhrase ?? "SubhanAllah" }
    private var count: Int { entry.snapshot.tasbihCount ?? 0 }
    private var goal: Int { max(1, entry.snapshot.tasbihGoal ?? 33) }
    private var cycleFrac: Double { Double(count % goal) / Double(goal) }
    private var totalFrac: Double { min(1.0, Double(count) / 100.0) }

    var body: some View {
        let outer = WatchRingMetric(label: "CYCLE", valueText: "\(count)", progress: cycleFrac, startColor: WatchWidgetLook.fill, endColor: WatchWidgetLook.glow)
        let inner = WatchRingMetric(label: "100", valueText: "\(count % 100)", progress: totalFrac, startColor: .mint, endColor: .cyan)

        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: [outer, inner],
                    centerTitle: "\(count)",
                    centerSubtitle: "/\(goal)"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: [outer, inner],
                    centerIcon: "hands.and.sparkles.fill",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: cycleFrac, in: 0...1) {
                        Text("Tasbih")
                    } currentValueLabel: {
                        Text("\(count)/\(goal)")
                    }
                    .tint(WatchWidgetLook.glow)
                }
            case .accessoryRectangular:
                HStack(spacing: 8) {
                    WatchConcentricRingsDial(
                        metrics: [outer, inner],
                        centerTitle: "\(count)",
                        centerSubtitle: nil
                    )
                    .frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Label("TASBIH", systemImage: "hands.and.sparkles.fill")
                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                            .foregroundStyle(WatchWidgetLook.glow)
                            .widgetAccentable()
                        Text("\(count) / \(goal)")
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                        Text(phrase)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    Button(intent: WatchIncrementTasbihIntent()) {
                        Text("+1")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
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

// MARK: - 7. Watch Planner & Reminders Ring Complication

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
        .configurationDisplayName("Reminders & Planner Ring")
        .description("Open reminders count, urgent items ring, and top task.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchPlannerView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchPlannerEntry

    private var topTask: WidgetPlannerTaskPayload? { entry.snapshot.tasks.first }
    private var open: Int { entry.snapshot.openCount }
    private var urgent: Int { entry.snapshot.urgentCount }
    private var clearFraction: Double {
        open == 0 ? 1.0 : max(0.10, 1.0 - min(1.0, Double(open) / 10.0))
    }

    var body: some View {
        let openRing = WatchRingMetric(label: "TASKS", valueText: "\(open)", progress: clearFraction, startColor: .teal, endColor: .mint)
        let urgentRing = WatchRingMetric(label: "URGENT", valueText: "\(urgent)", progress: open == 0 ? 0.04 : min(1, Double(urgent) / Double(max(1, open))), startColor: .orange, endColor: .red)

        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: [openRing, urgentRing],
                    centerTitle: "\(open)",
                    centerSubtitle: open == 1 ? "DUE" : "OPEN"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: [openRing, urgentRing],
                    centerIcon: open == 0 ? "checkmark" : "checklist",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: clearFraction, in: 0...1) {
                        Text("Tasks")
                    } currentValueLabel: {
                        Text("\(open) due")
                    }
                    .tint(.teal)
                }
            case .accessoryRectangular:
                HStack(spacing: 8) {
                    WatchConcentricRingsDial(
                        metrics: [openRing, urgentRing],
                        centerTitle: "\(open)",
                        centerSubtitle: nil
                    )
                    .frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Label("\(open) REMINDERS", systemImage: "checklist")
                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                            .foregroundStyle(.teal)
                            .widgetAccentable()
                        if let topTask {
                            Text(topTask.title)
                                .font(.system(size: 13.5, weight: .heavy, design: .rounded))
                                .lineLimit(2)
                            if let due = topTask.dueDate {
                                Text(due.formatted(date: .omitted, time: .shortened))
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text("All Caught Up!")
                                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                                .foregroundStyle(.green)
                        }
                    }
                    Spacer(minLength: 0)
                }
            case .accessoryInline:
                if let topTask {
                    Label("\(open) due · \(topTask.title)", systemImage: "checklist")
                } else {
                    Label("All tasks clear", systemImage: "checkmark.circle.fill")
                }
            @unknown default:
                Text("\(open)")
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/planner"))
    }
}

// MARK: - 8. Watch Configurable World Clock & Live Timer Ring Complication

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
        .configurationDisplayName("World Clock & Timer Ring")
        .description("World city dial & live timer progress ring on Apple Watch.")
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

    private var dayFractionInCity: Double {
        var cal = Calendar.current
        cal.timeZone = TimeZone(identifier: city.identifier) ?? .current
        let h = Double(cal.component(.hour, from: entry.date))
        let m = Double(cal.component(.minute, from: entry.date))
        return max(0.05, min(1.0, (h * 60 + m) / (24 * 60)))
    }

    private var activeEndDate: Date? {
        guard let t = entry.snapshot.activeTimer, t.isRunning, let end = t.endDate, end > entry.date else { return nil }
        return end
    }

    var body: some View {
        let ringMetric = WatchRingMetric(
            label: BudgetSharedBridge.shortCityCode(city.name),
            valueText: cityClock(entry.date),
            progress: activeEndDate != nil ? 0.65 : dayFractionInCity,
            startColor: activeEndDate != nil ? .green : .orange,
            endColor: activeEndDate != nil ? .mint : .yellow
        )

        Group {
            switch family {
            case .accessoryCircular:
                if let activeEndDate {
                    WatchConcentricRingsDial(
                        metrics: [ringMetric],
                        centerTitle: nil,
                        centerSubtitle: nil,
                        centerIcon: nil
                    )
                    .overlay {
                        VStack(spacing: -1) {
                            Image(systemName: "timer")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.green)
                            Text(timerInterval: entry.date...activeEndDate, countsDown: true)
                                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .minimumScaleFactor(0.55)
                        }
                        .padding(6)
                    }
                } else {
                    WatchConcentricRingsDial(
                        metrics: [ringMetric],
                        centerTitle: cityClock(entry.date),
                        centerSubtitle: BudgetSharedBridge.shortCityCode(city.name)
                    )
                }
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: [ringMetric],
                    centerIcon: activeEndDate != nil ? "timer" : "globe",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    if let activeEndDate {
                        Text(timerInterval: entry.date...activeEndDate, countsDown: true)
                    } else {
                        Gauge(value: dayFractionInCity, in: 0...1) {
                            Text(BudgetSharedBridge.shortCityCode(city.name))
                        } currentValueLabel: {
                            Text(cityClock(entry.date))
                        }
                        .tint(.orange)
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

// MARK: - 10. Watch Configurable Weather Ring Complication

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
        .configurationDisplayName("Weather Ring")
        .description("Live temperature range ring, feels like & forecast on Apple Watch.")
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
                let rangeSpan = max(1, high - low)
                let tempFrac = min(1, max(0.08, (temp - low) / rangeSpan))
                let thermalRing = WatchRingMetric(
                    label: BudgetSharedBridge.shortCityCode(entry.placeName),
                    valueText: deg(temp),
                    progress: tempFrac,
                    startColor: .cyan,
                    endColor: .yellow
                )
                switch family {
                case .accessoryCircular:
                    WatchConcentricRingsDial(
                        metrics: [thermalRing],
                        centerTitle: deg(temp),
                        centerSubtitle: BudgetSharedBridge.shortCityCode(entry.placeName)
                    )
                case .accessoryCorner:
                    WatchConcentricRingsDial(
                        metrics: [thermalRing],
                        centerIcon: symIcon,
                        isCornerGlyph: true
                    )
                    .padding(2)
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
                    WatchRectangularDialTelemetry(
                        headerTitle: entry.placeName.uppercased(),
                        headerTint: .cyan,
                        metrics: [
                            WatchRingMetric(label: "Now", valueText: deg(temp), progress: tempFrac, startColor: .cyan, endColor: .blue),
                            WatchRingMetric(label: "Feels", valueText: deg(feels), progress: min(1, max(0.08, (feels - low) / rangeSpan)), startColor: .mint, endColor: .teal),
                            WatchRingMetric(label: "Range", valueText: "\(deg(low))/\(deg(high))", progress: 0.72, startColor: .orange, endColor: .yellow)
                        ],
                        centerTitle: deg(temp),
                        centerIcon: symIcon
                    )
                case .accessoryInline:
                    Label("\(BudgetSharedBridge.shortCityCode(entry.placeName)) \(deg(temp)) · Feels \(deg(feels))", systemImage: symIcon)
                @unknown default:
                    Text(deg(temp))
                }
            } else {
                WatchRingEmptySlot(
                    family: family,
                    icon: "cloud.sun.fill",
                    startColor: .cyan,
                    endColor: .blue,
                    cornerTitle: "Weather",
                    circularShort: "Sky",
                    fullTitle: "WEATHER",
                    fullSubtitle: "Open Weather in BUDget"
                )
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/weather"))
    }
}

// MARK: - 11. Watch Savings Goals Ring Complication (with Bud `¢`)

struct WatchSavingsGoalsWidget: Widget {
    let kind = "WatchSavingsGoalsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchSavingsGoalsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Savings Goals Rings & Bud")
        .description("Bud cheers your top savings goals with multi-ring progress on Apple Watch.")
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
                let goalMetrics: [WatchRingMetric] = {
                    let palette: [(Color, Color)] = [(.mint, .green), (.cyan, .blue), (.orange, .yellow)]
                    return snap.savingsGoals.prefix(3).enumerated().map { idx, g in
                        let pair = palette[idx % palette.count]
                        return WatchRingMetric(
                            id: g.id.uuidString,
                            label: String(g.name.prefix(6)).uppercased(),
                            valueText: "\(Int(g.progress * 100))%",
                            progress: g.progress,
                            startColor: pair.0,
                            endColor: pair.1
                        )
                    }
                }()
                switch family {
                case .accessoryCircular:
                    WatchConcentricRingsDial(
                        metrics: goalMetrics,
                        centerTitle: savedText,
                        centerSubtitle: "\(pct)%"
                    )
                case .accessoryCorner:
                    WatchConcentricRingsDial(
                        metrics: goalMetrics,
                        centerIcon: goal.iconName,
                        isCornerGlyph: true
                    )
                    .padding(2)
                    .widgetLabel {
                        Gauge(value: goal.progress, in: 0...1) {
                            Text(String(goal.name.prefix(8)))
                        } currentValueLabel: {
                            Text("\(pct)%")
                        }
                        .tint(.mint)
                    }
                case .accessoryRectangular:
                    if snap.savingsGoals.count >= 2 {
                        WatchRectangularTripleRings(
                            headerTitle: "SAVINGS GOALS",
                            headerIcon: "star.fill",
                            headerTint: .mint,
                            badgeText: savedText,
                            metrics: goalMetrics
                        )
                    } else {
                        WatchRectangularDialTelemetry(
                            headerTitle: goal.name.uppercased(),
                            headerTint: .mint,
                            metrics: [
                                WatchRingMetric(label: "Saved", valueText: savedText, progress: goal.progress, startColor: .mint, endColor: .green),
                                WatchRingMetric(label: "Target", valueText: BudgetSharedBridge.formatLockScreenCurrency(goal.targetAmount, privacyHidden: hidden), progress: 1.0, startColor: .cyan, endColor: .blue)
                            ],
                            centerTitle: "\(pct)%"
                        )
                    }
                case .accessoryInline:
                    Label("\(goal.name) \(pct)% (\(savedText))", systemImage: goal.iconName)
                @unknown default:
                    Text("\(pct)%")
                }
            } else {
                WatchRingEmptySlot(
                    family: family,
                    icon: "star.fill",
                    startColor: .mint,
                    endColor: .green,
                    cornerTitle: "Goals",
                    circularShort: "Goal",
                    fullTitle: "SAVINGS GOALS",
                    fullSubtitle: "Add a goal in BUDget"
                )
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/goals"))
    }
}

// MARK: - 12. Watch 7-Day Spending Pulse Ring Complication

struct WatchSpendingPulseWidget: Widget {
    let kind = "WatchSpendingPulseWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchSpendingPulseView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("7-Day Spending Pulse Ring")
        .description("Today's spend ring vs safe limit plus 7-day bar pulse on Smart Stack.")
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
        let ratio = min(1.0, max(0.05, today / max(1, safe)))
        let pulseRing = WatchRingMetric(
            label: "TODAY",
            valueText: todayCompact,
            progress: ratio,
            startColor: overPace ? .orange : .green,
            endColor: overPace ? .red : .mint
        )
        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: [pulseRing],
                    centerTitle: todayCompact,
                    centerSubtitle: "TODAY"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: [pulseRing],
                    centerIcon: "waveform.path.ecg",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: ratio, in: 0...1) {
                        Text("Today")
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
                                let r = min(1, max(0.15, pt.amount / maxSpend))
                                RoundedRectangle(cornerRadius: 2, style: .continuous)
                                    .fill(idx == points.count - 1 ? (overPace ? Color.orange : Color.green) : Color.white.opacity(0.45))
                                    .frame(width: 5, height: max(4, 20 * r))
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

// MARK: - 13. Watch Subscriptions Radar Ring Complication

struct WatchSubscriptionsComplication: Widget {
    let kind = "WatchSubscriptionsComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchSubscriptionsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Subscription Radar Ring")
        .description("Monthly recurring burn ring, alerts, and ending trials on your wrist.")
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
        let ratio = min(1, max(0.08, monthly / max(1, snap.planTotalIncome > 0 ? snap.planTotalIncome * 0.15 : 250)))
        let subRing = WatchRingMetric(label: "SUBS", valueText: compactAmt, progress: ratio, startColor: .purple, endColor: .pink)

        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: [subRing],
                    centerTitle: compactAmt,
                    centerSubtitle: "\(count) SUB"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: [subRing],
                    centerIcon: "dot.radiowaves.left.and.right",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: ratio, in: 0...1) {
                        Text("\(count) Subs")
                    } currentValueLabel: {
                        Text(compactAmt)
                    }
                    .tint(.purple)
                }
            case .accessoryRectangular:
                WatchRectangularDialTelemetry(
                    headerTitle: "SUBSCRIPTIONS (\(count))",
                    headerTint: .purple,
                    metrics: [
                        WatchRingMetric(label: "Monthly", valueText: "\(compactAmt)/m", progress: ratio, startColor: .purple, endColor: .pink),
                        WatchRingMetric(label: "Count", valueText: "\(count) active", progress: min(1, Double(count) / 12.0), startColor: .cyan, endColor: .blue),
                        WatchRingMetric(label: "Annual", valueText: BudgetSharedBridge.formatLockScreenCurrency(monthly * 12, privacyHidden: hidden), progress: ratio, startColor: .orange, endColor: .yellow)
                    ],
                    centerTitle: "\(count)"
                )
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

// MARK: - 14. Watch Best Card Perks Ring Complication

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
        .configurationDisplayName("Best Card to Swipe Ring")
        .description("Top cashback/points card ring before you tap at checkout.")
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
                let perkRing = WatchRingMetric(
                    label: entry.category.rawValue.uppercased(),
                    valueText: pct,
                    progress: min(1.0, max(0.15, pick.cashbackPercent / 5.0)),
                    startColor: tint,
                    endColor: .yellow
                )
                switch family {
                case .accessoryCircular:
                    WatchConcentricRingsDial(
                        metrics: [perkRing],
                        centerTitle: pct,
                        centerSubtitle: pick.last4.isEmpty ? "PERK" : "•\(pick.last4)"
                    )
                case .accessoryCorner:
                    WatchConcentricRingsDial(
                        metrics: [perkRing],
                        centerIcon: pick.customIcon ?? "creditcard.fill",
                        isCornerGlyph: true
                    )
                    .padding(2)
                    .widgetLabel {
                        Gauge(value: perkRing.progress, in: 0...1) {
                            Text(String(pick.cardName.prefix(8)))
                        } currentValueLabel: {
                            Text(pct)
                        }
                        .tint(tint)
                    }
                case .accessoryRectangular:
                    WatchRectangularDialTelemetry(
                        headerTitle: "BEST · \(entry.category.rawValue.uppercased())",
                        headerTint: tint,
                        metrics: [
                            WatchRingMetric(label: String(pick.cardName.prefix(10)), valueText: pct, progress: perkRing.progress, startColor: tint, endColor: .yellow),
                            WatchRingMetric(label: "Card", valueText: pick.last4.isEmpty ? "Tap" : "••\(pick.last4)", progress: 0.7, startColor: .cyan, endColor: .blue)
                        ],
                        centerTitle: pct
                    )
                case .accessoryInline:
                    Label("\(pick.cardName) (\(pct))", systemImage: pick.customIcon ?? "creditcard.fill")
                @unknown default:
                    Text(pct)
                }
            } else {
                WatchRingEmptySlot(
                    family: family,
                    icon: "creditcard",
                    startColor: .purple,
                    endColor: .cyan,
                    cornerTitle: "Perks",
                    circularShort: "Card",
                    fullTitle: "CARD PERKS",
                    fullSubtitle: "Add Card in BUDget"
                )
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/cards"))
    }
}

// MARK: - 15. Watch Quick FX Rate Ring Complication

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
        .configurationDisplayName("Live Currency FX Ring")
        .description("Live cached currency exchange pair dial right on your Apple Watch face.")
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
        unitRate >= 10 ? String(format: "%.1f", unitRate) : String(format: "%.3f", unitRate)
    }

    var body: some View {
        let fxRing = WatchRingMetric(
            label: "\(entry.base.rawValue)→\(entry.target.rawValue)",
            valueText: rateText,
            progress: min(1.0, max(0.25, unitRate.truncatingRemainder(dividingBy: 1.0) == 0 ? 0.75 : unitRate.truncatingRemainder(dividingBy: 1.0))),
            startColor: .green,
            endColor: .mint
        )
        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: [fxRing],
                    centerTitle: rateText,
                    centerSubtitle: "\(entry.base.rawValue)→\(entry.target.rawValue)"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: [fxRing],
                    centerIcon: "dollarsign.arrow.circlepath",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: fxRing.progress, in: 0...1) {
                        Text("\(entry.base.rawValue)→\(entry.target.rawValue)")
                    } currentValueLabel: {
                        Text(rateText)
                    }
                    .tint(.green)
                }
            case .accessoryRectangular:
                WatchRectangularDialTelemetry(
                    headerTitle: "\(entry.base.rawValue) → \(entry.target.rawValue) FX",
                    headerTint: .green,
                    metrics: [
                        WatchRingMetric(label: "1 \(entry.base.rawValue)", valueText: "\(rateText) \(entry.target.rawValue)", progress: 0.78, startColor: .green, endColor: .mint),
                        WatchRingMetric(label: "100 \(entry.base.rawValue)", valueText: String(format: "%.1f", unitRate * 100), progress: 0.55, startColor: .cyan, endColor: .blue)
                    ],
                    centerTitle: rateText
                )
            case .accessoryInline:
                Label("1 \(entry.base.rawValue) = \(rateText) \(entry.target.rawValue)", systemImage: "dollarsign.arrow.circlepath")
            @unknown default:
                Text(rateText)
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/fx"))
    }
}

// MARK: - 16. Watch No-Spend Streak & Badges Ring Complication

struct WatchStreakComplication: Widget {
    let kind = "WatchStreakComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchStreakView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Streaks & Badges Rings")
        .description("Zero-spend day streak, monthly quiet days & unlocked badges rings.")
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
        let metrics: [WatchRingMetric] = [
            WatchRingMetric(label: "STREAK", valueText: "\(streak)d", progress: min(1, Double(streak) / 14.0), startColor: .orange, endColor: .yellow),
            WatchRingMetric(label: "QUIET", valueText: "\(quiet)d", progress: min(1, Double(quiet) / 15.0), startColor: .mint, endColor: .green),
            WatchRingMetric(label: "BADGES", valueText: "\(earned)/\(total)", progress: Double(earned) / Double(total), startColor: .purple, endColor: .pink)
        ]

        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: metrics,
                    centerTitle: "\(streak)d",
                    centerSubtitle: "STREAK"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: metrics,
                    centerIcon: "flame.fill",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: Double(earned) / Double(total), in: 0...1) {
                        Text("Streak")
                    } currentValueLabel: {
                        Text("\(streak)d")
                    }
                    .tint(.orange)
                }
            case .accessoryRectangular:
                WatchRectangularTripleRings(
                    headerTitle: "STREAKS & BADGES",
                    headerIcon: "flame.fill",
                    headerTint: .orange,
                    badgeText: "\(streak)d run",
                    metrics: metrics
                )
            case .accessoryInline:
                Label("\(streak)d streak · \(earned)/\(total) badges", systemImage: "flame.fill")
            @unknown default:
                Text("\(streak)d")
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/streak"))
    }
}

// MARK: - 17. Watch Health Steps, Move & Exercise Concentric Rings Complication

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
        .configurationDisplayName("Steps, Move & Exercise Rings")
        .description("3-ring Activity dial (Steps, Move kcal, Exercise min) with crisp numbers — distinct from Battery.")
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
                let stepsShare = min(1.0, max(0.0, steps / max(1, entry.stepsGoal)))
                let moveVal = entry.move ?? 0
                let moveShare = min(1.0, max(0.0, moveVal / max(1, entry.moveGoal)))
                let exVal = entry.exercise ?? 0
                let exShare = min(1.0, max(0.0, exVal / max(1, entry.exerciseGoal)))

                // Triple concentric rings: Steps (Cyan->Mint) · Move (Crimson->Orange) · Exercise (Lime->Emerald)
                let activityRings: [WatchRingMetric] = [
                    WatchRingMetric(
                        label: "STEPS",
                        valueText: compactSteps(steps),
                        progress: stepsShare,
                        startColor: .cyan,
                        endColor: .mint,
                        icon: "shoeprints.fill"
                    ),
                    WatchRingMetric(
                        label: "MOVE",
                        valueText: num(moveVal),
                        progress: moveShare,
                        startColor: Color(red: 1.0, green: 0.22, blue: 0.38),
                        endColor: .orange,
                        icon: "flame.fill"
                    ),
                    WatchRingMetric(
                        label: "EXER",
                        valueText: "\(num(exVal))m",
                        progress: exShare,
                        startColor: Color(red: 0.65, green: 1.0, blue: 0.15),
                        endColor: .green,
                        icon: "figure.run"
                    )
                ]

                switch family {
                case .accessoryCircular:
                    WatchConcentricRingsDial(
                        metrics: activityRings,
                        centerTitle: compactSteps(steps),
                        centerSubtitle: nil,
                        centerIcon: "shoeprints.fill"
                    )
                case .accessoryCorner:
                    WatchConcentricRingsDial(
                        metrics: activityRings,
                        centerIcon: "shoeprints.fill",
                        isCornerGlyph: true
                    )
                    .padding(2)
                    .widgetLabel {
                        Gauge(value: stepsShare, in: 0...1) {
                            Text("Steps")
                        } currentValueLabel: {
                            Text(compactSteps(steps))
                        }
                        .tint(.cyan)
                    }
                case .accessoryRectangular:
                    WatchRectangularTripleRings(
                        headerTitle: "ACTIVITY RINGS",
                        headerIcon: "shoeprints.fill",
                        headerTint: .cyan,
                        badgeText: "\(Int((stepsShare * 100).rounded()))%",
                        metrics: activityRings
                    )
                case .accessoryInline:
                    Label("\(compactSteps(steps)) stp · \(num(moveVal)) kcal · \(num(exVal))m", systemImage: "shoeprints.fill")
                @unknown default:
                    Text(num(steps))
                }
            } else {
                WatchRingEmptySlot(
                    family: family,
                    icon: "shoeprints.fill",
                    startColor: .cyan,
                    endColor: .mint,
                    cornerTitle: "Health",
                    circularShort: "Steps",
                    fullTitle: "HEALTH RINGS",
                    fullSubtitle: "Turn on Health in BUDget"
                )
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/health"))
    }
}

// MARK: - 18. Watch Quick Passes & Loyalty Points Ring Complication

struct WatchPassesPointsComplication: Widget {
    let kind = "WatchPassesPointsComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchPassesPointsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Passes & Points Ring")
        .description("Loyalty points ring, gift card balance & pinned passes on your watch face.")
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
                let frac = pass.pointsProgressFraction ?? 0.65
                let passRing = WatchRingMetric(
                    label: String(pass.label.prefix(8)).uppercased(),
                    valueText: hidden ? "•••" : (pass.secondaryValue ?? pass.label),
                    progress: frac,
                    startColor: tint,
                    endColor: .cyan
                )
                switch family {
                case .accessoryCircular:
                    WatchConcentricRingsDial(
                        metrics: [passRing],
                        centerTitle: pass.pointsProgressFraction != nil ? "\(Int((frac * 100).rounded()))%" : (hidden ? "•••" : (pass.secondaryValue ?? "Pass")),
                        centerSubtitle: String(pass.label.prefix(6)).uppercased()
                    )
                case .accessoryCorner:
                    WatchConcentricRingsDial(
                        metrics: [passRing],
                        centerIcon: pass.customIcon ?? "wallet.pass.fill",
                        isCornerGlyph: true
                    )
                    .padding(2)
                    .widgetLabel {
                        Gauge(value: frac, in: 0...1) {
                            Text(String(pass.label.prefix(8)))
                        } currentValueLabel: {
                            Text(pass.pointsProgressFraction != nil ? "\(Int((frac * 100).rounded()))%" : (hidden ? "•••" : (pass.secondaryValue ?? "Ready")))
                        }
                        .tint(tint)
                    }
                case .accessoryRectangular:
                    WatchRectangularDialTelemetry(
                        headerTitle: pass.label.uppercased(),
                        headerTint: tint,
                        metrics: [
                            WatchRingMetric(label: "Value", valueText: hidden ? "••••" : (pass.secondaryValue ?? "Ready"), progress: frac, startColor: tint, endColor: .cyan),
                            WatchRingMetric(label: "Cards", valueText: "\((snap.openPasses ?? []).count) pinned", progress: min(1, Double((snap.openPasses ?? []).count) / 6.0), startColor: .mint, endColor: .green)
                        ],
                        centerTitle: pass.pointsProgressFraction != nil ? "\(Int((frac * 100).rounded()))%" : "★"
                    )
                case .accessoryInline:
                    Label("\(pass.label) · \(hidden ? "••••" : (pass.secondaryValue ?? "Ready"))", systemImage: pass.customIcon ?? "wallet.pass.fill")
                @unknown default:
                    Text(pass.label)
                }
            } else {
                WatchRingEmptySlot(
                    family: family,
                    icon: "wallet.pass.fill",
                    startColor: .purple,
                    endColor: .cyan,
                    cornerTitle: "Passes",
                    circularShort: "Pass",
                    fullTitle: "PASSES & POINTS",
                    fullSubtitle: "Pin a pass in BUDget"
                )
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/passes"))
    }
}

// MARK: - 19. Watch Smart Stack Quick Register & Pass Complication

struct WatchSmartStackRegisterWidget: Widget {
    let kind = "WatchSmartStackRegisterWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchSmartStackRegisterView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Smart Stack Register")
        .description("Safe-to-spend, pinned loyalty pass & next bill in your Watch Smart Stack.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

private struct WatchSmartStackRegisterView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var topPass: WatchPassCardPayload? { snap.openPasses?.first }
    private var nextBill: WidgetBillSnapshot? {
        snap.upcomingBills.filter { !$0.isPaidThisMonth }.sorted { $0.dayOfMonth < $1.dayOfMonth }.first
    }

    var body: some View {
        let safeText = BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: hidden, compact: true)
        Group {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Label("REGISTER", systemImage: "creditcard.and.123")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(.cyan)
                        Spacer()
                        Text(safeText + "/d")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(snap.safeToSpendToday >= 0 ? .green : .orange)
                    }
                    if let pass = topPass {
                        Text("\(pass.customEmoji ?? "🎟️") \(pass.label)\(pass.secondaryValue.map { hidden ? "" : " · \($0)" } ?? "")")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .lineLimit(1)
                    } else {
                        Text("Tap to open Watch Passes")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    if let bill = nextBill {
                        Text("Next: \(bill.name) in \(max(0, bill.daysUntilDue()))d")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            case .accessoryCircular:
                VStack(spacing: 1) {
                    Image(systemName: "creditcard.and.123")
                        .font(.caption2.bold())
                        .foregroundStyle(.cyan)
                    Text(safeText)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                }
            default:
                Label("Safe \(safeText)/d\(topPass.map { " · \($0.label)" } ?? "")", systemImage: "creditcard.and.123")
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/passes"))
    }
}
