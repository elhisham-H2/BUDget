import SwiftUI
import UniformTypeIdentifiers

struct SettingsAndToolsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @StateObject private var syncService = CrossDeviceSyncService.shared
    @StateObject private var locationService = LocationService.shared

    @State private var editableName = ""
    @State private var editableEmail = ""
    @State private var selectedCurrency: SupportedCurrency = .cad
    @State private var selectedAccent: H2ThemeAccent = .royalPurple
    @State private var cycleStartDay = 1

    @State private var csvShareURL: URL? = nil
    @State private var jsonShareURL: URL? = nil
    @State private var showingImporter = false
    @State private var pendingEncryptedBackup: Data?
    @State private var encryptedBackupPassword = ""
    @State private var statusBanner: String? = nil
    @State private var showingClearAlert = false
    @State private var showingEraseAlert = false
    @State private var showingDeleteAccountAlert = false
    @State private var cloudDeletion: CloudDeletionTarget?

    private var hasCloudAccount: Bool { store.activeProfileId.map(store.hasCloudAccount) ?? false }
    private var cloudAccountNote: String {
        hasCloudAccount ? "\n\n" + store.l("Your BUDget Cloud account isn't deleted with this profile. It keeps its copy of your budget unless you delete it too.") : ""
    }
    @State private var showingTipsSheet = false
    @State private var showingCurrencyPicker = false
    @State private var hasLoadedProfile = false
    @State private var showingPowerTools = false
    @State private var showingCloudAccount = false
    @StateObject private var gate = IdentityGate()

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    if let statusBanner {
                        Section {
                            Label(statusBanner, systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }
                        .listRowBackground(H2Theme.obsidianSurface)
                    }

                    Section {
                        Button {
                            showingPowerTools = true
                        } label: {
                            Label("H² Power Tools", systemImage: "bolt.circle.fill")
                                .font(.system(.body, design: .rounded, weight: .bold))
                                .foregroundStyle(store.activeAccent.highlight)
                        }
                    } footer: {
                        Text("Buddy H² agent, subscriptions, rules, splits, night-out budgets, card vault, reports and security.")
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    // MARK: - Quick Preferences (Appearance, Language & Workspace)
                    Section(store.l("Quick Preferences")) {
                        Picker(store.l("Theme Mode"), selection: $store.appearanceMode) {
                            ForEach(AppAppearanceMode.allCases) { mode in
                                Label(store.l(mode.rawValue), systemImage: mode.iconName).tag(mode)
                            }
                        }

                        if store.appearanceMode == .auto {
                            Text(store.l("Follows iPhone Light/Dark automatically"))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Picker(store.l("App Language"), selection: $store.appLanguage) {
                            ForEach(AppLanguage.allCases) { lang in
                                Text("\(lang.flagEmoji) \(lang.nativeDisplayName)").tag(lang)
                            }
                        }

                        if store.linkedAccounts.count > 1 {
                            Picker(store.l("Account"), selection: Binding(
                                get: { store.activeProfileId },
                                set: { id in
                                    guard let id, id != store.activeProfileId else { return }
                                    dismiss()
                                    store.switchToLinkedAccount(id)
                                }
                            )) {
                                ForEach(store.linkedAccounts) { account in
                                    Label(store.l(account.workspaceMode.rawValue), systemImage: account.workspaceMode.iconName)
                                        .tag(UUID?.some(account.id))
                                }
                            }
                        } else {
                            LabeledContent(store.l("Account Type"), value: store.l(store.workspaceMode.rawValue))
                        }

                        Toggle(isOn: $store.isPrivacyMode) {
                            Label(store.l("Privacy Mode (Hide Amounts)"), systemImage: "eye.slash.fill")
                        }
                        .tint(store.activeAccent.primary)

                        Toggle(isOn: Binding(
                            get: { store.isBiometricLockEnabled },
                            set: { isOn in
                                gate.run(store.l(isOn ? "Turn on the app lock" : "Turn off the app lock"), store: store) { store.setBiometricLock(isOn) }
                            }
                        )) {
                            Label(store.l("Lock BUDget when I leave"), systemImage: "lock.fill")
                        }
                        .tint(store.activeAccent.primary)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    // MARK: - Active Account & Personalization
                    Section(store.l("Account & Personalization")) {
                        if let profile = store.activeProfile {
                            HStack(spacing: 12) {
                                Text(profile.avatarEmoji)
                                    .font(.title2)
                                    .frame(width: 44, height: 44)
                                    .background(store.activeAccent.primary.opacity(0.25))
                                    .clipShape(Circle())

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.displayName)
                                        .font(.headline.bold())
                                        .foregroundStyle(H2Theme.primaryText)
                                    Text("@\(profile.username) • \(store.l(profile.role.rawValue))")
                                        .font(.caption)
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 4)

                            NavigationLink {
                                ChangePasswordView().environmentObject(store)
                            } label: {
                                Label(store.l(profile.passwordHash.isEmpty ? "Set a Password" : "Change Password"), systemImage: "key.fill")
                            }
                            NavigationLink {
                                ConnectedAccountsView().environmentObject(store)
                            } label: {
                                Label(store.l("Connected Accounts"), systemImage: "link")
                            }
                            NavigationLink {
                                ContactDetailsView().environmentObject(store)
                            } label: {
                                Label(store.l("Private Details"), systemImage: "person.text.rectangle")
                            }
                            Button(role: .destructive) {
                                gate.run(store.l("Erase everything"), store: store) { showingEraseAlert = true }
                            } label: {
                                Label(store.l("Erase Everything, Keep Account"), systemImage: "eraser.fill")
                            }
                        }

                        TextField("Display Name", text: $editableName)
                        TextField("Email", text: $editableEmail)
                            .h2EmailKeyboard()

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label("Currency", systemImage: "dollarsign.circle.fill")
                                    .foregroundStyle(H2Theme.primaryText)
                                Spacer()
                                Button {
                                    showingCurrencyPicker = true
                                } label: {
                                    HStack(spacing: 5) {
                                        Text("\(selectedCurrency.flagEmoji) \(selectedCurrency.rawValue)")
                                            .font(.subheadline.bold())
                                        Image(systemName: "chevron.right")
                                            .font(.caption2.bold())
                                    }
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                }
                                .buttonStyle(.plain)
                                .disabled(store.isActiveProfileSynced)
                            }

                            H2PinnedCurrencyBar(
                                selection: $selectedCurrency,
                                accent: store.activeAccent,
                                onOpenAllCurrencies: { showingCurrencyPicker = true }
                            )
                            .disabled(store.isActiveProfileSynced)
                            if store.isActiveProfileSynced {
                                Text(store.l("The currency can't change while this budget syncs."))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }

                            H2CADComparisonStrip(selectedCurrency: selectedCurrency, accent: store.activeAccent) {
                                statusBanner = "Live CAD FX rates refreshed (1 CAD = \(SupportedCurrency.formattedExchangeRate(from: .cad, to: .usd)) • \(SupportedCurrency.formattedExchangeRate(from: .cad, to: .omr)))."
                            }

                            Text("\(selectedCurrency.displayName) • Auto-converts balances & budgets (\(SupportedCurrency.fxRateSourceLabel))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)

                        Picker("Theme Accent", selection: $selectedAccent) {
                            ForEach(H2ThemeAccent.allCases) { accent in
                                Text(accent.rawValue).tag(accent)
                            }
                        }

                        Stepper("Cycle Start Day: \(cycleStartDay)", value: $cycleStartDay, in: 1...28)

                        Button {
                            store.updateActiveProfileSettings(
                                displayName: editableName,
                                email: editableEmail,
                                currency: selectedCurrency,
                                themeAccent: selectedAccent,
                                cycleStartDay: cycleStartDay
                            )
                            statusBanner = "Profile settings saved."
                        } label: {
                            Label(store.l("Save Profile Preferences"), systemImage: "checkmark.seal.fill")
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }

                        Button(role: .destructive) {
                            dismiss()
                            store.signOut()
                        } label: {
                            Label(store.l("Switch Account / Sign Out"), systemImage: "rectangle.portrait.and.arrow.right")
                        }

                        if store.canDeleteActiveProfile {
                            Button(role: .destructive) {
                                gate.run(store.l("Delete this account"), store: store) { showingDeleteAccountAlert = true }
                            } label: {
                                Label(store.l("Delete Account"), systemImage: "person.crop.circle.badge.minus")
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    if CloudConfiguration.isAvailable {
                        Section {
                            Button {
                                showingCloudAccount = true
                            } label: {
                                Label(store.l("Connect to BUDget Cloud"), systemImage: "cloud.fill")
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            .sheet(isPresented: $showingCloudAccount) {
                                if let id = store.activeProfile?.id, let account = CloudAccount(profileID: id) {
                                    CloudAccountView(account: account)
                                        .environmentObject(store)
                                        .preferredColorScheme(store.preferredColorScheme)
                                        .environment(\.locale, store.activeAppLocale)
                                        .environment(\.layoutDirection, store.activeLayoutDirection)
                                }
                            }
                        } footer: {
                            Text(store.l("Optional. Your profile keeps working on this device without it."))
                        }
                        .listRowBackground(H2Theme.obsidianSurface)
                    }

                    // MARK: - Alerts, Location & Live Pulse
                    Section("Alerts, GPS & Live Pulse") {
                        Toggle(isOn: $store.autoLocationTagEnabled) {
                            Label(store.l("Auto-Tag GPS on Purchases"), systemImage: "location.fill")
                        }
                        .tint(store.activeAccent.primary)

                        if !locationService.isAuthorized {
                            Button {
                                if locationService.authorizationStatus == .denied || locationService.authorizationStatus == .restricted {
                                    statusBanner = "Location is disabled in iPhone Settings. Enable When In Use access to tag purchases."
                                } else {
                                    locationService.requestPermissionIfNeeded()
                                    statusBanner = "Location permission requested for Spending Map."
                                }
                            } label: {
                                Label(
                                    (locationService.authorizationStatus == .denied || locationService.authorizationStatus == .restricted)
                                        ? "Location Disabled in Settings"
                                        : "Grant Location Permission",
                                    systemImage: "location.circle"
                                )
                                .foregroundStyle(store.activeAccent.highlight)
                            }
                        }

                        Toggle(isOn: Binding(
                            get: { store.billNotificationsEnabled },
                            set: { enabled in
                                Task {
                                    if enabled {
                                        let granted = await NotificationAndSecurityService.requestNotificationPermission()
                                        store.billNotificationsEnabled = granted
                                        if granted {
                                            await NotificationAndSecurityService.scheduleBillReminders(for: store.monthlyBills)
                                            statusBanner = "Bill reminders scheduled 1 day before each due date."
                                        } else {
                                            statusBanner = "Enable Notifications in System Settings for alerts."
                                        }
                                    } else {
                                        store.billNotificationsEnabled = false
                                        await NotificationAndSecurityService.clearBillReminders()
                                    }
                                }
                            }
                        )) {
                            Label(store.l("Bill Due Reminders"), systemImage: "bell.badge.fill")
                        }
                        .tint(store.activeAccent.primary)

                        FriendlyRemindersSettings()

                        #if os(iOS)
                        HStack {
                            Label("Dynamic Island Live Pulse", systemImage: store.isLiveActivityActive ? "waveform.circle.fill" : "platter.filled.top.iphone")
                            Spacer()
                            Button(store.isLiveActivityActive ? "Stop" : "Start") {
                                if store.isLiveActivityActive {
                                    store.stopLiveActivity()
                                } else {
                                    store.startLiveActivity()
                                }
                                statusBanner = store.liveActivityBannerMessage
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.isLiveActivityActive ? .red : store.activeAccent.primary)
                        }
                        #endif

                        NavigationLink {
                            QuickLogButtonsView().environmentObject(store)
                        } label: {
                            Label(store.l("Quick Buttons & Live Pulse"), systemImage: "hand.tap.fill")
                        }

                        Button {
                            showingTipsSheet = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "lightbulb.max.fill")
                                    .foregroundStyle(.yellow)
                                Text("Quick Tips & Apple Pay Setup")
                                    .foregroundStyle(H2Theme.primaryText)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    // MARK: - Storage, Backups & About (Collapsible)
                    Section(store.l("Advanced Tools, Storage & Info")) {
                        DisclosureGroup {
                            HStack {
                                Label("On-Device SQLite Accounts", systemImage: "cylinder.split.1x2.fill")
                                Spacer()
                                Text("\(store.profiles.count)")
                                    .foregroundStyle(store.activeAccent.highlight)
                            }

                            Text(syncService.syncStatusText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)

                            Button("Refresh Widgets & Live Activity") {
                                store.syncExternalSurfaces()
                                statusBanner = "Updated Home Screen & Lock Screen widget snapshot."
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.activeAccent.primary)
                        } label: {
                            Label(store.l("Local Storage & Widgets"), systemImage: "internaldrive.fill")
                        }

                        DisclosureGroup {
                            if csvShareURL == nil {
                                Button {
                                    gate.run(store.l("Export your data"), store: store) { prepareExportFiles() }
                                } label: {
                                    Label(store.l("Prepare Export"), systemImage: "lock.open.fill")
                                }
                            }

                            if let csvURL = csvShareURL {
                                ShareLink(item: csvURL) {
                                    Label("Share CSV Ledger (\(store.transactions.count) rows)", systemImage: "tablecells")
                                }
                            }

                            if let jsonURL = jsonShareURL {
                                ShareLink(item: jsonURL) {
                                    Label("Share Full JSON Backup", systemImage: "doc.badge.gearshape")
                                }
                            }

                            Button {
                                showingImporter = true
                            } label: {
                                Label("Restore From JSON Backup", systemImage: "arrow.down.doc")
                            }
                        } label: {
                            Label("Export & Restore Backups", systemImage: "arrow.up.doc.fill")
                        }

                        DisclosureGroup {
                            Button {
                                store.resetAllBillsPaidStatus()
                                statusBanner = "All bills and debts marked unpaid for the new month."
                            } label: {
                                Label("Start New Billing Month", systemImage: "calendar.badge.plus")
                            }

                            Button(role: .destructive) {
                                gate.run(store.l("Clear all transactions"), store: store) { showingClearAlert = true }
                            } label: {
                                Label("Clear All Transactions", systemImage: "trash")
                            }
                        } label: {
                            Label("Monthly Reset & Data Management", systemImage: "slider.horizontal.3")
                        }

                        DisclosureGroup {
                            ecosystemRow(icon: "rectangle.grid.2x2.fill", color: store.activeAccent.highlight, title: "Home & Lock Screen Widgets", detail: "Pin Safe-to-Spend, Bills & Goals on Home Screen or Lock Screen.")
                            if let linkURL = URL(string: "https://linktr.ee/elhisham") {
                                Link(destination: linkURL) {
                                    Label("Developed by Hisham (@elhisham)", systemImage: "link.circle.fill")
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                }
                            }
                        } label: {
                            Label("Widgets & About Developer", systemImage: "info.circle.fill")
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                .h2HideScrollBackground()
                .h2InteractiveKeyboardDismiss()
            }
            .navigationTitle(store.l("Command Center"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
            .identityGate(gate)
            .onDisappear(perform: discardExportFiles)
            .onAppear {
                if let p = store.activeProfile {
                    editableName = p.displayName
                    editableEmail = p.email
                    selectedCurrency = p.currency
                    selectedAccent = p.themeAccent
                    cycleStartDay = p.cycleStartDay
                }
                discardExportFiles()
                hasLoadedProfile = true
                Task {
                    await SupportedCurrency.refreshLiveRates()
                }
            }
            .onChange(of: selectedCurrency) { _, newCurrency in
                guard hasLoadedProfile, let previousCurrency = store.activeProfile?.currency, previousCurrency != newCurrency else { return }
                #if os(iOS)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                #endif
                let rate = SupportedCurrency.exchangeRate(from: previousCurrency, to: newCurrency)
                store.updateActiveProfileSettings(currency: newCurrency)
                discardExportFiles()
                let rateDecimals = newCurrency.minorUnitDecimals == 3 ? 3 : (rate < 0.1 ? 4 : 3)
                statusBanner = "Converted \(previousCurrency.rawValue) → \(newCurrency.flagEmoji) \(newCurrency.rawValue) (1 \(previousCurrency.rawValue) = \(String(format: "%.\(rateDecimals)f", rate)) \(newCurrency.rawValue))."
            }
            .onChange(of: selectedAccent) { _, newAccent in
                guard hasLoadedProfile, store.activeProfile?.themeAccent != newAccent else { return }
                store.updateActiveProfileSettings(themeAccent: newAccent)
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                guard case .success(let urls) = result,
                      let url = urls.first else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer {
                    if accessing { url.stopAccessingSecurityScopedResource() }
                }
                guard let data = try? Data(contentsOf: url) else {
                    statusBanner = "Could not read the backup file."
                    return
                }
                if EncryptedBackupEnvelope.isEncrypted(data) {
                    encryptedBackupPassword = ""
                    pendingEncryptedBackup = data
                } else if case .success = store.importBackupFile(data, password: nil) {
                    statusBanner = "Backup restored successfully!"
                    discardExportFiles()
                } else {
                    statusBanner = "Could not import backup JSON file."
                }
            }
            .alert(
                "Encrypted Backup",
                isPresented: Binding(
                    get: { pendingEncryptedBackup != nil },
                    set: { if !$0 { pendingEncryptedBackup = nil } }
                )
            ) {
                SecureField("Backup password", text: $encryptedBackupPassword)
                Button("Cancel", role: .cancel) { pendingEncryptedBackup = nil }
                Button("Decrypt & Import") {
                    guard let data = pendingEncryptedBackup else { return }
                    switch store.importBackupFile(data, password: encryptedBackupPassword) {
                    case .success:
                        statusBanner = "Encrypted backup restored successfully!"
                        discardExportFiles()
                    case .failure(let error):
                        statusBanner = error.localizedDescription
                    }
                    encryptedBackupPassword = ""
                    pendingEncryptedBackup = nil
                }
            } message: {
                Text("Enter the password you chose when you exported this backup.")
            }
            .alert(store.l("Erase everything?"), isPresented: $showingEraseAlert) {
                Button(store.l("Cancel"), role: .cancel) {}
                Button(store.l("Erase This Account"), role: .destructive) {
                    store.eraseEverythingKeepingAccount()
                    finishErasing()
                }
                Button(store.l(store.linkedAccounts.count > 1 ? "Erase All Connected Accounts & Vault" : "Erase This Account & Vault"), role: .destructive) {
                    store.eraseAllConnectedAccounts()
                    do {
                        try SecureVaultStore.shared.eraseAll()
                        finishErasing()
                    } catch {
                        discardExportFiles()
                        statusBanner = store.l("Your accounts were erased, but the vault couldn't be. Try again.")
                    }
                }
            } message: {
                Text(store.l("Transactions, bills, income, debts, goals, wallet cards, bank connections, investments, friends and credit scores will be permanently erased. Your accounts and passwords stay."))
            }
            .alert("Clear All Transactions?", isPresented: $showingClearAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Delete All", role: .destructive) {
                    store.clearAllTransactions()
                    discardExportFiles()
                }
            } message: {
                Text("This permanently clears your logged transactions while keeping your categories, bills, and savings goals.")
            }
            .alert(store.l("Delete Account?"), isPresented: $showingDeleteAccountAlert) {
                Button(store.l("Cancel"), role: .cancel) {}
                Button(store.l(hasCloudAccount ? "Delete profile only" : "Delete Account"), role: .destructive) {
                    if let profile = store.activeProfile {
                        let deletingId = profile.id
                        dismiss()
                        store.deleteAccount(id: deletingId)
                    }
                }
                if hasCloudAccount, let profile = store.activeProfile {
                    Button(store.l("Delete cloud account too"), role: .destructive) {
                        cloudDeletion = CloudDeletionTarget(id: profile.id)
                    }
                }
            } message: {
                if let profile = store.activeProfile {
                    Text("Permanently delete \"\(profile.displayName)\" (@\(profile.username)) and all of its transactions, bills, debts, cards, and settings from this device and widgets? This cannot be undone.\(cloudAccountNote)")
                } else {
                    Text("Permanently delete this account and all of its data from this device and widgets?")
                }
            }
            .cloudAccountDeletion(for: $cloudDeletion) { id in
                dismiss()
                store.deleteAccount(id: id)
            }
            .sheet(isPresented: $showingPowerTools) {
                PowerToolsHubView()
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingTipsSheet) {
                H2TipsAndTricksSheet()
                    .environmentObject(store)
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(isPresented: $showingCurrencyPicker) {
                H2CurrencyPickerSheet(
                    selection: $selectedCurrency,
                    accent: store.activeAccent,
                    preferredScheme: store.preferredColorScheme
                )
            }
        }
    }

    private func ecosystemRow(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundStyle(H2Theme.primaryText)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private static var exportOptions: Data.WritingOptions {
        #if os(iOS)
        return [.atomic, .completeFileProtection]
        #else
        return .atomic
        #endif
    }

    private func finishErasing() {
        discardExportFiles()
        statusBanner = store.l("Everything was erased. You're ready for a fresh start.")
    }

    /// Exports are readable by anyone who gets them, so they're only kept while this screen is open.
    private func discardExportFiles() {
        for url in [csvShareURL, jsonShareURL].compactMap({ $0 }) { try? FileManager.default.removeItem(at: url) }
        csvShareURL = nil
        jsonShareURL = nil
    }

    private func prepareExportFiles() {
        let tempDir = FileManager.default.temporaryDirectory
        let csvURL = tempDir.appendingPathComponent("H2Finance_Ledger.csv")
        let csvText = store.exportTransactionsCSV()
        try? Data(csvText.utf8).write(to: csvURL, options: Self.exportOptions)
        csvShareURL = csvURL

        let jsonURL = tempDir.appendingPathComponent("H2Finance_Backup.json")
        if let jsonData = store.exportBackupJSON() {
            try? jsonData.write(to: jsonURL, options: Self.exportOptions)
            jsonShareURL = jsonURL
        }
    }
}
struct H2TipsAndTricksSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    private let tips: [(icon: String, color: Color, title: String, subtitle: String)] = [
        ("applelogo", Color(red: 0.753, green: 0.518, blue: 0.988), "Auto-Log Every Apple Pay Purchase", "In Shortcuts, create a Transaction automation: add Get Numbers from Input (Shortcut Input → Amount), URL Encode (Shortcut Input → Merchant), then Open URLs with budgetapp://add?amount=&title=&autolocate=1. Insert the \"Numbers\" variable after amount= and \"URL Encoded Text\" after title= — typed placeholders are never filled in. Full steps: Plan → Apple Pay Setup or Wallet."),
        ("lock.iphone", .purple, "Lock Screen, StandBy & Action Button", "Long-press your Lock Screen and add BUDget Circular, Rectangular, or Inline widgets to monitor Safe-to-Spend, Next Due Bill, Category Limits, and Savings Goals without unlocking."),
        ("person.2.circle.fill", .pink, "Family Sharing, Kid Mode & Bill Splits", "Go to Plan & Family -> Family & Splits to add a partner, roommate, or kid profile with a PIN and monthly allowance cap. Split dinner or utility bills and mark e-Transfers settled in one tap."),
        ("map.fill", .teal, "GPS Spending Map & No-Spend Streak", "Open Ledger & Map to see geotagged pins for every purchase. Switch to Calendar to view bill due dots and build your emerald No-Spend Day streak."),
        ("internaldrive.fill", .indigo, "Private On-Device Storage & Backups", "Your financial data is stored locally in SQLite on your device. Export a CSV ledger or JSON backup anytime in Command Center."),
        ("wand.and.stars", .orange, "Financial Buddy H² & Receipt Scanner", "Tap the sparkles button to chat with H² (your financial buddy), or inside Add Transaction (+) type plain English like 'Spent $18.40 at Chipotle' or scan a receipt photo to auto-fill everything.")
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("WELCOME TO BUDget & BUDDY H²")
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .foregroundStyle(store.activeAccent.highlight)
                                .kerning(1.2)
                            Text("Tips & Tricks for New Users")
                                .font(.system(.title2, design: .rounded, weight: .bold))
                                .foregroundStyle(H2Theme.primaryText)
                            Text("Get the most out of every feature built into your Obsidian Royal wealth workspace.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)

                        ForEach(tips, id: \.title) { tip in
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: tip.icon)
                                    .font(.title3.bold())
                                    .foregroundStyle(tip.color)
                                    .frame(width: 42, height: 42)
                                    .background(tip.color.opacity(0.16))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(tip.title)
                                        .font(.system(.headline, design: .rounded, weight: .bold))
                                        .foregroundStyle(H2Theme.primaryText)
                                    Text(tip.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Tips & Tricks")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

