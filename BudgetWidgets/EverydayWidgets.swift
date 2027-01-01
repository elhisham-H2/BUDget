import SwiftUI
import WidgetKit

// MARK: - To-dos, shopping & expiry

struct ListsEntry: TimelineEntry {
    struct Item: Hashable { var kind: String, title: String, date: Date? }
    let date: Date
    var items: [Item]

    static func saved() -> [Item] {
        SharedBuddy.lists.compactMap { item in
            guard let kind = item["kind"] as? String, let title = item["title"] as? String else { return nil }
            let time = item["date"] as? Double ?? 0
            return Item(kind: kind, title: title, date: time > 0 ? Date(timeIntervalSince1970: time) : nil)
        }
    }
}

struct ListsProvider: TimelineProvider {
    private static var sample: [ListsEntry.Item] {
        [.init(kind: "school", title: "Midterm", date: Date().addingTimeInterval(86_400)), .init(kind: "todo", title: "Call the dentist", date: nil), .init(kind: "expiry", title: "Milk", date: Date().addingTimeInterval(172_800)), .init(kind: "shop", title: "6", date: nil)]
    }
    func placeholder(in context: Context) -> ListsEntry { ListsEntry(date: Date(), items: Self.sample) }
    func getSnapshot(in context: Context, completion: @escaping (ListsEntry) -> Void) { completion(ListsEntry(date: Date(), items: context.isPreview ? Self.sample : ListsEntry.saved())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ListsEntry>) -> Void) {
        completion(Timeline(entries: [ListsEntry(date: Date(), items: ListsEntry.saved())], policy: .after(Date().addingTimeInterval(3 * 3_600))))
    }
}

struct ListsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ListsWidget", provider: ListsProvider()) { ListsWidgetView(entry: $0) }
            .configurationDisplayName("School & Lists")
            .description("What's due next, what expires & how much is on the shopping list.")
            #if os(iOS)
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
            #else
            .supportedFamilies([.systemSmall, .systemMedium])
            #endif
    }
}

struct ListsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ListsEntry

    private func icon(_ kind: String) -> String { switch kind { case "school": "graduationcap.fill"; case "expiry": "hourglass"; case "shop": "cart.fill"; default: "circle" } }
    private func words(_ item: ListsEntry.Item) -> String { item.kind == "shop" ? "\(item.title) to buy" : item.title }
    private func when(_ item: ListsEntry.Item) -> String? {
        item.date.map { Calendar.current.isDateInToday($0) ? "Today" : Calendar.current.isDateInTomorrow($0) ? "Tomorrow" : $0.formatted(.dateTime.weekday(.abbreviated).day()) }
    }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tool/lists"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: .plan, buddyOpacity: 0.22, orbOpacity: 0.20)
                } else {
                    Color.clear
                }
            }
    }

    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    @ViewBuilder private var content: some View {
        if entry.items.isEmpty {
            Label("All done", systemImage: "checkmark.circle.fill")
                .font(.system(size: isHome ? 18 : 14, weight: .heavy, design: .rounded))
                .foregroundStyle(isHome ? .white : .primary)
        } else if family == .systemSmall || family == .systemMedium {
            VStack(alignment: .leading, spacing: 6) {
                BuddyHeroEyebrow(title: "SCHOOL & LISTS", systemImage: "checklist", tint: BuddyPlace.plan.tint)
                ForEach(entry.items.prefix(family == .systemSmall ? 3 : 4), id: \.self) { item in
                    HStack(spacing: 8) {
                        Image(systemName: icon(item.kind))
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 16)
                            .foregroundStyle(BuddyPlace.plan.tint)
                        Text(words(item))
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if family == .systemMedium, let when = when(item) {
                            BuddyHeroPill(title: when)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
        } else if let next = entry.items.first {
            #if os(iOS)
            if family == .accessoryInline {
                Label([words(next), when(next)].compactMap { $0 }.joined(separator: ", "), systemImage: icon(next.kind))
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(entry.items.prefix(3), id: \.self) { item in
                        HStack(spacing: 4) { Image(systemName: icon(item.kind)).font(.system(size: 10, weight: .bold)); Text(words(item)).font(.system(size: 13, weight: .bold, design: .rounded)).lineLimit(1); Spacer(minLength: 0) }
                    }
                }
            }
            #endif
        }
    }
}

// MARK: - Buddy's plant

struct PlantEntry: TimelineEntry { let date: Date; let stage: Int; let wear: BuddyWear? }

struct PlantProvider: TimelineProvider {
    private var now: PlantEntry { PlantEntry(date: Date(), stage: SharedBuddy.growth, wear: SharedBuddy.weather(at: Date()) == "sun" ? .sunglasses : nil) }
    func placeholder(in context: Context) -> PlantEntry { PlantEntry(date: Date(), stage: 3, wear: nil) }
    func getSnapshot(in context: Context, completion: @escaping (PlantEntry) -> Void) { completion(context.isPreview ? placeholder(in: context) : now) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<PlantEntry>) -> Void) { completion(Timeline(entries: [now], policy: .after(Date().addingTimeInterval(4 * 3_600)))) }
}

