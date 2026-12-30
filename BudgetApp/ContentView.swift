import SwiftUI
import os

private let h2ContentAuthLogger = Logger(subsystem: "ca.sheridancollege.BudgetApp", category: "ContentAuth")

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    @StateObject private var store = AppDataStore()

    @State private var selectedTab = 0
    @AppStorage(AppIconChoice.key) private var buddyIcon = AppIconChoice.classic
    @State private var showSplashScreen = true
    @AppStorage(SimpleHomeView.enabledKey) private var usesSimpleView = false
    @AppStorage(WelcomeGuide.pendingKey) private var isGuidePending = false
    @State private var showingAddTransactionSheet = false
    @State private var showingVaultFromLink = false
    @State private var vaultLaunchItemId: UUID?
    @State private var pendingPowerTool: PowerTool?
    @State private var isUnlocked = true
    @State private var isAuthenticatingBiometrics = false
    @State private var biometricErrorMessage: String? = nil
    @State private var shouldAutoPromptOnForeground = false
    @State private var lastBackgroundedAt: Date?
    @AppStorage(H2SecurityPreferences.privacyShieldKey) private var hidesInAppSwitcher = true
    @AppStorage(H2SecurityPreferences.relockGraceKey) private var relockGraceSeconds = 0

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if store.isSignedIn, store.showsKidsView {
                KidsHomeView().environmentObject(store)
            } else if store.isSignedIn, usesSimpleView {
                SimpleHomeView().environmentObject(store)
            } else if store.isSignedIn {
                mainAuthenticatedTabs
            } else if !showSplashScreen {
                AuthPortalView()
                    .environmentObject(store)
                    .transition(.opacity)
            } else {
                H2Theme.obsidianBlack.ignoresSafeArea()
            }

            if isGuidePending, isReadyForQuickAction, selectedTab == 0, !store.showsKidsView, !usesSimpleView {
                WelcomeGuide(selectedTab: $selectedTab) { withAnimation { isGuidePending = false } }
                    .environmentObject(store)
                    .transition(.opacity)
                    .zIndex(80)
            }

            // Biometric Lock Overlay
            if store.isSignedIn && store.isBiometricLockEnabled && !isUnlocked && !showSplashScreen {
                biometricLockOverlay
                    .zIndex(90)
            }

            // Splash Screen overlay
            if showSplashScreen {
                SplashScreenView(isPresented: $showSplashScreen)
                    .transition(.opacity)
                    .zIndex(100)
            }
        }
        .h2Look(store)
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
        .onOpenURL { url in
            // Links can't open the full app from a child's screen.
            guard !store.showsKidsView else { return }
            if url.host == "tool", let tool = PowerTool(rawValue: url.lastPathComponent) {
                pendingPowerTool = tool
            } else if url.host == "vault" {
                vaultLaunchItemId = UUID(uuidString: url.lastPathComponent)
                showingVaultFromLink = true
            } else {
                store.handleIncomingURL(url)
            }
        }
        .sheet(item: $pendingPowerTool) { tool in
            PowerToolDestination(tool: tool)
        }
        .sheet(isPresented: $showingVaultFromLink) {
            CardVaultView(initialItemId: vaultLaunchItemId)
                .environmentObject(store)
        }
        .task {
            NearbyCardService.shared.onOpenVaultItem = { id in
                guard !store.showsKidsView else { return }
                vaultLaunchItemId = id
                showingVaultFromLink = true
            }
            await NearbyCardService.shared.refresh()
        }
        .alert(
            "Nothing Was Logged",
            isPresented: Binding(
                get: { store.deepLinkErrorMessage != nil },
                set: { if !$0 { store.deepLinkErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { store.deepLinkErrorMessage = nil }
        } message: {
            Text(store.deepLinkErrorMessage ?? "")
        }
        .sheet(item: $store.pendingIncomingTransaction) { tx in
            IncomingApplePaySheet(incomingTx: tx)
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
        }
        .sheet(isPresented: $showingAddTransactionSheet) {
            AddTransactionView(selectedTab: $selectedTab, isPresentedAsSheet: true)
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
        }
        .sheet(item: $store.requestedTool) { PowerToolDestination(tool: $0).environmentObject(store) }
        .sheet(isPresented: $store.shouldOpenAICoach) {
            PlanGate(feature: .coach) { AICoachView() }
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
        }
        .sheet(isPresented: $store.shouldOpenSettings) {
            SettingsAndToolsView()
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
        }
        .modifier(QuickActionPresenter(store: store, selectedTab: $selectedTab, isReady: isReadyForQuickAction))
        .task { PlanStore.shared.start() }
        .task(id: store.activeProfileId) { ListKeeper.shared.open(store.activeProfileId)
            BuddyMemory.shared.use(store.activeProfileId)
            BusinessKeeper.shared.open(store.activeProfileId)
            OwnStart.fill(store.activeProfileId, store)
        }
        #if os(iOS)
        .task { await SeasonLook.matchIcon() }
        #endif
        .task(id: buddyIcon) { SharedBuddy.save(SeasonLook.outfit(buddyIcon).buddy, hasLightFace: SeasonLook.outfit(buddyIcon) == .white) }
        .task(id: "\(store.activeProfileId?.uuidString ?? "")\(scenePhase == .active)") {
            guard scenePhase == .active else { return }
            await MoneyTools.refreshTrialAlerts(for: store)
            await CarMath.refreshReminders(for: store)
            await ReceiptAlerts.refresh(for: store)
            await PrayerReminders.refresh(language: store.appLanguage)
            PrayerAlarms.scheduleTopUp()
            await FaithReminders.refresh(language: store.appLanguage)
            await CalendarSync.refresh(for: store)
        }
        .onChange(of: store.requestedTabIndex) { _, newTab in
            guard let newTab else { return }
            selectedTab = min(max(newTab, 0), 4)
            store.requestedTabIndex = nil
        }
        .onChange(of: store.shouldOpenAddTransaction) { _, openAdd in
            if openAdd {
                showingAddTransactionSheet = true
                store.shouldOpenAddTransaction = false
            }
        }
        .onChange(of: showSplashScreen) { _, showing in
            // If the scene is not active yet, stay armed: the scenePhase handler prompts once it is.
            if !showing, scenePhase == .active, store.isSignedIn, store.isBiometricLockEnabled, !isUnlocked, shouldAutoPromptOnForeground {
                shouldAutoPromptOnForeground = false
                attemptBiometricUnlock()
            }
        }
        #if canImport(FirebaseFirestore)
        .task { CloudSyncController.shared.attach(store) }
        #endif
        .onChange(of: store.isSignedIn) { _, signedIn in
            biometricErrorMessage = nil
            shouldAutoPromptOnForeground = false
            isUnlocked = true
            if signedIn {
                isAuthenticatingBiometrics = false
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // Cover balances before iOS takes the App Switcher snapshot (also covers open sheets).
            PrivacyShieldController.shared.setVisible(phase != .active && hidesInAppSwitcher && store.isSignedIn)
            switch phase {
            case .active:
                // Short trips away (within the chosen grace period) don't re-trigger Face ID.
                if let lastBackgroundedAt, store.isBiometricLockEnabled, !isUnlocked,
                   Date().timeIntervalSince(lastBackgroundedAt) < Double(relockGraceSeconds) {
                    isUnlocked = true
                    shouldAutoPromptOnForeground = false
                }
                lastBackgroundedAt = nil
                store.syncPendingWidgetActions()
                consumePendingControlRoutes()
                store.pullRemoteSyncNow()
                Task { await store.refreshBankFeedsIfDue() }
                Task { await FriendlyReminders.refresh(for: store) }
                #if canImport(FirebaseFirestore)
                CloudSyncController.shared.refresh()
                #endif
                if store.isSignedIn, store.isBiometricLockEnabled, !isUnlocked, !showSplashScreen, shouldAutoPromptOnForeground {
                    shouldAutoPromptOnForeground = false
                    attemptBiometricUnlock()
                }
            case .background:
                Task { await CloudBackup.saveIfDue(store) }
                isAuthenticatingBiometrics = false
                if isUnlocked { lastBackgroundedAt = Date() }
                if store.isSignedIn && store.isBiometricLockEnabled {
                    isUnlocked = false
                    biometricErrorMessage = nil
                    shouldAutoPromptOnForeground = true
                }
            default:
                break
            }
        }
        .onAppear {
            if store.isSignedIn && store.isBiometricLockEnabled {
                isUnlocked = false
                shouldAutoPromptOnForeground = true
            } else {
                isUnlocked = true
                shouldAutoPromptOnForeground = false
            }
            consumePendingControlRoutes()
        }
    }

    /// Home Screen shortcuts wait for sign-in, Face ID & any sheet that's already open.
    private var isReadyForQuickAction: Bool {
        let sheetIsOpen = showingAddTransactionSheet || showingVaultFromLink || pendingPowerTool != nil
            || store.pendingIncomingTransaction != nil || store.shouldOpenAICoach || store.requestedTool != nil || store.shouldOpenSettings
        return store.isSignedIn && !store.showsKidsView && isUnlocked && !showSplashScreen && !sheetIsOpen
    }

    @ViewBuilder
    private var mainAuthenticatedTabs: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                #if os(iOS)
                TabView(selection: $selectedTab) {
                    tabContent
                }
                .tabViewStyle(.sidebarAdaptable)
                .tabBarMinimizeBehavior(.onScrollDown)
                #elseif os(macOS)
                TabView(selection: $selectedTab) {
                    tabContent
                }
                .tabViewStyle(.sidebarAdaptable)
                #else
                TabView(selection: $selectedTab) {
                    tabContent
                }
                #endif
            }
            .tint(store.activeAccent.isPlain ? store.activeAccent.inkHighlight : store.activeAccent.primary)
            .environmentObject(store)

            BuddyPeek()
                .environmentObject(store)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(.bottom, 58)
                .allowsHitTesting(false)

            // Floating Quick-Add Button (hidden on Home where Log Entry is already prominent)
            if !showSplashScreen && isUnlocked && selectedTab != 0 {
                GlassEffectContainer {
                    Button {
                        showingAddTransactionSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 54, height: 54)
                    }
                    .glassEffect(.regular.tint(store.activeAccent.primary).interactive(), in: .circle)
                    .shadow(color: store.activeAccent.primary.opacity(0.42), radius: 12, x: 0, y: 5)
                }
                .padding(.trailing, 20)
                #if os(iOS)
                .padding(.bottom, horizontalSizeClass == .compact ? 60 : 66)
                #else
                .padding(.bottom, 24)
                #endif
            }
        }
    }

    @ViewBuilder
    private func tabLabel(_ title: String, systemImage: String) -> some View {
        Label(H2L10n.t(title), systemImage: systemImage)
    }

    @TabContentBuilder<Int>
    private var tabContent: some TabContent<Int> {
        Tab(value: 0) {
            DashboardView(selectedTab: $selectedTab) {
                showingAddTransactionSheet = true
            }
        } label: {
            tabLabel(store.l("Home"), systemImage: "house.fill")
        }

        Tab(value: 1) {
            BudgetPlanView()
        } label: {
            tabLabel(store.l("Plan"), systemImage: store.isBusinessWorkspace ? "building.2.crop.circle.fill" : "calendar.badge.checkmark")
        }

        Tab(value: 2) {
            TransactionsLedgerView()
        } label: {
            tabLabel(store.l("Activity"), systemImage: "list.bullet.rectangle.fill")
        }

        Tab(value: 3) {
            WalletAndBudgetsHubView()
        } label: {
            tabLabel(store.l("Wallet"), systemImage: "wallet.bifold.fill")
        }

        Tab(value: 4) {
            InsightsWealthView()
        } label: {
            tabLabel(store.l("Invest"), systemImage: "leaf.fill")
        }
    }

    private var biometricLockOverlay: some View {
        ZStack {
            H2Theme.obsidianBackdrop(accent: store.activeAccent)

            VStack(spacing: 18) {
                BuddySceneView(place: .night, picture: Image(SeasonLook.outfit(.current).buddy), globe: H2Theme.globe(.night), ground: .clear, hasLightFace: SeasonLook.outfit(.current) == .white)
                    .frame(width: AppPIN.isSet ? 170 : 280)
                Text(store.l("Locked."))
                    .font(.system(size: AppPIN.isSet ? 40 : 60, weight: .heavy, design: .rounded))
                    .tracking(-1.6)
                    .foregroundStyle(H2Theme.primaryText)

                if AppPIN.isSet {
                    PINUnlockView(
                        onUnlock: {
                            biometricErrorMessage = nil
                            isUnlocked = true
                        },
                        onForgot: { attemptBiometricUnlock(isRequested: true) }
                    )
                    .environmentObject(store)
                } else {
                    Text(store.l("Only you can open it"))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }

                if let biometricErrorMessage {
                    Text(biometricErrorMessage)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }

                if !AppPIN.isSet {
                    Button {
                        attemptBiometricUnlock(isRequested: true)
                    } label: {
                        HStack(spacing: 8) {
                            if isAuthenticatingBiometrics {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Image(systemName: NotificationAndSecurityService.biometrySystemImage())
                            }
                            Text(store.l("Use \(NotificationAndSecurityService.biometryDisplayName())"))
                        }
                        .font(.headline.bold())
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(store.activeAccent.primary)
                    .disabled(isAuthenticatingBiometrics)
                }

                Button {
                    biometricErrorMessage = nil
                    shouldAutoPromptOnForeground = false
                    isUnlocked = true
                    store.signOut()
                } label: {
                    Text(store.l("Switch Account"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)

                // Reachable while BUDget is locked, for anyone helping in an emergency.
                HealthCardButton()
                    .environmentObject(store)
                    .frame(maxWidth: 360)
                    .padding(.horizontal, 24)
            }
        }
    }

    /// With a PIN set, Face ID & the passcode are only used when asked for.
    private func attemptBiometricUnlock(isRequested: Bool = false) {
        guard isRequested || !AppPIN.isSet else { return }
        h2ContentAuthLogger.notice("attemptBiometricUnlock called isAuthenticating=\(isAuthenticatingBiometrics) isSignedIn=\(store.isSignedIn) isUnlocked=\(isUnlocked)")
        guard !isAuthenticatingBiometrics else { return }
        isAuthenticatingBiometrics = true
        biometricErrorMessage = nil
        Task {
            let outcome = await NotificationAndSecurityService.authenticateDetailed(reason: "Unlock BUDget")
            isAuthenticatingBiometrics = false
            h2ContentAuthLogger.notice("attemptBiometricUnlock result succeeded=\(outcome.succeeded) msg=\(outcome.failureMessage ?? "nil", privacy: .private)")
            if outcome.succeeded {
                biometricErrorMessage = nil
                isUnlocked = true
            } else if outcome.needsInteractiveRetry {
                // No prompt was shown, so this is not a user-facing failure. Prompt again on the next activation.
                biometricErrorMessage = nil
                isUnlocked = false
                shouldAutoPromptOnForeground = true
            } else {
                biometricErrorMessage = outcome.failureMessage
                isUnlocked = false
            }
        }
    }

    private func consumePendingControlRoutes() {
        let shared = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        if let route = shared.string(forKey: "h2_widget_requested_route") {
            shared.removeObject(forKey: "h2_widget_requested_route")
            if route == "add" {
                showingAddTransactionSheet = true
            }
        }

        if UserDefaults.standard.bool(forKey: "h2_pending_open_add_transaction") {
            UserDefaults.standard.removeObject(forKey: "h2_pending_open_add_transaction")
            showingAddTransactionSheet = true
        }

        if UserDefaults.standard.object(forKey: "h2_pending_deep_tab") != nil {
            let tab = UserDefaults.standard.integer(forKey: "h2_pending_deep_tab")
            UserDefaults.standard.removeObject(forKey: "h2_pending_deep_tab")
            selectedTab = min(max(tab, 0), 4)
        }

        if UserDefaults.standard.bool(forKey: "h2_pending_open_ai_coach") {
            UserDefaults.standard.removeObject(forKey: "h2_pending_open_ai_coach")
            store.shouldOpenAICoach = true
        }

        // Siri / Shortcuts: start a night-out budget, then show it.
        let pendingOutingBudget = UserDefaults.standard.double(forKey: "h2_pending_outing_budget")
        if pendingOutingBudget > 0 {
            UserDefaults.standard.removeObject(forKey: "h2_pending_outing_budget")
            let title = UserDefaults.standard.string(forKey: "h2_pending_outing_title") ?? "Night Out"
            UserDefaults.standard.removeObject(forKey: "h2_pending_outing_title")
            store.startOuting(title: title, budget: pendingOutingBudget)
        }

        // Siri / Shortcuts: open a Power Tool (vault, subscriptions, friends…).
        if let raw = UserDefaults.standard.string(forKey: "h2_pending_power_tool"), let tool = PowerTool(rawValue: raw) {
            UserDefaults.standard.removeObject(forKey: "h2_pending_power_tool")
            pendingPowerTool = tool
        }
    }
}

// MARK: - Incoming Apple Pay Prompt Sheet

struct IncomingApplePaySheet: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: AppDataStore

    let incomingTx: AppTransaction
    @State private var title: String = ""
    @State private var amount: Double = 0.0
    @State private var selectedCategoryId: UUID = UUID()
    @State private var selectedCardId: UUID? = nil
    @State private var place = PlaceSelection()

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    Section {
                        VStack(alignment: .center, spacing: 10) {
                            Image(systemName: "applelogo")
                                .font(.system(size: 46))
                                .foregroundStyle(store.activeAccent.inkHighlight)

                            Text("Apple Pay Transaction Detected")
                                .h2Heading()

                            Text(amount.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier))
                                .font(.system(size: 34, weight: .heavy, design: .rounded))
                                .foregroundStyle(H2Theme.primaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section(header: Text("TRANSACTION DETAILS")) {
                        TextField("Merchant / Title", text: $title)
                        PlacePickerField(place: $place, placeholder: "Location")

                        Picker("Category", selection: $selectedCategoryId) {
                            ForEach(store.categories) { cat in
                                HStack {
                                    Image(systemName: cat.iconName)
                                        .foregroundStyle(cat.color)
                                    Text(cat.name)
                                }
                                .tag(cat.id)
                            }
                        }

                        if !store.cards.isEmpty {
                            Picker("Wallet Card", selection: $selectedCardId) {
                                Text("Unlinked").tag(UUID?.none)
                                ForEach(store.cards) { card in
                                    Text("\(card.nickname) (••\(card.last4))").tag(UUID?.some(card.id))
                                }
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section {
                        Button {
                            guard amount > 0 else { return }
                            let finalTx = AppTransaction(
                                title: title.isEmpty ? "Apple Pay Expense" : title,
                                amount: amount,
                                type: .expense,
                                categoryId: selectedCategoryId,
                                date: Date(),
                                locationName: place.storedName,
                                latitude: place.latitude,
                                longitude: place.longitude,
                                notes: "Logged via Apple Pay",
                                isRecurring: false,
                                paymentMethod: .applePay,
                                cardId: selectedCardId
                            )
                            // Merchant rules can auto-split Apple Pay purchases with family or friends.
                            store.addTransactionApplyingRuleSplits(finalTx)
                            store.pendingIncomingTransaction = nil
                            dismiss()
                        } label: {
                            HStack {
                                Spacer()
                                Text("Confirm & Add to Ledger")
                                    .font(.system(.body, design: .rounded, weight: .bold))
                                Spacer()
                            }
                        }
                        .foregroundStyle(.white)
                        .listRowBackground(store.activeAccent.primary)
                        .disabled(amount <= 0)
                    }
                }
                .h2HideScrollBackground()
            }
            .navigationTitle("Apple Pay Log")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Discard") {
                        store.pendingIncomingTransaction = nil
                        dismiss()
                    }
                }
            }
            .onAppear {
                title = incomingTx.title
                amount = incomingTx.amount
                selectedCategoryId = incomingTx.categoryId
                selectedCardId = incomingTx.cardId
                place = PlaceSelection(name: incomingTx.locationName ?? "", latitude: incomingTx.latitude, longitude: incomingTx.longitude)

                // Only auto-tag an empty place, and never overwrite one you picked while it was locating.
                if store.autoLocationTagEnabled && place.isEmpty {
                    Task {
                        if let current = await LocationService.shared.captureCurrentPlace(), place.isEmpty {
                            place = PlaceSelection(name: current.name, latitude: current.latitude, longitude: current.longitude)
                        }
                    }
                }
            }
        }
    }
}
