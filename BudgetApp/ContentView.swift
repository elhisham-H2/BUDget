import SwiftUI
import os
#if canImport(CoreSpotlight) && os(iOS)
import CoreSpotlight
#endif

private let h2ContentAuthLogger = Logger(subsystem: "ca.sheridancollege.BudgetApp", category: "ContentAuth")

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    @StateObject private var store = AppDataStore()

    @State private var selectedTab = 0
    @AppStorage(AppIconChoice.key) private var buddyIcon = AppIconChoice.classic
    @AppStorage(BudCoinStyle.key) private var budCoinStyleRawStorage = BudCoinStyle.bronzeCoin.rawValue
    @State private var showSplashScreen = true
    @AppStorage(SimpleHomeView.enabledKey) private var usesSimpleView = false
    @AppStorage(WelcomeGuide.pendingKey) private var isGuidePending = false
    @State private var showingAddTransactionSheet = false
    @State private var showingVaultFromLink = false
    @State private var vaultLaunchItemId: UUID?
    @State private var pendingPowerTool: PowerTool?
    @State private var sharedInboxItems: [SharedImportPayload] = []
    @State private var isUnlocked = true
    @State private var isAuthenticatingBiometrics = false
    @State private var isAuthenticatingPasscode = false
    @State private var hasBiometricAttemptFailed = false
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
            routeOrQueueURL(url)
        }
        .sheet(item: $pendingPowerTool) { tool in
            PowerToolDestination(tool: tool)
                .h2Sheet(store)
        }
        .sheet(isPresented: $showingVaultFromLink) {
            CardVaultView(initialItemId: vaultLaunchItemId)
                .h2Sheet(store)
        }
        .task {
            NearbyCardService.shared.onOpenVaultItem = { id in
                guard !store.showsKidsView else { return }
                vaultLaunchItemId = id
                showingVaultFromLink = true
            }
            NearbyCardService.shared.onOpenDeepLink = { url in
                routeOrQueueURL(url)
            }
            if let buffered = NearbyCardService.shared.pendingNotificationURL {
                NearbyCardService.shared.pendingNotificationURL = nil
                routeOrQueueURL(buffered)
            }
            await NearbyCardService.shared.refresh()
        }
        .onChange(of: isReadyForQuickAction, initial: true) { _, ready in
            guard ready, let queued = store.pendingDeepLinkURL else { return }
            store.pendingDeepLinkURL = nil
            executeIncomingURL(queued)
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
        .sheet(item: $store.requestedTool) { PowerToolDestination(tool: $0).h2Sheet(store) }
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
        .sheet(isPresented: $store.shouldPresentShareImportReview) {
            ShareImportReviewSheet(items: $sharedInboxItems)
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
        }
        .sheet(isPresented: $store.shouldOpenSpotlightSearch) {
            UniversalSpotlightSearchView()
                .h2Sheet(store)
        }
        .sheet(isPresented: $store.shouldOpenWrapped) {
            BudgetWrappedView()
                .h2Sheet(store)
        }
        .sheet(isPresented: $store.shouldOpenCashFlowRunway) {
            CashFlowRunwaySheet()
                .h2Sheet(store)
        }
        .sheet(isPresented: Binding(
            get: { store.checkoutAssistantPlace != nil },
            set: { if !$0 { store.checkoutAssistantPlace = nil } }
        )) {
            let place = store.checkoutAssistantPlace?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            AtTheRegisterCheckoutView(initialPlaceName: place.isEmpty ? nil : place)
                .h2Sheet(store)
        }
        .onChange(of: store.shouldPresentShareImportReview) { _, open in
            if open {
                sharedInboxItems = ShareExtensionBridge.loadAll()
            }
        }
        #if canImport(CoreSpotlight) && os(iOS)
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard !store.showsKidsView else { return }
            let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String
            if let url = SpotlightIndexer.resolvedURL(from: id) {
                routeOrQueueURL(url)
            }
        }
        #endif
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
        .task(id: buddyIcon) {
            let resolved = SeasonLook.outfit(buddyIcon)
            SharedBuddy.save(resolved.buddy, hasLightFace: resolved == .white)
            BudgetSharedBridge.setBuddyOutfitRaw(resolved.rawValue)
            store.syncExternalSurfaces()
        }
        .onChange(of: budCoinStyleRawStorage) { _, newStyle in
            guard !newStyle.isEmpty, BudgetSharedBridge.budCoinStyleRaw() != newStyle else { return }
            BudgetSharedBridge.setBudCoinStyle(newStyle)
            NSUbiquitousKeyValueStore.default.set(newStyle, forKey: BudgetSharedConstants.budCoinStyleKey)
            NSUbiquitousKeyValueStore.default.synchronize()
            store.syncExternalSurfaces()
            store.broadcastCrossDeviceSync()
        }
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
                refreshShareInboxAndSpotlight()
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
            || store.pendingIncomingTransaction != nil || store.shouldOpenAICoach || store.requestedTool != nil
            || store.shouldOpenSettings || store.shouldOpenSpotlightSearch || store.shouldOpenWrapped
            || store.shouldOpenCashFlowRunway || store.checkoutAssistantPlace != nil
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
            .onChange(of: selectedTab) { _, _ in
                H2Haptic.selection()
            }

            if !store.showsKidsView {
                Group {
                    Button("") {
                        H2Haptic.tap()
                        store.shouldOpenSpotlightSearch = true
                    }
                    .keyboardShortcut("k", modifiers: .command)

                    Button("") {
                        H2Haptic.cardPop()
                        showingAddTransactionSheet = true
                    }
                    .keyboardShortcut("n", modifiers: .command)

                    Button("") {
                        H2Haptic.selection()
                        selectedTab = 2
                    }
                    .keyboardShortcut("f", modifiers: .command)

                    Button("") { selectedTab = 0 }.keyboardShortcut("1", modifiers: .command)
                    Button("") { selectedTab = 1 }.keyboardShortcut("2", modifiers: .command)
                    Button("") { selectedTab = 2 }.keyboardShortcut("3", modifiers: .command)
                    Button("") { selectedTab = 3 }.keyboardShortcut("4", modifiers: .command)
                    Button("") { selectedTab = 4 }.keyboardShortcut("5", modifiers: .command)
                }
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)
            }

            BuddyPeek()
                .environmentObject(store)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(.bottom, 58)

            // Floating Quick-Add Button (hidden on Home where Log Entry is already prominent)
            if !showSplashScreen && isUnlocked && selectedTab != 0 {
                GlassEffectContainer {
                    Button {
                        H2Haptic.cardPop()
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
        let biometryName = NotificationAndSecurityService.biometryDisplayName()
        return ZStack {
            H2Theme.obsidianBackdrop(accent: store.activeAccent)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    Spacer(minLength: 24)
                    BuddySceneView(place: .night, picture: Image(SeasonLook.outfit(.current).buddy), globe: H2Theme.globe(.night), ground: .clear, hasLightFace: SeasonLook.outfit(.current) == .white, isInteractive: true)
                        .frame(width: AppPIN.isSet ? 160 : 240)
                    Text(store.l("Locked."))
                        .font(.system(size: AppPIN.isSet ? 40 : 56, weight: .heavy, design: .rounded))
                        .tracking(-1.6)
                        .foregroundStyle(H2Theme.primaryText)

                    if AppPIN.isSet {
                        PINUnlockView(
                            onUnlock: {
                                biometricErrorMessage = nil
                                hasBiometricAttemptFailed = false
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
                        VStack(spacing: 10) {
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
                                    Text(hasBiometricAttemptFailed
                                         ? store.l("Try \(biometryName) Again")
                                         : store.l("Use \(biometryName)"))
                                }
                                .font(.headline.bold())
                                .frame(maxWidth: 300)
                                .padding(.horizontal, 24)
                                .padding(.vertical, 12)
                            }
                            .buttonStyle(.glassProminent)
                            .tint(store.activeAccent.primary)
                            .disabled(isAuthenticatingBiometrics || isAuthenticatingPasscode)

                            if NotificationAndSecurityService.hasDevicePasscode {
                                Button {
                                    attemptPasscodeUnlock()
                                } label: {
                                    HStack(spacing: 8) {
                                        if isAuthenticatingPasscode {
                                            ProgressView()
                                                .tint(store.activeAccent.inkHighlight)
                                        } else {
                                            Image(systemName: "key.fill")
                                        }
                                        Text(store.l("Open with iPhone Passcode"))
                                    }
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: 300)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 11)
                                    .foregroundStyle(hasBiometricAttemptFailed ? H2Theme.primaryText : store.activeAccent.inkHighlight)
                                    .background(
                                        hasBiometricAttemptFailed
                                            ? H2Theme.obsidianElevated
                                            : store.activeAccent.primary.opacity(0.14),
                                        in: Capsule()
                                    )
                                    .overlay(
                                        Capsule().stroke(
                                            store.activeAccent.inkHighlight.opacity(hasBiometricAttemptFailed ? 0.55 : 0.25),
                                            lineWidth: 1
                                        )
                                    )
                                }
                                .buttonStyle(.plain)
                                .disabled(isAuthenticatingBiometrics || isAuthenticatingPasscode)
                            }
                        }
                    } else if (hasBiometricAttemptFailed || biometricErrorMessage != nil), NotificationAndSecurityService.hasDevicePasscode {
                        HStack(spacing: 10) {
                            Button {
                                attemptBiometricUnlock(isRequested: true)
                            } label: {
                                Label(store.l("Try \(biometryName) Again"), systemImage: NotificationAndSecurityService.biometrySystemImage())
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(store.activeAccent.primary.opacity(0.2), in: Capsule())
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            .buttonStyle(.plain)
                            .disabled(isAuthenticatingBiometrics || isAuthenticatingPasscode)

                            Button {
                                attemptPasscodeUnlock()
                            } label: {
                                Label(store.l("Open with iPhone Passcode"), systemImage: "key.fill")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(H2Theme.obsidianElevated, in: Capsule())
                                    .foregroundStyle(H2Theme.primaryText)
                            }
                            .buttonStyle(.plain)
                            .disabled(isAuthenticatingBiometrics || isAuthenticatingPasscode)
                        }
                        .padding(.horizontal, 16)
                    }

                    Button {
                        biometricErrorMessage = nil
                        hasBiometricAttemptFailed = false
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
                    Spacer(minLength: 24)
                }
                .frame(maxWidth: 460)
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// With a PIN set, Face ID & the passcode are only used when asked for.
    private func attemptBiometricUnlock(isRequested: Bool = false) {
        guard isRequested || !AppPIN.isSet else { return }
        h2ContentAuthLogger.notice("attemptBiometricUnlock called isAuthenticating=\(isAuthenticatingBiometrics) isSignedIn=\(store.isSignedIn) isUnlocked=\(isUnlocked)")
        guard !isAuthenticatingBiometrics, !isAuthenticatingPasscode else { return }
        isAuthenticatingBiometrics = true
        biometricErrorMessage = nil
        Task {
            let outcome = await NotificationAndSecurityService.authenticateDetailed(reason: "Unlock BUDget")
            isAuthenticatingBiometrics = false
            h2ContentAuthLogger.notice("attemptBiometricUnlock result succeeded=\(outcome.succeeded) msg=\(outcome.failureMessage ?? "nil", privacy: .private)")
            if outcome.succeeded {
                H2Haptic.success()
                biometricErrorMessage = nil
                hasBiometricAttemptFailed = false
                isUnlocked = true
            } else if outcome.needsInteractiveRetry {
                // No prompt was shown, so this is not a user-facing failure. Prompt again on the next activation.
                biometricErrorMessage = nil
                hasBiometricAttemptFailed = false
                isUnlocked = false
                shouldAutoPromptOnForeground = true
            } else {
                H2Haptic.failure()
                hasBiometricAttemptFailed = true
                biometricErrorMessage = outcome.failureMessage
                isUnlocked = false
            }
        }
    }

    private func attemptPasscodeUnlock() {
        guard !isAuthenticatingPasscode, !isAuthenticatingBiometrics else { return }
        isAuthenticatingPasscode = true
        biometricErrorMessage = nil
        Task {
            let outcome = await NotificationAndSecurityService.authenticateWithDevicePasscode(reason: "Unlock BUDget")
            isAuthenticatingPasscode = false
            if outcome.succeeded {
                H2Haptic.success()
                biometricErrorMessage = nil
                hasBiometricAttemptFailed = false
                isUnlocked = true
            } else {
                H2Haptic.failure()
                hasBiometricAttemptFailed = true
                biometricErrorMessage = outcome.failureMessage
                isUnlocked = false
            }
        }
    }

    private func routeOrQueueURL(_ url: URL) {
        guard !store.showsKidsView else { return }
        if isReadyForQuickAction {
            executeIncomingURL(url)
        } else {
            store.pendingDeepLinkURL = url
        }
    }

    private func executeIncomingURL(_ url: URL) {
        guard !store.showsKidsView else { return }
        if url.host == "tool", let tool = PowerTool(rawValue: url.lastPathComponent) {
            pendingPowerTool = tool
        } else if url.host == "healthcard" {
            SecureVaultStore.shared.loadOpenItems()
            vaultLaunchItemId = SecureVaultStore.shared.healthCard?.id
            showingVaultFromLink = true
        } else if url.host == "vault" {
            vaultLaunchItemId = UUID(uuidString: url.lastPathComponent)
            showingVaultFromLink = true
        } else {
            store.handleIncomingURL(url)
        }
    }

    private func consumePendingControlRoutes() {
        let allowFullApp = !store.showsKidsView
        let shared = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        if let route = shared.string(forKey: "h2_widget_requested_route") {
            shared.removeObject(forKey: "h2_widget_requested_route")
            if route == "add" {
                showingAddTransactionSheet = true
            } else if route == "coach" {
                if allowFullApp { store.shouldOpenAICoach = true }
            } else if route == "settings" {
                if allowFullApp { store.shouldOpenSettings = true }
            } else if route == "search" {
                if allowFullApp { store.shouldOpenSpotlightSearch = true }
            } else if route == "wrapped" {
                if allowFullApp { store.shouldOpenWrapped = true }
            } else if route == "runway" {
                if allowFullApp { store.shouldOpenCashFlowRunway = true }
            } else if route == "checkout" {
                if allowFullApp { store.checkoutAssistantPlace = "" }
            } else if route.hasPrefix("tab:") {
                let slug = String(route.dropFirst(4)).lowercased()
                if slug == "add" {
                    showingAddTransactionSheet = true
                } else if allowFullApp {
                    switch slug {
                    case "dashboard": selectedTab = 0
                    case "plan", "family", "business": selectedTab = 1
                    case "ledger", "map": selectedTab = 2
                    case "cards", "wallet":
                        selectedTab = 3
                        store.requestedWalletSection = 0
                    case "passes", "points":
                        selectedTab = 3
                        store.requestedWalletSection = 1
                    case "budgets":
                        selectedTab = 3
                        store.requestedWalletSection = 2
                    case "insights", "wealth": selectedTab = 4
                    default: break
                    }
                }
            } else if route.hasPrefix("tool:") {
                let slug = String(route.dropFirst(5))
                if let tool = PowerTool(rawValue: slug), allowFullApp || !tool.isRestrictedHidden {
                    pendingPowerTool = tool
                }
            }
        }

        if UserDefaults.standard.bool(forKey: "h2_pending_open_add_transaction") {
            UserDefaults.standard.removeObject(forKey: "h2_pending_open_add_transaction")
            showingAddTransactionSheet = true
        }

        if UserDefaults.standard.object(forKey: "h2_pending_deep_tab") != nil {
            let tab = UserDefaults.standard.integer(forKey: "h2_pending_deep_tab")
            UserDefaults.standard.removeObject(forKey: "h2_pending_deep_tab")
            if allowFullApp {
                selectedTab = min(max(tab, 0), 4)
            }
        }

        if UserDefaults.standard.bool(forKey: "h2_pending_open_ai_coach") {
            UserDefaults.standard.removeObject(forKey: "h2_pending_open_ai_coach")
            if allowFullApp {
                store.shouldOpenAICoach = true
            }
        }

        if UserDefaults.standard.bool(forKey: "h2_pending_open_search") {
            UserDefaults.standard.removeObject(forKey: "h2_pending_open_search")
            if allowFullApp {
                store.shouldOpenSpotlightSearch = true
            }
        }

        if UserDefaults.standard.bool(forKey: "h2_pending_open_wrapped") {
            UserDefaults.standard.removeObject(forKey: "h2_pending_open_wrapped")
            if allowFullApp {
                store.shouldOpenWrapped = true
            }
        }

        if UserDefaults.standard.bool(forKey: "h2_pending_open_checkout") {
            UserDefaults.standard.removeObject(forKey: "h2_pending_open_checkout")
            if allowFullApp {
                store.checkoutAssistantPlace = ""
            }
        }

        if UserDefaults.standard.bool(forKey: "h2_pending_open_runway") {
            UserDefaults.standard.removeObject(forKey: "h2_pending_open_runway")
            if allowFullApp {
                store.shouldOpenCashFlowRunway = true
            }
        }

        // Siri / Shortcuts: start a night-out budget, then show it.
        let pendingOutingBudget = UserDefaults.standard.double(forKey: "h2_pending_outing_budget")
        if pendingOutingBudget > 0 {
            UserDefaults.standard.removeObject(forKey: "h2_pending_outing_budget")
            let title = UserDefaults.standard.string(forKey: "h2_pending_outing_title") ?? "Night Out"
            UserDefaults.standard.removeObject(forKey: "h2_pending_outing_title")
            if allowFullApp {
                store.startOuting(title: title, budget: pendingOutingBudget)
            }
        }

        // Siri / Shortcuts: open a Power Tool (vault, subscriptions, friends…).
        if let raw = UserDefaults.standard.string(forKey: "h2_pending_power_tool"), let tool = PowerTool(rawValue: raw) {
            UserDefaults.standard.removeObject(forKey: "h2_pending_power_tool")
            if allowFullApp || !tool.isRestrictedHidden {
                pendingPowerTool = tool
            }
        }
    }

    private func refreshShareInboxAndSpotlight() {
        SpotlightIndexer.reindex(store: store)
        guard store.isSignedIn, !store.showsKidsView else { return }
        let queued = ShareExtensionBridge.loadAll()
        if !queued.isEmpty {
            sharedInboxItems = queued
            store.shouldPresentShareImportReview = true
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
// MARK: - Share Extension Inbox Review Sheet

private struct ShareImportReviewSheet: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @Binding var items: [SharedImportPayload]

    @State private var statusBanner: String? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(spacing: 14) {
                        if let statusBanner {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                                Text(statusBanner)
                                    .font(.caption.bold())
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.green.opacity(0.15), in: .rect(cornerRadius: 12))
                        }

                        if items.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "tray.fill")
                                    .font(.largeTitle)
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                Text(store.l("Share Inbox Empty"))
                                    .h2Heading()
                                Text(store.l("Share receipts, CSV/OFX/PDF statements, or notes from any iOS app into BUDget."))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(24)
                            .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
                        } else {
                            ForEach(items) { item in
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        Label(item.title, systemImage: icon(for: item.kind))
                                            .font(.headline.bold())
                                        Spacer()
                                        Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }

                                    if let fileName = item.fileName {
                                        Text(fileName)
                                            .font(.caption.bold())
                                            .foregroundStyle(store.activeAccent.inkHighlight)
                                    }
                                    if let url = item.urlString {
                                        Text(url)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    if let text = item.text, !text.isEmpty {
                                        Text(text)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(3)
                                    }

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 8) {
                                            if item.storedRelativePath != nil {
                                                Button(store.l("Save Receipt")) {
                                                    Task { await saveAsReceipt(item) }
                                                }
                                                .buttonStyle(.borderedProminent)
                                                .tint(store.activeAccent.primary)

                                                Button(store.l("Import Statement")) {
                                                    importAsStatement(item)
                                                }
                                                .buttonStyle(.bordered)

                                                if (item.fileName ?? "").lowercased().hasSuffix(".pdf") {
                                                    Button(store.l("PDF Locker")) {
                                                        saveToDocLocker(item)
                                                    }
                                                    .buttonStyle(.bordered)
                                                }

                                                Button(store.l("Import Passwords / 2FA / Wi-Fi")) {
                                                    Task { await importAsPasswordsOr2FA(item) }
                                                }
                                                .buttonStyle(.bordered)
                                            }

                                            Button(store.l("Save Note")) {
                                                saveAsNote(item)
                                            }
                                            .buttonStyle(.bordered)

                                            if let text = item.text, !text.isEmpty {
                                                let lowerText = text.lowercased()
                                                if lowerText.contains("otpauth") || lowerText.contains("wifi:") || lowerText.contains("ssid") || text.contains(",") || text.contains("{") {
                                                    Button(store.l("Import 2FA / Wi-Fi / Logins")) {
                                                        Task { await importAsPasswordsOr2FA(item) }
                                                    }
                                                    .buttonStyle(.bordered)
                                                }
                                                Button(store.l("Log Expense")) {
                                                    Task { await logAsExpense(item, text: text) }
                                                }
                                                .buttonStyle(.bordered)
                                            }

                                            Button(store.l("Discard"), role: .destructive) {
                                                removeItem(item)
                                            }
                                            .buttonStyle(.bordered)
                                        }
                                        .font(.caption.bold())
                                    }
                                }
                                .padding(14)
                                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Shared to BUDget"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Done")) {
                        store.shouldPresentShareImportReview = false
                        dismiss()
                    }
                }
            }
        }
    }

    private func icon(for kind: SharedImportKind) -> String {
        switch kind {
        case .receiptImage: return "doc.text.image.fill"
        case .statementFile: return "building.columns.fill"
        case .pdfDocument: return "doc.richtext.fill"
        case .textNote: return "note.text"
        case .urlLink: return "link"
        }
    }

    private func removeItem(_ item: SharedImportPayload) {
        ShareExtensionBridge.remove(id: item.id)
        items.removeAll { $0.id == item.id }
    }

    private func saveAsReceipt(_ item: SharedImportPayload) async {
        let data = ShareExtensionBridge.loadData(for: item)
        var ocrText = item.text ?? ""
        if ocrText.isEmpty, let data {
            ocrText = (await ReceiptLineParser.recognizeText(from: data)) ?? ""
        }
        let draft = await FinanceIntelligenceService.parseReceiptText(ocrText, categories: store.categories)
        var receipt = KeptReceipt(
            store: draft.title.isEmpty ? item.title : draft.title,
            item: item.fileName ?? "",
            date: Date(),
            amount: max(0, draft.amount)
        )
        let parsedLines = ReceiptLineParser.parseLines(from: ocrText)
        if !parsedLines.items.isEmpty {
            let defaultCat = store.categories.first?.id
            receipt.lineItems = parsedLines.items.map { item in
                var copy = item
                if copy.categoryId == nil { copy.categoryId = defaultCat }
                return copy
            }
        }
        if receipt.amount <= 0, let totalGuess = parsedLines.totalGuess {
            receipt.amount = totalGuess
        }
        if receipt.returnBy == nil {
            receipt.returnBy = parsedLines.returnByGuess
        }
        if let data {
            try? ReceiptPhotos.save(data, for: receipt.id)
            receipt.hasPhoto = true
        }
        store.growth.keptReceipts.insert(receipt, at: 0)
        statusBanner = "\(store.l("Saved receipt")): \(receipt.store)"
        removeItem(item)
        H2Haptic.success()
    }

    private func importAsStatement(_ item: SharedImportPayload) {
        guard let data = ShareExtensionBridge.loadData(for: item) else {
            statusBanner = store.l("No attached file found for statement import.")
            return
        }
        let name = item.fileName ?? "\(item.title).csv"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? data.write(to: tempURL, options: .atomic)
        let result = store.importBankStatement(url: tempURL)
        try? FileManager.default.removeItem(at: tempURL)
        statusBanner = result.message
        removeItem(item)
        H2Haptic.success()
    }

    private func saveToDocLocker(_ item: SharedImportPayload) {
        guard let data = ShareExtensionBridge.loadData(for: item) else { return }
        _ = try? EncryptedDocLocker.shared.saveDocument(title: item.title, category: .other, pdfData: data)
        statusBanner = store.l("Saved encrypted PDF to Document Locker.")
        removeItem(item)
        H2Haptic.success()
    }

    private func saveAsNote(_ item: SharedImportPayload) {
        let body = [item.text, item.urlString].compactMap { $0 }.joined(separator: "\n\n")
        NotesStudioStore.shared.upsert(NoteEntry(title: item.title, body: body, folder: .personal))
        statusBanner = store.l("Saved note to Notes Studio.")
        removeItem(item)
        H2Haptic.success()
    }

    private func logAsExpense(_ item: SharedImportPayload, text: String) async {
        let draft = await FinanceIntelligenceService.parseNaturalLanguageTransaction(text, categories: store.categories)
        let cat = store.categories.first { $0.name.localizedCaseInsensitiveContains(draft.categoryHint) } ?? store.categories.first
        let tx = store.applyingMerchantRules(to: AppTransaction(
            title: draft.title.isEmpty ? item.title : draft.title,
            amount: max(0.01, draft.amount),
            type: draft.isIncome ? .income : .expense,
            categoryId: cat?.id ?? UUID(),
            date: Date(),
            notes: text,
            paymentMethod: .applePay
        ))
        store.addTransactionApplyingRuleSplits(tx)
        statusBanner = "\(store.l("Logged")): \(tx.title)"
        removeItem(item)
        H2Haptic.success()
    }

    private func importAsPasswordsOr2FA(_ item: SharedImportPayload) async {
        var payloadText = item.text ?? ""
        if let urlStr = item.urlString, urlStr.lowercased().hasPrefix("otpauth") {
            payloadText = urlStr
        } else if let data = ShareExtensionBridge.loadData(for: item) {
            if item.kind == .receiptImage, let detected = await VaultBarcodeService.detectBarcode(in: data) {
                payloadText = detected.value
            } else if let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
                payloadText = text
            }
        }
        let cleaned = payloadText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            statusBanner = store.l("No passwords, 2FA codes, or Wi-Fi networks detected in this shared item.")
            return
        }
        let preview = PasswordVaultStore.shared.previewImport(cleaned)
        guard preview.parsedTotal > 0 else {
            statusBanner = store.l("No Apple Passwords CSV, Wi-Fi QR, or 2FA secrets found in shared item.")
            return
        }
        let vault = PasswordVaultStore.shared
        vault.switchProfile(store.activeProfileId)
        if !vault.isUnlocked {
            let unlocked = await vault.unlock(profileId: store.activeProfileId)
            guard unlocked else { return }
        }
        let summary = vault.importUniversalDetailed(cleaned)
        statusBanner = "\(store.l("Imported")) \(summary.added) (\(summary.withTOTPCount) 2FA, \(summary.wifiCount) Wi-Fi) — \(store.l("temporary share copy wiped"))"
        removeItem(item)
        H2Haptic.success()
    }
}