struct BuddyPlantWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BuddyPlantWidget", provider: PlantProvider()) { PlantWidgetView(entry: $0) }
            .configurationDisplayName("Buddy's Plant")
            .description("It grows as you put money aside. No amounts are shown.")
            #if os(iOS)
            .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
            #else
            .supportedFamilies([.systemSmall])
            #endif
    }
}

struct PlantWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PlantEntry
    private var name: String { BuddyGrowth.names[min(4, max(0, entry.stage))] }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tab/budgets"))
            .containerBackground(for: .widget) {
                if family == .systemSmall {
                    BuddyHeroBackdrop(place: .grow, showBuddy: false, orbOpacity: 0.28)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder private var content: some View {
        #if os(iOS)
        if family == .accessoryCircular {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: entry.stage >= 3 ? "camera.macro" : "leaf.fill")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Buddy")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                    Text(name)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .padding(4)
            }
            .accessibilityElement(children: .combine)
        } else if family == .accessoryRectangular {
            HStack(spacing: 8) { Image(systemName: entry.stage >= 3 ? "camera.macro" : "leaf.fill").font(.system(size: 24, weight: .bold)); VStack(alignment: .leading) { Text("Buddy").font(.caption2.bold()); Text(name).font(.system(size: 17, weight: .heavy, design: .rounded)) }; Spacer(minLength: 0) }
        } else { home }
        #else
        home
        #endif
    }

    private var home: some View {
        ZStack(alignment: .bottom) {
            LivingBuddy(picture: SharedBuddy.picture, mood: entry.stage == 0 ? .asleep : entry.stage >= 3 ? .happy : .smile, isAlive: false, hasLightFace: SharedBuddy.hasLightFace, growth: entry.stage, wear: entry.wear).padding(.top, 26).padding(.bottom, 14)
            BuddyHeroPill(title: name, systemImage: "leaf.fill", tint: .green, fill: Color.black.opacity(0.48))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

// MARK: - Classes

struct ClassesEntry: TimelineEntry {
    struct Item: Hashable { var name: String, room: String, start: Date, end: Date }
    let date: Date
    /// What's on now or still to come today, or the next day that has something.
    var items: [Item]
    var hasAny = true
}

struct ClassesProvider: TimelineProvider {
    static func items(at now: Date, calendar: Calendar = .current) -> (items: [ClassesEntry.Item], hasAny: Bool) {
        let saved = SharedBuddy.classes, week = saved["week"] as? [[String: Any]] ?? []
        let from = saved["from"] as? Double ?? 0, until = saved["until"] as? Double ?? 0
        for ahead in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: ahead, to: calendar.startOfDay(for: now)) else { continue }
            if from > 0, day < calendar.startOfDay(for: Date(timeIntervalSince1970: from)) { continue }
            if until > 0, day > Date(timeIntervalSince1970: until) { break }
            let found = week.compactMap { item -> ClassesEntry.Item? in
                guard item["weekday"] as? Int == calendar.component(.weekday, from: day), let name = item["name"] as? String, let start = item["start"] as? Int, let end = item["end"] as? Int,
                      let first = calendar.date(byAdding: .minute, value: start, to: day), let last = calendar.date(byAdding: .minute, value: end, to: day), last > now else { return nil }
                return .init(name: name, room: item["room"] as? String ?? "", start: first, end: last)
            }
            if !found.isEmpty { return (found.sorted { $0.start < $1.start }, true) }
        }
        return ([], !week.isEmpty)
    }
    private var sample: ClassesEntry {
        let now = Date()
        return ClassesEntry(date: now, items: [.init(name: "Mobile Web Apps", room: "B301", start: now.addingTimeInterval(1_800), end: now.addingTimeInterval(9_000)), .init(name: "Software Engineering", room: "S424", start: now.addingTimeInterval(12_600), end: now.addingTimeInterval(21_600))])
    }
    func placeholder(in context: Context) -> ClassesEntry { sample }
    func getSnapshot(in context: Context, completion: @escaping (ClassesEntry) -> Void) {
        let now = Date(), found = Self.items(at: now)
        completion(context.isPreview ? sample : ClassesEntry(date: now, items: found.items, hasAny: found.hasAny))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ClassesEntry>) -> Void) {
        let now = Date(), today = Self.items(at: now).items
        // It moves on by itself when each class starts & ends.
        let moments = [now] + today.flatMap { [$0.start, $0.end] }.filter { $0 > now }.sorted().prefix(12)
        completion(Timeline(entries: moments.map { let found = Self.items(at: $0); return ClassesEntry(date: $0, items: found.items, hasAny: found.hasAny) }, policy: .after(Calendar.current.startOfDay(for: now).addingTimeInterval(86_460))))
    }
}

