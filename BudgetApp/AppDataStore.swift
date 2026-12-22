import SwiftUI
import Combine
#if canImport(WidgetKit)
import WidgetKit
#endif
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

@MainActor
final class AppDataStore: ObservableObject {
    // MARK: - Auth & Multi-Account State

    @Published var profiles: [UserAccountProfile] = []
    @Published var activeProfileId: UUID? = nil
    @Published var isSignedIn: Bool = false
    @Published var activeFamilyMemberView: FamilyMember? = nil
    @Published var activeBusinessMemberView: BusinessTeamMember? = nil

    var activeProfile: UserAccountProfile? {
        guard let activeProfileId else { return profiles.first }
        return profiles.first(where: { $0.id == activeProfileId }) ?? profiles.first
    }

    var activeAccent: H2ThemeAccent {
        activeProfile?.themeAccent ?? .royalPurple
    }

    var activeLocaleIdentifier: String {
        let id = activeProfile?.currency.localeIdentifier ?? "en_CA"
        ActiveCurrencyConfig.localeIdentifier = id
        return id
    }

    var effectiveRole: AccountRole {
        if let activeFamilyMemberView { return activeFamilyMemberView.role }
        if let activeBusinessMemberView { return activeBusinessMemberView.role }
        return activeProfile?.role ?? .personal
    }

    var isKidRestrictedMode: Bool {
        effectiveRole == .kid
    }

    var isEmployeeRestrictedMode: Bool {
        effectiveRole.isEmployeeRestrictedMode
    }

    var canApproveExpenses: Bool {
        effectiveRole.canApproveExpenses
    }

    var isBusinessWorkspace: Bool {
        workspaceMode == .business || effectiveRole.isBusinessRole
    }

    var preferredColorScheme: ColorScheme? {
        appearanceMode.colorScheme
    }

    var activeAppLocale: Locale {
        appLanguage.locale
    }

    var activeLayoutDirection: LayoutDirection {
        appLanguage.layoutDirection
    }

    func l(_ key: String) -> String {
        H2L10n.t(key, language: appLanguage)
    }

    // MARK: - Active Account Financial Collections

    @Published var workspaceMode: WorkspaceMode = .personal {
        didSet { persistActiveAccountState() }
    }

    @Published var categories: [BudgetCategory] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var transactions: [AppTransaction] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var monthlyBills: [MonthlyBill] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var incomeSources: [IncomeSource] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var debts: [DebtItem] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var savingsGoals: [SavingsGoal] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var cards: [WalletCard] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var bankConnections: [BankConnection] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var familyMembers: [FamilyMember] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var billSplits: [SharedBillSplit] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var businessMembers: [BusinessTeamMember] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var expenseClaims: [BusinessExpenseClaim] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var businessInvoices: [BusinessInvoice] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var businessTaxRatePercent: Double = 5.0 {
        didSet { persistActiveAccountState() }
    }

    @Published var manualAssetsBalance: Double = 0.0 {
        didSet { persistActiveAccountState() }
    }

    @Published var netWorthHistory: [NetWorthSnapshot] = [] {
        didSet { persistActiveAccountState() }
    }

    // MARK: - Security, Sync & UI Preferences

    @Published var appearanceMode: AppAppearanceMode = .auto {
        didSet {
            UserDefaults.standard.set(appearanceMode.rawValue, forKey: appearanceModeKey)
        }
    }

    @Published var appLanguage: AppLanguage = .english {
        didSet {
            H2L10n.currentLanguage = appLanguage
            UserDefaults.standard.set(appLanguage.rawValue, forKey: appLanguageKey)
        }
    }

    @Published var isPrivacyMode: Bool = false {
        didSet {
            BudgetSharedBridge.setPrivacyModeEnabled(isPrivacyMode)
            syncExternalSurfaces()
        }
    }

