import CoreLocation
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
    /// While the budget syncs its own currency is fixed, so this one is only for seeing amounts converted.
    @State private var comparedCurrency: SupportedCurrency = .usd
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
    @State private var showingPINSetup = false
    @AppStorage(SimpleHomeView.enabledKey) private var usesSimpleView = false
    @AppStorage(H2Haptic.enabledDefaultsKey) private var hapticsEnabled = true
    @AppStorage(H2Haptic.strengthDefaultsKey) private var hapticsStrengthRaw = H2Haptic.StrengthLevel.crisp.rawValue
    @State private var showingPlans = false
    @State private var legal: LegalDocument?
    @State private var hasPIN = AppPIN.isSet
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
    @State private var showingFeedbackSheet = false
    @State private var group = Group.look
    private enum Group: String, CaseIterable { case look = "Look", safety = "Safety", you = "You", alerts = "Alerts", data = "Data", help = "Help" }
    @StateObject private var gate = IdentityGate()

    static var versionText: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "") · Beta \(info?["CFBundleVersion"] as? String ?? "")"
    }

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
                        HStack(alignment: .bottom, spacing: 8) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(store.activeProfile?.displayName ?? "BUDget")
                                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                                    .tracking(-1.2)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.6)
                                    .foregroundStyle(H2Theme.primaryText)
                                Text("BUDget \(Self.versionText)")
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.bottom, 14)
                            Spacer(minLength: 0)
                            LivingBuddy(picture: Image(SeasonLook.outfit(.current).buddy), hasLightFace: SeasonLook.outfit(.current) == .white, growth: store.buddyStage, interactive: true)
                                .frame(height: 136)
                        }
                        .listRowInsets(EdgeInsets(top: 0, leading: 6, bottom: 0, trailing: 6))
                        .listRowBackground(Color.clear)
                    }

                    Section {
                        Button {
                            showingPowerTools = true
                        } label: {
                            Label(store.l("Tools"), systemImage: "bolt.circle.fill")
                                .font(.system(.body, design: .rounded, weight: .bold))
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        Button {
                            showingFeedbackSheet = true
                        } label: {
                            Label(store.l("Feedback & @h2.buddy"), systemImage: "paperplane.circle.fill")
                                .font(.system(.body, design: .rounded, weight: .bold))
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    PillPicker(selection: $group, options: Group.allCases.map { ($0, store.l($0.rawValue)) })
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)

                    if group == .look {
                    Section { BringDataButton() }
                    SeasonSection()
                    LookSection(accent: $selectedAccent)
                        .listRowBackground(H2Theme.obsidianSurface)

                    // MARK: - Quick Preferences (Appearance, Language & Workspace)
                    Section(store.l("Look")) {
                        Picker(store.l("Theme Mode"), selection: $store.appearanceMode) {
                            ForEach(AppAppearanceMode.allCases) { mode in
                                Label(store.l(mode.rawValue), systemImage: mode.iconName).tag(mode)
                            }
                        }

                        if store.appearanceMode == .auto {
                            Text(store.l("Follows iPhone Light/Dark automatically"))
                                .font(.caption)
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

                        Toggle(isOn: $usesSimpleView) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.l("Simple View"))
                                    Text(store.l("Bigger text and a few big buttons. It can read your numbers aloud.")).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "textformat.size.larger")
                            }
                        }
                        .tint(store.activeAccent.primary)

                        if !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode {
                            NavigationLink {
                                WorkspaceModulesSettingsView()
                            } label: {
                                Label(store.l("Workspace Modules"), systemImage: "square.grid.3x1.below.line.grid.1x2")
                            }
                        }

                        Toggle(isOn: $hapticsEnabled) {
                            Label(store.l("Tactile Haptics"), systemImage: "iphone.radiowaves.left.and.right")
                        }
                        .tint(store.activeAccent.primary)
                        .onChange(of: hapticsEnabled) { _, on in
                            if on { H2Haptic.doubleTap() }
                        }

                        if hapticsEnabled {
                            Picker(store.l("Haptic Strength"), selection: $hapticsStrengthRaw) {
                                ForEach(H2Haptic.StrengthLevel.allCases) { level in
                                    Text(store.l(level.rawValue)).tag(level.rawValue)
                                }
                            }
                            .onChange(of: hapticsStrengthRaw) { _, _ in
                                H2Haptic.cardPop()
                            }
                        }

                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                    .onChange(of: store.appearanceMode) { _, _ in H2Haptic.selection() }
                    .onChange(of: store.appLanguage) { _, _ in H2Haptic.selection() }
                    .onChange(of: selectedAccent) { _, _ in H2Haptic.selection() }
                    }

                    if group == .safety {
                    Section(store.l("Safety")) {
                        Toggle(isOn: $store.isPrivacyMode) {
                            Label(store.l("Privacy Mode (Hide Amounts)"), systemImage: "eye.slash.fill")
                        }
                        .tint(store.activeAccent.primary)

                        Picker(selection: Binding(get: { appLock }, set: changeAppLock)) {
                            Text(store.l("Off")).tag(AppLockChoice.off)
                            Text(store.l("Face ID or Touch ID")).tag(AppLockChoice.biometrics)
                            Text(store.l("PIN / Pattern / Passphrase")).tag(AppLockChoice.pin)
                        } label: {
                            Label(store.l("App Lock"), systemImage: "lock.fill")
                        }
                        .onAppear { hasPIN = AppPIN.isSet }
                        if appLock == .pin {
                            Button {
                                gate.run(store.l("Change App Lock"), store: store) { showingPINSetup = true }
                            } label: {
                                let label = AppPIN.mode == .pin ? "Change \(AppPIN.pinLength)-digit PIN / Pattern / Passphrase" : "Change \(AppPIN.mode.rawValue)"
                                Label(store.l(label), systemImage: AppPIN.mode.icon)
                            }
                        }

                        NavigationLink {
                            SecurityCenterView().environmentObject(store)
                        } label: {
                            Label(store.l("Security Center & Recovery"), systemImage: "lock.shield.fill")
                        }
                        NavigationLink {
                            PasswordVaultView().environmentObject(store)
                        } label: {
                            Label(store.l("Password Vault"), systemImage: "key.viewfinder")
                        }
                        NavigationLink {
                            VPNShieldView().environmentObject(store)
                        } label: {
                            Label(store.l("VPN & Encrypted DNS Shield"), systemImage: "network.badge.shield.half.filled")
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    }

                    if group == .you {
                    // MARK: - Active Account & Personalization
                    Section(store.l("Your account")) {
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
                                // People who already connected accounts can always see & disconnect them.
                                if store.linkedAccounts.count > 1 {
                                    ConnectedAccountsView().environmentObject(store)
                                } else {
                                    PlanGate(feature: .connectedAccounts) { ConnectedAccountsView() }.environmentObject(store)
                                }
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

                        if !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode {
                            Picker(
                                store.l("Workspace Mode"),
                                selection: Binding(
                                    get: { store.workspaceMode },
                                    set: { store.setWorkspaceMode($0) }
                                )
                            ) {
                                ForEach(WorkspaceMode.allCases) { mode in
                                    Label(store.l(mode.rawValue), systemImage: mode.iconName)
                                        .tag(mode)
                                }
                            }
                        }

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
                            }

                            H2PinnedCurrencyBar(
                                selection: store.isActiveProfileSynced ? $comparedCurrency : $selectedCurrency,
                                accent: store.activeAccent,
                                onOpenAllCurrencies: { showingCurrencyPicker = true }
                            )
                            if store.isActiveProfileSynced {
                                CurrencyConverter(from: selectedCurrency, to: comparedCurrency)
                                Text(store.l("Your budget keeps its own currency while it syncs. Pick another one to see amounts converted."))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }

                            H2CADComparisonStrip(selectedCurrency: store.isActiveProfileSynced ? comparedCurrency : selectedCurrency, accent: store.activeAccent) {
                                statusBanner = "Live CAD FX rates refreshed (1 CAD = \(SupportedCurrency.formattedExchangeRate(from: .cad, to: .usd)) • \(SupportedCurrency.formattedExchangeRate(from: .cad, to: .omr)))."
                            }

                            if !store.isActiveProfileSynced {
                                Text("\(selectedCurrency.displayName) • Auto-converts balances & budgets (\(SupportedCurrency.fxRateSourceLabel))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)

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

                    Section {
                        NavigationLink { CloudBackupView().environmentObject(store) } label: { Label(store.l("iCloud Backup"), systemImage: "lock.icloud.fill") }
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
                                    // Someone already using the cloud can always get in, to leave or delete it.
                                    SwiftUI.Group {
                                        if store.cloudLinks[id] != nil || CloudAccount.hasSession(profileID: id) {
                                            CloudAccountView(account: account)
                                        } else {
                                            PlanGate(feature: .cloud) { CloudAccountView(account: account) }
                                        }
                                    }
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
                    }

                    if group == .alerts {
                    // MARK: - Alerts, Location & Live Pulse
                    Section(store.l("Alerts")) {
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
                                .foregroundStyle(store.activeAccent.inkHighlight)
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

                        NavigationLink { CalendarSettingsView().environmentObject(store) } label: { Label(store.l("Calendar"), systemImage: "calendar") }
                        NavigationLink { FaithSettingsView().environmentObject(store) } label: { Label(store.l("Budget with your faith"), systemImage: "hands.sparkles.fill") }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                    }

                    if group == .help {
                    // MARK: - Storage, Backups & About (Collapsible)
                    Section(store.l("Help")) {
                        Button { showingFeedbackSheet = true } label: {
                            Label(store.l("Send Feedback & @h2.buddy"), systemImage: "paperplane.circle.fill")
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        Link(destination: H2FeedbackSupport.instagramDMURL) {
                            Label(store.l("DM @h2.buddy on Instagram"), systemImage: "bubble.left.and.bubble.right.fill")
                        }
                        Button { showingPlans = true } label: { Label(store.l("Plans"), systemImage: "crown.fill") }
                        Button { showingTipsSheet = true } label: { Label(store.l("Tips & How-To"), systemImage: "lightbulb.max.fill") }
                        Button {
                            UserDefaults.standard.set(true, forKey: WelcomeGuide.pendingKey)
                            store.requestedTabIndex = 0
                            dismiss()
                        } label: { Label(store.l("Show Me Around Again"), systemImage: "hand.point.up.left.fill") }
                        if let support = LegalDocument.support {
                            Link(destination: support) { Label(store.l("Get Help"), systemImage: "questionmark.bubble.fill") }
                        }
                        Button { legal = .terms } label: { Label(store.l("Terms & Conditions"), systemImage: "doc.text.fill") }
                        Button { legal = .privacy } label: { Label(store.l("Privacy Policy"), systemImage: "hand.raised.fill") }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                    }

                    if group == .data {
                    Section(store.l("Data")) {
                        DisclosureGroup {
                            HStack {
                                Label("On-Device SQLite Accounts", systemImage: "cylinder.split.1x2.fill")
                                Spacer()
                                Text("\(store.profiles.count)")
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }

                            Text(syncService.syncStatusText)
                                .font(.caption)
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

                            NavigationLink {
                                BackupAndTaxHubView()
                                    .environmentObject(store)
                            } label: {
                                Label(store.l("Scheduled Snapshots & Tax ZIP"), systemImage: "archivebox.fill")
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
                            ecosystemRow(icon: "rectangle.grid.2x2.fill", color: store.activeAccent.inkHighlight, title: "Home & Lock Screen Widgets", detail: "Pin Safe-to-Spend, Bills & Goals on Home Screen or Lock Screen.")
                            Button {
                                showingFeedbackSheet = true
                            } label: {
                                Label(store.l("Send Feedback & @h2.buddy"), systemImage: "paperplane.circle.fill")
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            Link(destination: H2FeedbackSupport.instagramDMURL) {
                                Label(store.l("DM @h2.buddy on Instagram"), systemImage: "bubble.left.and.bubble.right.fill")
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            if let linkURL = URL(string: "https://linktr.ee/elhisham") {
                                Link(destination: linkURL) {
                                    Label(store.l("Developed by Hisham (@h2.buddy)"), systemImage: "link.circle.fill")
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                }
                            }
                        } label: {
                            Label("Widgets & About Developer", systemImage: "info.circle.fill")
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                    }

                    Section {
                        LabeledContent(store.l("Version"), value: Self.versionText)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                .h2HideScrollBackground()
                .h2InteractiveKeyboardDismiss()
                .h2BubbleForm()
                .h2ReadableWidth(860)
            }
            .navigationTitle(store.l("Settings"))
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
            .sheet(isPresented: $showingPlans) { PlansView().h2Sheet(store) }
            .sheet(item: $legal) { LegalView(document: $0).h2Sheet(store) }
            .sheet(isPresented: $showingPINSetup) {
                PINSetupSheet {
                    hasPIN = true
                    store.setBiometricLock(true)
                }
                .environmentObject(store)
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
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingFeedbackSheet) {
                FeedbackCenterSheet()
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingTipsSheet) {
                HowToView()
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingCurrencyPicker) {
                H2CurrencyPickerSheet(
                    selection: store.isActiveProfileSynced ? $comparedCurrency : $selectedCurrency,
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
                Text(H2L10n.t(title))
                    .font(.subheadline.bold())
                    .foregroundStyle(H2Theme.primaryText)
                Text(H2L10n.t(detail))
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

    private enum AppLockChoice { case off, biometrics, pin }

    private var appLock: AppLockChoice {
        guard store.isBiometricLockEnabled else { return .off }
        return hasPIN ? .pin : .biometrics
    }

    private func changeAppLock(to choice: AppLockChoice) {
        guard choice != appLock else { return }
        gate.run(store.l(choice == .off ? "Turn off the app lock" : "Turn on the app lock"), store: store) {
            if choice == .pin {
                // The lock comes on once the PIN has been saved.
                showingPINSetup = true
                return
            }
            AppPIN.remove()
            hasPIN = false
            store.setBiometricLock(choice == .biometrics)
        }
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

/// Money left, money after debt & any amount typed in, shown in another currency.
struct CurrencyConverter: View {
    @EnvironmentObject private var store: AppDataStore
    let from: SupportedCurrency
    let to: SupportedCurrency
    @State private var typed = "100"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            line(store.l(store.cards.isEmpty ? "Net this month" : "Money left"), store.moneyLeft)
            if !store.cards.isEmpty { line(store.l("After debt"), store.moneyAfterDebt) }
            HStack {
                TextField("100", text: $typed).h2DecimalKeyboard().frame(maxWidth: 90)
                Text(from.rawValue).foregroundStyle(.secondary)
                Spacer()
                Text("= " + show(HalalMath.amount(typed) ?? 0)).fontWeight(.bold)
            }
        }
        .font(.subheadline)
        .padding(12)
        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 12))
    }

    private func show(_ amount: Double) -> String {
        from.convert(amount, to: to).formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: "en_CA@currency=\(to.rawValue)")
    }

    private func line(_ title: String, _ amount: Double) -> some View {
        HStack { Text(title).foregroundStyle(.secondary); Spacer(); Text(show(amount)).fontWeight(.bold) }
    }
}
