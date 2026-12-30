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
            .supportedFamilies(everydayFamilies([.systemSmall, .systemMedium], lock: [.accessoryRectangular, .accessoryInline]))
    }
}

/// Lock Screen sizes only exist on iPhone & iPad.
private func everydayFamilies(_ home: [WidgetFamily], lock: [WidgetFamily]) -> [WidgetFamily] {
    #if os(iOS)
    home + lock
    #else
    home
    #endif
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
            .containerBackground(for: .widget) { if isHome { WidgetLook.sky } else { Color.clear } }
    }

    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    @ViewBuilder private var content: some View {
        if entry.items.isEmpty {
            Label("All done", systemImage: "checkmark.circle.fill").font(.system(size: isHome ? 18 : 14, weight: .heavy, design: .rounded)).foregroundStyle(isHome ? .white : .primary)
        } else if family == .systemSmall || family == .systemMedium {
            VStack(alignment: .leading, spacing: 9) {
                ForEach(entry.items.prefix(4), id: \.self) { item in
                    HStack(spacing: 8) {
                        Image(systemName: icon(item.kind)).font(.system(size: 14, weight: .bold)).frame(width: 18).foregroundStyle(.white.opacity(0.75))
                        Text(words(item)).font(.system(size: 15, weight: .heavy, design: .rounded)).lineLimit(1)
                        Spacer(minLength: 0)
                        if family == .systemMedium, let when = when(item) { Text(when).font(.system(size: 13, weight: .bold, design: .rounded)).opacity(0.75) }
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
            .supportedFamilies(everydayFamilies([.systemSmall], lock: [.accessoryCircular, .accessoryRectangular]))
    }
}

struct PlantWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PlantEntry
    private var name: String { BuddyGrowth.names[min(4, max(0, entry.stage))] }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tab/dashboard"))
            .containerBackground(for: .widget) { if family == .systemSmall { WidgetLook.sky } else { Color.clear } }
    }

    @ViewBuilder private var content: some View {
        #if os(iOS)
        if family == .accessoryCircular {
            Gauge(value: Double(entry.stage), in: 0...4) { Image(systemName: "leaf.fill") } currentValueLabel: { Image(systemName: entry.stage >= 3 ? "camera.macro" : "leaf.fill").font(.system(size: 20, weight: .bold)) }.gaugeStyle(.accessoryCircularCapacity)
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
            Text(name).font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 3).background(.black.opacity(0.45), in: .capsule)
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
            .supportedFamilies(everydayFamilies([.systemSmall, .systemMedium], lock: [.accessoryRectangular, .accessoryInline, .accessoryCircular]))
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
        content.widgetURL(URL(string: "budgetapp://tool/lists")).containerBackground(for: .widget) { if isHome { WidgetLook.sky } else { Color.clear } }
    }

    @ViewBuilder private var content: some View {
        if let next = entry.items.first {
            switch family {
            #if os(iOS)
            case .accessoryInline: Label("\(when(next)) \(next.name)", systemImage: "graduationcap.fill")
            case .accessoryCircular: ZStack { AccessoryWidgetBackground(); VStack(spacing: 0) { Image(systemName: "graduationcap.fill").font(.system(size: 13)); Text(next.start.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())).font(.system(size: 15, weight: .heavy, design: .rounded)).minimumScaleFactor(0.6) } }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) { Text(next.name).font(.system(size: 15, weight: .heavy, design: .rounded)); Text(when(next)); Text(next.room) }.font(.system(size: 13, weight: .semibold, design: .rounded)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            #endif
            case .systemMedium:
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(entry.items.prefix(3), id: \.self) { item in
                        HStack(spacing: 12) {
                            Capsule().fill(item == next ? BuddyPlace.plan.tint : .white.opacity(0.3)).frame(width: 5)
                            VStack(alignment: .leading, spacing: 1) { Text(item.name).font(.system(size: 16, weight: .heavy, design: .rounded)); Text([when(item), item.room].filter { !$0.isEmpty }.joined(separator: " · ")).font(.system(size: 13, weight: .semibold, design: .rounded)).opacity(0.75) }
                            Spacer(minLength: 0)
                        }
                        .frame(maxHeight: 40)
                    }
                    Spacer(minLength: 0)
                }
                .lineLimit(1).foregroundStyle(.white)
            default:
                VStack(alignment: .leading, spacing: 4) {
                    Text(when(next)).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(BuddyPlace.plan.tint)
                    Text(next.name).font(.system(size: 21, weight: .heavy, design: .rounded)).lineLimit(3).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    if !next.room.isEmpty { Label(next.room, systemImage: "mappin.circle.fill").font(.system(size: 14, weight: .bold, design: .rounded)) }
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
}

struct BodyProvider: TimelineProvider {
    private static let sample = BodyEntry(
        date: Date(),
        parts: [.init(value: 320, goal: 400), .init(value: 30, goal: 30), .init(value: 6, goal: 10), .init(value: 6_240, goal: 8_000)],
        water: .init(value: 1_500, goal: 2_500)
    )
    static func entry(at now: Date) -> BodyEntry {
        guard let saved = SharedBuddy.body else { return BodyEntry(date: now, parts: nil) }
        let isToday = (saved["day"] as? Double).map { Calendar.current.isDate(Date(timeIntervalSince1970: $0), inSameDayAs: now) } ?? false
        let waterPair = saved["water"] as? [Double] ?? []
        let water = waterPair.isEmpty ? nil : BodyEntry.Part(value: isToday ? (waterPair.first ?? 0) : 0, goal: max(500, waterPair.last ?? 2_500))
        return BodyEntry(date: now, parts: ["move", "exercise", "stand", "steps"].map { name in
            let pair = saved[name] as? [Double] ?? []
            return .init(value: isToday ? pair.first ?? 0 : 0, goal: pair.last ?? 1)
        }, water: water)
    }
    func placeholder(in context: Context) -> BodyEntry { Self.sample }
    func getSnapshot(in context: Context, completion: @escaping (BodyEntry) -> Void) { completion(context.isPreview ? Self.sample : Self.entry(at: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<BodyEntry>) -> Void) {
        let now = Date(), midnight = Calendar.current.startOfDay(for: now).addingTimeInterval(86_400)
        completion(Timeline(entries: [Self.entry(at: now), Self.entry(at: midnight)], policy: .after(midnight.addingTimeInterval(60))))
    }
}

struct BodyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BodyWidget", provider: BodyProvider()) { BodyWidgetView(entry: $0) }
            .configurationDisplayName("Activity")
            .description("Buddy's vines for move, exercise & stand. Turn it on in Health. It updates when you open Health.")
            .supportedFamilies(everydayFamilies([.systemSmall, .systemMedium], lock: [.accessoryCircular, .accessoryRectangular, .accessoryInline]))
    }
}

struct BodyWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BodyEntry
    private var tints: [Color] { [WidgetLook.isPlainBlack || WidgetLook.isPlainWhite ? Color(red: 1, green: 0.62, blue: 0.25) : WidgetLook.glow, Color(red: 0.55, green: 0.94, blue: 0.69), Color(red: 0.66, green: 0.86, blue: 1), Color(red: 0.72, green: 0.6, blue: 1)] }
    private let names = [("Move", "kcal"), ("Exercise", "min"), ("Stand", "h"), ("Steps", "")]
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }
    private func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }

    var body: some View {
        content.privacySensitive().widgetURL(URL(string: "budgetapp://tool/health")).containerBackground(for: .widget) { if isHome { WidgetLook.sky } else { Color.clear } }
    }

    @ViewBuilder private var content: some View {
        if let parts = entry.parts, parts.count == 4 {
            switch family {
            #if os(iOS)
            case .accessoryInline: Label("\(number(parts[3].value)) steps", systemImage: "shoeprints.fill")
            case .accessoryCircular: Gauge(value: min(1, parts[0].share)) { Image(systemName: "flame.fill") } currentValueLabel: { Text(number(parts[0].value)) }.gaugeStyle(.accessoryCircular)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(0..<3, id: \.self) { index in
                        HStack(spacing: 6) { Text(names[index].0).frame(width: 58, alignment: .leading); Gauge(value: min(1, parts[index].share)) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity) }.font(.system(size: 12, weight: .bold, design: .rounded))
                    }
                }
            #endif
            case .systemMedium:
                HStack(spacing: 16) {
                    vines(parts)
                    VStack(alignment: .leading, spacing: entry.water == nil ? 5 : 4) {
                        ForEach(0..<4, id: \.self) { index in
                            HStack(spacing: 6) { Circle().fill(tints[index]).frame(width: 9, height: 9); Text(names[index].0).opacity(0.8); Spacer(minLength: 0); Text([number(parts[index].value), names[index].1].filter { !$0.isEmpty }.joined(separator: " ")).fontWeight(.heavy) }
                        }
                        if let water = entry.water {
                            HStack(spacing: 6) {
                                Circle().fill(Color.cyan).frame(width: 9, height: 9)
                                Text("Water").opacity(0.8)
                                Spacer(minLength: 0)
                                Text(BudgetSharedBridge.formatWater(water.value)).fontWeight(.heavy)
                            }
                        }
                    }
                    .font(.system(size: entry.water == nil ? 14 : 13, weight: .bold, design: .rounded)).lineLimit(1).foregroundStyle(.white)
                }
            default:
                ZStack(alignment: .topTrailing) {
                    vines(parts)
                    if let water = entry.water, water.value > 0 {
                        Label(BudgetSharedBridge.formatWater(water.value, compact: true), systemImage: "drop.fill")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(.cyan)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.45), in: .capsule)
                    }
                }
            }
        } else {
            Label("Turn on in Health", systemImage: "heart.fill").font(.system(size: isHome ? 16 : 13, weight: .heavy, design: .rounded)).foregroundStyle(isHome ? .white : .primary)
        }
    }

    private func vines(_ parts: [BodyEntry.Part]) -> some View {
        BuddyVines(parts: (0..<3).map { (tints[$0], parts[$0].share) }, picture: SharedBuddy.picture, hasLightFace: SharedBuddy.hasLightFace, isAlive: false)
            .accessibilityElement().accessibilityLabel((0..<3).map { "\(names[$0].0) \(Int(parts[$0].share * 100))%" }.joined(separator: ", "))
    }
}
