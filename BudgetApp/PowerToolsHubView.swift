import SwiftUI

/// Every advanced tool in one place. Shown as a strip on the Plan tab and as a full hub from Settings.
enum PowerTool: String, CaseIterable, Identifiable {
    case vault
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
        case .friends: return .cyan
        case .coach: return Color(red: 0.753, green: 0.518, blue: 0.988)
        case .subscriptions: return .orange
        case .rules: return .pink
        case .report: return .indigo
        case .security: return .red
        }
    }

    /// Tools hidden from Kid / Employee restricted views.
    var isRestrictedHidden: Bool {
        switch self {
        case .vault, .friends, .rules, .report, .security: return true
        case .coach, .subscriptions: return false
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
            case .friends: FriendsAndOutingsView()
            case .coach: AICoachView()
            case .subscriptions: SubscriptionRadarView()
            case .rules: MerchantRulesView()
            case .report: MonthlyReportView()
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
        PowerTool.allCases.filter { !(store.isKidRestrictedMode || store.isEmployeeRestrictedMode) || !$0.isRestrictedHidden }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("H² POWER TOOLS")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(store.activeAccent.highlight)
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
            Text(tool.title)
                .font(.system(size: compact ? 13 : 14, weight: .bold, design: .rounded))
                .foregroundStyle(H2Theme.primaryText)
                .lineLimit(1)
            Text(tool.subtitle)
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
                        ForEach(PowerTool.allCases) { tool in
                            Button { activeTool = tool } label: {
                                PowerToolTile(tool: tool)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Power Tools")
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
