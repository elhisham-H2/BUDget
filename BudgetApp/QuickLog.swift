import SwiftUI

/// The one-tap buttons on widgets, the Dynamic Island, Control Center & Apple Watch.
/// By default they follow what you really buy; you can also set your own.
struct QuickLogSettings: Codable, Equatable {
    var usesOwnButtons = false
    var buttons: [WidgetQuickEntry] = []

    static let maximumButtons = 4

    private static func key(_ profileID: UUID) -> String { "h2_quick_log_\(profileID.uuidString)" }

    static func load(for profileID: UUID, from defaults: UserDefaults = .standard) -> QuickLogSettings {
        guard let data = defaults.data(forKey: key(profileID)),
              let saved = try? JSONDecoder().decode(QuickLogSettings.self, from: data) else { return QuickLogSettings() }
        return saved
    }

    func save(for profileID: UUID, to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.key(profileID))
    }

    static func remove(for profileID: UUID, from defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key(profileID))
    }

    /// Purchases made at least twice in the last 60 days, most frequent first, at the latest price paid.
    static func habits(
        in transactions: [AppTransaction],
        now: Date = Date(),
        category: (UUID) -> (name: String, icon: String)?
    ) -> [WidgetQuickEntry] {
        let start = now.addingTimeInterval(-60 * 86_400)
        let recent = transactions.filter {
            $0.type == .expense && !$0.isRecurring && $0.amount > 0 && $0.date >= start && $0.paymentMethod != .eTransfer
        }
        let groups = Dictionary(grouping: recent) { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let repeated = groups.values.compactMap { purchases -> (count: Int, latest: AppTransaction)? in
            guard purchases.count >= 2, let latest = purchases.max(by: { $0.date < $1.date }) else { return nil }
            return (purchases.count, latest)
        }
        return repeated
            .sorted { $0.count == $1.count ? $0.latest.date > $1.latest.date : $0.count > $1.count }
            .prefix(maximumButtons)
            .map { item in
                let match = category(item.latest.categoryId)
                return WidgetQuickEntry(
                    title: item.latest.title,
                    amount: item.latest.amount,
                    categoryName: match?.name,
                    icon: match?.icon ?? "cart.fill"
                )
            }
    }
}

extension AppDataStore {
    func quickLogSettings() -> QuickLogSettings {
        activeProfileId.map { QuickLogSettings.load(for: $0) } ?? QuickLogSettings()
    }

    func setQuickLogSettings(_ settings: QuickLogSettings) {
        guard let activeProfileId else { return }
        settings.save(for: activeProfileId)
        syncExternalSurfaces()
        broadcastCrossDeviceSync()
    }

    /// What the buttons log right now for the active profile.
    func currentQuickEntries() -> [WidgetQuickEntry] {
        let settings = quickLogSettings()
        guard !settings.usesOwnButtons else { return settings.buttons }
        return QuickLogSettings.habits(in: transactions) { id in
            self.category(for: id).map { ($0.name, $0.iconName) }
        }
    }

    // MARK: - Automatic bank feeds

    private static var lastFeedAttempt: [UUID: Date] = [:]

    /// Refreshes connected feeds when the app opens, at most every 6 hours (15 minutes after a failure).
    func refreshBankFeedsIfDue(now: Date = Date()) async {
        guard isSignedIn else { return }
        for connection in bankConnections where connection.isAutoSyncEnabled && BankFeedService.isValidFeedURL(connection.endpointURLString) {
            if let last = connection.lastSyncedAt, now.timeIntervalSince(last) < 6 * 3600 { continue }
            if let tried = Self.lastFeedAttempt[connection.id], now.timeIntervalSince(tried) < 900 { continue }
            Self.lastFeedAttempt[connection.id] = now
            let profile = activeProfileId
            _ = await syncBankConnectionNow(connection)
            // The profile was switched while the feed was loading.
            guard profile == activeProfileId else { return }
        }
    }
}

struct QuickLogButtonsView: View {
    @EnvironmentObject var store: AppDataStore

    private struct Draft: Identifiable {
        let id = UUID()
        var title = ""
        var amount = ""
        var categoryName = ""
    }

    @State private var usesOwn = false
    @State private var drafts: [Draft] = []
    @State private var islandFocus = LiveActivityLook.islandFocus()
    @State private var lockStyle = LiveActivityLook.lockStyle()
    @State private var hasLoaded = false

