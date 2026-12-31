import AppIntents
import SwiftUI
import WidgetKit

enum WatchWidgetLook {
    static var fill: Color { Color(hexString: BudgetSharedBridge.accentHexes().fill) ?? .purple }
    static var glow: Color { Color(hexString: BudgetSharedBridge.accentHexes().glow) ?? .purple }
}

struct WatchSnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetBudgetSnapshot
    let isPrivacyMode: Bool
}

struct WatchSnapshotProvider: TimelineProvider {
    private func snapshotFor(_ isPreview: Bool) -> WidgetBudgetSnapshot {
        let saved = BudgetSharedBridge.loadSnapshot()
        let hasAny = saved.hasActiveData
            || (saved.totalAccountsCash ?? 0) > 0
            || (saved.totalAllDebt ?? 0) > 0
            || !saved.recentTransactions.isEmpty
            || !saved.upcomingBills.isEmpty
        return isPreview && !hasAny ? .placeholder : saved
    }

    func placeholder(in context: Context) -> WatchSnapshotEntry {
        WatchSnapshotEntry(date: Date(), snapshot: .placeholder, isPrivacyMode: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (WatchSnapshotEntry) -> Void) {
        completion(WatchSnapshotEntry(
            date: Date(),
            snapshot: snapshotFor(context.isPreview),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled()
        ))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchSnapshotEntry>) -> Void) {
        let entry = WatchSnapshotEntry(
            date: Date(),
            snapshot: BudgetSharedBridge.loadSnapshot(),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled()
        )
        let refresh = Calendar.current.date(byAdding: .minute, value: 20, to: Date()) ?? Date().addingTimeInterval(1200)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

/// Crisp vector Buddy face badge for Watch complications (no external image asset needed).
struct WatchBuddyBadge: View {
    enum Mood { case happy, smile, worried, asleep }
    let mood: Mood
    var tint: Color = WatchWidgetLook.glow

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
            context.fill(Path(ellipseIn: rect), with: .color(tint.opacity(0.24)))
            context.stroke(Path(ellipseIn: rect), with: .color(tint), lineWidth: 2)

            let cx = rect.midX
            let cy = rect.midY
            let r = rect.width * 0.5
            let ink = Color.white

            switch mood {
            case .asleep:
                for dx in [-r * 0.30, r * 0.30] {
                    var eye = Path()
                    eye.move(to: CGPoint(x: cx + dx - r * 0.14, y: cy - r * 0.12))
                    eye.addQuadCurve(
                        to: CGPoint(x: cx + dx + r * 0.14, y: cy - r * 0.12),
                        control: CGPoint(x: cx + dx, y: cy + r * 0.04)
                    )
                    context.stroke(eye, with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                context.fill(
                    Path(ellipseIn: CGRect(x: cx - r * 0.09, y: cy + r * 0.18, width: r * 0.18, height: r * 0.20)),
                    with: .color(ink)
                )
            case .worried:
                for dx in [-r * 0.28, r * 0.28] {
                    context.fill(
                        Path(ellipseIn: CGRect(x: cx + dx - r * 0.10, y: cy - r * 0.24, width: r * 0.20, height: r * 0.26)),
                        with: .color(ink)
                    )
                }
                var frown = Path()
                frown.move(to: CGPoint(x: cx - r * 0.24, y: cy + r * 0.32))
                frown.addQuadCurve(
                    to: CGPoint(x: cx + r * 0.24, y: cy + r * 0.32),
                    control: CGPoint(x: cx, y: cy + r * 0.14)
                )
                context.stroke(frown, with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            case .happy, .smile:
                for dx in [-r * 0.28, r * 0.28] {
                    context.fill(
                        Path(ellipseIn: CGRect(x: cx + dx - r * 0.10, y: cy - r * 0.24, width: r * 0.20, height: r * 0.26)),
                        with: .color(ink)
                    )
                }
                var smile = Path()
                smile.move(to: CGPoint(x: cx - r * 0.26, y: cy + r * 0.18))
                smile.addQuadCurve(
                    to: CGPoint(x: cx + r * 0.26, y: cy + r * 0.18),
                    control: CGPoint(x: cx, y: cy + r * 0.42)
                )
                context.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Crisp vector Bud (`¢`) clay sidekick badge for Watch savings goals & celebration complications.
struct WatchBudBadge: View {
    enum Mood { case cheer, hype }
    let mood: Mood
    var tint: Color = .mint
    var styleRaw: String? = nil
    var outfitRaw: String? = nil

    var body: some View {
        let hexes = BudgetSharedBridge.budPaletteHexes(styleRaw: styleRaw, outfitRaw: outfitRaw)
        let topCol = Color(hexString: hexes.top) ?? tint
        let midCol = Color(hexString: hexes.mid) ?? tint
        let deepCol = Color(hexString: hexes.deep) ?? tint
        let ink = hexes.darkInk ? Color(red: 0.08, green: 0.05, blue: 0.04) : Color.white

        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
            context.fill(
                Path(ellipseIn: rect),
                with: .radialGradient(
                    Gradient(colors: [topCol, midCol, deepCol]),
                    center: CGPoint(x: rect.minX + rect.width * 0.34, y: rect.minY + rect.height * 0.30),
                    startRadius: 1,
                    endRadius: rect.width * 0.65
                )
            )
            context.stroke(Path(ellipseIn: rect), with: .color(topCol.opacity(0.9)), lineWidth: 1.8)

            let cx = rect.midX
            let cy = rect.midY
            let r = rect.width * 0.5

            // Vertical stem caps of ¢
            let stemW = max(3, rect.width * 0.16)
            context.fill(Path(roundedRect: CGRect(x: cx - stemW * 0.5, y: rect.minY - 1, width: stemW, height: rect.height * 0.22), cornerRadius: stemW * 0.5), with: .color(midCol))
            context.fill(Path(roundedRect: CGRect(x: cx - stemW * 0.5, y: rect.maxY - rect.height * 0.20, width: stemW, height: rect.height * 0.22), cornerRadius: stemW * 0.5), with: .color(deepCol))

            for dx in [-r * 0.26, r * 0.26] {
                if mood == .hype {
                    var arc = Path()
                    arc.move(to: CGPoint(x: cx + dx - r * 0.13, y: cy - r * 0.12))
                    arc.addQuadCurve(
                        to: CGPoint(x: cx + dx + r * 0.13, y: cy - r * 0.12),
                        control: CGPoint(x: cx + dx, y: cy - r * 0.28)
                    )
                    context.stroke(arc, with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                } else {
                    context.fill(
                        Path(roundedRect: CGRect(x: cx + dx - r * 0.10, y: cy - r * 0.22, width: r * 0.20, height: r * 0.28), cornerRadius: r * 0.10),
                        with: .color(ink)
                    )
                }
            }

            var smile = Path()
            smile.move(to: CGPoint(x: cx - r * 0.26, y: cy + r * 0.16))
            smile.addQuadCurve(
                to: CGPoint(x: cx + r * 0.26, y: cy + r * 0.16),
                control: CGPoint(x: cx, y: cy + (mood == .hype ? r * 0.44 : r * 0.36))
            )
            context.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 2.1, lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 1. Watch Buddy & Safe-to-Spend Complication

struct WatchBuddySafeWidget: Widget {
    let kind = "WatchBuddySafeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchBuddySafeView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Buddy Safe Spend")
        .description("Buddy shows your safe daily spend limit and overall budget pace.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchBuddySafeView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var safeText: String {
        BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: hidden, compact: true)
    }
    private var mood: WatchBuddyBadge.Mood {
        let hour = Calendar.current.component(.hour, from: entry.date)
        if hour >= 22 || hour < 5 { return .asleep }
        if snap.overallProgress >= 0.95 { return .worried }
        return snap.safeToSpendToday > 0 ? .happy : .smile
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                Gauge(value: snap.overallProgress) {
                    WatchBuddyBadge(mood: mood)
                        .frame(width: 18, height: 18)
                } currentValueLabel: {
                    Text(safeText)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .minimumScaleFactor(0.6)
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(snap.overallProgress >= 0.9 ? .orange : WatchWidgetLook.glow)
                .widgetAccentable()
            case .accessoryCorner:
                ZStack {
                    AccessoryWidgetBackground()
                    WatchBuddyBadge(mood: mood)
                        .padding(5)
                }
                .widgetLabel {
                    Text("Safe \(safeText)/d")
                }
            case .accessoryRectangular:
                HStack(spacing: 8) {
                    WatchBuddyBadge(mood: mood)
                        .frame(width: 34, height: 34)
                        .widgetAccentable()
                    VStack(alignment: .leading, spacing: 1) {
                        Text("SAFE TODAY")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(.secondary)
                        Text(BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: hidden))
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .widgetAccentable()
                        Text("\(Int(snap.overallProgress * 100))% budget used")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            case .accessoryInline:
                Label("Safe \(safeText)/day · \(Int(snap.overallProgress * 100))%", systemImage: "sparkles")
            @unknown default:
                Text(safeText)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/today"))
    }
}

// MARK: - 2. Watch Configurable Accounts, Cash & Cards Complication

private struct WatchCashEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetBudgetSnapshot
    let isPrivacyMode: Bool
    var focus: WatchWalletFocus = .totalCash
    var selectedAccount: WatchWalletAccountEntity? = nil
    var hideAmounts: Bool = false
}

private struct WatchCashProvider: AppIntentTimelineProvider {
    private func snapshotFor(_ isPreview: Bool) -> WidgetBudgetSnapshot {
        let saved = BudgetSharedBridge.loadSnapshot()
        let hasAny = saved.hasActiveData
            || (saved.totalAccountsCash ?? 0) > 0
            || (saved.totalAllDebt ?? 0) > 0
            || !saved.recentTransactions.isEmpty
            || !saved.upcomingBills.isEmpty
        return isPreview && !hasAny ? .placeholder : saved
    }

    func placeholder(in context: Context) -> WatchCashEntry {
        WatchCashEntry(date: Date(), snapshot: .placeholder, isPrivacyMode: false)
    }

    func snapshot(for configuration: WatchCashWidgetConfigIntent, in context: Context) async -> WatchCashEntry {
        let effectiveFocus: WatchWalletFocus = configuration.account != nil ? .specificAccount : configuration.focus
        return WatchCashEntry(
            date: Date(),
            snapshot: snapshotFor(context.isPreview),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled(),
            focus: effectiveFocus,
            selectedAccount: configuration.account,
            hideAmounts: configuration.hideAmounts
        )
    }

    func recommendations() -> [AppIntentRecommendation<WatchCashWidgetConfigIntent>] {
        [
            AppIntentRecommendation(intent: WatchCashWidgetConfigIntent(focus: .totalCash), description: "All Accounts Cash"),
            AppIntentRecommendation(intent: WatchCashWidgetConfigIntent(focus: .kohoSpendable), description: "KOHO Spendable"),
            AppIntentRecommendation(intent: WatchCashWidgetConfigIntent(focus: .totalDebt), description: "Total Debt"),
            AppIntentRecommendation(intent: WatchCashWidgetConfigIntent(focus: .netWorth), description: "Net Worth")
        ]
    }

    func timeline(for configuration: WatchCashWidgetConfigIntent, in context: Context) async -> Timeline<WatchCashEntry> {
        let effectiveFocus: WatchWalletFocus = configuration.account != nil ? .specificAccount : configuration.focus
        let entry = WatchCashEntry(
            date: Date(),
            snapshot: BudgetSharedBridge.loadSnapshot(),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled(),
            focus: effectiveFocus,
            selectedAccount: configuration.account,
            hideAmounts: configuration.hideAmounts
        )
        let refresh = Calendar.current.date(byAdding: .minute, value: 20, to: Date()) ?? Date().addingTimeInterval(1200)
        return Timeline(entries: [entry], policy: .after(refresh))
    }
}

struct WatchCashAccountsWidget: Widget {
    let kind = "WatchCashAccountsWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: WatchCashWidgetConfigIntent.self, provider: WatchCashProvider()) { entry in
            WatchCashAccountsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Accounts & Card Cash")
        .description("Pick Total Cash, KOHO Spendable, Debt, Net Worth, or a specific account on Apple Watch.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchCashAccountsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchCashEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode || entry.hideAmounts }

    private var matchedAccount: WidgetAccountBalanceSummary? {
        guard let acct = entry.selectedAccount else { return snap.accountSummaries?.first }
        return snap.accountSummaries?.first(where: { $0.id.uuidString == acct.id }) ?? snap.accountSummaries?.first
    }

    private var displayTitle: String {
        switch entry.focus {
        case .totalCash: return "ALL CASH"
        case .kohoSpendable: return "KOHO SPEND"
        case .totalDebt: return "TOTAL DEBT"
        case .netWorth: return "NET WORTH"
        case .specificAccount: return (matchedAccount?.name ?? entry.selectedAccount?.name ?? "ACCOUNT").uppercased()
        }
    }

    private var displayIcon: String {
        switch entry.focus {
        case .totalCash: return "banknote.fill"
        case .kohoSpendable: return "creditcard.fill"
        case .totalDebt: return "chart.line.downtrend.xyaxis"
        case .netWorth: return "building.columns.fill"
        case .specificAccount: return (matchedAccount?.isCredit ?? false) ? "creditcard.fill" : "banknote.fill"
        }
    }

    private var displayTint: Color {
        switch entry.focus {
        case .totalCash: return .green
        case .kohoSpendable: return .teal
        case .totalDebt: return .orange
        case .netWorth: return WatchWidgetLook.glow
        case .specificAccount: return (matchedAccount?.isCredit ?? false) ? .orange : .green
        }
    }

    private var displayAmount: Double {
        switch entry.focus {
        case .totalCash: return snap.resolvedAccountsCash
        case .kohoSpendable: return snap.kohoSpendable ?? snap.resolvedAccountsCash
        case .totalDebt: return max(0, snap.resolvedAllDebt)
        case .netWorth: return snap.resolvedAccountsCash - max(0, snap.resolvedAllDebt)
        case .specificAccount: return matchedAccount?.balance ?? snap.topAccountBalance ?? snap.resolvedAccountsCash
        }
    }

    private var compactValue: String {
        BudgetSharedBridge.formatLockScreenCurrency(displayAmount, privacyHidden: hidden)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: displayIcon)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(displayTint)
                        Text(entry.focus == .specificAccount ? String(displayTitle.prefix(5)) : (entry.focus == .totalDebt ? "Debt" : (entry.focus == .netWorth ? "Net" : "Cash")))
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        Text(compactValue)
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
                    Image(systemName: displayIcon)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(displayTint)
                        .widgetAccentable()
                }
                .widgetLabel {
                    Text("\(displayTitle.capitalized) \(compactValue)")
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Label(displayTitle, systemImage: displayIcon)
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(displayTint)
                            .lineLimit(1)
                            .widgetAccentable()
                        Spacer(minLength: 4)
                        Button(intent: ToggleWatchPrivacyModeIntent()) {
                            Image(systemName: hidden ? "eye.slash.fill" : "eye.fill")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .buttonStyle(.plain)
                    }
                    Text(BudgetSharedBridge.formatCurrency(displayAmount, privacyHidden: hidden))
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let matched = matchedAccount, entry.focus == .specificAccount {
                        Text(matched.last4.isEmpty ? (matched.isCredit ? "Credit Balance" : "Available Balance") : "•••• \(matched.last4)")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    } else if let topName = snap.topAccountName, let topBal = snap.topAccountBalance {
                        Text("\(topName) \(BudgetSharedBridge.formatCurrency(topBal, privacyHidden: hidden, compact: true))")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Cards \(BudgetSharedBridge.formatCurrency(snap.totalCardCashAvailable ?? displayAmount, privacyHidden: hidden, compact: true))")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("\(displayTitle.capitalized) \(compactValue)", systemImage: displayIcon)
            @unknown default:
                Text(compactValue)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/cards"))
    }
}

// MARK: - 3. Watch Debt Guard Complication

struct WatchDebtGuardWidget: Widget {
    let kind = "WatchDebtGuardWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchDebtGuardView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Total Debt Guard")
        .description("Remaining loans and credit card debt plus monthly debt commitment.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchDebtGuardView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var debtTotal: Double { max(0, snap.resolvedAllDebt) }
    private var compactDebt: String {
        debtTotal <= 0 ? "$0" : BudgetSharedBridge.formatCurrency(debtTotal, privacyHidden: hidden, compact: true)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 1) {
                        Image(systemName: debtTotal <= 0 ? "checkmark.seal.fill" : "chart.line.downtrend.xyaxis")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(debtTotal <= 0 ? .green : .orange)
                        Text(compactDebt)
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .minimumScaleFactor(0.6)
                    }
                    .padding(3)
                }
                .widgetAccentable()
            case .accessoryCorner:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: debtTotal <= 0 ? "checkmark.seal.fill" : "creditcard.trianglebadge.exclamationmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(debtTotal <= 0 ? .green : .orange)
                        .widgetAccentable()
                }
                .widgetLabel {
                    Text(debtTotal <= 0 ? "Debt Free" : "Debt \(compactDebt)")
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("TOTAL DEBT", systemImage: "chart.line.downtrend.xyaxis")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(debtTotal <= 0 ? .green : .orange)
                        .widgetAccentable()
                    Text(debtTotal <= 0 ? "Debt Free" : BudgetSharedBridge.formatCurrency(debtTotal, privacyHidden: hidden))
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("\(BudgetSharedBridge.formatCurrency(snap.planTotalDebt, privacyHidden: hidden, compact: true))/mo · \(snap.activeDebtCount ?? 0) active")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label(debtTotal <= 0 ? "Debt Free" : "Debt \(compactDebt)", systemImage: "creditcard.trianglebadge.exclamationmark")
            @unknown default:
                Text(compactDebt)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/cards"))
    }
}

// MARK: - 4. Watch Net Balance & Recent Transactions Complication

struct WatchTransactionsWidget: Widget {
    let kind = "WatchTransactionsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchTransactionsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Balance & Recent Activity")
        .description("Net cycle balance and your most recent expense or deposit.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchTransactionsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var latest: WidgetTransactionSnapshot? { snap.recentTransactions.first }
    private var netCompact: String {
        BudgetSharedBridge.formatCurrency(snap.netBalance, privacyHidden: hidden, compact: true)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 1) {
                        Image(systemName: latest?.categoryIcon ?? "list.bullet.rectangle")
                            .font(.system(size: 12, weight: .bold))
                        Text(netCompact)
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .minimumScaleFactor(0.6)
                    }
                    .padding(3)
                }
                .widgetAccentable()
            case .accessoryCorner:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "arrow.up.arrow.down.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .widgetAccentable()
                }
                .widgetLabel {
                    Text("Net \(netCompact)")
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("NET BALANCE", systemImage: "dollarsign.circle.fill")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(WatchWidgetLook.glow)
                        .widgetAccentable()
                    Text(BudgetSharedBridge.formatCurrency(snap.netBalance, privacyHidden: hidden))
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let latest {
                        Text("\(latest.title) · \(latest.isIncome ? "+" : "−")\(BudgetSharedBridge.formatCurrency(latest.amount, privacyHidden: hidden, compact: true))")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Tap to log on Watch")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                if let latest {
                    Label("\(latest.title) \(BudgetSharedBridge.formatCurrency(latest.amount, privacyHidden: hidden, compact: true))", systemImage: "receipt.fill")
                } else {
                    Label("Net \(netCompact)", systemImage: "dollarsign.circle.fill")
                }
            @unknown default:
                Text(netCompact)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/log"))
    }
}