    @Published var isBiometricLockEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(isBiometricLockEnabled, forKey: biometricLockKey)
        }
    }

    @Published var billNotificationsEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(billNotificationsEnabled, forKey: billNotificationsKey)
        }
    }

    @Published var autoLocationTagEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(autoLocationTagEnabled, forKey: autoLocationKey)
        }
    }

    @Published var isLiveActivityActive: Bool = false
    @Published var liveActivityBannerMessage: String? = nil
    @Published var liveActivityBannerIsError: Bool = false

    // Deep link & Modal routing
    @Published var pendingIncomingTransaction: AppTransaction? = nil
    @Published var requestedTabIndex: Int? = nil
    @Published var shouldOpenAddTransaction: Bool = false
    @Published var shouldOpenAICoach: Bool = false
    @Published var shouldOpenSettings: Bool = false

    // Legacy UserDefaults Keys (Migrated cleanly into Hisham's Primary Account)
    private let categoriesKey = "app_saved_categories_v2"
    private let transactionsKey = "app_saved_transactions_v2"
    private let billsKey = "app_saved_bills_v2"
    private let incomeKey = "app_saved_income_v2"
    private let debtsKey = "app_saved_debts_v2"
    private let savingsKey = "app_saved_savings_v2"
    private let activeProfileStorageKey = "app_active_profile_id_v3"
    private let sessionSignedInKey = "app_active_session_signed_in_v3"
    private let biometricLockKey = "app_biometric_lock_v1"
    private let billNotificationsKey = "app_bill_notifications_v1"
    private let autoLocationKey = "app_auto_location_v1"
    private let appearanceModeKey = "app_appearance_mode_v1"
    private let appLanguageKey = "app_language_v1"

    private let database = BudgetDatabase.shared
    private var accountUpdatedAt: Date = Date()
    private var isHydrating = true

    init() {
        bootstrapAccountsAndDatabase()
        isHydrating = false
        configureSyncCallbacks()
        syncPendingWidgetActions()
        syncExternalSurfaces()
        refreshLiveActivityState()
    }

    // MARK: - Bootstrap, Migration & Multi-Account Persistence

    private func bootstrapAccountsAndDatabase() {
        let defaults = UserDefaults.standard
        if let rawAppearance = defaults.string(forKey: appearanceModeKey),
           let mode = AppAppearanceMode(rawValue: rawAppearance) {
            appearanceMode = mode
        } else {
            appearanceMode = .auto
        }
        if let rawLang = defaults.string(forKey: appLanguageKey),
           let lang = AppLanguage(rawValue: rawLang) {
            appLanguage = lang
            H2L10n.currentLanguage = lang
        } else {
            appLanguage = .english
            H2L10n.currentLanguage = .english
        }
        isPrivacyMode = BudgetSharedBridge.isPrivacyModeEnabled()
        isBiometricLockEnabled = defaults.bool(forKey: biometricLockKey)
        billNotificationsEnabled = defaults.bool(forKey: billNotificationsKey)
        if defaults.object(forKey: autoLocationKey) != nil {
            autoLocationTagEnabled = defaults.bool(forKey: autoLocationKey)
        }

        // 1. Pull profiles from SwiftData or Cross-Device Sync
        var loadedProfiles = database.fetchProfiles()
        if loadedProfiles.isEmpty, let cloudPacket = CrossDeviceSyncService.shared.pullLatestPacketFromCloudOrGroup() {
            loadedProfiles = cloudPacket.profiles
            for p in cloudPacket.profiles {
                database.saveProfile(p)
            }
            for b in cloudPacket.bundles {
                database.saveBundle(b)
            }
        }

        // 2. Seed Hisham's primary owner account if none exist yet (preserving all existing app data!)
        if loadedProfiles.isEmpty {
            let hishamProfile = UserAccountProfile(
                username: "hisham",
                displayName: "Hisham Hisham",
                email: "hisham@h2finance.ca",
                passwordHash: "",
                role: .owner,
                avatarEmoji: "👑",
                currency: .cad,
                themeAccent: .royalPurple,
                cycleStartDay: 1,
                isSeededWithBlueprint: true
            )
            database.saveProfile(hishamProfile)
            loadedProfiles = [hishamProfile]

            let migratedBundle = buildMigratedOwnerBundle(for: hishamProfile.id)
            database.saveBundle(migratedBundle)
        }

        self.profiles = loadedProfiles

        let savedId = defaults.string(forKey: activeProfileStorageKey).flatMap(UUID.init(uuidString:))
        let targetId = savedId.flatMap { id in loadedProfiles.first(where: { $0.id == id })?.id } ?? loadedProfiles.first?.id
        self.activeProfileId = targetId
        self.isSignedIn = defaults.bool(forKey: sessionSignedInKey)

        if let targetId {
            loadAccountBundle(for: targetId)
        }
    }

    private func buildMigratedOwnerBundle(for accountId: UUID) -> AccountLedgerBundle {
        let defaults = UserDefaults.standard

        let cats: [BudgetCategory] = {
            if let data = defaults.data(forKey: categoriesKey),
               let decoded = try? JSONDecoder().decode([BudgetCategory].self, from: data),
               !decoded.isEmpty {
                return decoded
            }
            return defaultExcelCategories
        }()

        let txs: [AppTransaction] = {
            if let data = defaults.data(forKey: transactionsKey),
               let decoded = try? JSONDecoder().decode([AppTransaction].self, from: data) {
                return decoded
            }
            return []
        }()

        let bills: [MonthlyBill] = {
            if let data = defaults.data(forKey: billsKey),
               let decoded = try? JSONDecoder().decode([MonthlyBill].self, from: data),
               !decoded.isEmpty {
                return decoded
            }
            return defaultExcelBills
        }()

        let incomes: [IncomeSource] = {
            if let data = defaults.data(forKey: incomeKey),
               let decoded = try? JSONDecoder().decode([IncomeSource].self, from: data),
               !decoded.isEmpty {
                return decoded
            }
            return defaultExcelIncome
        }()

        let debtItems: [DebtItem] = {
            if let data = defaults.data(forKey: debtsKey),
               let decoded = try? JSONDecoder().decode([DebtItem].self, from: data),
               !decoded.isEmpty {
                return decoded
            }
            return defaultExcelDebts
        }()

        let goals: [SavingsGoal] = {
            if let data = defaults.data(forKey: savingsKey),
               let decoded = try? JSONDecoder().decode([SavingsGoal].self, from: data),
               !decoded.isEmpty {
                return decoded
            }
            return [
                SavingsGoal(name: "Sample Goal 1", targetAmount: 100, currentAmount: 100, iconName: "shield.fill", colorHex: "A855F7"),
                SavingsGoal(name: "Sample Goal 2", targetAmount: 100, currentAmount: 100, iconName: "star.fill", colorHex: "7C3AED")
            ]
        }()

        return AccountLedgerBundle(
            accountId: accountId,
            categories: cats,
            transactions: txs,
            monthlyBills: bills,
            incomeSources: incomes,
            debts: debtItems,
            savingsGoals: goals,
            cards: defaultOwnerCards,
            bankConnections: [],
            familyMembers: [],
            billSplits: [],
            manualAssetsBalance: 0.0,
            netWorthHistory: [
                NetWorthSnapshot(date: Date(), totalAssets: 1000, totalLiabilities: 1000)
            ],
            updatedAt: Date()
        )
    }

    private func loadAccountBundle(for accountId: UUID) {
        isHydrating = true
        defer { isHydrating = false }

        if let profile = profiles.first(where: { $0.id == accountId }) {
            ActiveCurrencyConfig.localeIdentifier = profile.currency.localeIdentifier
            BudgetSharedBridge.setActiveCurrency(code: profile.currency.rawValue, localeIdentifier: profile.currency.localeIdentifier)
        }

        let bundle: AccountLedgerBundle
        if let stored = database.fetchBundle(for: accountId) {
            bundle = stored
        } else {
            let isOwner = profiles.first(where: { $0.id == accountId })?.isSeededWithBlueprint ?? false
            bundle = isOwner ? buildMigratedOwnerBundle(for: accountId) : makeFreshBundle(for: accountId, includeStarterCategories: true)
            database.saveBundle(bundle)
        }

        self.workspaceMode = bundle.workspaceMode
        self.categories = bundle.categories
        self.transactions = bundle.transactions
        self.monthlyBills = bundle.monthlyBills
        self.incomeSources = bundle.incomeSources
        self.debts = bundle.debts
        self.savingsGoals = bundle.savingsGoals
        self.cards = bundle.cards
        self.bankConnections = bundle.bankConnections
        self.familyMembers = bundle.familyMembers
        self.billSplits = bundle.billSplits
        self.businessMembers = bundle.businessMembers
        self.expenseClaims = bundle.expenseClaims
        self.businessInvoices = bundle.businessInvoices
        self.businessTaxRatePercent = bundle.businessTaxRatePercent
        self.manualAssetsBalance = bundle.manualAssetsBalance
        self.netWorthHistory = bundle.netWorthHistory
        self.accountUpdatedAt = bundle.updatedAt
    }

    private func makeFreshBundle(
        for accountId: UUID,
        includeStarterCategories: Bool,
        workspaceMode: WorkspaceMode = .personal
    ) -> AccountLedgerBundle {
        let starterCategories: [BudgetCategory]
        if !includeStarterCategories {
            starterCategories = []
        } else if workspaceMode == .business {
            starterCategories = [
                BudgetCategory(name: "Payroll & Contractors", budgetLimit: 100, colorHex: "0EA5E9", iconName: "person.3.fill", isEssential: true),
                BudgetCategory(name: "Operations & Office", budgetLimit: 100, colorHex: "7C3AED", iconName: "building.2.fill", isEssential: true),
                BudgetCategory(name: "Software & Cloud", budgetLimit: 100, colorHex: "A855F7", iconName: "cloud.fill", isEssential: false),
                BudgetCategory(name: "Travel & Client Meetings", budgetLimit: 100, colorHex: "10B981", iconName: "airplane", isEssential: false)
            ]
        } else {
            starterCategories = [
                BudgetCategory(name: "Housing & Utilities", budgetLimit: 100, colorHex: "7C3AED", iconName: "house.fill", isEssential: true),
                BudgetCategory(name: "Food & Groceries", budgetLimit: 100, colorHex: "10B981", iconName: "fork.knife", isEssential: true),
                BudgetCategory(name: "Subscriptions", budgetLimit: 100, colorHex: "A855F7", iconName: "repeat.circle.fill", isEssential: false),
                BudgetCategory(name: "Lifestyle & Fun", budgetLimit: 100, colorHex: "EC4899", iconName: "sparkles", isEssential: false)
            ]
        }

        return AccountLedgerBundle(
            accountId: accountId,
            workspaceMode: workspaceMode,
            categories: starterCategories,
            transactions: [],
            monthlyBills: [],
            incomeSources: [],
            debts: [],
            savingsGoals: [
                SavingsGoal(name: workspaceMode == .business ? "Tax & Growth Reserve" : "Personal Savings", targetAmount: workspaceMode == .business ? 10000 : 1000, currentAmount: 0, iconName: "sparkles", colorHex: "A855F7")
            ],
            cards: [
                WalletCard(nickname: workspaceMode == .business ? "Corporate Card" : "Apple Cash", issuer: workspaceMode == .business ? "Company Treasury" : "Apple", network: workspaceMode == .business ? .visa : .appleCash, last4: "0001", isCredit: false, creditLimit: 0, currentBalance: 0, apr: 0, cashbackPercent: 2.0, isApplePayLinked: true, colorStartHex: "7C3AED", colorEndHex: "1E0B38")
            ],
            bankConnections: [],
            familyMembers: [],
            billSplits: [],
            businessMembers: [],
            expenseClaims: [],
            businessInvoices: [],
            businessTaxRatePercent: 5.0,
            manualAssetsBalance: 0,
            netWorthHistory: [],
            updatedAt: Date()
        )
    }

    private func currentBundleSnapshot() -> AccountLedgerBundle? {
        guard let activeProfileId else { return nil }
        return AccountLedgerBundle(
            accountId: activeProfileId,
            workspaceMode: workspaceMode,
            categories: categories,
            transactions: transactions,
            monthlyBills: monthlyBills,
            incomeSources: incomeSources,
            debts: debts,
            savingsGoals: savingsGoals,
            cards: cards,
            bankConnections: bankConnections,
            familyMembers: familyMembers,
            billSplits: billSplits,
            businessMembers: businessMembers,
            expenseClaims: expenseClaims,
            businessInvoices: businessInvoices,
            businessTaxRatePercent: businessTaxRatePercent,
            manualAssetsBalance: manualAssetsBalance,
            netWorthHistory: netWorthHistory,
            updatedAt: accountUpdatedAt
        )
    }

    private func persistActiveAccountState() {
        guard !isHydrating else { return }
        accountUpdatedAt = Date()
        guard let bundle = currentBundleSnapshot() else { return }
        database.saveBundle(bundle)

        // Keep legacy UserDefaults mirrored when Hisham's primary account is active
        if activeProfile?.isSeededWithBlueprint == true {
            if let d = try? JSONEncoder().encode(categories) { UserDefaults.standard.set(d, forKey: categoriesKey) }
            if let d = try? JSONEncoder().encode(transactions) { UserDefaults.standard.set(d, forKey: transactionsKey) }
            if let d = try? JSONEncoder().encode(monthlyBills) { UserDefaults.standard.set(d, forKey: billsKey) }
            if let d = try? JSONEncoder().encode(incomeSources) { UserDefaults.standard.set(d, forKey: incomeKey) }
            if let d = try? JSONEncoder().encode(debts) { UserDefaults.standard.set(d, forKey: debtsKey) }
            if let d = try? JSONEncoder().encode(savingsGoals) { UserDefaults.standard.set(d, forKey: savingsKey) }
        }

        syncExternalSurfaces()
        broadcastCrossDeviceSync()
    }

    // MARK: - Authentication, Sign Up & Account Settings

    @discardableResult
    func signIn(usernameOrEmail: String, password: String) -> Bool {
        let query = usernameOrEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty,
              let match = profiles.first(where: {
                  $0.username.lowercased() == query || $0.email.lowercased() == query
              }),
              match.verifyPassword(password) else {
            return false
        }

        activateProfile(match)
        return true
    }

    func quickSignIn(profile: UserAccountProfile) {
        activateProfile(profile)
    }

    func createFreshAccount(
        displayName: String,
        username: String,
        email: String,
        password: String,
        role: AccountRole,
        workspaceMode: WorkspaceMode? = nil,
        avatarEmoji: String,
        currency: SupportedCurrency,
        themeAccent: H2ThemeAccent,
        includeStarterCategories: Bool = true,
        monthlyAllowanceCap: Double? = nil
    ) -> UserAccountProfile {
        let cleanUsername = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let salt = UUID().uuidString
        let hash = password.isEmpty ? "" : UserAccountProfile.hashPassword(password, salt: salt)
        let resolvedWorkspace = workspaceMode ?? role.defaultWorkspaceMode

        let newProfile = UserAccountProfile(
            username: cleanUsername.isEmpty ? displayName.lowercased().replacingOccurrences(of: " ", with: "") : cleanUsername,
            displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            email: email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            passwordHash: hash,
            salt: salt,
            role: role,
            workspaceMode: resolvedWorkspace,
            avatarEmoji: avatarEmoji,
            currency: currency,
            themeAccent: themeAccent,
            cycleStartDay: 1,
            monthlyAllowanceCap: monthlyAllowanceCap,
            isSeededWithBlueprint: false
        )

        database.saveProfile(newProfile)
        profiles.append(newProfile)

        let freshBundle = makeFreshBundle(for: newProfile.id, includeStarterCategories: includeStarterCategories, workspaceMode: resolvedWorkspace)
        database.saveBundle(freshBundle)

        activateProfile(newProfile)
        return newProfile
    }

    func updateActiveProfileSettings(
        displayName: String? = nil,
        email: String? = nil,
        avatarEmoji: String? = nil,
        currency: SupportedCurrency? = nil,
        themeAccent: H2ThemeAccent? = nil,
        cycleStartDay: Int? = nil,
        workspaceMode: WorkspaceMode? = nil
    ) {
        guard let activeProfileId,
              let idx = profiles.firstIndex(where: { $0.id == activeProfileId }) else { return }

        if let displayName, !displayName.trimmingCharacters(in: .whitespaces).isEmpty {
            profiles[idx].displayName = displayName.trimmingCharacters(in: .whitespaces)
        }
        if let email {
            profiles[idx].email = email.trimmingCharacters(in: .whitespaces).lowercased()
        }
        if let avatarEmoji {
            profiles[idx].avatarEmoji = avatarEmoji
        }
        var didConvertCurrency = false
        if let currency {
            let previousCurrency = profiles[idx].currency
            profiles[idx].currency = currency
            ActiveCurrencyConfig.localeIdentifier = currency.localeIdentifier
            BudgetSharedBridge.setActiveCurrency(code: currency.rawValue, localeIdentifier: currency.localeIdentifier)
            if currency != previousCurrency {
                convertAllAmounts(from: previousCurrency, to: currency)
                didConvertCurrency = true
            }
        }
        if let themeAccent {
            profiles[idx].themeAccent = themeAccent
        }
        if let cycleStartDay {
            profiles[idx].cycleStartDay = min(max(cycleStartDay, 1), 28)
        }
        if let workspaceMode {
            profiles[idx].workspaceMode = workspaceMode
            self.workspaceMode = workspaceMode
        }

        objectWillChange.send()
        database.saveProfile(profiles[idx])
        if didConvertCurrency {
            persistActiveAccountState()
        } else {
            syncExternalSurfaces()
            broadcastCrossDeviceSync()
        }
    }

    func convertAllAmounts(from oldCurrency: SupportedCurrency, to newCurrency: SupportedCurrency) {
        guard oldCurrency != newCurrency else { return }
        let wasHydrating = isHydrating
        isHydrating = true
        defer { isHydrating = wasHydrating }

        categories = categories.map { cat in
            var copy = cat
            copy.budgetLimit = oldCurrency.convert(copy.budgetLimit, to: newCurrency)
            return copy
        }

        transactions = transactions.map { tx in
            var copy = tx
            copy.amount = oldCurrency.convert(copy.amount, to: newCurrency)
            if let running = copy.runningAccountBalance {
                copy.runningAccountBalance = oldCurrency.convert(running, to: newCurrency)
            }
            return copy
        }

        monthlyBills = monthlyBills.map { bill in
            var copy = bill
            copy.amount = oldCurrency.convert(copy.amount, to: newCurrency)
            copy.reimbursement = oldCurrency.convert(copy.reimbursement, to: newCurrency)
            return copy
        }

        incomeSources = incomeSources.map { src in
            var copy = src
            copy.amount = oldCurrency.convert(copy.amount, to: newCurrency)
            return copy
        }

        debts = debts.map { debt in
            var copy = debt
            copy.monthlyPayment = oldCurrency.convert(copy.monthlyPayment, to: newCurrency)
            copy.totalBalance = oldCurrency.convert(copy.totalBalance, to: newCurrency)
            return copy
        }

        savingsGoals = savingsGoals.map { goal in
            var copy = goal
            copy.targetAmount = oldCurrency.convert(copy.targetAmount, to: newCurrency)
            copy.currentAmount = oldCurrency.convert(copy.currentAmount, to: newCurrency)
            return copy
        }

        cards = cards.map { card in
            var copy = card
            copy.creditLimit = oldCurrency.convert(copy.creditLimit, to: newCurrency)
            copy.currentBalance = oldCurrency.convert(copy.currentBalance, to: newCurrency)
            return copy
        }

        bankConnections = bankConnections.map { conn in
            var copy = conn
            let sourceCurrency = SupportedCurrency(rawValue: copy.currencyCode.isEmpty ? oldCurrency.rawValue : copy.currencyCode)
            copy.currentBalance = sourceCurrency.convert(copy.currentBalance, to: newCurrency)
            if let avail = copy.availableBalance {
                copy.availableBalance = sourceCurrency.convert(avail, to: newCurrency)
            }
            copy.currencyCode = newCurrency.rawValue
            return copy
        }

        familyMembers = familyMembers.map { member in
            var copy = member
            copy.monthlyAllowance = oldCurrency.convert(copy.monthlyAllowance, to: newCurrency)
            copy.spentThisMonth = oldCurrency.convert(copy.spentThisMonth, to: newCurrency)
            return copy
        }
        if var activeMember = activeFamilyMemberView {
            activeMember.monthlyAllowance = oldCurrency.convert(activeMember.monthlyAllowance, to: newCurrency)
            activeMember.spentThisMonth = oldCurrency.convert(activeMember.spentThisMonth, to: newCurrency)
            activeFamilyMemberView = activeMember
        }

        billSplits = billSplits.map { split in
            var copy = split
            copy.totalAmount = oldCurrency.convert(copy.totalAmount, to: newCurrency)
            copy.shares = copy.shares.map { share in
                var s = share
                s.shareAmount = oldCurrency.convert(s.shareAmount, to: newCurrency)
                return s
            }
            return copy
        }

        businessMembers = businessMembers.map { member in
            var copy = member
            copy.monthlySpendLimit = oldCurrency.convert(copy.monthlySpendLimit, to: newCurrency)
            copy.spentThisMonth = oldCurrency.convert(copy.spentThisMonth, to: newCurrency)
            return copy
        }
        if var activeBiz = activeBusinessMemberView {
            activeBiz.monthlySpendLimit = oldCurrency.convert(activeBiz.monthlySpendLimit, to: newCurrency)
            activeBiz.spentThisMonth = oldCurrency.convert(activeBiz.spentThisMonth, to: newCurrency)
            activeBusinessMemberView = activeBiz
        }

        expenseClaims = expenseClaims.map { claim in
            var copy = claim
            copy.amount = oldCurrency.convert(copy.amount, to: newCurrency)
            copy.taxAmount = oldCurrency.convert(copy.taxAmount, to: newCurrency)
            return copy
        }

        businessInvoices = businessInvoices.map { invoice in
            var copy = invoice
            copy.subtotalAmount = oldCurrency.convert(copy.subtotalAmount, to: newCurrency)
            return copy
        }

        manualAssetsBalance = oldCurrency.convert(manualAssetsBalance, to: newCurrency)

        netWorthHistory = netWorthHistory.map { snap in
            var copy = snap
            copy.totalAssets = oldCurrency.convert(copy.totalAssets, to: newCurrency)
            copy.totalLiabilities = oldCurrency.convert(copy.totalLiabilities, to: newCurrency)
            return copy
        }

        if let activeProfileId,
           let profileIdx = profiles.firstIndex(where: { $0.id == activeProfileId }),
           let cap = profiles[profileIdx].monthlyAllowanceCap {
            profiles[profileIdx].monthlyAllowanceCap = oldCurrency.convert(cap, to: newCurrency)
        }
    }

    func setWorkspaceMode(_ mode: WorkspaceMode) {
        workspaceMode = mode
        if mode != .business {
            activeBusinessMemberView = nil
        }
        if mode != .family {
            activeFamilyMemberView = nil
        }
        updateActiveProfileSettings(workspaceMode: mode)
    }

    func signOut() {
        activeFamilyMemberView = nil
        activeBusinessMemberView = nil
        isSignedIn = false
        UserDefaults.standard.set(false, forKey: sessionSignedInKey)
    }

    func deleteAccount(id: UUID) {
        profiles.removeAll { $0.id == id }
        database.deleteProfile(id: id)
        if activeProfileId == id, let fallback = profiles.first {
            activateProfile(fallback)
        }
    }

    private func activateProfile(_ profile: UserAccountProfile) {
        activeProfileId = profile.id
        activeFamilyMemberView = nil
        activeBusinessMemberView = nil
        isSignedIn = true
        UserDefaults.standard.set(profile.id.uuidString, forKey: activeProfileStorageKey)
        UserDefaults.standard.set(true, forKey: sessionSignedInKey)
        loadAccountBundle(for: profile.id)
        syncExternalSurfaces()
        broadcastCrossDeviceSync()
    }

    func enterFamilyMemberView(_ member: FamilyMember) {
        activeBusinessMemberView = nil
        activeFamilyMemberView = member
    }

    func exitFamilyMemberView() {
        activeFamilyMemberView = nil
    }

    func enterBusinessMemberView(_ member: BusinessTeamMember) {
        activeFamilyMemberView = nil
        activeBusinessMemberView = member
    }

    func exitBusinessMemberView() {
        activeBusinessMemberView = nil
    }

    // MARK: - Cross-Device Sync Integration

    private func configureSyncCallbacks() {
        CrossDeviceSyncService.shared.onReceiveRemotePacket = { [weak self] packet in
            self?.mergeRemoteSyncPacket(packet)
        }
    }

    func buildSyncPacket() -> H2CrossDeviceSyncPacket {
        var bundles: [AccountLedgerBundle] = []
        for profile in profiles {
            if profile.id == activeProfileId, let active = currentBundleSnapshot() {
                bundles.append(active)
            } else if let stored = database.fetchBundle(for: profile.id) {
                bundles.append(stored)
            }
        }
        return H2CrossDeviceSyncPacket(
            profiles: profiles,
            bundles: bundles,
            activeAccountId: activeProfileId,
            lastSyncedAt: Date(),
            sourceDeviceName: CrossDeviceSyncService.currentDeviceName
        )
    }

    func broadcastCrossDeviceSync() {
        guard !isHydrating else { return }
        let packet = buildSyncPacket()
        CrossDeviceSyncService.shared.broadcastPacket(packet)
    }

    func pullRemoteSyncNow() {
        if let packet = CrossDeviceSyncService.shared.pullLatestPacketFromCloudOrGroup() {
            mergeRemoteSyncPacket(packet)
        }
    }

    func mergeRemoteSyncPacket(_ packet: H2CrossDeviceSyncPacket) {
        isHydrating = true
        defer { isHydrating = false }

        for remoteProfile in packet.profiles {
            if !profiles.contains(where: { $0.id == remoteProfile.id }) {
                profiles.append(remoteProfile)
                database.saveProfile(remoteProfile)
            }
        }

        for remoteBundle in packet.bundles {
            let localUpdated = (remoteBundle.accountId == activeProfileId)
                ? accountUpdatedAt
                : (database.fetchBundle(for: remoteBundle.accountId)?.updatedAt ?? .distantPast)

            if remoteBundle.updatedAt > localUpdated {
                database.saveBundle(remoteBundle)
                if remoteBundle.accountId == activeProfileId {
                    self.workspaceMode = remoteBundle.workspaceMode
                    self.categories = remoteBundle.categories
                    self.transactions = remoteBundle.transactions
                    self.monthlyBills = remoteBundle.monthlyBills
                    self.incomeSources = remoteBundle.incomeSources
                    self.debts = remoteBundle.debts
                    self.savingsGoals = remoteBundle.savingsGoals
                    self.cards = remoteBundle.cards
                    self.bankConnections = remoteBundle.bankConnections
                    self.familyMembers = remoteBundle.familyMembers
                    self.billSplits = remoteBundle.billSplits
                    self.businessMembers = remoteBundle.businessMembers
                    self.expenseClaims = remoteBundle.expenseClaims
                    self.businessInvoices = remoteBundle.businessInvoices
                    self.businessTaxRatePercent = remoteBundle.businessTaxRatePercent
                    self.manualAssetsBalance = remoteBundle.manualAssetsBalance
                    self.netWorthHistory = remoteBundle.netWorthHistory
                    self.accountUpdatedAt = remoteBundle.updatedAt
                }
            }
        }
        syncExternalSurfaces()
    }

    // MARK: - Default Excel Blueprint & Starter Wallet Data

    var defaultExcelCategories: [BudgetCategory] {
        [
            BudgetCategory(name: "Shelter & Utilities", budgetLimit: 100, colorHex: "7C3AED", iconName: "house.fill", isEssential: true),
            BudgetCategory(name: "Subscriptions & Bills", budgetLimit: 100, colorHex: "A855F7", iconName: "repeat.circle.fill", isEssential: false),
            BudgetCategory(name: "Debt Payments", budgetLimit: 100, colorHex: "EF4444", iconName: "creditcard.fill", isEssential: true),
            BudgetCategory(name: "Food & Dining", budgetLimit: 100, colorHex: "10B981", iconName: "fork.knife", isEssential: true),
            BudgetCategory(name: "Random Expenses", budgetLimit: 100, colorHex: "F59E0B", iconName: "sparkles", isEssential: false)
        ]
    }

    var defaultExcelIncome: [IncomeSource] {
        [
            IncomeSource(name: "Sample Income 1", amount: 100),
            IncomeSource(name: "Sample Income 2", amount: 100)
        ]
    }

    var defaultExcelBills: [MonthlyBill] {
        [
            MonthlyBill(name: "Sample Bill 1", amount: 100, dayOfMonth: 1, reimbursement: 0, group: "Shelter", iconName: "house.fill", colorHex: "7C3AED"),
            MonthlyBill(name: "Sample Bill 2", amount: 100, dayOfMonth: 1, reimbursement: 0, group: "Shelter", iconName: "bolt.fill", colorHex: "F59E0B"),
            MonthlyBill(name: "Sample Bill 3", amount: 100, dayOfMonth: 1, group: "Subscription", iconName: "laptopcomputer", colorHex: "6366F1"),
            MonthlyBill(name: "Sample Bill 4", amount: 100, dayOfMonth: 1, group: "Subscription", iconName: "cart.fill", colorHex: "F59E0B"),
            MonthlyBill(name: "Sample Bill 5", amount: 100, dayOfMonth: 1, group: "Subscription", iconName: "ipad", colorHex: "8B5CF6"),
            MonthlyBill(name: "Sample Bill 6", amount: 100, dayOfMonth: 1, group: "Subscription", iconName: "tv.fill", colorHex: "E50914"),
            MonthlyBill(name: "Sample Bill 7", amount: 100, dayOfMonth: 1, group: "Subscription", iconName: "play.tv.fill", colorHex: "00A8E1"),
            MonthlyBill(name: "Sample Bill 8", amount: 100, dayOfMonth: 1, group: "Subscription", iconName: "play.rectangle.fill", colorHex: "EF4444"),
            MonthlyBill(name: "Sample Bill 9", amount: 100, dayOfMonth: 1, reimbursement: 10, group: "Subscription", iconName: "antenna.radiowaves.left.and.right", colorHex: "F97316"),
            MonthlyBill(name: "Sample Bill 10", amount: 100, dayOfMonth: 1, group: "Subscription", iconName: "camera.fill", colorHex: "EAB308"),
            MonthlyBill(name: "Sample Bill 11", amount: 100, dayOfMonth: 1, reimbursement: 10, group: "Subscription", iconName: "paintbrush.fill", colorHex: "06B6D4"),
            MonthlyBill(name: "Sample Bill 12", amount: 100, dayOfMonth: 1, group: "Subscription", iconName: "wifi", colorHex: "EF4444"),
            MonthlyBill(name: "Sample Bill 13", amount: 100, dayOfMonth: 1, group: "Subscription", iconName: "figure.walk", colorHex: "8B5CF6"),
            MonthlyBill(name: "Sample Bill 14", amount: 0.00, dayOfMonth: 1, group: "Subscription", iconName: "sparkles", colorHex: "10B981"),
            MonthlyBill(name: "Sample Bill 15", amount: 0.00, dayOfMonth: 1, group: "Subscription", iconName: "film.fill", colorHex: "6366F1"),
            MonthlyBill(name: "Sample Bill 16", amount: 100, dayOfMonth: 1, group: "Subscription", iconName: "iphone", colorHex: "A855F7"),
            MonthlyBill(name: "Sample Bill 17", amount: 100, dayOfMonth: 1, reimbursement: 10, group: "Subscription", iconName: "music.note", colorHex: "22C55E")
        ]
    }

    var defaultExcelDebts: [DebtItem] {
        [
            DebtItem(name: "Sample Loan 1", monthlyPayment: 100, totalBalance: 100, interestRateAPR: 10),
            DebtItem(name: "Sample Loan 2", monthlyPayment: 100, totalBalance: 100, interestRateAPR: 0.0),
            DebtItem(name: "Sample Loan 3", monthlyPayment: 100, totalBalance: 100, interestRateAPR: 10),
            DebtItem(name: "Sample Loan 4", monthlyPayment: 100, totalBalance: 100, interestRateAPR: 10),
            DebtItem(name: "Sample Loan 5", monthlyPayment: 100, totalBalance: 100, interestRateAPR: 0.0),
            DebtItem(name: "Sample Loan 6", monthlyPayment: 0.00, totalBalance: 0.00, interestRateAPR: 0.0)
        ]
    }

    var defaultOwnerCards: [WalletCard] {
        [
            WalletCard(nickname: "Sample Card 1", issuer: "Sample Bank", network: .visa, last4: "0000", isCredit: true, creditLimit: 100, currentBalance: 100, apr: 20.99, cashbackPercent: 2.0, isApplePayLinked: true, colorStartHex: "7C3AED", colorEndHex: "140726", dueDayOfMonth: 18),
            WalletCard(nickname: "Sample Card 2", issuer: "Sample Bank", network: .appleCash, last4: "0000", isCredit: false, creditLimit: 0, currentBalance: 100, apr: 0, cashbackPercent: 2.0, isApplePayLinked: true, colorStartHex: "A855F7", colorEndHex: "0B0418", dueDayOfMonth: 1),
            WalletCard(nickname: "Sample Card 3", issuer: "Sample Bank", network: .interacDebit, last4: "0000", isCredit: false, creditLimit: 0, currentBalance: 100, apr: 0, cashbackPercent: 0.5, isApplePayLinked: true, colorStartHex: "3B137D", colorEndHex: "05020B", dueDayOfMonth: 1)
        ]
    }

    // MARK: - Plan Aggregations

    var planTotalIncome: Double {
        incomeSources.reduce(0) { $0 + $1.amount }
    }

    var planTotalReimbursements: Double {
        monthlyBills.reduce(0) { $0 + $1.reimbursement }
    }

    var planFixedBills: Double {
        monthlyBills.reduce(0) { $0 + $1.amount }
    }

    var planTotalDebt: Double {
        debts.reduce(0) { $0 + $1.monthlyPayment }
    }

    var totalDebtBalance: Double {
        debts.reduce(0) { $0 + $1.totalBalance }
    }

    var planMiscBudget: Double {
        let misc = categories.filter {
            $0.name.localizedCaseInsensitiveContains("Food") || $0.name.localizedCaseInsensitiveContains("Random")
        }.reduce(0) { $0 + $1.budgetLimit }
        return misc > 0 ? misc : 300.00
    }

    var planProjectedSavings: Double {
        (planTotalIncome + planTotalReimbursements) - (planFixedBills + planTotalDebt + planMiscBudget)
    }

    var monthlySubscriptionTotal: Double {
        monthlyBills.filter { $0.group != "Shelter" }.reduce(0) { $0 + $1.netAmount }
    }

    var annualizedSubscriptionCost: Double {
        monthlySubscriptionTotal * 12.0
    }

    var unpaidBillsRemainingTotal: Double {
        monthlyBills.filter { !$0.isPaidThisMonth }.reduce(0) { $0 + $1.netAmount }
    }

    // MARK: - Live Aggregations, Net Worth & Forecasting

    var totalIncome: Double {
        transactions.filter { $0.type == .income }.reduce(0) { $0 + $1.amount }
    }

    var totalExpense: Double {
        transactions.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }
    }

    var netBalance: Double {
        totalIncome - totalExpense
    }

    var totalBudgetLimit: Double {
        if let activeFamilyMemberView, activeFamilyMemberView.role == .kid {
            return activeFamilyMemberView.monthlyAllowance
        }
        if let activeBusinessMemberView, activeBusinessMemberView.role == .employee {
            return activeBusinessMemberView.monthlySpendLimit
        }
        return categories.reduce(0) { $0 + $1.budgetLimit }
    }

    var overallBudgetProgress: Double {
        guard totalBudgetLimit > 0 else { return 0 }
        return min(totalExpense / totalBudgetLimit, 1.0)
    }

    var savingsRate: Double {
        guard totalIncome > 0 else { return 0 }
        let saved = totalIncome - totalExpense
        guard saved > 0 else { return 0 }
        return (saved / totalIncome) * 100
    }

    var totalCardCashBalances: Double {
        cards.filter { !$0.isCredit }.reduce(0) { $0 + $1.currentBalance }
    }

    var totalCardCreditDebt: Double {
        cards.filter { $0.isCredit }.reduce(0) { $0 + $1.currentBalance }
    }

    var estimatedCashbackEarnedThisMonth: Double {
        let expenses = transactions.filter { $0.type == .expense }
        return expenses.reduce(0) { partial, tx in
            let rate = cards.first(where: { $0.id == tx.cardId })?.cashbackPercent
                ?? (tx.paymentMethod == .applePay ? 2.0 : 0.0)
            return partial + (tx.amount * rate / 100.0)
        }
    }

    var totalOwedToYouFromSplits: Double {
        billSplits.reduce(0) { $0 + $1.outstandingAmount }
    }

    var totalAssets: Double {
        totalSavingsAccumulated + totalCardCashBalances + manualAssetsBalance
    }

    var totalLiabilities: Double {
        totalDebtBalance + totalCardCreditDebt
    }

    var netWorth: Double {
        totalAssets - totalLiabilities
    }

    var noSpendDaysThisMonth: Int {
        let cal = Calendar.current
        let elapsedDays = max(1, currentDayOfMonth)
        let spendDays = Set(
            transactions
                .filter { $0.type == .expense && cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
                .map { cal.component(.day, from: $0.date) }
        )
        return max(0, elapsedDays - spendDays.count)
    }

    var daysInCurrentMonth: Int {
        Calendar.current.range(of: .day, in: .month, for: Date())?.count ?? 30
    }

    var currentDayOfMonth: Int {
        Calendar.current.component(.day, from: Date())
    }

    var daysRemainingInMonth: Int {
        max(1, daysInCurrentMonth - currentDayOfMonth + 1)
    }

    var todaySpend: Double {
        let cal = Calendar.current
        return transactions
            .filter { $0.type == .expense && cal.isDateInToday($0.date) }
            .reduce(0) { $0 + $1.amount }
    }

    var thisMonthExpense: Double {
        let cal = Calendar.current
        return transactions
            .filter { $0.type == .expense && cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
    }

    var thisMonthIncome: Double {
        let cal = Calendar.current
        return transactions
            .filter { $0.type == .income && cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
    }

    var safeToSpendToday: Double {
        let remaining = max(0, totalBudgetLimit - totalExpense)
        return remaining / Double(daysRemainingInMonth)
    }

    var dailyBurnRate: Double {
        let elapsed = max(1, currentDayOfMonth)
        return thisMonthExpense / Double(elapsed)
    }

    var projectedMonthEndSpend: Double {
        let projectedVariable = dailyBurnRate * Double(daysInCurrentMonth)
        return max(totalExpense + unpaidBillsRemainingTotal, projectedVariable)
    }

    var totalSavingsAccumulated: Double {
        savingsGoals.reduce(0) { $0 + $1.currentAmount }
    }

    var totalSavingsTarget: Double {
        savingsGoals.reduce(0) { $0 + $1.targetAmount }
    }

    var upcomingUnpaidBills: [MonthlyBill] {
        let unpaid = monthlyBills.filter { !$0.isPaidThisMonth }
        return unpaid.sorted { lhs, rhs in
            let lDays = lhs.daysUntilDue()
            let rDays = rhs.daysUntilDue()
            if (lDays >= 0) != (rDays >= 0) {
                return lDays >= 0
            }
            return lhs.dayOfMonth < rhs.dayOfMonth
        }
    }

    var geotaggedTransactions: [AppTransaction] {
        transactions.filter { $0.latitude != nil && $0.longitude != nil }
    }

    var last7DaysSpendSeries: [WidgetDailySpendPoint] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "EEEEE"

        return (-6...0).map { offset in
            let date = calendar.date(byAdding: .day, value: offset, to: today) ?? today
            let spend = transactions
                .filter { $0.type == .expense && calendar.isDate($0.date, inSameDayAs: date) }
                .reduce(0) { $0 + $1.amount }
            return WidgetDailySpendPoint(
                dayOffset: offset,
                dayLabel: dayFormatter.string(from: date),
                amount: spend
            )
        }
    }

    func topMerchants(limit: Int = 5) -> [(name: String, total: Double, count: Int)] {
        let expenses = transactions.filter { $0.type == .expense }
        let grouped = Dictionary(grouping: expenses) { $0.title.trimmingCharacters(in: .whitespacesAndNewlines) }
        return grouped
            .map { (name: $0.key, total: $0.value.reduce(0) { $0 + $1.amount }, count: $0.value.count) }
            .sorted { $0.total > $1.total }
            .prefix(limit)
            .map { $0 }
    }

    func spentForCategory(id: UUID) -> Double {
        transactions.filter { $0.categoryId == id && $0.type == .expense }.reduce(0) { $0 + $1.amount }
    }

    func remainingForCategory(id: UUID) -> Double {
        guard let cat = category(for: id) else { return 0 }
        return cat.budgetLimit - spentForCategory(id: id)
    }

    func category(for id: UUID) -> BudgetCategory? {
        categories.first { $0.id == id }
    }

    func card(for id: UUID?) -> WalletCard? {
        guard let id else { return nil }
        return cards.first { $0.id == id }
    }

    func suggestedCategory(forTitle title: String) -> BudgetCategory? {
        let lower = title.lowercased()
        if lower.contains("coffee") || lower.contains("tim") || lower.contains("starbucks") ||
            lower.contains("uber") || lower.contains("food") || lower.contains("grocer") ||
            lower.contains("lunch") || lower.contains("dinner") || lower.contains("pizza") ||
            lower.contains("chipotle") || lower.contains("restaurant") {
            return categories.first { $0.name.localizedCaseInsensitiveContains("Food") } ?? categories.first
        }
        if lower.contains("rent") || lower.contains("hydro") || lower.contains("util") || lower.contains("electric") {
            return categories.first { $0.name.localizedCaseInsensitiveContains("Shelter") || $0.name.localizedCaseInsensitiveContains("Housing") } ?? categories.first
        }
        if lower.contains("netflix") || lower.contains("spotify") || lower.contains("apple") ||
            lower.contains("rogers") || lower.contains("freedom") || lower.contains("youtube") ||
            lower.contains("amazon") || lower.contains("canva") {
            return categories.first { $0.name.localizedCaseInsensitiveContains("Sub") } ?? categories.first
        }
        if lower.contains("visa") || lower.contains("loan") || lower.contains("debt") || lower.contains("credit") {
            return categories.first { $0.name.localizedCaseInsensitiveContains("Debt") } ?? categories.first
        }
        return categories.first { $0.name.localizedCaseInsensitiveContains("Random") || $0.name.localizedCaseInsensitiveContains("Lifestyle") } ?? categories.first
    }

    // MARK: - Simulators (Affordability & Debt Payoff)

    func affordabilityCheck(amount: Double, categoryId: UUID? = nil) -> AffordabilityResult {
        let currentDaily = safeToSpendToday
        let remainingAfter = (totalBudgetLimit - totalExpense) - amount
        let newDaily = max(0, remainingAfter) / Double(daysRemainingInMonth)
        let catRemainingAfter = categoryId.map { remainingForCategory(id: $0) - amount }
        let projectedSavingsAfter = planProjectedSavings - amount

        let categorySafe = (catRemainingAfter ?? 0) >= 0
        let canAfford = remainingAfter >= 0 && (categoryId == nil || categorySafe)

        let headline: String
        let detail: String

        if canAfford && amount <= currentDaily * 2.5 {
            headline = "Yes — Fits Comfortably"
            detail = "Leaves \(max(0, remainingAfter).formattedCurrency) across your remaining \(daysRemainingInMonth) days (\(newDaily.formattedCurrency)/day)."
        } else if canAfford {
            headline = "Affordable, Tightens Daily Pace"
            detail = "You stay under your monthly cap, but your Safe-to-Spend drops from \(currentDaily.formattedCurrency) to \(newDaily.formattedCurrency)/day."
        } else {
            headline = "Over Budget Warning"
            detail = "This purchase exceeds your remaining limit by \(abs(min(remainingAfter, catRemainingAfter ?? remainingAfter)).formattedCurrency)."
        }

        return AffordabilityResult(
            canAffordSafely: canAfford,
            currentSafeToSpendToday: currentDaily,
            newSafeToSpendToday: newDaily,
            remainingBudgetAfter: remainingAfter,
            categoryRemainingAfter: catRemainingAfter,
            projectedSavingsAfter: projectedSavingsAfter,
            verdictHeadline: headline,
            verdictDetail: detail
        )
    }

    func simulateDebtPayoff(extraMonthlyPayment: Double, strategy: DebtPayoffStrategy) -> DebtPayoffSimulation {
        let baseline = runDebtSimulation(extraMonthly: 0, strategy: strategy)
        let accelerated = runDebtSimulation(extraMonthly: extraMonthlyPayment, strategy: strategy)
        return DebtPayoffSimulation(
            strategy: strategy,
            monthsToPayoff: accelerated.months,
            totalInterestPaid: accelerated.interest,
            baselineMonths: baseline.months,
            baselineInterest: baseline.interest,
            trajectory: accelerated.points
        )
    }

    private func runDebtSimulation(extraMonthly: Double, strategy: DebtPayoffStrategy) -> (months: Int, interest: Double, points: [DebtPayoffPoint]) {
        struct SimDebt {
            var balance: Double
            var minPayment: Double
            var apr: Double
        }

        var active = debts
            .filter { $0.totalBalance > 0 }
            .map { SimDebt(balance: $0.totalBalance, minPayment: max(10, $0.monthlyPayment), apr: $0.interestRateAPR) }

        guard !active.isEmpty else {
            return (0, 0, [DebtPayoffPoint(month: 0, remainingDebt: 0)])
        }

        var month = 0
        var totalInterest = 0.0
        var points: [DebtPayoffPoint] = [
            DebtPayoffPoint(month: 0, remainingDebt: active.reduce(0) { $0 + $1.balance })
        ]

        while active.contains(where: { $0.balance > 0.01 }) && month < 120 {
            month += 1

            switch strategy {
            case .avalanche:
                active.sort { $0.apr > $1.apr }
            case .snowball:
                active.sort { $0.balance < $1.balance }
            }

            for idx in active.indices where active[idx].balance > 0 {
                let monthlyInterest = active[idx].balance * (active[idx].apr / 100.0 / 12.0)
                active[idx].balance += monthlyInterest
                totalInterest += monthlyInterest
            }

            var snowballPool = extraMonthly

            for idx in active.indices {
                guard active[idx].balance > 0 else {
                    snowballPool += active[idx].minPayment
                    continue
                }
                let payment = min(active[idx].balance, active[idx].minPayment)
                active[idx].balance -= payment
                if active[idx].balance <= 0.01 {
                    snowballPool += (active[idx].minPayment - payment)
                    active[idx].balance = 0
                }
            }

            for idx in active.indices where active[idx].balance > 0 && snowballPool > 0 {
                let applied = min(active[idx].balance, snowballPool)
                active[idx].balance -= applied
                snowballPool -= applied
                if active[idx].balance <= 0.01 {
                    active[idx].balance = 0
                }
            }

            let remaining = active.reduce(0) { $0 + $1.balance }
            points.append(DebtPayoffPoint(month: month, remainingDebt: remaining))
        }

        return (month, totalInterest, points)
    }

    // MARK: - Wallet Cards CRUD

    func addCard(_ card: WalletCard) {
        cards.append(card)
    }

    func updateCard(_ card: WalletCard) {
        if let idx = cards.firstIndex(where: { $0.id == card.id }) {
            cards[idx] = card
        }
    }

    func deleteCard(id: UUID) {
        cards.removeAll { $0.id == id }
    }

    // MARK: - Direct Bank Connections & Enriched Feed Ingestion

    func addBankConnection(_ connection: BankConnection, alsoCreateWalletCard: Bool = false) {
        var finalConnection = connection
        if alsoCreateWalletCard && finalConnection.linkedCardId == nil {
            let newCard = WalletCard(
                nickname: connection.accountNickname,
                issuer: connection.institutionName,
                network: connection.accountType == .credit ? .visa : .interacDebit,
                last4: connection.accountMask,
                isCredit: connection.accountType.isCreditLiability,
                creditLimit: connection.accountType.isCreditLiability ? max(2500, connection.currentBalance * 2) : 0,
                currentBalance: connection.currentBalance,
                apr: connection.accountType.isCreditLiability ? 19.99 : 0,
                cashbackPercent: connection.accountType.isCreditLiability ? 1.5 : 0,
                isApplePayLinked: false,
                colorStartHex: connection.accentHex,
                colorEndHex: "140726"
            )
            cards.append(newCard)
            finalConnection.linkedCardId = newCard.id
        }
        bankConnections.append(finalConnection)
    }

    func updateBankConnection(_ connection: BankConnection) {
        if let idx = bankConnections.firstIndex(where: { $0.id == connection.id }) {
            bankConnections[idx] = connection
        }
    }

    func deleteBankConnection(id: UUID) {
        bankConnections.removeAll { $0.id == id }
    }

    @discardableResult
    func ingestBankTransactions(_ incoming: [AppTransaction], for connectionId: UUID, updatedBalance: Double? = nil) -> Int {
        var addedCount = 0
        for item in incoming {
            let alreadyExists = transactions.contains { existing in
                if let refA = existing.bankReferenceId, let refB = item.bankReferenceId, !refA.isEmpty, refA == refB {
                    return true
                }
                let sameAmount = abs(existing.amount - item.amount) < 0.0005
                let closeDate = abs(existing.date.timeIntervalSince(item.date)) < 90
                let sameTitle = existing.title.caseInsensitiveCompare(item.title) == .orderedSame
                return sameAmount && closeDate && sameTitle && existing.bankConnectionId == connectionId
            }
            guard !alreadyExists else { continue }

            var enriched = item
            enriched.bankConnectionId = connectionId
            if categories.contains(where: { $0.id == enriched.categoryId }) == false {
                enriched.categoryId = (suggestedCategory(forTitle: enriched.title) ?? categories.first)?.id ?? UUID()
            }
            transactions.insert(enriched, at: 0)
            addedCount += 1
        }

        if let idx = bankConnections.firstIndex(where: { $0.id == connectionId }) {
            bankConnections[idx].lastSyncedAt = Date()
            if let updatedBalance {
                bankConnections[idx].currentBalance = updatedBalance
                if let cardId = bankConnections[idx].linkedCardId,
                   let cIdx = cards.firstIndex(where: { $0.id == cardId }) {
                    cards[cIdx].currentBalance = updatedBalance
                }
            }
        }
        transactions.sort { $0.date > $1.date }
        return addedCount
    }

    func syncBankConnectionNow(_ connection: BankConnection) async -> (added: Int, message: String) {
        let batch = await BankFeedService.syncConnection(
            connection,
            categories: categories,
            categoryResolver: { [weak self] title in
                self?.suggestedCategory(forTitle: title)
            }
        )
        let added = ingestBankTransactions(batch.transactions, for: connection.id, updatedBalance: batch.reportedBalance)
        if added == 0 {
            return (0, "\(connection.institutionName) is up to date — no duplicate entries added.")
        }
        return (added, "\(batch.summaryMessage) (\(added) new)")
    }

    func importBankStatement(url: URL, connectionId: UUID? = nil) -> (added: Int, message: String) {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess { url.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: url),
              let rawText = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            return (0, "Unable to read statement file.")
        }

        let targetConn: BankConnection
        if let connectionId, let existing = bankConnections.first(where: { $0.id == connectionId }) {
            targetConn = existing
        } else if let first = bankConnections.first {
            targetConn = first
        } else {
            let created = BankConnection(
                institutionName: "Imported Bank Statement",
                accountNickname: url.deletingPathExtension().lastPathComponent,
                accountType: .checking,
                accountMask: "FILE",
                provider: .statementUpload,
                currencyCode: activeProfile?.currency.rawValue ?? "CAD",
                currentBalance: 0
            )
            addBankConnection(created)
            targetConn = created
        }

        let batch = BankFeedService.parseStatementData(
            rawText,
            fileExtension: url.pathExtension,
            connection: targetConn,
            categories: categories,
            categoryResolver: { [weak self] title in
                self?.suggestedCategory(forTitle: title)
            }
        )
        let added = ingestBankTransactions(batch.transactions, for: targetConn.id, updatedBalance: batch.reportedBalance)
        return (added, "\(batch.summaryMessage) (\(added) new)")
    }

    var totalBankCashBalances: Double {
        bankConnections.filter { !$0.accountType.isCreditLiability }.reduce(0) { $0 + $1.currentBalance }
    }

    func recordNetWorthSnapshot() {
        netWorthHistory.append(
            NetWorthSnapshot(date: Date(), totalAssets: totalAssets, totalLiabilities: totalLiabilities)
        )
    }

    // MARK: - Family & Bill Splitting CRUD

    func addFamilyMember(_ member: FamilyMember) {
        familyMembers.append(member)
    }

    func updateFamilyMember(_ member: FamilyMember) {
        if let idx = familyMembers.firstIndex(where: { $0.id == member.id }) {
            familyMembers[idx] = member
        }
    }

    func deleteFamilyMember(id: UUID) {
        familyMembers.removeAll { $0.id == id }
    }

    func createBillSplit(_ split: SharedBillSplit, logExpenseTransaction: Bool = false) {
        var finalSplit = split
        if logExpenseTransaction {
            let catId = categories.first(where: { $0.name.localizedCaseInsensitiveContains(split.categoryName) })?.id
                ?? categories.first?.id
                ?? UUID()
            let tx = AppTransaction(
                title: "\(split.title) (Split)",
                amount: split.totalAmount,
                type: .expense,
                categoryId: catId,
                date: split.date,
                notes: "Split with \(split.shares.map(\.memberName).joined(separator: ", "))",
                paymentMethod: .card,
                splitId: split.id
            )
            addTransaction(tx)
            finalSplit.linkedTransactionId = tx.id
        }
        billSplits.insert(finalSplit, at: 0)
    }

    func toggleSplitSharePaid(splitId: UUID, shareId: UUID) {
        guard let sIdx = billSplits.firstIndex(where: { $0.id == splitId }),
              let pIdx = billSplits[sIdx].shares.firstIndex(where: { $0.id == shareId }) else { return }

        billSplits[sIdx].shares[pIdx].isPaid.toggle()
        let share = billSplits[sIdx].shares[pIdx]
        if share.isPaid {
            let catId = categories.first?.id ?? UUID()
            let reimbursement = AppTransaction(
                title: "Split Repaid: \(share.memberName)",
                amount: share.shareAmount,
                type: .income,
                categoryId: catId,
                date: Date(),
                notes: "Settled share for \(billSplits[sIdx].title)",
                paymentMethod: .eTransfer,
                splitId: splitId
            )
            addTransaction(reimbursement)
        }
    }

    func deleteBillSplit(id: UUID) {
        billSplits.removeAll { $0.id == id }
    }

    // MARK: - Business Workspace: Team, Expense Claims, Boss Approvals & Invoicing

    var pendingExpenseClaimsCount: Int {
        expenseClaims.filter { $0.status == .pending }.count
    }

    var businessTeamBurnTotal: Double {
        businessMembers.reduce(0) { $0 + $1.spentThisMonth }
    }

    var businessTeamSpendLimitTotal: Double {
        businessMembers.reduce(0) { $0 + $1.monthlySpendLimit }
    }

    var businessOutstandingReceivables: Double {
        businessInvoices
            .filter { $0.status == .sent || $0.status == .overdue }
            .reduce(0) { $0 + $1.totalWithTax }
    }

    var businessPaidInvoicesTotal: Double {
        businessInvoices
            .filter { $0.status == .paid }
            .reduce(0) { $0 + $1.totalWithTax }
    }

    var businessTaxCollectedReserve: Double {
        let invoiceTax = businessInvoices
            .filter { $0.status == .paid }
            .reduce(0) { $0 + $1.taxAmount }
        if invoiceTax > 0 { return invoiceTax }
        return max(0, totalIncome) * max(0, businessTaxRatePercent) / 100.0
    }

    func addBusinessMember(_ member: BusinessTeamMember) {
        businessMembers.append(member)
    }

    func updateBusinessMember(_ member: BusinessTeamMember) {
        if let idx = businessMembers.firstIndex(where: { $0.id == member.id }) {
            businessMembers[idx] = member
        }
    }

    func deleteBusinessMember(id: UUID) {
        if activeBusinessMemberView?.id == id {
            activeBusinessMemberView = nil
        }
        businessMembers.removeAll { $0.id == id }
    }

    func submitExpenseClaim(_ claim: BusinessExpenseClaim) {
        expenseClaims.insert(claim, at: 0)
    }

    func approveExpenseClaim(id: UUID, reviewerName: String? = nil) {
        guard canApproveExpenses else { return }
        guard let idx = expenseClaims.firstIndex(where: { $0.id == id }) else { return }
        guard expenseClaims[idx].status != .approved else { return }

        var claim = expenseClaims[idx]
        claim.status = .approved
        claim.reviewedByName = reviewerName ?? activeBusinessMemberView?.name ?? activeProfile?.displayName ?? "Executive"
        claim.reviewedAt = Date()

        if let memberId = claim.memberId,
           let mIdx = businessMembers.firstIndex(where: { $0.id == memberId }) {
            businessMembers[mIdx].spentThisMonth += claim.amount
        }

        if claim.linkedTransactionId == nil {
            let catId = categories.first(where: {
                $0.name.localizedCaseInsensitiveContains(claim.categoryName)
            })?.id ?? suggestedCategory(forTitle: claim.title)?.id ?? categories.first?.id ?? UUID()

            let tx = AppTransaction(
                title: "\(claim.title) • \(claim.submitterName)",
                amount: claim.amount,
                type: .expense,
                categoryId: catId,
                date: Date(),
                notes: "Approved expense claim (\(claim.department)) by \(claim.reviewedByName ?? "Boss")",
                paymentMethod: .card,
                tags: ["business-claim", claim.department.lowercased()]
            )
            addTransaction(tx)
            claim.linkedTransactionId = tx.id
        }

        expenseClaims[idx] = claim
    }

    func rejectExpenseClaim(id: UUID, reviewerName: String? = nil) {
        guard canApproveExpenses else { return }
        guard let idx = expenseClaims.firstIndex(where: { $0.id == id }) else { return }
        expenseClaims[idx].status = .rejected
        expenseClaims[idx].reviewedByName = reviewerName ?? activeBusinessMemberView?.name ?? activeProfile?.displayName ?? "Executive"
        expenseClaims[idx].reviewedAt = Date()
    }

    func deleteExpenseClaim(id: UUID) {
        expenseClaims.removeAll { $0.id == id }
    }

    func addBusinessInvoice(_ invoice: BusinessInvoice) {
        businessInvoices.insert(invoice, at: 0)
    }

    func updateBusinessInvoice(_ invoice: BusinessInvoice) {
        if let idx = businessInvoices.firstIndex(where: { $0.id == invoice.id }) {
            businessInvoices[idx] = invoice
        }
    }

    func markInvoicePaid(id: UUID) {
        guard let idx = businessInvoices.firstIndex(where: { $0.id == id }) else { return }
        guard businessInvoices[idx].status != .paid else { return }
        businessInvoices[idx].status = .paid

        let inv = businessInvoices[idx]
        if inv.linkedTransactionId == nil {
            let catId = categories.first?.id ?? UUID()
            let tx = AppTransaction(
                title: "\(inv.invoiceNumber) • \(inv.clientName)",
                amount: inv.totalWithTax,
                type: .income,
                categoryId: catId,
                date: Date(),
                notes: "Invoice settled (\(inv.projectTitle)) • VAT/Tax: \(inv.taxAmount.formattedCurrency(localeIdentifier: activeLocaleIdentifier))",
                paymentMethod: .eTransfer,
                tags: ["invoice", "business-revenue"]
            )
            addTransaction(tx)
            businessInvoices[idx].linkedTransactionId = tx.id
        }
    }

    func deleteBusinessInvoice(id: UUID) {
        businessInvoices.removeAll { $0.id == id }
    }

    func seedSampleBusinessData() {
        let boss = BusinessTeamMember(
            name: activeProfile?.displayName ?? "Executive Lead",
            department: "Leadership",
            role: .boss,
            avatarEmoji: "👔",
            monthlySpendLimit: 5000,
            spentThisMonth: 420,
            pinCode: "0000",
            colorHex: AccountRole.boss.badgeColorHex
        )
        let manager = BusinessTeamMember(
            name: "Nadia Al-Harthi",
            department: "Finance & Ops",
            role: .manager,
            avatarEmoji: "📊",
            monthlySpendLimit: 2500,
            spentThisMonth: 640,
            pinCode: "1111",
            colorHex: AccountRole.manager.badgeColorHex
        )
        let employee = BusinessTeamMember(
            name: "Tariq Salim",
            department: "Engineering",
            role: .employee,
            avatarEmoji: "🧑‍💻",
            monthlySpendLimit: 800,
            spentThisMonth: 195,
            pinCode: "2222",
            colorHex: AccountRole.employee.badgeColorHex
        )
        if businessMembers.isEmpty {
            businessMembers = [boss, manager, employee]
        }
        if expenseClaims.isEmpty {
            expenseClaims = [
                BusinessExpenseClaim(
                    memberId: employee.id,
                    submitterName: employee.name,
                    department: employee.department,
                    title: "Cloud & API Infrastructure",
                    merchant: "Apple Developer / AWS",
                    amount: 149.00,
                    taxAmount: 7.45,
                    categoryName: "Software & Cloud",
                    notes: "Production deployment & certificates",
                    status: .pending
                ),
                BusinessExpenseClaim(
                    memberId: manager.id,
                    submitterName: manager.name,
                    department: manager.department,
                    title: "Client Kickoff Lunch",
                    merchant: "Muscat Harbor Café",
                    amount: 64.50,
                    taxAmount: 3.23,
                    categoryName: "Travel & Client Meetings",
                    notes: "Q4 enterprise onboarding",
                    status: .pending
                )
            ]
        }
        if businessInvoices.isEmpty {
            businessInvoices = [
                BusinessInvoice(
                    invoiceNumber: "INV-2026-041",
                    clientName: "Al Noor Logistics LLC",
                    projectTitle: "Mobile Fleet Dashboard",
                    subtotalAmount: 2400.00,
                    taxRatePercent: businessTaxRatePercent,
                    status: .sent,
                    notes: "Net 14 terms"
                ),
                BusinessInvoice(
                    invoiceNumber: "INV-2026-039",
                    clientName: "Cedar Digital Studio",
                    projectTitle: "iOS Retainer — Sprint 3",
                    subtotalAmount: 1800.00,
                    taxRatePercent: businessTaxRatePercent,
                    status: .paid,
                    notes: "Settled via bank transfer"
                )
            ]
        }
        if workspaceMode != .business {
            setWorkspaceMode(.business)
        }
    }

    // MARK: - Bill Payment & CRUD

    func toggleBillPaid(_ bill: MonthlyBill) {
        if let idx = monthlyBills.firstIndex(where: { $0.id == bill.id }) {
            monthlyBills[idx].isPaidThisMonth.toggle()

            if monthlyBills[idx].isPaidThisMonth {
                let categoryId = categories.first(where: {
                    bill.group == "Shelter" ? ($0.name.contains("Shelter") || $0.name.contains("Housing")) : $0.name.contains("Subscriptions")
                })?.id ?? categories.first?.id ?? UUID()

                let tx = AppTransaction(
                    title: bill.name,
                    amount: bill.amount,
                    type: .expense,
                    categoryId: categoryId,
                    date: Date(),
                    notes: bill.reimbursement > 0 ? "Reimbursement due: \(bill.reimbursement.formattedCurrency)" : "Monthly Bill",
                    isRecurring: true,
                    paymentMethod: .card
                )
                addTransaction(tx)
            }
        }
    }

    func addBill(_ bill: MonthlyBill) {
        monthlyBills.append(bill)
    }

    func updateBill(_ bill: MonthlyBill) {
        if let idx = monthlyBills.firstIndex(where: { $0.id == bill.id }) {
            monthlyBills[idx] = bill
        }
    }

    func deleteBill(id: UUID) {
        monthlyBills.removeAll { $0.id == id }
    }

    func resetAllBillsPaidStatus() {
        for idx in monthlyBills.indices {
            monthlyBills[idx].isPaidThisMonth = false
        }
        for idx in debts.indices {
            debts[idx].isPaidThisMonth = false
        }
        for idx in familyMembers.indices {
            familyMembers[idx].spentThisMonth = 0
        }
    }

    // MARK: - Debts CRUD

    func addDebt(_ debt: DebtItem) {
        debts.append(debt)
    }

    func updateDebt(_ debt: DebtItem) {
        if let idx = debts.firstIndex(where: { $0.id == debt.id }) {
            debts[idx] = debt
        }
    }

    func deleteDebt(id: UUID) {
        debts.removeAll { $0.id == id }
    }

    func payDebtToLedger(_ debt: DebtItem) {
        let debtCatId = categories.first(where: { $0.name.localizedCaseInsensitiveContains("Debt") })?.id
            ?? categories.first?.id
            ?? UUID()

        let tx = AppTransaction(
            title: debt.name,
            amount: debt.monthlyPayment,
            type: .expense,
            categoryId: debtCatId,
            date: Date(),
            notes: "Monthly debt payment",
            isRecurring: true,
            paymentMethod: .eTransfer
        )
        addTransaction(tx)

        if let idx = debts.firstIndex(where: { $0.id == debt.id }) {
            debts[idx].isPaidThisMonth = true
            debts[idx].totalBalance = max(0, debts[idx].totalBalance - debt.monthlyPayment)
        }
    }

    // MARK: - Income CRUD

    func addIncomeSource(_ source: IncomeSource) {
        incomeSources.append(source)
    }

    func updateIncomeSource(_ source: IncomeSource) {
        if let idx = incomeSources.firstIndex(where: { $0.id == source.id }) {
            incomeSources[idx] = source
        }
    }

    func deleteIncomeSource(id: UUID) {
        incomeSources.removeAll { $0.id == id }
    }

    // MARK: - Savings Goals CRUD

    func addSavingsGoal(_ goal: SavingsGoal) {
        savingsGoals.append(goal)
    }

    func updateSavingsGoal(_ goal: SavingsGoal) {
        if let idx = savingsGoals.firstIndex(where: { $0.id == goal.id }) {
            savingsGoals[idx] = goal
        }
    }

    func deleteSavingsGoal(id: UUID) {
        savingsGoals.removeAll { $0.id == id }
    }

    func contributeToGoal(id: UUID, amount: Double) {
        guard amount > 0, let idx = savingsGoals.firstIndex(where: { $0.id == id }) else { return }
        savingsGoals[idx].currentAmount += amount
    }

    // MARK: - Transaction & Category Management

    func addTransaction(_ t: AppTransaction) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
            transactions.insert(t, at: 0)
        }
        applyCardBalanceDelta(for: t, multiplier: 1.0)
    }

    func updateTransaction(_ t: AppTransaction) {
        if let idx = transactions.firstIndex(where: { $0.id == t.id }) {
            let oldTx = transactions[idx]
            applyCardBalanceDelta(for: oldTx, multiplier: -1.0)
            transactions[idx] = t
            applyCardBalanceDelta(for: t, multiplier: 1.0)
        }
    }

    func deleteTransaction(id: UUID) {
        if let existing = transactions.first(where: { $0.id == id }) {
            applyCardBalanceDelta(for: existing, multiplier: -1.0)
        }
        withAnimation(.easeInOut(duration: 0.25)) {
            transactions.removeAll { $0.id == id }
        }
    }

    private func applyCardBalanceDelta(for tx: AppTransaction, multiplier: Double) {
        guard let cardId = tx.cardId,
              let idx = cards.firstIndex(where: { $0.id == cardId }) else { return }
        let delta = tx.amount * multiplier
        if cards[idx].isCredit {
            if tx.type == .expense {
                cards[idx].currentBalance = max(0, cards[idx].currentBalance + delta)
            } else {
                cards[idx].currentBalance = max(0, cards[idx].currentBalance - delta)
            }
        } else {
            if tx.type == .expense {
                cards[idx].currentBalance = max(0, cards[idx].currentBalance - delta)
            } else {
                cards[idx].currentBalance = max(0, cards[idx].currentBalance + delta)
            }
        }
    }

    func addCategory(name: String, limit: Double, colorHex: String, icon: String, isEssential: Bool = false) {
        let newCat = BudgetCategory(name: name, budgetLimit: limit, colorHex: colorHex, iconName: icon, isEssential: isEssential)
        categories.append(newCat)
    }

    func updateCategory(_ category: BudgetCategory) {
        if let idx = categories.firstIndex(where: { $0.id == category.id }) {
            categories[idx] = category
        }
    }

    func deleteCategory(id: UUID) {
        categories.removeAll { $0.id == id }
    }

    // MARK: - Reset, Export & Backup

    func resetToExcelBlueprint() {
        withAnimation {
            categories = defaultExcelCategories
            monthlyBills = defaultExcelBills
            incomeSources = defaultExcelIncome
            debts = defaultExcelDebts
            cards = defaultOwnerCards
            bankConnections = []
            transactions = []
            billSplits = []
        }
    }

    func resetToFresh() {
        if activeProfile?.isSeededWithBlueprint == true {
            resetToExcelBlueprint()
        } else if let activeProfileId {
            let fresh = makeFreshBundle(for: activeProfileId, includeStarterCategories: true)
            withAnimation {
                categories = fresh.categories
                monthlyBills = fresh.monthlyBills
                incomeSources = fresh.incomeSources
                debts = fresh.debts
                cards = fresh.cards
                bankConnections = []
                transactions = []
                billSplits = []
            }
        }
    }

    func clearAllTransactions() {
        withAnimation {
            transactions.removeAll()
        }
    }

    func exportTransactionsCSV() -> String {
        var rows = ["Date,Title,Type,Amount,Category,PaymentMethod,CardLast4,Location,Latitude,Longitude,Recurring,Notes,SourceChannel,Institution,BankReference,MCC,Status,StatementDescriptor"]
        let iso = ISO8601DateFormatter()
        for tx in transactions {
            let catName = category(for: tx.categoryId)?.name ?? "Uncategorized"
            let last4 = card(for: tx.cardId)?.last4 ?? ""
            let fields: [String] = [
                iso.string(from: tx.date),
                escapeCSV(tx.title),
                tx.type.rawValue,
                String(format: "%.2f", tx.amount),
                escapeCSV(catName),
                escapeCSV(tx.paymentMethod.rawValue),
                last4,
                escapeCSV(tx.locationName ?? ""),
                tx.latitude.map { String(format: "%.5f", $0) } ?? "",
                tx.longitude.map { String(format: "%.5f", $0) } ?? "",
                tx.isRecurring ? "Yes" : "No",
                escapeCSV(tx.notes ?? ""),
                escapeCSV(tx.sourceChannel.rawValue),
                escapeCSV(tx.institutionName ?? ""),
                escapeCSV(tx.bankReferenceId ?? ""),
                escapeCSV(tx.merchantCategoryCode ?? ""),
                escapeCSV(tx.clearingStatus ?? ""),
                escapeCSV(tx.statementDescriptor ?? "")
            ]
            rows.append(fields.joined(separator: ","))
        }
        return rows.joined(separator: "\n")
    }

    private func escapeCSV(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    func exportBackupJSON() -> Data? {
        let archive = BudgetBackupArchive(
            exportedAt: Date(),
            appVersion: "3.5",
            accountName: activeProfile?.displayName,
            workspaceMode: workspaceMode,
            categories: categories,
            transactions: transactions,
            monthlyBills: monthlyBills,
            incomeSources: incomeSources,
            debts: debts,
            savingsGoals: savingsGoals,
            cards: cards,
            bankConnections: bankConnections,
            familyMembers: familyMembers,
            billSplits: billSplits,
            businessMembers: businessMembers,
            expenseClaims: expenseClaims,
            businessInvoices: businessInvoices,
            businessTaxRatePercent: businessTaxRatePercent
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(archive)
    }

    @discardableResult
    func importBackupJSON(from data: Data) -> Bool {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let archive = try? decoder.decode(BudgetBackupArchive.self, from: data) else {
            return false
        }
        withAnimation {
            if let mode = archive.workspaceMode { workspaceMode = mode }
            categories = archive.categories
            transactions = archive.transactions
            monthlyBills = archive.monthlyBills
            incomeSources = archive.incomeSources
            debts = archive.debts
            savingsGoals = archive.savingsGoals
            if let importedCards = archive.cards { cards = importedCards }
            if let importedBanks = archive.bankConnections { bankConnections = importedBanks }
            if let importedFamily = archive.familyMembers { familyMembers = importedFamily }
            if let importedSplits = archive.billSplits { billSplits = importedSplits }
            if let importedTeam = archive.businessMembers { businessMembers = importedTeam }
            if let importedClaims = archive.expenseClaims { expenseClaims = importedClaims }
            if let importedInvoices = archive.businessInvoices { businessInvoices = importedInvoices }
            if let importedTax = archive.businessTaxRatePercent { businessTaxRatePercent = importedTax }
        }
        return true
    }

    // MARK: - Widget & Live Activity Sync

    func syncPendingWidgetActions() {
        let pending = BudgetSharedBridge.drainPendingActions()
        guard !pending.isEmpty else { return }

        for action in pending {
            switch action.kind {
            case .logTransaction:
                let title = action.title ?? "Widget Quick Log"
                let amount = action.amount ?? 0
                guard amount > 0 else { continue }
                let resolvedCatId: UUID = {
                    if let cid = action.categoryId, categories.contains(where: { $0.id == cid }) {
                        return cid
                    }
                    if let hint = action.categoryNameHint,
                       let match = categories.first(where: { $0.name.localizedCaseInsensitiveContains(hint) }) {
                        return match.id
                    }
                    return suggestedCategory(forTitle: title)?.id ?? categories.first?.id ?? UUID()
                }()
                let tx = AppTransaction(
                    id: action.id,
                    title: title,
                    amount: amount,
                    type: (action.isIncome ?? false) ? .income : .expense,
                    categoryId: resolvedCatId,
                    date: action.createdAt,
                    notes: action.notes ?? "Logged from Widget",
                    isRecurring: false,
                    paymentMethod: .applePay,
                    cardId: cards.first(where: { $0.isApplePayLinked })?.id
                )
                if !transactions.contains(where: { $0.id == tx.id }) {
                    transactions.insert(tx, at: 0)
                    applyCardBalanceDelta(for: tx, multiplier: 1.0)
                }

            case .markBillPaid:
                if let billId = action.targetEntityId,
                   let bill = monthlyBills.first(where: { $0.id == billId }),
                   !bill.isPaidThisMonth {
                    toggleBillPaid(bill)
                }

            case .boostSavingsGoal:
                if let goalId = action.targetEntityId {
                    contributeToGoal(id: goalId, amount: action.amount ?? 25)
                }
            }
        }
    }

    func buildWidgetSnapshot() -> WidgetBudgetSnapshot {
        let catSnapshots = categories.map { cat in
            WidgetCategorySnapshot(
                id: cat.id,
                name: cat.name,
                budgetLimit: cat.budgetLimit,
                spent: spentForCategory(id: cat.id),
                colorHex: cat.colorHex,
                iconName: cat.iconName
            )
        }

        let billSnapshots = monthlyBills
            .sorted { $0.dayOfMonth < $1.dayOfMonth }
            .map { bill in
                WidgetBillSnapshot(
                    id: bill.id,
                    name: bill.name,
                    amount: bill.amount,
                    reimbursement: bill.reimbursement,
                    dayOfMonth: bill.dayOfMonth,
                    group: bill.group,
                    isPaidThisMonth: bill.isPaidThisMonth,
                    iconName: bill.iconName,
                    colorHex: bill.colorHex
                )
            }

        let goalSnapshots = savingsGoals.map { goal in
            WidgetGoalSnapshot(
                id: goal.id,
                name: goal.name,
                currentAmount: goal.currentAmount,
                targetAmount: goal.targetAmount,
                iconName: goal.iconName,
                colorHex: goal.colorHex
            )
        }

        let txSnapshots = transactions.prefix(8).map { tx in
            let cat = category(for: tx.categoryId)
            return WidgetTransactionSnapshot(
                id: tx.id,
                title: tx.title,
                amount: tx.amount,
                isIncome: tx.type == .income,
                categoryName: cat?.name ?? "General",
                categoryColorHex: cat?.colorHex ?? "7C3AED",
                categoryIcon: cat?.iconName ?? "cart.fill",
                date: tx.date
            )
        }

        return WidgetBudgetSnapshot(
            netBalance: netBalance,
            totalIncome: totalIncome,
            totalExpense: totalExpense,
            totalBudgetLimit: totalBudgetLimit,
            planTotalIncome: planTotalIncome,
            planFixedBills: planFixedBills,
            planTotalDebt: planTotalDebt,
            planProjectedSavings: planProjectedSavings,
            todaySpend: todaySpend,
            safeToSpendToday: safeToSpendToday,
            projectedMonthEndSpend: projectedMonthEndSpend,
            daysRemainingInMonth: daysRemainingInMonth,
            categories: catSnapshots,
            upcomingBills: billSnapshots,
            savingsGoals: goalSnapshots,
            recentTransactions: txSnapshots,
            dailySpendSeries: last7DaysSpendSeries,
            lastUpdated: Date()
        )
    }

    func syncExternalSurfaces() {
        guard !isHydrating else { return }
        if let currency = activeProfile?.currency {
            ActiveCurrencyConfig.localeIdentifier = currency.localeIdentifier
            BudgetSharedBridge.setActiveCurrency(code: currency.rawValue, localeIdentifier: currency.localeIdentifier)
        }
        let snapshot = buildWidgetSnapshot()
        BudgetSharedBridge.saveSnapshot(snapshot)

        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadAllTimelines()
        #if os(iOS) || os(visionOS)
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
        #endif

        updateActiveLiveActivity()
    }

    // MARK: - Live Activity Control (Dynamic Island & Lock Screen)

    func refreshLiveActivityState() {
        #if canImport(ActivityKit) && os(iOS)
        isLiveActivityActive = !Activity<BudgetCycleAttributes>.activities.isEmpty
        #endif
    }

    func startLiveActivity() {
        #if canImport(ActivityKit) && os(iOS)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            isLiveActivityActive = false
            liveActivityBannerIsError = true
            liveActivityBannerMessage = "Live Activities are turned off in iPhone Settings → BUDget."
            return
        }
        let monthFmt = DateFormatter()
        monthFmt.dateFormat = "MMMM yyyy"
        let attributes = BudgetCycleAttributes(monthTitle: monthFmt.string(from: Date()))
        let state = makeLiveActivityState()

        if let existing = Activity<BudgetCycleAttributes>.activities.first {
            Task {
                await existing.update(ActivityContent(state: state, staleDate: nil))
            }
            isLiveActivityActive = true
            liveActivityBannerIsError = false
            liveActivityBannerMessage = "Live Pulse synced — swipe Home or lock screen to see your Dynamic Island."
            return
        }

        do {
            _ = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            )
            isLiveActivityActive = true
            liveActivityBannerIsError = false
            liveActivityBannerMessage = "Dynamic Island Live Pulse active — swipe Home or lock screen to view."
        } catch {
            isLiveActivityActive = false
            liveActivityBannerIsError = true
            liveActivityBannerMessage = "Live Activity unavailable: \(error.localizedDescription)"
        }
        #endif
    }

    func stopLiveActivity() {
        #if canImport(ActivityKit) && os(iOS)
        let finalState = makeLiveActivityState()
        isLiveActivityActive = false
        liveActivityBannerIsError = false
        liveActivityBannerMessage = "Dynamic Island Live Pulse paused."
        Task {
            for activity in Activity<BudgetCycleAttributes>.activities {
                await activity.end(ActivityContent(state: finalState, staleDate: nil), dismissalPolicy: .immediate)
            }
            isLiveActivityActive = false
        }
        #endif
    }

    private func updateActiveLiveActivity() {
        #if canImport(ActivityKit) && os(iOS)
        guard !Activity<BudgetCycleAttributes>.activities.isEmpty else {
            isLiveActivityActive = false
            return
        }
        let state = makeLiveActivityState()
        Task {
            for activity in Activity<BudgetCycleAttributes>.activities {
                await activity.update(ActivityContent(state: state, staleDate: nil))
            }
        }
        isLiveActivityActive = true
        #endif
    }

    #if canImport(ActivityKit) && os(iOS)
    private func makeLiveActivityState() -> BudgetCycleAttributes.ContentState {
        let nextBill = upcomingUnpaidBills.first
        return BudgetCycleAttributes.ContentState(
            safeToSpendToday: safeToSpendToday,
            todaySpend: todaySpend,
            totalSpent: totalExpense,
            totalBudgetLimit: totalBudgetLimit,
            netBalance: netBalance,
            nextBillName: nextBill?.name,
            nextBillDays: nextBill?.daysUntilDue(),
            updatedAt: Date()
        )
    }
    #endif

    // MARK: - Deep Link & Apple Pay / Shortcuts URL Scheme Handler

    func handleIncomingURL(_ url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true) else {
            return
        }

        let host = components.host ?? ""
        let path = components.path

        if host == "tab" {
            let tabSlug = path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
            switch tabSlug {
            case "dashboard": requestedTabIndex = 0
            case "plan", "family", "business": requestedTabIndex = 1
            case "ledger", "map": requestedTabIndex = 2
            case "budgets", "wallet", "cards": requestedTabIndex = 3
            case "insights", "wealth": requestedTabIndex = 4
            case "add": shouldOpenAddTransaction = true
            default: break
            }
            return
        }

        if host == "ai-coach" || path == "/ai-coach" {
            shouldOpenAICoach = true
            return
        }

        if host == "settings" || path == "/settings" {
            shouldOpenSettings = true
            return
        }

        // budgetapp://add?amount=12.50&title=Tim%20Hortons&location=Oakville&card=1234
        guard host == "add" || path == "/add" else { return }

        var amount: Double = 0.0
        var title: String = "Apple Pay Purchase"
        var location: String? = nil
        var cardHint: String? = nil
        var lat: Double? = nil
        var lng: Double? = nil

        for item in components.queryItems ?? [] {
            if item.name == "amount", let val = item.value, let dVal = Double(val) {
                amount = dVal
            } else if item.name == "title" || item.name == "merchant" || item.name == "name", let val = item.value {
                title = val
            } else if item.name == "location" || item.name == "place", let val = item.value {
                location = val
            } else if item.name == "card" || item.name == "last4", let val = item.value {
                cardHint = val
            } else if item.name == "lat" || item.name == "latitude", let val = item.value, let dVal = Double(val) {
                lat = dVal
            } else if item.name == "lng" || item.name == "lon" || item.name == "longitude", let val = item.value, let dVal = Double(val) {
                lng = dVal
            }
        }

        let targetCategory = suggestedCategory(forTitle: title) ?? categories.first
        let matchedCardId = cardHint.flatMap { hint in
            cards.first(where: { $0.last4 == hint || $0.nickname.localizedCaseInsensitiveContains(hint) })?.id
        } ?? cards.first(where: { $0.isApplePayLinked })?.id

        let pending = AppTransaction(
            title: title,
            amount: amount,
            type: .expense,
            categoryId: targetCategory?.id ?? UUID(),
            date: Date(),
            locationName: location,
            latitude: lat,
            longitude: lng,
            notes: "Logged via Apple Pay / Shortcut",
            isRecurring: false,
            paymentMethod: .applePay,
            cardId: matchedCardId,
            sourceChannel: .applePay
        )

        self.pendingIncomingTransaction = pending
    }
}
