import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = AppDataStore()

    @State private var selectedTab = 0
    @State private var showSplashScreen = true
    @State private var showingAddTransactionSheet = false
    @State private var isUnlocked = true

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if store.isSignedIn {
                mainAuthenticatedTabs
            } else if !showSplashScreen {
                AuthPortalView()
                    .environmentObject(store)
                    .transition(.opacity)
            } else {
                H2Theme.obsidianBlack.ignoresSafeArea()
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
        .onOpenURL { url in
            store.handleIncomingURL(url)
        }
        .sheet(item: $store.pendingIncomingTransaction) { tx in
            IncomingApplePaySheet(incomingTx: tx)
                .environmentObject(store)
        }
        .sheet(isPresented: $showingAddTransactionSheet) {
            AddTransactionView(selectedTab: $selectedTab, isPresentedAsSheet: true)
                .environmentObject(store)
        }
        .sheet(isPresented: $store.shouldOpenAICoach) {
            AICoachView()
                .environmentObject(store)
        }
        .sheet(isPresented: $store.shouldOpenSettings) {
            SettingsAndToolsView()
                .environmentObject(store)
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
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                store.syncPendingWidgetActions()
                consumePendingControlRoutes()
                store.pullRemoteSyncNow()
                if store.isBiometricLockEnabled && !isUnlocked {
                    Task {
                        isUnlocked = await NotificationAndSecurityService.authenticateUser()
                    }
                }
            case .background:
                if store.isBiometricLockEnabled {
                    isUnlocked = false
                }
            default:
                break
            }
        }
        .onAppear {
            if store.isBiometricLockEnabled {
                isUnlocked = false
                Task {
                    isUnlocked = await NotificationAndSecurityService.authenticateUser()
                }
            }
            consumePendingControlRoutes()
        }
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
            .tint(store.activeAccent.primary)
            .environmentObject(store)

            // Floating Royal Purple Liquid Glass Quick-Add Button
            if !showSplashScreen && isUnlocked {
                GlassEffectContainer {
                    Button {
                        showingAddTransactionSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 56, height: 56)
                    }
                    .glassEffect(.regular.tint(store.activeAccent.primary).interactive(), in: .circle)
                    .shadow(color: store.activeAccent.primary.opacity(0.45), radius: 14, x: 0, y: 6)
                }
                .padding(.trailing, 20)
                #if os(macOS)
                .padding(.bottom, 24)
                #else
                .padding(.bottom, 64)
                #endif
            }
        }
    }

    @TabContentBuilder<Int>
    private var tabContent: some TabContent<Int> {
        Tab("Dashboard", systemImage: "chart.pie.fill", value: 0) {
            DashboardView(selectedTab: $selectedTab) {
                showingAddTransactionSheet = true
            }
        }

        Tab("Plan & Family", systemImage: "person.2.circle.fill", value: 1) {
            BudgetPlanView()
        }

        Tab("Ledger & Map", systemImage: "map.fill", value: 2) {
            TransactionsLedgerView()
        }

        Tab("Wallet & Budgets", systemImage: "wallet.bifold.fill", value: 3) {
            WalletAndBudgetsHubView()
        }

        Tab("Wealth", systemImage: "sparkles.rectangle.stack.fill", value: 4) {
            InsightsWealthView()
        }
    }

    private var biometricLockOverlay: some View {
        ZStack {
            H2Theme.obsidianBackdrop(accent: store.activeAccent)

            Rectangle()
                .fill(.ultraThinMaterial)
                .opacity(0.6)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(store.activeAccent.highlight)

                Text("H² Finance Locked")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)

                Text("Authenticate with Face ID / Touch ID to unlock your obsidian vault.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                Button {
                    Task {
                        isUnlocked = await NotificationAndSecurityService.authenticateUser()
                    }
                } label: {
                    Label("Unlock H² Finance", systemImage: "faceid")
                        .font(.headline.bold())
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.glassProminent)
                .tint(store.activeAccent.primary)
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
    @State private var locationName: String = ""
    @State private var latitude: Double? = nil
    @State private var longitude: Double? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    Section {
                        VStack(alignment: .center, spacing: 10) {
                            Image(systemName: "applelogo")
                                .font(.system(size: 46))
                                .foregroundStyle(store.activeAccent.highlight)

                            Text("Apple Pay Transaction Detected")
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(.white)

                            Text(amount.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier))
                                .font(.system(size: 34, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section(header: Text("TRANSACTION DETAILS")) {
                        TextField("Merchant / Title", text: $title)
                        TextField("Location", text: $locationName)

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
                            let finalTx = AppTransaction(
                                title: title.isEmpty ? "Apple Pay Expense" : title,
                                amount: amount,
                                type: .expense,
                                categoryId: selectedCategoryId,
                                date: Date(),
                                locationName: locationName.isEmpty ? nil : locationName,
                                latitude: latitude,
                                longitude: longitude,
                                notes: "Logged via Apple Pay",
                                isRecurring: false,
                                paymentMethod: .applePay,
                                cardId: selectedCardId
                            )
                            store.addTransaction(finalTx)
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
                locationName = incomingTx.locationName ?? ""
                latitude = incomingTx.latitude
                longitude = incomingTx.longitude

                if store.autoLocationTagEnabled && latitude == nil {
                    Task {
                        if let place = await LocationService.shared.captureCurrentPlace() {
                            if locationName.isEmpty { locationName = place.name }
                            latitude = place.latitude
                            longitude = place.longitude
                        }
                    }
                }
            }
        }
    }
}
