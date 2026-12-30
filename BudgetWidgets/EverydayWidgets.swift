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
