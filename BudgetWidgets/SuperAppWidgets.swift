import AppIntents
import SwiftUI
import WidgetKit

// MARK: - 1. All-Account Money, Debt & Recent Transactions Widget (Configurable)

struct MoneyDebtTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetBudgetSnapshot
    let isPrivacyMode: Bool
    var focus: WidgetWalletFocus = .totalCash
    var selectedAccountId: String? = nil
}

struct MoneyDebtTransactionsProvider: AppIntentTimelineProvider {
    private func snapshotFor(_ isPreview: Bool) -> WidgetBudgetSnapshot {
        let saved = BudgetSharedBridge.loadSnapshot()
        return (isPreview && !saved.hasActiveData) ? .placeholder : saved
    }

    func placeholder(in context: Context) -> MoneyDebtTimelineEntry {
        MoneyDebtTimelineEntry(date: Date(), snapshot: .placeholder, isPrivacyMode: false)
    }

    func snapshot(for configuration: MoneyDebtWidgetConfigIntent, in context: Context) async -> MoneyDebtTimelineEntry {
        let effectiveFocus: WidgetWalletFocus = configuration.account != nil ? .specificAccount : configuration.focus
        return MoneyDebtTimelineEntry(
            date: Date(),
            snapshot: snapshotFor(context.isPreview),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled() || configuration.hideAmounts,
            focus: effectiveFocus,
            selectedAccountId: configuration.account?.id
        )
    }

    func timeline(for configuration: MoneyDebtWidgetConfigIntent, in context: Context) async -> Timeline<MoneyDebtTimelineEntry> {
        let effectiveFocus: WidgetWalletFocus = configuration.account != nil ? .specificAccount : configuration.focus
        let entry = MoneyDebtTimelineEntry(
            date: Date(),
            snapshot: BudgetSharedBridge.loadSnapshot(),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled() || configuration.hideAmounts,
            focus: effectiveFocus,
            selectedAccountId: configuration.account?.id
        )
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        return Timeline(entries: [entry], policy: .after(next))
    }
}

struct MoneyDebtTransactionsWidget: Widget {
    let kind = "MoneyDebtTransactionsWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: MoneyDebtWidgetConfigIntent.self, provider: MoneyDebtTransactionsProvider()) { entry in
            MoneyDebtTransactionsWidgetView(entry: entry)
        }
        .configurationDisplayName("Money, Debt & Activity")
        .description("Total cash, debt, net worth, or a specific bank card balance & latest transactions. Long-press and tap Edit Widget to customize.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        #endif
    }
}

struct MoneyDebtTransactionsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MoneyDebtTimelineEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var cashTotal: Double { snap.resolvedAccountsCash }
    private var debtTotal: Double { snap.resolvedAllDebt }
    private var netWorthAfterDebt: Double { cashTotal - debtTotal }

    private var resolvedAccount: WidgetAccountBalanceSummary? {
        guard let accounts = snap.accountSummaries, !accounts.isEmpty else { return nil }
        if let id = entry.selectedAccountId,
           let match = accounts.first(where: { $0.id.uuidString == id }) {
            return match
        }
        return accounts.first
    }

    private var primaryHeadlineAmount: Double {
        switch entry.focus {
        case .totalCash: return cashTotal
        case .totalDebt: return debtTotal
        case .netWorth: return netWorthAfterDebt
        case .kohoSpendable: return snap.kohoSpendable ?? cashTotal
        case .specificAccount: return resolvedAccount?.balance ?? cashTotal
        }
    }

    private var primaryEyebrow: String {
        switch entry.focus {
        case .totalCash: return "CASH & DEBT"
        case .totalDebt: return "TOTAL DEBT"
        case .netWorth: return "NET WORTH"
        case .kohoSpendable: return "KOHO SPEND"
        case .specificAccount:
            return (resolvedAccount?.name ?? "ACCOUNT").uppercased()
        }
    }

    private var primaryShortLabel: String {
        switch entry.focus {
        case .totalCash: return "Cash"
        case .totalDebt: return "Debt"
        case .netWorth: return "Net"
        case .kohoSpendable: return "KOHO"
        case .specificAccount:
            let name = resolvedAccount?.name ?? "Card"
            return String(name.prefix(6))
        }
    }

    private var primaryIcon: String {
        switch entry.focus {
        case .totalCash: return "banknote.fill"
        case .totalDebt: return "creditcard.trianglebadge.exclamationmark"
        case .netWorth: return "chart.line.uptrend.xyaxis"
        case .kohoSpendable: return "creditcard.fill"
        case .specificAccount: return (resolvedAccount?.isCredit ?? false) ? "creditcard.fill" : "banknote.fill"
        }
    }

    private var secondaryLabelText: String {
        switch entry.focus {
        case .totalDebt:
            return "Cash \(BudgetSharedBridge.formatCurrency(cashTotal, privacyHidden: hidden, compact: true))"
        case .netWorth:
            return "Cash \(BudgetSharedBridge.formatCurrency(cashTotal, privacyHidden: hidden, compact: true)) · Debt \(BudgetSharedBridge.formatCurrency(debtTotal, privacyHidden: hidden, compact: true))"
        case .kohoSpendable:
            let cover = snap.kohoCoverRemaining ?? 0
            return cover > 0 ? "Cover \(BudgetSharedBridge.formatCurrency(cover, privacyHidden: hidden, compact: true))" : "Debt \(BudgetSharedBridge.formatCurrency(debtTotal, privacyHidden: hidden, compact: true))"
        case .specificAccount:
            if let acct = resolvedAccount {
                let tail = acct.last4.isEmpty ? "" : " •\(acct.last4)"
                return "\(acct.isCredit ? "Card Debt" : "Available")\(tail)"
            }
            return "Debt \(BudgetSharedBridge.formatCurrency(debtTotal, privacyHidden: hidden, compact: true))"
        case .totalCash:
            return "Debt \(BudgetSharedBridge.formatCurrency(debtTotal, privacyHidden: hidden, compact: true))"
        }
    }

    private var isHome: Bool {
        family == .systemSmall || family == .systemMedium || family == .systemLarge
    }

    var body: some View {
        content
            .privacySensitive()
            .widgetURL(URL(string: "budgetapp://tab/wallet"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: debtTotal > cashTotal ? .slow : .money, buddyOpacity: 0.24, orbOpacity: 0.22)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        #if os(iOS)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: primaryIcon)
                        .font(.system(size: 12, weight: .semibold))
                    Text(primaryShortLabel)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                    Text(BudgetSharedBridge.formatLockScreenCurrency(primaryHeadlineAmount, privacyHidden: hidden))
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .padding(4)
            }
            .accessibilityElement(children: .combine)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(primaryEyebrow, systemImage: primaryIcon)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text("\(primaryShortLabel) \(BudgetSharedBridge.formatCurrency(primaryHeadlineAmount, privacyHidden: hidden, compact: true))")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                Text("\(secondaryLabelText) · \(snap.recentTransactions.first?.title ?? "No tx")")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            Label(
                "\(primaryShortLabel) \(BudgetSharedBridge.formatCurrency(primaryHeadlineAmount, privacyHidden: hidden, compact: true)) · \(secondaryLabelText)",
                systemImage: primaryIcon
            )
        #endif
        case .systemLarge:
            largeView
        case .systemMedium:
            mediumView
        default:
            smallView
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                BuddyHeroEyebrow(title: primaryEyebrow, systemImage: primaryIcon, tint: entry.focus == .totalDebt ? .orange : .green)
                Spacer()
                Button(intent: TogglePrivacyModeButtonIntent()) {
                    Image(systemName: hidden ? "eye.slash.fill" : "eye.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(5)
                        .background(Color.white.opacity(0.14), in: .circle)
                }
                .buttonStyle(.plain)
            }

            Text(BudgetSharedBridge.formatCurrency(primaryHeadlineAmount, privacyHidden: hidden))
                .font(.system(size: 23, weight: .heavy, design: .rounded))
                .foregroundStyle(entry.focus == .totalDebt && primaryHeadlineAmount > 0 ? .orange : .white)
                .lineLimit(1)
                .minimumScaleFactor(0.65)

            Text(secondaryLabelText)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)

            Spacer(minLength: 0)

            if let latest = snap.recentTransactions.first {
                HStack(spacing: 5) {
                    Image(systemName: latest.categoryIcon)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(latest.color)
                    Text(latest.title)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text((latest.isIncome ? "+" : "−") + BudgetSharedBridge.formatCurrency(latest.amount, privacyHidden: hidden, compact: true))
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(latest.isIncome ? .green : .white)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.12), in: .capsule)
            } else {
                BuddyHeroPill(title: "Add Entry", systemImage: "plus")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var mediumView: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    BuddyHeroEyebrow(title: primaryEyebrow, systemImage: primaryIcon, tint: entry.focus == .totalDebt ? .orange : .green)
                    Spacer()
                    Button(intent: TogglePrivacyModeButtonIntent()) {
                        Image(systemName: hidden ? "eye.slash.fill" : "eye.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(4)
                            .background(Color.white.opacity(0.14), in: .circle)
                    }
                    .buttonStyle(.plain)
                }

                Text(BudgetSharedBridge.formatCurrency(primaryHeadlineAmount, privacyHidden: hidden))
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(entry.focus == .totalDebt && primaryHeadlineAmount > 0 ? .orange : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.62)

                HStack(spacing: 6) {
                    Label(
                        secondaryLabelText,
                        systemImage: entry.focus == .totalDebt ? "banknote.fill" : "creditcard.trianglebadge.exclamationmark"
                    )
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(debtTotal > 0 ? Color.orange : Color.green)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background((debtTotal > 0 ? Color.orange : Color.green).opacity(0.18), in: .capsule)
                    .lineLimit(1)
                }

                Spacer(minLength: 0)

                if let entries = snap.quickEntries, let first = entries.first {
                    Button(intent: QuickLogExpenseWidgetIntent(entry: first)) {
                        BuddyHeroPill(
                            title: BudgetSharedBridge.formatQuickButton(first.amount, labelSuffix: first.title, privacyHidden: hidden),
                            systemImage: first.icon,
                            fill: WidgetLook.fill.opacity(0.45)
                        )
                    }
                    .buttonStyle(.plain)
                } else if let url = URL(string: "budgetapp://tab/add") {
                    Link(destination: url) {
                        BuddyHeroPill(title: "Log Entry", systemImage: "plus", fill: WidgetLook.fill.opacity(0.45))
                    }
                }
            }
            .frame(maxWidth: 146, alignment: .leading)

            BuddyHeroCard(cornerRadius: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("RECENT")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundStyle(WidgetLook.glow)
                        Spacer()
                        if let acctCount = snap.accountCount, acctCount > 0 {
                            Text("\(acctCount) acct\(acctCount == 1 ? "" : "s")")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                    }

                    if snap.recentTransactions.isEmpty {
                        Spacer(minLength: 0)
                        Text("No recent entries")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.65))
                        Spacer(minLength: 0)
                    } else {
                        ForEach(snap.recentTransactions.prefix(3)) { tx in
                            HStack(spacing: 6) {
                                Image(systemName: tx.categoryIcon)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(tx.color)
                                    .frame(width: 16)
                                Text(tx.title)
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text((tx.isIncome ? "+" : "−") + BudgetSharedBridge.formatCurrency(tx.amount, privacyHidden: hidden, compact: true))
                                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(tx.isIncome ? .green : .white.opacity(0.92))
                            }
                        }
                    }
                }
            }
        }
    }

    private var largeView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    BuddyHeroEyebrow(title: "ALL ACCOUNTS · \(primaryEyebrow)", systemImage: primaryIcon, tint: entry.focus == .totalDebt ? .orange : .green)
                    Text(BudgetSharedBridge.formatCurrency(primaryHeadlineAmount, privacyHidden: hidden))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Text("Total Cash \(BudgetSharedBridge.formatCurrency(cashTotal, privacyHidden: hidden, compact: true)) · Net after debt \(BudgetSharedBridge.formatCurrency(netWorthAfterDebt, privacyHidden: hidden, compact: true))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 4) {
                    Button(intent: TogglePrivacyModeButtonIntent()) {
                        BuddyHeroPill(title: hidden ? "Hidden" : "Visible", systemImage: hidden ? "eye.slash.fill" : "eye.fill")
                    }
                    .buttonStyle(.plain)
                    Text("Debt: \(BudgetSharedBridge.formatCurrency(debtTotal, privacyHidden: hidden, compact: true))")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(debtTotal > 0 ? .orange : .green)
                }
            }

            if let accounts = snap.accountSummaries, !accounts.isEmpty {
                HStack(spacing: 8) {
                    ForEach(accounts.prefix(3)) { acct in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Circle().fill(acct.color).frame(width: 6, height: 6)
                                Text(acct.name)
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.8))
                                    .lineLimit(1)
                            }
                            Text((acct.isCredit ? "−" : "") + BudgetSharedBridge.formatCurrency(acct.balance, privacyHidden: hidden, compact: true))
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .foregroundStyle(acct.isCredit ? .orange : .white)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 11, style: .continuous))
                    }
                }
            }

            BuddyHeroCard(cornerRadius: 14) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("RECENT TRANSACTIONS")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundStyle(WidgetLook.glow)
                        Spacer()
                        Text("Safe today \(BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: hidden, compact: true))")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.green)
                    }
                    if snap.recentTransactions.isEmpty {
                        Text("Tap Log Entry below to record your first transaction.")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.68))
                    } else {
                        ForEach(snap.recentTransactions.prefix(4)) { tx in
                            HStack(spacing: 8) {
                                Image(systemName: tx.categoryIcon)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(tx.color.opacity(0.85), in: .rect(cornerRadius: 6, style: .continuous))
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(tx.title)
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(tx.categoryName)
                                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                                Spacer(minLength: 4)
                                Text((tx.isIncome ? "+" : "−") + BudgetSharedBridge.formatCurrency(tx.amount, privacyHidden: hidden))
                                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(tx.isIncome ? .green : .white)
                            }
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                if let entries = snap.quickEntries, !entries.isEmpty {
                    QuickLogRow(entries: entries, hidden: hidden, limit: 2, showsNames: true)
                }
                if let url = URL(string: "budgetapp://tab/add") {
                    Link(destination: url) {
                        BuddyHeroPill(title: "New Entry", systemImage: "plus", fill: WidgetLook.fill.opacity(0.6))
                    }
                }
            }
        }
    }
}