    var body: some View {
        ZStack {
            H2Theme.obsidianBackdrop(accent: store.activeAccent)
            Form {
                buttonsSection
                if usesOwn { ownSection } else { habitsSection }
                #if os(iOS)
                liveSection
                #endif
            }
            .h2HideScrollBackground()
        }
        .navigationTitle(store.l("Quick Buttons & Live Pulse"))
        .h2InlineNavigationTitle()
        .onAppear(perform: load)
        .onDisappear(perform: save)
    }

    private var buttonsSection: some View {
        Section {
            Picker(store.l("Buttons"), selection: $usesOwn) {
                Text(store.l("What I buy most")).tag(false)
                Text(store.l("My own")).tag(true)
            }
            .pickerStyle(.segmented)
        } footer: {
            Text(store.l("One-tap buttons on widgets, the Dynamic Island, Control Center and Apple Watch."))
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private var habitsSection: some View {
        Section(store.l("Right Now")) {
            let habits = QuickLogSettings.habits(in: store.transactions) { id in
                store.category(for: id).map { ($0.name, $0.iconName) }
            }
            if habits.isEmpty {
                Text(store.l("Buy something twice and it shows up here. Until then the button says Add."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(habits, id: \.self) { entry in
                HStack {
                    Label(entry.title, systemImage: entry.icon)
                    Spacer()
                    Text(entry.amount.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    @ViewBuilder
    private var ownSection: some View {
        ForEach($drafts) { $draft in
            Section {
                TextField(store.l("Name"), text: $draft.title)
                TextField(store.l("Amount"), text: $draft.amount)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                Picker(store.l("Category"), selection: $draft.categoryName) {
                    Text(store.l("Automatic")).tag("")
                    ForEach(store.categories) { Text($0.name).tag($0.name) }
                }
                Button(store.l("Remove Button"), role: .destructive) {
                    drafts.removeAll { $0.id == draft.id }
                }
            }
            .listRowBackground(H2Theme.obsidianSurface)
        }
        if drafts.count < QuickLogSettings.maximumButtons {
            Section {
                Button {
                    drafts.append(Draft())
                } label: {
                    Label(store.l("Add Button"), systemImage: "plus.circle.fill")
                }
            }
            .listRowBackground(H2Theme.obsidianSurface)
        }
    }

    #if os(iOS)
    private var liveSection: some View {
        Section {
            Picker(store.l("Dynamic Island shows"), selection: $islandFocus) {
                Text(store.l("Automatic")).tag(LiveActivityLook.IslandFocus.automatic)
                Text(store.l("Latest transaction")).tag(LiveActivityLook.IslandFocus.latest)
                Text(store.l("Spent today")).tag(LiveActivityLook.IslandFocus.spentToday)
                Text(store.l("Next bill")).tag(LiveActivityLook.IslandFocus.nextBill)
            }
            Picker(store.l("Lock Screen shows"), selection: $lockStyle) {
                Text(store.l("Full summary")).tag(LiveActivityLook.LockStyle.full)
                Text(store.l("One line")).tag(LiveActivityLook.LockStyle.compact)
            }
        } header: {
            Text(store.l("Live Pulse"))
        } footer: {
            Text(store.l("iOS always shows both together, but each one has its own layout."))
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }
    #endif

    private func load() {
        guard !hasLoaded else { return }
        hasLoaded = true
        let settings = store.quickLogSettings()
        usesOwn = settings.usesOwnButtons
        drafts = settings.buttons.map {
            Draft(title: $0.title, amount: $0.amount.plainNumber, categoryName: $0.categoryName ?? "")
        }
    }

    private func save() {
        guard hasLoaded else { return }
        let buttons = drafts.compactMap { draft -> WidgetQuickEntry? in
            let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, let amount = AppDataStore.parseIncomingAmount(draft.amount), amount > 0 else { return nil }
            let category = store.categories.first { $0.name == draft.categoryName }
            return WidgetQuickEntry(title: title, amount: amount, categoryName: category?.name, icon: category?.iconName ?? "cart.fill")
        }
        LiveActivityLook.set(islandFocus: islandFocus, lockStyle: lockStyle)
        store.setQuickLogSettings(QuickLogSettings(usesOwnButtons: usesOwn, buttons: buttons))
    }
}
