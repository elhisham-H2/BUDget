import WidgetKit
import SwiftUI
import Charts
import AppIntents

/// The theme picked in the app.
enum WidgetLook {
    static var fill: Color { Color(hexString: BudgetSharedBridge.accentHexes().fill) ?? .purple }
    static var glow: Color { Color(hexString: BudgetSharedBridge.accentHexes().glow) ?? .purple }
    /// The theme colour made darker, for backgrounds. White text stays easy to read on it.
    static func shade(_ amount: Double) -> Color {
        let hex = Int(BudgetSharedBridge.accentHexes().fill, radix: 16) ?? 0x7C3AED
        func part(_ shift: Int) -> Double { Double((hex >> shift) & 0xFF) / 255 * amount }
        return Color(red: part(16), green: part(8), blue: part(0))
    }
}

// MARK: - Timeline Entries

struct BudgetOverviewEntry: TimelineEntry {
    let date: Date
    let configuration: NetBalanceWidgetConfigIntent
    let snapshot: WidgetBudgetSnapshot
    let isPrivacyMode: Bool
}

struct CategoryBudgetEntry: TimelineEntry {
    let date: Date
    let configuration: CategoryBudgetWidgetConfigIntent
    let snapshot: WidgetBudgetSnapshot
    let isPrivacyMode: Bool

    var resolvedCategory: WidgetCategorySnapshot? {
        if let selectedId = configuration.category?.id,
           let match = snapshot.categories.first(where: { $0.id == selectedId }) {
            return match
        }
        return snapshot.categories.first(where: { $0.name.localizedCaseInsensitiveContains("Food") })
            ?? snapshot.categories.first
    }
}

struct SnapshotTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetBudgetSnapshot
    let isPrivacyMode: Bool
}

// MARK: - Providers

private extension WidgetBudgetSnapshot {
    /// The saved budget, or sample numbers when the widget gallery would otherwise preview an empty one.
    static func forGallery(_ isPreview: Bool) -> WidgetBudgetSnapshot {
        let saved = BudgetSharedBridge.loadSnapshot()
        let isEmpty = saved.totalBudgetLimit == 0 && saved.recentTransactions.isEmpty && saved.upcomingBills.isEmpty
        return isPreview && isEmpty ? .placeholder : saved
    }
}

struct OverviewTimelineProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> BudgetOverviewEntry {
        BudgetOverviewEntry(
            date: Date(),
            configuration: NetBalanceWidgetConfigIntent(),
            snapshot: .placeholder,
            isPrivacyMode: false
        )
    }

    func snapshot(for configuration: NetBalanceWidgetConfigIntent, in context: Context) async -> BudgetOverviewEntry {
        BudgetOverviewEntry(
            date: Date(),
            configuration: configuration,
            snapshot: .forGallery(context.isPreview),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled() || configuration.hideAmounts
        )
    }

    func timeline(for configuration: NetBalanceWidgetConfigIntent, in context: Context) async -> Timeline<BudgetOverviewEntry> {
        let entry = BudgetOverviewEntry(
            date: Date(),
            configuration: configuration,
            snapshot: BudgetSharedBridge.loadSnapshot(),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled() || configuration.hideAmounts
        )
        let refresh = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        // The same numbers, shown again whenever something else starts to matter more.
        let later = BuddyNow.changes(from: entry.date).map {
            BudgetOverviewEntry(date: $0, configuration: configuration, snapshot: entry.snapshot, isPrivacyMode: entry.isPrivacyMode)
        }
        return Timeline(entries: [entry] + later, policy: .after(refresh))
    }
}

struct CategoryTimelineProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CategoryBudgetEntry {
        CategoryBudgetEntry(
            date: Date(),
            configuration: CategoryBudgetWidgetConfigIntent(),
            snapshot: .placeholder,
            isPrivacyMode: false
        )
    }

    func snapshot(for configuration: CategoryBudgetWidgetConfigIntent, in context: Context) async -> CategoryBudgetEntry {
        CategoryBudgetEntry(
            date: Date(),
            configuration: configuration,
            snapshot: .forGallery(context.isPreview),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled()
        )
    }

    func timeline(for configuration: CategoryBudgetWidgetConfigIntent, in context: Context) async -> Timeline<CategoryBudgetEntry> {
        let entry = CategoryBudgetEntry(
            date: Date(),
            configuration: configuration,
            snapshot: BudgetSharedBridge.loadSnapshot(),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled()
        )
        let refresh = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        return Timeline(entries: [entry], policy: .after(refresh))
    }
}

