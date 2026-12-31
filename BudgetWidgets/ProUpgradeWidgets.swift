import AppIntents
import SwiftUI
import WidgetKit

private struct ProUpgradeProvider: TimelineProvider {
    private func snapshotFor(_ isPreview: Bool) -> WidgetBudgetSnapshot {
        let saved = BudgetSharedBridge.loadSnapshot()
        let hasAny = saved.hasActiveData
            || saved.kohoSpendable != nil
            || (saved.tasbihCount ?? 0) > 0
            || (saved.vaultItemCount ?? 0) > 0
            || saved.vpnShieldActive == true
        return isPreview && !hasAny ? .placeholder : saved
    }

    func placeholder(in context: Context) -> SnapshotTimelineEntry {
        SnapshotTimelineEntry(date: Date(), snapshot: .placeholder, isPrivacyMode: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotTimelineEntry) -> Void) {
        completion(SnapshotTimelineEntry(
            date: Date(),
            snapshot: snapshotFor(context.isPreview),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled()
        ))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotTimelineEntry>) -> Void) {
        let entry = SnapshotTimelineEntry(
            date: Date(),
            snapshot: BudgetSharedBridge.loadSnapshot(),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled()
        )
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

// MARK: - 1. Configurable Wallet, Cover & Card Widget

struct WalletCoverEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetBudgetSnapshot
    let isPrivacyMode: Bool
    var focus: WidgetWalletFocus = .kohoSpendable
    var selectedAccountId: String? = nil
}

struct WalletCoverProvider: AppIntentTimelineProvider {
    private func snapshotFor(_ isPreview: Bool) -> WidgetBudgetSnapshot {
        let saved = BudgetSharedBridge.loadSnapshot()
        let hasAny = saved.hasActiveData || saved.kohoSpendable != nil || !(saved.accountSummaries ?? []).isEmpty
        return isPreview && !hasAny ? .placeholder : saved
    }

    func placeholder(in context: Context) -> WalletCoverEntry {
        WalletCoverEntry(date: Date(), snapshot: .placeholder, isPrivacyMode: false)
    }

    func snapshot(for configuration: WalletCoverWidgetConfigIntent, in context: Context) async -> WalletCoverEntry {
        let effectiveFocus: WidgetWalletFocus = configuration.account != nil ? .specificAccount : configuration.focus
        return WalletCoverEntry(
            date: Date(),
            snapshot: snapshotFor(context.isPreview),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled() || configuration.hideAmounts,
            focus: effectiveFocus,
            selectedAccountId: configuration.account?.id
        )
    }

