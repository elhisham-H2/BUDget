import SwiftUI
import WidgetKit

/// A short dua or prayer for the day, from the faiths turned on in BUDget.
struct DailyPrayer: Decodable, Hashable {
    var faith: String, id: String, title: String, original: String, meaning: String, source: String
    static let all: [DailyPrayer] = Bundle.main.url(forResource: "prayers", withExtension: "json").flatMap { try? JSONDecoder().decode([DailyPrayer].self, from: Data(contentsOf: $0)) } ?? []

    /// Three a day. Long ones stay in the app, where there's room for them.
    static func at(_ date: Date, faiths: [String]) -> DailyPrayer? {
        let short = all.filter { faiths.contains($0.faith) && $0.original.count < 170 && $0.meaning.count < 190 }
        guard !short.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        return short[(day * 3 + Calendar.current.component(.hour, from: date) / 8) % short.count]
    }
}

struct DailyPrayerEntry: TimelineEntry { let date: Date; let prayer: DailyPrayer? }

struct DailyPrayerProvider: TimelineProvider {
    private var faiths: [String] { UserDefaults(suiteName: BudgetSharedConstants.appGroupID)?.stringArray(forKey: "h2_widget_faiths_v1") ?? [] }
    func placeholder(in context: Context) -> DailyPrayerEntry {
        let active = faiths
        return DailyPrayerEntry(date: Date(), prayer: DailyPrayer.at(Date(), faiths: active.isEmpty ? ["islamic", "christian", "jewish"] : active))
    }
    func getSnapshot(in context: Context, completion: @escaping (DailyPrayerEntry) -> Void) {
        completion(DailyPrayerEntry(date: Date(), prayer: DailyPrayer.at(Date(), faiths: faiths.isEmpty && context.isPreview ? ["islamic", "christian", "jewish"] : faiths)))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyPrayerEntry>) -> Void) {
        let start = Calendar.current.startOfDay(for: Date())
        let dates = [Date()] + (1...9).compactMap { Calendar.current.date(byAdding: .hour, value: $0 * 8, to: start) }.filter { $0 > Date() }
        completion(Timeline(entries: dates.map { DailyPrayerEntry(date: $0, prayer: DailyPrayer.at($0, faiths: faiths)) }, policy: .atEnd))
    }
}

struct DailyPrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailyPrayerWidget", provider: DailyPrayerProvider()) { DailyPrayerWidgetView(entry: $0) }
            .configurationDisplayName("Dua & Prayer")
            .description("A short dua or prayer that changes through the day. Turn on your faith in BUDget to use it.")
            .supportedFamilies(families)
    }
    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular]
        #else
        [.systemSmall, .systemMedium, .systemLarge]
        #endif
    }
}

struct DailyPrayerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DailyPrayerEntry

    var body: some View {
        Group {
            if let prayer = entry.prayer {
                let isRTL = prayer.faith != "christian"
                VStack(alignment: .leading, spacing: 6) {
                    if !isLockScreen {
                        BuddyHeroEyebrow(title: prayer.title.uppercased(), systemImage: "hands.sparkles.fill", tint: BuddyPlace.prayer.tint)
                    } else {
                        Text(prayer.title).font(.system(size: 14, weight: .heavy, design: .rounded)).lineLimit(1)
                    }
                    if family != .systemSmall || !isRTL {
                        Text(prayer.original).font(prayer.faith == "islamic" ? .custom("AmiriQuran-Regular", size: family == .systemLarge ? 27 : 20) : .system(size: family == .systemLarge ? 27 : 19, weight: .semibold, design: isRTL ? .default : .serif)).multilineTextAlignment(isRTL ? .trailing : .leading)
                            .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading).minimumScaleFactor(0.5)
                    }
                    if !prayer.meaning.isEmpty { Text(prayer.meaning).font(.system(size: family == .systemLarge ? 17 : 13, weight: .medium)).minimumScaleFactor(0.6).opacity(0.88) }
                    Spacer(minLength: 0)
                    if family == .systemLarge || family == .systemMedium {
                        BuddyHeroPill(title: prayer.source, systemImage: "book.closed.fill")
                    }
                }
            } else {
                Label("Turn on your faith in BUDget", systemImage: "hands.sparkles.fill").font(.caption.bold())
            }
        }
        .foregroundStyle(isLockScreen ? Color.primary : .white)
        .widgetURL(URL(string: "budgetapp://tool/faith"))
        .containerBackground(for: .widget) {
            if isLockScreen {
                Color.clear
            } else {
                BuddyHeroBackdrop(place: .prayer, buddyOpacity: 0.20, orbOpacity: 0.22)
            }
        }
    }

    private var isLockScreen: Bool {
        #if os(iOS)
        family == .accessoryRectangular
        #else
        false
        #endif
    }
}
