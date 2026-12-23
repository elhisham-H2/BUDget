import WidgetKit
import SwiftUI
import Charts
import AppIntents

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
            snapshot: BudgetSharedBridge.loadSnapshot(),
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
        return Timeline(entries: [entry], policy: .after(refresh))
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
            snapshot: BudgetSharedBridge.loadSnapshot(),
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
            snapshot: BudgetSharedBridge.loadSnapshot(),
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

// MARK: - 1. Net Balance & Command Center Widget (Small / Medium / Large / Lock Screen)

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
        .configurationDisplayName("BUDget • H² Pulse")
        .description("Live Net Balance, Safe-to-Spend pace, 7-day sparkline, and one-tap quick logging.")
        .supportedFamilies(supportedFamilies)
    }

    private var supportedFamilies: [WidgetFamily] {
        #if os(iOS)
        return [
            .systemSmall,
            .systemMedium,
            .systemLarge,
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
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.02, green: 0.01, blue: 0.04),
                        Color(red: 0.08, green: 0.03, blue: 0.16),
                        Color(red: 0.23, green: 0.08, blue: 0.49)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }

    // MARK: Small
    private var smallView: some View {
        Group {
            if !snap.hasActiveData {
                VStack(alignment: .leading, spacing: 8) {
                    Text("H² PULSE")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
                        .kerning(1.0)
                    Spacer(minLength: 0)
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
                    Text("Set Up BUDget")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Open app to create an account")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.65))
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("H² PULSE")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
                            .kerning(1.0)
                        Spacer()
                        Gauge(value: snap.overallProgress) {
                            EmptyView()
                        } currentValueLabel: {
                            Text("\(Int(snap.overallProgress * 100))%")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(snap.overallProgress >= 0.9 ? .red : Color(red: 0.753, green: 0.518, blue: 0.988))
                        .scaleEffect(0.72)
                        .frame(width: 28, height: 28)
                    }

                    Spacer(minLength: 0)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.configuration.displayFocus == .cashflowHealth ? "PLAN SAVINGS" : "SAFE TODAY")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.65))

                        let heroValue = entry.configuration.displayFocus == .cashflowHealth
                            ? snap.planProjectedSavings
                            : snap.safeToSpendToday
                        Text(BudgetSharedBridge.formatCurrency(heroValue, privacyHidden: hidden))
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                    }

                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Spent")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.white.opacity(0.6))
                            Text(BudgetSharedBridge.formatCurrency(snap.totalExpense, privacyHidden: hidden, compact: true))
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.orange)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("Net")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.white.opacity(0.6))
                            Text(BudgetSharedBridge.formatCurrency(snap.netBalance, privacyHidden: hidden, compact: true))
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(snap.netBalance >= 0 ? .green : .red)
                        }
                    }
                    .padding(8)
                    .background(Color.white.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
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
                        .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("H² FINANCE")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
                            .kerning(1.0)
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
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text("H² FINANCE")
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
                                .kerning(1.0)
                            Spacer()
                        }

                        Text(BudgetSharedBridge.formatCurrency(snap.netBalance, privacyHidden: hidden))
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            Image(systemName: "gauge.with.dots.needle.33percent")
                                .font(.system(size: 11))
                                .foregroundStyle(.green)
                            Text("Safe today: \(BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: hidden))")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.85))
                                .lineLimit(1)
                        }

                        Spacer(minLength: 0)

                        // Interactive Quick-Log Row
                        HStack(spacing: 6) {
                            Button(intent: QuickLogExpenseWidgetIntent(title: "Coffee", amount: 5.0, categoryHint: "Food")) {
                                Label("CA$5", systemImage: "cup.and.saucer.fill")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(Color.white.opacity(0.16))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)

                            Button(intent: QuickLogExpenseWidgetIntent(title: "Lunch", amount: 15.0, categoryHint: "Food")) {
                                Label("CA$15", systemImage: "fork.knife")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(Color.white.opacity(0.16))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Right side: 7-day Sparkline or Top Categories
                    VStack(alignment: .leading, spacing: 6) {
                        if entry.configuration.displayFocus == .cashflowHealth {
                            Text("TOP BUDGETS")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.65))
                            ForEach(snap.categories.prefix(3)) { cat in
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(cat.name)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(Int(cat.rawPercentage))%")
                                            .font(.system(size: 9, weight: .bold, design: .rounded))
                                            .foregroundStyle(cat.progress >= 0.9 ? .red : .cyan)
                                    }
                                    ProgressView(value: cat.progress)
                                        .tint(cat.progress >= 0.9 ? .red : cat.color)
                                }
                            }
                        } else {
                            HStack {
                                Text("7-DAY PACE")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.65))
                                Spacer()
                                Text("Today \(BudgetSharedBridge.formatCurrency(snap.todaySpend, privacyHidden: hidden, compact: true))")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
                            }

                            Chart(snap.dailySpendSeries) { point in
                                BarMark(
                                    x: .value("Day", point.dayLabel + "\(point.dayOffset)"),
                                    y: .value("Spend", point.amount)
                                )
                                .foregroundStyle(point.dayOffset == 0 ? Color(red: 0.753, green: 0.518, blue: 0.988) : Color(red: 0.486, green: 0.227, blue: 0.929).opacity(0.75))
                                .cornerRadius(4)
                            }
                            .chartXAxis {
                                AxisMarks { value in
                                    AxisValueLabel {
                                        if let raw = value.as(String.self), let first = raw.first {
                                            Text(String(first))
                                                .font(.system(size: 8, weight: .bold))
                                                .foregroundStyle(.white.opacity(0.7))
                                        }
                                    }
                                }
                            }
                            .chartYAxis(.hidden)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(10)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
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
                        .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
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
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("H² COMMAND CENTER")
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
                                .kerning(1.1)

                            Text(BudgetSharedBridge.formatCurrency(snap.netBalance, privacyHidden: hidden))
                                .font(.system(size: 28, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)

                            Text("Safe today: \(BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: hidden)) • \(snap.daysRemainingInMonth)d left")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                        Spacer()

                        VStack(alignment: .trailing, spacing: 4) {
                            Text("Budget Used")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.65))
                            Text("\(Int(snap.overallProgress * 100))%")
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                                .foregroundStyle(snap.overallProgress >= 0.9 ? .red : .green)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    // Category bars
                    VStack(alignment: .leading, spacing: 7) {
                        Text("CATEGORY HEALTH")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.6))

                        ForEach(snap.categories.prefix(4)) { cat in
                            VStack(spacing: 3) {
                                HStack {
                                    Label(cat.name, systemImage: cat.iconName)
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(BudgetSharedBridge.formatCurrency(cat.spent, privacyHidden: hidden)) / \(BudgetSharedBridge.formatCurrency(cat.budgetLimit, privacyHidden: hidden, compact: true))")
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.85))
                                }
                                ProgressView(value: cat.progress)
                                    .tint(cat.progress >= 0.9 ? .red : cat.color)
                            }
                        }
                    }
                    .padding(12)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    // Next Bill + Quick Buttons
                    HStack(spacing: 8) {
                        if let nextBill = snap.nextUnpaidBill {
                            HStack(spacing: 6) {
                                Image(systemName: nextBill.iconName)
                                    .foregroundStyle(.cyan)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Next: \(nextBill.name)")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text("Day \(nextBill.dayOfMonth) • \(BudgetSharedBridge.formatCurrency(nextBill.netAmount, privacyHidden: hidden))")
                                        .font(.system(size: 9))
                                        .foregroundStyle(.white.opacity(0.7))
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(8)
                            .background(Color.white.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }

                        Button(intent: QuickLogExpenseWidgetIntent(title: "Coffee", amount: 5.0, categoryHint: "Food")) {
                            Text("+CA$5")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(Color.cyan.opacity(0.35))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Button(intent: QuickLogExpenseWidgetIntent(title: "Groceries", amount: 25.0, categoryHint: "Food")) {
                            Text("+CA$25")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(Color.green.opacity(0.35))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: Lock Screen Accessory Views
    private var accessoryCircularView: some View {
        Group {
            if !snap.hasActiveData {
                Image(systemName: "dollarsign.circle")
                    .font(.title3)
            } else {
                Gauge(value: snap.overallProgress) {
                    Image(systemName: "dollarsign")
                } currentValueLabel: {
                    Text("\(Int(snap.overallProgress * 100))%")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                }
                .gaugeStyle(.accessoryCircular)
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
                    HStack {
                        Image(systemName: "chart.pie.fill")
                        Text("H² SAFE TODAY")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                    }
                    Text(BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: hidden))
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                    if let bill = snap.nextUnpaidBill {
                        Text("Next: \(bill.name) (Day \(bill.dayOfMonth))")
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
            return Text("H²: \(safe)/day • \(bill.name) d\(bill.dayOfMonth)")
        }
        return Text("H²: \(safe)/day safe")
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
                    Gauge(value: cat.progress) {
                        Image(systemName: cat.iconName)
                    } currentValueLabel: {
                        Text("\(Int(cat.rawPercentage))%")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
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
                LinearGradient(
                    colors: [Color(red: 0.02, green: 0.01, blue: 0.04), Color(red: 0.11, green: 0.04, blue: 0.22)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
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
                    .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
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
                .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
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
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: cat.iconName)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(cat.color)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Spacer()
                        Text("\(Int(cat.rawPercentage))%")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(cat.progress >= 0.9 ? .red : cat.color)
                    }

                    Text(cat.name)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    Text(BudgetSharedBridge.formatCurrency(cat.remaining, privacyHidden: hidden))
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(cat.remaining < 0 ? .red : .primary)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)

                    Text("remaining of \(BudgetSharedBridge.formatCurrency(cat.budgetLimit, privacyHidden: hidden, compact: true))")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    ProgressView(value: cat.progress)
                        .tint(cat.progress >= 0.9 ? .red : cat.color)
                }
            } else {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: cat.iconName)
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(cat.color)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            Text(cat.name)
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .lineLimit(1)
                        }

                        Spacer(minLength: 0)

                        Text(BudgetSharedBridge.formatCurrency(cat.remaining, privacyHidden: hidden))
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(cat.remaining < 0 ? .red : .primary)

                        Text("Spent \(BudgetSharedBridge.formatCurrency(cat.spent, privacyHidden: hidden)) of \(BudgetSharedBridge.formatCurrency(cat.budgetLimit, privacyHidden: hidden))")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)

                        ProgressView(value: cat.progress)
                            .tint(cat.progress >= 0.9 ? .red : cat.color)
                    }

                    VStack(spacing: 8) {
                        Gauge(value: cat.progress) {
                            EmptyView()
                        } currentValueLabel: {
                            Text("\(Int(cat.rawPercentage))%")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                        }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(cat.progress >= 0.9 ? .red : cat.color)

                        Button(intent: QuickLogExpenseWidgetIntent(
                            title: cat.name,
                            amount: quickAmt,
                            categoryId: cat.id,
                            categoryHint: cat.name
                        )) {
                            Text("+CA$\(Int(quickAmt))")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(cat.color)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(width: 86)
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
                    VStack(spacing: 1) {
                        Image(systemName: first.iconName)
                            .font(.system(size: 13, weight: .bold))
                        Text("D\(first.dayOfMonth)")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .widgetAccentable()
                    }
                } else if entry.snapshot.upcomingBills.isEmpty {
                    Image(systemName: "calendar.badge.plus")
                        .font(.title3)
                } else {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title3)
                        .widgetAccentable()
                }
            } else if family == .accessoryRectangular {
                if let first = entry.snapshot.nextUnpaidBill {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("DUE DAY \(first.dayOfMonth)", systemImage: first.iconName)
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
                    Label("\(first.name): \(BudgetSharedBridge.formatCurrency(first.netAmount, privacyHidden: hidden, compact: true)) (D\(first.dayOfMonth))", systemImage: "calendar.badge.clock")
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
                LinearGradient(
                    colors: [Color(red: 0.02, green: 0.01, blue: 0.04), Color(red: 0.11, green: 0.04, blue: 0.22)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }

    @ViewBuilder
    private func upcomingBillsStandardBody(hidden: Bool) -> some View {
        Group {
            if let first = entry.snapshot.nextUnpaidBill {
                if family == .systemSmall {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("NEXT BILL")
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(.orange)
                            Spacer()
                            Text("Day \(first.dayOfMonth)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(first.color.opacity(0.2))
                                .foregroundStyle(first.color)
                                .clipShape(Capsule())
                        }

                        Text(first.name)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .lineLimit(1)

                        Text(BudgetSharedBridge.formatCurrency(first.netAmount, privacyHidden: hidden))
                            .font(.system(size: 22, weight: .heavy, design: .rounded))

                        Spacer(minLength: 0)

                        Button(intent: MarkBillPaidWidgetIntent(billId: first.id, billName: first.name)) {
                            Label("Mark Paid", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(Color.green.opacity(0.2))
                                .foregroundStyle(.green)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("Upcoming Bills (\(unpaidBills.count))", systemImage: "calendar.badge.clock")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(.orange)
                            Spacer()
                            Button(intent: MarkBillPaidWidgetIntent(billId: first.id, billName: first.name)) {
                                Label("Pay \(first.name)", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.green.opacity(0.18))
                                    .foregroundStyle(.green)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        ForEach(unpaidBills.prefix(3)) { bill in
                            HStack(spacing: 8) {
                                Image(systemName: bill.iconName)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(bill.color)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                                Text(bill.name)
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .lineLimit(1)

                                Spacer()

                                Text("Day \(bill.dayOfMonth)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)

                                Text(BudgetSharedBridge.formatCurrency(bill.netAmount, privacyHidden: hidden))
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                            }
                        }
                    }
                }
            } else if entry.snapshot.upcomingBills.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "calendar.badge.plus")
                        .font(.system(size: 28))
                        .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
                    Text("No Upcoming Bills")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                    Text("Add bills in BUDget Plan")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.green)
                    Text("All Bills Paid!")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                    Text("You're clear for this cycle.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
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
                    Gauge(value: primary.progress) {
                        Image(systemName: primary.iconName)
                    } currentValueLabel: {
                        Text("\(Int(primary.progress * 100))%")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .widgetAccentable()
                } else {
                    Image(systemName: "star.fill")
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
                LinearGradient(
                    colors: [Color(red: 0.02, green: 0.01, blue: 0.04), Color(red: 0.11, green: 0.04, blue: 0.22)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }

    @ViewBuilder
    private func savingsStandardBody(goals: [WidgetGoalSnapshot], hidden: Bool) -> some View {
        Group {
            if let primary = goals.first {
                if family == .systemSmall {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: primary.iconName)
                                .foregroundStyle(primary.color)
                            Spacer()
                            Text("\(Int(primary.progress * 100))%")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(primary.color)
                        }

                        Text(primary.name)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .lineLimit(1)

                        Text(BudgetSharedBridge.formatCurrency(primary.currentAmount, privacyHidden: hidden))
                            .font(.system(size: 20, weight: .heavy, design: .rounded))

                        ProgressView(value: primary.progress)
                            .tint(primary.color)

                        Spacer(minLength: 0)

                        Button(intent: BoostSavingsGoalWidgetIntent(goalId: primary.id, goalName: primary.name, amount: 25)) {
                            Text("+CA$25 Boost")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(primary.color.opacity(0.2))
                                .foregroundStyle(primary.color)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Savings Milestones", systemImage: "star.circle.fill")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(.green)
                            Spacer()
                            Button(intent: BoostSavingsGoalWidgetIntent(goalId: primary.id, goalName: primary.name, amount: 25)) {
                                Text("+CA$25 \(primary.name)")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(primary.color.opacity(0.18))
                                    .foregroundStyle(primary.color)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        ForEach(goals.prefix(2)) { goal in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Label(goal.name, systemImage: goal.iconName)
                                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    Spacer()
                                    Text("\(BudgetSharedBridge.formatCurrency(goal.currentAmount, privacyHidden: hidden)) / \(BudgetSharedBridge.formatCurrency(goal.targetAmount, privacyHidden: hidden, compact: true))")
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .foregroundStyle(.secondary)
                                }
                                ProgressView(value: goal.progress)
                                    .tint(goal.color)
                            }
                        }
                    }
                }
            } else {
                Text("Add a Savings Goal in BUDget")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
