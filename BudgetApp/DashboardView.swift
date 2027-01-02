import Combine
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
    @State private var showingSpotlightSearch = false
    @State private var showingCheckoutHUD = false
    @State private var showingWrappedStory = false
    @State private var showingCashRunway = false

    private var activeUnpaidBills: [MonthlyBill] {
        store.upcomingUnpaidBills.filter { $0.netAmount > 0 }
    }

    @State private var daysUntilBirthday: Int?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @ObservedObject private var day = BuddyDay.shared
    @State private var now = Date()
    @State private var showingMenu = false
    @State private var showingBuddyBudSheet = false
    @State private var billToPay: MonthlyBill?
    @State private var picked: BuddyMenu.Stop?
    @State private var tool: PowerTool?
    @State private var goalSparkles: [UUID: Int] = [:]
    @AppStorage(PrayerReminders.enabledKey) private var prayersOn = false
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
        if (4..<12).contains(hour) { return "Good Morning" }
        if (12..<17).contains(hour) { return "Good Afternoon" }
        return "Good Evening"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        MomentsStage(
                            moments: moments,
                            onAction: act,
                            onBuddy: { showingMenu = true },
                            onBud: { showingBuddyBudSheet = true },
                            onTalk: { showingAICoach = true },
                            onSettings: { showingSettings = true },
                            onMoney: { selectedTab = 3 },
                            onWeather: { tool = .weather },
                            onFaith: { tool = .faith }
                        )
                        .containerRelativeFrame(.vertical) { height, _ in
                            verticalSizeClass == .compact ? max(height - 10, 290) : max(height - 4, 480)
                        }

                        HomeVault()
                            .padding(.top, verticalSizeClass == .compact ? 24 : 76)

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
                        NearbyCardBanner()
                            .padding(.horizontal)

                        if !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    Button {
                                        H2Haptic.cardPop()
                                        showingSpotlightSearch = true
                                    } label: {
                                        Label(store.l("Search"), systemImage: "magnifyingglass")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(H2Theme.obsidianElevated, in: Capsule())
                                            .foregroundStyle(H2Theme.primaryText)
                                    }
                                    .buttonStyle(.h2Press)

                                    Button {
                                        H2Haptic.cardPop()
                                        showingCheckoutHUD = true
                                    } label: {
                                        Label(store.l("Checkout"), systemImage: "creditcard.and.123")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(store.activeAccent.primary.opacity(0.18), in: Capsule())
                                            .foregroundStyle(store.activeAccent.inkHighlight)
                                    }
                                    .buttonStyle(.h2Press)

                                    Button {
                                        H2Haptic.cardPop()
                                        showingWrappedStory = true
                                    } label: {
                                        Label(store.l("Wrapped"), systemImage: "sparkles.tv.fill")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(H2Theme.obsidianElevated, in: Capsule())
                                            .foregroundStyle(.yellow)
                                    }
                                    .buttonStyle(.h2Press)

                                    Button {
                                        H2Haptic.cardPop()
                                        showingCashRunway = true
                                    } label: {
                                        Label(store.l("Runway"), systemImage: "chart.xyaxis.line")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(H2Theme.obsidianElevated, in: Capsule())
                                            .foregroundStyle(.cyan)
                                    }
                                    .buttonStyle(.h2Press)

                                    HealthCardQuickTrigger {
                                        Label(store.l("Health Card"), systemImage: "cross.case.fill")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(Color(red: 0.86, green: 0.15, blue: 0.2).opacity(0.18), in: Capsule())
                                            .foregroundStyle(Color(red: 0.96, green: 0.34, blue: 0.38))
                                    }
                                }
                                .padding(.horizontal)
                            }
                            workspaceSwitcherStrip
                            H2CmdKTipBanner()
                                .padding(.horizontal)
                        }

                        H2Columns {
                            HelpCard()
                            if showsPersonalMoney {
                                BuddyAndBudCard(
                                    onOpenPlan: { selectedTab = 1 },
                                    onOpenBudgets: { selectedTab = 3 },
                                    onOpenAddExpense: { onRequestAddTransaction() },
                                    onOpenCoach: { showingAICoach = true }
                                )
                                .padding(.horizontal)
                                .h2Arrive()
                            }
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
                    .padding(.bottom, 96)
                }
            }
            .navigationTitle(store.l("Home"))
            .task(id: store.activeProfileId) { updateBirthday() }
            .task(id: scenePhase) { if scenePhase == .active { await day.refresh() } }
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { now = $0 }
            .sheet(isPresented: $showingMenu, onDismiss: openPicked) { BuddyMenu { picked = $0 }.h2Sheet(store) }
            .sheet(isPresented: $showingBuddyBudSheet) {
                BuddyAndBudSheet(
                    onOpenPlan: { showingBuddyBudSheet = false; selectedTab = 1 },
                    onOpenBudgets: { showingBuddyBudSheet = false; selectedTab = 3 },
                    onOpenAddExpense: { showingBuddyBudSheet = false; onRequestAddTransaction() },
                    onOpenCoach: { showingBuddyBudSheet = false; showingAICoach = true }
                )
                .h2Sheet(store)
            }
            .confirmationDialog(billToPay.map { "\(store.l("Mark Paid")): \($0.name), \(store.money($0.netAmount))?" } ?? "", isPresented: Binding(get: { billToPay != nil }, set: { if !$0 { billToPay = nil } }), titleVisibility: .visible, presenting: billToPay) { bill in
                Button(store.l("I paid it")) { withAnimation { store.toggleBillPaid(bill) }; H2Haptic.success() }
                Button(store.l("Cancel"), role: .cancel) {}
            }
            .sheet(item: $tool) { PowerToolDestination(tool: $0).h2Sheet(store) }
            .onChange(of: showingSettings) { updateBirthday() }
            .h2InlineNavigationTitle()
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
            .sheet(isPresented: $showingAddCategorySheet) {
                AddCategorySheet()
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingQibla) { QiblaFinderView().h2Sheet(store) }
            .sheet(isPresented: $showingAICoach) {
                PlanGate(feature: .coach) { AICoachView() }
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsAndToolsView()
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingSpotlightSearch) {
                UniversalSpotlightSearchView()
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingCheckoutHUD) {
                AtTheRegisterCheckoutView()
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingWrappedStory) {
                BudgetWrappedView()
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingCashRunway) {
                CashFlowRunwaySheet()
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingAccountSwitcher) {
                AuthPortalView(isModalSwitcher: true)
                    .h2Sheet(store)
            }
            .sheet(item: $transactionToEdit) { tx in
                AddTransactionView(selectedTab: $selectedTab, transactionToEdit: tx, isPresentedAsSheet: true)
                    .h2Sheet(store)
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

    /// Employees, businesses & kids see one balance. Everyone else sees what's safe to spend.
    private var showsPersonalMoney: Bool {
        !store.isEmployeeRestrictedMode && !store.isBusinessWorkspace && !store.isKidRestrictedMode
    }

    /// What's safe to spend today, but never more than what's really there.
    private var spendableToday: Double {
        store.cards.isEmpty ? store.safeToSpendToday : max(0, min(store.safeToSpendToday, store.moneyLeft))
    }

    /// Today, in the order that matters.
    private var moments: [BuddyMoment] {
        var facts = DayFacts()
        facts.now = now
        facts.daysUntilBirthday = daysUntilBirthday
        guard showsPersonalMoney else {
            facts.left = store.money(store.netBalance)
            facts.leftLabel = store.isEmployeeRestrictedMode ? "Expenses" : store.isBusinessWorkspace ? "Net profit" : "Allowance"
            return MomentMaker.moments(facts, time: shortTime, l: store.l).filter { $0.id == "money" || $0.id == "birthday" }
        }
        if spendableToday > 0 { facts.spend = store.money(spendableToday) }
        facts.left = store.money(store.cards.isEmpty ? store.netBalance : store.moneyLeft)
        facts.leftLabel = store.cards.isEmpty ? "Net this month" : "Money left"
        let left = store.totalBudgetLimit - store.totalExpense
        if store.totalBudgetLimit > 0, left < 0 { facts.overBy = store.money(-left) }
        let spent = store.transactions.filter { $0.type == .expense && Calendar.current.isDate($0.date, inSameDayAs: now) }.reduce(0) { $0 + $1.amount }
        facts.spentToday = store.money(spent)
        facts.bills = activeUnpaidBills.map { DayFacts.Bill(id: $0.id, name: $0.name, amount: store.money($0.netAmount), days: $0.daysUntilDue(from: now)) }
        if prayersOn, islamic, let next = PrayerReminders.upcoming(now: now).first { facts.prayer = (store.l(next.prayer.title), next.date) }
        facts.showsQibla = showsQibla
        facts.weather = day.weather
        facts.event = day.event
        facts.carService = store.growth.carLog.services.first { CarMath.due($0, in: store.growth.carLog, now: now).status != .fine }?.name
        return MomentMaker.moments(facts, time: shortTime, l: store.l)
    }

    private func shortTime(_ date: Date) -> String { date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(store.activeAppLocale)) }

    private func act(_ action: BuddyMoment.Action) {
        switch action {
        case .next: break
        case .spend: onRequestAddTransaction()
        case .pay(let id): billToPay = store.monthlyBills.first { $0.id == id }
        case .qibla: showingQibla = true
        case .car: tool = .car
        case .plan: selectedTab = 1
        case .directions(let name, let latitude, let longitude):
            var link = URLComponents(string: "https://maps.apple.com/")!
            link.queryItems = [URLQueryItem(name: "daddr", value: "\(latitude),\(longitude)"), URLQueryItem(name: "q", value: name), URLQueryItem(name: "dirflg", value: "d")]
            if let url = link.url { openURL(url) }
        }
    }

    /// Opens the next page after the menu has closed, so two sheets never overlap.
    private func openPicked() {
        switch picked {
        case .tab(let tab): selectedTab = tab
        case .tool(let next): tool = next
        case nil: break
        }
        picked = nil
    }

    @ViewBuilder
    private var workspaceSwitcherStrip: some View {
        HStack(spacing: 8) {
            ForEach(WorkspaceMode.allCases) { mode in
                let isSelected = store.workspaceMode == mode
                let tint = Color(hex: mode.badgeColorHex) ?? store.activeAccent.primary
                Button {
                    withAnimation(reducesMotion ? nil : .snappy(duration: 0.25)) {
                        store.setWorkspaceMode(mode)
                    }
                    H2Haptic.selection()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.iconName)
                            .font(.caption.bold())
                        Text(store.l(mode.rawValue))
                            .font(.system(.caption, design: .rounded, weight: .bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .foregroundStyle(isSelected ? Color.white : Color.secondary)
                    .background(
                        isSelected ? tint.opacity(0.9) : H2Theme.obsidianSurface,
                        in: .capsule
                    )
                    .overlay(
                        Capsule()
                            .stroke(isSelected ? tint : H2Theme.subtleStroke, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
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
            .buttonStyle(.h2Press)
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
                        .h2Heading()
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
                                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                                            .foregroundStyle(.white.opacity(0.8))
                                    }
                                    Text(card.nickname)
                                        .font(.system(size: 14, weight: .bold, design: .rounded))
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
                        let receivables = store.businessOutstandingReceivables.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)
                        Text("\(store.businessMembers.count) \(store.l("Team Members")) • \(store.pendingExpenseClaimsCount) \(store.l("Pending")) • AR: \(receivables)")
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
                    let leftAllowance = max(0, store.totalFamilyAllowanceBudget - store.totalFamilySpentThisMonth)
                    Text("\(store.familyMembers.count) \(store.l("household")) • \(store.l("Left")): \(leftAllowance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) • \(store.l("Owed")): \(store.totalOwedToYouFromSplits.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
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
                        .h2Heading()
                    Spacer()
                    Button("\(store.l("See All")) (\(activeUnpaidBills.count))") { selectedTab = 1 }
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                VStack(spacing: 0) {
                    ForEach(activeUnpaidBills.prefix(3)) { bill in
                        HStack(spacing: 12) {
                            SimpleRow(title: bill.name, detail: dueText(bill), amount: store.money(bill.netAmount))
                            Button {
                                withAnimation(reducesMotion ? nil : .spring(response: 0.35, dampingFraction: 0.72)) {
                                    store.toggleBillPaid(bill)
                                }
                                H2Haptic.success()
                            } label: {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .heavy))
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                    .frame(width: 40, height: 40)
                                    .overlay(Circle().stroke(store.activeAccent.inkHighlight.opacity(0.45), lineWidth: 2))
                                    .contentShape(.circle)
                            }
                            .buttonStyle(.h2Press)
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
                withAnimation(reducesMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85)) {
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
    }

@ViewBuilder
    private var savingsGoalsStrip: some View {
        if !store.savingsGoals.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(store.l("Savings Goals"))
                        .h2Heading()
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
                                    .contentTransition(.numericText())
                                    .foregroundStyle(H2Theme.primaryText)
                                ProgressView(value: goal.progress)
                                    .tint(goal.color)
                                    .animation(reducesMotion ? nil : .spring(response: 0.45, dampingFraction: 0.78), value: goal.progress)
                                ZStack {
                                    BudSparkleBurst(trigger: goalSparkles[goal.id, default: 0], tint: goal.color)
                                        .frame(width: 80, height: 34)
                                    Button("+25 Boost") {
                                        withAnimation(reducesMotion ? nil : .spring(response: 0.4, dampingFraction: 0.72)) {
                                            store.contributeToGoal(id: goal.id, amount: 25)
                                            goalSparkles[goal.id, default: 0] += 1
                                        }
                                        H2Haptic.success()
                                    }
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5)
                                    .background(goal.color.opacity(0.2))
                                    .foregroundStyle(goal.color)
                                    .clipShape(Capsule())
                                    .buttonStyle(.h2Press)
                                }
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
        WhereItWentChart().padding(.horizontal)
    }

    @ViewBuilder
    private var recentActivitySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(store.l("Recent Transactions"))
                    .h2Heading()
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
                        .h2Heading()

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
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .frame(width: 22, height: 22)

                    Text("Safe Today: \(store.safeToSpendToday.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(.green)

                    Spacer(minLength: 8)

                    let usedPct = store.totalBudgetLimit > 0 ? Int(min(max(store.totalExpense / store.totalBudgetLimit, 0), 1) * 100) : 0
                    Text("\(usedPct)% Used")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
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
