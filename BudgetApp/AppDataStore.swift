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

    var canDeleteActiveProfile: Bool { activeProfile != nil }

    var activeAccent: H2ThemeAccent {
        let accent = SeasonLook.colours ? SeasonLook.colour(SeasonLook.current()) : activeProfile?.themeAccent ?? .royalPurple
        H2Theme.accent = accent
        return accent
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
        activeAccent.colorScheme ?? appearanceMode.colorScheme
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

    @Published var walletCardSortMode: WalletSortMode = WalletSortMode(rawValue: UserDefaults.standard.string(forKey: "h2_wallet_card_sort_v1") ?? "") ?? .smartMostUsed {
        didSet { defaults.set(walletCardSortMode.rawValue, forKey: "h2_wallet_card_sort_v1") }
    }

    @Published var bankSortMode: WalletSortMode = WalletSortMode(rawValue: UserDefaults.standard.string(forKey: "h2_bank_sort_v1") ?? "") ?? .smartMostUsed {
        didSet { defaults.set(bankSortMode.rawValue, forKey: "h2_bank_sort_v1") }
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

    /// Investment accounts, gold & the tools. Investments & gold are never sent to BUDget Cloud.
    @Published var growth = GrowthPlan() {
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

    private var suppressExternalSyncForExternalPrivacyUpdate = false

    @Published var isPrivacyMode: Bool = false {
        didSet {
            if enableExternalSyncEffects && !suppressExternalSyncForExternalPrivacyUpdate {
                BudgetSharedBridge.setPrivacyModeEnabled(isPrivacyMode)
            }
            if !suppressExternalSyncForExternalPrivacyUpdate {
                syncExternalSurfaces()
            }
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
    /// Set after a correct password when the account has 2FA on; cleared on success or expiry.
    private(set) var pendingTwoFactorChallenge: TwoFactorChallenge?
    @Published var requestedTabIndex: Int? = nil
    @Published var requestedWalletSection: Int? = nil
    @Published var pendingDeepLinkURL: URL? = nil
    @Published var shouldOpenAddTransaction: Bool = false
    @Published var shouldOpenAICoach: Bool = false
    @Published var requestedTool: PowerTool?
    @Published var shouldOpenSettings: Bool = false
    @Published var shouldPresentShareImportReview: Bool = false
    @Published var shouldOpenSpotlightSearch: Bool = false
    @Published var shouldOpenWrapped: Bool = false
    @Published var shouldOpenCashFlowRunway: Bool = false
    @Published var checkoutAssistantPlace: String? = nil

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

    // MARK: BUDget Cloud

    /// The cloud account each local profile syncs with.
    @Published var cloudLinks: [UUID: String] = [:] {
        didSet { defaults.set(Dictionary(uniqueKeysWithValues: cloudLinks.map { ($0.key.uuidString, $0.value) }), forKey: cloudLinksKey) }
    }
    private let cloudLinksKey = "app_cloud_links_v1"
    /// Profiles whose cloud account is being deleted. Syncing stays off for them, even after a relaunch,
    /// because a half-deleted account must never be read as "these items were deleted elsewhere".
    @Published private(set) var cloudDeletionPending: Set<UUID> = [] {
        didSet {
            guard cloudDeletionPending != oldValue else { return }
            defaults.set(cloudDeletionPending.map(\.uuidString), forKey: cloudDeletionPendingKey)
        }
    }
    private let cloudDeletionPendingKey = "app_cloud_deletion_pending_v1"
    var onLedgerChange: (() -> Void)?
    var onCloudUnlink: ((UUID) -> Void)?
    /// Cards whose balance was typed in or came from a bank, rather than changed by a transaction.
    /// Saved, so a correction isn't lost if the app closes before it syncs.
    private(set) var cloudEditedBalances: Set<UUID> = [] {
        didSet {
            guard cloudEditedBalances != oldValue else { return }
            defaults.set(cloudEditedBalances.map(\.uuidString), forKey: cloudEditedBalancesKey)
        }
    }
    private let cloudEditedBalancesKey = "app_cloud_edited_balances_v1"
    var isActiveProfileSynced: Bool { activeProfileId.map { cloudLinks[$0] != nil } ?? false }

    /// Marks the start of a cloud account deletion. The budget on this device is never touched.
    func beginCloudDeletion(_ profileID: UUID) { cloudDeletionPending.insert(profileID) }

    /// Called once the cloud account is gone: forgets the link. The budget stays.
    func endCloudDeletion(_ profileID: UUID) {
        cloudLinks[profileID] = nil
        cloudDeletionPending.remove(profileID)
    }

    /// Shows changes from the cloud without sending them back.
    func applyCloudChanges(_ ledger: AccountLedgerBundle, cycleStartDay: Int) {
        guard ledger.accountId == activeProfileId else { return }
        // Other profiles' corrections stay until those profiles sync.
        cloudEditedBalances.subtract(cards.map(\.id))
        if let idx = profiles.firstIndex(where: { $0.id == ledger.accountId }), profiles[idx].cycleStartDay != cycleStartDay {
            profiles[idx].cycleStartDay = cycleStartDay
            database.saveProfile(profiles[idx])
        }
        isHydrating = true
        var changed = false
        func set<Value: Equatable>(_ path: ReferenceWritableKeyPath<AppDataStore, Value>, _ value: Value) {
            guard self[keyPath: path] != value else { return }
            self[keyPath: path] = value
            changed = true
        }
        set(\.categories, ledger.categories)
        set(\.transactions, ledger.transactions)
        set(\.monthlyBills, ledger.monthlyBills)
        set(\.incomeSources, ledger.incomeSources)
        set(\.debts, ledger.debts)
        set(\.savingsGoals, ledger.savingsGoals)
        set(\.cards, ledger.cards)
        set(\.manualAssetsBalance, ledger.manualAssetsBalance)
        // A receipt deleted on another device takes its photo here with it.
        let kept = Set(ledger.growth.keptReceipts.map(\.id))
        ReceiptPhotos.delete(growth.keptReceipts.filter { !kept.contains($0.id) })
        set(\.growth, ledger.growth)
        isHydrating = false
        guard changed else { return }
        accountUpdatedAt = Date()
        if let bundle = currentBundleSnapshot() { database.saveBundle(bundle) }
        syncExternalSurfaces()
        broadcastCrossDeviceSync()
    }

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
        for (id, userID) in defaults.dictionary(forKey: cloudLinksKey) as? [String: String] ?? [:] {
            if let id = UUID(uuidString: id) { cloudLinks[id] = userID }
        }
        cloudEditedBalances = Set((defaults.stringArray(forKey: cloudEditedBalancesKey) ?? []).compactMap(UUID.init))
        cloudDeletionPending = Set((defaults.stringArray(forKey: cloudDeletionPendingKey) ?? []).compactMap(UUID.init))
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

    /// Usernames that the launch-time owner checks treat specially. New profiles can't use them.
    static func isReservedOwnerUsername(_ username: String) -> Bool { isHishamOwnerUsername(username) }

    private static func isHishamOwnerUsername(_ username: String) -> Bool {
        hishamOwnerUsernames.contains(username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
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
           // A Watch or TV copy leaves things out, so it can never start an account.
           !CrossDeviceSyncService.isCompanionSource(cloudPacket.sourceDeviceName),
           !cloudPacket.profiles.isEmpty {
            let tombstones = deletedAccountIDs
            let candidateProfiles = cloudPacket.profiles.filter { !tombstones.contains($0.id) }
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

        // Never remove profiles here. Only the user can delete one, with `deleteAccount(id:)`.
        let initialSavedId = defaults.string(forKey: activeProfileStorageKey).flatMap(UUID.init(uuidString:))

        // 3. Seed & persist Hisham Hisham's owner accounts (h2 Personal, h2e Family, h2b Business) in SQLite
        var didMutateOwnerProfiles = false
        if seedDefaultOwnerAccounts {
            didMutateOwnerProfiles = ensureHishamOwnerAccountsPersisted(&loadedProfiles)
            defaults.set(true, forKey: legacyMigrationCompletedKey)
            defaults.set(true, forKey: ownerAccountsSeededVersionKey)
        }

        self.profiles = loadedProfiles

        if loadedProfiles.isEmpty {
            self.activeProfileId = nil
            self.isSignedIn = false
            defaults.removeObject(forKey: activeProfileStorageKey)
            defaults.set(false, forKey: sessionSignedInKey)
            resetInMemoryCollectionsToEmpty()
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
            if seedDefaultOwnerAccounts { connectOwnerAccountsOnce() }
            if didMutateOwnerProfiles && enableExternalSyncEffects && !Self.isRunningUnitTests {
                broadcast(buildSyncPacket())
            }
        }
    }

    /// False if the ledger is missing or can't be read, so a profile is never removed on a guess.
    private func hasNoUserData(_ accountId: UUID) -> Bool {
        guard let b = database.fetchBundle(for: accountId) else { return false }
        return b.transactions.isEmpty && b.monthlyBills.isEmpty && b.incomeSources.isEmpty && b.debts.isEmpty
            && b.savingsGoals.isEmpty && b.cards.isEmpty && b.bankConnections.isEmpty && b.familyMembers.isEmpty
            && b.billSplits.isEmpty && b.businessMembers.isEmpty && b.expenseClaims.isEmpty && b.businessInvoices.isEmpty
            && b.friends.isEmpty && b.outings.isEmpty && b.merchantRules.isEmpty && b.manualAssetsBalance == 0 && b.growth.isEmpty
            && b.categories.allSatisfy { $0.budgetLimit == 0 }
    }

    private func ensureHishamOwnerAccountsPersisted(_ loadedProfiles: inout [UserAccountProfile]) -> Bool {
        var didMutate = false
        var resolvedByUsername: [String: UserAccountProfile] = [:]
        var removedIds: Set<UUID> = []

        // If several records share an owner username, use the one with the most data and remove empty ones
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
                for duplicate in matches where duplicate.id != primary.id && hasNoUserData(duplicate.id) {
                    database.deleteProfile(id: duplicate.id)
                    removedIds.insert(duplicate.id)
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
                // A PBKDF2 hash was written by this seeding step, a sign-in upgrade or a password change,
                // so skip the (deliberately slow) re-verification on every launch.
                if let seedPassword = ownerSeedPassword,
                   existing.passwordHash.isEmpty || (!passwordCustomized && !existing.hasModernPasswordHash && !existing.verifyPassword(seedPassword)) {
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

        // Includes a second profile with an owner username, if it holds data.
        let canonicalIds = Set(canonicalOwners.map(\.id))
        let extraProfiles = loadedProfiles.filter {
            !canonicalIds.contains($0.id) && !removedIds.contains($0.id)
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
        growth = GrowthPlan()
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
        self.growth = bundle.growth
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

    func currentBundleSnapshot() -> AccountLedgerBundle? {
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
            growth: growth,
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
        onLedgerChange?()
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

    /// Convenience wrapper: true only when the account is fully signed in (no 2FA step pending).
    @discardableResult
    func signIn(usernameOrEmail: String, password: String) -> Bool {
        attemptSignIn(usernameOrEmail: usernameOrEmail, password: password) == .success
    }

    /// Which accounts are connected: profile ID → group. Only on this device.
    var accountGroups: [String: String] {
        get { defaults.dictionary(forKey: "h2_account_groups_v1") as? [String: String] ?? [:] }
        set {
            objectWillChange.send()
            defaults.set(newValue, forKey: "h2_account_groups_v1")
        }
    }

    /// The owner's own accounts belong together, so they start out connected.
    private func connectOwnerAccountsOnce() {
        let key = "h2_owner_accounts_connected_v1"
        guard !defaults.bool(forKey: key) else { return }
        let owners = Self.hishamOwnerSpecs.compactMap { spec in profiles.first { $0.username.lowercased() == spec.username } }
        guard let first = owners.first, owners.count > 1 else { return }
        owners.dropFirst().forEach { connectAccounts(first.id, $0.id) }
        defaults.set(true, forKey: key)
    }

    func quickSignIn(profile: UserAccountProfile) {
        activateProfile(profile)
    }

    func createFreshAccount(
        id: UUID = UUID(),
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
            id: id,
            username: uniqueUsername(from: cleanUsername.isEmpty ? displayName.lowercased().replacingOccurrences(of: " ", with: "") : cleanUsername),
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
        // A cloud account's currency can't change.
        if let currency, !isActiveProfileSynced {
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
            onLedgerChange?()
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
            copy.overdraftLimit = copy.overdraftLimit.map { oldCurrency.convert($0, to: newCurrency) }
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
        growth = growth.converted { oldCurrency.convert($0, to: newCurrency) }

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
        SpotlightIndexer.clearAllIndex()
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
        let wasActive = (activeProfileId == id)
        markAccountDeleted(id)
        cloudLinks[id] = nil
        cloudDeletionPending.remove(id)
        onCloudUnlink?(id)
        CloudAccount.forget(profileID: id)
        ReceiptPhotos.delete((id == activeProfileId ? growth : database.fetchBundle(for: id)?.growth)?.keptReceipts ?? [])
        CloudBackup.turnOff(id)
        QuickLogSettings.remove(for: id)
        HealthVault.erase(id)
        ListKeeper.erase(id)
        BuddyMemory.erase(id)
        BusinessKeeper.erase(id)
        ContactDetails.remove(for: id)
        disconnectAccount(id)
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
                    await NotificationAndSecurityService.clearCardReminders()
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
        case missingRules([PasswordRule])
        case lockedOut(until: Date)

        var errorDescription: String? {
            switch self {
            case .notSignedIn: return "Sign in to change your password."
            case .currentPasswordIncorrect: return "Your current password is incorrect."
            case .tooShort: return "Use at least 10 characters."
            case .mismatch: return "The new passwords don't match."
            case .sameAsCurrent: return "Choose a password different from your current one."
            case .missingRules(let rules): return "Still needed: " + rules.map { $0.title.lowercased() }.joined(separator: ", ") + "."
            case .lockedOut(let until): return SignInOutcome.lockedOut(until: until).message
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
        if !profile.passwordHash.isEmpty, case .failure(let problem) = confirmActivePassword(current) {
            if case .lockedOut(let until) = problem { return .failure(.lockedOut(until: until)) }
            return .failure(.currentPasswordIncorrect)
        }
        guard newPassword.count >= PasswordRule.minimumLength else { return .failure(.tooShort) }
        guard newPassword == confirm else { return .failure(.mismatch) }
        let missing = PasswordRule.unmet(by: newPassword, personal: personalInfo(for: profile))
        guard missing.isEmpty else { return .failure(.missingRules(missing)) }
        guard !profile.verifyPassword(newPassword) || profile.passwordHash.isEmpty else { return .failure(.sameAsCurrent) }

        // Recovery codes are hashed with the same salt, so a new one would stop them from working.
        let salt = profile.recoveryCodeHashes.isEmpty ? UUID().uuidString : profile.salt
        profiles[idx].salt = salt
        profiles[idx].passwordHash = UserAccountProfile.hashPassword(newPassword, salt: salt)
        profiles[idx].passwordChangedAt = Date()
        database.saveProfile(profiles[idx])
        defaults.set(true, forKey: Self.passwordCustomizedKey(for: activeProfileId))
        logSecurityEvent(.passwordChanged, accountId: activeProfileId)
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
                    // LiveActivityPrivacyToggleIntent already wrote shared defaults, updated the Live Activity, and reloaded widgets.
                    self.suppressExternalSyncForExternalPrivacyUpdate = true
                    self.isPrivacyMode = sharedPrivacy
                    self.suppressExternalSyncForExternalPrivacyUpdate = false
                }
                if self.syncPendingWidgetActions() {
                    self.syncExternalSurfaces()
                }
            }
        }
    }

    // MARK: - Cross-Device Sync Integration

    private func configureSyncCallbacks() {
        CrossDeviceSyncService.shared.onReceiveRemotePacket = { [weak self] packet in
            self?.mergeRemoteSyncPacket(packet)
        }
        CrossDeviceSyncService.shared.onWatchNeedsSnapshot = { [weak self] in
            self?.broadcastCrossDeviceSync()
        }
        CrossDeviceSyncService.shared.onReceiveCompanionTransactions = { [weak self] transactions, accountId in
            self?.importCompanionTransactions(transactions, accountId: accountId)
        }
        SecureVaultStore.shared.onOpenPassesChanged = { [weak self] in
            self?.syncExternalSurfaces()
            self?.broadcastCrossDeviceSync()
        }
        NotificationCenter.default.addObserver(forName: .h2SharedTelemetryChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                self?.broadcastCrossDeviceSync()
            }
        }
    }

    func buildSyncPacket() -> H2CrossDeviceSyncPacket {
        // Only owner vaults leave this device when the owner accounts are seeded (production builds).
        buildSyncPacket(for: seedDefaultOwnerAccounts
            ? profiles.filter { CrossDeviceSyncService.isSyncableOwner($0.username) }
            : profiles)
    }

    /// What the paired Watch gets: the open account & the ones connected to it, never someone else's.
    /// The Watch can't sign in, so passwords, PINs & 2-step secrets stay on the iPhone.
    func buildWatchPacket() -> H2CrossDeviceSyncPacket {
        var packet = buildSyncPacket(for: linkedAccounts)
        for i in packet.profiles.indices {
            packet.profiles[i].passwordHash = ""
            packet.profiles[i].salt = ""
            packet.profiles[i].twoFactorSecret = nil
            packet.profiles[i].recoveryCodeHashes = []
        }
        for i in packet.bundles.indices {
            for j in packet.bundles[i].familyMembers.indices { packet.bundles[i].familyMembers[j].pinCode = "" }
            for j in packet.bundles[i].businessMembers.indices { packet.bundles[i].businessMembers[j].pinCode = "" }
        }
        return packet
    }

    private func buildSyncPacket(for outgoingProfiles: [UserAccountProfile]) -> H2CrossDeviceSyncPacket {
        var bundles: [AccountLedgerBundle] = []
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
        let currentBudStyle = defaults.string(forKey: BudCoinStyle.key) ?? BudgetSharedBridge.budCoinStyleRaw()
        let currentOutfit = defaults.string(forKey: AppIconChoice.key) ?? BudgetSharedBridge.buddyOutfitRaw()
        let syncedOpenPasses = enableExternalSyncEffects && !Self.isRunningUnitTests
            ? SecureVaultStore.shared.openPassPayloadsForSync()
            : nil
        let syncedTelemetry = enableExternalSyncEffects && !Self.isRunningUnitTests
            ? WatchSyncedTelemetry.captureFromAppGroup()
            : nil
        return H2CrossDeviceSyncPacket(
            profiles: outgoingProfiles,
            bundles: bundles,
            activeAccountId: outgoingActiveId,
            lastSyncedAt: Date(),
            sourceDeviceName: CrossDeviceSyncService.currentDeviceName,
            quickEntries: outgoingActiveId != nil && outgoingActiveId == activeProfileId
                ? [activeProfileId?.uuidString ?? "": currentQuickEntries()]
                : nil,
            budCoinStyleRaw: currentBudStyle,
            activeAppIconRaw: currentOutfit,
            openPasses: syncedOpenPasses,
            watchTelemetry: syncedTelemetry
        )
    }

    func broadcastCrossDeviceSync() {
        guard !isHydrating, enableExternalSyncEffects, !Self.isRunningUnitTests else { return }
        if profiles.isEmpty {
            CrossDeviceSyncService.shared.clearSyncPacket()
            return
        }
        let packet = buildSyncPacket()
        broadcast(packet)
    }

    /// Profiles that sync with BUDget Cloud use only that. The Apple Watch still gets them from this phone.
    private func broadcast(_ packet: H2CrossDeviceSyncPacket) {
        var iCloudPacket = packet
        iCloudPacket.profiles.removeAll { cloudLinks[$0.id] != nil }
        iCloudPacket.bundles.removeAll { cloudLinks[$0.accountId] != nil }
        if let id = iCloudPacket.activeAccountId, cloudLinks[id] != nil { iCloudPacket.activeAccountId = iCloudPacket.profiles.first?.id }
        CrossDeviceSyncService.shared.broadcastPacket(packet, iCloudPacket: iCloudPacket, watchPacket: buildWatchPacket())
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
            guard !tombstones.contains(profile.id), cloudLinks[profile.id] == nil else { return false }
            if seedDefaultOwnerAccounts && !CrossDeviceSyncService.isSyncableOwner(profile.username) {
                return false
            }
            return true
        }
        let validProfileIds = Set(validProfiles.map(\.id))
        let validBundles = packet.bundles.filter { bundle in
            guard !tombstones.contains(bundle.accountId), cloudLinks[bundle.accountId] == nil else { return false }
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

        for var remoteBundle in validBundles {
            // Older versions of the app leave this out.
            if remoteBundle.growth.isEmpty, let local = database.fetchBundle(for: remoteBundle.accountId) { remoteBundle.growth = local.growth }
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
                    self.growth = remoteBundle.growth
                    self.accountUpdatedAt = remoteBundle.updatedAt
                }
            }
        }
        if let remoteBudStyle = packet.budCoinStyleRaw, !remoteBudStyle.isEmpty,
           BudCoinStyle(rawValue: remoteBudStyle) != nil {
            defaults.set(remoteBudStyle, forKey: BudCoinStyle.key)
            BudgetSharedBridge.setBudCoinStyle(remoteBudStyle)
        }
        if let remoteOutfit = packet.activeAppIconRaw, !remoteOutfit.isEmpty,
           let choice = AppIconChoice(rawValue: remoteOutfit) {
            defaults.set(choice.rawValue, forKey: AppIconChoice.key)
            BudgetSharedBridge.setBuddyOutfitRaw(choice.rawValue)
            SharedBuddy.save(SeasonLook.outfit(choice).buddy, hasLightFace: SeasonLook.outfit(choice) == .white)
        }
        if let remotePasses = packet.openPasses, !remotePasses.isEmpty,
           WatchPassBridge.load().isEmpty {
            WatchPassBridge.save(remotePasses)
        }
        if let remoteStudio = packet.watchTelemetry?.widgetStudio,
           remoteStudio.updatedAt > WidgetStudioConfig.load().updatedAt {
            WidgetStudioConfig.save(remoteStudio)
        }
        syncExternalSurfaces()
    }

    // MARK: - Companion (Watch / TV) Merge

    private let importedCompanionTxIdsKey = "h2_companion_imported_tx_ids_v1"

    /// Tag the Watch puts on expenses it creates. Only these are imported from Watch snapshots, so an
    /// older snapshot can never bring back a transaction you deleted on the iPhone.
    static let watchOriginTag = "watch"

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
        let linked = Set(linkedAccounts.map(\.id))

        for remote in packet.bundles {
            guard !tombstones.contains(remote.accountId),
                  let profile = profiles.first(where: { $0.id == remote.accountId }) else { continue }
            if seedDefaultOwnerAccounts && !CrossDeviceSyncService.isSyncableOwner(profile.username) && !linked.contains(profile.id) { continue }

            let isActive = remote.accountId == activeProfileId
            guard var local = isActive ? currentBundleSnapshot() : database.fetchBundle(for: remote.accountId) else { continue }

            let localIds = Set(local.transactions.map(\.id))
            let candidates = packet.sourceDeviceName == "Apple Watch"
                ? remote.transactions.filter { $0.tags.contains(Self.watchOriginTag) }
                : remote.transactions
            let newTransactions = candidates.filter { !localIds.contains($0.id) && !seen.contains($0.id) }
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
                    setBillPaid(id: billId, paid)
                }
            } else {
                for tx in newTransactions.sorted(by: { $0.date < $1.date }) {
                    local.transactions.insert(tx, at: 0)
                    Self.applyCardBalanceDelta(for: tx, multiplier: 1.0, cards: &local.cards)
                }
                for (billId, paid) in paidOverrides {
                    if let idx = local.monthlyBills.firstIndex(where: { $0.id == billId }) {
                        local.monthlyBills[idx].isPaidThisMonth = paid
                        let purchaseID = BillPayment.purchaseID(for: billId, cycleStartDay: profile.cycleStartDay)
                        let existing = local.transactions.first { $0.id == purchaseID }
                        if paid, existing == nil, local.monthlyBills[idx].amount > 0 {
                            local.transactions.insert(BillPayment.purchase(for: local.monthlyBills[idx], id: purchaseID, categories: local.categories), at: 0)
                        } else if !paid, let existing {
                            Self.applyCardBalanceDelta(for: existing, multiplier: -1.0, cards: &local.cards)
                            local.transactions.removeAll { $0.id == purchaseID }
                        }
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

    /// Imports expenses queued from the Watch (transferUserInfo). Each ID is imported at most once,
    /// even if the same expense also arrives inside a Watch snapshot.
    func importCompanionTransactions(_ incoming: [AppTransaction], accountId: UUID) {
        // Only the paired Watch sends these, & it only knows accounts this iPhone gave it.
        guard !deletedAccountIDs.contains(accountId), profiles.contains(where: { $0.id == accountId }) else { return }

        let isActive = accountId == activeProfileId
        guard var local = isActive ? currentBundleSnapshot() : database.fetchBundle(for: accountId) else { return }

        var seen = importedCompanionTransactionIDs
        let localIds = Set(local.transactions.map(\.id))
        var fresh: [AppTransaction] = []
        for tx in incoming where !localIds.contains(tx.id) && !seen.contains(tx.id) {
            seen.insert(tx.id)
            fresh.append(tx)
        }
        guard !fresh.isEmpty else { return }
        importedCompanionTransactionIDs = seen

        if isActive {
            for tx in fresh.sorted(by: { $0.date < $1.date }) {
                addTransaction(tx)
            }
        } else {
            for tx in fresh.sorted(by: { $0.date < $1.date }) {
                local.transactions.insert(tx, at: 0)
                Self.applyCardBalanceDelta(for: tx, multiplier: 1.0, cards: &local.cards)
            }
            local.updatedAt = Date()
            database.saveBundle(local)
        }

        CrossDeviceSyncService.shared.lastSyncDate = Date()
        syncExternalSurfaces()
        // Echo the updated ledger back so the Watch can confirm the expense arrived.
        broadcastCrossDeviceSync()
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

    /// Every category budget that isn't already counted as a bill or a debt payment.
    var planMiscBudget: Double {
        let counted = ["Shelter", "Housing", "Utilit", "Phone", "Internet", "Subscription", "Debt", "Fees"]
        return categories.filter { category in
            !counted.contains { category.name.localizedCaseInsensitiveContains($0) }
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

    /// Budgets are monthly, so money in and out count this calendar month only.
    var totalIncome: Double { thisMonthIncome }

    var totalExpense: Double { thisMonthExpense }

    /// This month's money in minus money out.
    var netBalance: Double { totalIncome - totalExpense }

    /// What would remain after paying off every card, overdraft and debt. Below zero means it's owed.
    var moneyAfterDebt: Double {
        cards.reduce(0) { $0 + ($1.isCredit ? -$1.currentBalance : $1.currentBalance) } - totalDebtBalance
    }

    /// Everything that can be spent now, across every card. Without cards it's this month's net.
    var moneyLeft: Double {
        cards.isEmpty ? netBalance : cards.reduce(0) { $0 + $1.available }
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

    /// Goes past 1 once the month is over budget.
    var overallBudgetProgress: Double {
        guard totalBudgetLimit > 0 else { return 0 }
        return totalExpense / totalBudgetLimit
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
        let cal = Calendar.current
        let expenses = transactions.filter { $0.type == .expense && cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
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
        totalSavingsAccumulated + totalCardCashBalances + manualAssetsBalance + growth.total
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

    /// Spent in this category this calendar month.
    func spentForCategory(id: UUID) -> Double {
        let cal = Calendar.current
        return transactions
            .filter { $0.categoryId == id && $0.type == .expense && cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
    }

    /// Money that came in under this category this calendar month.
    func receivedForCategory(id: UUID) -> Double {
        let cal = Calendar.current
        return transactions
            .filter { $0.categoryId == id && $0.type == .income && cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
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
        return categories.first { $0.name.localizedCaseInsensitiveContains("Random") || $0.name.localizedCaseInsensitiveContains("Miscellaneous Exp") || $0.name.localizedCaseInsensitiveContains("Lifestyle") } ?? categories.first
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

        // In the profile's currency and the app's language.
        if canAfford && amount <= currentDaily * 2.5 {
            headline = l("Yes — Fits Comfortably")
            detail = String(format: l("Leaves %@ across your remaining %ld days (%@/day)."), money(max(0, remainingAfter)), daysRemainingInMonth, money(newDaily))
        } else if canAfford {
            headline = l("Affordable, Tightens Daily Pace")
            detail = String(format: l("You stay under your monthly cap, but your Safe-to-Spend drops from %@ to %@/day."), money(currentDaily), money(newDaily))
        } else {
            headline = l("Over Budget Warning")
            detail = String(format: l("This purchase exceeds your remaining limit by %@."), money(abs(min(remainingAfter, catRemainingAfter ?? remainingAfter))))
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

    // MARK: - Wallet Cards CRUD & Reordering

    func addCard(_ card: WalletCard) {
        cards.append(card)
    }

    func updateCard(_ card: WalletCard) {
        if let idx = cards.firstIndex(where: { $0.id == card.id }) {
            if cards[idx].currentBalance != card.currentBalance { cloudEditedBalances.insert(card.id) }
            cards[idx] = card
        }
    }

    func deleteCard(id: UUID) {
        cards.removeAll { $0.id == id }
        CardSecretVault.delete(for: id)
    }

    func usageScore(for card: WalletCard) -> Int {
        let txHits = transactions.reduce(0) { $0 + ($1.cardId == card.id ? 1 : 0) }
        return max(card.useCount, 0) + txHits
    }

    func usageScore(for bank: BankConnection) -> Int {
        let linkedScore = bank.linkedCardId.flatMap { linked in cards.first(where: { $0.id == linked }).map { usageScore(for: $0) } } ?? 0
        return max(bank.useCount, 0) + linkedScore
    }

    func displayedCards(matching query: String = "") -> [WalletCard] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered: [WalletCard]
        if clean.isEmpty {
            filtered = cards
        } else {
            filtered = cards.filter { card in
                card.nickname.localizedCaseInsensitiveContains(clean)
                || card.issuer.localizedCaseInsensitiveContains(clean)
                || card.network.rawValue.localizedCaseInsensitiveContains(clean)
                || card.last4.localizedCaseInsensitiveContains(clean)
                || (card.cardholderName ?? "").localizedCaseInsensitiveContains(clean)
                || (card.notes ?? "").localizedCaseInsensitiveContains(clean)
                || (card.supportPhone ?? "").localizedCaseInsensitiveContains(clean)
                || (card.billingPostalCode ?? "").localizedCaseInsensitiveContains(clean)
            }
        }
        switch walletCardSortMode {
        case .customOrder:
            return filtered
        case .smartMostUsed:
            let orderIndex = Dictionary(uniqueKeysWithValues: cards.enumerated().map { ($1.id, $0) })
            return filtered.sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
                let lScore = usageScore(for: lhs)
                let rScore = usageScore(for: rhs)
                if lScore != rScore { return lScore > rScore }
                if lhs.lastUsedAt != rhs.lastUsedAt {
                    return (lhs.lastUsedAt ?? .distantPast) > (rhs.lastUsedAt ?? .distantPast)
                }
                return (orderIndex[lhs.id] ?? 0) < (orderIndex[rhs.id] ?? 0)
            }
        case .availableBalance:
            return filtered.sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
                return lhs.available > rhs.available
            }
        case .alphabetical:
            return filtered.sorted { lhs, rhs in
                lhs.nickname.localizedCaseInsensitiveCompare(rhs.nickname) == .orderedAscending
            }
        }
    }

    func displayedBankConnections(matching query: String = "") -> [BankConnection] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered: [BankConnection]
        if clean.isEmpty {
            filtered = bankConnections
        } else {
            filtered = bankConnections.filter { bank in
                bank.institutionName.localizedCaseInsensitiveContains(clean)
                || bank.accountNickname.localizedCaseInsensitiveContains(clean)
                || bank.accountType.rawValue.localizedCaseInsensitiveContains(clean)
                || bank.accountMask.localizedCaseInsensitiveContains(clean)
                || bank.provider.rawValue.localizedCaseInsensitiveContains(clean)
                || bank.currencyCode.localizedCaseInsensitiveContains(clean)
                || (bank.routingHint ?? "").localizedCaseInsensitiveContains(clean)
            }
        }
        switch bankSortMode {
        case .customOrder:
            return filtered
        case .smartMostUsed:
            let orderIndex = Dictionary(uniqueKeysWithValues: bankConnections.enumerated().map { ($1.id, $0) })
            return filtered.sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
                let lScore = usageScore(for: lhs)
                let rScore = usageScore(for: rhs)
                if lScore != rScore { return lScore > rScore }
                if lhs.lastUsedAt != rhs.lastUsedAt {
                    return (lhs.lastUsedAt ?? .distantPast) > (rhs.lastUsedAt ?? .distantPast)
                }
                return (orderIndex[lhs.id] ?? 0) < (orderIndex[rhs.id] ?? 0)
            }
        case .availableBalance:
            return filtered.sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
                return lhs.currentBalance > rhs.currentBalance
            }
        case .alphabetical:
            return filtered.sorted { lhs, rhs in
                lhs.institutionName.localizedCaseInsensitiveCompare(rhs.institutionName) == .orderedAscending
            }
        }
    }

    func moveCards(fromOffsets source: IndexSet, toOffset destination: Int) {
        cards.move(fromOffsets: source, toOffset: destination)
        walletCardSortMode = .customOrder
    }

    func moveBankConnections(fromOffsets source: IndexSet, toOffset destination: Int) {
        bankConnections.move(fromOffsets: source, toOffset: destination)
        bankSortMode = .customOrder
    }

    func applyMostUsedOrderToCards() {
        walletCardSortMode = .smartMostUsed
        cards = displayedCards()
    }

    func applyMostUsedOrderToBanks() {
        bankSortMode = .smartMostUsed
        bankConnections = displayedBankConnections()
    }

    func togglePinCard(id: UUID) {
        guard let idx = cards.firstIndex(where: { $0.id == id }) else { return }
        cards[idx].isPinned.toggle()
    }

    func togglePinBankConnection(id: UUID) {
        guard let idx = bankConnections.firstIndex(where: { $0.id == id }) else { return }
        bankConnections[idx].isPinned.toggle()
    }

    func recordCardUsed(id: UUID) {
        guard let idx = cards.firstIndex(where: { $0.id == id }) else { return }
        cards[idx].useCount += 1
        cards[idx].lastUsedAt = Date()
        if let bankIdx = bankConnections.firstIndex(where: { $0.linkedCardId == id }) {
            bankConnections[bankIdx].useCount += 1
            bankConnections[bankIdx].lastUsedAt = Date()
        }
    }

    func recordBankUsed(id: UUID) {
        guard let idx = bankConnections.firstIndex(where: { $0.id == id }) else { return }
        bankConnections[idx].useCount += 1
        bankConnections[idx].lastUsedAt = Date()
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
        CardSecretVault.delete(for: id)
    }

    @discardableResult
    /// True when the ledger already holds this bank entry (same reference ID, or same amount, title and time on this connection).
    func isDuplicateBankEntry(_ item: AppTransaction, connectionId: UUID) -> Bool {
        transactions.contains { existing in
            if let refA = existing.bankReferenceId, let refB = item.bankReferenceId, !refA.isEmpty, refA == refB {
                return true
            }
            let sameAmount = abs(existing.amount - item.amount) < 0.0005
            // An Apple Pay tap is already in the ledger when the bank statement lists the same purchase.
            if sameAmount, existing.paymentMethod == .applePay, (existing.bankReferenceId ?? "").isEmpty, existing.type == item.type,
               abs(existing.date.timeIntervalSince(item.date)) < 3 * 86_400 {
                let a = MerchantNormalizer.merchantKey(existing.title), b = MerchantNormalizer.merchantKey(item.title)
                if !a.isEmpty, !b.isEmpty, a.contains(b) || b.contains(a) { return true }
            }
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
                    cloudEditedBalances.insert(cardId)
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
        guard let data = try? Data(contentsOf: url) else {
            return .failure(.unreadable)
        }

        let isPDF = url.pathExtension.lowercased() == "pdf"
        let rawText: String? = isPDF ? nil : (String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1))
        if !isPDF && rawText == nil {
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

        let batch: ParsedBankBatch
        if isPDF {
            batch = BankFeedService.parsePDFStatementData(
                data,
                connection: connection,
                categories: categories,
                categoryResolver: { [weak self] title in self?.suggestedCategory(forTitle: title) }
            )
        } else {
            batch = BankFeedService.parseStatementData(
                rawText ?? "",
                fileExtension: url.pathExtension,
                connection: connection,
                categories: categories,
                categoryResolver: { [weak self] title in self?.suggestedCategory(forTitle: title) }
            )
        }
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
        // Added in one go, so the ledger is saved once and not after every row.
        var updated = transactions
        for tx in chosen {
            var enriched = tx
            enriched.bankConnectionId = preview.connection.id
            if !categories.contains(where: { $0.id == enriched.categoryId }) {
                enriched.categoryId = (suggestedCategory(forTitle: enriched.title) ?? categories.first)?.id ?? UUID()
            }
            updated.append(enriched)
        }
        if let idx = bankConnections.firstIndex(where: { $0.id == preview.connection.id }) {
            bankConnections[idx].lastSyncedAt = Date()
            if let balance = preview.reportedBalance {
                bankConnections[idx].currentBalance = balance
                if let cardId = bankConnections[idx].linkedCardId,
                   let cIdx = cards.firstIndex(where: { $0.id == cardId }) {
                    cloudEditedBalances.insert(cardId)
                    cards[cIdx].currentBalance = balance
                }
            }
        }
        transactions = updated.sorted { $0.date > $1.date }
        return chosen.count
    }

    func importBankStatement(url: URL, connectionId: UUID? = nil) -> (added: Int, message: String) {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess { url.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: url) else {
            return (0, "Unable to read statement file.")
        }

        let isPDF = url.pathExtension.lowercased() == "pdf"
        let rawText: String? = isPDF ? nil : (String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1))
        if !isPDF && rawText == nil {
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

        let batch: ParsedBankBatch
        if isPDF {
            batch = BankFeedService.parsePDFStatementData(
                data,
                connection: targetConn,
                categories: categories,
                categoryResolver: { [weak self] title in
                    self?.suggestedCategory(forTitle: title)
                }
            )
        } else {
            batch = BankFeedService.parseStatementData(
                rawText ?? "",
                fileExtension: url.pathExtension,
                connection: targetConn,
                categories: categories,
                categoryResolver: { [weak self] title in
                    self?.suggestedCategory(forTitle: title)
                }
            )
        }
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

    func settleAllShares(splitId: UUID) {
        guard let sIdx = billSplits.firstIndex(where: { $0.id == splitId }) else { return }
        let unpaidIds = billSplits[sIdx].shares.filter { !$0.isPaid }.map(\.id)
        for shareId in unpaidIds {
            toggleSplitSharePaid(splitId: splitId, shareId: shareId)
        }
    }

    func resetFamilyMonthlySpend() {
        for idx in familyMembers.indices {
            familyMembers[idx].spentThisMonth = 0
        }
        if var active = activeFamilyMemberView {
            active.spentThisMonth = 0
            activeFamilyMemberView = active
        }
    }

    var totalFamilyAllowanceBudget: Double {
        familyMembers.reduce(0) { $0 + $1.monthlyAllowance }
    }

    var totalFamilySpentThisMonth: Double {
        familyMembers.reduce(0) { $0 + $1.spentThisMonth }
    }

    // MARK: - Business Workspace: Team, Expense Claims, Boss Approvals & Invoicing

    var pendingExpenseClaimsCount: Int {
        expenseClaims.filter { $0.status == .pending }.count
    }

    var businessProfitMarginPercent: Double {
        guard totalIncome > 0 else { return 0 }
        return ((totalIncome - totalExpense) / totalIncome) * 100.0
    }

    var businessDepartmentSpendSummary: [(department: String, spent: Double, limit: Double)] {
        var totals: [String: (spent: Double, limit: Double)] = [:]
        for member in businessMembers {
            let dept = member.department.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "General" : member.department
            let prev = totals[dept] ?? (0, 0)
            totals[dept] = (prev.spent + member.spentThisMonth, prev.limit + member.monthlySpendLimit)
        }
        return totals
            .map { (department: $0.key, spent: $0.value.spent, limit: $0.value.limit) }
            .sorted { $0.spent > $1.spent }
    }

    func approveAllPendingClaims(reviewerName: String? = nil) {
        guard canApproveExpenses else { return }
        let pendingIds = expenseClaims.filter { $0.status == .pending }.map(\.id)
        for claimId in pendingIds {
            approveExpenseClaim(id: claimId, reviewerName: reviewerName)
        }
    }

    func setInvoiceStatus(id: UUID, status: BusinessInvoiceStatus) {
        if status == .paid {
            markInvoicePaid(id: id)
            return
        }
        guard let idx = businessInvoices.firstIndex(where: { $0.id == id }) else { return }
        businessInvoices[idx].status = status
    }

    func resetBusinessTeamMonthlySpend() {
        for idx in businessMembers.indices {
            businessMembers[idx].spentThisMonth = 0
        }
        if var active = activeBusinessMemberView {
            active.spentThisMonth = 0
            activeBusinessMemberView = active
        }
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

    private var paymentCycleDay: Int { activeProfile?.cycleStartDay ?? 1 }

    func toggleBillPaid(_ bill: MonthlyBill) {
        guard let current = monthlyBills.first(where: { $0.id == bill.id }) else { return }
        setBillPaid(id: bill.id, !current.isPaidThisMonth)
    }

    func setBillPaid(id: UUID, _ paid: Bool) {
        guard let idx = monthlyBills.firstIndex(where: { $0.id == id }), monthlyBills[idx].isPaidThisMonth != paid else { return }
        monthlyBills[idx].isPaidThisMonth = paid
        if paid { BuddyReactor.shared.feel(.paid) }
        let purchaseID = BillPayment.purchaseID(for: id, cycleStartDay: paymentCycleDay)
        guard paid else { return deleteTransaction(id: purchaseID) }
        guard monthlyBills[idx].amount > 0, !transactions.contains(where: { $0.id == purchaseID }) else { return }
        addTransaction(BillPayment.purchase(for: monthlyBills[idx], id: purchaseID, categories: categories))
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

    /// Paying lowers what's owed. Undoing it puts back exactly what the purchase took off.
    func toggleDebtPaid(_ debt: DebtItem) {
        guard let idx = debts.firstIndex(where: { $0.id == debt.id }) else { return }
        debts[idx].isPaidThisMonth.toggle()
        let purchaseID = BillPayment.purchaseID(for: debt.id, cycleStartDay: paymentCycleDay)
        let existing = transactions.first { $0.id == purchaseID }
        if debts[idx].isPaidThisMonth {
            let purchase = BillPayment.purchase(for: debts[idx], id: purchaseID, categories: categories)
            guard existing == nil, purchase.amount > 0 else { return }
            addTransaction(purchase)
            debts[idx].totalBalance = max(0, debts[idx].totalBalance - purchase.amount)
        } else if let existing {
            deleteTransaction(id: purchaseID)
            debts[idx].totalBalance += existing.amount
        }
    }

    /// Record a custom payment toward a loan, card, or line of credit.
    func recordDebtPayment(debtId: UUID, amount: Double, note: String? = nil, logTransaction: Bool = true) {
        guard amount > 0, let idx = debts.firstIndex(where: { $0.id == debtId }) else { return }
        let applied = min(amount, debts[idx].totalBalance)
        debts[idx].totalBalance = max(0, (debts[idx].totalBalance - applied).roundedToCents)
        if debts[idx].totalBalance <= 0.005 {
            debts[idx].totalBalance = 0
            debts[idx].isPaidThisMonth = true
        }
        if logTransaction {
            let catId = categories.first(where: { $0.name.localizedCaseInsensitiveContains("debt") || $0.name.localizedCaseInsensitiveContains("loan") || $0.name.localizedCaseInsensitiveContains("bill") })?.id
                ?? categories.first?.id ?? UUID()
            let cleanNote = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            addTransaction(AppTransaction(
                title: "Payment: \(debts[idx].name)",
                amount: applied,
                type: .expense,
                categoryId: catId,
                notes: cleanNote.isEmpty ? "Debt / loan payment" : cleanNote,
                paymentMethod: .debit
            ))
        }
    }

    /// Borrow / draw additional funds on a line of credit, credit card, or loan.
    func recordDebtDraw(debtId: UUID, amount: Double, note: String? = nil) {
        guard amount > 0, let idx = debts.firstIndex(where: { $0.id == debtId }) else { return }
        debts[idx].totalBalance = (debts[idx].totalBalance + amount).roundedToCents
        if debts[idx].originalBalance > 0 && debts[idx].totalBalance > debts[idx].originalBalance {
            debts[idx].originalBalance = debts[idx].totalBalance
        }
        debts[idx].isPaidThisMonth = false
        let cleanNote = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanNote.isEmpty {
            let existing = (debts[idx].notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            debts[idx].notes = existing.isEmpty ? cleanNote : "\(existing)\n\(cleanNote)"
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
        BuddyReactor.shared.feel(.saved)
    }

    // MARK: - Transaction & Category Management

    func addTransaction(_ t: AppTransaction) {
        let isOver = t.type == .expense && category(for: t.categoryId).map { $0.budgetLimit > 0 && spentForCategory(id: $0.id) + t.amount > $0.budgetLimit } ?? false
        BuddyReactor.shared.feel(t.type == .income ? .income : isOver ? .over : .spent)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
            transactions.insert(t, at: 0)
        }
        applyCardBalanceDelta(for: t, multiplier: 1.0)
        if let cardId = t.cardId {
            recordCardUsed(id: cardId)
        }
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
                cards[idx].currentBalance += delta
            } else {
                cards[idx].currentBalance -= delta
            }
        } else {
            if tx.type == .expense {
                cards[idx].currentBalance -= delta
            } else {
                cards[idx].currentBalance += delta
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
            growth = GrowthPlan()
        }
        isHydrating = false
        persistActiveAccountState()
    }

    /// Empties the active account. The account itself, its login & the card vault stay.
    func eraseEverythingKeepingAccount() {
        ReceiptPhotos.delete(growth.keptReceipts)
        if let activeProfileId { HealthVault.erase(activeProfileId); ListKeeper.erase(activeProfileId); BuddyMemory.erase(activeProfileId); BusinessKeeper.erase(activeProfileId) }
        resetToFresh()
        if let activeProfileId { QuickLogSettings.remove(for: activeProfileId) }
        defaults.removeObject(forKey: "h2_credit_scores_v1")
        SpotlightIndexer.clearAllIndex()
        syncExternalSurfaces()
        broadcastCrossDeviceSync()
    }

    /// Blanks every connected account. The accounts, their logins & private details stay.
    func eraseAllConnectedAccounts() {
        for account in linkedAccounts where account.id != activeProfileId {
            ReceiptPhotos.delete(database.fetchBundle(for: account.id)?.growth.keptReceipts ?? [])
            database.saveBundle(makeFreshBundle(for: account.id, includeStarterCategories: true, workspaceMode: account.workspaceMode))
            QuickLogSettings.remove(for: account.id)
            HealthVault.erase(account.id)
            ListKeeper.erase(account.id)
            BuddyMemory.erase(account.id)
            BusinessKeeper.erase(account.id)
        }
        eraseEverythingKeepingAccount()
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
            businessTaxRatePercent: businessTaxRatePercent,
            growth: growth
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
            if let importedCards = archive.cards {
                cloudEditedBalances.formUnion(importedCards.map(\.id))
                cards = importedCards
            }
            if let importedBanks = archive.bankConnections { bankConnections = importedBanks }
            if let importedFamily = archive.familyMembers { familyMembers = importedFamily }
            if let importedSplits = archive.billSplits { billSplits = importedSplits }
            if let importedTeam = archive.businessMembers { businessMembers = importedTeam }
            if let importedClaims = archive.expenseClaims { expenseClaims = importedClaims }
            if let importedInvoices = archive.businessInvoices { businessInvoices = importedInvoices }
            if let importedTax = archive.businessTaxRatePercent { businessTaxRatePercent = importedTax }
            if let importedGrowth = archive.growth { growth = importedGrowth }
        }
        return true
    }

    @discardableResult
    func restoreAccountBackup(
        from data: Data,
        username: String = "",
        password: String = ""
    ) -> (success: Bool, message: String) {
        var data = data
        if EncryptedBackupEnvelope.isEncrypted(data) {
            guard let opened = try? EncryptedBackupEnvelope.open(data, password: password) else {
                return (false, "This backup is encrypted. Type its backup password in the Password field, then import again.")
            }
            data = opened
        }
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
                // Never sign in without the account's own password (an empty password used to slip through).
                if !target.passwordHash.isEmpty, !target.verifyPassword(password) {
                    return (false, "Backup profiles imported. Enter the password for @\(target.username) to sign in.")
                }
                if target.isTwoFactorEnabled {
                    return (false, "Backup imported. Sign in to @\(target.username) with your password and 2FA code.")
                }
                activateProfile(target)
                logSecurityEvent(.backupImported, accountId: target.id)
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
            if existing.isTwoFactorEnabled {
                return (false, "@\(existing.username) has two-factor on. Sign in first, then import the backup from Settings.")
            }
            activateProfile(existing)
            logSecurityEvent(.backupImported, accountId: existing.id)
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
            growth: archive.growth ?? GrowthPlan(),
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

    private func card(matching hint: String?) -> WalletCard? {
        if let hint = hint?.trimmingCharacters(in: .whitespacesAndNewlines), !hint.isEmpty,
           let match = cards.first(where: {
               (!$0.last4.isEmpty && hint.contains($0.last4))
                   || (!$0.nickname.isEmpty && (hint.localizedCaseInsensitiveContains($0.nickname) || $0.nickname.localizedCaseInsensitiveContains(hint)))
           }) {
            return match
        }
        // An unknown card stays blank. Only a purchase with no card at all uses the Apple Pay default.
        guard (hint ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return cards.first(where: { $0.isApplePayLinked })
    }

    /// Marks a friend's share as paid when their e-Transfer matches exactly one amount they owe.
    /// That already adds the repayment to the ledger, so nothing else is logged for it.
    private func settleFriendShare(with action: WidgetPendingAction) -> Bool {
        guard action.isIncome == true, let person = action.person, let amount = action.amount else { return false }
        let matches = friendSplits.flatMap { split in
            split.shares
                .filter { !$0.isPaid && abs($0.shareAmount - amount) < 0.005 && Self.isSamePerson($0.memberName, person) }
                .map { (split: split.id, share: $0.id) }
        }
        guard matches.count == 1, let match = matches.first else { return false }
        let known = Set(transactions.map(\.id))
        toggleSplitSharePaid(splitId: match.split, shareId: match.share)
        if let idx = transactions.firstIndex(where: { !known.contains($0.id) }) {
            transactions[idx].bankReferenceId = action.reference
            transactions[idx].date = action.createdAt
        }
        return true
    }

    /// "Sam" matches "Sam Lee", but "Sam Lee" doesn't match "Sam Roy".
    nonisolated static func isSamePerson(_ a: String, _ b: String) -> Bool {
        let first = a.lowercased().split(separator: " "), second = b.lowercased().split(separator: " ")
        guard let x = first.first, x == second.first else { return false }
        return first.count == 1 || second.count == 1 || first.last == second.last
    }

    /// Apple Pay & the bank both report the same tap. Whichever comes second is matched to the first, once.
    private func claimsExisting(_ action: WidgetPendingAction, amount: Double) -> Bool {
        let isAlert = action.notes == BankAlert.note, isTap = action.paymentMethod == PaymentMethod.applePay.rawValue && action.notes == "Logged via Apple Pay"
        guard isAlert || isTap else { return false }
        let isIncome = action.isIncome ?? false
        if isAlert, isIncome {
            // Money you moved from one of your own accounts isn't income.
            return transactions.contains { abs($0.amount - amount) < 0.005 && abs($0.date.timeIntervalSince(action.createdAt)) < 86_400 }
        }
        guard let index = transactions.firstIndex(where: {
            $0.type == .expense && $0.bankReferenceId == nil && abs($0.amount - amount) < 0.005 && abs($0.date.timeIntervalSince(action.createdAt)) < 15 * 60
                && (isAlert ? $0.notes != BankAlert.note : $0.notes == BankAlert.note)
        }) else { return false }
        transactions[index].bankReferenceId = "matched-\(action.id.uuidString)"
        return true
    }

    @discardableResult
    func syncPendingWidgetActions() -> Bool {
        if enableExternalSyncEffects {
            let sharedPrivacy = BudgetSharedBridge.isPrivacyModeEnabled()
            if isPrivacyMode != sharedPrivacy {
                isPrivacyMode = sharedPrivacy
            }
        }
        let pending = BudgetSharedBridge.drainPendingActions()
        guard !pending.isEmpty else { return false }

        for action in pending {
            switch action.kind {
            case .logTransaction:
                let title = action.title ?? "Widget Quick Log"
                let amount = action.amount ?? 0
                guard amount > 0 else { continue }
                if let reference = action.reference, transactions.contains(where: { $0.bankReferenceId == reference }) { continue }
                if claimsExisting(action, amount: amount) { continue }
                if settleFriendShare(with: action) { continue }
                let method = action.paymentMethod.flatMap(PaymentMethod.init) ?? .applePay
                let resolvedCatId: UUID = {
                    if let cid = action.categoryId, categories.contains(where: { $0.id == cid }) {
                        return cid
                    }
                    if let hint = action.categoryNameHint,
                       let match = categories.first(where: { $0.name.localizedCaseInsensitiveContains(hint) }) {
                        return match.id
                    }
                    // Use the category this place had last time.
                    if let last = transactions.first(where: { $0.title.caseInsensitiveCompare(title) == .orderedSame }),
                       categories.contains(where: { $0.id == last.categoryId }) {
                        return last.categoryId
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
                    paymentMethod: method,
                    cardId: method == .eTransfer ? nil : card(matching: action.cardHint)?.id,
                    bankReferenceId: action.reference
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

            case .incrementTasbih:
                let phrase = action.title ?? BudgetSharedBridge.tasbihState().phrase
                BeadCount.add(1, phrase, now: action.createdAt)

            case .completePlannerTask:
                if let taskId = action.targetEntityId {
                    PlannerSharedBridge.markCompletedFromWidget(taskId: taskId)
                }

            case .togglePrivacyMode:
                isPrivacyMode = BudgetSharedBridge.isPrivacyModeEnabled()

            case .startQuickTimer:
                break

            case .cycleClockCity:
                break

            case .toggleVPNShield:
                break
            }
        }
        PlannerStore.shared.syncPendingWidgetActions()
        ClockStudioStore.shared.syncPendingWidgetActions()
        return true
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

        let kohoCard = cards.first {
            $0.issuer.localizedCaseInsensitiveContains("koho") || $0.nickname.localizedCaseInsensitiveContains("koho")
        } ?? cards.first { !$0.isCredit }
        let totalFriendCredits = friends.reduce(0.0) { $0 + max(0, friendNetBalance(for: $1.id)) }
        let totalFriendDebts = friends.reduce(0.0) { $0 + max(0, -friendNetBalance(for: $1.id)) }
        let vaultMetrics = BudgetSharedBridge.vaultMetrics()
        let tasbih = BudgetSharedBridge.tasbihState()
        let activeDebts = debts.filter { $0.totalBalance > 0 }
        let topDebt = activeDebts.max { $0.totalBalance < $1.totalBalance }

        let nonCreditCards = cards.filter { !$0.isCredit }
        let creditCards = cards.filter { $0.isCredit }
        let accountsCashSum = nonCreditCards.isEmpty ? max(0, netBalance) : nonCreditCards.reduce(0.0) { $0 + max(0, $1.currentBalance) }
        let cardCashAvailableSum = nonCreditCards.reduce(0.0) { $0 + max(0, $1.available) }
        let creditCardDebtSum = creditCards.reduce(0.0) { $0 + max(0, $1.currentBalance) }
        let allDebtSum = creditCardDebtSum + max(0, totalDebtBalance) + max(0, totalFriendDebts)
        let topAccount = nonCreditCards.max { $0.currentBalance < $1.currentBalance }
        let linkedCardIds = Set(cards.map(\.id))
        let cardSummaries = cards.prefix(24).map { card in
            WidgetAccountBalanceSummary(
                id: card.id,
                name: card.nickname.isEmpty ? card.issuer : card.nickname,
                balance: max(0, card.currentBalance),
                isCredit: card.isCredit,
                colorHex: card.colorStartHex,
                last4: card.last4
            )
        }
        let unlinkedBankSummaries = bankConnections
            .filter { bank in
                guard let linkedId = bank.linkedCardId else { return true }
                return !linkedCardIds.contains(linkedId)
            }
            .prefix(max(0, 24 - cardSummaries.count))
            .map { bank in
                WidgetAccountBalanceSummary(
                    id: bank.id,
                    name: bank.accountNickname.isEmpty ? bank.institutionName : bank.accountNickname,
                    balance: max(0, bank.currentBalance),
                    isCredit: bank.accountType.isCreditLiability,
                    colorHex: bank.accentHex,
                    last4: bank.accountMask
                )
            }
        let accountSummaries = cardSummaries + unlinkedBankSummaries

        let now = Date()
        let noSpendDays = BudgetBadgesEngine.noSpendDaysThisMonth(transactions: transactions, now: now)
        let streakDays = BudgetBadgesEngine.noSpendStreak(transactions: transactions, now: now)
        let subSummary = SubscriptionRadarService.summary(
            transactions: transactions,
            bills: monthlyBills,
            freeTrials: growth.freeTrials,
            categories: categories,
            now: now
        )
        let currentYear = Calendar.current.component(.year, from: now)
        let taxYear = TaxYear(growth.workLog, year: currentYear)
        let workEarnings = taxYear.jobPay + taxYear.gigPay
        let workReserve = max(0, taxYear.gigProfit) * min(max(growth.workLog.setAsidePercent, 0), 100) / 100.0
        let workKm = taxYear.workKilometres
        let carLog = growth.carLog
        let carLastFuel = carLog.fills.max(by: { $0.date < $1.date })?.total
        let carNextService: String? = {
            let sortedDue = carLog.services
                .map { ($0, CarMath.due($0, in: carLog, now: now)) }
                .sorted { ($0.1.status, $0.1.date ?? .distantFuture) < ($1.1.status, $1.1.date ?? .distantFuture) }
            if let top = sortedDue.first {
                switch top.1.status {
                case .overdue:
                    return "\(top.0.name) overdue"
                case .soon, .fine:
                    if let kmLeft = top.1.kilometresLeft {
                        return "\(top.0.name) in \(Int(max(0, kmLeft).rounded())) km"
                    }
                    if let dueDate = top.1.date {
                        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: dueDate).day ?? 0
                        return "\(top.0.name) in \(max(0, days))d"
                    }
                    return top.0.name
                }
            }
            if let odo = CarMath.odometer(carLog) {
                return "Odometer \(Int(odo.rounded())) km"
            }
            return nil
        }()
        let fxRates: [String: Double] = Dictionary(
            uniqueKeysWithValues: UnitFXConverterEngine.supportedCurrencyCodes.map {
                ($0, SupportedCurrency(rawValue: $0).ratePerCAD)
            }
        )
        let cardPerks = CardRewardsOptimizer.widgetPerkSummaries(from: cards)
        let walletCardSummaries: [WidgetWalletCardSummary] = cards.prefix(12).map { card in
            WidgetWalletCardSummary(
                id: card.id,
                nickname: card.nickname.isEmpty ? card.issuer : card.nickname,
                issuer: card.issuer,
                networkRaw: card.network.rawValue,
                last4: card.last4,
                isCredit: card.isCredit,
                available: card.available,
                currentBalance: card.currentBalance,
                creditLimit: card.creditLimit,
                cashbackPercent: card.cashbackPercent,
                rewardsPoints: card.rewardsPoints,
                colorStartHex: card.colorStartHex,
                colorEndHex: card.colorEndHex,
                finishStyleRaw: card.finishStyle.rawValue,
                customEmoji: card.customEmoji,
                customIcon: card.customIcon,
                accentTagText: card.accentTagText,
                textColorHex: card.textStyleHex
            )
        }
        let openPassesList = SecureVaultStore.shared.openPassPayloadsForSync()
        let budStyleRaw = defaults.string(forKey: BudCoinStyle.key) ?? BudgetSharedBridge.budCoinStyleRaw()
        let buddyOutfitRaw = defaults.string(forKey: AppIconChoice.key) ?? BudgetSharedBridge.buddyOutfitRaw()
        let badges = BudgetBadgesEngine.evaluateBadges(
            transactions: transactions,
            savingsGoals: savingsGoals,
            totalBudgetLimit: totalBudgetLimit,
            totalExpense: totalExpense,
            totalDebtBalance: totalDebtBalance,
            vaultHealthScore: vaultMetrics.healthScore,
            vpnActive: BudgetSharedBridge.isVPNShieldActive(),
            receiptCount: growth.keptReceipts.count,
            workEntriesCount: growth.workLog.pay.count + growth.workLog.costs.count,
            now: now
        )
        let earnedBadges = badges.filter(\.unlocked).count

        return WidgetBudgetSnapshot(
            netBalance: isBusinessWorkspace ? netBalance : moneyLeft,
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
            lastUpdated: now,
            quickEntries: currentQuickEntries(),
            kohoSpendable: kohoCard?.available,
            kohoCoverRemaining: kohoCard?.coverRemaining,
            kohoCoverLimit: kohoCard?.overdraftLimit,
            totalDebtRemaining: totalDebtBalance,
            friendsOwedYou: max(totalFriendCredits, totalOwedToYouFromSplits),
            friendsYouOwe: totalFriendDebts,
            vpnShieldActive: BudgetSharedBridge.isVPNShieldActive(),
            vaultItemCount: vaultMetrics.count,
            passwordHealthScore: vaultMetrics.healthScore,
            tasbihPhrase: tasbih.phrase,
            tasbihCount: tasbih.count,
            tasbihGoal: tasbih.goal,
            activeDebtCount: activeDebts.count,
            topDebtName: topDebt?.name,
            topDebtBalance: topDebt?.totalBalance,
            topDebtAPR: topDebt?.interestRateAPR,
            totalAccountsCash: accountsCashSum,
            totalCardCashAvailable: cardCashAvailableSum,
            totalCreditCardDebt: creditCardDebtSum,
            totalAllDebt: allDebtSum,
            accountCount: cards.count,
            topAccountName: topAccount?.nickname ?? topAccount?.issuer,
            topAccountBalance: topAccount?.currentBalance,
            accountSummaries: accountSummaries,
            noSpendDaysThisMonth: noSpendDays,
            activeStreakDays: streakDays,
            subscriptionMonthlyTotal: subSummary.monthlyTotal,
            subscriptionCount: subSummary.activeCount,
            subscriptionAlertSummary: subSummary.alertSummary,
            upcomingTrialAlert: subSummary.endingSoonTrialSummary,
            workYTDEarnings: workEarnings,
            workTaxReserve: workReserve,
            workKmDriven: workKm,
            carLastFuelSpend: carLastFuel,
            carNextServiceText: carNextService,
            fxRatesVsCAD: fxRates,
            bestCardPerks: cardPerks,
            earnedBadgesCount: earnedBadges,
            totalBadgesCount: badges.count,
            walletCards: walletCardSummaries,
            openPasses: openPassesList.isEmpty ? WatchPassBridge.load() : openPassesList,
            budCoinStyleRaw: budStyleRaw,
            buddyOutfitRaw: buddyOutfitRaw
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
        let currentBudStyle = defaults.string(forKey: BudCoinStyle.key) ?? BudgetSharedBridge.budCoinStyleRaw()
        let currentOutfit = SeasonLook.outfit(AppIconChoice.current).rawValue
        BudgetSharedBridge.setBudCoinStyle(currentBudStyle)
        BudgetSharedBridge.setBuddyOutfitRaw(currentOutfit)
        if profiles.isEmpty || activeProfileId == nil {
            BudgetSharedBridge.clearSnapshot()
        } else {
            let snapshot = buildWidgetSnapshot()
            BudgetSharedBridge.saveSnapshot(snapshot)
            BudgetSharedBridge.setAccent(fill: activeAccent == .blackPurple ? "7C3AEE" : activeAccent.primaryHex, glow: activeAccent.highlightHex)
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
    func makeLiveActivityState() -> BudgetCycleAttributes.ContentState {
        let nextBill = upcomingUnpaidBills.first
        let latest = transactions.max { $0.date < $1.date }
        return BudgetCycleAttributes.ContentState(
            safeToSpendToday: safeToSpendToday,
            todaySpend: todaySpend,
            totalSpent: totalExpense,
            totalBudgetLimit: totalBudgetLimit,
            netBalance: isBusinessWorkspace ? netBalance : moneyLeft,
            nextBillName: nextBill?.name,
            nextBillDays: nextBill?.daysUntilDue(),
            updatedAt: Date(),
            accentHex: activeAccent.primaryHex,
            accentGlowHex: activeAccent.highlightHex,
            latestTitle: latest?.title,
            latestAmount: latest?.amount,
            latestIsIncome: latest.map { $0.type == .income },
            isPrivacyMode: isPrivacyMode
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
            case "cards", "wallet":
                requestedTabIndex = 3
                requestedWalletSection = 0
            case "passes", "points":
                requestedTabIndex = 3
                requestedWalletSection = 1
            case "budgets":
                requestedTabIndex = 3
                requestedWalletSection = 2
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

        if host == "travel" || path == "/travel" {
            requestedTool = .travel
            return
        }

        if host == "tool" {
            let slug = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if let tool = PowerTool(rawValue: slug) {
                requestedTool = tool
            } else if slug.lowercased() == "travel" {
                requestedTool = .travel
            }
            return
        }

        if host == "settings" || path == "/settings" {
            shouldOpenSettings = true
            return
        }

        if host == "share-import" || path == "/share-import" {
            shouldPresentShareImportReview = true
            return
        }

        if host == "search" || path == "/search" {
            shouldOpenSpotlightSearch = true
            return
        }

        if host == "wrapped" || path == "/wrapped" {
            shouldOpenWrapped = true
            return
        }

        if host == "runway" || path == "/runway" {
            shouldOpenCashFlowRunway = true
            return
        }

        if host == "checkout" || path == "/checkout" {
            let place = components.queryItems?.first(where: { $0.name == "place" || $0.name == "store" })?.value ?? ""
            checkoutAssistantPlace = place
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


// MARK: - Merchant Auto-Rules

extension AppDataStore {
    func addMerchantRule(_ rule: MerchantRule) {
        merchantRules.insert(rule, at: 0)
    }

    func updateMerchantRule(_ rule: MerchantRule) {
        if let idx = merchantRules.firstIndex(where: { $0.id == rule.id }) {
            merchantRules[idx] = rule
        }
    }

    func deleteMerchantRule(id: UUID) {
        merchantRules.removeAll { $0.id == id }
    }

    /// First enabled rule whose match text appears in the title (rules listed first win).
    func matchingRule(for title: String) -> MerchantRule? {
        merchantRules.first { $0.matches(title) }
    }

    /// Returns the transaction with the rule's clean name and category applied (if a rule matches).
    func applyingMerchantRules(to tx: AppTransaction) -> AppTransaction {
        guard let rule = matchingRule(for: tx.title) else { return tx }
        var updated = tx
        if let clean = rule.cleanName?.trimmingCharacters(in: .whitespacesAndNewlines), !clean.isEmpty {
            if updated.statementDescriptor == nil {
                updated.statementDescriptor = tx.title
            }
            updated.title = clean
        }
        if let categoryId = rule.categoryId, categories.contains(where: { $0.id == categoryId }) {
            updated.categoryId = categoryId
        }
        if !updated.tags.contains("rule") {
            updated.tags.append("rule")
        }
        return updated
    }

    /// Adds the transaction and, if a matching rule asks for it, creates an equal split with family/friends.
    func addTransactionApplyingRuleSplits(_ tx: AppTransaction) {
        guard tx.type == .expense, let rule = matchingRule(for: tx.statementDescriptor ?? tx.title) ?? matchingRule(for: tx.title), rule.hasSplit else {
            addTransaction(tx)
            return
        }
        var participants: [(id: UUID, name: String)] = []
        if rule.splitWithFamily {
            participants += familyMembers.map { ($0.id, $0.name) }
        }
        participants += friends.filter { rule.splitFriendIds.contains($0.id) }.map { ($0.id, $0.name) }
        guard !participants.isEmpty else {
            addTransaction(tx)
            return
        }

        let splitId = UUID()
        let perPerson = (tx.amount / Double(participants.count + 1)).roundedToCents
        let split = SharedBillSplit(
            id: splitId,
            title: tx.title,
            totalAmount: tx.amount,
            paidByName: "You",
            date: tx.date,
            categoryName: category(for: tx.categoryId)?.name ?? "Shared Bill",
            notes: "Auto-split by merchant rule \"\(rule.matchText)\"",
            shares: participants.map { BillSplitShare(memberId: $0.id, memberName: $0.name, shareAmount: perPerson) },
            linkedTransactionId: tx.id
        )
        var linked = tx
        linked.splitId = splitId
        addTransaction(linked)
        billSplits.insert(split, at: 0)
    }
}

// MARK: - Subscription Radar

extension AppDataStore {
    var detectedSubscriptions: [DetectedSubscription] {
        let hidden = Set(hiddenSubscriptions)
        return allDetectedSubscriptions.filter { !hidden.contains($0.merchantKey) }
    }

    /// What was removed from the list and still shows up in the ledger, so it can be put back.
    var removedSubscriptions: [DetectedSubscription] {
        let hidden = Set(hiddenSubscriptions)
        return allDetectedSubscriptions.filter { hidden.contains($0.merchantKey) }
    }

    private var allDetectedSubscriptions: [DetectedSubscription] {
        let everyday = categories.filter { category in
            SubscriptionRadarService.everydayCategoryWords.contains { category.name.localizedCaseInsensitiveContains($0) }
        }
        return SubscriptionRadarService.detect(transactions: transactions, bills: monthlyBills, everyday: Set(everyday.map(\.id)))
    }

    private var hiddenSubscriptionsKey: String { "h2_hidden_subscriptions_v1_\(activeProfileId?.uuidString ?? "none")" }
    private var hiddenSubscriptions: [String] { defaults.stringArray(forKey: hiddenSubscriptionsKey) ?? [] }

    /// Takes a subscription off the list, and deletes its bill when asked. Past purchases stay as they are.
    func removeSubscription(_ subscription: DetectedSubscription, deletingBill: Bool) {
        objectWillChange.send()
        defaults.set(hiddenSubscriptions.filter { $0 != subscription.merchantKey } + [subscription.merchantKey], forKey: hiddenSubscriptionsKey)
        guard deletingBill else { return }
        for bill in SubscriptionRadarService.bills(for: subscription, in: monthlyBills) { deleteBill(id: bill.id) }
    }

    func restoreSubscription(_ subscription: DetectedSubscription) {
        objectWillChange.send()
        defaults.set(hiddenSubscriptions.filter { $0 != subscription.merchantKey }, forKey: hiddenSubscriptionsKey)
    }

    /// Converts a detected subscription into a tracked monthly bill (no-op if it's already tracked).
    @discardableResult
    func trackSubscriptionAsBill(_ subscription: DetectedSubscription) -> MonthlyBill? {
        guard !subscription.isTrackedAsBill else { return nil }
        let bill = SubscriptionRadarService.makeBill(from: subscription)
        addBill(bill)
        return bill
    }
}

// MARK: - Buddy H² Executable Actions

extension AppDataStore {
    /// Moves budget limit between categories. Returns the amount actually moved (capped at the source limit).
    @discardableResult
    func moveBudget(from sourceId: UUID, to destinationId: UUID, amount: Double) -> Double {
        guard amount > 0, sourceId != destinationId,
              let fromIdx = categories.firstIndex(where: { $0.id == sourceId }),
              let toIdx = categories.firstIndex(where: { $0.id == destinationId }) else { return 0 }
        let moved = min(amount, categories[fromIdx].budgetLimit)
        guard moved > 0 else { return 0 }
        var updated = categories
        updated[fromIdx].budgetLimit -= moved
        updated[toIdx].budgetLimit += moved
        categories = updated
        return moved
    }

    struct BudgetRulePlan: Equatable {
        let needs: Double
        let wants: Double
        let savings: Double
        let limits: [UUID: Double]
    }

    /// 50/30/20: essentials share 50% of income, non-essentials 30% (each split in proportion to current
    /// limits, or evenly when they're all zero), and 20% is earmarked for savings.
    func plan503020(income: Double) -> BudgetRulePlan {
        let needsPool = (income * 0.5).roundedToCents
        let wantsPool = (income * 0.3).roundedToCents
        let savingsPool = (income * 0.2).roundedToCents
        var limits: [UUID: Double] = [:]

        func distribute(_ pool: Double, over cats: [BudgetCategory]) {
            guard !cats.isEmpty else { return }
            let currentTotal = cats.reduce(0) { $0 + $1.budgetLimit }
            for cat in cats {
                let weight = currentTotal > 0 ? cat.budgetLimit / currentTotal : 1.0 / Double(cats.count)
                limits[cat.id] = (pool * weight).roundedToCents
            }
        }
        distribute(needsPool, over: categories.filter(\.isEssential))
        distribute(wantsPool, over: categories.filter { !$0.isEssential })
        return BudgetRulePlan(needs: needsPool, wants: wantsPool, savings: savingsPool, limits: limits)
    }

    func apply503020(income: Double) {
        guard income > 0 else { return }
        let plan = plan503020(income: income)
        categories = categories.map { cat in
            var copy = cat
            if let limit = plan.limits[cat.id] { copy.budgetLimit = limit }
            return copy
        }
        if let idx = savingsGoals.firstIndex(where: { $0.name == "50/30/20 Savings" }) {
            savingsGoals[idx].targetAmount = max(savingsGoals[idx].targetAmount, plan.savings * 12)
        } else {
            addSavingsGoal(SavingsGoal(name: "50/30/20 Savings", targetAmount: plan.savings * 12, currentAmount: 0, iconName: "banknote.fill", colorHex: "10B981"))
        }
    }

    func perform(_ action: CoachAction) -> String {
        switch action.kind {
        case let .logMany(entries):
            for entry in entries {
                _ = perform(CoachAction(title: "", icon: "", kind: .logTransaction(title: entry.title, amount: entry.amount, isIncome: entry.isIncome, categoryId: entry.categoryId)))
            }
            return "\(l("Added:")) \(entries.count)"
        case .openTool:
            return ""
        case let .logTransaction(title, amount, isIncome, categoryId):
            let tx = applyingMerchantRules(to: AppTransaction(
                title: title,
                amount: amount,
                type: isIncome ? .income : .expense,
                categoryId: categoryId,
                notes: "Logged by Buddy H²"
            ))
            addTransactionApplyingRuleSplits(tx)
            return "Logged \(amount.formattedCurrency) for \(tx.title)."
        case let .moveBudget(fromId, toId, amount):
            let moved = moveBudget(from: fromId, to: toId, amount: amount)
            let fromName = category(for: fromId)?.name ?? "source"
            let toName = category(for: toId)?.name ?? "destination"
            return moved > 0 ? "Moved \(moved.formattedCurrency) from \(fromName) to \(toName)." : "\(fromName) has no budget left to move."
        case let .applyBudgetRule(income):
            apply503020(income: income)
            return "Built a 50/30/20 budget from \(income.formattedCurrency)/mo income."
        case let .trackSubscription(merchantKey):
            if let sub = detectedSubscriptions.first(where: { $0.merchantKey == merchantKey }), trackSubscriptionAsBill(sub) != nil {
                return "Now tracking \(sub.displayName) as a monthly bill."
            }
            return "That subscription is already tracked."
        case let .markBillPaid(billId):
            guard let bill = monthlyBills.first(where: { $0.id == billId }) else { return "Bill not found." }
            if !bill.isPaidThisMonth { toggleBillPaid(bill) }
            return "Marked \(bill.name) paid."
        case let .boostGoal(goalId, amount):
            contributeToGoal(id: goalId, amount: amount)
            let name = savingsGoals.first(where: { $0.id == goalId })?.name ?? "goal"
            return "Added \(amount.formattedCurrency) to \(name)."
        case let .startOuting(title, budget):
            startOuting(title: title, budget: budget)
            return "Started \"\(title)\" with a \(budget.formattedCurrency) budget."
        }
    }
}

// MARK: - Going-Out Budgets

extension AppDataStore {
    var liveOuting: OutingBudget? {
        outings.first(where: \.isLive)
    }

    func startOuting(title: String, budget: Double, emoji: String = "🎉", friendIds: [UUID] = []) {
        // Only one live outing at a time.
        let now = Date()
        outings = outings.map { outing in
            var copy = outing
            if copy.isLive { copy.endedAt = now }
            return copy
        }
        outings.insert(OutingBudget(title: title, emoji: emoji, budget: max(0, budget), startedAt: now, friendIds: friendIds), at: 0)
    }

    func endOuting(id: UUID) {
        if let idx = outings.firstIndex(where: { $0.id == id }) {
            outings[idx].endedAt = Date()
        }
    }

    func deleteOuting(id: UUID) {
        outings.removeAll { $0.id == id }
    }

    func outingTransactions(_ outing: OutingBudget) -> [AppTransaction] {
        let now = Date()
        return transactions.filter { $0.type == .expense && outing.contains($0.date, now: now) }
    }

    func outingSpent(_ outing: OutingBudget) -> Double {
        outingTransactions(outing).reduce(0) { $0 + $1.amount }
    }
}

// MARK: - Friends & Friend Splits

extension AppDataStore {
    func addFriend(_ friend: FriendContact) {
        friends.append(friend)
    }

    func updateFriend(_ friend: FriendContact) {
        if let idx = friends.firstIndex(where: { $0.id == friend.id }) {
            friends[idx] = friend
        }
    }

    func deleteFriend(id: UUID) {
        friends.removeAll { $0.id == id }
        merchantRules = merchantRules.map { rule in
            var copy = rule
            copy.splitFriendIds.removeAll { $0 == id }
            return copy
        }
    }

    /// Creates a split with friends (tip/tax included), logs your full payment, and returns the split.
    @discardableResult
    func createFriendSplit(
        title: String,
        subtotal: Double,
        taxPercent: Double,
        tipPercent: Double,
        friendIds: [UUID],
        categoryId: UUID?
    ) -> SharedBillSplit? {
        let chosen = friends.filter { friendIds.contains($0.id) }
        guard subtotal > 0, !chosen.isEmpty else { return nil }
        let result = BillSplitCalculator.split(subtotal: subtotal, taxPercent: taxPercent, tipPercent: tipPercent, people: chosen.count + 1)
        let catId = categoryId ?? suggestedCategory(forTitle: title)?.id ?? categories.first?.id ?? UUID()
        let splitId = UUID()
        let tx = AppTransaction(
            title: title,
            amount: result.total,
            type: .expense,
            categoryId: catId,
            notes: "Split with \(chosen.map(\.name).joined(separator: ", "))",
            paymentMethod: .card,
            splitId: splitId
        )
        let split = SharedBillSplit(
            id: splitId,
            title: title,
            totalAmount: result.total,
            paidByName: "You",
            categoryName: category(for: catId)?.name ?? "Going Out",
            notes: "Subtotal \(subtotal.formattedCurrency) • tax \(result.tax.formattedCurrency) • tip \(result.tip.formattedCurrency)",
            shares: chosen.map { BillSplitShare(memberId: $0.id, memberName: $0.name, shareAmount: result.perPerson) },
            linkedTransactionId: tx.id
        )
        addTransaction(tx)
        billSplits.insert(split, at: 0)
        return split
    }

    /// Outstanding amount a given friend owes across all splits.
    func amountOwed(byFriend friendId: UUID) -> Double {
        billSplits.flatMap(\.shares).filter { $0.memberId == friendId && !$0.isPaid }.reduce(0) { $0 + $1.shareAmount }
    }

    var friendSplits: [SharedBillSplit] {
        let friendIds = Set(friends.map(\.id))
        return billSplits.filter { split in split.shares.contains { friendIds.contains($0.memberId) } }
    }

    // MARK: - Friend IOUs, Loans & Paybacks

    func friendLoanOwedToYou(byFriend friendId: UUID) -> Double {
        friends.first(where: { $0.id == friendId })?.lentToFriendTotal ?? 0
    }

    func friendAmountYouOwe(toFriend friendId: UUID) -> Double {
        friends.first(where: { $0.id == friendId })?.borrowedFromFriendTotal ?? 0
    }

    /// Positive = friend owes you across splits + loans; negative = you owe them.
    func friendNetBalance(for friendId: UUID) -> Double {
        amountOwed(byFriend: friendId) + friendLoanOwedToYou(byFriend: friendId) - friendAmountYouOwe(toFriend: friendId)
    }

    @discardableResult
    func addFriendLoan(
        friendId: UUID,
        title: String,
        amount: Double,
        youLent: Bool,
        dueDate: Date? = nil,
        notes: String? = nil,
        logTransaction: Bool = false
    ) -> FriendLoanEntry? {
        guard amount > 0, let idx = friends.firstIndex(where: { $0.id == friendId }) else { return nil }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = FriendLoanEntry(
            title: cleanTitle.isEmpty ? (youLent ? "Lent to \(friends[idx].name)" : "Borrowed from \(friends[idx].name)") : cleanTitle,
            amount: amount.roundedToCents,
            paidAmount: 0,
            youLent: youLent,
            date: Date(),
            dueDate: dueDate,
            notes: notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        friends[idx].loanEntries.insert(entry, at: 0)
        if logTransaction {
            let catId = suggestedCategory(forTitle: entry.title)?.id ?? categories.first?.id ?? UUID()
            addTransaction(AppTransaction(
                title: youLent ? "Lent to \(friends[idx].name): \(entry.title)" : "Borrowed from \(friends[idx].name): \(entry.title)",
                amount: entry.amount,
                type: youLent ? .expense : .income,
                categoryId: catId,
                notes: "Friend loan",
                paymentMethod: .eTransfer
            ))
        }
        return entry
    }

    func recordFriendLoanPayback(
        friendId: UUID,
        entryId: UUID,
        amount: Double,
        note: String? = nil,
        viaETransfer: Bool = true,
        logTransaction: Bool = true
    ) {
        guard amount > 0,
              let fIdx = friends.firstIndex(where: { $0.id == friendId }),
              let eIdx = friends[fIdx].loanEntries.firstIndex(where: { $0.id == entryId }) else { return }
        let entry = friends[fIdx].loanEntries[eIdx]
        let remaining = entry.remainingAmount
        guard remaining > 0 else { return }
        let applied = min(amount.roundedToCents, remaining)
        friends[fIdx].loanEntries[eIdx].paidAmount = min(entry.amount, (entry.paidAmount + applied).roundedToCents)
        let payment = FriendLoanPayment(
            amount: applied,
            date: Date(),
            note: note?.trimmingCharacters(in: .whitespacesAndNewlines),
            viaETransfer: viaETransfer
        )
        friends[fIdx].loanEntries[eIdx].payments.insert(payment, at: 0)

        if logTransaction {
            let friend = friends[fIdx]
            let catId = suggestedCategory(forTitle: entry.title)?.id ?? categories.first?.id ?? UUID()
            // If you lent money, getting paid back is incoming money; if you borrowed, paying back is an expense.
            addTransaction(AppTransaction(
                title: entry.youLent ? "Payback from \(friend.name)" : "Payback to \(friend.name)",
                amount: applied,
                type: entry.youLent ? .income : .expense,
                categoryId: catId,
                notes: entry.title,
                paymentMethod: viaETransfer ? .eTransfer : .cash
            ))
        }
    }

    func updateFriendLoan(
        friendId: UUID,
        entryId: UUID,
        title: String,
        amount: Double,
        youLent: Bool,
        paidAmount: Double? = nil,
        dueDate: Date? = nil,
        notes: String? = nil
    ) {
        guard amount > 0,
              let fIdx = friends.firstIndex(where: { $0.id == friendId }),
              let eIdx = friends[fIdx].loanEntries.firstIndex(where: { $0.id == entryId }) else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let roundedAmount = amount.roundedToCents
        friends[fIdx].loanEntries[eIdx].title = cleanTitle.isEmpty
            ? (youLent ? "Lent to \(friends[fIdx].name)" : "Borrowed from \(friends[fIdx].name)")
            : cleanTitle
        friends[fIdx].loanEntries[eIdx].amount = roundedAmount
        friends[fIdx].loanEntries[eIdx].youLent = youLent
        let rawPaid = paidAmount ?? friends[fIdx].loanEntries[eIdx].paidAmount
        friends[fIdx].loanEntries[eIdx].paidAmount = min(roundedAmount, max(0, rawPaid.roundedToCents))
        friends[fIdx].loanEntries[eIdx].dueDate = dueDate
        let cleanNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        friends[fIdx].loanEntries[eIdx].notes = (cleanNotes?.isEmpty == false) ? cleanNotes : nil
    }

    func deleteFriendLoanPayment(friendId: UUID, entryId: UUID, paymentId: UUID) {
        guard let fIdx = friends.firstIndex(where: { $0.id == friendId }),
              let eIdx = friends[fIdx].loanEntries.firstIndex(where: { $0.id == entryId }),
              let pIdx = friends[fIdx].loanEntries[eIdx].payments.firstIndex(where: { $0.id == paymentId }) else { return }
        let removed = friends[fIdx].loanEntries[eIdx].payments.remove(at: pIdx)
        friends[fIdx].loanEntries[eIdx].paidAmount = max(
            0,
            (friends[fIdx].loanEntries[eIdx].paidAmount - removed.amount).roundedToCents
        )
    }

    func deleteFriendLoan(friendId: UUID, entryId: UUID) {
        guard let fIdx = friends.firstIndex(where: { $0.id == friendId }) else { return }
        friends[fIdx].loanEntries.removeAll { $0.id == entryId }
    }

    // MARK: - Interac e-Transfer History

    private var eTransferHistoryStorageKey: String {
        "h2_etransfer_history_\(activeProfileId?.uuidString ?? "guest")"
    }

    var eTransferHistory: [ETransferRecord] {
        guard let data = defaults.data(forKey: eTransferHistoryStorageKey),
              let decoded = try? JSONDecoder().decode([ETransferRecord].self, from: data) else { return [] }
        return decoded
    }

    func logETransferRecord(_ record: ETransferRecord) {
        var list = eTransferHistory
        if let ref = record.reference, !ref.isEmpty, list.contains(where: { $0.reference == ref }) { return }
        list.insert(record, at: 0)
        if list.count > 60 { list = Array(list.prefix(60)) }
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: eTransferHistoryStorageKey)
        }
        objectWillChange.send()
    }

    func deleteETransferRecord(id: UUID) {
        var list = eTransferHistory
        list.removeAll { $0.id == id }
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: eTransferHistoryStorageKey)
        }
        objectWillChange.send()
    }

    // MARK: - Balance Sync from Bank Alerts / Mail

    @discardableResult
    func applyParsedBalanceSync(maskLast4: String?, balance: Double, institutionHint: String?) -> Bool {
        var updated = false
        let digits = String((maskLast4 ?? "").filter(\.isNumber).suffix(4))
        if !digits.isEmpty {
            for idx in bankConnections.indices where bankConnections[idx].accountMask.suffix(4) == digits {
                bankConnections[idx].currentBalance = balance
                bankConnections[idx].lastSyncedAt = Date()
                updated = true
            }
            for idx in cards.indices where cards[idx].last4.suffix(4) == digits {
                cards[idx].currentBalance = balance
                updated = true
            }
        }
        if !updated, let hint = institutionHint?.trimmingCharacters(in: .whitespacesAndNewlines), !hint.isEmpty {
            for idx in bankConnections.indices where bankConnections[idx].institutionName.localizedCaseInsensitiveContains(hint) {
                bankConnections[idx].currentBalance = balance
                bankConnections[idx].lastSyncedAt = Date()
                updated = true
                break
            }
            for idx in cards.indices where (cards[idx].issuer + " " + cards[idx].nickname).localizedCaseInsensitiveContains(hint) {
                cards[idx].currentBalance = balance
                updated = true
                break
            }
        }
        return updated
    }
}

// MARK: - Account Security: sign-in, lockout, 2FA, recovery & password reset

struct TwoFactorChallenge: Equatable, Sendable {
    let accountId: UUID
    let expiresAt: Date
}

nonisolated enum SignInOutcome: Equatable {
    case success
    case needsTwoFactor(accountId: UUID)
    case invalidCredentials(remainingAttempts: Int)
    case lockedOut(until: Date)
    case noSuchAccount

    /// Human-readable message for the sign-in screens.
    var message: String? {
        switch self {
        case .success, .needsTwoFactor:
            return nil
        case .invalidCredentials(let remaining):
            if remaining <= 0 { return "Incorrect password or code." }
            return remaining == 1
                ? "Incorrect password or code. 1 attempt left before a temporary lock."
                : "Incorrect password or code. \(remaining) attempts left before a temporary lock."
        case .lockedOut(let until):
            let seconds = max(1, Int(until.timeIntervalSinceNow.rounded(.up)))
            let wait = seconds >= 60 ? "\(Int((Double(seconds) / 60).rounded(.up))) min" : "\(seconds) s"
            return "Too many attempts. Try again in \(wait), or reset your password."
        case .noSuchAccount:
            return "No account with that username or email on this device."
        }
    }
}

enum PasswordResetError: LocalizedError, Equatable {
    case accountNotFound
    case invalidRecoveryCode
    case deviceResetNotAllowed
    case twoFactorRequired
    case twoFactorNotSetUp
    case invalidTwoFactorCode
    case invalidEmailCode
    case noEmailRegistered
    case tooShort
    case mismatch
    case missingRules([PasswordRule])
    case lockedOut(until: Date)

    var errorDescription: String? {
        switch self {
        case .accountNotFound: return "No account with that username or email on this device."
        case .invalidRecoveryCode: return "That recovery code is incorrect or was already used."
        case .deviceResetNotAllowed: return "Face ID reset is turned off for this account. Use a recovery code."
        case .twoFactorRequired: return "This account has two-factor on. Enter a code from your authenticator app."
        case .twoFactorNotSetUp: return "This account doesn't have two-factor. Use Face ID or a recovery code."
        case .invalidTwoFactorCode: return "That 2FA code is incorrect."
        case .invalidEmailCode: return "That email verification code is incorrect or expired."
        case .noEmailRegistered: return "No recovery email is saved on this account."
        case .tooShort: return "Use at least 10 characters."
        case .mismatch: return "The new passwords don't match."
        case .missingRules(let rules): return "Still needed: " + rules.map { $0.title.lowercased() }.joined(separator: ", ") + "."
        case .lockedOut(let until): return SignInOutcome.lockedOut(until: until).message
        }
    }
}

struct SecurityCheckItem: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    let isPassing: Bool
    let weight: Int
}

extension AppDataStore {
    static let twoFactorChallengeLifetime: TimeInterval = 5 * 60
    static let securityLogLimit = 60

    // MARK: Sign-in

    func attemptSignIn(usernameOrEmail: String, password: String, now: Date = Date()) -> SignInOutcome {
        guard let match = matchingProfile(forUsernameOrEmail: usernameOrEmail) else { return .noSuchAccount }
        var throttle = SignInThrottle.load(for: match.id, defaults: defaults)
        if throttle.isLocked(now: now), let until = throttle.lockedUntil { return .lockedOut(until: until) }

        let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
        var verifiedPassword: String?
        if match.verifyPassword(password) {
            verifiedPassword = password
        } else if !trimmedPassword.isEmpty, trimmedPassword != password, match.verifyPassword(trimmedPassword) {
            verifiedPassword = trimmedPassword
        }

        guard let verifiedPassword else {
            throttle.recordFailure(now: now)
            throttle.save(for: match.id, defaults: defaults)
            if throttle.isLocked(now: now), let until = throttle.lockedUntil {
                logSecurityEvent(.lockedOut, accountId: match.id, date: now)
                return .lockedOut(until: until)
            }
            logSecurityEvent(.signInFailed, accountId: match.id, date: now)
            return .invalidCredentials(remainingAttempts: throttle.remainingFreeAttempts)
        }

        upgradePasswordHashIfNeeded(accountId: match.id, password: verifiedPassword)

        if match.isTwoFactorEnabled {
            pendingTwoFactorChallenge = TwoFactorChallenge(accountId: match.id, expiresAt: now.addingTimeInterval(Self.twoFactorChallengeLifetime))
            return .needsTwoFactor(accountId: match.id)
        }

        SignInThrottle().save(for: match.id, defaults: defaults)
        logSecurityEvent(.signIn, accountId: match.id, date: now)
        activateProfile(match)
        return .success
    }

    /// Second step after a correct password. Accepts a 6-digit authenticator code or a recovery code.
    func completeTwoFactorSignIn(code: String, now: Date = Date()) -> SignInOutcome {
        guard let challenge = pendingTwoFactorChallenge, challenge.expiresAt > now,
              let profile = profiles.first(where: { $0.id == challenge.accountId }) else {
            pendingTwoFactorChallenge = nil
            return .invalidCredentials(remainingAttempts: 0)
        }
        var throttle = SignInThrottle.load(for: profile.id, defaults: defaults)
        if throttle.isLocked(now: now), let until = throttle.lockedUntil { return .lockedOut(until: until) }

        guard verifySecondFactor(code, for: profile.id, now: now) else {
            throttle.recordFailure(now: now)
            throttle.save(for: profile.id, defaults: defaults)
            logSecurityEvent(.twoFactorFailed, accountId: profile.id, date: now)
            if throttle.isLocked(now: now), let until = throttle.lockedUntil {
                pendingTwoFactorChallenge = nil
                return .lockedOut(until: until)
            }
            return .invalidCredentials(remainingAttempts: throttle.remainingFreeAttempts)
        }

        pendingTwoFactorChallenge = nil
        SignInThrottle().save(for: profile.id, defaults: defaults)
        logSecurityEvent(.signIn, accountId: profile.id, date: now, detail: "with 2FA")
        if let refreshed = profiles.first(where: { $0.id == profile.id }) { activateProfile(refreshed) }
        return .success
    }

    func cancelTwoFactorSignIn() {
        pendingTwoFactorChallenge = nil
    }

    /// Face ID / passcode sign-in: the device owner check counts as a trusted-device login.
    func signInWithDeviceOwnerAuthentication(profile: UserAccountProfile) {
        SignInThrottle().save(for: profile.id, defaults: defaults)
        logSecurityEvent(.biometricSignIn, accountId: profile.id)
        quickSignIn(profile: profile)
    }

    func signInLockout(for profile: UserAccountProfile, now: Date = Date()) -> Date? {
        let throttle = SignInThrottle.load(for: profile.id, defaults: defaults)
        return throttle.isLocked(now: now) ? throttle.lockedUntil : nil
    }

    /// TOTP code (±30 s) or an unused recovery code, which is consumed.
    private func verifySecondFactor(_ input: String, for accountId: UUID, now: Date) -> Bool {
        guard let idx = profiles.firstIndex(where: { $0.id == accountId }) else { return false }
        if let secret = profiles[idx].twoFactorSecret, TOTP.verify(input, secret: secret, at: now) {
            return true
        }
        return consumeRecoveryCode(input, at: idx)
    }

    private func consumeRecoveryCode(_ input: String, at idx: Int) -> Bool {
        guard RecoveryCodes.normalize(input).count == 8,
              let match = RecoveryCodes.match(input, salt: profiles[idx].salt, hashes: profiles[idx].recoveryCodeHashes) else {
            return false
        }
        profiles[idx].recoveryCodeHashes.remove(at: match)
        database.saveProfile(profiles[idx])
        logSecurityEvent(.recoveryCodeUsed, accountId: profiles[idx].id, detail: "\(profiles[idx].recoveryCodeHashes.count) left")
        return true
    }

    private func upgradePasswordHashIfNeeded(accountId: UUID, password: String) {
        guard let idx = profiles.firstIndex(where: { $0.id == accountId }),
              !profiles[idx].passwordHash.isEmpty, !profiles[idx].hasModernPasswordHash else { return }
        profiles[idx].passwordHash = PasswordHasher.hash(password, salt: profiles[idx].salt)
        database.saveProfile(profiles[idx])
    }

    // MARK: Two-factor management (active account)

    /// Starts enrolment; nothing is saved until `confirmTwoFactorEnrollment` verifies a code.
    func beginTwoFactorEnrollment() -> (secret: String, url: URL?)? {
        guard let profile = activeProfile else { return nil }
        let secret = TOTP.generateSecret()
        return (secret, TOTP.provisioningURL(secret: secret, account: profile.username))
    }

    /// Verifies the first code from the authenticator app, turns 2FA on and returns fresh recovery codes (shown once).
    func confirmTwoFactorEnrollment(secret: String, code: String) -> [String]? {
        guard let activeProfileId, let idx = profiles.firstIndex(where: { $0.id == activeProfileId }),
              TOTP.verify(code, secret: secret) else { return nil }
        let codes = RecoveryCodes.generate()
        profiles[idx].twoFactorSecret = secret
        profiles[idx].recoveryCodeHashes = codes.map { RecoveryCodes.hash($0, salt: profiles[idx].salt) }
        database.saveProfile(profiles[idx])
        logSecurityEvent(.twoFactorEnabled, accountId: activeProfileId)
        broadcastCrossDeviceSync()
        return codes
    }

    /// Requires the password plus a current 2FA or recovery code.
    func disableTwoFactor(password: String, code: String) -> Bool {
        guard let activeProfileId, let idx = profiles.firstIndex(where: { $0.id == activeProfileId }),
              profiles[idx].isTwoFactorEnabled,
              profiles[idx].verifyPassword(password),
              verifySecondFactor(code, for: activeProfileId, now: Date()) else { return false }
        profiles[idx].twoFactorSecret = nil
        database.saveProfile(profiles[idx])
        logSecurityEvent(.twoFactorDisabled, accountId: activeProfileId)
        broadcastCrossDeviceSync()
        return true
    }

    /// Replaces all recovery codes (old ones stop working). Requires the account password.
    func regenerateRecoveryCodes(password: String) -> [String]? {
        guard let activeProfileId, let idx = profiles.firstIndex(where: { $0.id == activeProfileId }),
              profiles[idx].verifyPassword(password) else { return nil }
        let codes = RecoveryCodes.generate()
        profiles[idx].recoveryCodeHashes = codes.map { RecoveryCodes.hash($0, salt: profiles[idx].salt) }
        database.saveProfile(profiles[idx])
        logSecurityEvent(.recoveryCodesRegenerated, accountId: activeProfileId)
        broadcastCrossDeviceSync()
        return codes
    }

    func setDeviceOwnerPasswordReset(_ allowed: Bool) {
        guard let activeProfileId, let idx = profiles.firstIndex(where: { $0.id == activeProfileId }) else { return }
        profiles[idx].allowsDeviceOwnerPasswordReset = allowed
        database.saveProfile(profiles[idx])
    }

    /// Checks a recovery code on the active profile without consuming it if valid? Or consumes to prevent replay.
    func verifyRecoveryCodeForActiveProfile(_ input: String) -> Bool {
        guard let activeProfileId,
              let idx = profiles.firstIndex(where: { $0.id == activeProfileId }) else { return false }
        return consumeRecoveryCode(input, at: idx)
    }

    // MARK: Forgot password

    func resetPasswordWithEmailCode(usernameOrEmail: String, code: String, newPassword: String, confirm: String, now: Date = Date()) -> Result<Void, PasswordResetError> {
        guard let profile = matchingProfile(forUsernameOrEmail: usernameOrEmail),
              let idx = profiles.firstIndex(where: { $0.id == profile.id }) else { return .failure(.accountNotFound) }
        guard !profile.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(.noEmailRegistered)
        }
        if let error = validateNewPassword(newPassword, confirm: confirm, for: profiles[idx]) { return .failure(error) }
        var throttle = SignInThrottle.load(for: profile.id, defaults: defaults)
        if throttle.isLocked(now: now), let until = throttle.lockedUntil { return .failure(.lockedOut(until: until)) }
        guard EmailVerificationService.shared.verify(code, for: profile.id, now: now) else {
            throttle.recordFailure(now: now)
            throttle.save(for: profile.id, defaults: defaults)
            logSecurityEvent(.signInFailed, accountId: profile.id, date: now, detail: "email recovery code")
            return .failure(.invalidEmailCode)
        }
        applyResetPassword(newPassword, at: idx, via: "email code")
        return .success(())
    }

    func resetPasswordWithRecoveryCode(usernameOrEmail: String, recoveryCode: String, newPassword: String, confirm: String, now: Date = Date()) -> Result<Void, PasswordResetError> {
        guard let profile = matchingProfile(forUsernameOrEmail: usernameOrEmail),
              let idx = profiles.firstIndex(where: { $0.id == profile.id }) else { return .failure(.accountNotFound) }
        if let error = validateNewPassword(newPassword, confirm: confirm, for: profiles[idx]) { return .failure(error) }
        var throttle = SignInThrottle.load(for: profile.id, defaults: defaults)
        if throttle.isLocked(now: now), let until = throttle.lockedUntil { return .failure(.lockedOut(until: until)) }
        guard consumeRecoveryCode(recoveryCode, at: idx) else {
            throttle.recordFailure(now: now)
            throttle.save(for: profile.id, defaults: defaults)
            return .failure(.invalidRecoveryCode)
        }
        applyResetPassword(newPassword, at: idx, via: "recovery code")
        return .success(())
    }

    /// Call only after Face ID / device passcode succeeded. Accounts with 2FA also need a current code.
    func resetPasswordAfterDeviceOwnerAuthentication(accountId: UUID, twoFactorCode: String?, newPassword: String, confirm: String, now: Date = Date()) -> Result<Void, PasswordResetError> {
        guard let idx = profiles.firstIndex(where: { $0.id == accountId }) else { return .failure(.accountNotFound) }
        guard profiles[idx].allowsDeviceOwnerPasswordReset else { return .failure(.deviceResetNotAllowed) }
        if let error = validateNewPassword(newPassword, confirm: confirm, for: profiles[idx]) { return .failure(error) }
        if profiles[idx].isTwoFactorEnabled {
            guard let code = twoFactorCode, !code.isEmpty else { return .failure(.twoFactorRequired) }
            if let error = checkResetCode(at: idx, now: now, isValid: { verifySecondFactor(code, for: accountId, now: now) }) {
                return .failure(error)
            }
        }
        applyResetPassword(newPassword, at: idx, via: NotificationAndSecurityService.biometryDisplayName())
        return .success(())
    }

    /// Resets the password with a current code from the authenticator app.
    func resetPasswordWithAuthenticator(usernameOrEmail: String, code: String, newPassword: String, confirm: String, now: Date = Date()) -> Result<Void, PasswordResetError> {
        guard let profile = matchingProfile(forUsernameOrEmail: usernameOrEmail),
              let idx = profiles.firstIndex(where: { $0.id == profile.id }) else { return .failure(.accountNotFound) }
        guard let secret = profiles[idx].twoFactorSecret else { return .failure(.twoFactorNotSetUp) }
        if let error = validateNewPassword(newPassword, confirm: confirm, for: profiles[idx]) { return .failure(error) }
        if let error = checkResetCode(at: idx, now: now, isValid: { TOTP.verify(code, secret: secret, at: now) }) {
            return .failure(error)
        }
        applyResetPassword(newPassword, at: idx, via: "2FA code")
        return .success(())
    }

    /// Wrong codes count toward the same lockout as wrong passwords, so they can't be guessed.
    private func checkResetCode(at idx: Int, now: Date, isValid: () -> Bool) -> PasswordResetError? {
        let id = profiles[idx].id
        var throttle = SignInThrottle.load(for: id, defaults: defaults)
        if throttle.isLocked(now: now), let until = throttle.lockedUntil { return .lockedOut(until: until) }
        guard !isValid() else { return nil }
        throttle.recordFailure(now: now)
        throttle.save(for: id, defaults: defaults)
        logSecurityEvent(.twoFactorFailed, accountId: id, date: now, detail: "during a password reset")
        return .invalidTwoFactorCode
    }

    /// Checks the signed-in account's password before a sensitive change.
    func confirmActivePassword(_ password: String, now: Date = Date()) -> Result<Void, PasswordCheckError> {
        guard let profile = activeProfile else { return .failure(.wrongPassword) }
        return confirmPassword(password, for: profile, now: now)
    }

    func confirmPassword(_ password: String, for profile: UserAccountProfile, now: Date = Date()) -> Result<Void, PasswordCheckError> {
        guard !profile.passwordHash.isEmpty else { return .failure(.wrongPassword) }
        var throttle = SignInThrottle.load(for: profile.id, defaults: defaults)
        if throttle.isLocked(now: now), let until = throttle.lockedUntil { return .failure(.lockedOut(until: until)) }
        guard profile.verifyPassword(password) else {
            throttle.recordFailure(now: now)
            throttle.save(for: profile.id, defaults: defaults)
            logSecurityEvent(.signInFailed, accountId: profile.id, date: now, detail: "for a sensitive change")
            return .failure(.wrongPassword)
        }
        SignInThrottle().save(for: profile.id, defaults: defaults)
        return .success(())
    }

    private func validateNewPassword(_ password: String, confirm: String, for profile: UserAccountProfile) -> PasswordResetError? {
        if password.count < PasswordRule.minimumLength { return .tooShort }
        if password != confirm { return .mismatch }
        let missing = PasswordRule.unmet(by: password, personal: personalInfo(for: profile))
        return missing.isEmpty ? nil : .missingRules(missing)
    }

    private func applyResetPassword(_ password: String, at idx: Int, via method: String) {
        let salt = profiles[idx].salt
        profiles[idx].passwordHash = PasswordHasher.hash(password, salt: salt)
        profiles[idx].passwordChangedAt = Date()
        database.saveProfile(profiles[idx])
        defaults.set(true, forKey: Self.passwordCustomizedKey(for: profiles[idx].id))
        SignInThrottle().save(for: profiles[idx].id, defaults: defaults)
        logSecurityEvent(.passwordReset, accountId: profiles[idx].id, detail: "via \(method)")
        broadcastCrossDeviceSync()
    }

    // MARK: Activity log

    private static func securityLogKey(for accountId: UUID) -> String { "h2_security_log_\(accountId.uuidString)" }

    func securityLog(for accountId: UUID? = nil) -> [SecurityEvent] {
        guard let id = accountId ?? activeProfileId,
              let data = defaults.data(forKey: Self.securityLogKey(for: id)),
              let events = try? JSONDecoder().decode([SecurityEvent].self, from: data) else { return [] }
        return events
    }

    func logSecurityEvent(_ kind: SecurityEvent.Kind, accountId: UUID, date: Date = Date(), detail: String? = nil) {
        var events = securityLog(for: accountId)
        events.insert(SecurityEvent(kind: kind, date: date, detail: detail), at: 0)
        if events.count > Self.securityLogLimit { events.removeLast(events.count - Self.securityLogLimit) }
        if let data = try? JSONEncoder().encode(events) {
            defaults.set(data, forKey: Self.securityLogKey(for: accountId))
        }
        objectWillChange.send()
    }

    // MARK: Encrypted backups

    func exportEncryptedBackup(password: String) throws -> Data {
        guard let plain = exportBackupJSON() else { throw EncryptedBackupEnvelope.EnvelopeError.notEncrypted }
        let sealed = try EncryptedBackupEnvelope.seal(plain, password: password)
        if let activeProfileId { logSecurityEvent(.backupExported, accountId: activeProfileId) }
        return sealed
    }

    /// Imports a plain or encrypted backup into the signed-in account.
    func importBackupFile(_ data: Data, password: String?) -> Result<Void, EncryptedBackupEnvelope.EnvelopeError> {
        var payload = data
        if EncryptedBackupEnvelope.isEncrypted(data) {
            do {
                payload = try EncryptedBackupEnvelope.open(data, password: password ?? "")
            } catch let error as EncryptedBackupEnvelope.EnvelopeError {
                return .failure(error)
            } catch {
                return .failure(.wrongPassword)
            }
        }
        guard importBackupJSON(from: payload) else { return .failure(.notEncrypted) }
        if let activeProfileId { logSecurityEvent(.backupImported, accountId: activeProfileId) }
        return .success(())
    }

    // MARK: Security checkup

    func securityCheckup(hidesInAppSwitcher: Bool) -> [SecurityCheckItem] {
        guard let profile = activeProfile else { return [] }
        return [
            SecurityCheckItem(id: "password", title: "Password set",
                              detail: profile.passwordHash.isEmpty ? "Anyone with this phone can open the account." : "Stored as a PBKDF2 hash — never as text.",
                              isPassing: !profile.passwordHash.isEmpty, weight: 25),
            SecurityCheckItem(id: "2fa", title: "Two-factor authentication",
                              detail: profile.isTwoFactorEnabled ? "Authenticator code required with your password." : "Add a code from an authenticator app.",
                              isPassing: profile.isTwoFactorEnabled, weight: 25),
            SecurityCheckItem(id: "recovery", title: "Recovery codes",
                              detail: profile.recoveryCodeHashes.isEmpty ? "Generate codes so you can reset a forgotten password." : "\(profile.recoveryCodeHashes.count) unused codes.",
                              isPassing: !profile.recoveryCodeHashes.isEmpty, weight: 15),
            SecurityCheckItem(id: "applock", title: "\(NotificationAndSecurityService.biometryDisplayName()) app lock",
                              detail: isBiometricLockEnabled ? "Required to open BUDget." : "Lock the app when you leave it.",
                              isPassing: isBiometricLockEnabled, weight: 20),
            SecurityCheckItem(id: "switcher", title: "Hidden in App Switcher",
                              detail: hidesInAppSwitcher ? "Balances are covered when you switch apps." : "Your balances show in the App Switcher.",
                              isPassing: hidesInAppSwitcher, weight: 10),
            SecurityCheckItem(id: "hash", title: "Modern password hashing",
                              detail: profile.passwordHash.isEmpty || profile.hasModernPasswordHash ? "Up to date." : "Sign out and back in once to upgrade.",
                              isPassing: profile.passwordHash.isEmpty || profile.hasModernPasswordHash, weight: 5)
        ]
    }
}