struct SnapshotTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotTimelineEntry {
        SnapshotTimelineEntry(date: Date(), snapshot: .placeholder, isPrivacyMode: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotTimelineEntry) -> Void) {
        completion(SnapshotTimelineEntry(
            date: Date(),
            snapshot: .forGallery(context.isPreview),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled()
        ))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotTimelineEntry>) -> Void) {
        let entry = SnapshotTimelineEntry(
            date: Date(),
            snapshot: BudgetSharedBridge.loadSnapshot(),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled()
        )
        let refresh = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

// MARK: - 1. Net Balance & Command Center Widget (Small / Medium / Large / Full Page / Lock Screen)

struct NetBalanceOverviewWidget: Widget {
    let kind: String = "NetBalanceOverviewWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: NetBalanceWidgetConfigIntent.self,
            provider: OverviewTimelineProvider()
        ) { entry in
            NetBalanceOverviewWidgetView(entry: entry)
        }
        .configurationDisplayName("Buddy")
        .description("The one thing that matters right now, all day long.")
        .supportedFamilies(supportedFamilies)
    }

    private var supportedFamilies: [WidgetFamily] {
        #if os(iOS)
        return [
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .systemExtraLargePortrait,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ]
        #else
        return [
            .systemSmall,
            .systemMedium,
            .systemLarge
        ]
        #endif
    }
}

