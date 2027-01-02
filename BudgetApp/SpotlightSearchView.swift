import SwiftUI

// MARK: - Modular Workspace Customizer

nonisolated enum H2WorkspaceModule: String, CaseIterable, Identifiable, Codable, Sendable {
    case business = "My Business"
    case workTaxes = "Work & Taxes"
    case carCare = "My Car"
    case health = "Health"
    case schoolLists = "School & Lists"
    case travelFX = "Travel & FX"
    case weatherClock = "Weather & Clock"
    case securityPrivacy = "Security & VPN"
    case faith = "Faith & Hajj"

    var id: String { rawValue }

    var storageKey: String { "h2_module_enabled_\(rawValue)" }

    var subtitle: String {
        switch self {
        case .business: return "Invoices, clients & GST/HST tools"
        case .workTaxes: return "Shifts, mileage & tax deductions"
        case .carCare: return "Fuel efficiency & service alerts"
        case .health: return "Water, sleep, cycle, gym & meds"
        case .schoolLists: return "Classes, marks & shopping lists"
        case .travelFX: return "Flights, FX & travel planner"
        case .weatherClock: return "Weather forecast, world clock & timers"
        case .securityPrivacy: return "Security Center, Passwords & VPN"
        case .faith: return "Prayer times, Qibla, Hijri & Hajj"
        }
    }

    var icon: String {
        switch self {
        case .business: return "storefront.fill"
        case .workTaxes: return "briefcase.fill"
        case .carCare: return "car.fill"
        case .health: return "heart.fill"
        case .schoolLists: return "checklist"
        case .travelFX: return "airplane.circle.fill"
        case .weatherClock: return "cloud.sun.fill"
        case .securityPrivacy: return "lock.shield.fill"
        case .faith: return "hands.sparkles.fill"
        }
    }
}

nonisolated enum H2FocusPreset: String, CaseIterable, Identifiable, Sendable {
    case none = "Standard"
    case work = "Work Focus"
    case personal = "Personal Focus"
    case minimal = "Essential Only"

    var id: String { rawValue }
}

enum H2WorkspaceModules {
    nonisolated static let revisionKey = "h2_workspace_modules_revision_v1"
    nonisolated static let focusPresetKey = "h2_focus_filter_preset_v1"

    static func module(for tool: PowerTool) -> H2WorkspaceModule? {
        switch tool {
        case .business: return .business
        case .work: return .workTaxes
        case .car: return .carCare
        case .health: return .health
        case .lists: return .schoolLists
        case .travel: return .travelFX
        case .weather, .clock: return .weatherClock
        case .security, .passwords, .vpn: return .securityPrivacy
        case .faith, .hajj: return .faith
        default: return nil
        }
    }

    static func isEnabled(_ module: H2WorkspaceModule, defaults: UserDefaults = .standard) -> Bool {
        if defaults.object(forKey: module.storageKey) == nil {
            return true
        }
        return defaults.bool(forKey: module.storageKey)
    }

    static func setEnabled(_ enabled: Bool, for module: H2WorkspaceModule, defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: module.storageKey)
        defaults.set(defaults.integer(forKey: revisionKey) + 1, forKey: revisionKey)
    }

    static func resetAll(defaults: UserDefaults = .standard) {
        for module in H2WorkspaceModule.allCases {
            defaults.removeObject(forKey: module.storageKey)
        }
        defaults.set(defaults.integer(forKey: revisionKey) + 1, forKey: revisionKey)
    }

    static func activeFocusPreset(defaults: UserDefaults = .standard) -> H2FocusPreset {
        let raw = defaults.string(forKey: focusPresetKey) ?? ""
        return H2FocusPreset(rawValue: raw) ?? .none
    }

    static func applyFocusPreset(_ preset: H2FocusPreset, defaults: UserDefaults = .standard) {
        defaults.set(preset.rawValue, forKey: focusPresetKey)
        defaults.set(defaults.integer(forKey: revisionKey) + 1, forKey: revisionKey)
    }

    static func isToolEnabled(_ tool: PowerTool, defaults: UserDefaults = .standard) -> Bool {
        guard tool.isTurnedOn else { return false }
        if let mod = module(for: tool), !isEnabled(mod, defaults: defaults) {
            return false
        }
        switch activeFocusPreset(defaults: defaults) {
        case .none:
            return true
        case .work:
            return ![.friends, .faith, .hajj, .travel, .health].contains(tool)
        case .personal:
            return ![.business, .work].contains(tool)
        case .minimal:
            return [.vault, .afford, .receipts, .subscriptions, .coach, .security, .passwords].contains(tool)
        }
    }
}

