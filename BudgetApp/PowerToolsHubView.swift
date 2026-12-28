import SwiftUI

/// Every advanced tool in one place. Shown as a strip on the Plan tab and as a full hub from Settings.
enum PowerTool: String, CaseIterable, Identifiable {
    case vault
    case places
    case receipts
    case work
    case car
    case health
    case payday
    case afford
    case recap
    case dates
    case trials
    case hajj
    case faith
    case friends
    case coach
    case subscriptions
    case rules
    case report
    case security

    var id: String { rawValue }

    var title: String {
        switch self {
        case .vault: return "Card & ID Vault"
        case .receipts: return "Receipts"
        case .places: return "Places"
        case .hajj: return "Hajj & Umrah"
        case .faith: return "Faith"
        case .work: return "Work & Taxes"
        case .car: return "My Car"
        case .health: return "Health"
        case .payday: return "Payday Mode"
        case .afford: return "Can I Afford It?"
        case .recap: return "Weekly Recap"
        case .dates: return "Save for a Date"
        case .trials: return "Free Trials"
        case .friends: return "Friends & Going Out"
        case .coach: return "Buddy H² Agent"
        case .subscriptions: return "Subscription Radar"
        case .rules: return "Merchant Rules"
        case .report: return "Monthly PDF Report"
        case .security: return "Security Center"
        }
    }

    var subtitle: String {
        switch self {
        case .vault: return "Scene+, licence, health card, passport"
        case .places: return "Go back, gas, food & fun"
        case .receipts: return "Returns, warranties & taxes"
        case .hajj: return "Plan & save for the journey"
        case .faith: return "Giving, times & holidays"
        case .work: return "Pay, trips & tax receipts"
        case .car: return "Gas, fuel use & services"
        case .health: return "Food, gym, sleep & medicine"
        case .payday: return "Split your pay in one tap"
        case .afford: return "Yes, tight or not this month"
        case .recap: return "Your last seven days"
        case .dates: return "Tuition, loans & trips"
        case .trials: return "A warning before you pay"
        case .friends: return "Split bills, night-out budget, e-Transfer"
        case .coach: return "Ask or tell H² to act"
        case .subscriptions: return "Recurring charges & hikes"
        case .rules: return "Auto-category, rename & split"
        case .report: return "Branded statement to share"
        case .security: return "Password, PINs & app lock"
        }
    }

    var icon: String {
        switch self {
        case .vault: return "wallet.pass.fill"
        case .receipts: return "doc.text.image.fill"
        case .places: return "map.fill"
        case .hajj: return "moon.stars.fill"
        case .faith: return "hands.sparkles.fill"
        case .work: return "briefcase.fill"
        case .car: return "car.fill"
        case .health: return "heart.fill"
        case .payday: return "banknote.fill"
        case .afford: return "questionmark.circle.fill"
        case .recap: return "chart.bar.fill"
        case .dates: return "calendar"
        case .trials: return "bell.badge.fill"
        case .friends: return "person.2.wave.2.fill"
        case .coach: return "sparkles"
        case .subscriptions: return "dot.radiowaves.left.and.right"
        case .rules: return "wand.and.stars"
        case .report: return "doc.richtext.fill"
        case .security: return "lock.shield.fill"
        }
    }

    var tint: Color {
        switch self {
        case .vault: return .green
        case .receipts: return .brown
        case .places: return .teal
        case .hajj: return .green
        case .faith: return .purple
        case .work: return .yellow
        case .car: return .blue
        case .health: return .pink
        case .payday: return .mint
        case .afford: return .teal
        case .recap: return .purple
        case .dates: return .blue
        case .trials: return .orange
        case .friends: return .cyan
        case .coach: return Color(red: 0.753, green: 0.518, blue: 0.988)
        case .subscriptions: return .orange
        case .rules: return .pink
        case .report: return .indigo
        case .security: return .red
        }
    }

    /// Faith tools only show once someone turns their section on.
    var isTurnedOn: Bool {
        switch self {
        case .hajj: return Faith.islamic.isOn
        case .faith: return Faith.anyOn
        default: return true
        }
    }

    /// Tools hidden from Kid / Employee restricted views.
    var isRestrictedHidden: Bool {
        switch self {
        case .vault, .places, .receipts, .hajj, .faith, .work, .car, .health, .payday, .dates, .trials, .friends, .rules, .report, .security: return true
        case .coach, .subscriptions, .afford, .recap: return false
        }
    }
}

