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
                        homeHero
                        tellBuddyBar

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
                        NearbyCardBanner()
                            .padding(.horizontal)
                        H2Columns {
                            nextUpSection
                            moneySummary
                            PowerToolsStrip().guideTarget(.tools)
                            if store.isBusinessWorkspace {
                                businessQuickTile
                            } else if store.workspaceMode == .family || store.totalOwedToYouFromSplits > 0 || !store.familyMembers.isEmpty {
                                familyQuickTile
                            }
                        } trailing: {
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

    /// Employees, businesses & kids see one balance. Everyone else sees what's safe to spend.
    private var showsPersonalMoney: Bool {
        !store.isEmployeeRestrictedMode && !store.isBusinessWorkspace && !store.isKidRestrictedMode
    }

    /// What's safe to spend today, but never more than what's really there.
    private var spendableToday: Double {
        store.cards.isEmpty ? store.safeToSpendToday : max(0, min(store.safeToSpendToday, store.moneyLeft))
    }

    private var homeHero: some View {
        let showsToday = showsPersonalMoney && spendableToday > 0
        let label: String = {
            if store.isEmployeeRestrictedMode { return store.l("EMPLOYEE EXPENSE PORTAL").capitalized }
            if store.isBusinessWorkspace { return store.l("BUSINESS NET PROFIT").capitalized }
            if store.isKidRestrictedMode { return store.l("ALLOWANCE BALANCE").capitalized }
            if showsToday { return store.l("You can spend") }
            return store.l(store.cards.isEmpty ? "NET THIS MONTH" : "MONEY LEFT").capitalized
        }()
        let amount = showsToday ? spendableToday : showsPersonalMoney ? store.moneyLeft : store.netBalance
        let left = store.totalBudgetLimit - store.totalExpense

        return VStack(spacing: 16) {
            dashboardHeaderRow
            VStack(spacing: 14) {
                BuddyNumber(label: label, amount: store.money(amount), note: showsToday ? store.l("Today").lowercased() : nil, size: 60, buddyHeight: 156)
                if store.totalBudgetLimit > 0 {
                    BuddyProgress(
                        progress: store.overallBudgetProgress,
                        leading: left >= 0 ? "\(store.money(left)) \(store.l("left"))" : "\(store.l("Over your budget by")) \(store.money(-left))",
                        trailing: "\(store.daysRemainingInMonth) \(store.l("days to go"))"
                    )
                }
            }
            .padding(.horizontal, 22)
            .guideTarget(.balance)
        }
        .padding(.bottom, 22)
        .background(alignment: .top) {
            // It reaches up past the top, so there's no gap when the page is pulled down.
            UnevenRoundedRectangle(bottomLeadingRadius: 36, bottomTrailingRadius: 36, style: .continuous)
                .fill(store.activeAccent.heroColor)
                .padding(.top, -900)
        }
        .environment(\.colorScheme, .dark)
    }

    /// Type it the way you'd say it, or press + for the full form.
    private var tellBuddyBar: some View {
        HStack(spacing: 10) {
            Button { showingAICoach = true } label: {
                Text(store.l("Try “gas 20, lunch 12”"))
                    .font(.system(.body, design: .rounded, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                    .padding(.horizontal, 20)
                    .background(H2Theme.obsidianElevated, in: .capsule)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.l("Tell Buddy"))
            .guideTarget(.buddy)

            Button { onRequestAddTransaction() } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(store.activeAccent.primary, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.l("Log Entry"))
            .guideTarget(.logEntry)
        }
        .padding(.horizontal)
    }

    @ViewBuilder
    private var moneySummary: some View {
        if showsPersonalMoney {
            VStack(spacing: 0) {
                if !store.cards.isEmpty {
                    if spendableToday > 0 {
                        Button { selectedTab = 3 } label: { SimpleRow(title: store.l("Money left"), amount: store.money(store.moneyLeft), showsArrow: true) }
                        rowDivider
                    }
                    Button { selectedTab = 3 } label: {
                        SimpleRow(title: store.l("After debt"), amount: store.money(store.moneyAfterDebt), tint: store.moneyAfterDebt < 0 ? H2Theme.overBudget : H2Theme.primaryText, showsArrow: true)
                    }
                    rowDivider
                }
                Button { selectedTab = 2 } label: { SimpleRow(title: store.l("Money in"), amount: store.money(store.totalIncome), tint: .green, showsArrow: true) }
                rowDivider
                Button { selectedTab = 2 } label: { SimpleRow(title: store.l("Money out"), amount: store.money(store.totalExpense), showsArrow: true) }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent)
            .padding(.horizontal)
        }
    }

    private var rowDivider: some View { Divider().overlay(H2Theme.subtleStroke) }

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
    private var nextUpSection: some View {
        if !activeUnpaidBills.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(store.l("Next up"))
                        .font(.system(.headline, design: .rounded))
                        .foregroundStyle(H2Theme.primaryText)
                    Spacer()
                    Button("\(store.l("See All")) (\(activeUnpaidBills.count))") { selectedTab = 1 }
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                VStack(spacing: 0) {
                    ForEach(activeUnpaidBills.prefix(3)) { bill in
                        HStack(spacing: 12) {
                            SimpleRow(title: bill.name, detail: dueText(bill), amount: store.money(bill.netAmount))
                            Button { store.toggleBillPaid(bill) } label: {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .heavy))
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                    .frame(width: 40, height: 40)
                                    .overlay(Circle().stroke(store.activeAccent.inkHighlight.opacity(0.45), lineWidth: 2))
                                    .contentShape(.circle)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(store.l("Mark Paid")): \(bill.name)")
                        }
                        if bill.id != activeUnpaidBills.prefix(3).last?.id { rowDivider }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent)
            }
            .padding(.horizontal)
        }
    }

    private func dueText(_ bill: MonthlyBill) -> String {
        let days = bill.daysUntilDue()
        if days == 0 { return store.l("Due today") }
        if days > 0 { return "\(store.l("Due in")) \(days) \(store.l(days == 1 ? "day" : "days"))" }
        return "\(store.l("Due on day")) \(bill.dayOfMonth)"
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