struct WorkspaceModulesSettingsView: View {
    @EnvironmentObject var store: AppDataStore
    @AppStorage(H2WorkspaceModules.revisionKey) private var revision = 0

    var body: some View {
        ZStack {
            H2Theme.obsidianBackdrop(accent: store.activeAccent)

            Form {
                Section(header: Text(store.l("Focus Preset"))) {
                    Picker(store.l("Active Focus"), selection: Binding(
                        get: { H2WorkspaceModules.activeFocusPreset() },
                        set: { preset in
                            H2Haptic.selection()
                            H2WorkspaceModules.applyFocusPreset(preset)
                        }
                    )) {
                        ForEach(H2FocusPreset.allCases) { preset in
                            Text(store.l(preset.rawValue)).tag(preset)
                        }
                    }
                    Text(store.l("Syncs automatically with iOS Focus Filters or lets you switch manually to declutter Tools."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(header: Text(store.l("Workspace Modules"))) {
                    ForEach(H2WorkspaceModule.allCases) { mod in
                        Toggle(isOn: Binding(
                            get: { _ = revision; return H2WorkspaceModules.isEnabled(mod) },
                            set: { on in
                                H2Haptic.selection()
                                H2WorkspaceModules.setEnabled(on, for: mod)
                            }
                        )) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.l(mod.rawValue))
                                    Text(store.l(mod.subtitle))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: mod.icon)
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                        }
                        .tint(store.activeAccent.primary)
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    Button(store.l("Enable All Modules")) {
                        H2Haptic.doubleTap()
                        H2WorkspaceModules.resetAll()
                    }
                    .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
        }
        .navigationTitle(store.l("Workspace Modules"))
        .h2InlineNavigationTitle()
    }
}

// MARK: - Universal Spotlight Search Engine & View

nonisolated enum SpotlightResultKind: String, Sendable {
    case command = "Quick Action"
    case tool = "Tool"
    case transaction = "Transaction"
    case bill = "Monthly Bill"
    case debt = "Debt"
    case goal = "Savings Goal"
    case card = "Wallet Card"
    case vaultPass = "Vault Pass"
    case subscription = "Subscription"
    case planner = "Planner Task"
    case note = "Note"
}

nonisolated struct SpotlightSearchResult: Identifiable, Hashable, Sendable {
    let id: String
    let kind: SpotlightResultKind
    let title: String
    let subtitle: String
    let icon: String
    let score: Int
    let entityId: UUID?
    let powerToolRaw: String?
    let commandId: String?
}

enum SpotlightSearchEngine {
    static let recentQueriesKey = "h2_spotlight_recent_queries_v1"

    static func recordRecentQuery(_ query: String, defaults: UserDefaults = .standard) {
        let cleaned = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        var list = recentQueries(defaults: defaults)
        list.removeAll { $0.caseInsensitiveCompare(cleaned) == .orderedSame }
        list.insert(cleaned, at: 0)
        defaults.set(Array(list.prefix(6)), forKey: recentQueriesKey)
    }

    static func recentQueries(defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: recentQueriesKey) ?? []
    }

    static func matchScore(query: String, title: String, detail: String = "") -> Int {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return 50 }
        let t = title.lowercased()
        let d = detail.lowercased()
        if t == q { return 100 }
        if t.hasPrefix(q) { return 85 }
        if t.contains(q) { return 70 }
        if d.contains(q) { return 55 }
        return 0
    }

    static func search(
        query: String,
        tools: [PowerTool],
        transactions: [AppTransaction],
        bills: [MonthlyBill],
        debts: [DebtItem],
        goals: [SavingsGoal],
        cards: [WalletCard],
        vaultItems: [VaultItem],
        subscriptions: [DetectedSubscription],
        plannerEntries: [PlannerEntry],
        notes: [NoteEntry]
    ) -> [SpotlightSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var results: [SpotlightSearchResult] = []

        let quickCommands: [(id: String, title: String, subtitle: String, icon: String)] = [
            ("checkout", "At-the-Register Checkout", "Best card to swipe + loyalty barcode + safe-to-spend", "creditcard.and.123"),
            ("wrapped", "BUDget Wrapped Story", "Monthly recap, no-spend streak & share card", "sparkles.tv.fill"),
            ("runway", "30/60/90 Cash-Flow Runway", "Interactive daily balance & bill projection chart", "chart.xyaxis.line"),
            ("payoff", "Debt Payoff Simulator", "Avalanche vs. Snowball payoff curve & extra payment slider", "chart.line.downtrend.xyaxis"),
            ("receipt-split", "Itemized Receipt Split", "Extract receipt lines & assign items to friends or categories", "square.split.2x2.fill"),
            ("rollover", "Envelope Rollover Rules", "Carry forward unspent budgets or sweep surplus to savings", "arrow.trianglehead.2.counterclockwise.rotate.90"),
            ("impulse-vault", "48-Hour Spend Freeze Vault", "Park impulse buys for 48h & sweep skipped funds to goals", "snowflake"),
            ("tax-export", "Backups & Accountant Tax ZIP", "Scheduled snapshots, diff preview restore & tax ZIP bundle", "archivebox.fill"),
            ("add", "Log Expense or Income", "Quickly record a new ledger entry", "plus.circle.fill"),
            ("coach", "Ask Buddy H² Agent", "AI financial assistant & spending advice", "sparkles")
        ]

        for cmd in quickCommands {
            let s = matchScore(query: trimmed, title: cmd.title, detail: cmd.subtitle)
            if trimmed.isEmpty || s > 0 {
                results.append(SpotlightSearchResult(
                    id: "cmd_\(cmd.id)",
                    kind: .command,
                    title: cmd.title,
                    subtitle: cmd.subtitle,
                    icon: cmd.icon,
                    score: trimmed.isEmpty ? 95 : s + 12,
                    entityId: nil,
                    powerToolRaw: nil,
                    commandId: cmd.id
                ))
            }
        }

        for tool in tools where tool.isTurnedOn {
            let s = matchScore(query: trimmed, title: tool.title, detail: tool.subtitle)
            if (!trimmed.isEmpty && s > 0) || (trimmed.isEmpty && [.vault, .afford, .receipts, .subscriptions].contains(tool)) {
                results.append(SpotlightSearchResult(
                    id: "tool_\(tool.rawValue)",
                    kind: .tool,
                    title: tool.title,
                    subtitle: tool.subtitle,
                    icon: tool.icon,
                    score: trimmed.isEmpty ? 80 : s + 8,
                    entityId: nil,
                    powerToolRaw: tool.rawValue,
                    commandId: nil
                ))
            }
        }

        guard !trimmed.isEmpty else {
            return Array(results.prefix(12))
        }

        for tx in transactions.prefix(250) {
            let s = matchScore(query: trimmed, title: tx.title, detail: "\(tx.notes ?? "") \(tx.locationName ?? "")")
            if s > 0 {
                results.append(SpotlightSearchResult(
                    id: "tx_\(tx.id.uuidString)",
                    kind: .transaction,
                    title: tx.title,
                    subtitle: "\(tx.type.rawValue) • \(tx.date.formatted(date: .abbreviated, time: .omitted))",
                    icon: tx.type == .income ? "arrow.down.circle.fill" : "arrow.up.circle.fill",
                    score: s,
                    entityId: tx.id,
                    powerToolRaw: nil,
                    commandId: nil
                ))
            }
        }

        for bill in bills {
            let s = matchScore(query: trimmed, title: bill.name, detail: bill.group)
            if s > 0 {
                results.append(SpotlightSearchResult(
                    id: "bill_\(bill.id.uuidString)",
                    kind: .bill,
                    title: bill.name,
                    subtitle: "Due day \(bill.dayOfMonth) • \(bill.isPaidThisMonth ? "Paid" : "Unpaid")",
                    icon: bill.iconName,
                    score: s + 4,
                    entityId: bill.id,
                    powerToolRaw: nil,
                    commandId: nil
                ))
            }
        }

        for debt in debts {
            let s = matchScore(query: trimmed, title: debt.name, detail: debt.kind.rawValue)
            if s > 0 {
                results.append(SpotlightSearchResult(
                    id: "debt_\(debt.id.uuidString)",
                    kind: .debt,
                    title: debt.name,
                    subtitle: debt.kind.rawValue,
                    icon: debt.kind.iconName,
                    score: s + 2,
                    entityId: debt.id,
                    powerToolRaw: nil,
                    commandId: nil
                ))
            }
        }

        for goal in goals {
            let s = matchScore(query: trimmed, title: goal.name, detail: goal.notes ?? "")
            if s > 0 {
                results.append(SpotlightSearchResult(
                    id: "goal_\(goal.id.uuidString)",
                    kind: .goal,
                    title: goal.name,
                    subtitle: "\(Int(goal.progress * 100))% funded",
                    icon: goal.iconName,
                    score: s + 3,
                    entityId: goal.id,
                    powerToolRaw: nil,
                    commandId: nil
                ))
            }
        }

        for card in cards {
            let s = matchScore(query: trimmed, title: card.nickname, detail: "\(card.issuer) \(card.last4)")
            if s > 0 {
                results.append(SpotlightSearchResult(
                    id: "card_\(card.id.uuidString)",
                    kind: .card,
                    title: "\(card.nickname) (••\(card.last4))",
                    subtitle: card.issuer,
                    icon: "creditcard.fill",
                    score: s + 5,
                    entityId: card.id,
                    powerToolRaw: nil,
                    commandId: nil
                ))
            }
        }

        for item in vaultItems {
            let places = item.linkedPlaces.joined(separator: " ")
            let s = matchScore(query: trimmed, title: item.title, detail: "\(item.issuer) \(places) \(item.secondaryValue)")
            if s > 0 {
                results.append(SpotlightSearchResult(
                    id: "vault_\(item.id.uuidString)",
                    kind: .vaultPass,
                    title: item.title,
                    subtitle: item.secondaryValue.isEmpty ? item.kind.rawValue : "\(item.kind.rawValue) • \(item.secondaryValue)",
                    icon: item.kind.icon,
                    score: s + 6,
                    entityId: item.id,
                    powerToolRaw: nil,
                    commandId: nil
                ))
            }
        }

        for sub in subscriptions {
            let s = matchScore(query: trimmed, title: sub.displayName, detail: sub.serviceFamily ?? "")
            if s > 0 {
                results.append(SpotlightSearchResult(
                    id: "sub_\(sub.id)",
                    kind: .subscription,
                    title: sub.displayName,
                    subtitle: sub.cadence.rawValue,
                    icon: sub.iconName,
                    score: s + 2,
                    entityId: nil,
                    powerToolRaw: PowerTool.subscriptions.rawValue,
                    commandId: nil
                ))
            }
        }

        for entry in plannerEntries where !entry.isCompleted {
            let s = matchScore(query: trimmed, title: entry.title, detail: entry.notes)
            if s > 0 {
                results.append(SpotlightSearchResult(
                    id: "plan_\(entry.id.uuidString)",
                    kind: .planner,
                    title: entry.title,
                    subtitle: entry.dueDate?.formatted(date: .abbreviated, time: .shortened) ?? "Task",
                    icon: entry.kind.icon,
                    score: s,
                    entityId: entry.id,
                    powerToolRaw: PowerTool.calendar.rawValue,
                    commandId: nil
                ))
            }
        }

        for note in notes where !note.isDeleted {
            let detail = note.isLocked ? "" : note.body
            let s = matchScore(query: trimmed, title: note.title, detail: detail)
            if s > 0 {
                results.append(SpotlightSearchResult(
                    id: "note_\(note.id.uuidString)",
                    kind: .note,
                    title: note.title.isEmpty ? "Untitled Note" : note.title,
                    subtitle: note.folder.rawValue,
                    icon: "note.text",
                    score: s,
                    entityId: note.id,
                    powerToolRaw: PowerTool.notes.rawValue,
                    commandId: nil
                ))
            }
        }

        return results.sorted { $0.score > $1.score }
    }
}

struct UniversalSpotlightSearchView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared
    @ObservedObject private var planner = PlannerStore.shared
    @ObservedObject private var notesStore = NotesStudioStore.shared