struct NetBalanceOverviewWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BudgetOverviewEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var now: BuddyNow { BuddyNow.at(entry.date, snap, hidden: hidden) }
    private var isAccessoryFamily: Bool {
        #if os(iOS)
        return family == .accessoryCircular || family == .accessoryRectangular || family == .accessoryInline
        #else
        return false
        #endif
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
                    .widgetURL(URL(string: "budgetapp://tab/dashboard"))
            case .systemMedium:
                mediumView
                    .widgetURL(URL(string: "budgetapp://tab/dashboard"))
            case .systemLarge:
                largeView
                    .widgetURL(URL(string: "budgetapp://tab/dashboard"))
            #if os(iOS)
            case .systemExtraLargePortrait:
                Group {
                    if snap.hasActiveData {
                        ExtraLargeOverviewView(snap: snap, hidden: hidden)
                    } else {
                        largeView
                    }
                }
                .widgetURL(URL(string: "budgetapp://tab/dashboard"))
            case .accessoryCircular:
                accessoryCircularView
            case .accessoryRectangular:
                accessoryRectangularView
            case .accessoryInline:
                accessoryInlineView
            #endif
            default:
                smallView
            }
        }
        .containerBackground(for: .widget) {
            if isAccessoryFamily {
                Color.clear
            } else if snap.hasActiveData, [.systemSmall, .systemMedium, .systemLarge].contains(family) {
                BuddyWidgetScene(now: now)
            } else {
                BuddyHeroBackdrop(place: .money, buddyOpacity: 0.24, orbOpacity: 0.22)
            }
        }
    }

    // MARK: Small
    private var smallView: some View {
        Group {
            if !snap.hasActiveData {
                VStack(alignment: .leading, spacing: 8) {
                    BuddyHeroEyebrow(title: "H² PULSE", systemImage: "sparkles")
                    Spacer(minLength: 0)
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(WidgetLook.glow)
                    Text("Set Up BUDget")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Open app to create an account")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.65))
                }
            } else {
                BuddyWidgetWords(now: now, quickEntries: snap.quickEntries ?? [], hidden: hidden)
            }
        }
    }

    // MARK: Medium
    private var mediumView: some View {
        Group {
            if !snap.hasActiveData {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(WidgetLook.glow)
                    VStack(alignment: .leading, spacing: 4) {
                        BuddyHeroEyebrow(title: "H² FINANCE", systemImage: "sparkles")
                        Text("Set Up BUDget")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("Open the BUDget app on iPhone to create an account and start tracking.")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
            } else {
                BuddyWidgetWords(now: now, quickEntries: snap.quickEntries ?? [], hidden: hidden)
            }
        }
    }

    // MARK: Large
    private var largeView: some View {
        Group {
            if !snap.hasActiveData {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: 42, weight: .semibold))
                        .foregroundStyle(WidgetLook.glow)
                    Text("Welcome to BUDget")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Open BUDget to create an account and view your live net balance, budgets, and upcoming bills here.")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                BuddyWidgetWords(now: now, quickEntries: snap.quickEntries ?? [], hidden: hidden)
            }
        }
    }

    // MARK: Lock Screen Accessory Views
    private var accessoryCircularView: some View {
        Group {
            if !snap.hasActiveData {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "dollarsign.circle")
                            .font(.system(size: 13, weight: .semibold))
                        Text("BUDget")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                    }
                    .padding(4)
                }
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "dollarsign.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Safe")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                        Text(BudgetSharedBridge.formatLockScreenCurrency(snap.safeToSpendToday, privacyHidden: hidden))
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(4)
                }
                .accessibilityElement(children: .combine)
                .widgetAccentable()
            }
        }
        .widgetURL(URL(string: "budgetapp://tab/dashboard"))
    }

    private var accessoryRectangularView: some View {
        Group {
            if !snap.hasActiveData {
                VStack(alignment: .leading, spacing: 2) {
                    Label("BUDget", systemImage: "chart.pie.fill")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                    Text("Set Up Account")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                    Text("Open BUDget to begin")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(now.title)
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .widgetAccentable()
                    Text(now.note)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .lineLimit(1)
                    if let bill = snap.nextUnpaidBill {
                        Text("Next: \(bill.name) · Due \(BudgetSharedBridge.ordinalDay(bill.dayOfMonth))")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Used: \(Int(snap.overallProgress * 100))% of budget")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .widgetURL(URL(string: "budgetapp://tab/dashboard"))
    }

    private var accessoryInlineView: some View {
        if !snap.hasActiveData {
            return Text("BUDget: Open app to set up")
        }
        let safe = BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: hidden)
        if let bill = snap.nextUnpaidBill {
            return Text("Safe \(safe)/day · \(bill.name) \(BudgetSharedBridge.ordinalDay(bill.dayOfMonth))")
        }
        return Text("Safe \(safe)/day")
    }
}

// MARK: - 2. Configurable Category Budget Tracker Widget

struct CategoryBudgetWidget: Widget {
    let kind: String = "CategoryBudgetWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: CategoryBudgetWidgetConfigIntent.self,
            provider: CategoryTimelineProvider()
        ) { entry in
            CategoryBudgetWidgetView(entry: entry)
        }
        .configurationDisplayName("Category Budget Tracker")
        .description("Pin any budget category to your Home or Lock Screen with a one-tap quick-log button.")
        .supportedFamilies(categorySupportedFamilies)
    }

    private var categorySupportedFamilies: [WidgetFamily] {
        #if os(iOS)
        return [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #else
        return [.systemSmall, .systemMedium]
        #endif
    }
}

struct CategoryBudgetWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CategoryBudgetEntry

    private var isAccessory: Bool {
        #if os(iOS)
        return family == .accessoryCircular || family == .accessoryRectangular || family == .accessoryInline
        #else
        return false
        #endif
    }

    var body: some View {
        let quickAmt = Double(entry.configuration.quickAmount.rawValue)
        let hidden = entry.isPrivacyMode

        Group {
            if let cat = entry.resolvedCategory {
                #if os(iOS)
                if family == .accessoryCircular {
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 0) {
                            Image(systemName: cat.iconName)
                                .font(.system(size: 11, weight: .semibold))
                            Text(String(cat.name.prefix(6)))
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                            Text(BudgetSharedBridge.formatLockScreenCurrency(cat.remaining, privacyHidden: hidden))
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .padding(4)
                    }
                    .accessibilityElement(children: .combine)
                    .widgetAccentable()
                } else if family == .accessoryRectangular {
                    VStack(alignment: .leading, spacing: 3) {
                        Label(cat.name, systemImage: cat.iconName)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .lineLimit(1)
                        Text("\(BudgetSharedBridge.formatCurrency(cat.remaining, privacyHidden: hidden)) left")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .widgetAccentable()
                        ProgressView(value: cat.progress)
                    }
                } else if family == .accessoryInline {
                    Label("\(cat.name): \(BudgetSharedBridge.formatCurrency(cat.remaining, privacyHidden: hidden, compact: true)) left", systemImage: cat.iconName)
                } else {
                    categoryStandardBody(cat: cat, quickAmt: quickAmt, hidden: hidden)
                }
                #else
                categoryStandardBody(cat: cat, quickAmt: quickAmt, hidden: hidden)
                #endif
            } else {
                categoryEmptyBody
            }
        }
        .widgetURL(URL(string: "budgetapp://tab/budgets"))
        .containerBackground(for: .widget) {
            if isAccessory {
                Color.clear
            } else {
                let over = (entry.resolvedCategory?.progress ?? 0) >= 0.9
                BuddyHeroBackdrop(place: over ? .slow : .receipt, buddyOpacity: 0.22, orbOpacity: 0.22)
            }
        }
    }

    @ViewBuilder
    private var categoryEmptyBody: some View {
        #if os(iOS)
        if family == .accessoryCircular {
            Image(systemName: "folder.badge.plus")
                .font(.title3)
        } else if family == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 2) {
                Label("Category Tracker", systemImage: "folder.fill")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                Text("No Categories Yet")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                Text("Open BUDget")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        } else if family == .accessoryInline {
            Label("BUDget: No Categories Yet", systemImage: "folder")
        } else {
            VStack(spacing: 6) {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(WidgetLook.glow)
                Text("No Categories Yet")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Open BUDget to add categories")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
            }
        }
        #else
        VStack(spacing: 6) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(WidgetLook.glow)
            Text("No Categories Yet")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("Open BUDget to add categories")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
        }
        #endif
    }

    @ViewBuilder
    private func categoryStandardBody(cat: WidgetCategorySnapshot, quickAmt: Double, hidden: Bool) -> some View {
        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Image(systemName: cat.iconName)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(cat.color, in: .rect(cornerRadius: 8, style: .continuous))
                        Spacer()
                        Button(intent: TogglePrivacyModeButtonIntent()) {
                            BuddyHeroPill(
                                title: "\(Int(cat.rawPercentage))%",
                                tint: cat.progress >= 0.9 ? .red : .white,
                                fill: (cat.progress >= 0.9 ? Color.red : cat.color).opacity(0.28)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Text(cat.name)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    Text(BudgetSharedBridge.formatCurrency(cat.remaining, privacyHidden: hidden))
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(cat.remaining < 0 ? .red : .white)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)

                    Text("of \(BudgetSharedBridge.formatCurrency(cat.budgetLimit, privacyHidden: hidden, compact: true))")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.74))
                        .lineLimit(1)

                    ProgressView(value: cat.progress)
                        .tint(cat.progress >= 0.9 ? .red : cat.color)
                }
            } else {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: cat.iconName)
                                .foregroundStyle(.white)
                                .frame(width: 28, height: 28)
                                .background(cat.color, in: .rect(cornerRadius: 9, style: .continuous))
                            BuddyHeroEyebrow(title: cat.name.uppercased(), systemImage: "chart.pie.fill", tint: cat.color)
                            Spacer(minLength: 0)
                            Button(intent: TogglePrivacyModeButtonIntent()) {
                                Image(systemName: hidden ? "eye.slash.fill" : "eye.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .padding(4)
                                    .background(Color.white.opacity(0.14), in: .circle)
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer(minLength: 0)

                        Text(BudgetSharedBridge.formatCurrency(cat.remaining, privacyHidden: hidden))
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(cat.remaining < 0 ? .red : .white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)

                        Text("Spent \(BudgetSharedBridge.formatCurrency(cat.spent, privacyHidden: hidden)) of \(BudgetSharedBridge.formatCurrency(cat.budgetLimit, privacyHidden: hidden))")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)

                        ProgressView(value: cat.progress)
                            .tint(cat.progress >= 0.9 ? .red : cat.color)
                    }

                    BuddyHeroCard(cornerRadius: 14) {
                        VStack(spacing: 8) {
                            Gauge(value: cat.progress) {
                                EmptyView()
                            } currentValueLabel: {
                                Text("\(Int(cat.rawPercentage))%")
                                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                            }
                            .gaugeStyle(.accessoryCircularCapacity)
                            .tint(cat.progress >= 0.9 ? .red : cat.color)

                            Button(intent: QuickLogExpenseWidgetIntent(
                                title: cat.name,
                                amount: quickAmt,
                                categoryId: cat.id,
                                categoryHint: cat.name
                            )) {
                                BuddyHeroPill(
                                    title: BudgetSharedBridge.formatQuickButton(quickAmt, privacyHidden: hidden),
                                    systemImage: "plus",
                                    fill: cat.color.opacity(0.85)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(width: 94)
                }
            }
        }
    }
}

