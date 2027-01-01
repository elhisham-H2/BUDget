import SwiftUI
import WidgetKit

/// The one thing that matters at a given time, so a widget can change through the day without the app.
struct BuddyNow {
    var place: BuddyPlace
    var title: String
    var note: String
    var wear: BuddyWear?

    /// The money scene in the weather outside, the same as on Home.
    private static func money(_ title: String, _ note: String, _ date: Date) -> BuddyNow {
        switch SharedBuddy.weather(at: date) {
        case "rain": BuddyNow(place: .rain, title: title, note: note)
        case "snow": BuddyNow(place: .snow, title: title, note: note, wear: .chilly)
        case "cold": BuddyNow(place: .money, title: title, note: note, wear: .chilly)
        case "sun": BuddyNow(place: .money, title: title, note: note, wear: .sunglasses)
        default: BuddyNow(place: .money, title: title, note: note)
        }
    }

    private static var prayers: [(name: String, date: Date)] {
        let saved = UserDefaults(suiteName: BudgetSharedConstants.appGroupID)?.array(forKey: BudgetSharedConstants.prayerTimesKey) as? [[String: Any]] ?? []
        return saved.compactMap { item in
            guard let name = item["name"] as? String, let time = item["time"] as? Double else { return nil }
            return (name, Date(timeIntervalSince1970: time))
        }
    }
    private static func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    static func at(_ date: Date, _ snap: WidgetBudgetSnapshot, hidden: Bool, calendar: Calendar = .current) -> BuddyNow {
        if let event = SharedBuddy.event, date < event.start, date >= event.leave.addingTimeInterval(-90 * 60) {
            guard event.drives else { return BuddyNow(place: .travel, title: event.title, note: clock(event.start)) }
            return BuddyNow(place: .travel, title: date >= event.leave.addingTimeInterval(-5 * 60) ? "Leave now" : "Leave at \(clock(event.leave))", note: "\(event.title), \(clock(event.start))")
        }
        if let prayer = prayers.first(where: { $0.date > date }), prayer.date.timeIntervalSince(date) <= 45 * 60 {
            return BuddyNow(place: .prayer, title: prayer.name, note: clock(prayer.date))
        }
        let hour = calendar.component(.hour, from: date)
        if hour >= 22 || hour < 4 {
            return BuddyNow(place: .night, title: "Good night", note: "\(BudgetSharedBridge.formatCurrency(snap.todaySpend, privacyHidden: hidden)) spent today")
        }
        if let bill = snap.nextUnpaidBill, (0...1).contains(bill.dayOfMonth - calendar.component(.day, from: date)) {
            let isToday = bill.dayOfMonth == calendar.component(.day, from: date)
            return BuddyNow(place: .bill, title: bill.name, note: "\(BudgetSharedBridge.formatCurrency(bill.netAmount, privacyHidden: hidden)) \(isToday ? "today" : "tomorrow")")
        }
        if snap.safeToSpendToday > 0 {
            return money(BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: hidden), "to spend today", date)
        }
        return BuddyNow(place: snap.overallProgress >= 1 ? .slow : .money, title: BudgetSharedBridge.formatCurrency(snap.netBalance, privacyHidden: hidden), note: "Money left")
    }

    /// When the widget should change next.
    static func changes(from now: Date, calendar: Calendar = .current) -> [Date] {
        var dates: [Date] = []
        if let event = SharedBuddy.event { dates += [event.leave.addingTimeInterval(-90 * 60), event.leave.addingTimeInterval(-5 * 60), event.start] }
        for prayer in prayers.filter({ $0.date > now }).prefix(6) { dates += [prayer.date.addingTimeInterval(-45 * 60), prayer.date] }
        for hour in [0, 4, 22] { if let date = calendar.nextDate(after: now, matching: DateComponents(hour: hour, minute: 0), matchingPolicy: .nextTime) { dates.append(date) } }
        return dates.filter { $0 > now && $0 < now.addingTimeInterval(24 * 3_600) }.sorted()
    }
}

extension WidgetLook {
    private static var hex: String { BudgetSharedBridge.accentHexes().fill.uppercased() }
    static var isPlainBlack: Bool { hex == "52525B" }
    /// One step away from Royal Purple, so a widget can tell them apart.
    static var isBlackPurple: Bool { hex == "7C3AEE" }
    static var isPlainWhite: Bool { hex == "27272A" }
    static var studio: WidgetStudioConfig { WidgetStudioConfig.load() }
    static var isLightThemeConfigured: Bool {
        studio.surfaceTheme == .appleCleanLight || studio.surfaceTheme == .warmPaper
    }
    static func ink(lightCapable: Bool = false) -> Color {
        (lightCapable && isLightThemeConfigured) ? Color(red: 0.08, green: 0.09, blue: 0.13) : .white
    }
    static func secondaryInk(lightCapable: Bool = false) -> Color {
        (lightCapable && isLightThemeConfigured) ? Color(red: 0.28, green: 0.30, blue: 0.36) : .white.opacity(0.72)
    }
    static func cardFill(lightCapable: Bool = false) -> Color {
        (lightCapable && isLightThemeConfigured) ? Color.black.opacity(0.055) : Color.white.opacity(0.085)
    }
    static func cardStroke(lightCapable: Bool = false) -> Color {
        (lightCapable && isLightThemeConfigured) ? Color.black.opacity(0.10) : Color.white.opacity(0.11)
    }
    static var obsidianBase: Color {
        switch studio.surfaceTheme {
        case .pureOLED: return .black
        case .royalVelvet: return Color(red: 0.08, green: 0.04, blue: 0.15)
        case .obsidianGlass: return Color(red: 0.05, green: 0.06, blue: 0.08)
        case .auroraGlow: return Color(red: 0.04, green: 0.07, blue: 0.11)
        case .appleCleanLight: return Color(red: 0.11, green: 0.14, blue: 0.20)
        case .warmPaper: return Color(red: 0.14, green: 0.12, blue: 0.11)
        case .followApp: return isPlainWhite ? Color(white: 0.11) : .black
        }
    }
    static var obsidianSurface: Color { isPlainWhite ? Color.white.opacity(0.10) : Color.white.opacity(0.08) }
    static var obsidianBorder: Color { Color.white.opacity(isPlainBlack ? 0.12 : 0.10) }