    func timeline(for configuration: WalletCoverWidgetConfigIntent, in context: Context) async -> Timeline<WalletCoverEntry> {
        let effectiveFocus: WidgetWalletFocus = configuration.account != nil ? .specificAccount : configuration.focus
        let entry = WalletCoverEntry(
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

struct WalletCoverWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "WalletCoverWidget", intent: WalletCoverWidgetConfigIntent.self, provider: WalletCoverProvider()) { entry in
            WalletCoverWidgetView(entry: entry)
        }
        .configurationDisplayName("Wallet, Cover & Card Balance")
        .description("KOHO spendable balance, overdraft Cover, total cash, debt, or any specific card. Long-press and tap Edit Widget to choose.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

struct WalletCoverWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WalletCoverEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var cashTotal: Double { snap.resolvedAccountsCash }
    private var spendable: Double { snap.kohoSpendable ?? cashTotal }
    private var coverLeft: Double { snap.kohoCoverRemaining ?? 0 }
    private var coverLimit: Double { snap.kohoCoverLimit ?? 0 }
    private var debtLeft: Double { snap.resolvedAllDebt }
    private var netWorth: Double { cashTotal - debtLeft }

    private var selectedAccount: WidgetAccountBalanceSummary? {
        guard let accounts = snap.accountSummaries, !accounts.isEmpty else { return nil }
        if let id = entry.selectedAccountId, let match = accounts.first(where: { $0.id.uuidString == id }) {
            return match
        }
        return accounts.first
    }

    private var primaryAmount: Double {
        switch entry.focus {
        case .kohoSpendable: return spendable
        case .totalCash: return cashTotal
        case .totalDebt: return debtLeft
        case .netWorth: return netWorth
        case .specificAccount: return selectedAccount?.balance ?? spendable
        }
    }

    private var primaryEyebrow: String {
        switch entry.focus {
        case .kohoSpendable: return "WALLET & COVER"
        case .totalCash: return "TOTAL CASH"
        case .totalDebt: return "TOTAL DEBT"
        case .netWorth: return "NET WORTH"
        case .specificAccount: return (selectedAccount?.name ?? "CARD").uppercased()
        }
    }

    private var primaryShortLabel: String {
        switch entry.focus {
        case .kohoSpendable: return "Spend"
        case .totalCash: return "Cash"
        case .totalDebt: return "Debt"
        case .netWorth: return "Net"
        case .specificAccount: return String((selectedAccount?.name ?? "Card").prefix(6))
        }
    }

    private var primaryIcon: String {
        switch entry.focus {
        case .kohoSpendable: return "creditcard.fill"
        case .totalCash: return "banknote.fill"
        case .totalDebt: return "creditcard.trianglebadge.exclamationmark"
        case .netWorth: return "chart.line.uptrend.xyaxis"
        case .specificAccount: return (selectedAccount?.isCredit ?? false) ? "creditcard.fill" : "banknote.fill"
        }
    }

    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        content
            .privacySensitive()
            .widgetURL(URL(string: "budgetapp://tab/cards"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: entry.focus == .totalDebt && debtLeft > 0 ? .slow : .wallet, buddyOpacity: 0.22, orbOpacity: 0.22)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        let hidden = entry.isPrivacyMode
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
                    Text(BudgetSharedBridge.formatLockScreenCurrency(primaryAmount, privacyHidden: hidden))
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
                Text(BudgetSharedBridge.formatCurrency(primaryAmount, privacyHidden: hidden))
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                if entry.focus == .specificAccount, let acct = selectedAccount {
                    Text("\(acct.isCredit ? "Credit Card" : "Debit / Cash")\(acct.last4.isEmpty ? "" : " •••• \(acct.last4)")")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Debt \(BudgetSharedBridge.formatCurrency(debtLeft, privacyHidden: hidden, compact: true))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            Label(
                "\(primaryShortLabel) \(BudgetSharedBridge.formatCurrency(primaryAmount, privacyHidden: hidden, compact: true))",
                systemImage: primaryIcon
            )
        #endif
        case .systemMedium:
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        BuddyHeroEyebrow(title: primaryEyebrow, systemImage: primaryIcon)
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
                    Text(BudgetSharedBridge.formatCurrency(primaryAmount, privacyHidden: hidden))
                        .font(.system(size: 25, weight: .heavy, design: .rounded))
                        .foregroundStyle(entry.focus == .totalDebt && primaryAmount > 0 ? .orange : .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if entry.focus == .specificAccount, let acct = selectedAccount {
                        Text("\(acct.isCredit ? "Credit balance" : "Available balance")\(acct.last4.isEmpty ? "" : " · •••• \(acct.last4)")")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(1)
                    } else {
                        Text(coverLimit > 0
                             ? "Cover \(BudgetSharedBridge.formatCurrency(coverLeft, privacyHidden: hidden)) of \(BudgetSharedBridge.formatCurrency(coverLimit, privacyHidden: hidden, compact: true))"
                             : "Cash \(BudgetSharedBridge.formatCurrency(cashTotal, privacyHidden: hidden, compact: true))")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(1)
                    }
                }
                BuddyHeroCard(cornerRadius: 14) {
                    VStack(alignment: .trailing, spacing: 6) {
                        Text("DEBT LEFT")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundStyle(.white.opacity(0.7))
                        Text(BudgetSharedBridge.formatCurrency(debtLeft, privacyHidden: hidden, compact: true))
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(debtLeft > 0 ? Color.orange : Color.green)
                        if coverLimit > 0 {
                            ProgressView(value: min(1, max(0, coverLeft / coverLimit)))
                                .tint(Color.green)
                                .frame(width: 72)
                        }
                    }
                }
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    BuddyHeroEyebrow(title: primaryShortLabel.uppercased(), systemImage: primaryIcon)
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
                Text(BudgetSharedBridge.formatCurrency(primaryAmount, privacyHidden: hidden))
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(entry.focus == .totalDebt && primaryAmount > 0 ? .orange : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if entry.focus == .kohoSpendable, coverLimit > 0 {
                    BuddyHeroPill(title: "Cover \(BudgetSharedBridge.formatCurrency(coverLeft, privacyHidden: hidden, compact: true))", tint: .green, fill: Color.green.opacity(0.20))
                } else if entry.focus == .specificAccount, let acct = selectedAccount, !acct.last4.isEmpty {
                    BuddyHeroPill(title: "•••• \(acct.last4)", tint: acct.isCredit ? .orange : .green)
                }
                Text("Debt \(BudgetSharedBridge.formatCurrency(debtLeft, privacyHidden: hidden, compact: true))")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 2. Friends, Splits & IOUs Widget

struct FriendsSplitsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "FriendsSplitsWidget", provider: ProUpgradeProvider()) { entry in
            FriendsSplitsWidgetView(entry: entry)
        }
        .configurationDisplayName("Friends & IOUs")
        .description("See money friends owe you, loans you owe, and your net split balance.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

struct FriendsSplitsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var owedYou: Double { entry.snapshot.friendsOwedYou ?? 0 }
    private var youOwe: Double { entry.snapshot.friendsYouOwe ?? 0 }
    private var net: Double { owedYou - youOwe }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        content
            .privacySensitive()
            .widgetURL(URL(string: "budgetapp://tool/friends"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: .talk, buddyOpacity: 0.22, orbOpacity: 0.22)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        let hidden = entry.isPrivacyMode
        switch family {
        #if os(iOS)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("FRIENDS & IOUS", systemImage: "person.2.fill")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                Text(net >= 0
                     ? "+\(BudgetSharedBridge.formatCurrency(net, privacyHidden: hidden))"
                     : "-\(BudgetSharedBridge.formatCurrency(abs(net), privacyHidden: hidden))")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                Text("In \(BudgetSharedBridge.formatCurrency(owedYou, privacyHidden: hidden, compact: true)) · Out \(BudgetSharedBridge.formatCurrency(youOwe, privacyHidden: hidden, compact: true))")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        #endif
        case .systemMedium:
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        BuddyHeroEyebrow(title: "FRIENDS & SPLITS", systemImage: "person.2.fill", tint: BuddyPlace.talk.tint)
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
                    Text(net >= 0 ? "Net Owed to You" : "Net You Owe")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                    Text(BudgetSharedBridge.formatCurrency(abs(net), privacyHidden: hidden))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(net >= 0 ? Color.green : Color.orange)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                BuddyHeroCard(cornerRadius: 14) {
                    VStack(alignment: .trailing, spacing: 8) {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("OWED TO YOU")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.65))
                            Text(BudgetSharedBridge.formatCurrency(owedYou, privacyHidden: hidden))
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .foregroundStyle(.green)
                        }
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("YOU OWE")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.65))
                            Text(BudgetSharedBridge.formatCurrency(youOwe, privacyHidden: hidden))
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .foregroundStyle(youOwe > 0 ? Color.orange : Color.white.opacity(0.75))
                        }
                    }
                }
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                BuddyHeroEyebrow(title: "FRIENDS", systemImage: "person.2.fill", tint: BuddyPlace.talk.tint)
                Text(net >= 0 ? "Owed" : "You Owe")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                Text(BudgetSharedBridge.formatCurrency(abs(net), privacyHidden: hidden))
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(net >= 0 ? Color.green : Color.orange)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                BuddyHeroPill(title: "Out \(BudgetSharedBridge.formatCurrency(youOwe, privacyHidden: hidden, compact: true))")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 3. Interactive Tasbih Quick-Tap Widget

struct TasbeehQuickWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TasbeehQuickWidget", provider: ProUpgradeProvider()) { entry in
            TasbeehQuickWidgetView(entry: entry)
        }
        .configurationDisplayName("Tasbih & Dhikr (+1)")
        .description("Count dhikr right from your Home Screen or Lock Screen without opening the app.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

struct TasbeehQuickWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var phrase: String { entry.snapshot.tasbihPhrase ?? "Fatima Tasbih (33·33·34)" }
    private var count: Int { entry.snapshot.tasbihCount ?? 0 }
    private var goal: Int { max(1, entry.snapshot.tasbihGoal ?? 33) }
    private var progress: Double { min(1, Double(count % goal == 0 && count > 0 ? goal : count % goal) / Double(goal)) }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tool/faith"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: .prayer, buddyOpacity: 0.22, orbOpacity: 0.24)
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
                    Image(systemName: "hands.sparkles.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Dhikr")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                    Text("\(count)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(4)
            }
            .accessibilityElement(children: .combine)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(phrase)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text("\(count) / \(goal)")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                ProgressView(value: progress)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        #endif
        case .systemMedium:
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    BuddyHeroEyebrow(title: "TASBIH", systemImage: "hands.sparkles.fill", tint: BuddyPlace.prayer.tint)
                    Text(phrase)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    ProgressView(value: progress)
                        .tint(WidgetLook.glow)
                    Text("\(count) counted today · Goal \(goal)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer(minLength: 0)
                Button(intent: IncrementTasbihWidgetIntent()) {
                    VStack(spacing: 2) {
                        Text("+1")
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                        Text("\(count)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .opacity(0.85)
                    }
                    .foregroundStyle(.white)
                    .frame(width: 78, height: 78)
                    .background(WidgetLook.fill.opacity(0.45), in: .circle)
                    .overlay(Circle().stroke(WidgetLook.glow.opacity(0.75), lineWidth: 2))
                }
                .buttonStyle(.plain)
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                Text(phrase)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline) {
                    Text("\(count)")
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("/ \(goal)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                }
                ProgressView(value: progress)
                    .tint(WidgetLook.glow)
                Spacer(minLength: 0)
                Button(intent: IncrementTasbihWidgetIntent()) {
                    BuddyHeroPill(title: "Count +1", systemImage: "plus.circle.fill", fill: WidgetLook.fill.opacity(0.55))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 4. Security, Vault Health & VPN Shield Widget

struct SecurityVPNWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SecurityVPNWidget", provider: ProUpgradeProvider()) { entry in
            SecurityVPNWidgetView(entry: entry)
        }
        .configurationDisplayName("Security Vault & VPN Shield")
        .description("Password health score, encrypted vault count, and interactive VPN / DNS Shield toggle.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

struct SecurityVPNWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var vpnOn: Bool { entry.snapshot.vpnShieldActive ?? false }
    private var health: Int { entry.snapshot.passwordHealthScore ?? 100 }
    private var vaultCount: Int { entry.snapshot.vaultItemCount ?? 0 }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tool/vpn"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: vpnOn ? .grow : .night, buddyOpacity: 0.22, orbOpacity: 0.22)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        #if os(iOS)
        case .accessoryInline:
            Label(vpnOn ? "Shield Protected · \(health)%" : "Vault Health \(health)%", systemImage: vpnOn ? "shield.checkered" : "lock.shield")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(vpnOn ? "SHIELD ACTIVE" : "SHIELD STANDBY", systemImage: vpnOn ? "network.badge.shield.half.filled" : "lock.shield.fill")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                Text("Vault Health \(health)%")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                Text("\(vaultCount) encrypted logins")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        #endif
        case .systemMedium:
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    BuddyHeroEyebrow(
                        title: vpnOn ? "DNS / VPN PROTECTED" : "SHIELD STANDBY",
                        systemImage: vpnOn ? "network.badge.shield.half.filled" : "lock.shield",
                        tint: vpnOn ? .green : .orange
                    )
                    Text("Vault Health \(health)%")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("\(vaultCount) AES-256 logins on device")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer(minLength: 0)
                Button(intent: ToggleVPNShieldWidgetIntent()) {
                    BuddyHeroCard(cornerRadius: 14) {
                        VStack(spacing: 5) {
                            Image(systemName: vpnOn ? "checkmark.shield.fill" : "shield.lefthalf.filled")
                                .font(.system(size: 28))
                                .foregroundStyle(vpnOn ? Color.green : WidgetLook.glow)
                            BuddyHeroPill(
                                title: vpnOn ? "Active" : "Turn On",
                                tint: vpnOn ? .green : .white,
                                fill: vpnOn ? Color.green.opacity(0.24) : WidgetLook.fill.opacity(0.45)
                            )
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: vpnOn ? "checkmark.shield.fill" : "lock.shield.fill")
                        .font(.title3)
                        .foregroundStyle(vpnOn ? Color.green : WidgetLook.glow)
                    Spacer()
                    BuddyHeroPill(title: "\(health)%", tint: .white, fill: Color.white.opacity(0.16))
                }
                Spacer(minLength: 0)
                Text(vpnOn ? "Shield On" : "Standby")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Button(intent: ToggleVPNShieldWidgetIntent()) {
                    BuddyHeroPill(
                        title: vpnOn ? "Protected" : "Enable Shield",
                        systemImage: vpnOn ? "checkmark" : "power",
                        tint: vpnOn ? .green : .white,
                        fill: vpnOn ? Color.green.opacity(0.22) : WidgetLook.fill.opacity(0.45)
                    )
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 5. Wealth & Cashflow Plan Widget

struct InvestWealthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "InvestWealthWidget", provider: ProUpgradeProvider()) { entry in
            InvestWealthWidgetView(entry: entry)
        }
        .configurationDisplayName("Monthly Cashflow & Savings")
        .description("Track planned savings, fixed bills vs income, and 7-day spend velocity.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

struct InvestWealthWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var savings: Double { entry.snapshot.planProjectedSavings }
    private var fixedOut: Double { entry.snapshot.planFixedBills + entry.snapshot.planTotalDebt }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        let hidden = entry.isPrivacyMode
        Group {
            switch family {
            #if os(iOS)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Save")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                        Text(BudgetSharedBridge.formatLockScreenCurrency(savings, privacyHidden: hidden))
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(4)
                }
                .accessibilityElement(children: .combine)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("PROJECTED SAVINGS", systemImage: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Text(BudgetSharedBridge.formatCurrency(savings, privacyHidden: hidden))
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Text("Fixed \(BudgetSharedBridge.formatCurrency(fixedOut, privacyHidden: hidden, compact: true))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label(
                    "Save \(BudgetSharedBridge.formatCurrency(savings, privacyHidden: hidden, compact: true))",
                    systemImage: "chart.line.uptrend.xyaxis"
                )
            #endif
            case .systemMedium:
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            BuddyHeroEyebrow(title: "PROJECTED SAVINGS", systemImage: "chart.line.uptrend.xyaxis", tint: .green)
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
                        Text(BudgetSharedBridge.formatCurrency(savings, privacyHidden: hidden))
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(savings >= 0 ? Color.green : Color.orange)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("Income \(BudgetSharedBridge.formatCurrency(entry.snapshot.planTotalIncome, privacyHidden: hidden, compact: true)) · Fixed \(BudgetSharedBridge.formatCurrency(fixedOut, privacyHidden: hidden, compact: true))")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(1)
                    }
                    BuddyHeroCard(cornerRadius: 14) {
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("GOALS")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.white.opacity(0.7))
                            let goalSaved = entry.snapshot.savingsGoals.reduce(0) { $0 + $1.currentAmount }
                            Text(BudgetSharedBridge.formatCurrency(goalSaved, privacyHidden: hidden, compact: true))
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                        }
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 6) {
                    BuddyHeroEyebrow(title: "CASHFLOW", systemImage: "chart.line.uptrend.xyaxis", tint: .green)
                    Text(BudgetSharedBridge.formatCurrency(savings, privacyHidden: hidden))
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(savings >= 0 ? Color.green : Color.orange)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    BuddyHeroPill(title: "Fixed \(BudgetSharedBridge.formatCurrency(fixedOut, privacyHidden: hidden, compact: true))")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://tab/wealth"))
        .containerBackground(for: .widget) {
            if isHome {
                BuddyHeroBackdrop(place: .grow, buddyOpacity: 0.22, orbOpacity: 0.22)
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - 6. Debt Payoff & Interest Tracker Widget

struct DebtPayoffWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DebtPayoffWidget", provider: ProUpgradeProvider()) { entry in
            DebtPayoffWidgetView(entry: entry)
        }
        .configurationDisplayName("Debt Payoff Tracker")
        .description("Total remaining debt, monthly obligation, and highest-balance debt card in H² Obsidian.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

struct DebtPayoffWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var debtRemaining: Double { max(0, entry.snapshot.resolvedAllDebt) }
    private var monthlyPay: Double { max(0, entry.snapshot.planTotalDebt) }
    private var activeCount: Int { entry.snapshot.activeDebtCount ?? (debtRemaining > 0 ? 1 : 0) }
    private var topName: String? { entry.snapshot.topDebtName }
    private var topBalance: Double? { entry.snapshot.topDebtBalance }
    private var topAPR: Double? { entry.snapshot.topDebtAPR }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        content
            .privacySensitive()
            .widgetURL(URL(string: "budgetapp://tab/plan"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: debtRemaining <= 0 ? .grow : .slow, buddyOpacity: 0.22, orbOpacity: 0.22)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        let hidden = entry.isPrivacyMode
        switch family {
        #if os(iOS)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: debtRemaining <= 0 ? "checkmark.seal.fill" : "creditcard.trianglebadge.exclamationmark")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Debt")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                    Text(debtRemaining <= 0
                         ? "Free"
                         : BudgetSharedBridge.formatLockScreenCurrency(debtRemaining, privacyHidden: hidden))
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .padding(4)
            }
            .accessibilityElement(children: .combine)
        case .accessoryInline:
            Label(
                debtRemaining <= 0
                    ? "Debt Free"
                    : "Debt \(BudgetSharedBridge.formatCurrency(debtRemaining, privacyHidden: hidden, compact: true))",
                systemImage: debtRemaining <= 0 ? "checkmark.seal.fill" : "creditcard.trianglebadge.exclamationmark"
            )
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("DEBT TRACKER", systemImage: "chart.line.downtrend.xyaxis")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                Text(debtRemaining <= 0
                     ? "Debt Free"
                     : BudgetSharedBridge.formatCurrency(debtRemaining, privacyHidden: hidden))
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                Text("\(BudgetSharedBridge.formatCurrency(monthlyPay, privacyHidden: hidden, compact: true))/mo · \(activeCount) active")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        #endif
        case .systemMedium:
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        BuddyHeroEyebrow(title: "DEBT PAYOFF", systemImage: "chart.line.downtrend.xyaxis", tint: .orange)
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
                    Text(debtRemaining <= 0
                         ? "Debt Free"
                         : BudgetSharedBridge.formatCurrency(debtRemaining, privacyHidden: hidden))
                        .font(.system(size: 25, weight: .heavy, design: .rounded))
                        .foregroundStyle(debtRemaining <= 0 ? .green : .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("\(BudgetSharedBridge.formatCurrency(monthlyPay, privacyHidden: hidden, compact: true))/mo committed · \(activeCount) active")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.74))
                        .lineLimit(1)
                }
                BuddyHeroCard(cornerRadius: 14) {
                    VStack(alignment: .trailing, spacing: 4) {
                        if let topName, let topBalance, topBalance > 0 {
                            Text("TOP PRIORITY")
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundStyle(.orange)
                            Text(topName)
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(BudgetSharedBridge.formatCurrency(topBalance, privacyHidden: hidden, compact: true))
                                .font(.system(size: 16, weight: .heavy, design: .rounded))
                                .foregroundStyle(.orange)
                            if let topAPR, topAPR > 0 {
                                Text(String(format: "%.1f%% APR", topAPR))
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.68))
                            }
                        } else {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 26))
                                .foregroundStyle(.green)
                            Text("All Clear")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    BuddyHeroEyebrow(title: "DEBT", systemImage: "chart.line.downtrend.xyaxis", tint: .orange)
                    Spacer()
                    if activeCount > 0 {
                        BuddyHeroPill(title: "\(activeCount)", tint: .orange, fill: Color.orange.opacity(0.24))
                    }
                }
                Text(debtRemaining <= 0
                     ? "Debt Free"
                     : BudgetSharedBridge.formatCurrency(debtRemaining, privacyHidden: hidden))
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(debtRemaining <= 0 ? .green : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Spacer(minLength: 0)
                if let topName, debtRemaining > 0 {
                    Text(topName)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                }
                Text("\(BudgetSharedBridge.formatCurrency(monthlyPay, privacyHidden: hidden, compact: true))/mo")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 7. Password Vault & 2FA Quick-Launch Widget

struct PasswordVaultWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PasswordVaultWidget", provider: ProUpgradeProvider()) { entry in
            PasswordVaultWidgetView(entry: entry)
        }
        .configurationDisplayName("Password Vault & 2FA")
        .description("Vault health score, saved credentials, and one-tap launch into BUDget Passwords.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

struct PasswordVaultWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var count: Int { entry.snapshot.vaultItemCount ?? 0 }
    private var score: Int { max(0, min(100, entry.snapshot.passwordHealthScore ?? 100)) }
    private var ringColor: Color { score >= 85 ? .green : score >= 60 ? .orange : .red }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tool/passwords"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: .wallet, buddyOpacity: 0.22, orbOpacity: 0.22)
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
                    Image(systemName: "key.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Vault")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                    Text("\(score)%")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(4)
            }
            .accessibilityElement(children: .combine)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("PASSWORD VAULT", systemImage: "key.fill")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                Text("\(score)% Security Score")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                Text("\(count) AES-256 items · Tap to open")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        #endif
        case .systemMedium:
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    BuddyHeroEyebrow(title: "PASSWORD VAULT", systemImage: "key.fill")
                    Text("\(count) Saved Items")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("Passkeys · 2FA TOTP · CSV Import · Encrypted")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.74))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                BuddyHeroCard(cornerRadius: 14) {
                    VStack(spacing: 4) {
                        ZStack {
                            Circle()
                                .stroke(Color.white.opacity(0.14), lineWidth: 5)
                            Circle()
                                .trim(from: 0, to: Double(score) / 100.0)
                                .stroke(ringColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Text("\(score)%")
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        .frame(width: 52, height: 52)
                        Text("Health")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(ringColor)
                    }
                }
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "key.fill")
                        .font(.title3)
                        .foregroundStyle(WidgetLook.glow)
                    Spacer()
                    BuddyHeroPill(title: "\(score)%", tint: ringColor, fill: ringColor.opacity(0.20))
                }
                Spacer(minLength: 0)
                Text("\(count) Items")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("2FA · Passkeys · CSV")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
                ProgressView(value: Double(score), total: 100)
                    .tint(ringColor)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 8. Lunar Phase & Hijri Calendar Widget (Islamic Faith-Isolated)

struct LunarHijriEntry: TimelineEntry {
    let date: Date
    let isIslamicEnabled: Bool
    let phase: Double
    let illumination: Int
    let phaseName: String
    let hijriDate: String
    let fastingBadge: String?
}

struct LunarHijriProvider: TimelineProvider {
    private static func activeFaiths() -> [String] {
        UserDefaults(suiteName: BudgetSharedConstants.appGroupID)?.stringArray(forKey: "h2_widget_faiths_v1") ?? []
    }

    private static func buildEntry(at date: Date, forceEnabled: Bool = false) -> LunarHijriEntry {
        let faiths = activeFaiths()
        let enabled = forceEnabled || faiths.contains("islamic")
        let turns = date.timeIntervalSince1970 - 947_182_440
        let month = 29.530_588_853 * 86_400
        let raw = (turns / month).truncatingRemainder(dividingBy: 1)
        let phase = raw < 0 ? raw + 1 : raw
        let illumination = Int((((1 - cos(phase * 2 * .pi)) / 2) * 100).rounded())
        let names = ["New moon", "Waxing crescent", "First quarter", "Waxing gibbous", "Full moon", "Waning gibbous", "Last quarter", "Waning crescent"]
        let phaseName = names[Int((phase * 8).rounded()) % 8]

        var hijriCal = Calendar(identifier: .islamicUmmAlQura)
        hijriCal.timeZone = .current
        let hijriDate = date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, calendar: hijriCal))
        let hMonth = hijriCal.component(.month, from: date)
        let hDay = hijriCal.component(.day, from: date)
        let weekday = Calendar.current.component(.weekday, from: date)
        let fastingBadge: String? = {
            if hMonth == 9 { return "Ramadan Fasting" }
            if hMonth == 12 && hDay == 9 { return "Day of Arafah" }
            if hMonth == 1 && (hDay == 9 || hDay == 10) { return "Ashura Sunnah" }
            if (13...15).contains(hDay) { return "White Days (Ayyam al-Bid)" }
            if weekday == 2 || weekday == 5 { return "Sunnah Fast Today" }
            return nil
        }()

        return LunarHijriEntry(
            date: date,
            isIslamicEnabled: enabled,
            phase: phase,
            illumination: illumination,
            phaseName: phaseName,
            hijriDate: hijriDate,
            fastingBadge: fastingBadge
        )
    }

    func placeholder(in context: Context) -> LunarHijriEntry {
        Self.buildEntry(at: Date(), forceEnabled: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (LunarHijriEntry) -> Void) {
        let faiths = Self.activeFaiths()
        completion(Self.buildEntry(at: Date(), forceEnabled: context.isPreview && faiths.isEmpty))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LunarHijriEntry>) -> Void) {
        let now = Date()
        let cal = Calendar.current
        let midnight = cal.startOfDay(for: now).addingTimeInterval(86_400)
        completion(Timeline(
            entries: [Self.buildEntry(at: now), Self.buildEntry(at: midnight)],
            policy: .after(midnight.addingTimeInterval(60))
        ))
    }
}

private struct WidgetMoonDisc: View {
    let phase: Double

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
            context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(0.14)))
            context.stroke(Path(ellipseIn: rect), with: .color(.yellow.opacity(0.45)), lineWidth: 1.5)

            let r = rect.width / 2
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let steps = 36
            let waxing = phase <= 0.5
            let illumination = (1 - cos(phase * 2 * .pi)) / 2
            let innerRadiusScale = abs(2 * illumination - 1)
            let bulgeRight = phase < 0.25 || phase > 0.75

            var lit = Path()
            for step in 0...steps {
                let angle = -Double.pi / 2 + Double(step) / Double(steps) * Double.pi
                let xOffset = cos(angle) * r * (waxing ? 1 : -1)
                let pt = CGPoint(x: center.x + xOffset, y: center.y + sin(angle) * r)
                if step == 0 { lit.move(to: pt) } else { lit.addLine(to: pt) }
            }
            for step in stride(from: steps, through: 0, by: -1) {
                let angle = -Double.pi / 2 + Double(step) / Double(steps) * Double.pi
                let sign: Double = bulgeRight ? (waxing ? 1 : -1) : (waxing ? -1 : 1)
                let xOffset = cos(angle) * r * innerRadiusScale * sign
                let pt = CGPoint(x: center.x + xOffset, y: center.y + sin(angle) * r)
                lit.addLine(to: pt)
            }
            lit.closeSubpath()
            context.fill(lit, with: .color(.yellow))
        }
        .accessibilityHidden(true)
    }
}