// MARK: - 2. Clock Pro Widget (Configurable Analog Dial + World Clocks + Live Timers + Next Alarm)

struct ClockWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetClockSnapshot
    let featuredIndex: Int
    var configuredCity: WidgetClockCityPayload? = nil
    var showDial: Bool = true
    var showTimerAndAlarm: Bool = true
    var clockStyle: ClockWidgetStyleChoice = .studioDefault
}

struct ClockProProvider: AppIntentTimelineProvider {
    private func snapshotOrSample(isPreview: Bool) -> WidgetClockSnapshot {
        if let saved = ClockSharedBridge.load(), !saved.cities.isEmpty {
            return saved
        }
        return isPreview ? .placeholder : .placeholder
    }

    private func resolvedCity(from config: ClockProWidgetConfigIntent) -> WidgetClockCityPayload? {
        guard let city = config.city, city.id != "__featured__" else { return nil }
        return WidgetClockCityPayload(name: city.name, identifier: city.identifier)
    }

    func placeholder(in context: Context) -> ClockWidgetEntry {
        ClockWidgetEntry(date: Date(), snapshot: .placeholder, featuredIndex: 0)
    }

    func snapshot(for configuration: ClockProWidgetConfigIntent, in context: Context) async -> ClockWidgetEntry {
        ClockWidgetEntry(
            date: Date(),
            snapshot: snapshotOrSample(isPreview: context.isPreview),
            featuredIndex: ClockSharedBridge.featuredCityIndex(),
            configuredCity: resolvedCity(from: configuration),
            showDial: configuration.showDial,
            showTimerAndAlarm: configuration.showTimerAndAlarm,
            clockStyle: configuration.clockStyle
        )
    }

    func timeline(for configuration: ClockProWidgetConfigIntent, in context: Context) async -> Timeline<ClockWidgetEntry> {
        let now = Date()
        let snap = ClockSharedBridge.load() ?? .placeholder
        let idx = ClockSharedBridge.featuredCityIndex()
        let picked = resolvedCity(from: configuration)
        let cal = Calendar.current
        let minuteDates = (0..<12).compactMap { cal.date(byAdding: .minute, value: $0 * 5, to: now) }
        let entries = minuteDates.map {
            ClockWidgetEntry(
                date: $0,
                snapshot: snap,
                featuredIndex: idx,
                configuredCity: picked,
                showDial: configuration.showDial,
                showTimerAndAlarm: configuration.showTimerAndAlarm,
                clockStyle: configuration.clockStyle
            )
        }
        return Timeline(entries: entries, policy: .atEnd)
    }
}

struct ClockProWidget: Widget {
    let kind = "ClockProWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ClockProWidgetConfigIntent.self, provider: ClockProProvider()) { entry in
            ClockProWidgetView(entry: entry)
        }
        .configurationDisplayName("Clock, World & Timers")
        .description("Analog clock dial, world cities, next alarm, and 1-tap focus timers. Long-press and tap Edit Widget to pick a city.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        #endif
    }
}

private struct WidgetAnalogDial: View {
    let date: Date
    let timeZone: TimeZone
    var tint: Color = WidgetLook.glow
    var theme: WidgetClockDialTheme = .appTheme
    var lightCapable: Bool = false

    var body: some View {
        let lightSurface = lightCapable && WidgetLook.isLightThemeConfigured
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let r = min(rect.width, rect.height) / 2

            let rimColor: Color = switch theme {
            case .romanLuxe: Color(red: 0.85, green: 0.56, blue: 0.31)
            case .obsidianMinimal: lightSurface ? Color(red: 0.12, green: 0.14, blue: 0.20) : .white.opacity(0.65)
            case .solarNeon: Color(red: 0.16, green: 0.72, blue: 0.52)
            case .appTheme: tint
            }
            let bgFill: Color = theme == .romanLuxe
                ? Color(red: 0.22, green: 0.12, blue: 0.05).opacity(lightSurface ? 0.12 : 0.55)
                : theme == .solarNeon
                ? rimColor.opacity(0.14)
                : (lightSurface ? Color.black.opacity(0.06) : Color.white.opacity(0.08))

            context.fill(Path(ellipseIn: rect), with: .color(bgFill))
            context.stroke(Path(ellipseIn: rect), with: .color(rimColor.opacity(0.8)), lineWidth: theme == .romanLuxe ? 2.4 : 2.0)

            let defaultInk = lightSurface ? Color(red: 0.10, green: 0.12, blue: 0.18) : Color.white
            for tick in 0..<12 {
                let angle = Double(tick) * .pi / 6 - .pi / 2
                let innerRatio = (theme == .obsidianMinimal && tick % 3 != 0) ? 0.84 : 0.76
                let inner = CGPoint(x: center.x + cos(angle) * (r * innerRatio), y: center.y + sin(angle) * (r * innerRatio))
                let outer = CGPoint(x: center.x + cos(angle) * (r * 0.92), y: center.y + sin(angle) * (r * 0.92))
                var p = Path()
                p.move(to: inner)
                p.addLine(to: outer)
                let tickColor: Color = theme == .romanLuxe ? rimColor : defaultInk
                context.stroke(p, with: .color(tickColor.opacity(tick % 3 == 0 ? 0.95 : 0.45)), lineWidth: tick % 3 == 0 ? 2.1 : 1.0)
            }

            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = timeZone
            let hour = Double(cal.component(.hour, from: date) % 12)
            let minute = Double(cal.component(.minute, from: date))

            let hourAngle = (hour + minute / 60.0) * (.pi / 6) - .pi / 2
            var hourPath = Path()
            hourPath.move(to: center)
            hourPath.addLine(to: CGPoint(x: center.x + cos(hourAngle) * (r * 0.52), y: center.y + sin(hourAngle) * (r * 0.52)))
            context.stroke(hourPath, with: .color(theme == .romanLuxe && !lightSurface ? Color(red: 0.98, green: 0.82, blue: 0.62) : defaultInk), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))

            let minuteAngle = minute * (.pi / 30) - .pi / 2
            var minPath = Path()
            minPath.move(to: center)
            minPath.addLine(to: CGPoint(x: center.x + cos(minuteAngle) * (r * 0.76), y: center.y + sin(minuteAngle) * (r * 0.76)))
            context.stroke(minPath, with: .color(rimColor), style: StrokeStyle(lineWidth: 2.1, lineCap: .round))

            context.fill(Path(ellipseIn: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)), with: .color(rimColor))
        }
    }
}