    @ViewBuilder
    static func lightCapableSky() -> some View {
        switch studio.surfaceTheme {
        case .appleCleanLight:
            LinearGradient(
                colors: [Color(red: 0.96, green: 0.97, blue: 0.99), Color(red: 0.91, green: 0.93, blue: 0.97)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .warmPaper:
            LinearGradient(
                colors: [Color(red: 0.98, green: 0.96, blue: 0.92), Color(red: 0.94, green: 0.91, blue: 0.85)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        default:
            sky
        }
    }

    /// True H² Obsidian backdrop with subtle accent ambient glow across all widgets.
    @ViewBuilder
    static var sky: some View {
        let showGlow = studio.showBorderGlow && studio.surfaceTheme != .pureOLED
        ZStack {
            obsidianBase
            if showGlow {
                if studio.surfaceTheme == .auroraGlow {
                    RadialGradient(
                        colors: [Color.cyan.opacity(0.28), Color.purple.opacity(0.16), .clear],
                        center: .topLeading,
                        startRadius: 8,
                        endRadius: 230
                    )
                    RadialGradient(
                        colors: [Color.mint.opacity(0.20), .clear],
                        center: .bottomTrailing,
                        startRadius: 10,
                        endRadius: 190
                    )
                } else {
                    RadialGradient(
                        colors: [
                            glow.opacity(isPlainBlack ? 0.08 : isPlainWhite ? 0.12 : 0.24),
                            fill.opacity(isPlainBlack ? 0.03 : 0.10),
                            .clear
                        ],
                        center: .topLeading,
                        startRadius: 6,
                        endRadius: 230
                    )
                    RadialGradient(
                        colors: [
                            fill.opacity(isPlainBlack ? 0.04 : 0.09),
                            .clear
                        ],
                        center: .bottomTrailing,
                        startRadius: 12,
                        endRadius: 180
                    )
                }
            }
        }
    }
    static var ground: Color { isPlainBlack || isBlackPurple ? Color(white: 0.085) : isPlainWhite ? Color(white: 0.18) : shade(0.45) }
    static func globe(_ place: BuddyPlace) -> Color { isPlainBlack || isPlainWhite ? place.tint : glow.mix(with: .white, by: 0.45) }
}

/// Buddy's scene, drawn to the edges of the widget.
struct BuddyWidgetScene: View {
    @Environment(\.widgetFamily) private var family
    let now: BuddyNow

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            // Small & medium keep Buddy in the corner, so the words have room. Large gives header text breathing room above the orb.
            let width = family == .systemLarge ? size.width * 0.72 : family == .systemMedium ? size.height * 0.98 : size.width * 0.80
            let height = width * BuddySceneView.size.height / BuddySceneView.size.width
            ZStack(alignment: .topLeading) {
                WidgetLook.sky
                BuddySceneView(place: now.place, picture: SharedBuddy.picture, globe: WidgetLook.globe(now.place), ground: family == .systemLarge ? WidgetLook.ground : .clear, hasLightFace: SharedBuddy.hasLightFace, isAlive: false, growth: SharedBuddy.growth, wear: now.wear)
                    .frame(width: width, height: height)
                    .offset(
                        x: family == .systemLarge ? (size.width - width) * 0.62 : size.width - width * (family == .systemMedium ? 1.02 : 0.86),
                        y: family == .systemLarge ? size.height - height - 14 : size.height - height * (family == .systemMedium ? 0.98 : 0.90)
                    )
                if family == .systemLarge {
                    WidgetLook.ground.frame(height: 38).offset(y: size.height - 38)
                }
                if now.place != .night {
                    let budSize: CGFloat = family == .systemLarge ? 42 : family == .systemMedium ? 30 : 24
                    WidgetBudBronzeCoin(size: budSize)
                        .offset(
                            x: family == .systemLarge ? (size.width - width) * 0.62 - budSize * 0.45 : size.width - width * (family == .systemMedium ? 1.02 : 0.86) - budSize * 0.55,
                            y: size.height - budSize - (family == .systemLarge ? 26 : 12)
                        )
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The words on top of the scene.
struct BuddyWidgetWords: View {
    @Environment(\.widgetFamily) private var family
    let now: BuddyNow
    var quickEntries: [WidgetQuickEntry] = []
    var hidden = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(now.title)
                .font(.system(size: family == .systemLarge ? 40 : family == .systemMedium ? 32 : 28, weight: .heavy, design: .rounded))
                .tracking(-0.8)
                .lineLimit(family == .systemSmall ? 2 : 1)
                .minimumScaleFactor(0.55)
            Text(now.note)
                .font(.system(size: family == .systemLarge ? 17 : 14, weight: .bold, design: .rounded))
                .opacity(0.9)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if family != .systemSmall, !quickEntries.isEmpty {
                QuickLogRow(entries: quickEntries, hidden: hidden, limit: 2)
                    .frame(maxWidth: family == .systemMedium ? 190 : .infinity)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: family == .systemMedium ? 210 : .infinity, maxHeight: .infinity, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