// MARK: - 3. Upcoming Bills & Mark Paid Interactive Widget

struct UpcomingBillsWidget: Widget {
    let kind: String = "UpcomingBillsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotTimelineProvider()) { entry in
            UpcomingBillsWidgetView(entry: entry)
        }
        .configurationDisplayName("Upcoming Bills")
        .description("See unpaid monthly bills on your Home & Lock Screen and mark the next bill paid with one tap.")
        .supportedFamilies(billsSupportedFamilies)
    }

    private var billsSupportedFamilies: [WidgetFamily] {
        #if os(iOS)
        return [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #else
        return [.systemSmall, .systemMedium]
        #endif
    }
}

struct UpcomingBillsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var unpaidBills: [WidgetBillSnapshot] {
        entry.snapshot.upcomingBills.filter { !$0.isPaidThisMonth }
    }

    private var isAccessory: Bool {
        #if os(iOS)
        return family == .accessoryCircular || family == .accessoryRectangular || family == .accessoryInline
        #else
        return false
        #endif
    }

    var body: some View {
        let hidden = entry.isPrivacyMode
        Group {
            #if os(iOS)
            if family == .accessoryCircular {
                if let first = entry.snapshot.nextUnpaidBill {
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 0) {
                            Image(systemName: first.iconName)
                                .font(.system(size: 11, weight: .semibold))
                            Text("Due \(BudgetSharedBridge.ordinalDay(first.dayOfMonth))")
                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            Text(BudgetSharedBridge.formatLockScreenCurrency(first.netAmount, privacyHidden: hidden))
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .padding(4)
                    }
                    .accessibilityElement(children: .combine)
                    .widgetAccentable()
                } else if entry.snapshot.upcomingBills.isEmpty {
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 0) {
                            Image(systemName: "calendar.badge.plus")
                                .font(.system(size: 13, weight: .semibold))
                            Text("No Bills")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                        }
                        .padding(4)
                    }
                } else {
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 0) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Paid")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                        }
                        .padding(4)
                    }
                    .widgetAccentable()
                }
            } else if family == .accessoryRectangular {
                if let first = entry.snapshot.nextUnpaidBill {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("DUE \(BudgetSharedBridge.ordinalDay(first.dayOfMonth).uppercased())", systemImage: first.iconName)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                        Text(first.name)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .lineLimit(1)
                        Text(BudgetSharedBridge.formatCurrency(first.netAmount, privacyHidden: hidden))
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .widgetAccentable()
                    }
                } else if entry.snapshot.upcomingBills.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Upcoming Bills", systemImage: "calendar")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                        Text("No Bills Yet")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                        Text("Add bills in BUDget Plan")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Label("All Bills Paid", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                }
            } else if family == .accessoryInline {
                if let first = entry.snapshot.nextUnpaidBill {
                    Label("\(first.name): \(BudgetSharedBridge.formatCurrency(first.netAmount, privacyHidden: hidden, compact: true)) Due \(BudgetSharedBridge.ordinalDay(first.dayOfMonth))", systemImage: "calendar.badge.clock")
                } else if entry.snapshot.upcomingBills.isEmpty {
                    Label("No Upcoming Bills", systemImage: "calendar")
                } else {
                    Label("All Bills Paid", systemImage: "checkmark.circle.fill")
                }
            } else {
                upcomingBillsStandardBody(hidden: hidden)
            }
            #else
            upcomingBillsStandardBody(hidden: hidden)
            #endif
        }
        .widgetURL(URL(string: "budgetapp://tab/plan"))
        .containerBackground(for: .widget) {
            if isAccessory {
                Color.clear
            } else {
                BuddyHeroBackdrop(place: unpaidBills.isEmpty ? .grow : .bill, buddyOpacity: 0.22, orbOpacity: 0.22)
            }
        }
    }

    @ViewBuilder
    private func upcomingBillsStandardBody(hidden: Bool) -> some View {
        Group {
            if let first = entry.snapshot.nextUnpaidBill {
                if family == .systemSmall {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            BuddyHeroEyebrow(title: "NEXT BILL", systemImage: "calendar.badge.clock", tint: .orange)
                            Spacer()
                            BuddyHeroPill(title: "Day \(first.dayOfMonth)", tint: first.color, fill: first.color.opacity(0.22))
                        }

                        Text(first.name)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(BudgetSharedBridge.formatCurrency(first.netAmount, privacyHidden: hidden))
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)

                        Spacer(minLength: 0)

                        Button(intent: MarkBillPaidWidgetIntent(billId: first.id, billName: first.name)) {
                            BuddyHeroPill(
                                title: "Mark Paid",
                                systemImage: "checkmark.circle.fill",
                                tint: .green,
                                fill: Color.green.opacity(0.22)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            BuddyHeroEyebrow(title: "UPCOMING BILLS (\(unpaidBills.count))", systemImage: "calendar.badge.clock", tint: .orange)
                            Spacer()
                            Button(intent: TogglePrivacyModeButtonIntent()) {
                                Image(systemName: hidden ? "eye.slash.fill" : "eye.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .padding(4)
                                    .background(Color.white.opacity(0.14), in: .circle)
                            }
                            .buttonStyle(.plain)
                            Button(intent: MarkBillPaidWidgetIntent(billId: first.id, billName: first.name)) {
                                BuddyHeroPill(
                                    title: "Pay \(first.name)",
                                    systemImage: "checkmark.circle.fill",
                                    tint: .green,
                                    fill: Color.green.opacity(0.22)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        BuddyHeroCard(cornerRadius: 14) {
                            VStack(spacing: 6) {
                                ForEach(unpaidBills.prefix(3)) { bill in
                                    HStack(spacing: 8) {
                                        Image(systemName: bill.iconName)
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(.white)
                                            .frame(width: 22, height: 22)
                                            .background(bill.color, in: .rect(cornerRadius: 6, style: .continuous))

                                        Text(bill.name)
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)

                                        Spacer()

                                        Text("Day \(bill.dayOfMonth)")
                                            .font(.system(size: 10, weight: .medium, design: .rounded))
                                            .foregroundStyle(.white.opacity(0.68))

                                        Text(BudgetSharedBridge.formatCurrency(bill.netAmount, privacyHidden: hidden))
                                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(.white)
                                    }
                                }
                            }
                        }
                    }
                }
            } else if entry.snapshot.upcomingBills.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "calendar.badge.plus")
                        .font(.system(size: 28))
                        .foregroundStyle(WidgetLook.glow)
                    Text("No Upcoming Bills")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Add bills in BUDget Plan")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.green)
                    Text("All Bills Paid!")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("You're clear for this cycle.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.72))
                }
            }
        }
    }
}