    @State private var query = ""
    @State private var activeTool: PowerTool?
    @State private var activeVaultItemId: UUID?
    @State private var showingCheckout = false
    @State private var showingWrapped = false
    @State private var showingRunway = false
    @State private var showingPayoffSim = false
    @State private var showingReceiptSplit = false
    @State private var showingRollover = false
    @State private var showingImpulseVault = false
    @State private var showingTaxExport = false
    @State private var recentQueries: [String] = SpotlightSearchEngine.recentQueries()

    private var subscriptions: [DetectedSubscription] {
        SubscriptionRadarService.detect(transactions: store.transactions, bills: store.monthlyBills)
    }

    private var searchResults: [SpotlightSearchResult] {
        SpotlightSearchEngine.search(
            query: query,
            tools: PowerTool.allCases.filter { H2WorkspaceModules.isToolEnabled($0) },
            transactions: store.transactions,
            bills: store.monthlyBills,
            debts: store.debts,
            goals: store.savingsGoals,
            cards: store.cards,
            vaultItems: vault.visibleItems,
            subscriptions: subscriptions,
            plannerEntries: planner.entries,
            notes: notesStore.notes
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(store.activeAccent.inkHighlight)
                            TextField(store.l("Search tools, bills, passes, notes & commands…"), text: $query)
                                .textFieldStyle(.plain)
                                .submitLabel(.search)
                                .onSubmit {
                                    SpotlightSearchEngine.recordRecentQuery(query)
                                    recentQueries = SpotlightSearchEngine.recentQueries()
                                }
                            if !query.isEmpty {
                                Button {
                                    query = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(12)
                        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

                        if query.isEmpty && !recentQueries.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(recentQueries, id: \.self) { recent in
                                        Button {
                                            H2Haptic.selection()
                                            query = recent
                                        } label: {
                                            Label(recent, systemImage: "clock.arrow.circlepath")
                                                .font(.caption.bold())
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(H2Theme.obsidianElevated, in: Capsule())
                                                .foregroundStyle(H2Theme.primaryText)
                                        }
                                        .buttonStyle(.h2Press)
                                    }
                                }
                            }
                        }

                        if searchResults.isEmpty {
                            ContentUnavailableView(
                                store.l("No Matches Found"),
                                systemImage: "magnifyingglass",
                                description: Text(store.l("Try searching a store name, tool, bill, loyalty card, or note."))
                            )
                            .padding(.top, 36)
                        } else {
                            LazyVStack(spacing: 8) {
                                ForEach(searchResults) { item in
                                    Button {
                                        handleSelection(item)
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: item.icon)
                                                .font(.body.bold())
                                                .foregroundStyle(store.activeAccent.inkHighlight)
                                                .frame(width: 36, height: 36)
                                                .background(store.activeAccent.primary.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(store.l(item.title))
                                                    .font(.subheadline.bold())
                                                    .foregroundStyle(H2Theme.primaryText)
                                                    .lineLimit(1)
                                                Text(item.subtitle)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            Text(store.l(item.kind.rawValue))
                                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 3)
                                                .background(H2Theme.obsidianElevated, in: Capsule())
                                                .foregroundStyle(.secondary)
                                        }
                                        .padding(12)
                                        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                                    }
                                    .buttonStyle(.h2Press)
                                }
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Search BUDget"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
            .onAppear { vault.loadOpenItems() }
            .sheet(item: $activeTool) { tool in
                PowerToolDestination(tool: tool).h2Sheet(store)
            }
            .sheet(isPresented: Binding(
                get: { activeVaultItemId != nil },
                set: { if !$0 { activeVaultItemId = nil } }
            )) {
                if let id = activeVaultItemId {
                    VaultItemDetailView(itemId: id).h2Sheet(store)
                }
            }
            .sheet(isPresented: $showingCheckout) {
                AtTheRegisterCheckoutView().h2Sheet(store)
            }
            .sheet(isPresented: $showingWrapped) {
                BudgetWrappedView().h2Sheet(store)
            }
            .sheet(isPresented: $showingRunway) {
                CashFlowRunwaySheet().h2Sheet(store)
            }
            .sheet(isPresented: $showingPayoffSim) {
                PayoffSimulatorSheet().h2Sheet(store)
            }
            .sheet(isPresented: $showingReceiptSplit) {
                ReceiptItemizedSplitSheet().h2Sheet(store)
            }
            .sheet(isPresented: $showingRollover) {
                EnvelopeRolloverSheet().h2Sheet(store)
            }
            .sheet(isPresented: $showingImpulseVault) {
                ImpulseVaultSheet().h2Sheet(store)
            }
            .sheet(isPresented: $showingTaxExport) {
                BackupAndTaxHubView().h2Sheet(store)
            }
        }
    }

    private func handleSelection(_ item: SpotlightSearchResult) {
        H2Haptic.cardPop()
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            SpotlightSearchEngine.recordRecentQuery(query)
            recentQueries = SpotlightSearchEngine.recentQueries()
        }

        if let cmd = item.commandId {
            switch cmd {
            case "checkout": showingCheckout = true
            case "wrapped": showingWrapped = true
            case "runway": showingRunway = true
            case "payoff": showingPayoffSim = true
            case "receipt-split": showingReceiptSplit = true
            case "rollover": showingRollover = true
            case "impulse-vault": showingImpulseVault = true
            case "tax-export": showingTaxExport = true
            case "add":
                dismiss()
                store.shouldOpenAddTransaction = true
            case "coach":
                dismiss()
                store.shouldOpenAICoach = true
            default: break
            }
            return
        }

        if let raw = item.powerToolRaw, let tool = PowerTool(rawValue: raw) {
            activeTool = tool
            return
        }

        switch item.kind {
        case .vaultPass:
            if let id = item.entityId {
                activeVaultItemId = id
            }
        case .bill, .debt:
            dismiss()
            store.requestedTabIndex = 1
        case .transaction:
            dismiss()
            store.requestedTabIndex = 2
        case .card:
            dismiss()
            store.requestedWalletSection = 0
            store.requestedTabIndex = 3
        case .goal:
            UserDefaults.standard.set(WealthSection.save.rawValue, forKey: WealthSection.storageKey)
            dismiss()
            store.requestedTabIndex = 4
        default:
            break
        }
    }
}

