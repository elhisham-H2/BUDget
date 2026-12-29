import SwiftUI
import Charts

struct DashboardView: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.openURL) private var openURL
    @Binding var selectedTab: Int
    var onRequestAddTransaction: () -> Void = {}

    @State private var showingResetAlert = false
    @State private var showingAddCategorySheet = false
    @State private var showingAICoach = false
    @State private var showingSettings = false
    @State private var showingAccountSwitcher = false
    @State private var showLivePulseHUD = false
    @State private var showMoreInsights = false
    @State private var transactionToEdit: AppTransaction? = nil

    private var activeUnpaidBills: [MonthlyBill] {
        store.upcomingUnpaidBills.filter { $0.netAmount > 0 }
    }

    @State private var daysUntilBirthday: Int?
    @AppStorage(PrayerReminders.qiblaKey) private var showsQibla = false
    @State private var showingQibla = false
    @AppStorage(Faith.islamic.key) private var islamic = false

    private func updateBirthday() {
        daysUntilBirthday = store.activeProfileId
            .flatMap { ContactDetails.load(for: $0).birthDate }
            .flatMap { FriendlyReminders.daysUntilBirthday($0) }
    }

    private var greetingText: String {
        if daysUntilBirthday == 0 { return "Happy Birthday" }
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 { return "Good Morning" }
        if hour < 17 { return "Good Afternoon" }
        return "Good Evening"
    }

    private var categorySpendingData: [(name: String, amount: Double, color: Color)] {
        store.categories.compactMap { cat in
            let spent = store.spentForCategory(id: cat.id)
            guard spent > 0 else { return nil }
            return (name: cat.name, amount: spent, color: cat.color)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        dashboardHeaderRow

                        #if os(iOS)
                        if showLivePulseHUD {
                            livePulsePreviewBanner
                                .padding(.horizontal)
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }
                        #endif

                        if let daysUntilBirthday, daysUntilBirthday <= 30 {
                            BirthdayCard(days: daysUntilBirthday) { selectedTab = 4 }
                        }
                        HealthCardButton()
                            .padding(.horizontal)
                        H2Columns {
                            heroBalanceCard.guideTarget(.balance)
                            quickActionsRow
                            NearbyCardBanner()
                                .padding(.horizontal)
                            PowerToolsStrip().guideTarget(.tools)
                            if store.isBusinessWorkspace {
                                businessQuickTile
                            } else if store.workspaceMode == .family || store.totalOwedToYouFromSplits > 0 || !store.familyMembers.isEmpty {
                                familyQuickTile
                            }
                            budgetHealthSection
                        } trailing: {
                            upcomingBillsStrip
                            recentActivitySection
                            moreInsightsSection
                        }
                    }
                }
            }
            .navigationTitle(store.l("Home"))
            .task(id: store.activeProfileId) { updateBirthday() }
            .onChange(of: showingSettings) { updateBirthday() }
            .h2InlineNavigationTitle()
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
            .sheet(isPresented: $showingAddCategorySheet) {
                AddCategorySheet()
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(isPresented: $showingQibla) { QiblaFinderView().h2Sheet(store) }
            .sheet(isPresented: $showingAICoach) {
                PlanGate(feature: .coach) { AICoachView() }
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsAndToolsView()
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(isPresented: $showingAccountSwitcher) {
                AuthPortalView(isModalSwitcher: true)
                    .environmentObject(store)
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(item: $transactionToEdit) { tx in
                AddTransactionView(selectedTab: $selectedTab, transactionToEdit: tx, isPresentedAsSheet: true)
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .alert("Clear All Transactions?", isPresented: $showingResetAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Delete All", role: .destructive) {
                    store.clearAllTransactions()
                }
            } message: {
                Text("This will remove all saved transactions and give you a fresh empty ledger.")
            }
        }
    }

    @ViewBuilder
    private var dashboardHeaderRow: some View {
        let activeName = store.activeBusinessMemberView?.name
            ?? store.activeFamilyMemberView?.name
            ?? store.activeProfile?.displayName
        let firstName = activeName?
            .split(separator: " ")
            .first
            .map(String.init) ?? ""
        let greetingDisplay = firstName.isEmpty
            ? store.l(greetingText)
            : "\(store.l(greetingText)), \(firstName)"

        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(greetingDisplay)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    H2LogoSettingsButton(size: 36, showBadge: true) {
                        showingSettings = true
                    }
                    .guideTarget(.settings)
                    .contextMenu {
                        Button {
                            showingSettings = true
                        } label: {
                            Label("Settings & Preferences", systemImage: "gearshape.fill")
                        }
                        Button {
                            showingAccountSwitcher = true
                        } label: {
                            Label("Switch Account", systemImage: "person.2.fill")
                        }
                        #if os(iOS)
                        Button {
                            if store.isLiveActivityActive {
                                store.stopLiveActivity()
                            } else {
                                store.startLiveActivity()
                            }
                            showLivePulseHUD = true
                        } label: {
                            Label(store.isLiveActivityActive ? "Stop Live Pulse" : "Start Dynamic Island Pulse", systemImage: "platter.filled.top.iphone")
                        }
                        #endif
                    }

                    Text("BUDget")
                        .font(.system(size: 25, weight: .heavy, design: .rounded))
                        .foregroundStyle(H2Theme.primaryText)
                        .onTapGesture {
                            showingSettings = true
                        }

                    if store.activeBusinessMemberView != nil || store.activeFamilyMemberView != nil {
                        Button {
                            store.exitBusinessMemberView()
                            store.exitFamilyMemberView()
                        } label: {
                            HStack(spacing: 4) {
                                Text(firstName)
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .lineLimit(1)
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(store.activeAccent.primary.opacity(0.22))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Menu {
                            // Only the account types this person has.
                            if store.linkedAccounts.count > 1 {
                                ForEach(store.linkedAccounts) { account in
                                    Button {
                                        withAnimation(.spring(response: 0.3)) {
                                            store.switchToLinkedAccount(account.id)
                                        }
                                    } label: {
                                        Label(store.l(account.workspaceMode.rawValue), systemImage: account.workspaceMode.iconName)
                                    }
                                }
                                Divider()
                            }
                            Button {
                                showingAccountSwitcher = true
                            } label: {
                                Label(store.l("Switch Account / Sign Out"), systemImage: "person.2.fill")
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: store.workspaceMode.iconName)
                                    .font(.system(size: 10, weight: .bold))
                                Text(store.l(store.workspaceMode.rawValue))
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 8, weight: .bold))
                            }
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(store.activeAccent.primary.opacity(0.18))
                            .clipShape(Capsule())
                        }
                    }
                }
            }
            Spacer()

            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    if showsQibla, islamic {
                        Button { showingQibla = true } label: { KaabaIcon(size: 17).frame(width: 36, height: 36) }
                            .glassEffect(.regular.interactive(), in: .circle)
                            .accessibilityLabel(store.l("Qibla finder"))
                    }
                    Button {
                        withAnimation(.spring(response: 0.3)) {
                            store.isPrivacyMode.toggle()
                        }
                    } label: {
                        Image(systemName: store.isPrivacyMode ? "eye.slash.fill" : "eye.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(H2Theme.primaryText)
                            .frame(width: 36, height: 36)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)

                    Button {
                        showingAICoach = true
                    } label: {
                        Image(systemName: "sparkles")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .frame(width: 36, height: 36)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)
                }
            }
        }
        .padding(.horizontal)
        .padding(.top, 4)
    }

    @ViewBuilder
    private var heroBalanceCard: some View {
        let heroHeaderTitle: String = {
            if store.isEmployeeRestrictedMode { return store.l("EMPLOYEE EXPENSE PORTAL") }
            if store.isBusinessWorkspace { return store.l("BUSINESS NET PROFIT") }
            if store.isKidRestrictedMode { return store.l("ALLOWANCE BALANCE") }
            return store.l(store.cards.isEmpty ? "NET THIS MONTH" : "MONEY LEFT")
        }()
        let heroAmount = store.isEmployeeRestrictedMode || store.isBusinessWorkspace || store.isKidRestrictedMode ? store.netBalance : store.moneyLeft
        let showsDebt = !store.cards.isEmpty && !store.isEmployeeRestrictedMode && !store.isBusinessWorkspace && !store.isKidRestrictedMode

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(heroHeaderTitle)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                        .kerning(1.2)

                    Text(heroAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                        .font(.system(size: 36, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)

                    if showsDebt {
                        Text("\(store.l("After debt")): \(store.moneyAfterDebt.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(store.moneyAfterDebt < 0 ? H2Theme.overBudget : .white)
                    }
                }
                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(heroAmount >= 0 ? Color.green : H2Theme.overBudget)
                            .frame(width: 8, height: 8)
                        Text(heroAmount >= 0 ? store.l("In the green") : store.l("Deficit"))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Capsule())

                    Text("\(store.l("Safe today")): \(store.safeToSpendToday.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(store.activeAccent.highlight)
                }
            }

            HStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.left.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Income"))
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.72))
                        Text(store.totalIncome.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                }
                .padding(11)
                .background(Color.black.opacity(0.30))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                HStack(spacing: 10) {
                    Image(systemName: "arrow.up.right.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Color(red: 1.0, green: 0.42, blue: 0.56))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Expenses"))
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.72))
                        Text(store.totalExpense.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                }
                .padding(11)
                .background(Color.black.opacity(0.30))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .padding(20)
        .background(
            ZStack {
                LinearGradient(
                    colors: store.activeAccent.cardColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                Circle()
                    .fill(store.activeAccent.primary.opacity(0.38))
                    .blur(radius: 55)
                    .offset(x: -90, y: -70)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(H2Theme.borderGradient(accent: store.activeAccent), lineWidth: 1.2)
        )
        .shadow(color: store.activeAccent.primary.opacity(0.35), radius: 18, x: 0, y: 10)
        .padding(.horizontal)
    }

    @ViewBuilder
    private var quickActionsRow: some View {
        HStack(spacing: 12) {
            Button {
                onRequestAddTransaction()
            } label: {
                Label(store.l("Log Entry"), systemImage: "plus.circle.fill")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.glassProminent)
            .tint(store.activeAccent.primary)
            .guideTarget(.logEntry)

            Button {
                showingAICoach = true
            } label: {
                Label(store.l("AI Coach"), systemImage: "sparkles")
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.glass)
            .tint(store.activeAccent.inkHighlight)
            .guideTarget(.buddy)
        }
        .padding(.horizontal)
    }

    @ViewBuilder
    private var walletCardsStrip: some View {
        if !store.cards.isEmpty && !store.isEmployeeRestrictedMode {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(store.l("Wallet, Apple Pay & Banks"))
                        .font(.system(.headline, design: .rounded))
                        .foregroundStyle(H2Theme.primaryText)
                    Spacer()
                    Button(store.l("Manage & Connect")) {
                        selectedTab = 3
                    }
                    .font(.caption.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .padding(.horizontal)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(store.cards) { card in
                            Button {
                                selectedTab = 3
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Image(systemName: card.isApplePayLinked ? "applelogo" : card.network.iconName)
                                            .font(.caption.bold())
                                            .foregroundStyle(.white)
                                        Spacer()
                                        Text("••\(card.last4)")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(.white.opacity(0.8))
                                    }
                                    Text(card.nickname)
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(card.currentBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                                        .foregroundStyle(card.isCredit ? H2Theme.overBudget : Color.green)
                                }
                                .frame(width: 138, alignment: .leading)
                                .padding(12)
                                .background(card.gradient)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(H2Theme.borderGradient(accent: store.activeAccent), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }

    @ViewBuilder
    private var businessQuickTile: some View {
        Button {
            selectedTab = 1
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(store.activeAccent.primary.opacity(0.22))
                        .frame(width: 44, height: 44)
                    Image(systemName: "building.2.fill")
                        .font(.system(size: 19))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Business Command & Approvals"))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    if store.isEmployeeRestrictedMode, let emp = store.activeBusinessMemberView {
                        let empPending = store.expenseClaims.filter { $0.memberId == emp.id && $0.status == .pending }.count
                        Text("\(store.l("Spending Cap")): \(emp.remainingLimit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) • \(empPending) \(store.l("Pending"))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(store.businessMembers.count) \(store.l("Team Members")) • \(store.pendingExpenseClaimsCount) \(store.l("Pending Claims"))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
    }

    @ViewBuilder
    private var familyQuickTile: some View {
        Button {
            selectedTab = 1
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.pink.opacity(0.2))
                        .frame(width: 44, height: 44)
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 19))
                        .foregroundStyle(.pink)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Family & Shared Bill Splits"))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    Text("\(store.familyMembers.count) household • Owed: \(store.totalOwedToYouFromSplits.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
    }

    @ViewBuilder
    private var upcomingBillsStrip: some View {
        if !activeUnpaidBills.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("\(store.l("Next Bills")) (\(activeUnpaidBills.count))")
                        .font(.system(.headline, design: .rounded))
                        .foregroundStyle(H2Theme.primaryText)
                    Spacer()
                    Button(store.l("Edit Plan")) {
                        selectedTab = 1
                    }
                    .font(.caption.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .padding(.horizontal)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(activeUnpaidBills.prefix(4)) { bill in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Image(systemName: bill.iconName)
                                        .foregroundStyle(.white)
                                        .frame(width: 28, height: 28)
                                        .background(bill.color)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    Spacer()
                                    let days = bill.daysUntilDue()
                                    Text(days == 0 ? "Today" : (days > 0 ? "In \(days)d" : "Day \(bill.dayOfMonth)"))
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundStyle(days <= 2 && days >= 0 ? .orange : .secondary)
                                }

                                Text(bill.name)
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundStyle(H2Theme.primaryText)
                                    .lineLimit(1)

                                Text(bill.netAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                                    .foregroundStyle(H2Theme.primaryText)

                                Button {
                                    store.toggleBillPaid(bill)
                                } label: {
                                    Text(store.l("Mark Paid"))
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 5)
                                        .background(Color.green.opacity(0.2))
                                        .foregroundStyle(.green)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            .frame(width: 132)
                            .padding(12)
                            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }

    @ViewBuilder
    private var moreInsightsSection: some View {
        VStack(spacing: 14) {
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    showMoreInsights.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: showMoreInsights ? "chevron.up.circle.fill" : "chart.pie.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    Text(showMoreInsights ? store.l("Hide Cards, Goals & Breakdown") : store.l("Show Cards, Goals & Breakdown"))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    Spacer()
                    Image(systemName: showMoreInsights ? "chevron.up" : "chevron.down")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
            }
            .buttonStyle(.plain)
            .padding(.horizontal)

            if showMoreInsights {
                walletCardsStrip
                savingsGoalsStrip
                spendingBreakdownSection
            }
        }
        .padding(.bottom, 96)
    }

    @ViewBuilder
    private var budgetHealthSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Monthly Budget Health"))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    Text("\(store.totalExpense.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) of \(store.totalBudgetLimit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                Spacer()

                Text(String(format: "%.0f%%", store.overallBudgetProgress * 100))
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    .foregroundStyle(store.overallBudgetProgress >= 1.0 ? H2Theme.overBudget : (store.overallBudgetProgress >= 0.8 ? Color.orange : store.activeAccent.inkHighlight))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(Capsule())
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(H2Theme.trackFill)
                        .frame(height: 10)

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: store.overallBudgetProgress >= 1.0
                                    ? [.orange, H2Theme.overBudget]
                                    : [store.activeAccent.inkHighlight, store.activeAccent.primary],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, min(geo.size.width * CGFloat(store.overallBudgetProgress), geo.size.width)), height: 10)
                }
            }
            .frame(height: 10)

            HStack {
                let leftToSpend = max(0, store.totalBudgetLimit - store.totalExpense)
                Text(store.totalExpense > store.totalBudgetLimit ? "Over total monthly budget" : "\(leftToSpend.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) remaining • \(store.daysRemainingInMonth)d left")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(store.totalExpense > store.totalBudgetLimit ? H2Theme.overBudget : Color.secondary)
                Spacer()
                Button("\(store.l("Edit Plan")) →") {
                    selectedTab = 1
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(store.activeAccent.inkHighlight)
            }
        }
        .padding(18)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
        .padding(.horizontal)
    }

    @ViewBuilder
    private var savingsGoalsStrip: some View {
        if !store.savingsGoals.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(store.l("Savings Goals"))
                        .font(.system(.headline, design: .rounded))
                        .foregroundStyle(H2Theme.primaryText)
                    Spacer()
                    Button(store.l("See all")) {
                        UserDefaults.standard.set(WealthSection.save.rawValue, forKey: WealthSection.storageKey)
                        selectedTab = 4
                    }
                    .font(.caption.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .padding(.horizontal)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(store.savingsGoals) { goal in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Image(systemName: goal.iconName)
                                        .foregroundStyle(goal.color)
                                    Spacer()
                                    Text("\(Int(goal.progress * 100))%")
                                        .font(.caption.bold())
                                        .foregroundStyle(goal.color)
                                }
                                Text(goal.name)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(H2Theme.primaryText)
                                    .lineLimit(1)
                                Text(goal.currentAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                                    .foregroundStyle(H2Theme.primaryText)
                                ProgressView(value: goal.progress)
                                    .tint(goal.color)
                                Button("+25 Boost") {
                                    store.contributeToGoal(id: goal.id, amount: 25)
                                }
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(goal.color.opacity(0.2))
                                .foregroundStyle(goal.color)
                                .clipShape(Capsule())
                                .buttonStyle(.plain)
                            }
                            .frame(width: 156)
                            .padding(12)
                            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }

    @ViewBuilder
    private var spendingBreakdownSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(store.l("Spending Breakdown"))
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(H2Theme.primaryText)
                Spacer()
                if !categorySpendingData.isEmpty {
                    Text("\(categorySpendingData.count) active")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if categorySpendingData.isEmpty {
                HStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .stroke(H2Theme.trackFill, lineWidth: 10)
                            .frame(width: 64, height: 64)
                        Image(systemName: "chart.pie")
                            .font(.title3)
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("No spending logged yet")
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .foregroundStyle(H2Theme.primaryText)
                        Text("Log expenses, use Quick Log, or scan receipts to see live charts.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding()
                .background(H2Theme.obsidianElevated)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                Chart(categorySpendingData, id: \.name) { item in
                    SectorMark(
                        angle: .value("Spent", item.amount),
                        innerRadius: .ratio(0.60),
                        angularInset: 2.0
                    )
                    .cornerRadius(6)
                    .foregroundStyle(item.color)
                }
                .frame(height: 180)
                .padding(.vertical, 8)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(categorySpendingData, id: \.name) { item in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(item.color)
                                    .frame(width: 8, height: 8)
                                Text(item.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(H2Theme.primaryText)
                                Text(item.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(H2Theme.obsidianElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
        .padding(.horizontal)
    }

    @ViewBuilder
    private var recentActivitySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(store.l("Recent Transactions"))
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(H2Theme.primaryText)
                Spacer()
                if !store.transactions.isEmpty {
                    Button("\(store.l("See All")) (\(store.transactions.count))") {
                        selectedTab = 2
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(store.activeAccent.inkHighlight)
                }
            }

            if store.transactions.isEmpty {
                VStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(store.activeAccent.primary.opacity(0.22))
                            .frame(width: 72, height: 72)
                        Image(systemName: "tray.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .padding(.top, 8)

                    Text("Ready for your expenses!")
                        .font(.system(.headline, design: .rounded))
                        .foregroundStyle(H2Theme.primaryText)

                    Text("Your ledger is clean. Log an entry, scan a receipt, or tap a card with Apple Pay.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)

                    Button {
                        onRequestAddTransaction()
                    } label: {
                        Text("Add First Transaction")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .background(store.activeAccent.primary)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
            } else {
                VStack(spacing: 0) {
                    ForEach(store.transactions.prefix(5)) { tx in
                        TransactionRowView(transaction: tx)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                transactionToEdit = tx
                            }

                        if tx.id != store.transactions.prefix(5).last?.id {
                            Divider()
                                .overlay(H2Theme.subtleStroke)
                                .padding(.leading, 56)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
            }
        }
        .padding(.horizontal)
    }

    #if os(iOS)
    @ViewBuilder
    private var livePulsePreviewBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: store.isLiveActivityActive ? "waveform.circle.fill" : (store.liveActivityBannerIsError ? "exclamationmark.triangle.fill" : "platter.filled.top.iphone"))
                    .font(.title3.bold())
                    .foregroundStyle(store.liveActivityBannerIsError ? .orange : (store.isLiveActivityActive ? store.activeAccent.inkHighlight : .secondary))

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.isLiveActivityActive ? "Dynamic Island Live Pulse Active" : (store.liveActivityBannerIsError ? "Live Activities Disabled" : "Dynamic Island Live Pulse Paused"))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)

                    Text(store.liveActivityBannerMessage ?? "Swipe Home or lock iPhone to view on Dynamic Island & Lock Screen.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                if store.liveActivityBannerIsError {
                    Button("Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                    .font(.caption.bold())
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)
                } else if store.isLiveActivityActive {
                    Button("Stop") {
                        withAnimation(.spring(response: 0.3)) {
                            store.stopLiveActivity()
                            showLivePulseHUD = false
                        }
                    }
                    .font(.caption.bold())
                    .buttonStyle(.bordered)
                    .tint(.red)
                }

                Button {
                    withAnimation(.easeOut) {
                        showLivePulseHUD = false
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            if store.isLiveActivityActive {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(store.activeAccent.primary.opacity(0.28))
                        Image(systemName: "dollarsign")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .frame(width: 22, height: 22)

                    Text("Safe Today: \(store.safeToSpendToday.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(.green)

                    Spacer(minLength: 8)

                    let usedPct = store.totalBudgetLimit > 0 ? Int(min(max(store.totalExpense / store.totalBudgetLimit, 0), 1) * 100) : 0
                    Text("\(usedPct)% Used")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .foregroundStyle(usedPct >= 90 ? H2Theme.overBudget : .white.opacity(0.88))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.92))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(store.activeAccent.inkHighlight.opacity(0.35), lineWidth: 1))
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent, glow: store.isLiveActivityActive ? 0.3 : 0.14)
    }
    #endif
}