struct ClockProWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ClockWidgetEntry

    private var cities: [WidgetClockCityPayload] {
        entry.snapshot.cities.isEmpty ? WidgetClockSnapshot.placeholder.cities : entry.snapshot.cities
    }

    private var featuredCity: WidgetClockCityPayload {
        entry.configuredCity ?? cities[entry.featuredIndex % cities.count]
    }

    private var featuredTZ: TimeZone {
        TimeZone(identifier: featuredCity.identifier) ?? .current
    }

    private var effectiveStyle: WidgetStudioConfig.ClockStyle {
        switch entry.clockStyle {
        case .studioDefault: return WidgetLook.studio.clockStyle
        case .appleDialAndCities: return .appleDialAndCities
        case .boldDigital: return .boldDigital
        case .standByDesk: return .standByDesk
        case .dualWorld: return .dualWorld
        }
    }

    private func formattedClock(in id: String, date: Date) -> String {
        let tz = TimeZone(identifier: id) ?? .current
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.timeZone = tz
        return date.formatted(style)
    }

    private func hourOffsetLabel(for id: String, at date: Date) -> String {
        let tz = TimeZone(identifier: id) ?? .current
        let delta = (tz.secondsFromGMT(for: date) - TimeZone.current.secondsFromGMT(for: date)) / 3600
        if delta == 0 { return "Local" }
        return delta > 0 ? "+\(delta)h" : "\(delta)h"
    }

    private var isHome: Bool {
        family == .systemSmall || family == .systemMedium || family == .systemLarge
    }

    private var ink: Color { WidgetLook.ink(lightCapable: true) }
    private var subInk: Color { WidgetLook.secondaryInk(lightCapable: true) }
    private var cardFill: Color { WidgetLook.cardFill(lightCapable: true) }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tool/clock"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: .night, buddyOpacity: 0.20, orbOpacity: 0.24, lightCapable: true)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        #if os(iOS)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text(BudgetSharedBridge.shortCityCode(featuredCity.name))
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                    Text(formattedClock(in: featuredCity.identifier, date: entry.date))
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .padding(4)
            }
            .accessibilityElement(children: .combine)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(featuredCity.name.uppercased(), systemImage: "clock.fill")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                Text(formattedClock(in: featuredCity.identifier, date: entry.date))
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                if entry.showTimerAndAlarm, let alarmDate = entry.snapshot.nextAlarmDate {
                    Text("Alarm \(alarmDate.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                } else if entry.showTimerAndAlarm, let timer = entry.snapshot.activeTimer, timer.isRunning, let end = timer.endDate, end > entry.date {
                    Text("\(timer.label) · \(Text(timerInterval: entry.date...end, countsDown: true))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                } else {
                    Text("\(hourOffsetLabel(for: featuredCity.identifier, at: entry.date)) · World Clock")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            if entry.showTimerAndAlarm, let timer = entry.snapshot.activeTimer, timer.isRunning, let end = timer.endDate, end > entry.date {
                Label("\(timer.label) \(timer.endDate.map { $0.formatted(date: .omitted, time: .shortened) } ?? "")", systemImage: "timer")
            } else {
                Label("\(featuredCity.name) \(formattedClock(in: featuredCity.identifier, date: entry.date))", systemImage: "clock.fill")
            }
        #endif
        case .systemLarge:
            largeView
        case .systemMedium:
            if effectiveStyle == .dualWorld {
                worldGridMediumView
            } else if effectiveStyle == .boldDigital || effectiveStyle == .standByDesk {
                boldDigitalMediumView
            } else {
                mediumView
            }
        default:
            if effectiveStyle == .boldDigital || effectiveStyle == .standByDesk {
                boldDigitalSmallView
            } else if effectiveStyle == .dualWorld {
                worldGridSmallView
            } else {
                smallView
            }
        }
    }

    private var themeAccent: Color {
        if WidgetLook.isLightThemeConfigured {
            return (WidgetLook.isPlainBlack || WidgetLook.isPlainWhite) ? Color.blue : WidgetLook.fill
        }
        return WidgetLook.isPlainBlack || WidgetLook.isPlainWhite ? .orange : WidgetLook.glow
    }

    private var boldDigitalSmallView: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(featuredCity.name.uppercased())
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(0.6)
                    .foregroundStyle(themeAccent)
                    .lineLimit(1)
                Spacer()
                if entry.configuredCity == nil {
                    Button(intent: CycleClockCityWidgetIntent()) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(ink)
                            .padding(5)
                            .background(cardFill, in: .circle)
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
            Text(formattedClock(in: featuredCity.identifier, date: entry.date))
                .font(.system(size: 36, weight: .black, design: .rounded))
                .foregroundStyle(ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(entry.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(subInk)
                .lineLimit(1)
            Spacer(minLength: 0)
            if effectiveStyle == .standByDesk, entry.showTimerAndAlarm {
                Button(intent: StartQuickTimerWidgetIntent(label: "25m Focus", seconds: 1500)) {
                    BuddyHeroPill(title: "25m Focus", systemImage: "play.fill", tint: ink, fill: cardFill)
                }
                .buttonStyle(.plain)
            } else {
                BuddyHeroPill(title: hourOffsetLabel(for: featuredCity.identifier, at: entry.date), systemImage: "globe", tint: ink, fill: cardFill)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var boldDigitalMediumView: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                BuddyHeroEyebrow(
                    title: effectiveStyle == .standByDesk ? "STANDBY DESK" : featuredCity.name.uppercased(),
                    systemImage: effectiveStyle == .standByDesk ? "bed.double.fill" : "clock.fill",
                    tint: themeAccent
                )
                Text(formattedClock(in: featuredCity.identifier, date: entry.date))
                    .font(.system(size: 48, weight: .black, design: .rounded))
                    .foregroundStyle(ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(entry.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(subInk)
                Spacer(minLength: 0)
                if entry.showTimerAndAlarm {
                    HStack(spacing: 5) {
                        ForEach([(5, "5m"), (15, "15m"), (25, "25m")], id: \.0) { mins, lbl in
                            Button(intent: StartQuickTimerWidgetIntent(label: "\(mins)m Focus", seconds: Double(mins * 60))) {
                                BuddyHeroPill(title: lbl, systemImage: "play.fill", tint: ink, fill: cardFill)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if entry.showDial {
                WidgetAnalogDial(date: entry.date, timeZone: featuredTZ, tint: themeAccent, theme: .appTheme, lightCapable: true)
                    .frame(width: 96, height: 96)
            }
        }
    }

    private var worldGridSmallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            BuddyHeroEyebrow(title: "WORLD ZONES", systemImage: "globe.americas.fill", tint: themeAccent)
            ForEach(cities.prefix(3)) { city in
                HStack(spacing: 4) {
                    Text(BudgetSharedBridge.shortCityCode(city.name))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(subInk)
                    Spacer(minLength: 2)
                    Text(formattedClock(in: city.identifier, date: entry.date))
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(ink)
                }
                .padding(.vertical, 2)
            }
            Spacer(minLength: 0)
        }
    }

    private var worldGridMediumView: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                BuddyHeroEyebrow(title: "WORLD CLOCKS", systemImage: "globe", tint: themeAccent)
                Spacer()
                Button(intent: CycleClockCityWidgetIntent()) {
                    BuddyHeroPill(title: "Cycle", systemImage: "arrow.triangle.2.circlepath", tint: themeAccent, fill: cardFill)
                }
                .buttonStyle(.plain)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 7) {
                ForEach(cities.prefix(4)) { city in
                    BuddyHeroCard(cornerRadius: 11, lightCapable: true) {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(city.name)
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(ink)
                                    .lineLimit(1)
                                Text(hourOffsetLabel(for: city.identifier, at: entry.date))
                                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                                    .foregroundStyle(subInk)
                            }
                            Spacer(minLength: 2)
                            Text(formattedClock(in: city.identifier, date: entry.date))
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(themeAccent)
                        }
                    }
                }
            }
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if entry.showDial {
                    WidgetAnalogDial(date: entry.date, timeZone: featuredTZ, tint: themeAccent, theme: .appTheme, lightCapable: true)
                        .frame(width: 44, height: 44)
                } else {
                    BuddyHeroEyebrow(title: "WORLD", systemImage: "globe", tint: themeAccent)
                }
                Spacer()
                if entry.configuredCity == nil {
                    Button(intent: CycleClockCityWidgetIntent()) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(ink.opacity(0.85))
                            .padding(6)
                            .background(cardFill, in: .circle)
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(featuredCity.name)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(themeAccent)
                .lineLimit(1)

            Text(formattedClock(in: featuredCity.identifier, date: entry.date))
                .font(.system(size: entry.showDial ? 22 : 28, weight: .heavy, design: .rounded))
                .foregroundStyle(ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.55)

            Spacer(minLength: 0)

            if entry.showTimerAndAlarm, let timer = entry.snapshot.activeTimer, timer.isRunning, let end = timer.endDate, end > entry.date {
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                        .foregroundStyle(.green)
                    Text(timerInterval: entry.date...end, countsDown: true)
                        .monospacedDigit()
                }
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(ink)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.green.opacity(0.22), in: .capsule)
            } else if entry.showTimerAndAlarm, let alarmDate = entry.snapshot.nextAlarmDate {
                BuddyHeroPill(title: "Alarm \(alarmDate.formatted(date: .omitted, time: .shortened))", systemImage: "alarm.fill", tint: themeAccent, fill: cardFill)
            } else {
                BuddyHeroPill(title: hourOffsetLabel(for: featuredCity.identifier, at: entry.date), systemImage: "globe", tint: ink, fill: cardFill)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var mediumView: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    if entry.showDial {
                        WidgetAnalogDial(date: entry.date, timeZone: featuredTZ, tint: themeAccent, theme: .appTheme, lightCapable: true)
                            .frame(width: 48, height: 48)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        if entry.configuredCity == nil {
                            Button(intent: CycleClockCityWidgetIntent()) {
                                HStack(spacing: 3) {
                                    Text(featuredCity.name.uppercased())
                                        .font(.system(size: 10, weight: .black, design: .rounded))
                                        .foregroundStyle(themeAccent)
                                    Image(systemName: "chevron.right.circle.fill")
                                        .font(.system(size: 9))
                                        .foregroundStyle(themeAccent.opacity(0.8))
                                }
                            }
                            .buttonStyle(.plain)
                        } else {
                            Text(featuredCity.name.uppercased())
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(themeAccent)
                        }

                        Text(formattedClock(in: featuredCity.identifier, date: entry.date))
                            .font(.system(size: entry.showDial ? 20 : 25, weight: .heavy, design: .rounded))
                            .foregroundStyle(ink)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                    }
                }

                Spacer(minLength: 0)

                if entry.showTimerAndAlarm {
                    if let timer = entry.snapshot.activeTimer, timer.isRunning, let end = timer.endDate, end > entry.date {
                        HStack(spacing: 5) {
                            Image(systemName: "timer")
                                .foregroundStyle(.green)
                            Text(timer.label)
                                .lineLimit(1)
                            Text(timerInterval: entry.date...end, countsDown: true)
                                .monospacedDigit()
                                .foregroundStyle(.green)
                        }
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(ink)
                    } else if let alarmDate = entry.snapshot.nextAlarmDate {
                        Label("Alarm \(alarmDate.formatted(date: .omitted, time: .shortened))", systemImage: "alarm.fill")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(subInk)
                            .lineLimit(1)
                    }

                    HStack(spacing: 5) {
                        ForEach([(5, "5m"), (15, "15m"), (25, "25m")], id: \.0) { mins, lbl in
                            Button(intent: StartQuickTimerWidgetIntent(label: "\(mins)m Focus", seconds: Double(mins * 60))) {
                                BuddyHeroPill(title: lbl, systemImage: "play.fill", tint: ink, fill: cardFill)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    BuddyHeroPill(title: hourOffsetLabel(for: featuredCity.identifier, at: entry.date), systemImage: "globe", tint: ink, fill: cardFill)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            BuddyHeroCard(cornerRadius: 14, lightCapable: true) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("WORLD CLOCK")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .foregroundStyle(themeAccent)
                    ForEach(cities.prefix(3)) { city in
                        HStack {
                            Text(city.name)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(ink)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(formattedClock(in: city.identifier, date: entry.date))
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(subInk)
                        }
                    }
                }
            }
            .frame(width: 138)
        }
    }

    private var largeView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                if entry.showDial {
                    WidgetAnalogDial(date: entry.date, timeZone: featuredTZ, tint: themeAccent, theme: .appTheme, lightCapable: true)
                        .frame(width: 68, height: 68)
                }
                VStack(alignment: .leading, spacing: 2) {
                    BuddyHeroEyebrow(title: "CLOCK & TIMERS", systemImage: "clock.fill", tint: themeAccent)
                    Text(formattedClock(in: featuredCity.identifier, date: entry.date))
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("\(featuredCity.name) · \(hourOffsetLabel(for: featuredCity.identifier, at: entry.date))")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(subInk)
                }
                Spacer(minLength: 0)
                if entry.configuredCity == nil {
                    Button(intent: CycleClockCityWidgetIntent()) {
                        BuddyHeroPill(title: "City", systemImage: "arrow.triangle.2.circlepath", tint: ink, fill: cardFill)
                    }
                    .buttonStyle(.plain)
                }
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(cities.prefix(4)) { city in
                    BuddyHeroCard(cornerRadius: 12, lightCapable: true) {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(city.name)
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(ink)
                                    .lineLimit(1)
                                Text(hourOffsetLabel(for: city.identifier, at: entry.date))
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundStyle(subInk)
                            }
                            Spacer(minLength: 4)
                            Text(formattedClock(in: city.identifier, date: entry.date))
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(themeAccent)
                        }
                    }
                }
            }

            if entry.showTimerAndAlarm {
                BuddyHeroCard(cornerRadius: 14, lightCapable: true) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("LIVE TIMER & ALARM", systemImage: "timer")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.green)
                            Spacer()
                            if let alarmDate = entry.snapshot.nextAlarmDate {
                                Text("Alarm: \(alarmDate.formatted(date: .omitted, time: .shortened))")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(themeAccent)
                            }
                        }
                        if let timer = entry.snapshot.activeTimer, timer.isRunning, let end = timer.endDate, end > entry.date {
                            HStack {
                                Text(timer.label)
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(ink)
                                Spacer()
                                Text(timerInterval: entry.date...end, countsDown: true)
                                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.green)
                            }
                        } else {
                            Text("Tap a preset below to start a live countdown timer.")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(subInk)
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            if entry.showTimerAndAlarm {
                HStack(spacing: 6) {
                    ForEach([(5, "5m Break"), (15, "15m"), (25, "25m Focus"), (45, "45m")], id: \.0) { mins, lbl in
                        Button(intent: StartQuickTimerWidgetIntent(label: lbl, seconds: Double(mins * 60))) {
                            BuddyHeroPill(title: lbl, systemImage: "play.fill", tint: ink, fill: cardFill)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

// MARK: - 2A. Obsidian Analog Clock Widget (Themed Dials)

struct ObsidianAnalogClockEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetClockSnapshot
    let configuredCity: WidgetClockCityPayload?
    let dialTheme: WidgetClockDialTheme
    let showDigital: Bool
}

struct ObsidianAnalogClockProvider: AppIntentTimelineProvider {
    private func resolveCity(from intent: ObsidianAnalogClockConfigIntent, snapshot: WidgetClockSnapshot) -> WidgetClockCityPayload? {
        if let picked = intent.city, picked.id != "__featured__" {
            return WidgetClockCityPayload(name: picked.name, identifier: picked.identifier)
        }
        return nil
    }

    func placeholder(in context: Context) -> ObsidianAnalogClockEntry {
        ObsidianAnalogClockEntry(date: Date(), snapshot: .placeholder, configuredCity: nil, dialTheme: .appTheme, showDigital: true)
    }

    func snapshot(for configuration: ObsidianAnalogClockConfigIntent, in context: Context) async -> ObsidianAnalogClockEntry {
        let snap = ClockSharedBridge.load() ?? .placeholder
        return ObsidianAnalogClockEntry(
            date: Date(),
            snapshot: snap,
            configuredCity: resolveCity(from: configuration, snapshot: snap),
            dialTheme: configuration.dialTheme,
            showDigital: configuration.showDigital
        )
    }

    func timeline(for configuration: ObsidianAnalogClockConfigIntent, in context: Context) async -> Timeline<ObsidianAnalogClockEntry> {
        let now = Date()
        let snap = ClockSharedBridge.load() ?? .placeholder
        let city = resolveCity(from: configuration, snapshot: snap)
        let cal = Calendar.current
        let dates = (0..<24).compactMap { cal.date(byAdding: .minute, value: $0 * 5, to: now) }
        return Timeline(entries: dates.map {
            ObsidianAnalogClockEntry(date: $0, snapshot: snap, configuredCity: city, dialTheme: configuration.dialTheme, showDigital: configuration.showDigital)
        }, policy: .atEnd)
    }
}

struct ObsidianAnalogClockWidget: Widget {
    let kind = "ObsidianAnalogClockWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ObsidianAnalogClockConfigIntent.self, provider: ObsidianAnalogClockProvider()) { entry in
            ObsidianAnalogClockWidgetView(entry: entry)
        }
        .configurationDisplayName("Themed Analog Clock")
        .description("Minimalist obsidian analog dial in your active BUDget theme, Roman Bronze Luxe, or Neon style.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

struct ObsidianAnalogClockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ObsidianAnalogClockEntry

    private var cities: [WidgetClockCityPayload] {
        entry.snapshot.cities.isEmpty ? WidgetClockSnapshot.placeholder.cities : entry.snapshot.cities
    }

    private var activeCity: WidgetClockCityPayload {
        entry.configuredCity ?? cities[ClockSharedBridge.featuredCityIndex() % cities.count]
    }

    private var activeTZ: TimeZone {
        TimeZone(identifier: activeCity.identifier) ?? .current
    }

    private func clockString(_ date: Date, tz: TimeZone) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.timeZone = tz
        return date.formatted(style)
    }

    private var ink: Color { WidgetLook.ink(lightCapable: true) }
    private var subInk: Color { WidgetLook.secondaryInk(lightCapable: true) }
    private var cardFill: Color { WidgetLook.cardFill(lightCapable: true) }

    private var themeAccent: Color {
        switch entry.dialTheme {
        case .romanLuxe: return Color(red: 0.85, green: 0.56, blue: 0.31)
        case .obsidianMinimal: return ink
        case .appTheme, .solarNeon:
            if WidgetLook.isLightThemeConfigured {
                return (WidgetLook.isPlainBlack || WidgetLook.isPlainWhite) ? Color.blue : WidgetLook.fill
            }
            return WidgetLook.isPlainBlack || WidgetLook.isPlainWhite ? .orange : WidgetLook.glow
        }
    }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tool/clock"))
            .containerBackground(for: .widget) {
                if family == .systemSmall || family == .systemMedium {
                    BuddyHeroBackdrop(place: .night, buddyOpacity: 0.16, orbOpacity: 0.28, lightCapable: true)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        #if os(iOS)
        case .accessoryCircular:
            WidgetAnalogDial(date: entry.date, timeZone: activeTZ, tint: themeAccent, theme: entry.dialTheme)
                .padding(2)
        case .accessoryRectangular:
            HStack(spacing: 8) {
                WidgetAnalogDial(date: entry.date, timeZone: activeTZ, tint: themeAccent, theme: entry.dialTheme)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(activeCity.name.uppercased()).font(.system(size: 10, weight: .black, design: .rounded)).foregroundStyle(.secondary)
                    Text(clockString(entry.date, tz: activeTZ)).font(.system(size: 18, weight: .heavy, design: .rounded)).monospacedDigit()
                    Text(entry.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).font(.system(size: 10, weight: .semibold))
                }
                Spacer(minLength: 0)
            }
        #endif
        case .systemMedium:
            HStack(spacing: 14) {
                WidgetAnalogDial(date: entry.date, timeZone: activeTZ, tint: themeAccent, theme: entry.dialTheme, lightCapable: true)
                    .frame(width: 112, height: 112)
                VStack(alignment: .leading, spacing: 5) {
                    BuddyHeroEyebrow(title: activeCity.name.uppercased(), systemImage: "clock.fill", tint: themeAccent)
                    if entry.showDigital {
                        Text(clockString(entry.date, tz: activeTZ))
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                    }
                    Text(entry.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(subInk)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        Button(intent: CycleClockCityWidgetIntent()) {
                            BuddyHeroPill(title: "Switch City", systemImage: "globe", tint: themeAccent, fill: cardFill)
                        }
                        .buttonStyle(.plain)
                        if WidgetLook.studio.showMascots {
                            WidgetBudBronzeCoin(size: 22)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        default:
            VStack(spacing: 6) {
                WidgetAnalogDial(date: entry.date, timeZone: activeTZ, tint: themeAccent, theme: entry.dialTheme, lightCapable: true)
                    .frame(width: 96, height: 96)
                HStack(spacing: 4) {
                    Text(BudgetSharedBridge.shortCityCode(activeCity.name))
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(themeAccent)
                    if entry.showDigital {
                        Text(clockString(entry.date, tz: activeTZ))
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                }
            }
        }
    }
}

// MARK: - 2B. Split Dual World Clock Widget

struct DualWorldClockEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetClockSnapshot
    let showOffset: Bool
}

struct DualWorldClockProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> DualWorldClockEntry {
        DualWorldClockEntry(date: Date(), snapshot: .placeholder, showOffset: true)
    }

    func snapshot(for configuration: DualWorldClockConfigIntent, in context: Context) async -> DualWorldClockEntry {
        DualWorldClockEntry(date: Date(), snapshot: ClockSharedBridge.load() ?? .placeholder, showOffset: configuration.showOffset)
    }

    func timeline(for configuration: DualWorldClockConfigIntent, in context: Context) async -> Timeline<DualWorldClockEntry> {
        let now = Date()
        let snap = ClockSharedBridge.load() ?? .placeholder
        let cal = Calendar.current
        let dates = (0..<12).compactMap { cal.date(byAdding: .minute, value: $0 * 5, to: now) }
        return Timeline(entries: dates.map {
            DualWorldClockEntry(date: $0, snapshot: snap, showOffset: configuration.showOffset)
        }, policy: .atEnd)
    }
}

struct DualWorldClockWidget: Widget {
    let kind = "DualWorldClockWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: DualWorldClockConfigIntent.self, provider: DualWorldClockProvider()) { entry in
            DualWorldClockWidgetView(entry: entry)
        }
        .configurationDisplayName("World Clock Split")
        .description("Side-by-side world time zones with day/night indicators and live GMT offsets in your BUDget theme.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
        #else
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        #endif
    }
}

struct DualWorldClockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DualWorldClockEntry

    private var cities: [WidgetClockCityPayload] {
        entry.snapshot.cities.isEmpty ? WidgetClockSnapshot.placeholder.cities : entry.snapshot.cities
    }

    private func isDaytime(in id: String, at date: Date) -> Bool {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: id) ?? .current
        let h = cal.component(.hour, from: date)
        return (6..<19).contains(h)
    }

    private func clockString(in id: String, date: Date) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.timeZone = TimeZone(identifier: id) ?? .current
        return date.formatted(style)
    }

    private func offsetLabel(for id: String, at date: Date) -> String {
        let tz = TimeZone(identifier: id) ?? .current
        let delta = (tz.secondsFromGMT(for: date) - TimeZone.current.secondsFromGMT(for: date)) / 3600
        return delta == 0 ? "Local" : (delta > 0 ? "+\(delta)h" : "\(delta)h")
    }

    private var ink: Color { WidgetLook.ink(lightCapable: true) }
    private var subInk: Color { WidgetLook.secondaryInk(lightCapable: true) }
    private var cardFill: Color { WidgetLook.cardFill(lightCapable: true) }

    private var themeAccent: Color {
        if WidgetLook.isLightThemeConfigured {
            return (WidgetLook.isPlainBlack || WidgetLook.isPlainWhite) ? .blue : WidgetLook.fill
        }
        return WidgetLook.isPlainBlack || WidgetLook.isPlainWhite ? .cyan : WidgetLook.glow
    }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tool/clock"))
            .containerBackground(for: .widget) {
                if family == .systemSmall || family == .systemMedium || family == .systemLarge {
                    BuddyHeroBackdrop(place: .travel, buddyOpacity: 0.14, orbOpacity: 0.25, lightCapable: true)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        let count = family == .systemLarge ? 6 : family == .systemMedium ? 4 : 3
        switch family {
        #if os(iOS)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                ForEach(cities.prefix(2)) { city in
                    HStack {
                        Image(systemName: isDaytime(in: city.identifier, at: entry.date) ? "sun.max.fill" : "moon.stars.fill")
                            .font(.system(size: 10))
                        Text(city.name).font(.system(size: 11, weight: .bold, design: .rounded)).lineLimit(1)
                        Spacer()
                        Text(clockString(in: city.identifier, date: entry.date))
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                    }
                }
            }
        #endif
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    BuddyHeroEyebrow(title: "ZONES", systemImage: "globe.americas.fill", tint: themeAccent)
                    Spacer()
                    if WidgetLook.studio.showMascots {
                        WidgetBudBronzeCoin(size: 16)
                    }
                }
                ForEach(cities.prefix(3)) { city in
                    HStack(spacing: 5) {
                        Image(systemName: isDaytime(in: city.identifier, at: entry.date) ? "sun.max.fill" : "moon.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(isDaytime(in: city.identifier, at: entry.date) ? .orange : themeAccent)
                        Text(BudgetSharedBridge.shortCityCode(city.name))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(subInk)
                        Spacer(minLength: 2)
                        Text(clockString(in: city.identifier, date: entry.date))
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    .padding(.vertical, 3)
                }
                Spacer(minLength: 0)
            }
        default:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    BuddyHeroEyebrow(title: "WORLD CLOCKS", systemImage: "globe", tint: themeAccent)
                    Spacer()
                    Button(intent: CycleClockCityWidgetIntent()) {
                        BuddyHeroPill(title: "Cycle", systemImage: "arrow.triangle.2.circlepath", tint: themeAccent, fill: cardFill)
                    }
                    .buttonStyle(.plain)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(cities.prefix(count)) { city in
                        let day = isDaytime(in: city.identifier, at: entry.date)
                        BuddyHeroCard(cornerRadius: 12, lightCapable: true) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) {
                                    Image(systemName: day ? "sun.max.fill" : "moon.stars.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(day ? .orange : themeAccent)
                                    Text(city.name)
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .foregroundStyle(ink)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                    if entry.showOffset {
                                        Text(offsetLabel(for: city.identifier, at: entry.date))
                                            .font(.system(size: 9, weight: .bold, design: .rounded))
                                            .foregroundStyle(themeAccent)
                                    }
                                }
                                Text(clockString(in: city.identifier, date: entry.date))
                                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - 2C. Editorial Typography Digital Clock Widget

struct TypographyDigitalClockEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetClockSnapshot
    let configuredCity: WidgetClockCityPayload?
    let showMascots: Bool
}

struct TypographyDigitalClockProvider: AppIntentTimelineProvider {
    private func resolveCity(from intent: TypographyDigitalClockConfigIntent) -> WidgetClockCityPayload? {
        if let picked = intent.city, picked.id != "__featured__" {
            return WidgetClockCityPayload(name: picked.name, identifier: picked.identifier)
        }
        return nil
    }

    func placeholder(in context: Context) -> TypographyDigitalClockEntry {
        TypographyDigitalClockEntry(date: Date(), snapshot: .placeholder, configuredCity: nil, showMascots: true)
    }

    func snapshot(for configuration: TypographyDigitalClockConfigIntent, in context: Context) async -> TypographyDigitalClockEntry {
        TypographyDigitalClockEntry(
            date: Date(),
            snapshot: ClockSharedBridge.load() ?? .placeholder,
            configuredCity: resolveCity(from: configuration),
            showMascots: configuration.showMascots
        )
    }

    func timeline(for configuration: TypographyDigitalClockConfigIntent, in context: Context) async -> Timeline<TypographyDigitalClockEntry> {
        let now = Date()
        let snap = ClockSharedBridge.load() ?? .placeholder
        let city = resolveCity(from: configuration)
        let cal = Calendar.current
        let dates = (0..<12).compactMap { cal.date(byAdding: .minute, value: $0 * 5, to: now) }
        return Timeline(entries: dates.map {
            TypographyDigitalClockEntry(date: $0, snapshot: snap, configuredCity: city, showMascots: configuration.showMascots)
        }, policy: .atEnd)
    }
}

struct TypographyDigitalClockWidget: Widget {
    let kind = "TypographyDigitalClockWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: TypographyDigitalClockConfigIntent.self, provider: TypographyDigitalClockProvider()) { entry in
            TypographyDigitalClockWidgetView(entry: entry)
        }
        .configurationDisplayName("Editorial Digital Clock")
        .description("Bold oversized digital typography adopting your active BUDget color with Buddy & Bud cent mascot.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct TypographyDigitalClockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TypographyDigitalClockEntry

    private var activeTZ: TimeZone {
        entry.configuredCity.flatMap { TimeZone(identifier: $0.identifier) } ?? .current
    }

    private func timeText(_ date: Date) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.timeZone = activeTZ
        return date.formatted(style)
    }

    private var ink: Color { WidgetLook.ink(lightCapable: true) }
    private var subInk: Color { WidgetLook.secondaryInk(lightCapable: true) }
    private var cardFill: Color { WidgetLook.cardFill(lightCapable: true) }

    private var themeAccent: Color {
        if WidgetLook.isLightThemeConfigured {
            return (WidgetLook.isPlainBlack || WidgetLook.isPlainWhite) ? .blue : WidgetLook.fill
        }
        return WidgetLook.isPlainBlack || WidgetLook.isPlainWhite ? .white : WidgetLook.glow
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text((entry.configuredCity?.name ?? "LOCAL TIME").uppercased())
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(themeAccent)
                    .lineLimit(1)
                Spacer()
                if entry.showMascots && WidgetLook.studio.showMascots {
                    WidgetBudBronzeCoin(size: 20)
                }
            }

            Spacer(minLength: 0)

            Text(timeText(entry.date))
                .font(.system(size: family == .systemMedium ? 54 : 38, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(
                    LinearGradient(
                        colors: [ink, themeAccent.opacity(0.92)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .lineLimit(1)
                .minimumScaleFactor(0.48)

            Text(entry.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(subInk)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                if let timer = entry.snapshot.activeTimer, timer.isRunning, let end = timer.endDate, end > entry.date {
                    BuddyHeroPill(title: timer.label, systemImage: "timer", tint: .green, fill: Color.green.opacity(0.20))
                } else if let alarm = entry.snapshot.nextAlarmDate {
                    BuddyHeroPill(title: alarm.formatted(date: .omitted, time: .shortened), systemImage: "alarm.fill", tint: themeAccent, fill: cardFill)
                } else {
                    BuddyHeroPill(title: "StandBy Ready", systemImage: "bed.double.fill", tint: themeAccent, fill: cardFill)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(URL(string: "budgetapp://tool/clock"))
        .containerBackground(for: .widget) {
            BuddyHeroBackdrop(place: .money, showBuddy: entry.showMascots, buddyOpacity: 0.24, orbOpacity: 0.30, lightCapable: true)
        }
    }
}

// MARK: - 2D. Focus & StandBy Obsidian Clock Widget

struct FocusStandByClockEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetClockSnapshot
    let showPresets: Bool
}

struct FocusStandByClockProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> FocusStandByClockEntry {
        FocusStandByClockEntry(date: Date(), snapshot: .placeholder, showPresets: true)
    }

    func snapshot(for configuration: FocusStandByClockConfigIntent, in context: Context) async -> FocusStandByClockEntry {
        FocusStandByClockEntry(date: Date(), snapshot: ClockSharedBridge.load() ?? .placeholder, showPresets: configuration.showPresets)
    }

    func timeline(for configuration: FocusStandByClockConfigIntent, in context: Context) async -> Timeline<FocusStandByClockEntry> {
        let now = Date()
        let snap = ClockSharedBridge.load() ?? .placeholder
        let cal = Calendar.current
        let dates = (0..<12).compactMap { cal.date(byAdding: .minute, value: $0 * 5, to: now) }
        return Timeline(entries: dates.map {
            FocusStandByClockEntry(date: $0, snapshot: snap, showPresets: configuration.showPresets)
        }, policy: .atEnd)
    }
}

struct FocusStandByClockWidget: Widget {
    let kind = "FocusStandByClockWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: FocusStandByClockConfigIntent.self, provider: FocusStandByClockProvider()) { entry in
            FocusStandByClockWidgetView(entry: entry)
        }
        .configurationDisplayName("Focus & StandBy Desk Clock")
        .description("Themed night/focus desk clock with active countdown timer, next alarm, and 1-tap Pomodoro starts.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

struct FocusStandByClockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FocusStandByClockEntry

    private var ink: Color { WidgetLook.ink(lightCapable: true) }
    private var subInk: Color { WidgetLook.secondaryInk(lightCapable: true) }
    private var cardFill: Color { WidgetLook.cardFill(lightCapable: true) }

    private var themeAccent: Color {
        if WidgetLook.isLightThemeConfigured {
            return (WidgetLook.isPlainBlack || WidgetLook.isPlainWhite) ? .green : WidgetLook.fill
        }
        return WidgetLook.isPlainBlack || WidgetLook.isPlainWhite ? .green : WidgetLook.glow
    }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tool/clock"))
            .containerBackground(for: .widget) {
                if family == .systemSmall || family == .systemMedium {
                    BuddyHeroBackdrop(place: .night, buddyOpacity: 0.16, orbOpacity: 0.24, lightCapable: true)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        #if os(iOS)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("FOCUS CLOCK", systemImage: "moon.stars.fill")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(.secondary)
                if let timer = entry.snapshot.activeTimer, timer.isRunning, let end = timer.endDate, end > entry.date {
                    Text(timerInterval: entry.date...end, countsDown: true)
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                } else {
                    Text(entry.date.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                }
                if let alarm = entry.snapshot.nextAlarmDate {
                    Text("Alarm \(alarm.formatted(date: .omitted, time: .shortened))").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        #endif
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    BuddyHeroEyebrow(title: "STANDBY & FOCUS", systemImage: "bed.double.fill", tint: themeAccent)
                    Spacer()
                    if WidgetLook.studio.showMascots {
                        WidgetBudBronzeCoin(size: 18)
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(entry.date.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: family == .systemMedium ? 36 : 30, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    if let alarm = entry.snapshot.nextAlarmDate, family == .systemMedium {
                        Label(alarm.formatted(date: .omitted, time: .shortened), systemImage: "alarm.fill")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(themeAccent)
                    }
                }

                if let timer = entry.snapshot.activeTimer, timer.isRunning, let end = timer.endDate, end > entry.date {
                    HStack(spacing: 5) {
                        Image(systemName: "timer").foregroundStyle(.green)
                        Text(timer.label).lineLimit(1)
                        Text(timerInterval: entry.date...end, countsDown: true).monospacedDigit().foregroundStyle(.green)
                    }
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(ink)
                } else {
                    Text(entry.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(subInk)
                }

                Spacer(minLength: 0)

                if entry.showPresets {
                    HStack(spacing: 6) {
                        ForEach(family == .systemMedium ? [(15, "15m"), (25, "25m Focus"), (50, "50m Deep")] : [(15, "15m"), (25, "25m")], id: \.0) { mins, lbl in
                            Button(intent: StartQuickTimerWidgetIntent(label: lbl, seconds: Double(mins * 60))) {
                                BuddyHeroPill(title: lbl, systemImage: "play.fill", tint: ink, fill: cardFill)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 3. Planner, Reminders & Notes Widget

struct PlannerNotesEntry: TimelineEntry {
    let date: Date
    let planner: WidgetPlannerSnapshot
    let notes: WidgetNoteSummaryPayload
    var layout: PlannerWidgetLayoutChoice = .studioDefault
    var showPinnedNote: Bool = true
}

struct PlannerNotesProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PlannerNotesEntry {
        PlannerNotesEntry(date: Date(), planner: .placeholder, notes: .placeholder)
    }

    func snapshot(for configuration: PlannerWidgetConfigIntent, in context: Context) async -> PlannerNotesEntry {
        let p = PlannerSharedBridge.load() ?? (context.isPreview ? .placeholder : WidgetPlannerSnapshot(openCount: 0, urgentCount: 0, tasks: [], updatedAt: Date()))
        let n = NotesSharedBridge.load() ?? (context.isPreview ? .placeholder : WidgetNoteSummaryPayload(totalCount: 0, pinnedTitle: nil, pinnedPreview: nil, updatedAt: Date()))
        return PlannerNotesEntry(date: Date(), planner: p, notes: n, layout: configuration.layout, showPinnedNote: configuration.showPinnedNote)
    }

    func timeline(for configuration: PlannerWidgetConfigIntent, in context: Context) async -> Timeline<PlannerNotesEntry> {
        let p = PlannerSharedBridge.load() ?? WidgetPlannerSnapshot(openCount: 0, urgentCount: 0, tasks: [], updatedAt: Date())
        let n = NotesSharedBridge.load() ?? WidgetNoteSummaryPayload(totalCount: 0, pinnedTitle: nil, pinnedPreview: nil, updatedAt: Date())
        let entry = PlannerNotesEntry(date: Date(), planner: p, notes: n, layout: configuration.layout, showPinnedNote: configuration.showPinnedNote)
        let refresh = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        return Timeline(entries: [entry], policy: .after(refresh))
    }
}

struct PlannerNotesWidget: Widget {
    let kind = "PlannerNotesWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: PlannerWidgetConfigIntent.self, provider: PlannerNotesProvider()) { entry in
            PlannerNotesWidgetView(entry: entry)
        }
        .configurationDisplayName("Calendar, Reminders & Notes")
        .description("Apple-grade month calendar grid with interactive reminders, week strip, and pinned note.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        #endif
    }
}

struct PlannerNotesWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PlannerNotesEntry

    private var openTasks: [WidgetPlannerTaskPayload] {
        entry.planner.tasks.filter { !$0.isCompleted }
    }

    private var resolvedLayout: WidgetStudioConfig.CalendarStyle {
        switch entry.layout {
        case .studioDefault: return WidgetLook.studio.calendarStyle
        case .appleMonthAndAgenda: return .appleMonthAndAgenda
        case .todayTimeline: return .todayTimeline
        case .compactList: return .compactList
        }
    }

    private var ink: Color { WidgetLook.ink(lightCapable: true) }
    private var subInk: Color { WidgetLook.secondaryInk(lightCapable: true) }
    private var cardFill: Color { WidgetLook.cardFill(lightCapable: true) }
    private var accentColor: Color {
        WidgetLook.isLightThemeConfigured ? Color(red: 0.88, green: 0.24, blue: 0.22) : Color.red
    }

    private func priorityColor(_ raw: String) -> Color {
        switch raw {
        case "Urgent": return .red
        case "High": return .orange
        case "Medium": return .cyan
        default: return subInk
        }
    }

    private var isHome: Bool {
        family == .systemSmall || family == .systemMedium || family == .systemLarge
    }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tool/calendar"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: .plan, buddyOpacity: 0.18, orbOpacity: 0.22, lightCapable: true)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        #if os(iOS)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Text(entry.date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                        .font(.system(size: 8, weight: .black, design: .rounded))
                    Text("\(Calendar.current.component(.day, from: entry.date))")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(4)
            }
            .accessibilityElement(children: .combine)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("CALENDAR · \(entry.planner.openCount) OPEN", systemImage: "calendar.badge.clock")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                if let first = openTasks.first {
                    Text(first.title)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Text(first.dueDate.map { $0.formatted(date: .omitted, time: .shortened) } ?? (entry.notes.pinnedTitle ?? "Scheduled"))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("All Caught Up")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                    Text("\(entry.notes.totalCount) Notes")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            if let first = openTasks.first {
                Label("\(entry.planner.openCount) tasks · \(first.title)", systemImage: "calendar")
            } else {
                Label("\(entry.date.formatted(.dateTime.weekday(.abbreviated).day())) · All clear", systemImage: "checkmark.circle.fill")
            }
        #endif
        case .systemLarge:
            if resolvedLayout == .appleMonthAndAgenda { appleLargeView } else { largeView }
        case .systemMedium:
            if resolvedLayout == .appleMonthAndAgenda { appleMediumView } else { mediumView }
        default:
            if resolvedLayout == .appleMonthAndAgenda { appleSmallView } else { smallView }
        }
    }

    private func monthCells(for date: Date) -> [(day: Int?, isToday: Bool, hasTask: Bool)] {
        let cal = Calendar.current
        guard let monthInterval = cal.dateInterval(of: .month, for: date),
              let dayRange = cal.range(of: .day, in: .month, for: date) else {
            return []
        }
        let firstWeekday = cal.component(.weekday, from: monthInterval.start) // 1 = Sun
        let leadingBlanks = (firstWeekday - cal.firstWeekday + 7) % 7
        let todayDay = cal.component(.day, from: date)
        let taskDays = Set(openTasks.compactMap { t -> Int? in
            guard let due = t.dueDate, cal.isDate(due, equalTo: date, toGranularity: .month) else { return nil }
            return cal.component(.day, from: due)
        })
        var cells: [(day: Int?, isToday: Bool, hasTask: Bool)] = Array(repeating: (nil, false, false), count: leadingBlanks)
        for day in dayRange {
            cells.append((day, day == todayDay, taskDays.contains(day)))
        }
        return cells
    }

    private func miniMonthGrid(compact: Bool) -> some View {
        let cal = Calendar.current
        let syms = cal.veryShortStandaloneWeekdaySymbols
        let offset = cal.firstWeekday - 1
        let orderedSyms = (0..<7).map { syms[($0 + offset) % 7] }
        let cells = monthCells(for: entry.date)

        return VStack(alignment: .leading, spacing: compact ? 3 : 4) {
            HStack {
                Text(entry.date.formatted(.dateTime.month(.wide)).uppercased())
                    .font(.system(size: compact ? 10 : 12, weight: .black, design: .rounded))
                    .foregroundStyle(accentColor)
                Spacer()
                Text(entry.date.formatted(.dateTime.year()))
                    .font(.system(size: compact ? 9 : 10, weight: .bold, design: .rounded))
                    .foregroundStyle(subInk)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: compact ? 2 : 3) {
                ForEach(0..<7, id: \.self) { idx in
                    Text(orderedSyms[idx])
                        .font(.system(size: compact ? 7.5 : 8.5, weight: .black, design: .rounded))
                        .foregroundStyle(subInk)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                    if let day = cell.day {
                        VStack(spacing: 1) {
                            Text("\(day)")
                                .font(.system(size: compact ? 9 : 10, weight: cell.isToday ? .black : .bold, design: .rounded))
                                .foregroundStyle(cell.isToday ? .white : ink)
                                .frame(width: compact ? 16 : 19, height: compact ? 16 : 19)
                                .background(
                                    cell.isToday ? AnyShapeStyle(accentColor) : AnyShapeStyle(Color.clear),
                                    in: .circle
                                )
                            if !compact && cell.hasTask && !cell.isToday {
                                Circle()
                                    .fill(accentColor)
                                    .frame(width: 3, height: 3)
                            }
                        }
                    } else {
                        Color.clear.frame(height: compact ? 16 : 19)
                    }
                }
            }
        }
    }

    private var appleSmallView: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(accentColor)
                Spacer()
                Text(entry.date.formatted(.dateTime.month(.abbreviated)).uppercased())
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(subInk)
            }
            Text("\(Calendar.current.component(.day, from: entry.date))")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(ink)
                .lineLimit(1)

            Spacer(minLength: 0)

            if let first = openTasks.first {
                Button(intent: CompletePlannerTaskWidgetIntent(taskId: first.id, taskTitle: first.title)) {
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(priorityColor(first.priorityRaw))
                            .frame(width: 3, height: 24)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(first.title)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(ink)
                                .lineLimit(1)
                            Text(first.dueDate.map { $0.formatted(date: .omitted, time: .shortened) } ?? "Tap to complete")
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(subInk)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(6)
                    .background(cardFill, in: .rect(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                Text("No upcoming events")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(subInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var appleMediumView: some View {
        HStack(spacing: 12) {
            miniMonthGrid(compact: true)
                .frame(width: 146)

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(openTasks.isEmpty ? "UP NEXT" : "\(entry.planner.openCount) REMINDERS")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .foregroundStyle(accentColor)
                    Spacer()
                    if entry.showPinnedNote {
                        Text("\(entry.notes.totalCount) notes")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(subInk)
                    }
                }

                if openTasks.isEmpty {
                    Spacer(minLength: 0)
                    Label("All caught up", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.green)
                    if entry.showPinnedNote, let pinned = entry.notes.pinnedTitle {
                        Text(pinned)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(subInk)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                } else {
                    ForEach(openTasks.prefix(3)) { task in
                        Button(intent: CompletePlannerTaskWidgetIntent(taskId: task.id, taskTitle: task.title)) {
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(priorityColor(task.priorityRaw))
                                    .frame(width: 3, height: 22)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(task.title)
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .foregroundStyle(ink)
                                        .lineLimit(1)
                                    if let due = task.dueDate {
                                        Text(due.formatted(date: .omitted, time: .shortened))
                                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                                            .foregroundStyle(subInk)
                                    }
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "circle")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(subInk)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var appleLargeView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                BuddyHeroCard(cornerRadius: 14, lightCapable: true) {
                    miniMonthGrid(compact: false)
                }
                .frame(width: 174)

                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.date.formatted(.dateTime.weekday(.wide)).uppercased())
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(accentColor)
                    Text("\(Calendar.current.component(.day, from: entry.date))")
                        .font(.system(size: 38, weight: .heavy, design: .rounded))
                        .foregroundStyle(ink)
                    Text("\(entry.planner.openCount) Open Tasks")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(subInk)
                    if entry.planner.urgentCount > 0 {
                        BuddyHeroPill(title: "\(entry.planner.urgentCount) Urgent", systemImage: "exclamationmark.2", tint: .orange, fill: Color.orange.opacity(0.18))
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            BuddyHeroCard(cornerRadius: 14, lightCapable: true) {
                VStack(alignment: .leading, spacing: 7) {
                    if openTasks.isEmpty {
                        Label("Everything completed for today!", systemImage: "checkmark.seal.fill")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.green)
                    } else {
                        ForEach(openTasks.prefix(3)) { task in
                            Button(intent: CompletePlannerTaskWidgetIntent(taskId: task.id, taskTitle: task.title)) {
                                HStack(spacing: 8) {
                                    Image(systemName: "circle")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(priorityColor(task.priorityRaw))
                                    Text(task.title)
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundStyle(ink)
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    if let due = task.dueDate {
                                        Text(due.formatted(date: .abbreviated, time: .shortened))
                                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                                            .foregroundStyle(subInk)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if entry.showPinnedNote {
                BuddyHeroCard(cornerRadius: 13, lightCapable: true) {
                    HStack(spacing: 8) {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.notes.pinnedTitle ?? "Notes Studio")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(ink)
                                .lineLimit(1)
                            Text(entry.notes.pinnedPreview ?? "Open Notes Studio to pin checklists.")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(subInk)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                BuddyHeroEyebrow(title: "PLANNER", systemImage: "calendar.badge.clock", tint: accentColor)
                Spacer()
                Text("\(entry.planner.openCount)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(accentColor.opacity(0.85), in: .capsule)
            }

            if let first = openTasks.first {
                Text(first.title)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)

                if let due = first.dueDate {
                    Text(due.formatted(date: .abbreviated, time: .shortened))
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(priorityColor(first.priorityRaw))
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Button(intent: CompletePlannerTaskWidgetIntent(taskId: first.id, taskTitle: first.title)) {
                    BuddyHeroPill(title: "Mark Done", systemImage: "checkmark.circle.fill", tint: .green, fill: Color.green.opacity(0.20))
                }
                .buttonStyle(.plain)
            } else {
                Text("All Caught Up!")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.green)
                Spacer(minLength: 0)
                if entry.showPinnedNote, let pinned = entry.notes.pinnedTitle {
                    BuddyHeroPill(title: pinned, systemImage: "note.text", tint: .orange, fill: cardFill)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var mediumView: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    BuddyHeroEyebrow(title: "REMINDERS (\(entry.planner.openCount))", systemImage: "checklist", tint: accentColor)
                    Spacer()
                    if entry.planner.urgentCount > 0 {
                        Text("\(entry.planner.urgentCount) urgent")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundStyle(.orange)
                    }
                }

                if openTasks.isEmpty {
                    Spacer(minLength: 0)
                    Label("All caught up!", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.green)
                    Spacer(minLength: 0)
                } else {
                    ForEach(openTasks.prefix(3)) { task in
                        Button(intent: CompletePlannerTaskWidgetIntent(taskId: task.id, taskTitle: task.title)) {
                            HStack(spacing: 6) {
                                Image(systemName: "circle")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(priorityColor(task.priorityRaw))
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(task.title)
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .foregroundStyle(ink)
                                        .lineLimit(1)
                                    if let due = task.dueDate {
                                        Text(due.formatted(date: .omitted, time: .shortened))
                                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                                            .foregroundStyle(subInk)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if entry.showPinnedNote {
                BuddyHeroCard(cornerRadius: 14, lightCapable: true) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Label("NOTES", systemImage: "note.text")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.orange)
                            Spacer()
                            Text("\(entry.notes.totalCount)")
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(subInk)
                        }
                        Text(entry.notes.pinnedTitle ?? "Quick Note")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(ink)
                            .lineLimit(2)
                        Text(entry.notes.pinnedPreview ?? "Tap to capture checklists, #tags, or inline math.")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(subInk)
                            .lineLimit(3)
                        Spacer(minLength: 0)
                    }
                }
                .frame(width: 132)
            }
        }
    }

    private var largeView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    BuddyHeroEyebrow(title: "CALENDAR & REMINDERS", systemImage: "calendar.badge.clock", tint: accentColor)
                    Text("\(entry.planner.openCount) Open Tasks")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(ink)
                }
                Spacer()
                if entry.planner.urgentCount > 0 {
                    BuddyHeroPill(title: "\(entry.planner.urgentCount) Priority", systemImage: "exclamationmark.2", tint: .orange, fill: Color.orange.opacity(0.2))
                }
            }

            BuddyHeroCard(cornerRadius: 14, lightCapable: true) {
                VStack(alignment: .leading, spacing: 8) {
                    if openTasks.isEmpty {
                        Label("Everything completed for now!", systemImage: "checkmark.seal.fill")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.green)
                    } else {
                        ForEach(openTasks.prefix(4)) { task in
                            Button(intent: CompletePlannerTaskWidgetIntent(taskId: task.id, taskTitle: task.title)) {
                                HStack(spacing: 8) {
                                    Image(systemName: "circle")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(priorityColor(task.priorityRaw))
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(task.title)
                                            .font(.system(size: 12, weight: .bold, design: .rounded))
                                            .foregroundStyle(ink)
                                            .lineLimit(1)
                                        if let due = task.dueDate {
                                            Text(due.formatted(date: .abbreviated, time: .shortened))
                                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                                .foregroundStyle(subInk)
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    Text(task.priorityRaw)
                                        .font(.system(size: 9, weight: .black, design: .rounded))
                                        .foregroundStyle(priorityColor(task.priorityRaw))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(priorityColor(task.priorityRaw).opacity(0.18), in: .capsule)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if entry.showPinnedNote {
                BuddyHeroCard(cornerRadius: 14, lightCapable: true) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Label("PINNED NOTE", systemImage: "pin.fill")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.orange)
                            Spacer()
                            Text("\(entry.notes.totalCount) notes total")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(subInk)
                        }
                        Text(entry.notes.pinnedTitle ?? "Notes Studio")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(ink)
                            .lineLimit(1)
                        Text(entry.notes.pinnedPreview ?? "Open Notes Studio to pin checklists & receipts.")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(subInk)
                            .lineLimit(2)
                    }
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                if let calURL = URL(string: "budgetapp://tool/calendar") {
                    Link(destination: calURL) {
                        BuddyHeroPill(title: "Calendar", systemImage: "calendar", tint: ink, fill: cardFill)
                    }
                }
                if let notesURL = URL(string: "budgetapp://tool/notes") {
                    Link(destination: notesURL) {
                        BuddyHeroPill(title: "Notes", systemImage: "note.text", tint: .orange, fill: cardFill)
                    }
                }
            }
        }
    }
}

// MARK: - Shared Super-App Timeline Provider

private struct SuperWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetBudgetSnapshot
    let isPrivacyMode: Bool
}

private struct SuperSnapshotProvider: TimelineProvider {
    private func resolved(_ isPreview: Bool) -> WidgetBudgetSnapshot {
        let saved = BudgetSharedBridge.loadSnapshot()
        return (isPreview && !saved.hasActiveData) ? .placeholder : saved
    }

    func placeholder(in context: Context) -> SuperWidgetEntry {
        SuperWidgetEntry(date: Date(), snapshot: .placeholder, isPrivacyMode: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (SuperWidgetEntry) -> Void) {
        completion(SuperWidgetEntry(
            date: Date(),
            snapshot: resolved(context.isPreview),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled()
        ))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SuperWidgetEntry>) -> Void) {
        let now = Date()
        let entry = SuperWidgetEntry(
            date: now,
            snapshot: BudgetSharedBridge.loadSnapshot(),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled()
        )
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

// MARK: - 4. Focus, Streaks & Badges Widget

struct StreakAndChallengeWidget: Widget {
    let kind = "StreakAndChallengeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SuperSnapshotProvider()) { entry in
            StreakAndChallengeWidgetView(entry: entry)
        }
        .configurationDisplayName("Streaks & Badges")
        .description("Track your No-Spend days, active streak, and unlocked BUDget milestone badges.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

private struct StreakAndChallengeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SuperWidgetEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var quietDays: Int { snap.noSpendDaysThisMonth ?? 0 }
    private var streak: Int { snap.activeStreakDays ?? 0 }
    private var earned: Int { snap.earnedBadgesCount ?? 0 }
    private var total: Int { max(1, snap.totalBadgesCount ?? 8) }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        Group {
            switch family {
            #if os(iOS)
            case .accessoryCircular:
                Gauge(value: min(1.0, Double(earned) / Double(total))) {
                    Image(systemName: "flame.fill")
                } currentValueLabel: {
                    Text("\(streak)d")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                }
                .gaugeStyle(.accessoryCircular)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("STREAK · \(streak)D ZERO-SPEND", systemImage: "flame.fill")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(.orange)
                    Text("\(quietDays) No-Spend days this month")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Text("\(earned)/\(total) Badges Unlocked")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("\(streak)d streak · \(quietDays) quiet · \(earned)/\(total) badges", systemImage: "flame.fill")
            #endif
            case .systemMedium:
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        BuddyHeroEyebrow(title: "NO-SPEND STREAK", systemImage: "flame.fill", tint: .orange)
                        Text("\(streak) Days")
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("\(quietDays) quiet days this month")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.green)
                        Spacer(minLength: 0)
                        BuddyHeroPill(title: "Focus Timer", systemImage: "timer", tint: .orange)
                    }
                    BuddyHeroCard(cornerRadius: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("BADGES UNLOCKED")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(WidgetLook.glow)
                            Text("\(earned) / \(total)")
                                .font(.system(size: 24, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                            ProgressView(value: Double(earned) / Double(total))
                                .tint(.orange)
                            Spacer(minLength: 0)
                            Text("Tap to open Focus & Badges")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.68))
                        }
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 6) {
                    BuddyHeroEyebrow(title: "STREAK", systemImage: "flame.fill", tint: .orange)
                    Text("\(streak)d")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("\(quietDays) quiet days")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.green)
                    Spacer(minLength: 0)
                    ProgressView(value: Double(earned) / Double(total))
                        .tint(.orange)
                    Text("\(earned)/\(total) Badges")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .widgetURL(URL(string: "budgetapp://tool/badges"))
        .containerBackground(for: .widget) {
            if isHome {
                BuddyHeroBackdrop(place: .grow, buddyOpacity: 0.20, orbOpacity: 0.24)
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - 5. Best Card & Perks Optimizer Widget

private struct CardPerksEntry: TimelineEntry {
    let date: Date
    let category: WidgetPerkCategoryChoice
    let perks: [WidgetCardPerkSummary]
}

private struct CardPerksProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CardPerksEntry {
        CardPerksEntry(date: Date(), category: .groceries, perks: WidgetBudgetSnapshot.placeholder.bestCardPerks ?? [])
    }

    func snapshot(for configuration: CardPerksWidgetConfigIntent, in context: Context) async -> CardPerksEntry {
        let saved = BudgetSharedBridge.loadSnapshot()
        let perks = (saved.bestCardPerks?.isEmpty == false ? saved.bestCardPerks : WidgetBudgetSnapshot.placeholder.bestCardPerks) ?? []
        return CardPerksEntry(date: Date(), category: configuration.category, perks: perks)
    }

    func timeline(for configuration: CardPerksWidgetConfigIntent, in context: Context) async -> Timeline<CardPerksEntry> {
        let saved = BudgetSharedBridge.loadSnapshot()
        let perks = saved.bestCardPerks ?? []
        let now = Date()
        let next = Calendar.current.date(byAdding: .minute, value: 45, to: now) ?? now.addingTimeInterval(2700)
        return Timeline(entries: [CardPerksEntry(date: now, category: configuration.category, perks: perks)], policy: .after(next))
    }
}

struct CardPerksOptimizerWidget: Widget {
    let kind = "CardPerksOptimizerWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: CardPerksWidgetConfigIntent.self, provider: CardPerksProvider()) { entry in
            CardPerksOptimizerWidgetView(entry: entry)
        }
        .configurationDisplayName("Best Card to Swipe")
        .description("See your highest-rewards card for Groceries, Dining, Gas, Travel or Everyday spend.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

private struct CardPerksOptimizerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CardPerksEntry

    private var selectedPick: WidgetCardPerkSummary? {
        entry.perks.first(where: { $0.category.localizedCaseInsensitiveContains(entry.category.rawValue) })
            ?? entry.perks.first
    }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        Group {
            switch family {
            #if os(iOS)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    if let pick = selectedPick {
                        VStack(spacing: 0) {
                            Image(systemName: "creditcard.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text(String(format: "%.1f%%", pick.cashbackPercent))
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                            Text(pick.last4.isEmpty ? "Card" : "•\(pick.last4)")
                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        }
                    } else {
                        Image(systemName: "creditcard")
                    }
                }
            case .accessoryRectangular:
                if let pick = selectedPick {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("BEST FOR \(entry.category.rawValue.uppercased())", systemImage: "sparkles")
                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                            .foregroundStyle(.purple)
                        Text(pick.cardName)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                        Text("\(String(format: "%.1f", pick.cashbackPercent))% rewards · •••• \(pick.last4)")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Label("Add Wallet Cards", systemImage: "creditcard")
                }
            case .accessoryInline:
                if let pick = selectedPick {
                    Label("Swipe \(pick.cardName) (\(String(format: "%.1f", pick.cashbackPercent))%)", systemImage: "creditcard.fill")
                } else {
                    Label("Best Card Optimizer", systemImage: "creditcard")
                }
            #endif
            case .systemMedium:
                HStack(spacing: 12) {
                    if let pick = selectedPick {
                        WidgetMiniCardSurface(
                            startHex: pick.colorHex,
                            endHex: pick.endColorHex ?? "1E0B38",
                            finishRaw: pick.finishStyleRaw,
                            customEmoji: pick.customEmoji,
                            customIcon: pick.customIcon,
                            textColorHex: pick.textColorHex,
                            cornerRadius: 16
                        ) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 5) {
                                    Text(entry.category.rawValue.uppercased())
                                        .font(.system(size: 8.5, weight: .black, design: .rounded))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(.white.opacity(0.20), in: Capsule())
                                    Spacer()
                                    if let tag = pick.accentTagText, !tag.isEmpty {
                                        Text(tag)
                                            .font(.system(size: 8.5, weight: .black, design: .rounded))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(.black.opacity(0.28), in: Capsule())
                                    }
                                }
                                Spacer(minLength: 0)
                                Text(pick.cardName)
                                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.75)
                                HStack(spacing: 4) {
                                    Text("\(String(format: "%.1f", pick.cashbackPercent))% BACK")
                                        .font(.system(size: 11, weight: .black, design: .rounded))
                                    if !pick.last4.isEmpty {
                                        Text("••\(pick.last4)")
                                            .font(.system(size: 10, weight: .bold, design: .rounded))
                                            .opacity(0.8)
                                    }
                                }
                                if let reason = pick.reason, !reason.isEmpty {
                                    Text(reason)
                                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                        .opacity(0.82)
                                        .lineLimit(1)
                                }
                            }
                            .padding(10)
                        }
                    } else {
                        BuddyHeroCard(cornerRadius: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                BuddyHeroEyebrow(title: "BEST FOR \(entry.category.rawValue.uppercased())", systemImage: "sparkles", tint: .purple)
                                Text("Add a Wallet Card")
                                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    BuddyHeroCard(cornerRadius: 14) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("TOP PICKS")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(WidgetLook.glow)
                            if entry.perks.isEmpty {
                                Text("Open Wallet to sync cards.")
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.7))
                            } else {
                                ForEach(entry.perks.prefix(4)) { item in
                                    HStack(spacing: 4) {
                                        Circle()
                                            .fill(item.color)
                                            .frame(width: 6, height: 6)
                                        Text(item.category)
                                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                            .foregroundStyle(.white.opacity(0.78))
                                        Spacer()
                                        Text("\(String(format: "%.1f", item.cashbackPercent))%")
                                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                                            .foregroundStyle(.green)
                                    }
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            default:
                if let pick = selectedPick {
                    WidgetMiniCardSurface(
                        startHex: pick.colorHex,
                        endHex: pick.endColorHex ?? "1E0B38",
                        finishRaw: pick.finishStyleRaw,
                        customEmoji: pick.customEmoji,
                        customIcon: pick.customIcon,
                        textColorHex: pick.textColorHex,
                        cornerRadius: 16
                    ) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(entry.category.rawValue.uppercased())
                                    .font(.system(size: 8.5, weight: .black, design: .rounded))
                                    .opacity(0.85)
                                Spacer()
                                if let emoji = pick.customEmoji, !emoji.isEmpty {
                                    Text(emoji).font(.caption)
                                }
                            }
                            Text("\(String(format: "%.1f", pick.cashbackPercent))%")
                                .font(.system(size: 27, weight: .heavy, design: .rounded))
                            Text(pick.cardName)
                                .font(.system(size: 13.5, weight: .heavy, design: .rounded))
                                .lineLimit(2)
                            Spacer(minLength: 0)
                            Text("Swipe •••• \(pick.last4)")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .opacity(0.85)
                        }
                        .padding(11)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        BuddyHeroEyebrow(title: entry.category.rawValue.uppercased(), systemImage: "creditcard.fill", tint: .purple)
                        Text("Add Card")
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .widgetURL(URL(string: "budgetapp://tab/cards"))
        .containerBackground(for: .widget) {
            if isHome {
                BuddyHeroBackdrop(place: .money, buddyOpacity: 0.18, orbOpacity: 0.24)
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - 6. Subscriptions Radar & Free Trials Widget

struct SubscriptionsRadarWidget: Widget {
    let kind = "SubscriptionsRadarWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SuperSnapshotProvider()) { entry in
            SubscriptionsRadarWidgetView(entry: entry)
        }
        .configurationDisplayName("Subscription Radar")
        .description("Monthly recurring burn, price hikes, duplicate alerts, and trials ending soon.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

private struct SubscriptionsRadarWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SuperWidgetEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var monthly: Double { snap.subscriptionMonthlyTotal ?? 0 }
    private var count: Int { snap.subscriptionCount ?? 0 }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        Group {
            switch family {
            #if os(iOS)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 11, weight: .bold))
                        Text("\(count) sub")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        Text(BudgetSharedBridge.formatLockScreenCurrency(monthly, privacyHidden: hidden))
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                    }
                    .minimumScaleFactor(0.6)
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("SUBSCRIPTIONS (\(count))", systemImage: "dot.radiowaves.left.and.right")
                        .font(.system(size: 9.5, weight: .black, design: .rounded))
                        .foregroundStyle(.purple)
                    Text("\(BudgetSharedBridge.formatCurrency(monthly, privacyHidden: hidden))/mo")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                    Text(snap.upcomingTrialAlert ?? snap.subscriptionAlertSummary ?? "No urgent hikes")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(snap.upcomingTrialAlert != nil || snap.subscriptionAlertSummary != nil ? .orange : .secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("\(count) subs · \(BudgetSharedBridge.formatLockScreenCurrency(monthly, privacyHidden: hidden))/mo", systemImage: "dot.radiowaves.left.and.right")
            #endif
            case .systemMedium:
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        BuddyHeroEyebrow(title: "SUBSCRIPTION RADAR", systemImage: "dot.radiowaves.left.and.right", tint: .purple)
                        Text(BudgetSharedBridge.formatCurrency(monthly, privacyHidden: hidden, compact: true))
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("\(count) active / month · \(BudgetSharedBridge.formatCurrency(monthly * 12, privacyHidden: hidden, compact: true))/yr")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.78))
                        Spacer(minLength: 0)
                    }
                    BuddyHeroCard(cornerRadius: 14) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("ALERTS & TRIALS")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.orange)
                            if let trial = snap.upcomingTrialAlert {
                                Label(trial, systemImage: "bell.badge.fill")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(.orange)
                                    .lineLimit(2)
                            }
                            if let alert = snap.subscriptionAlertSummary {
                                Label(alert, systemImage: "exclamationmark.triangle.fill")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(.yellow)
                                    .lineLimit(2)
                            }
                            if snap.upcomingTrialAlert == nil && snap.subscriptionAlertSummary == nil {
                                Text("All recurring charges look steady this month.")
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                                    .foregroundStyle(.green)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 6) {
                    BuddyHeroEyebrow(title: "RADAR", systemImage: "dot.radiowaves.left.and.right", tint: .purple)
                    Text(BudgetSharedBridge.formatCurrency(monthly, privacyHidden: hidden, compact: true))
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("\(count) recurring / mo")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                    Spacer(minLength: 0)
                    if let alert = snap.upcomingTrialAlert ?? snap.subscriptionAlertSummary {
                        Text(alert)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.orange)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://tool/subscriptions"))
        .containerBackground(for: .widget) {
            if isHome {
                BuddyHeroBackdrop(place: .slow, buddyOpacity: 0.16, orbOpacity: 0.24)
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - 7. My Car & Fuel Tracker Widget

struct CarAndFuelWidget: Widget {
    let kind = "CarAndFuelWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SuperSnapshotProvider()) { entry in
            CarAndFuelWidgetView(entry: entry)
        }
        .configurationDisplayName("My Car & Fuel")
        .description("Latest gas fill-up, upcoming service interval, and work kilometres driven.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

private struct CarAndFuelWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SuperWidgetEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var fuel: Double? { snap.carLastFuelSpend }
    private var serviceText: String { snap.carNextServiceText ?? "Log fill-ups & services" }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        Group {
            switch family {
            #if os(iOS)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "car.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("Fuel")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        Text(fuel.map { BudgetSharedBridge.formatLockScreenCurrency($0, privacyHidden: hidden) } ?? "—")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                    }
                    .minimumScaleFactor(0.6)
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("MY CAR & FUEL", systemImage: "car.fill")
                        .font(.system(size: 9.5, weight: .black, design: .rounded))
                        .foregroundStyle(.blue)
                    Text(fuel.map { "Last fill \(BudgetSharedBridge.formatCurrency($0, privacyHidden: hidden))" } ?? "No fill-ups yet")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Text(serviceText)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label(serviceText, systemImage: "car.fill")
            #endif
            case .systemMedium:
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        BuddyHeroEyebrow(title: "MY CAR", systemImage: "car.fill", tint: .blue)
                        Text(fuel.map { BudgetSharedBridge.formatCurrency($0, privacyHidden: hidden) } ?? "Ready")
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(fuel == nil ? "Tap to add fill-up" : "Last fuel fill-up")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.75))
                        Spacer(minLength: 0)
                    }
                    BuddyHeroCard(cornerRadius: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("NEXT SERVICE")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.cyan)
                            Text(serviceText)
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                            if let km = snap.workKmDriven, km > 0 {
                                Text("\(Int(km.rounded())) work km YTD")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.green)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 6) {
                    BuddyHeroEyebrow(title: "MY CAR", systemImage: "car.fill", tint: .blue)
                    Text(fuel.map { BudgetSharedBridge.formatCurrency($0, privacyHidden: hidden, compact: true) } ?? "—")
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(fuel == nil ? "Track gas & service" : "Last fill-up")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer(minLength: 0)
                    Text(serviceText)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.cyan)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://tool/car"))
        .containerBackground(for: .widget) {
            if isHome {
                BuddyHeroBackdrop(place: .plan, buddyOpacity: 0.16, orbOpacity: 0.24)
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - 8. Work, Kilometres & Tax Reserve Widget

struct TaxAndWorkEstimatorWidget: Widget {
    let kind = "TaxAndWorkEstimatorWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SuperSnapshotProvider()) { entry in
            TaxAndWorkEstimatorWidgetView(entry: entry)
        }
        .configurationDisplayName("Work & Tax Reserve")
        .description("Year-to-date job & gig earnings, suggested CRA tax set-aside, and business km.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

private struct TaxAndWorkEstimatorWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SuperWidgetEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var ytd: Double { snap.workYTDEarnings ?? 0 }
    private var reserve: Double { snap.workTaxReserve ?? 0 }
    private var km: Double { snap.workKmDriven ?? 0 }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        Group {
            switch family {
            #if os(iOS)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "briefcase.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("Tax")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        Text(BudgetSharedBridge.formatLockScreenCurrency(reserve, privacyHidden: hidden))
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                    }
                    .minimumScaleFactor(0.6)
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("WORK & TAX YTD", systemImage: "briefcase.fill")
                        .font(.system(size: 9.5, weight: .black, design: .rounded))
                        .foregroundStyle(.yellow)
                    Text("Earned \(BudgetSharedBridge.formatCurrency(ytd, privacyHidden: hidden, compact: true))")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                    Text("Tax hold \(BudgetSharedBridge.formatCurrency(reserve, privacyHidden: hidden, compact: true)) · \(Int(km.rounded())) km")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("YTD \(BudgetSharedBridge.formatLockScreenCurrency(ytd, privacyHidden: hidden)) · Tax \(BudgetSharedBridge.formatLockScreenCurrency(reserve, privacyHidden: hidden))", systemImage: "briefcase.fill")
            #endif
            case .systemMedium:
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        BuddyHeroEyebrow(title: "WORK EARNINGS YTD", systemImage: "briefcase.fill", tint: .yellow)
                        Text(BudgetSharedBridge.formatCurrency(ytd, privacyHidden: hidden, compact: true))
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("\(Int(km.rounded())) work km logged")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.cyan)
                        Spacer(minLength: 0)
                    }
                    BuddyHeroCard(cornerRadius: 14) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("TAX SET-ASIDE")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.orange)
                            Text(BudgetSharedBridge.formatCurrency(reserve, privacyHidden: hidden))
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                                .foregroundStyle(.orange)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text("Export CRA CSV inside Work & Taxes.")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.7))
                            Spacer(minLength: 0)
                        }
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 6) {
                    BuddyHeroEyebrow(title: "WORK & TAX", systemImage: "briefcase.fill", tint: .yellow)
                    Text(BudgetSharedBridge.formatCurrency(ytd, privacyHidden: hidden, compact: true))
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Hold \(BudgetSharedBridge.formatCurrency(reserve, privacyHidden: hidden, compact: true))")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.orange)
                    Spacer(minLength: 0)
                    Text("\(Int(km.rounded())) km YTD")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://tool/work"))
        .containerBackground(for: .widget) {
            if isHome {
                BuddyHeroBackdrop(place: .plan, buddyOpacity: 0.16, orbOpacity: 0.22)
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - 9. Live FX & Calculator Quick-Ref Widget

private struct FXWidgetEntry: TimelineEntry {
    let date: Date
    let base: WidgetFXCurrencyChoice
    let target: WidgetFXCurrencyChoice
    let rates: [String: Double]
}

private struct FXWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> FXWidgetEntry {
        FXWidgetEntry(date: Date(), base: .CAD, target: .USD, rates: WidgetBudgetSnapshot.defaultFXRatesVsCAD)
    }

    func snapshot(for configuration: FXConverterWidgetConfigIntent, in context: Context) async -> FXWidgetEntry {
        FXWidgetEntry(
            date: Date(),
            base: configuration.baseCurrency,
            target: configuration.targetCurrency,
            rates: BudgetSharedBridge.resolvedFXRatesVsCAD()
        )
    }

    func timeline(for configuration: FXConverterWidgetConfigIntent, in context: Context) async -> Timeline<FXWidgetEntry> {
        let now = Date()
        let entry = FXWidgetEntry(
            date: now,
            base: configuration.baseCurrency,
            target: configuration.targetCurrency,
            rates: BudgetSharedBridge.resolvedFXRatesVsCAD()
        )
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now.addingTimeInterval(3600)
        return Timeline(entries: [entry], policy: .after(next))
    }
}

struct CalculatorAndFXWidget: Widget {
    let kind = "CalculatorAndFXWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: FXConverterWidgetConfigIntent.self, provider: FXWidgetProvider()) { entry in
            CalculatorAndFXWidgetView(entry: entry)
        }
        .configurationDisplayName("Live Currency & FX")
        .description("Instant currency conversion cheat-sheet with configurable base and target pairs.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

private struct CalculatorAndFXWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FXWidgetEntry

    private var unitRate: Double {
        BudgetSharedBridge.convertFX(1.0, from: entry.base.rawValue, to: entry.target.rawValue, ratesVsCAD: entry.rates)
    }
    private var rateText: String {
        unitRate >= 10 ? String(format: "%.2f", unitRate) : String(format: "%.3f", unitRate)
    }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        Group {
            switch family {
            #if os(iOS)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Text("\(entry.base.rawValue)→\(entry.target.rawValue)")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        Text(rateText)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                    }
                    .minimumScaleFactor(0.6)
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("\(entry.base.rawValue) → \(entry.target.rawValue) FX", systemImage: "arrow.left.arrow.right")
                        .font(.system(size: 9.5, weight: .black, design: .rounded))
                        .foregroundStyle(.green)
                    Text("1 \(entry.base.rawValue) = \(rateText) \(entry.target.rawValue)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Text("100 = \(String(format: "%.2f", unitRate * 100)) \(entry.target.rawValue)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("1 \(entry.base.rawValue) = \(rateText) \(entry.target.rawValue)", systemImage: "dollarsign.arrow.circlepath")
            #endif
            case .systemMedium:
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        BuddyHeroEyebrow(title: "FX CONVERTER", systemImage: "arrow.left.arrow.right", tint: .green)
                        Text("1 \(entry.base.rawValue)")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.75))
                        Text("\(rateText) \(entry.target.rawValue)")
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(.green)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        Text("Open Calculator & Units")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    BuddyHeroCard(cornerRadius: 14) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("QUICK TABLE")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(WidgetLook.glow)
                            ForEach([10, 50, 100, 500], id: \.self) { amt in
                                let out = BudgetSharedBridge.convertFX(Double(amt), from: entry.base.rawValue, to: entry.target.rawValue, ratesVsCAD: entry.rates)
                                HStack {
                                    Text("\(amt) \(entry.base.rawValue)")
                                        .foregroundStyle(.white.opacity(0.75))
                                    Spacer()
                                    Text("\(String(format: "%.1f", out)) \(entry.target.rawValue)")
                                        .fontWeight(.heavy)
                                        .foregroundStyle(.white)
                                }
                                .font(.system(size: 10.5, design: .rounded))
                            }
                        }
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 6) {
                    BuddyHeroEyebrow(title: "\(entry.base.rawValue) → \(entry.target.rawValue)", systemImage: "dollarsign.arrow.circlepath", tint: .green)
                    Text(rateText)
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundStyle(.green)
                        .lineLimit(1)
                    Text(entry.target.rawValue)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer(minLength: 0)
                    Text("100 = \(String(format: "%.1f", unitRate * 100))")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .widgetURL(URL(string: "budgetapp://tool/calculator"))
        .containerBackground(for: .widget) {
            if isHome {
                BuddyHeroBackdrop(place: .money, buddyOpacity: 0.14, orbOpacity: 0.22)
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - 10. Super Hub All-in-One Command Widget

struct SuperHubCommandWidget: Widget {
    let kind = "SuperHubCommandWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SuperSnapshotProvider()) { entry in
            SuperHubCommandWidgetView(entry: entry)
        }
        .configurationDisplayName("BUDget Super Hub")
        .description("All-in-one command deck with Safe Today, Password Vault, VPN Shield & 1-tap tool launchers.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct SuperHubCommandWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SuperWidgetEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var vpnOn: Bool { snap.vpnShieldActive ?? BudgetSharedBridge.isVPNShieldActive() }

    var body: some View {
        Group {
            switch family {
            case .systemLarge:
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        BuddyHeroEyebrow(title: "BUDGET SUPER HUB", systemImage: "square.grid.2x2.fill", tint: WidgetLook.glow)
                        Spacer()
                        Button(intent: ToggleVPNShieldWidgetIntent()) {
                            BuddyHeroPill(title: vpnOn ? "VPN On" : "VPN Off", systemImage: vpnOn ? "lock.shield.fill" : "shield.slash", tint: vpnOn ? .green : .orange)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
                        hubStatBox(title: "SAFE TODAY", value: BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: hidden, compact: true), tint: .green)
                        hubStatBox(title: "STREAK", value: "\(snap.activeStreakDays ?? 0)d", tint: .orange)
                        hubStatBox(title: "VAULT", value: "\(snap.passwordHealthScore ?? 100)%", tint: .cyan)
                    }

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        hubTile(title: "Log Transaction", icon: "plus.circle.fill", tint: .green, url: "budgetapp://tab/add")
                        hubTile(title: "Clock & Timers", icon: "timer", tint: .orange, url: "budgetapp://tool/clock")
                        hubTile(title: "Calculator & FX", icon: "function", tint: .indigo, url: "budgetapp://tool/calculator")
                        hubTile(title: "Notes Studio", icon: "note.text", tint: .yellow, url: "budgetapp://tool/notes")
                        hubTile(title: "Password Vault", icon: "key.viewfinder", tint: .mint, url: "budgetapp://tool/passwords")
                        hubTile(title: "Focus & Badges", icon: "flame.circle.fill", tint: .pink, url: "budgetapp://tool/badges")
                    }

                    Spacer(minLength: 0)
                }
            case .systemMedium:
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        BuddyHeroEyebrow(title: "BUDGET COMMAND", systemImage: "square.grid.2x2.fill", tint: WidgetLook.glow)
                        Spacer()
                        Text("Safe \(BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: hidden, compact: true))")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .foregroundStyle(.green)
                    }
                    HStack(spacing: 8) {
                        hubTile(title: "Log", icon: "plus.circle.fill", tint: .green, url: "budgetapp://tab/add")
                        hubTile(title: "Clock", icon: "timer", tint: .orange, url: "budgetapp://tool/clock")
                        hubTile(title: "Calc FX", icon: "function", tint: .indigo, url: "budgetapp://tool/calculator")
                        hubTile(title: "Vault", icon: "key.viewfinder", tint: .mint, url: "budgetapp://tool/passwords")
                    }
                    HStack(spacing: 8) {
                        hubTile(title: "Notes", icon: "note.text", tint: .yellow, url: "budgetapp://tool/notes")
                        hubTile(title: "Badges", icon: "flame.circle.fill", tint: .pink, url: "budgetapp://tool/badges")
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 6) {
                    BuddyHeroEyebrow(title: "SUPER HUB", systemImage: "square.grid.2x2.fill", tint: WidgetLook.glow)
                    Text(BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: hidden, compact: true))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(.green)
                    Text("Safe to spend today")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer(minLength: 0)
                    HStack {
                        Text("\(snap.earnedBadgesCount ?? 0)/\(snap.totalBadgesCount ?? 8) Badges")
                        Spacer()
                        Text(vpnOn ? "VPN On" : "VPN Off")
                            .foregroundStyle(vpnOn ? .green : .orange)
                    }
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://ai-coach"))
        .containerBackground(for: .widget) {
            BuddyHeroBackdrop(place: .money, buddyOpacity: 0.22, orbOpacity: 0.24)
        }
    }

    private func hubStatBox(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 8.5, weight: .black, design: .rounded))
                .foregroundStyle(.white.opacity(0.65))
            Text(value)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private func hubTile(title: String, icon: String, tint: Color, url: String) -> some View {
        if let dest = URL(string: url) {
            Link(destination: dest) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(tint)
                    Text(title)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.09), in: .rect(cornerRadius: 12, style: .continuous))
            }
        }
    }
}

// MARK: - 11. Wallet Cards, Loyalty Points & Gift Passes Showcase Widget

struct WalletAndPassesShowcaseWidget: Widget {
    let kind = "WalletAndPassesShowcaseWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SuperSnapshotProvider()) { entry in
            WalletAndPassesShowcaseView(entry: entry)
        }
        .configurationDisplayName("Cards & Passes Studio")
        .description("Showcase your customized Wallet cards, loyalty points progress, and gift card balances.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        #endif
    }
}

private struct WalletAndPassesShowcaseView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SuperWidgetEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var cards: [WidgetWalletCardSummary] { snap.walletCards ?? [] }
    private var passes: [WatchPassCardPayload] { snap.openPasses ?? [] }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium || family == .systemLarge }

    private var topPointsPass: WatchPassCardPayload? {
        passes.first(where: { $0.pointsNumericBalance != nil || $0.pointsGoal != nil }) ?? passes.first
    }

    var body: some View {
        Group {
            switch family {
            #if os(iOS)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    if let p = topPointsPass, let frac = p.pointsProgressFraction {
                        Gauge(value: frac) {
                            Text(p.customEmoji?.isEmpty == false ? (p.customEmoji ?? "★") : "★")
                                .font(.system(size: 11))
                        } currentValueLabel: {
                            Text("\(Int((frac * 100).rounded()))%")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                        }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(.purple)
                    } else if let c = cards.first {
                        VStack(spacing: 0) {
                            Text(c.customEmoji?.isEmpty == false ? (c.customEmoji ?? "💳") : "💳")
                                .font(.system(size: 11))
                            Text(BudgetSharedBridge.formatLockScreenCurrency(c.available, privacyHidden: hidden))
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .minimumScaleFactor(0.6)
                        }
                    } else {
                        Image(systemName: "wallet.pass.fill")
                    }
                }
            case .accessoryRectangular:
                if let p = topPointsPass {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            if let e = p.customEmoji, !e.isEmpty { Text(e) }
                            Text(p.label)
                                .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                                .lineLimit(1)
                            Spacer()
                            if let tier = p.tierBadge, !tier.isEmpty {
                                Text(tier)
                                    .font(.system(size: 8.5, weight: .black, design: .rounded))
                            }
                        }
                        if let sec = p.secondaryValue, !sec.isEmpty {
                            Text(hidden ? "••••" : sec)
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                        }
                        if let frac = p.pointsProgressFraction {
                            ProgressView(value: frac)
                                .tint(.purple)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else if let c = cards.first {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(c.customEmoji ?? "💳") \(c.nickname) ••\(c.last4)")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                        Text(BudgetSharedBridge.formatCurrency(c.available, privacyHidden: hidden))
                            .font(.system(size: 14, weight: .black, design: .rounded))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Label("Add Cards & Passes", systemImage: "wallet.pass")
                }
            case .accessoryInline:
                if let p = topPointsPass, let sec = p.secondaryValue, !sec.isEmpty {
                    Label("\(p.label) · \(hidden ? "••••" : sec)", systemImage: "wallet.pass.fill")
                } else if let c = cards.first {
                    Label("\(c.nickname) \(BudgetSharedBridge.formatLockScreenCurrency(c.available, privacyHidden: hidden))", systemImage: "creditcard.fill")
                } else {
                    Label("Cards & Passes", systemImage: "wallet.pass.fill")
                }
            #endif
            case .systemLarge:
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        BuddyHeroEyebrow(title: "CARDS & PASSES STUDIO", systemImage: "wallet.pass.fill", tint: WidgetLook.glow)
                        Spacer()
                        WidgetBudBronzeCoin(size: 26, styleRaw: snap.budCoinStyleRaw, outfitRaw: snap.buddyOutfitRaw)
                    }

                    if !cards.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(cards.prefix(2)) { card in
                                showcaseCardTile(card)
                            }
                        }
                        .frame(height: 112)
                    }

                    Text("PASSES & REWARDS")
                        .font(.system(size: 9.5, weight: .black, design: .rounded))
                        .foregroundStyle(WidgetLook.glow)

                    if passes.isEmpty {
                        BuddyHeroCard {
                            Text("Customize passes, gift cards & points in BUDget Vault.")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    } else {
                        VStack(spacing: 7) {
                            ForEach(passes.prefix(3)) { pass in
                                showcasePassRow(pass)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            case .systemMedium:
                HStack(spacing: 10) {
                    if let card = cards.first {
                        showcaseCardTile(card)
                    } else {
                        BuddyHeroCard {
                            VStack(alignment: .leading, spacing: 4) {
                                BuddyHeroEyebrow(title: "WALLET", systemImage: "creditcard.fill", tint: WidgetLook.glow)
                                Text("Add Card")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                Spacer()
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("PASSES")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(WidgetLook.glow)
                            Spacer()
                            WidgetBudBronzeCoin(size: 20, styleRaw: snap.budCoinStyleRaw, outfitRaw: snap.buddyOutfitRaw)
                        }
                        if passes.isEmpty {
                            BuddyHeroCard {
                                Text("No passes yet")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.7))
                            }
                        } else {
                            ForEach(passes.prefix(2)) { pass in
                                showcasePassRow(pass)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
            default:
                if let card = cards.first {
                    showcaseCardTile(card)
                } else if let pass = topPointsPass {
                    showcasePassRow(pass)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            BuddyHeroEyebrow(title: "WALLET", systemImage: "wallet.pass.fill", tint: WidgetLook.glow)
                            Spacer()
                            WidgetBudBronzeCoin(size: 22, styleRaw: snap.budCoinStyleRaw, outfitRaw: snap.buddyOutfitRaw)
                        }
                        Text("Design a Card")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                }
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://tab/passes"))
        .containerBackground(for: .widget) {
            if isHome {
                BuddyHeroBackdrop(place: .wallet, buddyOpacity: 0.14, orbOpacity: 0.22)
            } else {
                Color.clear
            }
        }
    }

    private func showcaseCardTile(_ card: WidgetWalletCardSummary) -> some View {
        WidgetMiniCardSurface(
            startHex: card.colorStartHex,
            endHex: card.colorEndHex,
            finishRaw: card.finishStyleRaw,
            customEmoji: card.customEmoji,
            customIcon: card.customIcon,
            textColorHex: card.textColorHex,
            cornerRadius: 16
        ) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    if let emoji = card.customEmoji, !emoji.isEmpty {
                        Text(emoji).font(.caption)
                    } else if let icon = card.customIcon, !icon.isEmpty {
                        Image(systemName: icon).font(.system(size: 10, weight: .bold))
                    }
                    Text(card.nickname)
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if let tag = card.accentTagText, !tag.isEmpty {
                        Text(tag)
                            .font(.system(size: 8, weight: .black, design: .rounded))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.28), in: Capsule())
                    }
                }
                Spacer(minLength: 0)
                Text(BudgetSharedBridge.formatCurrency(card.available, privacyHidden: hidden, compact: true))
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack {
                    Text("\(card.networkRaw) ••\(card.last4)")
                    Spacer()
                    if card.cashbackPercent > 0 {
                        Text(String(format: "%.1f%%", card.cashbackPercent))
                    }
                }
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .opacity(0.85)
            }
            .padding(10)
        }
    }

    private func showcasePassRow(_ pass: WatchPassCardPayload) -> some View {
        WidgetMiniCardSurface(
            startHex: pass.colorHex,
            endHex: pass.secondaryColorHex ?? "1E0B38",
            finishRaw: pass.finishStyleRaw,
            customEmoji: pass.customEmoji,
            customIcon: pass.customIcon,
            textColorHex: pass.textColorHex,
            cornerRadius: 12
        ) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    if let e = pass.customEmoji, !e.isEmpty {
                        Text(e).font(.caption2)
                    } else if let icon = pass.customIcon, !icon.isEmpty {
                        Image(systemName: icon).font(.system(size: 10, weight: .bold))
                    }
                    Text(pass.label)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if let tier = pass.tierBadge, !tier.isEmpty {
                        Text(tier)
                            .font(.system(size: 7.5, weight: .black, design: .rounded))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(.black.opacity(0.28), in: Capsule())
                    }
                }
                HStack {
                    if let val = pass.secondaryValue, !val.isEmpty {
                        Text(hidden ? "••••" : val)
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    } else if !pass.issuer.isEmpty {
                        Text(pass.issuer)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .opacity(0.8)
                    }
                    Spacer()
                    if let frac = pass.pointsProgressFraction {
                        Text("\(Int((frac * 100).rounded()))%")
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    }
                }
                if let frac = pass.pointsProgressFraction {
                    ProgressView(value: frac)
                        .tint(.white)
                        .scaleEffect(x: 1, y: 0.75, anchor: .center)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
        }
    }
}


