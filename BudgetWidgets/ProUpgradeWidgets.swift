import AppIntents
import SwiftUI
import WidgetKit

private func proWidgetFamilies(_ home: [WidgetFamily], lock: [WidgetFamily]) -> [WidgetFamily] {
    #if os(iOS)
    return home + lock
    #else
    return home
    #endif
}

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

// MARK: - 1. Wallet & Cover Widget

struct WalletCoverWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WalletCoverWidget", provider: ProUpgradeProvider()) { entry in
            WalletCoverWidgetView(entry: entry)
        }
        .configurationDisplayName("Wallet, Cover & Debt")
        .description("KOHO spendable balance, overdraft Cover buffer, and remaining debt at a glance.")
        .supportedFamilies(proWidgetFamilies([.systemSmall, .systemMedium], lock: [.accessoryRectangular, .accessoryCircular]))
    }
}

struct WalletCoverWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var spendable: Double { entry.snapshot.kohoSpendable ?? entry.snapshot.netBalance }
    private var coverLeft: Double { entry.snapshot.kohoCoverRemaining ?? 0 }
    private var coverLimit: Double { entry.snapshot.kohoCoverLimit ?? 0 }
    private var debtLeft: Double { entry.snapshot.totalDebtRemaining ?? entry.snapshot.planTotalDebt }
    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    var body: some View {
        content
            .privacySensitive()
            .widgetURL(URL(string: "budgetapp://tab/cards"))
            .containerBackground(for: .widget) {
                if isHome { WidgetLook.sky } else { Color.clear }
            }
    }

    @ViewBuilder
    private var content: some View {
        let hidden = entry.isPrivacyMode
        switch family {
        #if os(iOS)
        case .accessoryCircular:
            let pct = coverLimit > 0 ? min(1, max(0, coverLeft / coverLimit)) : 1.0
            Gauge(value: pct) {
                Image(systemName: "creditcard.fill")
            } currentValueLabel: {
                Text(BudgetSharedBridge.formatCurrency(spendable, privacyHidden: hidden, compact: true))
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("SPENDABLE", systemImage: "creditcard.fill")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                Text(BudgetSharedBridge.formatCurrency(spendable, privacyHidden: hidden))
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                Text("Debt \(BudgetSharedBridge.formatCurrency(debtLeft, privacyHidden: hidden, compact: true))")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        #endif
        case .systemMedium:
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("WALLET & COVER", systemImage: "creditcard.fill")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(WidgetLook.glow)
                    Text(BudgetSharedBridge.formatCurrency(spendable, privacyHidden: hidden))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(coverLimit > 0
                         ? "Cover \(BudgetSharedBridge.formatCurrency(coverLeft, privacyHidden: hidden)) left of \(BudgetSharedBridge.formatCurrency(coverLimit, privacyHidden: hidden, compact: true))"
                         : "Tap to sync KOHO / Scotiabank")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 6) {
                    Text("DEBT LEFT")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                    Text(BudgetSharedBridge.formatCurrency(debtLeft, privacyHidden: hidden, compact: true))
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(debtLeft > 0 ? Color.orange : Color.green)
                    if coverLimit > 0 {
                        ProgressView(value: min(1, max(0, coverLeft / coverLimit)))
                            .tint(Color.green)
                            .frame(width: 72)
                    }
                }
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                Label("Wallet", systemImage: "creditcard.fill")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(WidgetLook.glow)
                Text(BudgetSharedBridge.formatCurrency(spendable, privacyHidden: hidden))
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if coverLimit > 0 {
                    Text("Cover \(BudgetSharedBridge.formatCurrency(coverLeft, privacyHidden: hidden, compact: true))")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.green)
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
        .supportedFamilies(proWidgetFamilies([.systemSmall, .systemMedium], lock: [.accessoryRectangular]))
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
                if isHome { WidgetLook.sky } else { Color.clear }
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
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("FRIENDS & SPLITS", systemImage: "person.2.fill")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(WidgetLook.glow)
                    Text(net >= 0 ? "Net Owed to You" : "Net You Owe")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                    Text(BudgetSharedBridge.formatCurrency(abs(net), privacyHidden: hidden))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(net >= 0 ? Color.green : Color.orange)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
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
        default:
            VStack(alignment: .leading, spacing: 6) {
                Label("Friends", systemImage: "person.2.fill")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(WidgetLook.glow)
                Text(net >= 0 ? "Owed" : "You Owe")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                Text(BudgetSharedBridge.formatCurrency(abs(net), privacyHidden: hidden))
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(net >= 0 ? Color.green : Color.orange)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Text("Out \(BudgetSharedBridge.formatCurrency(youOwe, privacyHidden: hidden, compact: true))")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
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
        .supportedFamilies(proWidgetFamilies([.systemSmall, .systemMedium], lock: [.accessoryCircular, .accessoryRectangular]))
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
                if isHome { WidgetLook.sky } else { Color.clear }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        #if os(iOS)
        case .accessoryCircular:
            Gauge(value: progress) {
                Image(systemName: "hands.sparkles.fill")
            } currentValueLabel: {
                Text("\(count)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
            }
            .gaugeStyle(.accessoryCircular)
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
                    Label("TASBIH", systemImage: "hands.sparkles.fill")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(WidgetLook.glow)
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
                    .overlay(Circle().stroke(WidgetLook.glow.opacity(0.7), lineWidth: 2))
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
                    Label("Count +1", systemImage: "plus.circle.fill")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(WidgetLook.fill.opacity(0.45), in: .capsule)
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
        .description("Password health score, encrypted vault count, and Encrypted DNS / VPN status.")
        .supportedFamilies(proWidgetFamilies([.systemSmall, .systemMedium], lock: [.accessoryRectangular, .accessoryInline]))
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
                if isHome { WidgetLook.sky } else { Color.clear }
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
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(vpnOn ? "DNS / VPN PROTECTED" : "SHIELD STANDBY", systemImage: vpnOn ? "network.badge.shield.half.filled" : "lock.shield")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(vpnOn ? Color.green : Color.orange)
                    Text("Vault Health \(health)%")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("\(vaultCount) AES-256 logins stored on device")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer(minLength: 0)
                Image(systemName: vpnOn ? "checkmark.shield.fill" : "shield.lefthalf.filled")
                    .font(.system(size: 36))
                    .foregroundStyle(vpnOn ? Color.green : WidgetLook.glow)
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: vpnOn ? "checkmark.shield.fill" : "lock.shield.fill")
                        .font(.title3)
                        .foregroundStyle(vpnOn ? Color.green : WidgetLook.glow)
                    Spacer()
                    Text("\(health)%")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer(minLength: 0)
                Text(vpnOn ? "Shield On" : "Shield Standby")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("\(vaultCount) vault logins")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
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
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct InvestWealthWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var savings: Double { entry.snapshot.planProjectedSavings }
    private var fixedOut: Double { entry.snapshot.planFixedBills + entry.snapshot.planTotalDebt }

    var body: some View {
        let hidden = entry.isPrivacyMode
        Group {
            if family == .systemMedium {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("PROJECTED SAVINGS", systemImage: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(WidgetLook.glow)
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
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("GOALS")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.7))
                        let goalSaved = entry.snapshot.savingsGoals.reduce(0) { $0 + $1.currentAmount }
                        Text(BudgetSharedBridge.formatCurrency(goalSaved, privacyHidden: hidden, compact: true))
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Cashflow", systemImage: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(WidgetLook.glow)
                    Text(BudgetSharedBridge.formatCurrency(savings, privacyHidden: hidden))
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(savings >= 0 ? Color.green : Color.orange)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text("Bills+Debt \(BudgetSharedBridge.formatCurrency(fixedOut, privacyHidden: hidden, compact: true))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://tab/wealth"))
        .containerBackground(for: .widget) { WidgetLook.sky }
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
        .supportedFamilies(proWidgetFamilies([.systemSmall, .systemMedium], lock: [.accessoryRectangular, .accessoryInline]))
    }
}

struct DebtPayoffWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotTimelineEntry

    private var debtRemaining: Double { max(0, entry.snapshot.totalDebtRemaining ?? 0) }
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
                if isHome { WidgetLook.sky } else { Color.clear }
            }
    }

    @ViewBuilder
    private var content: some View {
        let hidden = entry.isPrivacyMode
        switch family {
        #if os(iOS)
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
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("DEBT PAYOFF", systemImage: "chart.line.downtrend.xyaxis")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(WidgetLook.glow)
                    Text(debtRemaining <= 0
                         ? "Debt Free"
                         : BudgetSharedBridge.formatCurrency(debtRemaining, privacyHidden: hidden))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(debtRemaining <= 0 ? .green : .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("\(BudgetSharedBridge.formatCurrency(monthlyPay, privacyHidden: hidden, compact: true))/mo committed · \(activeCount) active")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.74))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 5) {
                    if let topName, let topBalance, topBalance > 0 {
                        Text("TOP PRIORITY")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundStyle(.orange)
                        Text(topName)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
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
                            .font(.system(size: 28))
                            .foregroundStyle(.green)
                        Text("All Clear")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(WidgetLook.obsidianSurface, in: .rect(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(WidgetLook.obsidianBorder, lineWidth: 1)
                )
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Debt", systemImage: "chart.line.downtrend.xyaxis")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(WidgetLook.glow)
                    Spacer()
                    if activeCount > 0 {
                        Text("\(activeCount)")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.28), in: .capsule)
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
        .supportedFamilies(proWidgetFamilies([.systemSmall, .systemMedium], lock: [.accessoryCircular, .accessoryRectangular]))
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
                if isHome { WidgetLook.sky } else { Color.clear }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        #if os(iOS)
        case .accessoryCircular:
            Gauge(value: Double(score), in: 0...100) {
                Image(systemName: "key.fill")
            } currentValueLabel: {
                Text("\(score)%")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
            }
            .gaugeStyle(.accessoryCircularCapacity)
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
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("PASSWORD VAULT", systemImage: "key.fill")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(WidgetLook.glow)
                    Text("\(count) Saved Items")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("Passkeys · 2FA TOTP · Wi-Fi QR · Encrypted")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.74))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .stroke(Color.white.opacity(0.14), lineWidth: 5)
                        Circle()
                            .trim(from: 0, to: Double(score) / 100.0)
                            .stroke(ringColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(score)%")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 56, height: 56)
                    Text("Health")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(ringColor)
                }
                .padding(10)
                .background(WidgetLook.obsidianSurface, in: .rect(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(WidgetLook.obsidianBorder, lineWidth: 1)
                )
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "key.fill")
                        .font(.title3)
                        .foregroundStyle(WidgetLook.glow)
                    Spacer()
                    Text("\(score)%")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(ringColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(ringColor.opacity(0.18), in: .capsule)
                }
                Spacer(minLength: 0)
                Text("\(count) Items")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("2FA · Passkeys · Wi-Fi")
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
        .supportedFamilies(proWidgetFamilies([.systemSmall, .systemMedium], lock: [.accessoryRectangular, .accessoryCircular]))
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
                if isHome { WidgetLook.sky } else { Color.clear }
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
                    VStack(spacing: 1) {
                        Image(systemName: "moon.stars.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Text("\(entry.illumination)%")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                    }
                }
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
                        Label("LUNAR & HIJRI", systemImage: "moon.stars.fill")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(.yellow)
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
                            Label(badge, systemImage: "sparkles")
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(.teal)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.teal.opacity(0.18), in: .capsule)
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
                        Text("\(entry.illumination)%")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(.yellow)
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
        .supportedFamilies([.systemSmall, .systemMedium])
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

    var body: some View {
        let hidden = entry.isPrivacyMode
        Group {
            if family == .systemMedium {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 5) {
                        Label("7-DAY PULSE", systemImage: "waveform.path.ecg")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(WidgetLook.glow)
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
                    Spacer(minLength: 4)
                    barsView(height: 58)
                        .padding(8)
                        .background(WidgetLook.obsidianSurface, in: .rect(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(WidgetLook.obsidianBorder, lineWidth: 1)
                        )
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("TODAY")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(WidgetLook.glow)
                        Spacer()
                        Text("Safe \(BudgetSharedBridge.formatCurrency(safe, privacyHidden: hidden, compact: true))")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(overPace ? .orange : .green)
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
        .containerBackground(for: .widget) { WidgetLook.sky }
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