struct PowerToolDestination: View {
    let tool: PowerTool
    @EnvironmentObject var store: AppDataStore

    var body: some View {
        Group {
            switch tool {
            case .vault: CardVaultView()
            case .places: PlanGate(feature: .places) { PlacesView() }
            case .receipts: PlanGate(feature: .receipts) { ReceiptKeeperView() }
            case .faith: FaithView()
            case .hajj: HajjPlanView()
            case .work: PlanGate(feature: .work) { WorkTaxesView() }
            case .car: PlanGate(feature: .car) { MyCarView() }
            case .health: HealthView()
            case .payday: PlanGate(feature: .payday) { PaydayView() }
            case .afford: PlanGate(feature: .afford) { AffordView() }
            case .recap: PlanGate(feature: .recap) { WeeklyRecapView() }
            case .dates: PlanGate(feature: .dates) { SaveForDateView() }
            case .trials: PlanGate(feature: .trials) { FreeTrialsView() }
            case .friends: FriendsAndOutingsView()
            case .coach: PlanGate(feature: .coach) { AICoachView() }
            case .subscriptions: PlanGate(feature: .subscriptions) { SubscriptionRadarView() }
            case .rules: PlanGate(feature: .rules) { MerchantRulesView() }
            case .report: PlanGate(feature: .report) { MonthlyReportView() }
            case .security: SecurityCenterView()
            }
        }
        .environmentObject(store)
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }
}

/// Horizontal strip of tool tiles for the Plan tab.
/// Place full-width (no outer horizontal padding); the strip insets itself to match screen content.
struct PowerToolsStrip: View {
    static let edgeInset: CGFloat = 16
    @EnvironmentObject var store: AppDataStore
    @State private var activeTool: PowerTool?

    private var tools: [PowerTool] {
        PowerTool.allCases.filter { $0.isTurnedOn && (!(store.isKidRestrictedMode || store.isEmployeeRestrictedMode) || !$0.isRestrictedHidden) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.l("Tools").uppercased())
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(store.activeAccent.inkHighlight)
                .kerning(1.2)
                .padding(.horizontal, Self.edgeInset)
            if let outing = store.liveOuting {
                Button { activeTool = .friends } label: {
                    let left = outing.budget - store.outingSpent(outing)
                    HStack {
                        Text("\(outing.emoji) \(outing.title) • LIVE")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                        Spacer()
                        Text(left >= 0 ? "\(left.formattedCurrency(privacyHidden: store.isPrivacyMode)) left" : "\((-left).formattedCurrency(privacyHidden: store.isPrivacyMode)) over")
                            .font(.system(.subheadline, design: .rounded, weight: .heavy))
                            .foregroundStyle(left >= 0 ? .green : .red)
                    }
                    .foregroundStyle(H2Theme.primaryText)
                    .padding(12)
                    .background(Color.green.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, Self.edgeInset)
            }
            // Tiles scroll edge-to-edge but rest aligned with the cards above and below.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(tools) { tool in
                        Button { activeTool = tool } label: {
                            PowerToolTile(tool: tool, compact: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            .contentMargins(.horizontal, Self.edgeInset, for: .scrollContent)
        }
        .sheet(item: $activeTool) { tool in
            PowerToolDestination(tool: tool)
        }
    }
}

struct PowerToolTile: View {
    let tool: PowerTool
    var compact: Bool = false
    @EnvironmentObject var store: AppDataStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: tool.icon)
                .font(.system(size: compact ? 17 : 20, weight: .bold))
                .foregroundStyle(tool.tint)
                .frame(width: compact ? 34 : 40, height: compact ? 34 : 40)
                .background(tool.tint.opacity(0.18))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(H2L10n.t(tool.title))
                .font(.system(size: compact ? 13 : 14, weight: .bold, design: .rounded))
                .foregroundStyle(H2Theme.primaryText)
                .lineLimit(1)
            Text(H2L10n.t(tool.subtitle))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
        }
        // Every tile reserves two subtitle lines, so they're all the same height.
        .frame(width: compact ? 140 : nil, alignment: .topLeading)
        .frame(maxWidth: compact ? nil : .infinity, alignment: .leading)
        .padding(12)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }
}

/// Full grid hub (from Settings).
struct PowerToolsHubView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State private var activeTool: PowerTool?

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                        ForEach(PowerTool.allCases.filter(\.isTurnedOn)) { tool in
                            Button { activeTool = tool } label: {
                                PowerToolTile(tool: tool)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Tools"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $activeTool) { tool in
                PowerToolDestination(tool: tool)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}