// MARK: - 4. Savings Goals Boost Widget

struct SavingsGoalsWidget: Widget {
    let kind: String = "SavingsGoalsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotTimelineProvider()) { entry in
            SavingsGoalsWidgetView(entry: entry)
        }
        .configurationDisplayName("Savings Goals")
        .description("Track your Savings Goals progress on Home & Lock Screen and boost with one tap.")
        .supportedFamilies(savingsSupportedFamilies)
    }

    private var savingsSupportedFamilies: [WidgetFamily] {
        #if os(iOS)
        return [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #else
        return [.systemSmall, .systemMedium]
        #endif
    }
}

struct SavingsGoalsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var isAccessory: Bool {
        #if os(iOS)
        return family == .accessoryCircular || family == .accessoryRectangular || family == .accessoryInline
        #else
        return false
        #endif
    }

    var body: some View {
        let goals = entry.snapshot.savingsGoals
        let hidden = entry.isPrivacyMode

        Group {
            #if os(iOS)
            if family == .accessoryCircular {
                if let primary = goals.first {
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 0) {
                            Image(systemName: primary.iconName)
                                .font(.system(size: 11, weight: .semibold))
                            Text(String(primary.name.prefix(6)))
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                            Text(BudgetSharedBridge.formatLockScreenCurrency(primary.currentAmount, privacyHidden: hidden))
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .padding(4)
                    }
                    .accessibilityElement(children: .combine)
                    .widgetAccentable()
                } else {
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 0) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Goals")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                        }
                        .padding(4)
                    }
                }
            } else if family == .accessoryRectangular {
                if let primary = goals.first {
                    VStack(alignment: .leading, spacing: 3) {
                        Label(primary.name, systemImage: primary.iconName)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .lineLimit(1)
                        Text("\(BudgetSharedBridge.formatCurrency(primary.currentAmount, privacyHidden: hidden)) / \(BudgetSharedBridge.formatCurrency(primary.targetAmount, privacyHidden: hidden, compact: true))")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .widgetAccentable()
                        ProgressView(value: primary.progress)
                    }
                } else {
                    Text("No Savings Goals")
                }
            } else if family == .accessoryInline {
                if let primary = goals.first {
                    Label("\(primary.name): \(Int(primary.progress * 100))%", systemImage: primary.iconName)
                } else {
                    Label("H² Savings", systemImage: "star.fill")
                }
            } else {
                savingsStandardBody(goals: goals, hidden: hidden)
            }
            #else
            savingsStandardBody(goals: goals, hidden: hidden)
            #endif
        }
        .widgetURL(URL(string: "budgetapp://tab/insights"))
        .containerBackground(for: .widget) {
            if isAccessory {
                Color.clear
            } else {
                BuddyHeroBackdrop(place: .grow, buddyOpacity: 0.24, orbOpacity: 0.24)
            }
        }
    }

    @ViewBuilder
    private func savingsStandardBody(goals: [WidgetGoalSnapshot], hidden: Bool) -> some View {
        Group {
            if let primary = goals.first {
                if family == .systemSmall {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Image(systemName: primary.iconName)
                                .foregroundStyle(primary.color)
                            Spacer()
                            BuddyHeroPill(title: "\(Int(primary.progress * 100))%", tint: primary.color, fill: primary.color.opacity(0.22))
                        }

                        Text(primary.name)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(BudgetSharedBridge.formatCurrency(primary.currentAmount, privacyHidden: hidden))
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)

                        ProgressView(value: primary.progress)
                            .tint(primary.color)

                        Spacer(minLength: 0)

                        Button(intent: BoostSavingsGoalWidgetIntent(goalId: primary.id, goalName: primary.name, amount: 25)) {
                            BuddyHeroPill(
                                title: BudgetSharedBridge.formatQuickButton(25, labelSuffix: "Boost", privacyHidden: hidden),
                                systemImage: "sparkles",
                                tint: .green,
                                fill: Color.green.opacity(0.22)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            BuddyHeroEyebrow(title: "SAVINGS MILESTONES", systemImage: "star.circle.fill", tint: .green)
                            Spacer()
                            Button(intent: TogglePrivacyModeButtonIntent()) {
                                Image(systemName: hidden ? "eye.slash.fill" : "eye.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .padding(4)
                                    .background(Color.white.opacity(0.14), in: .circle)
                            }
                            .buttonStyle(.plain)
                            Button(intent: BoostSavingsGoalWidgetIntent(goalId: primary.id, goalName: primary.name, amount: 25)) {
                                BuddyHeroPill(
                                    title: BudgetSharedBridge.formatQuickButton(25, labelSuffix: primary.name, privacyHidden: hidden),
                                    systemImage: "sparkles",
                                    tint: primary.color,
                                    fill: primary.color.opacity(0.22)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        BuddyHeroCard(cornerRadius: 14) {
                            VStack(alignment: .leading, spacing: 7) {
                                ForEach(goals.prefix(2)) { goal in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Label(goal.name, systemImage: goal.iconName)
                                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                            Spacer()
                                            Text("\(BudgetSharedBridge.formatCurrency(goal.currentAmount, privacyHidden: hidden)) / \(BudgetSharedBridge.formatCurrency(goal.targetAmount, privacyHidden: hidden, compact: true))")
                                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                                .foregroundStyle(.white.opacity(0.76))
                                        }
                                        ProgressView(value: goal.progress)
                                            .tint(goal.color)
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                Text("Add a Savings Goal in BUDget")
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
    }
}

// MARK: - Quick-Log Buttons

/// Your own one-tap purchases, or an Add button when there are none yet.
struct QuickLogRow: View {
    let entries: [WidgetQuickEntry]
    let hidden: Bool
    let limit: Int
    var showsNames = false

    var body: some View {
        HStack(spacing: 6) {
            if entries.isEmpty, let url = URL(string: "budgetapp://tab/add") {
                Link(destination: url) { pill("Add", icon: "plus") }
            }
            ForEach(entries.prefix(limit), id: \.self) { entry in
                Button(intent: QuickLogExpenseWidgetIntent(entry: entry)) {
                    pill(label(entry), icon: entry.icon)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Log \(entry.title)")
            }
        }
    }

    private func label(_ entry: WidgetQuickEntry) -> String {
        guard !hidden else { return entry.title }
        let amount = BudgetSharedBridge.formatCurrency(entry.amount, compact: true)
        return showsNames ? "\(entry.title) \(amount)" : amount
    }

    private func pill(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .frame(maxWidth: showsNames ? .infinity : nil)
            .background(Color.white.opacity(0.16), in: .capsule)
            .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 0.75))
    }
}

// MARK: - Standalone Total Balance Only Widget (Small / Medium / Lock Screen)

struct TotalBalanceWidget: Widget {
    let kind: String = "TotalBalanceWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotTimelineProvider()) { entry in
            TotalBalanceWidgetView(entry: entry)
        }
        .configurationDisplayName("Total Balance")
        .description("Your total money & account balance at a glance.")
        .supportedFamilies(supportedFamilies)
    }

    private var supportedFamilies: [WidgetFamily] {
        #if os(iOS)
        return [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #else
        return [.systemSmall, .systemMedium]
        #endif
    }
}

struct TotalBalanceWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var totalBalance: Double { snap.resolvedAccountsCash }
    private var isAccessoryFamily: Bool {
        #if os(iOS)
        return family == .accessoryCircular || family == .accessoryRectangular || family == .accessoryInline
        #else
        return false
        #endif
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
            case .systemMedium:
                mediumView
            #if os(iOS)
            case .accessoryCircular:
                accessoryCircularView
            case .accessoryRectangular:
                accessoryRectangularView
            case .accessoryInline:
                accessoryInlineView
            #endif
            default:
                smallView
            }
        }
        .widgetURL(URL(string: "budgetapp://tab/wallet"))
        .containerBackground(for: .widget) {
            if isAccessoryFamily {
                Color.clear
            } else {
                BuddyHeroBackdrop(place: .wallet, buddyOpacity: 0.16, orbOpacity: 0.22, showBottomGround: false)
            }
        }
    }

    private var privacyEyeButton: some View {
        Button(intent: TogglePrivacyModeButtonIntent()) {
            Image(systemName: hidden ? "eye.slash.fill" : "eye.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(5)
                .background(Color.white.opacity(0.14), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hidden ? "Show balance" : "Hide balance")
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                BuddyHeroEyebrow(title: "TOTAL BALANCE", systemImage: "banknote.fill", tint: .mint)
                Spacer(minLength: 4)
                privacyEyeButton
            }

            Spacer(minLength: 0)

            if !snap.hasActiveData {
                Text("Set Up BUDget")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("Open app to add accounts")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.65))
            } else {
                Text(BudgetSharedBridge.formatCurrency(totalBalance, privacyHidden: hidden))
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .tracking(-0.8)
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .privacySensitive()

                let count = max(snap.accountCount ?? 1, 1)
                Text("\(count) \(count == 1 ? "account" : "accounts")")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.mint.opacity(0.92))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var mediumView: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                BuddyHeroEyebrow(title: "TOTAL BALANCE", systemImage: "banknote.fill", tint: .mint)
                Spacer(minLength: 0)
                if !snap.hasActiveData {
                    Text("Set Up BUDget")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Add your accounts to see your live total balance.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(2)
                } else {
                    Text(BudgetSharedBridge.formatCurrency(totalBalance, privacyHidden: hidden))
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .tracking(-1.0)
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .privacySensitive()

                    let count = max(snap.accountCount ?? 1, 1)
                    Text("\(count) active \(count == 1 ? "account" : "accounts")")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.mint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 8) {
                privacyEyeButton
                Spacer(minLength: 0)
                if snap.hasActiveData {
                    if let topName = snap.topAccountName, let topBal = snap.topAccountBalance {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(topName.uppercased())
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.white.opacity(0.62))
                                .lineLimit(1)
                            Text(BudgetSharedBridge.formatCurrency(topBal, privacyHidden: hidden))
                                .font(.system(size: 15, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .privacySensitive()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.09), in: .rect(cornerRadius: 12, style: .continuous))
                    } else if let availableCash = snap.totalCardCashAvailable {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("CARDS CASH")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.white.opacity(0.62))
                            Text(BudgetSharedBridge.formatCurrency(availableCash, privacyHidden: hidden))
                                .font(.system(size: 15, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .privacySensitive()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.09), in: .rect(cornerRadius: 12, style: .continuous))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    #if os(iOS)
    private var accessoryCircularView: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: "banknote.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text("Total")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                Text(BudgetSharedBridge.formatLockScreenCurrency(totalBalance, privacyHidden: hidden))
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(4)
        }
        .widgetAccentable()
    }

    private var accessoryRectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("Total Balance", systemImage: "banknote.fill")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.secondary)
            Text(BudgetSharedBridge.formatCurrency(totalBalance, privacyHidden: hidden))
                .font(.system(size: 19, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .widgetAccentable()
                .privacySensitive()
            let count = max(snap.accountCount ?? 1, 1)
            Text("\(count) \(count == 1 ? "account" : "accounts")")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private var accessoryInlineView: some View {
        Label(
            "Balance \(BudgetSharedBridge.formatCurrency(totalBalance, privacyHidden: hidden))",
            systemImage: "banknote.fill"
        )
    }
    #endif
}

// MARK: - Standalone Safe to Spend Only Widget (Small / Medium / Lock Screen)

struct SafeToSpendWidget: Widget {
    let kind: String = "SafeToSpendWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotTimelineProvider()) { entry in
            SafeToSpendWidgetView(entry: entry)
        }
        .configurationDisplayName("Safe to Spend")
        .description("How much money is safe to spend today without affecting your plan.")
        .supportedFamilies(supportedFamilies)
    }

    private var supportedFamilies: [WidgetFamily] {
        #if os(iOS)
        return [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #else
        return [.systemSmall, .systemMedium]
        #endif
    }
}

struct SafeToSpendWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var safeToday: Double { max(0, snap.safeToSpendToday) }
    private var isOverPlan: Bool { snap.overallProgress >= 1.0 || snap.safeToSpendToday <= 0 }
    private var statusTint: Color {
        if snap.overallProgress >= 1.0 { return Color(red: 0.98, green: 0.60, blue: 0.78) }
        if snap.safeToSpendToday > 0 { return .green }
        return .orange
    }
    private var statusText: String {
        if snap.overallProgress >= 1.0 { return "Slow down" }
        if snap.safeToSpendToday > 0 { return "On track" }
        return "Steady"
    }
    private var isAccessoryFamily: Bool {
        #if os(iOS)
        return family == .accessoryCircular || family == .accessoryRectangular || family == .accessoryInline
        #else
        return false
        #endif
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
            case .systemMedium:
                mediumView
            #if os(iOS)
            case .accessoryCircular:
                accessoryCircularView
            case .accessoryRectangular:
                accessoryRectangularView
            case .accessoryInline:
                accessoryInlineView
            #endif
            default:
                smallView
            }
        }
        .widgetURL(URL(string: "budgetapp://tab/dashboard"))
        .containerBackground(for: .widget) {
            if isAccessoryFamily {
                Color.clear
            } else {
                BuddyHeroBackdrop(
                    place: isOverPlan ? .slow : .money,
                    buddyOpacity: 0.16,
                    orbOpacity: 0.22,
                    showBottomGround: false
                )
            }
        }
    }

    private var privacyEyeButton: some View {
        Button(intent: TogglePrivacyModeButtonIntent()) {
            Image(systemName: hidden ? "eye.slash.fill" : "eye.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(5)
                .background(Color.white.opacity(0.14), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hidden ? "Show safe to spend" : "Hide safe to spend")
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                BuddyHeroEyebrow(title: "SAFE TO SPEND", systemImage: "sparkles", tint: statusTint)
                Spacer(minLength: 4)
                privacyEyeButton
            }

            Spacer(minLength: 0)

            if !snap.hasActiveData {
                Text("Set Up BUDget")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("Add a budget to see your daily safe limit")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.65))
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(BudgetSharedBridge.formatCurrency(safeToday, privacyHidden: hidden))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .tracking(-0.8)
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .privacySensitive()

                    Text("today · \(snap.daysRemainingInMonth)d left")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(statusTint)
                        .lineLimit(1)
                }

                BuddyHeroPill(
                    title: statusText,
                    tint: statusTint,
                    fill: statusTint.opacity(0.20)
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var mediumView: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                BuddyHeroEyebrow(title: "SAFE TO SPEND", systemImage: "sparkles", tint: statusTint)
                Spacer(minLength: 0)
                if !snap.hasActiveData {
                    Text("Set Up BUDget")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Set monthly budgets to unlock your live safe-to-spend pace.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(2)
                } else {
                    Text(BudgetSharedBridge.formatCurrency(safeToday, privacyHidden: hidden))
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .tracking(-1.0)
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .privacySensitive()

                    HStack(spacing: 6) {
                        BuddyHeroPill(title: statusText, tint: statusTint, fill: statusTint.opacity(0.20))
                        Text("\(snap.daysRemainingInMonth)d left")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 8) {
                privacyEyeButton
                Spacer(minLength: 0)
                if snap.hasActiveData {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("PLAN LEFT")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundStyle(.white.opacity(0.62))
                        Text(BudgetSharedBridge.formatCurrency(max(0, snap.remainingBudget), privacyHidden: hidden))
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .privacySensitive()
                        Text("Spent today: \(BudgetSharedBridge.formatCurrency(snap.todaySpend, privacyHidden: hidden))")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.09), in: .rect(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    #if os(iOS)
    private var accessoryCircularView: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text("Safe")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                Text(BudgetSharedBridge.formatLockScreenCurrency(safeToday, privacyHidden: hidden))
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(4)
        }
        .widgetAccentable()
    }

    private var accessoryRectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("Safe to Spend", systemImage: "sparkles")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.secondary)
            Text(BudgetSharedBridge.formatCurrency(safeToday, privacyHidden: hidden))
                .font(.system(size: 19, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .widgetAccentable()
                .privacySensitive()
            Text("\(statusText) · \(snap.daysRemainingInMonth)d left")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private var accessoryInlineView: some View {
        Label(
            "Safe \(BudgetSharedBridge.formatCurrency(safeToday, privacyHidden: hidden))/day",
            systemImage: "sparkles"
        )
    }
    #endif
}