struct ClassesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ClassesWidget", provider: ClassesProvider()) { ClassesWidgetView(entry: $0) }
            .configurationDisplayName("Classes")
            .description("Your next class, the time & the room. Add your timetable in School & Lists.")
            #if os(iOS)
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline, .accessoryCircular])
            #else
            .supportedFamilies([.systemSmall, .systemMedium])
            #endif
    }
}

struct ClassesWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ClassesEntry
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }
    private func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
    private func when(_ item: ClassesEntry.Item) -> String {
        item.start <= entry.date ? "Now, until \(clock(item.end))" : Calendar.current.isDate(item.start, inSameDayAs: entry.date) ? clock(item.start) : "\(item.start.formatted(.dateTime.weekday(.abbreviated))) \(clock(item.start))"
    }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tool/lists"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: .plan, buddyOpacity: 0.22, orbOpacity: 0.20)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder private var content: some View {
        if let next = entry.items.first {
            switch family {
            #if os(iOS)
            case .accessoryInline: Label("\(when(next)) \(next.name)", systemImage: "graduationcap.fill")
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "graduationcap.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(String(next.name.prefix(6)))
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                        Text(next.start.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(4)
                }
                .accessibilityElement(children: .combine)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) { Text(next.name).font(.system(size: 15, weight: .heavy, design: .rounded)); Text(when(next)); Text(next.room) }.font(.system(size: 13, weight: .semibold, design: .rounded)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            #endif
            case .systemMedium:
                VStack(alignment: .leading, spacing: 7) {
                    BuddyHeroEyebrow(title: "TIMETABLE", systemImage: "graduationcap.fill", tint: BuddyPlace.plan.tint)
                    BuddyHeroCard(cornerRadius: 14) {
                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(entry.items.prefix(3), id: \.self) { item in
                                HStack(spacing: 10) {
                                    Capsule().fill(item == next ? BuddyPlace.plan.tint : .white.opacity(0.3)).frame(width: 4, height: 26)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.name).font(.system(size: 13, weight: .heavy, design: .rounded))
                                        Text([when(item), item.room].filter { !$0.isEmpty }.joined(separator: " · "))
                                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                                            .opacity(0.75)
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .lineLimit(1).foregroundStyle(.white)
            default:
                VStack(alignment: .leading, spacing: 5) {
                    BuddyHeroEyebrow(title: when(next).uppercased(), systemImage: "graduationcap.fill", tint: BuddyPlace.plan.tint)
                    Text(next.name).font(.system(size: 19, weight: .heavy, design: .rounded)).lineLimit(3).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    if !next.room.isEmpty {
                        BuddyHeroPill(title: next.room, systemImage: "mappin.circle.fill")
                    }
                }
                .foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else {
            Label(entry.hasAny ? "No classes" : "Add your timetable", systemImage: "graduationcap.fill").font(.system(size: isHome ? 17 : 13, weight: .heavy, design: .rounded)).foregroundStyle(isHome ? .white : .primary)
        }
    }
}

// MARK: - Activity

struct BodyEntry: TimelineEntry {
    struct Part: Hashable { var value: Double, goal: Double; var share: Double { goal > 0 ? value / goal : 0 } }
    let date: Date
    /// Move, exercise, stand & steps. `nil` until it's turned on in Health.
    var parts: [Part]?
    /// Optional water intake `[ml, goalML]`.
    var water: Part? = nil
    /// Optional sleep hours `[hours, goalHours]`.
    var sleep: Part? = nil
    var style: WidgetStudioConfig.ActivityStyle = .ringsAndNumbers
    var showWater: Bool = true
}

struct BodyProvider: AppIntentTimelineProvider {
    private static let sample = BodyEntry(
        date: Date(),
        parts: [.init(value: 320, goal: 400), .init(value: 30, goal: 30), .init(value: 6, goal: 10), .init(value: 6_240, goal: 8_000)],
        water: .init(value: 1_500, goal: 2_500),
        sleep: .init(value: 7.4, goal: 8.0),
        style: WidgetStudioConfig.load().activityStyle,
        showWater: true
    )

    static func entry(at now: Date, configuration: BodyWidgetConfigIntent = BodyWidgetConfigIntent()) -> BodyEntry {
        let studioStyle = WidgetStudioConfig.load().activityStyle
        let resolvedStyle: WidgetStudioConfig.ActivityStyle = switch configuration.style {
        case .studioDefault: studioStyle
        case .numbersFirst: .numbersFirst
        case .ringsAndNumbers: .ringsAndNumbers
        case .buddyVines: .buddyVines
        }
        guard let saved = SharedBuddy.body else {
            return BodyEntry(date: now, parts: nil, style: resolvedStyle, showWater: configuration.showWater)
        }
        let isToday = (saved["day"] as? Double).map { Calendar.current.isDate(Date(timeIntervalSince1970: $0), inSameDayAs: now) } ?? false
        let waterPair = saved["water"] as? [Double] ?? []
        let water = waterPair.isEmpty ? nil : BodyEntry.Part(value: isToday ? (waterPair.first ?? 0) : 0, goal: max(500, waterPair.last ?? 2_500))
        let sleepPair = saved["sleep"] as? [Double] ?? []
        let sleep = sleepPair.isEmpty ? nil : BodyEntry.Part(value: isToday ? (sleepPair.first ?? 0) : 0, goal: max(1, sleepPair.last ?? 8.0))
        return BodyEntry(
            date: now,
            parts: ["move", "exercise", "stand", "steps"].map { name in
                let pair = saved[name] as? [Double] ?? []
                return .init(value: isToday ? pair.first ?? 0 : 0, goal: pair.last ?? 1)
            },
            water: water,
            sleep: sleep,
            style: resolvedStyle,
            showWater: configuration.showWater
        )
    }

    func placeholder(in context: Context) -> BodyEntry { Self.sample }

    func snapshot(for configuration: BodyWidgetConfigIntent, in context: Context) async -> BodyEntry {
        context.isPreview ? Self.sample : Self.entry(at: Date(), configuration: configuration)
    }

    func timeline(for configuration: BodyWidgetConfigIntent, in context: Context) async -> Timeline<BodyEntry> {
        let now = Date(), midnight = Calendar.current.startOfDay(for: now).addingTimeInterval(86_400)
        return Timeline(
            entries: [
                Self.entry(at: now, configuration: configuration),
                Self.entry(at: midnight, configuration: configuration)
            ],
            policy: .after(midnight.addingTimeInterval(60))
        )
    }
}

struct BodyWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "BodyWidget", intent: BodyWidgetConfigIntent.self, provider: BodyProvider()) { BodyWidgetView(entry: $0) }
            .configurationDisplayName("Activity & Health Numbers")
            .description("Switch between Clear Numbers Dashboard, Rings + Numbers, or Buddy's Vines. Turn it on in Health.")
            #if os(iOS)
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
            #else
            .supportedFamilies([.systemSmall, .systemMedium])
            #endif
    }
}