// MARK: - At-the-Register Instant Checkout HUD

struct AtTheRegisterCheckoutView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared

    var initialPlaceName: String? = nil

    @State private var category: SpendPerkCategory = .groceries
    @State private var merchantQuery: String = ""
    @State private var selectedVaultId: UUID? = nil
    @State private var showingQuickAdd = false
    @State private var dummyTab = 0

    private var rankedCards: [CardPerkRecommendation] {
        if !merchantQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let placePick = CardRewardsOptimizer.bestCardForPlace(merchantQuery, in: store.cards) {
            let others = CardRewardsOptimizer.rankCards(for: placePick.category, in: store.cards)
            return others
        }
        return CardRewardsOptimizer.rankCards(for: category, in: store.cards)
    }

    private var matchingPasses: [VaultItem] {
        let q = merchantQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let passes = vault.visibleItems.filter { $0.kind.opensFreely && $0.kind != .healthCard }
        guard !q.isEmpty else { return Array(passes.prefix(4)) }
        let hits = passes.filter { item in
            item.title.localizedCaseInsensitiveContains(q)
            || item.issuer.localizedCaseInsensitiveContains(q)
            || item.linkedPlaces.contains { q.localizedCaseInsensitiveContains($0) || $0.localizedCaseInsensitiveContains(q) }
        }
        return hits.isEmpty ? Array(passes.prefix(4)) : hits
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        // Safe-to-Spend Header Pill
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.l("Safe to Spend Today"))
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                Text(store.money(store.cards.isEmpty ? store.safeToSpendToday : max(0, min(store.safeToSpendToday, store.moneyLeft))))
                                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.green)
                            }
                            Spacer()
                            Button {
                                H2Haptic.cardPop()
                                showingQuickAdd = true
                            } label: {
                                Label(store.l("Log Purchase"), systemImage: "plus.circle.fill")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(store.activeAccent.primary, in: Capsule())
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.h2Press)
                        }
                        .padding(14)
                        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                        // Store / Category Selector
                        VStack(alignment: .leading, spacing: 10) {
                            TextField(store.l("Store name (optional, e.g. Sobeys, Esso, Tims)"), text: $merchantQuery)
                                .textFieldStyle(.plain)
                                .padding(10)
                                .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(SpendPerkCategory.allCases) { cat in
                                        let isSel = category == cat
                                        Button {
                                            H2Haptic.selection()
                                            category = cat
                                        } label: {
                                            Label(store.l(cat.shortTitle), systemImage: cat.icon)
                                                .font(.caption.bold())
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 7)
                                                .background(isSel ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                                                .foregroundStyle(isSel ? .white : H2Theme.primaryText)
                                        }
                                        .buttonStyle(.h2Press)
                                    }
                                }
                            }
                        }
                        .padding(14)
                        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                        // #1 Best Card to Swipe
                        VStack(alignment: .leading, spacing: 10) {
                            Text(store.l("Best Card to Swipe"))
                                .h2Heading()

                            if let best = rankedCards.first {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text("#1 \(best.card.nickname)")
                                            .font(.title3.bold())
                                            .foregroundStyle(.white)
                                        Spacer()
                                        Text("\(String(format: "%.1f", best.effectiveRate))%")
                                            .font(.title3.bold().monospacedDigit())
                                            .foregroundStyle(.yellow)
                                    }
                                    Text(best.reason)
                                        .font(.caption.bold())
                                        .foregroundStyle(.white.opacity(0.9))
                                    HStack {
                                        Text("\(best.card.issuer) ••\(best.card.last4)")
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.8))
                                        Spacer()
                                        Text("\(store.l("Avail")): \(store.money(best.card.available))")
                                            .font(.caption.bold())
                                            .foregroundStyle(.white)
                                    }
                                }
                                .padding(16)
                                .background(best.card.gradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                                        .stroke(.white.opacity(0.25), lineWidth: 1)
                                )
                            } else {
                                Text(store.l("Add wallet cards in the Wallet tab to get smart card recommendations."))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(14)
                                    .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                            }
                        }

                        // Matching Loyalty / Gift Passes
                        if !matchingPasses.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(store.l("Tap to Scan Pass & Points"))
                                    .h2Heading()
                                ForEach(matchingPasses) { pass in
                                    let estVal = VaultPointsValuation.estimatedCashValue(for: pass)
                                    Button {
                                        H2Haptic.doubleTap()
                                        selectedVaultId = pass.id
                                    } label: {
                                        HStack(spacing: 12) {
                                            Text(pass.customEmoji?.isEmpty == false ? (pass.customEmoji ?? "🎟️") : "🎟️")
                                                .font(.title2)
                                                .frame(width: 40, height: 40)
                                                .background((Color(hex: pass.colorHex) ?? store.activeAccent.primary).opacity(0.22), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(pass.title)
                                                    .font(.subheadline.bold())
                                                    .foregroundStyle(H2Theme.primaryText)
                                                if !pass.secondaryValue.isEmpty {
                                                    Text(estVal > 0 ? "\(pass.secondaryValue) (~\(store.money(estVal)))" : pass.secondaryValue)
                                                        .font(.caption.bold())
                                                        .foregroundStyle(.yellow)
                                                }
                                            }
                                            Spacer()
                                            Image(systemName: "barcode.viewfinder")
                                                .font(.title3)
                                                .foregroundStyle(store.activeAccent.inkHighlight)
                                        }
                                        .padding(12)
                                        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                                    }
                                    .buttonStyle(.h2Press)
                                }
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Checkout Assistant"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
            .onAppear {
                vault.loadOpenItems()
                if let initialPlaceName, !initialPlaceName.isEmpty {
                    merchantQuery = initialPlaceName
                }
            }
            .sheet(isPresented: Binding(
                get: { selectedVaultId != nil },
                set: { if !$0 { selectedVaultId = nil } }
            )) {
                if let id = selectedVaultId {
                    VaultItemDetailView(itemId: id).h2Sheet(store)
                }
            }
            .sheet(isPresented: $showingQuickAdd) {
                AddTransactionView(
                    selectedTab: $dummyTab,
                    isPresentedAsSheet: true,
                    initialPlace: merchantQuery.isEmpty ? nil : PlaceSelection(name: merchantQuery)
                )
                .h2Sheet(store)
            }
        }
    }
}
