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

    var canDeleteActiveProfile: Bool {
        guard let activeProfile else { return false }
        return !seedDefaultOwnerAccounts || !Self.isHishamOwnerUsername(activeProfile.username)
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

    @Published var merchantRules: [MerchantRule] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var friends: [FriendContact] = [] {
        didSet { persistActiveAccountState() }
    }

    @Published var outings: [OutingBudget] = [] {
        didSet { persistActiveAccountState() }
    }

    // MARK: - Security, Sync & UI Preferences

    @Published var appearanceMode: AppAppearanceMode = .auto {
        didSet {
            defaults.set(appearanceMode.rawValue, forKey: appearanceModeKey)
        }
    }

    @Published var appLanguage: AppLanguage = .english {
        didSet {
            H2L10n.currentLanguage = appLanguage
            defaults.set(appLanguage.rawValue, forKey: appLanguageKey)
        }
    }

    @Published var isPrivacyMode: Bool = false {
        didSet {
            if enableExternalSyncEffects {
                BudgetSharedBridge.setPrivacyModeEnabled(isPrivacyMode)
            }
            syncExternalSurfaces()
        }
    }

    @Published var isBiometricLockEnabled: Bool = false {
        didSet {
            defaults.set(isBiometricLockEnabled, forKey: biometricLockKey)
        }
    }

    @Published var billNotificationsEnabled: Bool = false {
        didSet {
            defaults.set(billNotificationsEnabled, forKey: billNotificationsKey)
        }
    }

    @Published var autoLocationTagEnabled: Bool = true {
        didSet {
            defaults.set(autoLocationTagEnabled, forKey: autoLocationKey)
        }
    }

    @Published var isLiveActivityActive: Bool = false
    @Published var liveActivityBannerMessage: String? = nil
    @Published var liveActivityBannerIsError: Bool = false

    // Deep link & Modal routing
    @Published var pendingIncomingTransaction: AppTransaction? = nil
    @Published var deepLinkErrorMessage: String? = nil
    @Published var requestedTabIndex: Int? = nil
    @Published var shouldOpenAddTransaction: Bool = false
    @Published var shouldOpenAICoach: Bool = false
    @Published var shouldOpenSettings: Bool = false

    // Legacy UserDefaults Keys (Migrated once when genuine v2 data exists)
    private let categoriesKey = "app_saved_categories_v2"
    private let transactionsKey = "app_saved_transactions_v2"
    private let billsKey = "app_saved_bills_v2"
    private let incomeKey = "app_saved_income_v2"
    private let debtsKey = "app_saved_debts_v2"
    private let savingsKey = "app_saved_savings_v2"
    private let legacyMigrationCompletedKey = "app_legacy_ud_migrated_v1"
    private let activeProfileStorageKey = "app_active_profile_id_v3"
    private let sessionSignedInKey = "app_active_session_signed_in_v3"
    private let biometricLockKey = "app_biometric_lock_v1"
    private let billNotificationsKey = "app_bill_notifications_v1"
    private let autoLocationKey = "app_auto_location_v1"
    private let appearanceModeKey = "app_appearance_mode_v1"
    private let appLanguageKey = "app_language_v1"
    private let deletedAccountIdsKey = "app_deleted_account_ids_v1"
    private let ownerAccountsSeededVersionKey = "h2_owner_accounts_seeded_v1"
    private let purgedFakeProfilesVersionKey = "h2_purged_fake_profiles_v1"

    private let database: BudgetDatabase
    private let defaults: UserDefaults
    private let enableExternalSyncEffects: Bool
    private let seedDefaultOwnerAccounts: Bool
    /// Tests only. Without it, owner accounts already on the device are kept but never created.
    private let ownerSeedPassword: String?
    private var accountUpdatedAt: Date = Date()
    private var isHydrating = true

    private static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    convenience init() {
        self.init(
            database: .shared,
            defaults: .standard,
            enableExternalSyncEffects: true,
            seedDefaultOwnerAccounts: true
        )
    }

    init(
        database: BudgetDatabase,
        defaults: UserDefaults = .standard,
        enableExternalSyncEffects: Bool = true,
        seedDefaultOwnerAccounts: Bool? = nil,
        ownerSeedPassword: String? = nil
    ) {
        self.database = database
        self.defaults = defaults
        self.enableExternalSyncEffects = enableExternalSyncEffects
        self.seedDefaultOwnerAccounts = seedDefaultOwnerAccounts ?? (enableExternalSyncEffects && !Self.isRunningUnitTests)
        self.ownerSeedPassword = ownerSeedPassword
        bootstrapAccountsAndDatabase()
        isHydrating = false
        if enableExternalSyncEffects {
            if !Self.isRunningUnitTests {
                configureSyncCallbacks()
                observeLiveActivityActions()
            }
            syncPendingWidgetActions()
        }
        syncExternalSurfaces()
        if enableExternalSyncEffects {
            refreshLiveActivityState()
        }
    }

    // MARK: - Bootstrap, Migration & Multi-Account Persistence

    private struct OwnerAccountSpec {
        let id: UUID
        let username: String
        let displayName: String
        let workspaceMode: WorkspaceMode
    }

    private static let hishamOwnerSpecs: [OwnerAccountSpec] = [
        OwnerAccountSpec(
            id: UUID(uuidString: "11111111-2222-4333-8444-000000000002")!,
            username: "h2",
            displayName: "Hisham Hisham",
            workspaceMode: .personal
        ),
        OwnerAccountSpec(
            id: UUID(uuidString: "11111111-2222-4333-8444-00000000002E")!,
            username: "h2e",
            displayName: "Hisham Hisham",
            workspaceMode: .family
        ),
        OwnerAccountSpec(
            id: UUID(uuidString: "11111111-2222-4333-8444-00000000002B")!,
            username: "h2b",
            displayName: "Hisham Hisham",
            workspaceMode: .business
        )
    ]

    private static let hishamOwnerUsernames: Set<String> = Set(hishamOwnerSpecs.map(\.username))

    private static func isHishamOwnerUsername(_ username: String) -> Bool {
        hishamOwnerUsernames.contains(username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    private static func isKnownAutomatedTestProfile(_ profile: UserAccountProfile) -> Bool {
        let email = profile.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if email.hasSuffix("@example.com") {
            return true
        }
        let username = profile.username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let displayName = profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if username == "jordan" && (displayName == "jordan lee" || displayName == "jordan" || displayName == "same currency save") {
            return true
        }
        if username == "alextest" || displayName == "alex test" {
            return true
        }
        if username == "tmorgan" && displayName == "taylor morgan" {
            return true
        }
        if username == "mcase" && displayName == "morgan case" {
            return true
        }
        if username == "crivera" && displayName == "casey rivera" {
            return true
        }
        if username == "customuser" && displayName == "taylor morgan" {
            return true
        }
        if username == "sarah" {
            return true
        }
        return false
    }

    private static func isLegacyBlueprintOrFakeProfile(_ profile: UserAccountProfile) -> Bool {
        let username = profile.username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if isHishamOwnerUsername(username) {
            return false
        }
        let email = profile.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if profile.isSeededWithBlueprint || username == "hisham" || email == "hisham@h2finance.ca" || username == "primary" {
            return true
        }
        return isKnownAutomatedTestProfile(profile) || isGenericTestOrDemoProfile(profile)
    }

    private static func isGenericTestOrDemoProfile(_ profile: UserAccountProfile) -> Bool {
        let username = profile.username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let displayName = profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let testTokens = ["test", "testing", "demo", "dummy", "sample", "fake"]
        if testTokens.contains(username) || testTokens.contains(displayName) {
            return true
        }
        if username.hasPrefix("test") || username.hasSuffix("test") || username.hasPrefix("demo") || username.hasPrefix("fake") {
            return true
        }
        if displayName.hasPrefix("test ") || displayName.hasSuffix(" test") || displayName.hasPrefix("demo ") || displayName.hasSuffix(" demo") || displayName.hasPrefix("fake ") {
            return true
        }
        return false
    }

    private func bootstrapAccountsAndDatabase() {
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
        isPrivacyMode = enableExternalSyncEffects ? BudgetSharedBridge.isPrivacyModeEnabled() : false
        isBiometricLockEnabled = defaults.bool(forKey: biometricLockKey)
        billNotificationsEnabled = defaults.bool(forKey: billNotificationsKey)
        if defaults.object(forKey: autoLocationKey) != nil {
            autoLocationTagEnabled = defaults.bool(forKey: autoLocationKey)
        }

        // 1. Pull profiles from SwiftData or Cross-Device Sync
        var loadedProfiles = database.fetchProfiles()
        if loadedProfiles.isEmpty,
           enableExternalSyncEffects,
           !Self.isRunningUnitTests,
           let cloudPacket = CrossDeviceSyncService.shared.pullLatestPacketFromCloudOrGroup(),
           !cloudPacket.profiles.isEmpty {
            let candidateProfiles = seedDefaultOwnerAccounts
                ? cloudPacket.profiles.filter { !Self.isLegacyBlueprintOrFakeProfile($0) }
                : cloudPacket.profiles
            loadedProfiles = candidateProfiles
            for p in candidateProfiles {
                database.saveProfile(p)
            }
            let keptCloudIds = Set(candidateProfiles.map(\.id))
            for b in cloudPacket.bundles where keptCloudIds.contains(b.accountId) {
                database.saveBundle(b)
            }
        }

        // 2. Migrate genuine legacy v2 UserDefaults data once (never seed personal defaults)
        if !seedDefaultOwnerAccounts, loadedProfiles.isEmpty, !defaults.bool(forKey: legacyMigrationCompletedKey) {
            if let migrated = migrateLegacyUserDefaultsIfPresent() {
                database.saveProfile(migrated.profile)
                database.saveBundle(migrated.bundle)
                loadedProfiles = [migrated.profile]
            }
            defaults.set(true, forKey: legacyMigrationCompletedKey)
        }

        // 3. Remove any fake, automated test, or legacy demo profiles so only Hisham's real accounts remain
        var didPurgeProfiles = false
        let initialSavedId = defaults.string(forKey: activeProfileStorageKey).flatMap(UUID.init(uuidString:))

        if seedDefaultOwnerAccounts && !loadedProfiles.isEmpty {
            let shouldRunInitialPurge = !defaults.bool(forKey: purgedFakeProfilesVersionKey)
            let filtered = loadedProfiles.filter { profile in
                let cleanUsername = profile.username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if Self.isHishamOwnerUsername(cleanUsername) {
                    return true
                }
                if shouldRunInitialPurge {
                    return false
                }
                return !Self.isLegacyBlueprintOrFakeProfile(profile)
            }
            if filtered.count != loadedProfiles.count {
                let keptIds = Set(filtered.map(\.id))
                for removed in loadedProfiles where !keptIds.contains(removed.id) {
                    markAccountDeleted(removed.id)
                    database.deleteProfile(id: removed.id)
                }
                loadedProfiles = filtered
                didPurgeProfiles = true
            }
            defaults.set(true, forKey: purgedFakeProfilesVersionKey)
        } else if enableExternalSyncEffects && !Self.isRunningUnitTests && !loadedProfiles.isEmpty {
            let nonTestCandidates = loadedProfiles.filter {
                !Self.isKnownAutomatedTestProfile($0) && !Self.isGenericTestOrDemoProfile($0)
            }
            let filtered = loadedProfiles.filter { profile in
                if Self.isKnownAutomatedTestProfile(profile) {
                    return false
                }
                if !nonTestCandidates.isEmpty && Self.isGenericTestOrDemoProfile(profile) {
                    return false
                }
                return true
            }
            if filtered.count != loadedProfiles.count {
                let keptIds = Set(filtered.map(\.id))
                for removed in loadedProfiles where !keptIds.contains(removed.id) {
                    markAccountDeleted(removed.id)
                    database.deleteProfile(id: removed.id)
                }
                loadedProfiles = filtered
                didPurgeProfiles = true
            }
        }

        // 4. Seed & persist Hisham Hisham's owner accounts (h2 Personal, h2e Family, h2b Business) in SQLite
        var didMutateOwnerProfiles = false
        if seedDefaultOwnerAccounts {
            didMutateOwnerProfiles = ensureHishamOwnerAccountsPersisted(&loadedProfiles)
            defaults.set(true, forKey: legacyMigrationCompletedKey)
            defaults.set(true, forKey: purgedFakeProfilesVersionKey)
            defaults.set(true, forKey: ownerAccountsSeededVersionKey)
        }

        self.profiles = loadedProfiles

        if loadedProfiles.isEmpty {
            self.activeProfileId = nil
            self.isSignedIn = false
            defaults.removeObject(forKey: activeProfileStorageKey)
            defaults.set(false, forKey: sessionSignedInKey)
            resetInMemoryCollectionsToEmpty()
            if didPurgeProfiles && enableExternalSyncEffects && !Self.isRunningUnitTests {
                CrossDeviceSyncService.shared.clearSyncPacket()
            }
        } else {
            let savedStillExists = initialSavedId.flatMap { id in loadedProfiles.first(where: { $0.id == id })?.id }
            let targetId = savedStillExists ?? loadedProfiles.first?.id
            self.activeProfileId = targetId
            if let targetId {
                defaults.set(targetId.uuidString, forKey: activeProfileStorageKey)
            }
            if savedStillExists == nil {
                self.isSignedIn = false
                defaults.set(false, forKey: sessionSignedInKey)
            } else {
                self.isSignedIn = defaults.bool(forKey: sessionSignedInKey)
            }

            if let targetId {
                loadAccountBundle(for: targetId)
            }
            if (didPurgeProfiles || didMutateOwnerProfiles) && enableExternalSyncEffects && !Self.isRunningUnitTests {
                CrossDeviceSyncService.shared.broadcastPacket(buildSyncPacket())
            }
        }
    }

    private func ensureHishamOwnerAccountsPersisted(_ loadedProfiles: inout [UserAccountProfile]) -> Bool {
        var didMutate = false
        var resolvedByUsername: [String: UserAccountProfile] = [:]

        // Deduplicate if multiple records share an owner username, keeping the record with the most data
        for spec in Self.hishamOwnerSpecs {
            let matches = loadedProfiles.filter {
                $0.username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == spec.username
            }
            if let primary = matches.max(by: { lhs, rhs in
                let lCount = database.fetchBundle(for: lhs.id)?.transactions.count ?? -1
                let rCount = database.fetchBundle(for: rhs.id)?.transactions.count ?? -1
                return lCount < rCount
            }) {
                resolvedByUsername[spec.username] = primary
                for duplicate in matches where duplicate.id != primary.id {
                    database.deleteProfile(id: duplicate.id)
                    didMutate = true
                }
            }
        }

        // Rebuild canonical list: h2, h2e, h2b first, followed by any non-owner accounts
        var canonicalOwners: [UserAccountProfile] = []
        for spec in Self.hishamOwnerSpecs {
            if var existing = resolvedByUsername[spec.username] {
                unmarkAccountDeleted(existing.id)
                var changed = false

                if existing.username != spec.username {
                    existing.username = spec.username
                    changed = true
                }
                if existing.displayName != spec.displayName {
                    existing.displayName = spec.displayName
                    changed = true
                }
                if existing.role != .owner {
                    existing.role = .owner
                    changed = true
                }
                if existing.workspaceMode != spec.workspaceMode {
                    existing.workspaceMode = spec.workspaceMode
                    changed = true
                }
                if existing.avatarEmoji.isEmpty {
                    existing.avatarEmoji = "👑"
                    changed = true
                }
                if existing.isSeededWithBlueprint {
                    existing.isSeededWithBlueprint = false
                    changed = true
                }
                // Respect a password the owner changed in Settings; only reseed when never customised.
                let passwordCustomized = defaults.bool(forKey: Self.passwordCustomizedKey(for: existing.id))
                if let seedPassword = ownerSeedPassword,
                   existing.passwordHash.isEmpty || (!passwordCustomized && !existing.verifyPassword(seedPassword)) {
                    let salt = UUID().uuidString
                    existing.salt = salt
                    existing.passwordHash = UserAccountProfile.hashPassword(seedPassword, salt: salt)
                    changed = true
                }

                if changed {
                    database.saveProfile(existing)
                    didMutate = true
                }

                if var existingBundle = database.fetchBundle(for: existing.id) {
                    if existingBundle.workspaceMode != spec.workspaceMode {
                        existingBundle.workspaceMode = spec.workspaceMode
                        existingBundle.updatedAt = Date()
                        database.saveBundle(existingBundle)
                    }
                } else {
                    let freshBundle = makeFreshBundle(
                        for: existing.id,
                        includeStarterCategories: true,
                        workspaceMode: spec.workspaceMode
                    )
                    database.saveBundle(freshBundle)
                    didMutate = true
                }

                canonicalOwners.append(existing)
            } else if let seedPassword = ownerSeedPassword {
                let salt = UUID().uuidString
                let hash = UserAccountProfile.hashPassword(seedPassword, salt: salt)
                let newOwner = UserAccountProfile(
                    id: spec.id,
                    username: spec.username,
                    displayName: spec.displayName,
                    email: "",
                    passwordHash: hash,
                    salt: salt,
                    role: .owner,
                    workspaceMode: spec.workspaceMode,
                    avatarEmoji: "👑",
                    currency: .cad,
                    themeAccent: .royalPurple,
                    cycleStartDay: 1,
                    monthlyAllowanceCap: nil,
                    isSeededWithBlueprint: false
                )
                unmarkAccountDeleted(newOwner.id)
                database.saveProfile(newOwner)

                let bundle = makeFreshBundle(
                    for: newOwner.id,
                    includeStarterCategories: true,
                    workspaceMode: spec.workspaceMode
                )
                database.saveBundle(bundle)

                canonicalOwners.append(newOwner)
                didMutate = true
            }
        }

        let extraProfiles = loadedProfiles.filter {
            !Self.isHishamOwnerUsername($0.username)
        }
        loadedProfiles = canonicalOwners + extraProfiles
        return didMutate
    }

    private func migrateLegacyUserDefaultsIfPresent() -> (profile: UserAccountProfile, bundle: AccountLedgerBundle)? {
        let cats = decodeLegacyArray(BudgetCategory.self, forKey: categoriesKey)
        let txs = decodeLegacyArray(AppTransaction.self, forKey: transactionsKey)
        let bills = decodeLegacyArray(MonthlyBill.self, forKey: billsKey)
        let incomes = decodeLegacyArray(IncomeSource.self, forKey: incomeKey)
        let debtItems = decodeLegacyArray(DebtItem.self, forKey: debtsKey)
        let goals = decodeLegacyArray(SavingsGoal.self, forKey: savingsKey)

        let hasAnyLegacyData = !(cats ?? []).isEmpty
            || !(txs ?? []).isEmpty
            || !(bills ?? []).isEmpty
            || !(incomes ?? []).isEmpty
            || !(debtItems ?? []).isEmpty
            || !(goals ?? []).isEmpty

        guard hasAnyLegacyData else { return nil }

        let profile = UserAccountProfile(
            username: "primary",
            displayName: "Primary Profile",
            email: "",
            passwordHash: "",
            role: .owner,
            avatarEmoji: "💼",
            currency: .cad,
            themeAccent: .royalPurple,
            cycleStartDay: 1,
            isSeededWithBlueprint: false
        )

        let bundle = AccountLedgerBundle(
            accountId: profile.id,
            categories: cats ?? [],
            transactions: txs ?? [],
            monthlyBills: bills ?? [],
            incomeSources: incomes ?? [],
            debts: debtItems ?? [],
            savingsGoals: goals ?? [],
            cards: [],
            bankConnections: [],
            familyMembers: [],
            billSplits: [],
            manualAssetsBalance: 0.0,
            netWorthHistory: [],
            updatedAt: Date()
        )

        return (profile, bundle)
    }

    private func decodeLegacyArray<T: Decodable>(_ type: T.Type, forKey key: String) -> [T]? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([T].self, from: data)
    }

    private func clearLegacyUserDefaultsKeys() {
        for key in [categoriesKey, transactionsKey, billsKey, incomeKey, debtsKey, savingsKey] {
            defaults.removeObject(forKey: key)
        }
    }

    private func resetInMemoryCollectionsToEmpty() {
        let wasHydrating = isHydrating
        isHydrating = true
        defer { isHydrating = wasHydrating }

        workspaceMode = .personal
        categories = []
        transactions = []
        monthlyBills = []
        incomeSources = []
        debts = []
        savingsGoals = []
        cards = []
        bankConnections = []
        familyMembers = []
        billSplits = []
        businessMembers = []
        expenseClaims = []
        businessInvoices = []
        businessTaxRatePercent = 5.0
        manualAssetsBalance = 0.0
        netWorthHistory = []
        merchantRules = []
        friends = []
        outings = []
        activeFamilyMemberView = nil
        activeBusinessMemberView = nil
    }

    private func loadAccountBundle(for accountId: UUID) {
        isHydrating = true
        defer { isHydrating = false }

        if let profile = profiles.first(where: { $0.id == accountId }) {
            ActiveCurrencyConfig.localeIdentifier = profile.currency.localeIdentifier
            if enableExternalSyncEffects {
                BudgetSharedBridge.setActiveCurrency(code: profile.currency.rawValue, localeIdentifier: profile.currency.localeIdentifier)
            }
        }

        let bundle: AccountLedgerBundle
        if let stored = database.fetchBundle(for: accountId) {
            bundle = stored
        } else {
            bundle = makeFreshBundle(for: accountId, includeStarterCategories: false)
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
        self.merchantRules = bundle.merchantRules
        self.friends = bundle.friends
        self.outings = bundle.outings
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
                BudgetCategory(name: "Payroll & Contractors", budgetLimit: 0, colorHex: "0EA5E9", iconName: "person.3.fill", isEssential: true),
                BudgetCategory(name: "Operations & Office", budgetLimit: 0, colorHex: "7C3AED", iconName: "building.2.fill", isEssential: true),
                BudgetCategory(name: "Software & Cloud", budgetLimit: 0, colorHex: "A855F7", iconName: "cloud.fill", isEssential: false),
                BudgetCategory(name: "Travel & Client Meetings", budgetLimit: 0, colorHex: "10B981", iconName: "airplane", isEssential: false)
            ]
        } else {
            starterCategories = [
                BudgetCategory(name: "Housing & Utilities", budgetLimit: 0, colorHex: "7C3AED", iconName: "house.fill", isEssential: true),
                BudgetCategory(name: "Food & Groceries", budgetLimit: 0, colorHex: "10B981", iconName: "fork.knife", isEssential: true),
                BudgetCategory(name: "Subscriptions", budgetLimit: 0, colorHex: "A855F7", iconName: "repeat.circle.fill", isEssential: false),
                BudgetCategory(name: "Lifestyle & Fun", budgetLimit: 0, colorHex: "EC4899", iconName: "sparkles", isEssential: false)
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
            savingsGoals: [],
            cards: [],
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
            merchantRules: merchantRules,
            friends: friends,
            outings: outings,
            updatedAt: accountUpdatedAt
        )
    }

    private func persistActiveAccountState() {
        guard !isHydrating else { return }
        accountUpdatedAt = Date()
        guard let bundle = currentBundleSnapshot() else { return }
        database.saveBundle(bundle)

        syncExternalSurfaces()
        broadcastCrossDeviceSync()
    }

    // MARK: - Authentication, Sign Up & Account Settings

    func matchingProfile(forUsernameOrEmail input: String) -> UserAccountProfile? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let query = trimmed.hasPrefix("@") ? String(trimmed.dropFirst()) : trimmed
        guard !query.isEmpty else { return nil }
        return profiles.first(where: {
            let cleanUsername = $0.username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let cleanEmail = $0.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return cleanUsername == query || (!cleanEmail.isEmpty && cleanEmail == query)
        })
    }

    @discardableResult
    func signIn(usernameOrEmail: String, password: String) -> Bool {
        guard let match = matchingProfile(forUsernameOrEmail: usernameOrEmail) else {
            return false
        }
        let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
        let passwordValid = match.verifyPassword(password)
            || (!trimmedPassword.isEmpty && trimmedPassword != password && match.verifyPassword(trimmedPassword))
        guard passwordValid else {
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
            if enableExternalSyncEffects {
                BudgetSharedBridge.setActiveCurrency(code: currency.rawValue, localeIdentifier: currency.localeIdentifier)
            }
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
        defaults.set(false, forKey: sessionSignedInKey)
    }

    private var deletedAccountIDs: Set<UUID> {
        let strings = defaults.stringArray(forKey: deletedAccountIdsKey) ?? []
        return Set(strings.compactMap(UUID.init(uuidString:)))
    }

    private func markAccountDeleted(_ id: UUID) {
        var ids = deletedAccountIDs
        ids.insert(id)
        defaults.set(ids.map(\.uuidString).sorted(), forKey: deletedAccountIdsKey)
    }

    private func unmarkAccountDeleted(_ id: UUID) {
        var ids = deletedAccountIDs
        if ids.remove(id) != nil {
            defaults.set(ids.map(\.uuidString).sorted(), forKey: deletedAccountIdsKey)
        }
    }

    func deleteAccount(id: UUID) {
        if seedDefaultOwnerAccounts,
           let target = profiles.first(where: { $0.id == id }),
           Self.isHishamOwnerUsername(target.username) {
            return
        }
        let wasActive = (activeProfileId == id)
        markAccountDeleted(id)
        profiles.removeAll { $0.id == id }
        database.deleteProfile(id: id)
        if let fallback = profiles.first {
            if wasActive {
                activateProfile(fallback)
            } else {
                broadcastCrossDeviceSync()
            }
        } else {
            activeProfileId = nil
            defaults.removeObject(forKey: activeProfileStorageKey)
            defaults.set(true, forKey: legacyMigrationCompletedKey)
            clearLegacyUserDefaultsKeys()
            resetInMemoryCollectionsToEmpty()
            signOut()
            if enableExternalSyncEffects {
                let shared = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
                shared.removeObject(forKey: "h2_widget_pending_actions_v1")
                shared.removeObject(forKey: "h2_widget_requested_route")
                BudgetSharedBridge.clearSnapshot()
                if !Self.isRunningUnitTests {
                    CrossDeviceSyncService.shared.clearSyncPacket()
                }
                Task {
                    await NotificationAndSecurityService.clearBillReminders()
                }
                stopLiveActivity()
                syncExternalSurfaces()
            }
        }
    }

    private func activateProfile(_ profile: UserAccountProfile) {
        activeProfileId = profile.id
        activeFamilyMemberView = nil
        activeBusinessMemberView = nil
        isSignedIn = true
        defaults.set(profile.id.uuidString, forKey: activeProfileStorageKey)
        defaults.set(true, forKey: sessionSignedInKey)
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

    // MARK: - Password Management

    static func passwordCustomizedKey(for accountId: UUID) -> String {
        "h2_password_customized_\(accountId.uuidString)"
    }

    enum PasswordChangeError: LocalizedError, Equatable {
        case notSignedIn
        case currentPasswordIncorrect
        case tooShort
        case mismatch
        case sameAsCurrent

        var errorDescription: String? {
            switch self {
            case .notSignedIn: return "Sign in to change your password."
            case .currentPasswordIncorrect: return "Your current password is incorrect."
            case .tooShort: return "Use at least 8 characters."
            case .mismatch: return "The new passwords don't match."
            case .sameAsCurrent: return "Choose a password different from your current one."
            }
        }
    }

    /// Changes the active account's password after verifying the current one. Owner accounts keep the
    /// new password across launches (the seeding step no longer resets it).
    func changeActivePassword(current: String, new newPassword: String, confirm: String) -> Result<Void, PasswordChangeError> {
        guard let activeProfileId, let idx = profiles.firstIndex(where: { $0.id == activeProfileId }) else {
            return .failure(.notSignedIn)
        }
        let profile = profiles[idx]
        guard profile.verifyPassword(current) else { return .failure(.currentPasswordIncorrect) }
        guard newPassword.count >= 8 else { return .failure(.tooShort) }
        guard newPassword == confirm else { return .failure(.mismatch) }
        guard !profile.verifyPassword(newPassword) || profile.passwordHash.isEmpty else { return .failure(.sameAsCurrent) }

        let salt = UUID().uuidString
        profiles[idx].salt = salt
        profiles[idx].passwordHash = UserAccountProfile.hashPassword(newPassword, salt: salt)
        database.saveProfile(profiles[idx])
        defaults.set(true, forKey: Self.passwordCustomizedKey(for: activeProfileId))
        broadcastCrossDeviceSync()
        return .success(())
    }

    // MARK: - Live Activity Button Handling

    private var liveActivityObserver: NSObjectProtocol?

    /// Dynamic Island buttons (LiveActivityIntent) run in this process; apply their queued work immediately.
    private func observeLiveActivityActions() {
        liveActivityObserver = NotificationCenter.default.addObserver(
            forName: H2LiveActivityEvents.actionQueued,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // Delivered on the main queue, so we are already on the main actor.
            MainActor.assumeIsolated {
                guard let self else { return }
                let sharedPrivacy = BudgetSharedBridge.isPrivacyModeEnabled()
                if self.isPrivacyMode != sharedPrivacy {
                    self.isPrivacyMode = sharedPrivacy
                }
                self.syncPendingWidgetActions()
                self.syncExternalSurfaces()
            }
        }
    }

    // MARK: - Cross-Device Sync Integration

    private func configureSyncCallbacks() {
        CrossDeviceSyncService.shared.onReceiveRemotePacket = { [weak self] packet in
            self?.mergeRemoteSyncPacket(packet)
        }
    }

    func buildSyncPacket() -> H2CrossDeviceSyncPacket {
        var bundles: [AccountLedgerBundle] = []
        // Only owner vaults leave this device when the owner accounts are seeded (production builds).
        let outgoingProfiles = seedDefaultOwnerAccounts
            ? profiles.filter { CrossDeviceSyncService.isSyncableOwner($0.username) }
            : profiles
        for profile in outgoingProfiles {
            if profile.id == activeProfileId, let active = currentBundleSnapshot() {
                bundles.append(active)
            } else if let stored = database.fetchBundle(for: profile.id) {
                bundles.append(stored)
            }
        }
        let outgoingActiveId = outgoingProfiles.contains(where: { $0.id == activeProfileId })
            ? activeProfileId
            : outgoingProfiles.first?.id
        return H2CrossDeviceSyncPacket(
            profiles: outgoingProfiles,
            bundles: bundles,
            activeAccountId: outgoingActiveId,
            lastSyncedAt: Date(),
            sourceDeviceName: CrossDeviceSyncService.currentDeviceName
        )
    }

    func broadcastCrossDeviceSync() {
        guard !isHydrating, enableExternalSyncEffects, !Self.isRunningUnitTests else { return }
        if profiles.isEmpty {
            CrossDeviceSyncService.shared.clearSyncPacket()
            return
        }
        let packet = buildSyncPacket()
        CrossDeviceSyncService.shared.broadcastPacket(packet)
    }

    func pullRemoteSyncNow() {
        guard enableExternalSyncEffects, !Self.isRunningUnitTests else { return }
        if let packet = CrossDeviceSyncService.shared.pullLatestPacketFromCloudOrGroup() {
            mergeRemoteSyncPacket(packet)
        }
    }

    func mergeRemoteSyncPacket(_ packet: H2CrossDeviceSyncPacket) {
        if CrossDeviceSyncService.isCompanionSource(packet.sourceDeviceName) {
            mergeCompanionSyncPacket(packet)
            return
        }
        let tombstones = deletedAccountIDs
        let validProfiles = packet.profiles.filter { profile in
            guard !tombstones.contains(profile.id) else { return false }
            if seedDefaultOwnerAccounts && !CrossDeviceSyncService.isSyncableOwner(profile.username) {
                return false
            }
            if seedDefaultOwnerAccounts && Self.isLegacyBlueprintOrFakeProfile(profile) {
                return false
            }
            if enableExternalSyncEffects && !Self.isRunningUnitTests && Self.isKnownAutomatedTestProfile(profile) {
                return false
            }
            return true
        }
        let validProfileIds = Set(validProfiles.map(\.id))
        let validBundles = packet.bundles.filter { bundle in
            guard !tombstones.contains(bundle.accountId) else { return false }
            if enableExternalSyncEffects && !Self.isRunningUnitTests {
                return validProfileIds.contains(bundle.accountId) || profiles.contains(where: { $0.id == bundle.accountId })
            }
            return true
        }
        guard !validProfiles.isEmpty || !validBundles.isEmpty else { return }

        isHydrating = true
        defer { isHydrating = false }

        for remoteProfile in validProfiles {
            let remoteUsername = remoteProfile.username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let alreadyExists = profiles.contains(where: {
                $0.id == remoteProfile.id
                    || (Self.isHishamOwnerUsername(remoteUsername) && $0.username.lowercased() == remoteUsername)
            })
            if !alreadyExists {
                profiles.append(remoteProfile)
                database.saveProfile(remoteProfile)
            }
        }

        for remoteBundle in validBundles {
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
                    self.merchantRules = remoteBundle.merchantRules
                    self.friends = remoteBundle.friends
                    self.outings = remoteBundle.outings
                    self.accountUpdatedAt = remoteBundle.updatedAt
                }
            }
        }
        syncExternalSurfaces()
    }

    // MARK: - Companion (Watch / TV) Merge

    private let importedCompanionTxIdsKey = "h2_companion_imported_tx_ids_v1"

    /// IDs of companion-created transactions already imported, so a transaction deleted on the
    /// iPhone is never resurrected by an older Watch snapshot.
    private var importedCompanionTransactionIDs: Set<UUID> {
        get {
            let raw = defaults.stringArray(forKey: importedCompanionTxIdsKey) ?? []
            return Set(raw.compactMap(UUID.init(uuidString:)))
        }
        set {
            // Cap the history so the defaults entry stays small.
            defaults.set(Array(newValue.map(\.uuidString).suffix(2000)), forKey: importedCompanionTxIdsKey)
        }
    }

    /// Watch and TV packets use a reduced schema (no business, bank or workspace data). Instead of
    /// replacing whole bundles, pull in only the deltas those devices can create: new quick-logged
    /// transactions and bill paid toggles.
    func mergeCompanionSyncPacket(_ packet: H2CrossDeviceSyncPacket) {
        let tombstones = deletedAccountIDs
        var seen = importedCompanionTransactionIDs
        var didChangeAnything = false

        for remote in packet.bundles {
            guard !tombstones.contains(remote.accountId),
                  let profile = profiles.first(where: { $0.id == remote.accountId }) else { continue }
            if seedDefaultOwnerAccounts && !CrossDeviceSyncService.isSyncableOwner(profile.username) { continue }

            let isActive = remote.accountId == activeProfileId
            guard var local = isActive ? currentBundleSnapshot() : database.fetchBundle(for: remote.accountId) else { continue }

            let localIds = Set(local.transactions.map(\.id))
            let newTransactions = remote.transactions.filter { !localIds.contains($0.id) && !seen.contains($0.id) }
            let remoteIsNewer = remote.updatedAt > local.updatedAt
            var paidOverrides: [UUID: Bool] = [:]
            if remoteIsNewer {
                for bill in remote.monthlyBills {
                    if let localBill = local.monthlyBills.first(where: { $0.id == bill.id }),
                       localBill.isPaidThisMonth != bill.isPaidThisMonth {
                        paidOverrides[bill.id] = bill.isPaidThisMonth
                    }
                }
            }
            guard !newTransactions.isEmpty || !paidOverrides.isEmpty else { continue }
            didChangeAnything = true
            newTransactions.forEach { seen.insert($0.id) }

            if isActive {
                // Route through the normal mutators so card balances, widgets and SQLite all update.
                for tx in newTransactions.sorted(by: { $0.date < $1.date }) {
                    addTransaction(tx)
                }
                for (billId, paid) in paidOverrides {
                    if let idx = monthlyBills.firstIndex(where: { $0.id == billId }) {
                        monthlyBills[idx].isPaidThisMonth = paid
                    }
                }
            } else {
                for tx in newTransactions.sorted(by: { $0.date < $1.date }) {
                    local.transactions.insert(tx, at: 0)
                    Self.applyCardBalanceDelta(for: tx, multiplier: 1.0, cards: &local.cards)
                }
                for (billId, paid) in paidOverrides {
                    if let idx = local.monthlyBills.firstIndex(where: { $0.id == billId }) {
                        local.monthlyBills[idx].isPaidThisMonth = paid
                    }
                }
                local.updatedAt = Date()
                database.saveBundle(local)
            }
        }

        importedCompanionTransactionIDs = seen
        if didChangeAnything {
            CrossDeviceSyncService.shared.lastSyncDate = Date()
            syncExternalSurfaces()
            broadcastCrossDeviceSync()
        }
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
        categories.filter {
            $0.name.localizedCaseInsensitiveContains("Food") || $0.name.localizedCaseInsensitiveContains("Random")
        }.reduce(0) { $0 + $1.budgetLimit }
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
        if lower.contains("coffee") || lower.contains("cafe") || lower.contains("starbucks") ||
            lower.contains("uber") || lower.contains("food") || lower.contains("grocer") ||
            lower.contains("lunch") || lower.contains("dinner") || lower.contains("pizza") ||
            lower.contains("chipotle") || lower.contains("restaurant") {
            return categories.first { $0.name.localizedCaseInsensitiveContains("Food") } ?? categories.first
        }
        if lower.contains("rent") || lower.contains("hydro") || lower.contains("util") || lower.contains("electric") {
            return categories.first { $0.name.localizedCaseInsensitiveContains("Shelter") || $0.name.localizedCaseInsensitiveContains("Housing") } ?? categories.first
        }
        if lower.contains("streaming") || lower.contains("music") || lower.contains("internet") ||
            lower.contains("mobile") || lower.contains("phone") || lower.contains("youtube") ||
            lower.contains("amazon") || lower.contains("cloud") {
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
    /// True when the ledger already holds this bank entry (same reference ID, or same amount, title and time on this connection).
    func isDuplicateBankEntry(_ item: AppTransaction, connectionId: UUID) -> Bool {
        transactions.contains { existing in
            if let refA = existing.bankReferenceId, let refB = item.bankReferenceId, !refA.isEmpty, refA == refB {
                return true
            }
            let sameAmount = abs(existing.amount - item.amount) < 0.0005
            let closeDate = abs(existing.date.timeIntervalSince(item.date)) < 90
            let sameTitle = existing.title.caseInsensitiveCompare(item.title) == .orderedSame
                || (existing.statementDescriptor ?? "").caseInsensitiveCompare(item.statementDescriptor ?? item.title) == .orderedSame
            return sameAmount && closeDate && sameTitle && existing.bankConnectionId == connectionId
        }
    }

    func ingestBankTransactions(_ incoming: [AppTransaction], for connectionId: UUID, updatedBalance: Double? = nil) -> Int {
        var addedCount = 0
        for rawItem in incoming {
            guard !isDuplicateBankEntry(rawItem, connectionId: connectionId) else { continue }
            let item = applyingMerchantRules(to: rawItem)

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

    func syncBankConnectionNow(
        _ connection: BankConnection,
        fetcher: (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }
    ) async -> (added: Int, message: String) {
        let batch = await BankFeedService.syncConnection(
            connection,
            categories: categories,
            categoryResolver: { [weak self] title in
                self?.suggestedCategory(forTitle: title)
            },
            fetcher: fetcher
        )
        // A failed or unconfigured feed adds nothing and leaves the connection's sync date untouched.
        if let failure = batch.failureReason {
            return (0, failure)
        }
        let added = ingestBankTransactions(batch.transactions, for: connection.id, updatedBalance: batch.reportedBalance)
        if added == 0 {
            return (0, "\(connection.institutionName) is up to date — no duplicate entries added.")
        }
        return (added, "\(batch.summaryMessage) (\(added) new)")
    }

    // MARK: - Statement Import Preview

    struct StatementPreviewRow: Identifiable, Hashable {
        var id: UUID { transaction.id }
        var transaction: AppTransaction
        let originalTitle: String
        let isDuplicate: Bool
        let ruleName: String?
        var isSelected: Bool
    }

    struct StatementImportPreview: Identifiable {
        let id = UUID()
        let connection: BankConnection
        let createsConnection: Bool
        var rows: [StatementPreviewRow]
        let reportedBalance: Double?
        let summary: String
    }

    /// Parses a statement file without touching the ledger, flagging duplicates and showing rule clean-ups.
    func previewBankStatement(url: URL, connectionId: UUID? = nil) -> Result<StatementImportPreview, StatementImportError> {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let rawText = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            return .failure(.unreadable)
        }

        let connection: BankConnection
        let creates: Bool
        if let connectionId, let existing = bankConnections.first(where: { $0.id == connectionId }) {
            connection = existing
            creates = false
        } else if let first = bankConnections.first {
            connection = first
            creates = false
        } else {
            connection = BankConnection(
                institutionName: "Imported Bank Statement",
                accountNickname: url.deletingPathExtension().lastPathComponent,
                accountType: .checking,
                accountMask: "FILE",
                provider: .statementUpload,
                currencyCode: activeProfile?.currency.rawValue ?? "CAD",
                currentBalance: 0,
                lastSyncedAt: nil
            )
            creates = true
        }

        let batch = BankFeedService.parseStatementData(
            rawText,
            fileExtension: url.pathExtension,
            connection: connection,
            categories: categories,
            categoryResolver: { [weak self] title in self?.suggestedCategory(forTitle: title) }
        )
        guard !batch.transactions.isEmpty else { return .failure(.noTransactions(batch.summaryMessage)) }

        // Duplicates within the file itself count too.
        var seenInFile: [AppTransaction] = []
        let rows = batch.transactions.map { tx -> StatementPreviewRow in
            let rule = matchingRule(for: tx.title)
            let inFileDuplicate = seenInFile.contains { other in
                (other.bankReferenceId != nil && other.bankReferenceId == tx.bankReferenceId)
                    || (abs(other.amount - tx.amount) < 0.0005 && abs(other.date.timeIntervalSince(tx.date)) < 90 && other.title == tx.title)
            }
            seenInFile.append(tx)
            let duplicate = inFileDuplicate || isDuplicateBankEntry(tx, connectionId: connection.id)
            return StatementPreviewRow(
                transaction: applyingMerchantRules(to: tx),
                originalTitle: tx.title,
                isDuplicate: duplicate,
                ruleName: rule?.matchText,
                isSelected: !duplicate
            )
        }
        return .success(StatementImportPreview(connection: connection, createsConnection: creates, rows: rows, reportedBalance: batch.reportedBalance, summary: batch.summaryMessage))
    }

    enum StatementImportError: LocalizedError, Equatable {
        case unreadable
        case noTransactions(String)

        var errorDescription: String? {
            switch self {
            case .unreadable: return "Unable to read the statement file."
            case .noTransactions(let detail): return "No transactions found. \(detail)"
            }
        }
    }

    /// Imports only the selected preview rows. Returns how many were added.
    @discardableResult
    func commitStatementImport(_ preview: StatementImportPreview) -> Int {
        if preview.createsConnection {
            addBankConnection(preview.connection)
        }
        let chosen = preview.rows.filter(\.isSelected).map(\.transaction)
        var added = 0
        for tx in chosen {
            var enriched = tx
            enriched.bankConnectionId = preview.connection.id
            if !categories.contains(where: { $0.id == enriched.categoryId }) {
                enriched.categoryId = (suggestedCategory(forTitle: enriched.title) ?? categories.first)?.id ?? UUID()
            }
            transactions.insert(enriched, at: 0)
            added += 1
        }
        if let idx = bankConnections.firstIndex(where: { $0.id == preview.connection.id }) {
            bankConnections[idx].lastSyncedAt = Date()
            if let balance = preview.reportedBalance {
                bankConnections[idx].currentBalance = balance
                if let cardId = bankConnections[idx].linkedCardId,
                   let cIdx = cards.firstIndex(where: { $0.id == cardId }) {
                    cards[cIdx].currentBalance = balance
                }
            }
        }
        transactions.sort { $0.date > $1.date }
        return added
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
        Self.applyCardBalanceDelta(for: tx, multiplier: multiplier, cards: &cards)
    }

    static func applyCardBalanceDelta(for tx: AppTransaction, multiplier: Double, cards: inout [WalletCard]) {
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

    func resetToFresh(includeStarterCategories: Bool = true) {
        guard let activeProfileId else {
            resetInMemoryCollectionsToEmpty()
            return
        }
        let currentWorkspace = activeProfile?.workspaceMode ?? workspaceMode
        let fresh = makeFreshBundle(
            for: activeProfileId,
            includeStarterCategories: includeStarterCategories,
            workspaceMode: currentWorkspace
        )
        isHydrating = true
        withAnimation {
            workspaceMode = fresh.workspaceMode
            categories = fresh.categories
            transactions = []
            monthlyBills = []
            incomeSources = []
            debts = []
            savingsGoals = []
            cards = []
            bankConnections = []
            familyMembers = []
            billSplits = []
            businessMembers = []
            expenseClaims = []
            businessInvoices = []
            businessTaxRatePercent = 5.0
            manualAssetsBalance = 0.0
            netWorthHistory = []
            merchantRules = []
            friends = []
            outings = []
        }
        isHydrating = false
        persistActiveAccountState()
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

    @discardableResult
    func restoreAccountBackup(
        from data: Data,
        username: String = "",
        password: String = ""
    ) -> (success: Bool, message: String) {
        let isoDecoder = JSONDecoder()
        isoDecoder.dateDecodingStrategy = .iso8601
        let defaultDecoder = JSONDecoder()

        if let packet = (try? isoDecoder.decode(H2CrossDeviceSyncPacket.self, from: data))
            ?? (try? defaultDecoder.decode(H2CrossDeviceSyncPacket.self, from: data)),
           !packet.profiles.isEmpty {
            for remoteProfile in packet.profiles {
                unmarkAccountDeleted(remoteProfile.id)
                if let idx = profiles.firstIndex(where: { $0.id == remoteProfile.id }) {
                    profiles[idx] = remoteProfile
                } else {
                    profiles.append(remoteProfile)
                }
                database.saveProfile(remoteProfile)
            }
            for remoteBundle in packet.bundles {
                database.saveBundle(remoteBundle)
            }
            defaults.set(true, forKey: legacyMigrationCompletedKey)

            let preferred = matchingProfile(forUsernameOrEmail: username)
                ?? packet.activeAccountId.flatMap { id in profiles.first(where: { $0.id == id }) }
                ?? profiles.first

            if let target = preferred {
                if !target.passwordHash.isEmpty, !password.isEmpty, !target.verifyPassword(password) {
                    return (false, "Backup profiles imported. Enter the password for @\(target.username) to sign in.")
                }
                activateProfile(target)
                return (true, "Restored and signed in to \(target.displayName).")
            }
            return (false, "No account profile found in backup file.")
        }

        guard let archive = (try? isoDecoder.decode(BudgetBackupArchive.self, from: data))
            ?? (try? defaultDecoder.decode(BudgetBackupArchive.self, from: data)) else {
            return (false, "Invalid BUDget JSON backup file.")
        }

        let trimmedInput = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedInput = trimmedInput.hasPrefix("@") ? String(trimmedInput.dropFirst()) : trimmedInput

        if let existing = matchingProfile(forUsernameOrEmail: normalizedInput) {
            if !existing.verifyPassword(password) {
                return (false, "Incorrect password or PIN for @\(existing.username).")
            }
            activateProfile(existing)
            _ = importBackupJSON(from: data)
            return (true, "Restored backup into \(existing.displayName).")
        }

        let baseName = normalizedInput.isEmpty ? (archive.accountName ?? "Restored Account") : normalizedInput
        let fallbackSlug = baseName
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
            .filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." || $0 == "-" }
        let resolvedUsername = fallbackSlug.isEmpty ? "restored\(profiles.count + 1)" : fallbackSlug
        let resolvedDisplayName = (archive.accountName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? archive.accountName!.trimmingCharacters(in: .whitespacesAndNewlines)
            : baseName
        let resolvedEmail = normalizedInput.contains("@") ? normalizedInput.lowercased() : ""
        let resolvedWorkspace = archive.workspaceMode ?? .personal
        let salt = UUID().uuidString
        let hash = password.isEmpty ? "" : UserAccountProfile.hashPassword(password, salt: salt)

        let restoredProfile = UserAccountProfile(
            username: resolvedUsername,
            displayName: resolvedDisplayName,
            email: resolvedEmail,
            passwordHash: hash,
            salt: salt,
            role: resolvedWorkspace == .business ? .boss : .owner,
            workspaceMode: resolvedWorkspace,
            avatarEmoji: resolvedWorkspace == .business ? "💼" : "👑",
            currency: .cad,
            themeAccent: .royalPurple,
            cycleStartDay: 1,
            isSeededWithBlueprint: false
        )

        let restoredBundle = AccountLedgerBundle(
            accountId: restoredProfile.id,
            workspaceMode: resolvedWorkspace,
            categories: archive.categories,
            transactions: archive.transactions,
            monthlyBills: archive.monthlyBills,
            incomeSources: archive.incomeSources,
            debts: archive.debts,
            savingsGoals: archive.savingsGoals,
            cards: archive.cards ?? [],
            bankConnections: archive.bankConnections ?? [],
            familyMembers: archive.familyMembers ?? [],
            billSplits: archive.billSplits ?? [],
            businessMembers: archive.businessMembers ?? [],
            expenseClaims: archive.expenseClaims ?? [],
            businessInvoices: archive.businessInvoices ?? [],
            businessTaxRatePercent: archive.businessTaxRatePercent ?? 5.0,
            manualAssetsBalance: 0.0,
            netWorthHistory: [],
            updatedAt: archive.exportedAt
        )

        database.saveProfile(restoredProfile)
        database.saveBundle(restoredBundle)
        profiles.append(restoredProfile)
        defaults.set(true, forKey: legacyMigrationCompletedKey)
        activateProfile(restoredProfile)
        return (true, "Restored and signed in as \(restoredProfile.displayName).")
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
                // Siri / Dynamic Island logs (no explicit category) follow merchant auto-rules.
                let ruled = action.categoryId == nil ? applyingMerchantRules(to: tx) : tx
                if !transactions.contains(where: { $0.id == ruled.id }) {
                    let tx = ruled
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
            if enableExternalSyncEffects {
                BudgetSharedBridge.setActiveCurrency(code: currency.rawValue, localeIdentifier: currency.localeIdentifier)
            }
        }
        guard enableExternalSyncEffects else { return }
        if profiles.isEmpty || activeProfileId == nil {
            BudgetSharedBridge.clearSnapshot()
        } else {
            let snapshot = buildWidgetSnapshot()
            BudgetSharedBridge.saveSnapshot(snapshot)
        }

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
            updatedAt: Date(),
            accentHex: activeAccent.primaryHex,
            accentGlowHex: activeAccent.highlightHex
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

        // budgetapp://add?amount=12.50&title=Coffee%20Shop&location=Oakville&card=1234
        guard host == "add" || path == "/add" else { return }

        var amount: Double? = nil
        var title: String = "Apple Pay Purchase"
        var location: String? = nil
        var cardHint: String? = nil
        var lat: Double? = nil
        var lng: Double? = nil

        for item in components.queryItems ?? [] {
            if item.name == "amount" {
                amount = Self.parseIncomingAmount(item.value)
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

        // Never stage a transaction without a real, positive amount (e.g. an unfilled Shortcuts variable).
        guard let amount else {
            deepLinkErrorMessage = "The link didn't include a valid amount, so nothing was logged. In Shortcuts, insert the \"Numbers\" variable from Get Numbers from Input after amount=."
            return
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

        self.pendingIncomingTransaction = applyingMerchantRules(to: pending)
    }

    /// Parses amounts as Shortcuts and banks send them: "12.50", "$12.50", "CA$1,234.50", "﷼ 3.250",
    /// "12,50" (comma decimal). Returns nil for missing, unparseable, zero or negative-zero values.
    nonisolated static func parseIncomingAmount(_ raw: String?) -> Double? {
        guard let raw else { return nil }
        // Keep digits and separators only; currency codes/symbols and spaces are dropped.
        var cleaned = String(raw.unicodeScalars.filter { CharacterSet.decimalDigits.contains($0) || $0 == "." || $0 == "," }.map(Character.init))
        guard cleaned.contains(where: \.isNumber) else { return nil }

        let lastDot = cleaned.lastIndex(of: ".")
        let lastComma = cleaned.lastIndex(of: ",")
        switch (lastDot, lastComma) {
        case let (dot?, comma?):
            if dot > comma {
                // 1,234.50 → commas are thousands separators
                cleaned.removeAll { $0 == "," }
            } else {
                // 1.234,50 → dots are thousands separators, comma is the decimal mark
                cleaned.removeAll { $0 == "." }
                cleaned = cleaned.replacingOccurrences(of: ",", with: ".")
            }
        case (nil, let comma?):
            let fractionDigits = cleaned.distance(from: comma, to: cleaned.endIndex) - 1
            let commaCount = cleaned.filter { $0 == "," }.count
            if commaCount == 1 && fractionDigits != 3 {
                // 12,50 → comma decimal mark
                cleaned = cleaned.replacingOccurrences(of: ",", with: ".")
            } else {
                // 1,234 or 1,234,567 → thousands separators
                cleaned.removeAll { $0 == "," }
            }
        default:
            break
        }
        // Multiple dots left over (e.g. "1.234.567") are thousands separators.
        if cleaned.filter({ $0 == "." }).count > 1 {
            cleaned.removeAll { $0 == "." }
        }

        guard let value = Double(cleaned), value.isFinite, value > 0 else { return nil }
        return value
    }
}
