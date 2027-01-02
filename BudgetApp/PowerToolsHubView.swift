import SwiftUI

/// Every advanced tool in one place. Shown as a strip on the Plan tab and as a full hub from Settings.
enum PowerTool: String, CaseIterable, Identifiable {
    case vault
    case clock
    case calendar
    case notes
    case calculator
    case weather
    case lists
    case business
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
    case passwords
    case vpn
    case mailSync
    case badges
    case travel

    var id: String { rawValue }

    var title: String {
        switch self {
        case .vault: return "Card & ID Vault"
        case .clock: return "Clock & Timers"
        case .calendar: return "Calendar & Reminders"
        case .notes: return "Notes Studio"
        case .calculator: return "Calculator Pro"
        case .weather: return "Weather"
        case .lists: return "School & Lists"
        case .business: return "My Business"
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
        case .passwords: return "Password Vault"
        case .vpn: return "VPN & DNS Shield"
        case .mailSync: return "Mail & Alert Sync"
        case .badges: return "Focus & Badges"
        case .travel: return "Travel & FX"
        }
    }

    var subtitle: String {
        switch self {
        case .vault: return "Scene+, licence, health card, passport"
        case .clock: return "World clocks, alarms, stopwatch & timers"
        case .calendar: return "Month grid, time-blocking & smart tasks"
        case .notes: return "Folders, checklists, math & locked notes"
        case .calculator: return "Scientific, programmer, graphing & finance"
        case .places: return "Go back, gas, food & fun"
        case .weather: return "Today, by the hour & this week"
        case .lists: return "To-dos, marks, shopping & expiry"
        case .business: return "Instagram, clients & getting paid"
        case .receipts: return "Returns, warranties & taxes"
        case .hajj: return "Plan & save for the journey"
        case .faith: return "Read, pray, give & holidays"
        case .work: return "Pay, trips & tax receipts"
        case .car: return "Gas, fuel use & services"
        case .health: return "Cycle, food, gym, sleep & medicine"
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
        case .passwords: return "Encrypted logins, 2FA TOTP & audit"
        case .vpn: return "Encrypted DNS & banking tunnel"
        case .mailSync: return "Gmail, Apple Mail & KOHO/Scotia alerts"
        case .badges: return "Pomodoro timer, streaks & milestones"
        case .travel: return "Flight tracker, AI deals, goals & FX"
        }
    }