struct LunarHijriWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LunarHijriWidget", provider: LunarHijriProvider()) { entry in
            LunarHijriWidgetView(entry: entry)
        }
        .configurationDisplayName("Lunar Phase & Hijri")
        .description("Live moon illumination, Islamic Hijri calendar date, and Sunnah fasting days.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

struct LunarHijriWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LunarHijriEntry

    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        content
            .widgetURL(URL(string: "budgetapp://tool/faith"))
            .containerBackground(for: .widget) {
                if isHome {
                    BuddyHeroBackdrop(place: .night, buddyOpacity: 0.20, orbOpacity: 0.22)
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if !entry.isIslamicEnabled {
            Label("Turn on Islamic in BUDget", systemImage: "moon.stars.fill")
                .font(.caption.bold())
                .foregroundStyle(isHome ? .white.opacity(0.85) : .primary)
        } else {
            switch family {
            #if os(iOS)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "moon.stars.fill")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Lunar")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                        Text("\(entry.illumination)%")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(4)
                }
                .accessibilityElement(children: .combine)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label(entry.hijriDate, systemImage: "moon.stars.fill")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Text("\(entry.illumination)% · \(entry.phaseName)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .lineLimit(1)
                    if let badge = entry.fastingBadge {
                        Text(badge)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            #endif
            case .systemMedium:
                HStack(spacing: 14) {
                    WidgetMoonDisc(phase: entry.phase)
                        .frame(width: 68, height: 68)
                    VStack(alignment: .leading, spacing: 5) {
                        BuddyHeroEyebrow(title: "LUNAR & HIJRI", systemImage: "moon.stars.fill", tint: .yellow)
                        Text(entry.hijriDate)
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text("\(entry.illumination)% Illuminated · \(entry.phaseName)")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.76))
                            .lineLimit(1)
                        if let badge = entry.fastingBadge {
                            BuddyHeroPill(title: badge, systemImage: "sparkles", tint: .teal, fill: Color.teal.opacity(0.20))
                        }
                    }
                    Spacer(minLength: 0)
                }
            default:
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        WidgetMoonDisc(phase: entry.phase)
                            .frame(width: 34, height: 34)
                        Spacer()
                        BuddyHeroPill(title: "\(entry.illumination)%", tint: .yellow, fill: Color.yellow.opacity(0.18))
                    }
                    Spacer(minLength: 0)
                    Text(entry.hijriDate)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                    Text(entry.fastingBadge ?? entry.phaseName)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(entry.fastingBadge != nil ? .teal : .white.opacity(0.74))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - 9. 7-Day Spending Pulse Widget

struct SpendingPulseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SpendingPulseWidget", provider: ProUpgradeProvider()) { entry in
            SpendingPulseWidgetView(entry: entry)
        }
        .configurationDisplayName("7-Day Spending Pulse")
        .description("Daily spend sparkline vs your safe daily limit in H² Obsidian.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

struct SpendingPulseWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var points: [WidgetDailySpendPoint] { Array(entry.snapshot.dailySpendSeries.suffix(7)) }
    private var maxSpend: Double { max(1, points.map(\.amount).max() ?? 1, entry.snapshot.safeToSpendToday) }
    private var today: Double { entry.snapshot.todaySpend }
    private var safe: Double { entry.snapshot.safeToSpendToday }
    private var overPace: Bool { safe > 0 && today > safe }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        let hidden = entry.isPrivacyMode
        Group {
            switch family {
            #if os(iOS)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Today")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                        Text(BudgetSharedBridge.formatLockScreenCurrency(today, privacyHidden: hidden))
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(4)
                }
                .accessibilityElement(children: .combine)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("TODAY SPEND", systemImage: "waveform.path.ecg")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Text(BudgetSharedBridge.formatCurrency(today, privacyHidden: hidden))
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Text("Safe limit \(BudgetSharedBridge.formatCurrency(safe, privacyHidden: hidden, compact: true))/day")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label(
                    "Today \(BudgetSharedBridge.formatCurrency(today, privacyHidden: hidden, compact: true)) · Safe \(BudgetSharedBridge.formatCurrency(safe, privacyHidden: hidden, compact: true))",
                    systemImage: "waveform.path.ecg"
                )
            #endif
            case .systemMedium:
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            BuddyHeroEyebrow(title: "7-DAY PULSE", systemImage: "waveform.path.ecg")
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
                        Text(BudgetSharedBridge.formatCurrency(today, privacyHidden: hidden))
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(overPace ? .orange : .white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("spent today · safe \(BudgetSharedBridge.formatCurrency(safe, privacyHidden: hidden, compact: true))")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.74))
                            .lineLimit(1)
                    }
                    BuddyHeroCard(cornerRadius: 14) {
                        barsView(height: 54)
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        BuddyHeroEyebrow(title: "TODAY", systemImage: "waveform.path.ecg")
                        Spacer()
                        BuddyHeroPill(title: "Safe \(BudgetSharedBridge.formatCurrency(safe, privacyHidden: hidden, compact: true))", tint: overPace ? .orange : .green)
                    }
                    Text(BudgetSharedBridge.formatCurrency(today, privacyHidden: hidden))
                        .font(.system(size: 21, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    barsView(height: 44)
                }
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://tab/insights"))
        .containerBackground(for: .widget) {
            if isHome {
                BuddyHeroBackdrop(place: overPace ? .slow : .money, buddyOpacity: 0.22, orbOpacity: 0.22)
            } else {
                Color.clear
            }
        }
    }

    @ViewBuilder
    private func barsView(height: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(points.enumerated()), id: \.offset) { idx, pt in
                let ratio = min(1, max(0.08, pt.amount / maxSpend))
                let isLast = idx == points.count - 1
                VStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(isLast ? (overPace ? Color.orange : WidgetLook.glow) : WidgetLook.glow.opacity(0.45))
                        .frame(width: 10, height: max(6, height * ratio))
                    Text(pt.dayLabel)
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(isLast ? .white : .white.opacity(0.6))
                }
            }
        }
    }
}
