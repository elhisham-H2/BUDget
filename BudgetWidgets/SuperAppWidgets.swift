import AppIntents
import SwiftUI
import WidgetKit

private func superAppFamilies(_ home: [WidgetFamily], lock: [WidgetFamily]) -> [WidgetFamily] {
    #if os(iOS)
    return home + lock
    #else
    return home
    #endif
}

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
        .supportedFamilies(superAppFamilies(
            [.systemSmall, .systemMedium, .systemLarge],
            lock: [.accessoryCircular, .accessoryRectangular, .accessoryInline]
        ))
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
            showTimerAndAlarm: configuration.showTimerAndAlarm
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
                showTimerAndAlarm: configuration.showTimerAndAlarm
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
        .supportedFamilies(superAppFamilies(
            [.systemSmall, .systemMedium, .systemLarge],
            lock: [.accessoryCircular, .accessoryRectangular, .accessoryInline]
        ))
    }
}

private struct WidgetAnalogDial: View {
    let date: Date
    let timeZone: TimeZone
    var tint: Color = WidgetLook.glow

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let r = min(rect.width, rect.height) / 2

            context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(0.08)))
            context.stroke(Path(ellipseIn: rect), with: .color(tint.opacity(0.65)), lineWidth: 2)

            for tick in 0..<12 {
                let angle = Double(tick) * .pi / 6 - .pi / 2
                let inner = CGPoint(x: center.x + cos(angle) * (r * 0.78), y: center.y + sin(angle) * (r * 0.78))
                let outer = CGPoint(x: center.x + cos(angle) * (r * 0.92), y: center.y + sin(angle) * (r * 0.92))
                var p = Path()
                p.move(to: inner)
                p.addLine(to: outer)
                context.stroke(p, with: .color(Color.white.opacity(tick % 3 == 0 ? 0.9 : 0.45)), lineWidth: tick % 3 == 0 ? 2 : 1)
            }

            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = timeZone
            let hour = Double(cal.component(.hour, from: date) % 12)
            let minute = Double(cal.component(.minute, from: date))

            let hourAngle = (hour + minute / 60.0) * (.pi / 6) - .pi / 2
            var hourPath = Path()
            hourPath.move(to: center)
            hourPath.addLine(to: CGPoint(x: center.x + cos(hourAngle) * (r * 0.52), y: center.y + sin(hourAngle) * (r * 0.52)))
            context.stroke(hourPath, with: .color(.white), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))

            let minuteAngle = minute * (.pi / 30) - .pi / 2
            var minPath = Path()
            minPath.move(to: center)
            minPath.addLine(to: CGPoint(x: center.x + cos(minuteAngle) * (r * 0.76), y: center.y + sin(minuteAngle) * (r * 0.76)))
            context.stroke(minPath, with: .color(tint), style: StrokeStyle(lineWidth: 2.1, lineCap: .round))

            context.fill(Path(ellipseIn: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)), with: .color(.orange))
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

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tool/clock"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: .night, buddyOpacity: 0.22, orbOpacity: 0.24)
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
            mediumView
        default:
            smallView
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if entry.showDial {
                    WidgetAnalogDial(date: entry.date, timeZone: featuredTZ, tint: .orange)
                        .frame(width: 44, height: 44)
                } else {
                    BuddyHeroEyebrow(title: "WORLD", systemImage: "globe", tint: .orange)
                }
                Spacer()
                if entry.configuredCity == nil {
                    Button(intent: CycleClockCityWidgetIntent()) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(6)
                            .background(Color.white.opacity(0.14), in: .circle)
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(featuredCity.name)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.orange)
                .lineLimit(1)

            Text(formattedClock(in: featuredCity.identifier, date: entry.date))
                .font(.system(size: entry.showDial ? 22 : 28, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Spacer(minLength: 0)

            if entry.showTimerAndAlarm, let timer = entry.snapshot.activeTimer, timer.isRunning, let end = timer.endDate, end > entry.date {
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                        .foregroundStyle(.green)
                    Text(timerInterval: entry.date...end, countsDown: true)
                        .monospacedDigit()
                }
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.green.opacity(0.22), in: .capsule)
            } else if entry.showTimerAndAlarm, let alarmDate = entry.snapshot.nextAlarmDate {
                BuddyHeroPill(title: "Alarm \(alarmDate.formatted(date: .omitted, time: .shortened))", systemImage: "alarm.fill", tint: .orange)
            } else {
                BuddyHeroPill(title: hourOffsetLabel(for: featuredCity.identifier, at: entry.date), systemImage: "globe")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var mediumView: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    if entry.showDial {
                        WidgetAnalogDial(date: entry.date, timeZone: featuredTZ, tint: .orange)
                            .frame(width: 48, height: 48)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        if entry.configuredCity == nil {
                            Button(intent: CycleClockCityWidgetIntent()) {
                                HStack(spacing: 3) {
                                    Text(featuredCity.name.uppercased())
                                        .font(.system(size: 10, weight: .black, design: .rounded))
                                        .foregroundStyle(.orange)
                                    Image(systemName: "chevron.right.circle.fill")
                                        .font(.system(size: 9))
                                        .foregroundStyle(.orange.opacity(0.8))
                                }
                            }
                            .buttonStyle(.plain)
                        } else {
                            Text(featuredCity.name.uppercased())
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(.orange)
                        }

                        Text(formattedClock(in: featuredCity.identifier, date: entry.date))
                            .font(.system(size: entry.showDial ? 20 : 25, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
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
                        .foregroundStyle(.white)
                    } else if let alarmDate = entry.snapshot.nextAlarmDate {
                        Label("Alarm \(alarmDate.formatted(date: .omitted, time: .shortened))", systemImage: "alarm.fill")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.84))
                            .lineLimit(1)
                    }

                    HStack(spacing: 5) {
                        ForEach([(5, "5m"), (15, "15m"), (25, "25m")], id: \.0) { mins, lbl in
                            Button(intent: StartQuickTimerWidgetIntent(label: "\(mins)m Focus", seconds: Double(mins * 60))) {
                                BuddyHeroPill(title: lbl, systemImage: "play.fill", fill: WidgetLook.fill.opacity(0.42))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    BuddyHeroPill(title: hourOffsetLabel(for: featuredCity.identifier, at: entry.date), systemImage: "globe")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            BuddyHeroCard(cornerRadius: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("WORLD CLOCK")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .foregroundStyle(WidgetLook.glow)
                    ForEach(cities.prefix(3)) { city in
                        HStack {
                            Text(city.name)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(formattedClock(in: city.identifier, date: entry.date))
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.86))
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
                    WidgetAnalogDial(date: entry.date, timeZone: featuredTZ, tint: .orange)
                        .frame(width: 68, height: 68)
                }
                VStack(alignment: .leading, spacing: 2) {
                    BuddyHeroEyebrow(title: "CLOCK & TIMERS", systemImage: "clock.fill", tint: .orange)
                    Text(formattedClock(in: featuredCity.identifier, date: entry.date))
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("\(featuredCity.name) · \(hourOffsetLabel(for: featuredCity.identifier, at: entry.date))")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer(minLength: 0)
                if entry.configuredCity == nil {
                    Button(intent: CycleClockCityWidgetIntent()) {
                        BuddyHeroPill(title: "City", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(.plain)
                }
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(cities.prefix(4)) { city in
                    BuddyHeroCard(cornerRadius: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(city.name)
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(hourOffsetLabel(for: city.identifier, at: entry.date))
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            Spacer(minLength: 4)
                            Text(formattedClock(in: city.identifier, date: entry.date))
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }

            if entry.showTimerAndAlarm {
                BuddyHeroCard(cornerRadius: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("LIVE TIMER & ALARM", systemImage: "timer")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.green)
                            Spacer()
                            if let alarmDate = entry.snapshot.nextAlarmDate {
                                Text("Alarm: \(alarmDate.formatted(date: .omitted, time: .shortened))")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.orange)
                            }
                        }
                        if let timer = entry.snapshot.activeTimer, timer.isRunning, let end = timer.endDate, end > entry.date {
                            HStack {
                                Text(timer.label)
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text(timerInterval: entry.date...end, countsDown: true)
                                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.green)
                            }
                        } else {
                            Text("Tap a preset below to start a live countdown timer.")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.72))
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            if entry.showTimerAndAlarm {
                HStack(spacing: 6) {
                    ForEach([(5, "5m Break"), (15, "15m"), (25, "25m Focus"), (45, "45m")], id: \.0) { mins, lbl in
                        Button(intent: StartQuickTimerWidgetIntent(label: lbl, seconds: Double(mins * 60))) {
                            BuddyHeroPill(title: lbl, systemImage: "play.fill", fill: WidgetLook.fill.opacity(0.45))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

// MARK: - 3. Planner, Reminders & Notes Widget

struct PlannerNotesEntry: TimelineEntry {
    let date: Date
    let planner: WidgetPlannerSnapshot
    let notes: WidgetNoteSummaryPayload
}

struct PlannerNotesProvider: TimelineProvider {
    func placeholder(in context: Context) -> PlannerNotesEntry {
        PlannerNotesEntry(date: Date(), planner: .placeholder, notes: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (PlannerNotesEntry) -> Void) {
        let p = PlannerSharedBridge.load() ?? (context.isPreview ? .placeholder : WidgetPlannerSnapshot(openCount: 0, urgentCount: 0, tasks: [], updatedAt: Date()))
        let n = NotesSharedBridge.load() ?? (context.isPreview ? .placeholder : WidgetNoteSummaryPayload(totalCount: 0, pinnedTitle: nil, pinnedPreview: nil, updatedAt: Date()))
        completion(PlannerNotesEntry(date: Date(), planner: p, notes: n))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PlannerNotesEntry>) -> Void) {
        let p = PlannerSharedBridge.load() ?? WidgetPlannerSnapshot(openCount: 0, urgentCount: 0, tasks: [], updatedAt: Date())
        let n = NotesSharedBridge.load() ?? WidgetNoteSummaryPayload(totalCount: 0, pinnedTitle: nil, pinnedPreview: nil, updatedAt: Date())
        let entry = PlannerNotesEntry(date: Date(), planner: p, notes: n)
        let refresh = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

struct PlannerNotesWidget: Widget {
    let kind = "PlannerNotesWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PlannerNotesProvider()) { entry in
            PlannerNotesWidgetView(entry: entry)
        }
        .configurationDisplayName("Reminders, Calendar & Notes")
        .description("Interactive reminders with 1-tap check-off, urgent schedule count, and your pinned note.")
        .supportedFamilies(superAppFamilies(
            [.systemSmall, .systemMedium, .systemLarge],
            lock: [.accessoryCircular, .accessoryRectangular, .accessoryInline]
        ))
    }
}

struct PlannerNotesWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PlannerNotesEntry

    private var openTasks: [WidgetPlannerTaskPayload] {
        entry.planner.tasks.filter { !$0.isCompleted }
    }

    private func priorityColor(_ raw: String) -> Color {
        switch raw {
        case "Urgent": return .red
        case "High": return .orange
        case "Medium": return .cyan
        default: return .white.opacity(0.6)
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
                    BuddyHeroBackdrop(place: .plan, buddyOpacity: 0.22, orbOpacity: 0.24)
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
                    Image(systemName: "checklist")
                        .font(.system(size: 11, weight: .semibold))
                    Text(entry.planner.openCount == 1 ? "Task" : "Tasks")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                    Text("\(entry.planner.openCount)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(4)
            }
            .accessibilityElement(children: .combine)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("PLANNER · \(entry.planner.openCount) OPEN", systemImage: "calendar.badge.clock")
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
                Label("\(entry.planner.openCount) tasks · \(first.title)", systemImage: "checklist")
            } else {
                Label("Planner clear · \(entry.notes.totalCount) notes", systemImage: "checkmark.circle.fill")
            }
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
                BuddyHeroEyebrow(title: "PLANNER", systemImage: "calendar.badge.clock", tint: .red)
                Spacer()
                Text("\(entry.planner.openCount)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.red.opacity(0.32), in: .capsule)
            }

            if let first = openTasks.first {
                Text(first.title)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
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
                    BuddyHeroPill(title: "Mark Done", systemImage: "checkmark.circle.fill", tint: .green, fill: Color.green.opacity(0.22))
                }
                .buttonStyle(.plain)
            } else {
                Text("All Caught Up!")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.green)
                Spacer(minLength: 0)
                if let pinned = entry.notes.pinnedTitle {
                    BuddyHeroPill(title: pinned, systemImage: "note.text", tint: .yellow)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var mediumView: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    BuddyHeroEyebrow(title: "REMINDERS (\(entry.planner.openCount))", systemImage: "checklist", tint: .red)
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
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    if let due = task.dueDate {
                                        Text(due.formatted(date: .omitted, time: .shortened))
                                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                                            .foregroundStyle(.white.opacity(0.6))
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

            BuddyHeroCard(cornerRadius: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Label("NOTES", systemImage: "note.text")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundStyle(.yellow)
                        Spacer()
                        Text("\(entry.notes.totalCount)")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    Text(entry.notes.pinnedTitle ?? "Quick Note")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text(entry.notes.pinnedPreview ?? "Tap to capture checklists, #tags, or inline math.")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(3)
                    Spacer(minLength: 0)
                }
            }
            .frame(width: 132)
        }
    }

    private var largeView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    BuddyHeroEyebrow(title: "CALENDAR & REMINDERS", systemImage: "calendar.badge.clock", tint: .red)
                    Text("\(entry.planner.openCount) Open Tasks")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                if entry.planner.urgentCount > 0 {
                    BuddyHeroPill(title: "\(entry.planner.urgentCount) Priority", systemImage: "exclamationmark.2", tint: .orange, fill: Color.orange.opacity(0.2))
                }
            }

            BuddyHeroCard(cornerRadius: 14) {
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
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        if let due = task.dueDate {
                                            Text(due.formatted(date: .abbreviated, time: .shortened))
                                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                                .foregroundStyle(.white.opacity(0.62))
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

            BuddyHeroCard(cornerRadius: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label("PINNED NOTE", systemImage: "pin.fill")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundStyle(.yellow)
                        Spacer()
                        Text("\(entry.notes.totalCount) notes total")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    Text(entry.notes.pinnedTitle ?? "Notes Studio")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(entry.notes.pinnedPreview ?? "Open Notes Studio to pin checklists & receipts.")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                if let calURL = URL(string: "budgetapp://tool/calendar") {
                    Link(destination: calURL) {
                        BuddyHeroPill(title: "Calendar", systemImage: "calendar", fill: WidgetLook.fill.opacity(0.5))
                    }
                }
                if let notesURL = URL(string: "budgetapp://tool/notes") {
                    Link(destination: notesURL) {
                        BuddyHeroPill(title: "Notes", systemImage: "note.text", tint: .yellow)
                    }
                }
            }
        }
    }
}