    var icon: String {
        switch self {
        case .vault: return "wallet.pass.fill"
        case .clock: return "clock.fill"
        case .calendar: return "calendar.badge.clock"
        case .notes: return "note.text"
        case .calculator: return "function"
        case .weather: return "cloud.sun.fill"
        case .lists: return "checklist"
        case .business: return "storefront.fill"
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
        case .passwords: return "key.viewfinder"
        case .vpn: return "network.badge.shield.half.filled"
        case .mailSync: return "envelope.badge.shield.half.filled"
        case .badges: return "flame.circle.fill"
        case .travel: return "airplane.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .vault: return .green
        case .clock: return .orange
        case .calendar: return .red
        case .notes: return .yellow
        case .calculator: return Color(red: 0.48, green: 0.52, blue: 1.0)
        case .weather: return .cyan
        case .lists: return .mint
        case .business: return .orange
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
        case .passwords: return Color(red: 0.16, green: 0.78, blue: 0.55)
        case .vpn: return Color(red: 0.25, green: 0.62, blue: 0.98)
        case .mailSync: return .cyan
        case .badges: return .orange
        case .travel: return Color(red: 0.14, green: 0.72, blue: 0.96)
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
        case .vault, .business, .places, .receipts, .hajj, .faith, .work, .car, .health, .payday, .dates, .trials, .friends, .rules, .report, .security, .passwords, .vpn, .mailSync, .badges, .travel: return true
        case .clock, .calendar, .notes, .calculator, .coach, .weather, .lists, .subscriptions, .afford, .recap: return false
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
            case .clock: ClockStudioView()
            case .calendar: PlannerCalendarView()
            case .notes: NotesStudioView()
            case .calculator: CalculatorProView()
            case .weather: WeatherView()
            case .lists: ListsView()
            case .business: BusinessView()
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
            case .passwords: PasswordVaultView()
            case .vpn: VPNShieldView()
            case .mailSync: MailAndAlertSyncView()
            case .badges: FocusAndBadgesView()
            case .travel: TravelModeView()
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
    @AppStorage(H2WorkspaceModules.revisionKey) private var moduleRevision = 0
    @State private var activeTool: PowerTool?
    @State private var showingSearch = false
    @State private var showingCustomize = false

    private var tools: [PowerTool] {
        _ = moduleRevision
        return PowerTool.allCases.filter {
            H2WorkspaceModules.isToolEnabled($0)
                && (!(store.isKidRestrictedMode || store.isEmployeeRestrictedMode) || !$0.isRestrictedHidden)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(store.l("Tools"))
                    .h2Heading()
                Spacer()
                Button {
                    H2Haptic.tap()
                    showingSearch = true
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.caption.bold())
                        .padding(7)
                        .background(H2Theme.obsidianElevated, in: Circle())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.h2Press)
                .accessibilityLabel(store.l("Search BUDget"))

                if !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode {
                    Button {
                        H2Haptic.tap()
                        showingCustomize = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.caption.bold())
                            .padding(7)
                            .background(H2Theme.obsidianElevated, in: Circle())
                            .foregroundStyle(H2Theme.primaryText)
                    }
                    .buttonStyle(.h2Press)
                    .accessibilityLabel(store.l("Workspace Modules"))
                }
            }
            .padding(.horizontal, Self.edgeInset)
            if let outing = store.liveOuting {
                Button {
                    H2Haptic.cardPop()
                    activeTool = .friends
                } label: {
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
                .buttonStyle(.h2Press)
                .padding(.horizontal, Self.edgeInset)
            }
            // Tiles scroll edge-to-edge but rest aligned with the cards above and below.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(tools) { tool in
                        Button {
                            H2Haptic.cardPop()
                            activeTool = tool
                        } label: {
                            PowerToolTile(tool: tool, compact: true)
                        }
                        .buttonStyle(.h2Press)
                    }
                }
                .padding(.vertical, 2)
            }
            .contentMargins(.horizontal, Self.edgeInset, for: .scrollContent)
        }
        .sheet(item: $activeTool) { tool in
            PowerToolDestination(tool: tool)
                .h2Sheet(store)
        }
        .sheet(isPresented: $showingSearch) {
            UniversalSpotlightSearchView()
                .h2Sheet(store)
        }
        .sheet(isPresented: $showingCustomize) {
            NavigationStack {
                WorkspaceModulesSettingsView()
            }
            .h2Sheet(store)
        }
    }
}

struct PowerToolTile: View {
    let tool: PowerTool
    var compact: Bool = false
    @EnvironmentObject var store: AppDataStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: tool.icon)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(tool.tint)
            Spacer(minLength: 20)
            Text(H2L10n.t(tool.title))
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .foregroundStyle(H2Theme.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.leading)
        }
        .frame(minHeight: 100, alignment: .leading)
        .frame(width: compact ? 124 : nil, alignment: .leading)
        .frame(maxWidth: compact ? nil : .infinity, alignment: .leading)
        .padding(18)
        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 32, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint(H2L10n.t(tool.subtitle))
    }
}

/// Full grid hub (from Settings).
struct PowerToolsHubView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @AppStorage(H2WorkspaceModules.revisionKey) private var moduleRevision = 0
    @State private var activeTool: PowerTool?
    @State private var showingSearch = false

    private var visibleTools: [PowerTool] {
        _ = moduleRevision
        return PowerTool.allCases.filter { H2WorkspaceModules.isToolEnabled($0) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(spacing: 14) {
                        if !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode {
                            BuddyBudCompactBanner()
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                        ForEach(visibleTools) { tool in
                            Button {
                                H2Haptic.cardPop()
                                activeTool = tool
                            } label: {
                                PowerToolTile(tool: tool)
                            }
                            .buttonStyle(.h2Press)
                        }
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Tools"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HStack(spacing: 8) {
                        VoiceMicButton()
                        Button {
                            H2Haptic.tap()
                            showingSearch = true
                        } label: {
                            Image(systemName: "magnifyingglass")
                        }
                        .accessibilityLabel(store.l("Search BUDget"))
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $activeTool) { tool in
                PowerToolDestination(tool: tool)
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingSearch) {
                UniversalSpotlightSearchView()
                    .h2Sheet(store)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}