struct BodyWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BodyEntry
    private var tints: [Color] { [WidgetLook.isPlainBlack || WidgetLook.isPlainWhite ? Color(red: 1, green: 0.62, blue: 0.25) : WidgetLook.glow, Color(red: 0.55, green: 0.94, blue: 0.69), Color(red: 0.66, green: 0.86, blue: 1), Color(red: 0.72, green: 0.6, blue: 1)] }
    private let names = [("Move", "kcal"), ("Exercise", "min"), ("Stand", "h"), ("Steps", "")]
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }
    private var ink: Color { WidgetLook.ink(lightCapable: true) }
    private var secondaryInk: Color { WidgetLook.secondaryInk(lightCapable: true) }
    private func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }

    var body: some View {
        content
            .privacySensitive()
            .widgetURL(URL(string: "budgetapp://tool/health"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: .grow, showBuddy: entry.style == .buddyVines, orbOpacity: 0.22, lightCapable: true)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder private var content: some View {
        if let parts = entry.parts, parts.count == 4 {
            switch family {
            #if os(iOS)
            case .accessoryInline:
                Label("\(number(parts[3].value)) steps · \(number(parts[0].value)) kcal", systemImage: "shoeprints.fill")
            case .accessoryCircular:
                if entry.style == .numbersFirst {
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 0) {
                            Text(parts[3].value >= 1000 ? String(format: "%.1fk", parts[3].value / 1000) : number(parts[3].value))
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                            Text("\(number(parts[0].value))c")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .padding(3)
                    }
                } else {
                    Gauge(value: min(1, parts[0].share)) {
                        Image(systemName: "flame.fill")
                    } currentValueLabel: {
                        Text(number(parts[0].value))
                    }
                    .gaugeStyle(.accessoryCircular)
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2.5) {
                    ForEach(0..<3, id: \.self) { index in
                        HStack(spacing: 6) {
                            Text(names[index].0)
                                .frame(width: 52, alignment: .leading)
                            Gauge(value: min(1, parts[index].share)) { EmptyView() }
                                .gaugeStyle(.accessoryLinearCapacity)
                            Text("\(number(parts[index].value))")
                                .monospacedDigit()
                                .frame(width: 34, alignment: .trailing)
                        }
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                    }
                }
            #endif
            case .systemMedium:
                if entry.style == .numbersFirst {
                    mediumNumbersDashboard(parts)
                } else {
                    HStack(spacing: 14) {
                        vines(parts)
                        BuddyHeroCard(cornerRadius: 14, lightCapable: true) {
                            VStack(alignment: .leading, spacing: (entry.showWater && entry.water != nil) ? 4 : 5) {
                                ForEach(0..<4, id: \.self) { index in
                                    HStack(spacing: 6) {
                                        Circle().fill(tints[index]).frame(width: 8, height: 8)
                                        Text(names[index].0).foregroundStyle(secondaryInk)
                                        Spacer(minLength: 0)
                                        Text([number(parts[index].value), names[index].1].filter { !$0.isEmpty }.joined(separator: " "))
                                            .fontWeight(.heavy)
                                            .monospacedDigit()
                                    }
                                }
                                if entry.showWater, let water = entry.water {
                                    HStack(spacing: 6) {
                                        Circle().fill(Color.cyan).frame(width: 8, height: 8)
                                        Text("Water").foregroundStyle(secondaryInk)
                                        Spacer(minLength: 0)
                                        Text(BudgetSharedBridge.formatWater(water.value)).fontWeight(.heavy)
                                    }
                                }
                            }
                            .font(.system(size: (entry.showWater && entry.water != nil) ? 12 : 13, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .foregroundStyle(ink)
                        }
                    }
                }
            default:
                if entry.style == .numbersFirst {
                    smallNumbersDashboard(parts)
                } else if entry.style == .ringsAndNumbers {
                    smallRingsAndNumbersView(parts)
                } else {
                    ZStack(alignment: .topTrailing) {
                        vines(parts)
                        if entry.showWater, let water = entry.water, water.value > 0 {
                            BuddyHeroPill(title: BudgetSharedBridge.formatWater(water.value, compact: true), systemImage: "drop.fill", tint: .cyan, fill: Color.black.opacity(0.45))
                        }
                    }
                }
            }
        } else {
            Label("Turn on in Health", systemImage: "heart.fill")
                .font(.system(size: isHome ? 16 : 13, weight: .heavy, design: .rounded))
                .foregroundStyle(isHome ? ink : .primary)
        }
    }

    private func smallNumbersDashboard(_ parts: [BodyEntry.Part]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                BuddyHeroEyebrow(title: "ACTIVITY", systemImage: "figure.walk", tint: tints[0])
                Spacer()
                if entry.showWater, let water = entry.water, water.value > 0 {
                    Text(BudgetSharedBridge.formatWater(water.value, compact: true))
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(.cyan)
                }
            }
            ForEach(0..<4, id: \.self) { idx in
                let part = parts[idx]
                let pct = min(1.0, max(0.0, part.share))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(names[idx].0)
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(secondaryInk)
                        Spacer(minLength: 4)
                        Text([number(part.value), names[idx].1].filter { !$0.isEmpty }.joined(separator: " "))
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ink)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(tints[idx].opacity(0.20))
                            Capsule().fill(tints[idx]).frame(width: max(4, geo.size.width * pct))
                        }
                    }
                    .frame(height: 4)
                }
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
    }

    private func smallRingsAndNumbersView(_ parts: [BodyEntry.Part]) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                vines(parts)
                    .frame(width: 68, height: 68)
                VStack(alignment: .leading, spacing: 2) {
                    Text(number(parts[3].value))
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(ink)
                        .minimumScaleFactor(0.65)
                    Text("STEPS")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .foregroundStyle(tints[3])
                    Text("\(number(parts[0].value)) kcal")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(tints[0])
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                metricChip("EX", "\(number(parts[1].value))m", tints[1])
                metricChip("STD", "\(number(parts[2].value))h", tints[2])
                if entry.showWater, let water = entry.water {
                    metricChip("H₂O", BudgetSharedBridge.formatWater(water.value, compact: true), .cyan)
                }
            }
        }
    }

    private func mediumNumbersDashboard(_ parts: [BodyEntry.Part]) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                BuddyHeroEyebrow(title: "ACTIVITY NUMBERS", systemImage: "flame.fill", tint: tints[0])
                VStack(alignment: .leading, spacing: 1) {
                    Text(number(parts[3].value))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .tracking(-0.5)
                        .monospacedDigit()
                        .foregroundStyle(ink)
                        .minimumScaleFactor(0.65)
                    Text("of \(number(parts[3].goal)) steps · \(Int((parts[3].share * 100).rounded()))%")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(tints[3])
                }
                Spacer(minLength: 0)
                if entry.showWater, let water = entry.water {
                    BuddyHeroPill(title: "Water \(BudgetSharedBridge.formatWater(water.value))", systemImage: "drop.fill", tint: .cyan, fill: Color.cyan.opacity(0.18))
                } else if let sleep = entry.sleep, sleep.value > 0 {
                    BuddyHeroPill(title: "Sleep \(sleep.value.formatted(.number.precision(.fractionLength(1))))h", systemImage: "bed.double.fill", tint: .indigo, fill: Color.indigo.opacity(0.22))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                ForEach(0..<4, id: \.self) { idx in
                    let part = parts[idx]
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 3) {
                            Circle().fill(tints[idx]).frame(width: 6, height: 6)
                            Text(names[idx].0)
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundStyle(secondaryInk)
                        }
                        Text("\(number(part.value)) \(names[idx].1)")
                            .font(.system(size: 13.5, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ink)
                            .minimumScaleFactor(0.65)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(tints[idx].opacity(0.20))
                                Capsule().fill(tints[idx]).frame(width: max(4, geo.size.width * min(1, part.share)))
                            }
                        }
                        .frame(height: 3.5)
                    }
                    .padding(7)
                    .background(WidgetLook.cardFill(lightCapable: true), in: .rect(cornerRadius: 10, style: .continuous))
                }
            }
            .frame(width: 174)
        }
        .lineLimit(1)
    }

    private func metricChip(_ label: String, _ value: String, _ tint: Color) -> some View {
        VStack(spacing: 1) {
            Text(label)
                .font(.system(size: 8.5, weight: .black, design: .rounded))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                .foregroundStyle(ink)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(WidgetLook.cardFill(lightCapable: true), in: .rect(cornerRadius: 8, style: .continuous))
    }

    private func vines(_ parts: [BodyEntry.Part]) -> some View {
        BuddyVines(parts: (0..<3).map { (tints[$0], parts[$0].share) }, picture: SharedBuddy.picture, hasLightFace: SharedBuddy.hasLightFace, isAlive: false)
            .accessibilityElement().accessibilityLabel((0..<3).map { "\(names[$0].0) \(Int(parts[$0].share * 100))%" }.joined(separator: ", "))
    }
}
