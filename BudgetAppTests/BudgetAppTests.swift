import Foundation
import SwiftUI
import Testing
@testable import BudgetApp

@MainActor
@Suite(.serialized)
struct BudgetAppCoreTests {

    // MARK: - Helpers

    private func makeTestSuite() -> (database: BudgetDatabase, defaults: UserDefaults, suiteName: String) {
        let suiteName = "ca.sheridancollege.BudgetApp.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let db = BudgetDatabase(inMemory: true)
        return (db, defaults, suiteName)
    }

    private func makeCleanStore(
        enableExternalSyncEffects: Bool = false,
        seedSamplePlan: Bool = true
    ) -> (store: AppDataStore, suiteName: String) {
        if enableExternalSyncEffects {
            _ = BudgetSharedBridge.drainPendingActions()
            BudgetSharedBridge.clearSnapshot()
        }
        let (db, defaults, suiteName) = makeTestSuite()
        let store = AppDataStore(database: db, defaults: defaults, enableExternalSyncEffects: enableExternalSyncEffects)

        let profile = store.createFreshAccount(
            displayName: "Jordan Lee",
            username: "jordan",
            email: "jordan@example.com",
            password: "TestPassword123",
            role: .owner,
            avatarEmoji: "💼",
            currency: .cad,
            themeAccent: .royalPurple,
            includeStarterCategories: false
        )
        _ = profile

        if seedSamplePlan {
            store.categories = [
                BudgetCategory(name: "Housing & Utilities", budgetLimit: 1500.0, colorHex: "7C3AED", iconName: "house.fill", isEssential: true),
                BudgetCategory(name: "Food & Dining", budgetLimit: 350.0, colorHex: "10B981", iconName: "fork.knife", isEssential: true),
                BudgetCategory(name: "Subscriptions & Bills", budgetLimit: 150.0, colorHex: "A855F7", iconName: "repeat.circle.fill", isEssential: false),
                BudgetCategory(name: "Debt Payments", budgetLimit: 400.0, colorHex: "EF4444", iconName: "creditcard.fill", isEssential: true),
                BudgetCategory(name: "Random Expenses", budgetLimit: 100.0, colorHex: "F59E0B", iconName: "sparkles", isEssential: false)
            ]
            store.incomeSources = [
                IncomeSource(name: "Primary Salary", amount: 3200.0),
                IncomeSource(name: "Freelance Retainer", amount: 800.0)
            ]
            store.monthlyBills = [
                MonthlyBill(name: "Apartment Rent", amount: 1400.0, dayOfMonth: 1, reimbursement: 0, group: "Shelter", iconName: "house.fill", colorHex: "7C3AED"),
                MonthlyBill(name: "Home Internet", amount: 75.0, dayOfMonth: 15, reimbursement: 0, group: "Subscription", iconName: "wifi", colorHex: "06B6D4"),
                MonthlyBill(name: "Cloud Plan", amount: 15.0, dayOfMonth: 20, reimbursement: 5.0, group: "Subscription", iconName: "icloud.fill", colorHex: "8B5CF6")
            ]
            store.debts = [
                DebtItem(name: "Auto Loan", monthlyPayment: 300.0, totalBalance: 4500.0, interestRateAPR: 6.5),
                DebtItem(name: "Rewards Card", monthlyPayment: 100.0, totalBalance: 900.0, interestRateAPR: 19.99)
            ]
            store.savingsGoals = [
                SavingsGoal(name: "Travel Reserve", targetAmount: 2000.0, currentAmount: 250.0, iconName: "airplane", colorHex: "A855F7")
            ]
        }

        return (store, suiteName)
    }

    private func cleanupTestSuite(_ suiteName: String, clearBridge: Bool = false) {
        if clearBridge {
            _ = BudgetSharedBridge.drainPendingActions()
            BudgetSharedBridge.clearSnapshot()
        }
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }

    // MARK: - First-Run Empty State, Blank Account & Data Protection Tests

    @Test func freshInstallStartsEmptyWithoutProfilesOrSession() {
        let (db, defaults, suiteName) = makeTestSuite()
        defer { cleanupTestSuite(suiteName) }

        let store = AppDataStore(database: db, defaults: defaults, enableExternalSyncEffects: false)

        #expect(store.profiles.isEmpty)
        #expect(store.activeProfileId == nil)
        #expect(store.activeProfile == nil)
        #expect(store.isSignedIn == false)
        #expect(store.categories.isEmpty)
        #expect(store.transactions.isEmpty)
        #expect(store.monthlyBills.isEmpty)
        #expect(store.incomeSources.isEmpty)
        #expect(store.debts.isEmpty)
        #expect(store.savingsGoals.isEmpty)
        #expect(store.cards.isEmpty)
        #expect(store.planTotalIncome == 0)
        #expect(store.planProjectedSavings == 0)
    }

    @Test func newAccountStartsCompletelyBlankWithZeroBudgetCategories() {
        let (db, defaults, suiteName) = makeTestSuite()
        defer { cleanupTestSuite(suiteName) }

        let store = AppDataStore(database: db, defaults: defaults, enableExternalSyncEffects: false)
        let profile = store.createFreshAccount(
            displayName: "Taylor Morgan",
            username: "tmorgan",
            email: "taylor@example.com",
            password: "SafePassword1",
            role: .personal,
            avatarEmoji: "✨",
            currency: .cad,
            themeAccent: .royalPurple,
            includeStarterCategories: true
        )

        #expect(store.activeProfile?.id == profile.id)
        #expect(store.isSignedIn == true)
        #expect(store.transactions.isEmpty)
        #expect(store.incomeSources.isEmpty)
        #expect(store.monthlyBills.isEmpty)
        #expect(store.debts.isEmpty)
        #expect(store.cards.isEmpty)
        #expect(store.savingsGoals.isEmpty)
        #expect(store.bankConnections.isEmpty)
        #expect(store.familyMembers.isEmpty)
        #expect(store.billSplits.isEmpty)
        #expect(store.businessMembers.isEmpty)
        #expect(store.manualAssetsBalance == 0)
        #expect(store.netWorth == 0)
        #expect(store.totalIncome == 0)
        #expect(store.totalExpense == 0)
        #expect(store.planProjectedSavings == 0)
        #expect(!store.categories.isEmpty)
        #expect(store.categories.allSatisfy { $0.budgetLimit == 0 })
        #expect(store.totalBudgetLimit == 0)

        let noCatsProfile = store.createFreshAccount(
            displayName: "Morgan Case",
            username: "mcase",
            email: "",
            password: "",
            role: .personal,
            avatarEmoji: "🌿",
            currency: .usd,
            themeAccent: .emeraldObsidian,
            includeStarterCategories: false
        )
        #expect(store.activeProfile?.id == noCatsProfile.id)
        #expect(store.categories.isEmpty)
    }

    @Test func existingSavedProfileAndSwiftDataVaultLoadUnchanged() {
        let (db, defaults, suiteName) = makeTestSuite()
        defer { cleanupTestSuite(suiteName) }

        let savedProfile = UserAccountProfile(
            username: "customuser",
            displayName: "Taylor Morgan",
            email: "taylor@example.com",
            role: .personal,
            avatarEmoji: "🌿",
            currency: .usd,
            themeAccent: .amethystNeon,
            cycleStartDay: 5,
            isSeededWithBlueprint: false
        )
        let savedCategory = BudgetCategory(name: "Groceries", budgetLimit: 650, colorHex: "10B981", iconName: "cart.fill", isEssential: true)
        let savedTx = AppTransaction(title: "Maple Bakery", amount: 18.50, type: .expense, categoryId: savedCategory.id)
        let savedIncome = IncomeSource(name: "Salary", amount: 4200.0)
        let savedBill = MonthlyBill(name: "Water", amount: 65.0, dayOfMonth: 12, group: "Utility")
        let savedDebt = DebtItem(name: "Car Note", monthlyPayment: 280.0, totalBalance: 6400.0, interestRateAPR: 4.9)
        let savedGoal = SavingsGoal(name: "Home Deposit", targetAmount: 15000.0, currentAmount: 3200.0)
        let savedCard = WalletCard(nickname: "Everyday Debit", issuer: "North Credit", network: .visa, last4: "3344", isCredit: false, creditLimit: 0, currentBalance: 2100.0)

        let savedBundle = AccountLedgerBundle(
            accountId: savedProfile.id,
            categories: [savedCategory],
            transactions: [savedTx],
            monthlyBills: [savedBill],
            incomeSources: [savedIncome],
            debts: [savedDebt],
            savingsGoals: [savedGoal],
            cards: [savedCard],
            bankConnections: [],
            familyMembers: [],
            billSplits: [],
            manualAssetsBalance: 1200.0,
            netWorthHistory: [],
            updatedAt: Date()
        )

        db.saveProfile(savedProfile)
        db.saveBundle(savedBundle)
        defaults.set(savedProfile.id.uuidString, forKey: "app_active_profile_id_v3")
        defaults.set(true, forKey: "app_active_session_signed_in_v3")

        let reloaded = AppDataStore(database: db, defaults: defaults, enableExternalSyncEffects: false)
        #expect(reloaded.profiles.count == 1)
        #expect(reloaded.activeProfile?.id == savedProfile.id)
        #expect(reloaded.activeProfile?.displayName == "Taylor Morgan")
        #expect(reloaded.isSignedIn == true)
        #expect(reloaded.categories.map(\.name) == ["Groceries"])
        #expect(reloaded.categories.first?.budgetLimit == 650)
        #expect(reloaded.transactions.map(\.title) == ["Maple Bakery"])
        #expect(reloaded.incomeSources.map(\.amount) == [4200.0])
        #expect(reloaded.monthlyBills.map(\.name) == ["Water"])
        #expect(reloaded.debts.map(\.name) == ["Car Note"])
        #expect(reloaded.savingsGoals.map(\.currentAmount) == [3200.0])
        #expect(reloaded.cards.map(\.last4) == ["3344"])
        #expect(reloaded.manualAssetsBalance == 1200.0)
    }

    @Test func legacyUserDefaultsMigratesOnlyPresentKeysToNeutralProfile() throws {
        let (db, defaults, suiteName) = makeTestSuite()
        defer { cleanupTestSuite(suiteName) }

        let cat = BudgetCategory(name: "Groceries", budgetLimit: 500, colorHex: "10B981", iconName: "cart.fill", isEssential: true)
        let tx = AppTransaction(title: "Corner Market", amount: 42.25, type: .expense, categoryId: cat.id)
        defaults.set(try JSONEncoder().encode([cat]), forKey: "app_saved_categories_v2")
        defaults.set(try JSONEncoder().encode([tx]), forKey: "app_saved_transactions_v2")

        let store = AppDataStore(database: db, defaults: defaults, enableExternalSyncEffects: false)
        #expect(store.profiles.count == 1)
        let migratedProfile = try #require(store.activeProfile)
        #expect(migratedProfile.displayName == "Primary Profile")
        #expect(migratedProfile.username == "primary")
        #expect(migratedProfile.isSeededWithBlueprint == false)
        #expect(store.categories.map(\.name) == ["Groceries"])
        #expect(store.transactions.map(\.title) == ["Corner Market"])
        // Missing keys remain empty arrays rather than hardcoded personal defaults
        #expect(store.monthlyBills.isEmpty)
        #expect(store.incomeSources.isEmpty)
        #expect(store.debts.isEmpty)
        #expect(store.savingsGoals.isEmpty)
        #expect(store.cards.isEmpty)
    }

    @Test func deletingLastAccountClearsActiveProfileSessionAndInMemoryCollections() {
        let (db, defaults, suiteName) = makeTestSuite()
        defer { cleanupTestSuite(suiteName) }

        let store = AppDataStore(database: db, defaults: defaults, enableExternalSyncEffects: false)
        let profile = store.createFreshAccount(
            displayName: "Casey Rivera",
            username: "crivera",
            email: "casey@example.com",
            password: "",
            role: .owner,
            avatarEmoji: "✨",
            currency: .cad,
            themeAccent: .royalPurple,
            includeStarterCategories: true
        )
        let cat = store.categories.first!
        store.addTransaction(AppTransaction(title: "Bookstore", amount: 28.0, type: .expense, categoryId: cat.id))
        store.addIncomeSource(IncomeSource(name: "Paycheck", amount: 1200.0))
        store.addBill(MonthlyBill(name: "Internet", amount: 60.0, dayOfMonth: 10))
        store.addDebt(DebtItem(name: "Loan", monthlyPayment: 100.0, totalBalance: 500.0))
        store.addSavingsGoal(SavingsGoal(name: "Reserve", targetAmount: 1000.0, currentAmount: 100.0))
        store.addCard(WalletCard(nickname: "Debit", issuer: "Maple Bank", network: .interacDebit, last4: "1234", isCredit: false, creditLimit: 0, currentBalance: 400.0))

        store.deleteAccount(id: profile.id)

        #expect(store.profiles.isEmpty)
        #expect(store.activeProfileId == nil)
        #expect(store.activeProfile == nil)
        #expect(store.isSignedIn == false)
        #expect(store.categories.isEmpty)
        #expect(store.transactions.isEmpty)
        #expect(store.incomeSources.isEmpty)
        #expect(store.monthlyBills.isEmpty)
        #expect(store.debts.isEmpty)
        #expect(store.savingsGoals.isEmpty)
        #expect(store.cards.isEmpty)

        // Sync packet containing the deleted profile ID must never resurrect it
        let stalePacket = H2CrossDeviceSyncPacket(
            profiles: [profile],
            bundles: [AccountLedgerBundle(accountId: profile.id, categories: [cat], transactions: [], monthlyBills: [], incomeSources: [], debts: [], savingsGoals: [], cards: [], bankConnections: [], familyMembers: [], billSplits: [], manualAssetsBalance: 0, netWorthHistory: [], updatedAt: Date())],
            activeAccountId: profile.id,
            lastSyncedAt: Date(),
            sourceDeviceName: "Test Device"
        )
        store.mergeRemoteSyncPacket(stalePacket)
        #expect(store.profiles.isEmpty)
        #expect(db.fetchProfiles().isEmpty)

        // Relaunch stays cleanly empty without resurrecting anything
        let relaunched = AppDataStore(database: db, defaults: defaults, enableExternalSyncEffects: false)
        #expect(relaunched.profiles.isEmpty)
        #expect(relaunched.activeProfileId == nil)
        #expect(relaunched.isSignedIn == false)
    }

    @Test func resetActionsNeverRestorePersonalDataAndYieldZeroLimits() {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        store.addTransaction(AppTransaction(title: "Cedar Coffee", amount: 6.50, type: .expense, categoryId: store.categories.first!.id))
        store.addCard(WalletCard(nickname: "Test Card", issuer: "Maple Bank", network: .visa, last4: "2211", isCredit: true, creditLimit: 1000, currentBalance: 200))
        store.addFamilyMember(FamilyMember(name: "Sam", role: .spouse, monthlyAllowance: 300, spentThisMonth: 50))
        store.manualAssetsBalance = 5000.0

        store.resetToFresh()

        #expect(store.transactions.isEmpty)
        #expect(store.monthlyBills.isEmpty)
        #expect(store.incomeSources.isEmpty)
        #expect(store.debts.isEmpty)
        #expect(store.savingsGoals.isEmpty)
        #expect(store.cards.isEmpty)
        #expect(store.familyMembers.isEmpty)
        #expect(store.billSplits.isEmpty)
        #expect(store.bankConnections.isEmpty)
        #expect(store.manualAssetsBalance == 0)
        #expect(store.planProjectedSavings == 0)
        #expect(store.totalBudgetLimit == 0)
        #expect(!store.categories.isEmpty)
        #expect(store.categories.allSatisfy { $0.budgetLimit == 0 })
    }

    // MARK: - Models & Backward Compatibility Tests

    @Test func legacyModelDecodingProvidesSafeDefaults() throws {
        let catId = UUID()
        let catJSON = """
        {
            "id": "\(catId.uuidString)",
            "name": "Groceries",
            "budgetLimit": 450.0,
            "colorHex": "34C759",
            "iconName": "cart.fill"
        }
        """.data(using: .utf8)!
        let decodedCategory = try JSONDecoder().decode(BudgetCategory.self, from: catJSON)
        #expect(decodedCategory.id == catId)
        #expect(decodedCategory.name == "Groceries")
        #expect(decodedCategory.isEssential == false)

        let txId = UUID()
        let txJSON = """
        {
            "id": "\(txId.uuidString)",
            "title": "Cedar Coffee",
            "amount": 5.25,
            "type": "Expense",
            "categoryId": "\(catId.uuidString)",
            "date": 0
        }
        """.data(using: .utf8)!
        let decodedTx = try JSONDecoder().decode(AppTransaction.self, from: txJSON)
        #expect(decodedTx.paymentMethod == .card)
        #expect(decodedTx.tags.isEmpty)
        #expect(decodedTx.isRecurring == false)

        let debtId = UUID()
        let debtJSON = """
        {
            "id": "\(debtId.uuidString)",
            "name": "Visa Card",
            "monthlyPayment": 200.0,
            "totalBalance": 1200.0
        }
        """.data(using: .utf8)!
        let decodedDebt = try JSONDecoder().decode(DebtItem.self, from: debtJSON)
        #expect(decodedDebt.isPaidThisMonth == false)
        #expect(decodedDebt.interestRateAPR == 19.99)
    }

    @Test func privacyModeMasksCurrencyFormatting() {
        let prevCode = BudgetSharedBridge.activeCurrencyCode()
        let prevLocale = BudgetSharedBridge.activeLocaleIdentifier()
        let prevConfigLocale = ActiveCurrencyConfig.localeIdentifier
        ActiveCurrencyConfig.localeIdentifier = "en_CA"
        BudgetSharedBridge.setActiveCurrency(code: "CAD", localeIdentifier: "en_CA")
        defer {
            ActiveCurrencyConfig.localeIdentifier = prevConfigLocale
            BudgetSharedBridge.setActiveCurrency(code: prevCode, localeIdentifier: prevLocale)
        }

        let amount = 1234.56
        #expect(amount.formattedCurrency(privacyHidden: true) == "••••")
        #expect(amount.formattedCurrency(privacyHidden: false).contains("1,234.56"))
        #expect(BudgetSharedBridge.formatCurrency(amount, privacyHidden: true) == "••••")
        #expect(BudgetSharedBridge.formatCurrency(2500.0, privacyHidden: false, compact: true) == "CA$2.5k")
    }

    // MARK: - AppDataStore Aggregations & Simulators

    @Test func planAggregationsAndLiveCashflow() {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        #expect(store.planTotalIncome == 4000.0)
        #expect(store.planTotalDebt == 400.0)
        #expect(store.monthlySubscriptionTotal > 0)
        #expect(store.annualizedSubscriptionCost == store.monthlySubscriptionTotal * 12.0)

        let foodCat = store.categories.first { $0.name.contains("Food") }!
        store.addTransaction(AppTransaction(title: "Paycheck", amount: 2000, type: .income, categoryId: foodCat.id))
        store.addTransaction(AppTransaction(title: "Lunch", amount: 50, type: .expense, categoryId: foodCat.id))

        #expect(store.totalIncome == 2000)
        #expect(store.totalExpense == 50)
        #expect(store.netBalance == 1950)
        #expect(store.spentForCategory(id: foodCat.id) == 50)
        #expect(store.remainingForCategory(id: foodCat.id) == foodCat.budgetLimit - 50)
        #expect(store.safeToSpendToday > 0)
    }

    @Test func affordabilityCheckEvaluatesLimits() {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        let foodCat = store.categories.first { $0.name.contains("Food") }!
        let smallPurchase = store.affordabilityCheck(amount: 15, categoryId: foodCat.id)
        #expect(smallPurchase.canAffordSafely == true)

        let oversizedPurchase = store.affordabilityCheck(amount: foodCat.budgetLimit + 500, categoryId: foodCat.id)
        #expect(oversizedPurchase.canAffordSafely == false)
    }

    @Test func debtPayoffSimulatorReducesTimeAndInterestWithExtraPayment() {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        store.debts = [
            DebtItem(name: "High APR Card", monthlyPayment: 100, totalBalance: 3000, interestRateAPR: 22.0),
            DebtItem(name: "Low APR Loan", monthlyPayment: 100, totalBalance: 1500, interestRateAPR: 6.0)
        ]

        let avalanche = store.simulateDebtPayoff(extraMonthlyPayment: 200, strategy: .avalanche)
        let snowball = store.simulateDebtPayoff(extraMonthlyPayment: 200, strategy: .snowball)

        #expect(avalanche.monthsToPayoff > 0)
        #expect(avalanche.monthsToPayoff < avalanche.baselineMonths)
        #expect(avalanche.interestSaved > 0)
        #expect(avalanche.totalInterestPaid <= snowball.totalInterestPaid + 0.01)
        #expect(avalanche.trajectory.first?.remainingDebt == 4500)
        #expect((avalanche.trajectory.last?.remainingDebt ?? 999) < 1.0)
    }

    // MARK: - Export, Backup & Deep Links

    @Test func csvExportEscapingAndJSONBackupRoundTrip() throws {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        let cat = store.categories.first!
        store.addTransaction(
            AppTransaction(
                title: "Coffee, Bagel \"Special\"",
                amount: 14.75,
                type: .expense,
                categoryId: cat.id,
                notes: "Meeting with \"Alex\"",
                paymentMethod: .applePay
            )
        )

        let csv = store.exportTransactionsCSV()
        #expect(csv.contains("\"Coffee, Bagel \"\"Special\"\"\""))
        #expect(csv.contains("\"Meeting with \"\"Alex\"\"\""))
        #expect(csv.contains("Apple Pay"))

        let exportedData = try #require(store.exportBackupJSON())
        store.clearAllTransactions()
        #expect(store.transactions.isEmpty)

        let restored = store.importBackupJSON(from: exportedData)
        #expect(restored == true)
        #expect(store.transactions.count == 1)
        #expect(store.transactions.first?.title == "Coffee, Bagel \"Special\"")
    }

    @Test func urlDeepLinkRoutingMapsAllTabsAndAddPrompt() throws {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        store.handleIncomingURL(try #require(URL(string: "budgetapp://tab/budgets")))
        #expect(store.requestedTabIndex == 3)

        store.handleIncomingURL(try #require(URL(string: "budgetapp://tab/insights")))
        #expect(store.requestedTabIndex == 4)

        store.handleIncomingURL(try #require(URL(string: "budgetapp://tab/add")))
        #expect(store.shouldOpenAddTransaction == true)

        store.handleIncomingURL(try #require(URL(string: "budgetapp://ai-coach")))
        #expect(store.shouldOpenAICoach == true)

        store.handleIncomingURL(try #require(URL(string: "budgetapp://add?amount=12.50&title=Cedar%20Coffee&location=Oakville")))
        let pending = try #require(store.pendingIncomingTransaction)
        #expect(pending.amount == 12.50)
        #expect(pending.title == "Cedar Coffee")
        #expect(pending.locationName == "Oakville")
        #expect(pending.paymentMethod == .applePay)
    }

    // MARK: - Deterministic Intelligence Parsers

    @Test func deterministicNaturalLanguageAndReceiptParsers() {
        let categories = [
            BudgetCategory(name: "Food & Dining", budgetLimit: 250, colorHex: "34C759", iconName: "fork.knife"),
            BudgetCategory(name: "Subscriptions & Bills", budgetLimit: 400, colorHex: "AF52DE", iconName: "repeat.circle.fill"),
            BudgetCategory(name: "Random Expenses", budgetLimit: 50, colorHex: "FF9500", iconName: "sparkles")
        ]

        let coffeeDraft = FinanceIntelligenceService.deterministicParse("Spent $14.50 on lunch at Chipotle", categories: categories)
        #expect(coffeeDraft.amount == 14.50)
        #expect(coffeeDraft.isIncome == false)
        #expect(coffeeDraft.categoryHint == "Food & Dining")

        let incomeDraft = FinanceIntelligenceService.deterministicParse("Received 1500 freelance deposit", categories: categories)
        #expect(incomeDraft.amount == 1500.0)
        #expect(incomeDraft.isIncome == true)

        let receiptText = """
        STARBUCKS COFFEE #1042
        LATTE GRANDE        5.75
        CROISSANT           4.25
        SUBTOTAL           10.00
        HST 13%             1.30
        TOTAL              11.30
        """
        let receiptDraft = FinanceIntelligenceService.deterministicReceiptParse(receiptText, categories: categories)
        #expect(receiptDraft.amount == 11.30)
        #expect(receiptDraft.title.contains("Starbucks"))
        #expect(receiptDraft.categoryHint == "Food & Dining")
    }

    // MARK: - Bidirectional Widget Queue Reconciliation

    @Test func widgetActionQueueUpdatesSnapshotAndReconcilesIntoStore() throws {
        let prevCode = BudgetSharedBridge.activeCurrencyCode()
        let prevLocale = BudgetSharedBridge.activeLocaleIdentifier()
        let (store, suiteName) = makeCleanStore(enableExternalSyncEffects: true)
        defer {
            BudgetSharedBridge.setActiveCurrency(code: prevCode, localeIdentifier: prevLocale)
            cleanupTestSuite(suiteName, clearBridge: true)
        }

        let bill = try #require(store.monthlyBills.first(where: { !$0.isPaidThisMonth }))
        let goal = try #require(store.savingsGoals.first)
        let initialGoalAmount = goal.currentAmount

        BudgetSharedBridge.enqueueAction(
            WidgetPendingAction(kind: .logTransaction, title: "Widget Espresso", amount: 5.50, isIncome: false, categoryNameHint: "Food")
        )
        BudgetSharedBridge.enqueueAction(
            WidgetPendingAction(kind: .markBillPaid, targetEntityId: bill.id)
        )
        BudgetSharedBridge.enqueueAction(
            WidgetPendingAction(kind: .boostSavingsGoal, amount: 25.0, targetEntityId: goal.id)
        )

        let optimisticSnapshot = BudgetSharedBridge.loadSnapshot()
        #expect(optimisticSnapshot.recentTransactions.contains(where: { $0.title == "Widget Espresso" }))

        store.syncPendingWidgetActions()

        #expect(store.transactions.contains(where: { $0.title == "Widget Espresso" && $0.amount == 5.50 }))
        #expect(store.monthlyBills.first(where: { $0.id == bill.id })?.isPaidThisMonth == true)
        #expect(store.savingsGoals.first(where: { $0.id == goal.id })?.currentAmount == initialGoalAmount + 25.0)
        #expect(BudgetSharedBridge.peekPendingActions().isEmpty)
    }

    // MARK: - Multi-Account Auth, Cards, Family Splits, Geo & Cross-Device Sync

    @Test func multiAccountAuthenticationAndFreshIsolation() throws {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        let primaryProfile = try #require(store.activeProfile)

        // Fresh user created with isolated settings and zero inherited bills/debts
        let fresh = store.createFreshAccount(
            displayName: "Alex Test",
            username: "alextest",
            email: "alex@example.com",
            password: "VaultPassword123",
            role: .personal,
            avatarEmoji: "🚀",
            currency: .usd,
            themeAccent: .amethystNeon,
            includeStarterCategories: true
        )

        #expect(store.activeProfile?.id == fresh.id)
        #expect(store.activeProfile?.currency == .usd)
        #expect(store.activeLocaleIdentifier == "en_US")
        #expect(store.monthlyBills.isEmpty)
        #expect(store.debts.isEmpty)
        #expect(store.incomeSources.isEmpty)
        #expect(store.cards.isEmpty)
        #expect(store.savingsGoals.isEmpty)
        #expect(!store.categories.isEmpty)
        #expect(store.categories.allSatisfy { $0.budgetLimit == 0 })

        // Password verification
        #expect(fresh.verifyPassword("VaultPassword123") == true)
        #expect(fresh.verifyPassword("WrongPass") == false)
        #expect(store.signIn(usernameOrEmail: "alextest", password: "WrongPass") == false)
        #expect(store.signIn(usernameOrEmail: "alex@example.com", password: "VaultPassword123") == true)

        // Primary profile retains its own saved plan independently
        store.quickSignIn(profile: primaryProfile)
        #expect(store.planTotalIncome == 4000.0)
        #expect(store.planTotalDebt == 400.0)
    }

    @Test func walletCardBalancesUpdateAcrossTransactions() throws {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        let creditCard = WalletCard(
            nickname: "Test Rewards Visa",
            issuer: "Maple Bank",
            network: .visa,
            last4: "4242",
            isCredit: true,
            creditLimit: 2000,
            currentBalance: 100
        )
        let debitCard = WalletCard(
            nickname: "Test Checking",
            issuer: "North Credit",
            network: .interacDebit,
            last4: "8899",
            isCredit: false,
            creditLimit: 0,
            currentBalance: 500
        )
        store.addCard(creditCard)
        store.addCard(debitCard)

        let cat = try #require(store.categories.first)
        let creditTx = AppTransaction(
            title: "Flight",
            amount: 250,
            type: .expense,
            categoryId: cat.id,
            paymentMethod: .card,
            cardId: creditCard.id
        )
        store.addTransaction(creditTx)
        #expect(store.card(for: creditCard.id)?.currentBalance == 350)

        let debitTx = AppTransaction(
            title: "Coffee Run",
            amount: 25,
            type: .expense,
            categoryId: cat.id,
            paymentMethod: .debit,
            cardId: debitCard.id
        )
        store.addTransaction(debitTx)
        #expect(store.card(for: debitCard.id)?.currentBalance == 475)

        store.deleteTransaction(id: creditTx.id)
        #expect(store.card(for: creditCard.id)?.currentBalance == 100)
    }

    @Test func familySharingBillSplitsAndSettlement() throws {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        let member = FamilyMember(name: "Sam", role: .spouse, monthlyAllowance: 500, spentThisMonth: 100)
        store.addFamilyMember(member)
        #expect(store.familyMembers.contains(where: { $0.id == member.id }))

        let share = BillSplitShare(memberId: member.id, memberName: member.name, shareAmount: 60.0, isPaid: false)
        let split = SharedBillSplit(title: "Dinner Night", totalAmount: 120.0, shares: [share])
        store.createBillSplit(split, logExpenseTransaction: true)

        #expect(store.totalOwedToYouFromSplits == 60.0)
        #expect(store.transactions.contains(where: { $0.splitId == split.id && $0.type == .expense }))

        store.toggleSplitSharePaid(splitId: split.id, shareId: share.id)
        #expect(store.totalOwedToYouFromSplits == 0.0)
        let hasSplitIncome = store.transactions.contains(where: {
            $0.splitId == split.id && $0.type == .income && $0.amount == 60.0
        })
        #expect(hasSplitIncome)
    }

    @Test func locationGeotaggingAndNetWorthCalculation() throws {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        let cat = try #require(store.categories.first)
        let card = WalletCard(nickname: "Tap Visa", issuer: "Maple Bank", network: .visa, last4: "7777", isCredit: true, creditLimit: 1000, currentBalance: 0)
        store.addCard(card)

        store.addTransaction(
            AppTransaction(
                title: "Sheridan Bookstore",
                amount: 42.50,
                type: .expense,
                categoryId: cat.id,
                locationName: "Oakville, ON",
                latitude: 43.4691,
                longitude: -79.6997,
                paymentMethod: .applePay,
                cardId: card.id
            )
        )

        let csv = store.exportTransactionsCSV()
        #expect(csv.contains("CardLast4"))
        #expect(csv.contains("7777"))
        #expect(csv.contains("43.46910"))
        #expect(csv.contains("-79.69970"))

        store.manualAssetsBalance = 5000.0
        let expectedNetWorth = store.totalAssets - store.totalLiabilities
        #expect(store.netWorth == expectedNetWorth)
    }

    @Test func crossDeviceSyncPacketMergeNewerWins() throws {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        let packet = store.buildSyncPacket()
        var remotePacket = packet
        let profileId = try #require(store.activeProfileId)
        if let idx = remotePacket.bundles.firstIndex(where: { $0.accountId == profileId }) {
            let catId = remotePacket.bundles[idx].categories.first?.id ?? UUID()
            remotePacket.bundles[idx].transactions.insert(
                AppTransaction(title: "Synced From Apple Watch", amount: 9.25, type: .expense, categoryId: catId),
                at: 0
            )
            remotePacket.bundles[idx].updatedAt = Date().addingTimeInterval(60)
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let raw = try encoder.encode(remotePacket)
        let compressed = try (raw as NSData).compressed(using: .lzfse) as Data
        let decompressed = try (compressed as NSData).decompressed(using: .lzfse) as Data
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(H2CrossDeviceSyncPacket.self, from: decompressed)

        store.mergeRemoteSyncPacket(decoded)
        #expect(store.transactions.contains(where: { $0.title == "Synced From Apple Watch" && $0.amount == 9.25 }))
    }

    @Test func pinnedAndDynamicWorldCurrencySwitching() {
        let prevCode = BudgetSharedBridge.activeCurrencyCode()
        let prevLocale = BudgetSharedBridge.activeLocaleIdentifier()
        let prevConfigLocale = ActiveCurrencyConfig.localeIdentifier
        let (store, suiteName) = makeCleanStore(enableExternalSyncEffects: true)
        defer {
            ActiveCurrencyConfig.localeIdentifier = prevConfigLocale
            BudgetSharedBridge.setActiveCurrency(code: prevCode, localeIdentifier: prevLocale)
            cleanupTestSuite(suiteName, clearBridge: true)
        }

        // Verify USD, CAD, and OMR are pinned first in exact order & full ISO catalog is loaded
        #expect(SupportedCurrency.pinned.map(\.rawValue) == ["USD", "CAD", "OMR"])
        #expect(SupportedCurrency.allCases.prefix(3).map(\.rawValue) == ["USD", "CAD", "OMR"])
        #expect(SupportedCurrency.allCases.count > 100)
        #expect(SupportedCurrency.allCases.contains(SupportedCurrency(rawValue: "JPY")))

        // Switch live to Omani Rial (OMR) — verifies 3-decimal ﷼ OMR formatting + shared bridge sync
        store.updateActiveProfileSettings(currency: .omr)
        #expect(store.activeLocaleIdentifier == "en_US@currency=OMR")
        #expect(BudgetSharedBridge.activeCurrencyCode() == "OMR")
        let omrSample = (12.5).formattedCurrency(localeIdentifier: store.activeLocaleIdentifier)
        #expect(omrSample.contains("﷼"))
        #expect(omrSample.contains("12.500"))
        #expect(BudgetSharedBridge.formatCurrency(2500.0, privacyHidden: false, compact: true) == "﷼2.5k")

        // Switch live to US Dollar (USD)
        store.updateActiveProfileSettings(currency: .usd)
        #expect(store.activeLocaleIdentifier == "en_US")
        #expect(BudgetSharedBridge.activeCurrencyCode() == "USD")
    }

    @Test func bankConnectionsRichCSVAndOFXStatementImportDeduplication() throws {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        let bank = BankConnection(
            institutionName: "Bank Muscat",
            accountNickname: "Primary OMR Checking",
            accountType: .checking,
            accountMask: "4410",
            provider: .omanOpenBanking,
            currencyCode: "OMR",
            currentBalance: 1500.000
        )
        store.addBankConnection(bank, alsoCreateWalletCard: true)
        #expect(store.bankConnections.count == 1)
        #expect(store.cards.contains(where: { $0.last4 == "4410" && $0.issuer == "Bank Muscat" }))

        let csvStatement = """
        Date,Description,Memo,Amount,Balance,Status,Reference
        2026-12-20,Lulu Hypermarket,POS PURCH LULU BAWSHAR OMN,-18.450,1481.550,Posted,BM-REF-001
        2026-12-21,Salary Deposit,ACH PAYROLL CREDIT,500.000,1981.550,Posted,BM-REF-002
        """
        let csvBatch = BankFeedService.parseStatementData(
            csvStatement,
            fileExtension: "csv",
            connection: bank,
            categories: store.categories,
            categoryResolver: { store.suggestedCategory(forTitle: $0) }
        )
        #expect(csvBatch.transactions.count == 2)
        let addedFirst = store.ingestBankTransactions(csvBatch.transactions, for: bank.id, updatedBalance: csvBatch.reportedBalance)
        #expect(addedFirst == 2)

        // Duplicate import with matching reference IDs must be ignored cleanly
        let addedDuplicate = store.ingestBankTransactions(csvBatch.transactions, for: bank.id, updatedBalance: csvBatch.reportedBalance)
        #expect(addedDuplicate == 0)

        let ofxStatement = """
        <OFX>
        <BANKMSGSRSV1><STMTTRNRS><STMTRS>
        <BANKTRANLIST>
        <STMTTRN>
        <TRNTYPE>DEBIT
        <DTPOSTED>20261222
        <TRNAMT>-4.250
        <FITID>OFX-99182
        <NAME>OmanOil Fuel
        <MEMO>OOMCO AL KHUWAIR PUMP 02
        </STMTTRN>
        </BANKTRANLIST>
        <LEDGERBAL><BALAMT>1977.300</LEDGERBAL>
        </STMTRS></STMTTRNRS></BANKMSGSRSV1>
        </OFX>
        """
        let ofxBatch = BankFeedService.parseStatementData(
            ofxStatement,
            fileExtension: "ofx",
            connection: bank,
            categories: store.categories,
            categoryResolver: { store.suggestedCategory(forTitle: $0) }
        )
        let ofxTx = try #require(ofxBatch.transactions.first)
        #expect(ofxTx.amount == 4.25)
        #expect(ofxTx.bankReferenceId == "OFX-99182")
        #expect(ofxTx.sourceChannel == .statementImport)
        #expect(ofxTx.institutionName == "Bank Muscat")
        #expect(store.ingestBankTransactions(ofxBatch.transactions, for: bank.id, updatedBalance: ofxBatch.reportedBalance) == 1)
    }

    @Test func businessRolesPermissionsExpenseClaimsAndClientInvoicesWorkflow() throws {
        let (store, suiteName) = makeCleanStore()
        defer { cleanupTestSuite(suiteName) }

        // Verify Business Role permissions & defaults
        #expect(AccountRole.boss.canApproveExpenses == true)
        #expect(AccountRole.manager.canApproveExpenses == true)
        #expect(AccountRole.employee.canApproveExpenses == false)
        #expect(AccountRole.employee.isEmployeeRestrictedMode == true)
        #expect(AccountRole.boss.defaultWorkspaceMode == .business)
        #expect(AccountRole.owner.defaultWorkspaceMode == .personal)

        // Add Business Team Member & Employee Expense Claim
        let emp = BusinessTeamMember(
            name: "Tariq Al-Harthy",
            department: "Operations",
            role: .employee,
            monthlySpendLimit: 250.0,
            spentThisMonth: 0.0,
            pinCode: "1111"
        )
        store.setWorkspaceMode(.business)
        store.addBusinessMember(emp)
        #expect(store.isBusinessWorkspace == true)

        let claim = BusinessExpenseClaim(
            memberId: emp.id,
            submitterName: emp.name,
            title: "Client Travel & Fuel",
            amount: 45.50,
            categoryName: "Transport",
            status: .pending
        )
        store.submitExpenseClaim(claim)
        #expect(store.pendingExpenseClaimsCount == 1)

        // Restricted Employee Preview cannot approve claims
        store.enterBusinessMemberView(emp)
        #expect(store.isEmployeeRestrictedMode == true)
        #expect(store.canApproveExpenses == false)
        #expect(store.totalBudgetLimit == 250.0)
        store.approveExpenseClaim(id: claim.id)
        #expect(store.expenseClaims.first(where: { $0.id == claim.id })?.status == .pending)

        // Exit Employee Preview back to Boss & approve claim -> auto-posts expense + team spend
        store.exitBusinessMemberView()
        #expect(store.canApproveExpenses == true)
        let txCountBeforeApprove = store.transactions.count
        store.approveExpenseClaim(id: claim.id)
        #expect(store.expenseClaims.first(where: { $0.id == claim.id })?.status == .approved)
        #expect(store.pendingExpenseClaimsCount == 0)
        #expect(store.transactions.count == txCountBeforeApprove + 1)
        #expect(store.transactions.first?.amount == 45.50)
        #expect(store.businessMembers.first(where: { $0.id == emp.id })?.spentThisMonth == 45.50)

        // Client Invoice + VAT Reserve + Mark Paid revenue posting
        store.businessTaxRatePercent = 5.0
        let invoice = BusinessInvoice(
            invoiceNumber: "INV-2026-099",
            clientName: "Muscat Tech Holdings",
            projectTitle: "FinTech Mobile Audit",
            subtotalAmount: 1000.0,
            taxRatePercent: 5.0,
            status: .sent
        )
        #expect(invoice.taxAmount == 50.0)
        #expect(invoice.totalWithTax == 1050.0)
        store.addBusinessInvoice(invoice)
        #expect(store.businessOutstandingReceivables == 1050.0)

        let txCountBeforeInvoicePaid = store.transactions.count
        store.markInvoicePaid(id: invoice.id)
        #expect(store.businessInvoices.first(where: { $0.id == invoice.id })?.status == .paid)
        #expect(store.businessOutstandingReceivables == 0)
        #expect(store.businessTaxCollectedReserve == 50.0)
        #expect(store.transactions.count == txCountBeforeInvoicePaid + 1)
        #expect(store.transactions.first?.type == .income)
        #expect(store.transactions.first?.amount == 1050.0)
    }

    @Test func appearanceLanguageRTLAndBackwardCompatibleDecoding() throws {
        // Appearance modes map cleanly to nil (System Auto), .light, and .dark
        #expect(AppAppearanceMode.auto.colorScheme == nil)
        #expect(AppAppearanceMode.light.colorScheme == .light)
        #expect(AppAppearanceMode.dark.colorScheme == .dark)

        // Arabic localization + RTL layoutDirection
        #expect(AppLanguage.arabic.layoutDirection == .rightToLeft)
        #expect(AppLanguage.english.layoutDirection == .leftToRight)
        #expect(H2L10n.t("Dashboard", language: .arabic) == "لوحة التحكم")
        #expect(H2L10n.t("Business Ops", language: .arabic) == "إدارة الأعمال")

        // Unknown future AccountRole JSON string decodes safely to .personal fallback
        let unknownRoleData = Data("\"SuperAuditor\"".utf8)
        let decodedFallback = try JSONDecoder().decode(AccountRole.self, from: unknownRoleData)
        #expect(decodedFallback == .personal)

        // Legacy UserAccountProfile JSON without workspaceMode decodes with inferred default
        let legacyProfileJSON = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "displayName": "Jordan",
          "username": "jordan",
          "email": "",
          "passwordHash": "1234",
          "role": "Owner",
          "avatarEmoji": "👑",
          "currency": "CAD",
          "themeAccent": "Royal Purple",
          "biometricsEnabled": false,
          "privacyModeDefault": false,
          "isSeededWithBlueprint": false,
          "createdAt": "2026-01-01T00:00:00Z"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decodedProfile = try decoder.decode(UserAccountProfile.self, from: Data(legacyProfileJSON.utf8))
        #expect(decodedProfile.workspaceMode == .personal)
        #expect(decodedProfile.role == .owner)
    }

    @Test func currencySwitchingConvertsAllMonetaryAmounts() throws {
        let prevCode = BudgetSharedBridge.activeCurrencyCode()
        let prevLocale = BudgetSharedBridge.activeLocaleIdentifier()
        let prevConfigLocale = ActiveCurrencyConfig.localeIdentifier
        let (store, suiteName) = makeCleanStore(enableExternalSyncEffects: true, seedSamplePlan: false)
        defer {
            ActiveCurrencyConfig.localeIdentifier = prevConfigLocale
            BudgetSharedBridge.setActiveCurrency(code: prevCode, localeIdentifier: prevLocale)
            cleanupTestSuite(suiteName, clearBridge: true)
        }

        store.updateActiveProfileSettings(currency: .cad)

        let cat = BudgetCategory(name: "Dining", budgetLimit: 1000.0, colorHex: "7C3AED", iconName: "fork.knife", isEssential: true)
        let tx = AppTransaction(title: "Groceries", amount: 100.0, type: .expense, categoryId: cat.id, runningAccountBalance: 900.0)
        let bill = MonthlyBill(name: "Test Rent", amount: 1000.0, dayOfMonth: 1, reimbursement: 100.0, group: "Shelter")
        let income = IncomeSource(name: "Test Salary", amount: 4000.0)
        let debt = DebtItem(name: "Test Line of Credit", monthlyPayment: 200.0, totalBalance: 2000.0)
        let goal = SavingsGoal(name: "Test Savings Goal", targetAmount: 5000.0, currentAmount: 500.0)
        let card = WalletCard(nickname: "Test Visa", issuer: "Maple Bank", network: .visa, last4: "9999", isCredit: true, creditLimit: 3000.0, currentBalance: 600.0)
        let bank = BankConnection(institutionName: "Maple Bank", accountNickname: "Checking", accountType: .checking, accountMask: "1234", provider: .openBanking, currencyCode: "CAD", currentBalance: 1500.0, availableBalance: 1450.0)
        let fam = FamilyMember(name: "Alex", role: .kid, monthlyAllowance: 250.0, spentThisMonth: 50.0)
        let split = SharedBillSplit(title: "Dinner", totalAmount: 120.0, shares: [BillSplitShare(memberName: "Alex", shareAmount: 60.0)])
        let bizMember = BusinessTeamMember(name: "Nadia", role: .employee, monthlySpendLimit: 1000.0, spentThisMonth: 100.0)
        let claim = BusinessExpenseClaim(submitterName: "Nadia", title: "Flight", amount: 500.0, taxAmount: 25.0)
        let invoice = BusinessInvoice(invoiceNumber: "INV-1", clientName: "Acme", projectTitle: "Audit", subtotalAmount: 2000.0, taxRatePercent: 5.0)

        store.categories.append(cat)
        store.addTransaction(tx)
        store.addBill(bill)
        store.addIncomeSource(income)
        store.addDebt(debt)
        store.addSavingsGoal(goal)
        store.addCard(card)
        store.addBankConnection(bank)
        store.addFamilyMember(fam)
        store.billSplits.append(split)
        store.addBusinessMember(bizMember)
        store.submitExpenseClaim(claim)
        store.addBusinessInvoice(invoice)
        store.manualAssetsBalance = 1000.0

        let rateCADToOMR = SupportedCurrency.exchangeRate(from: .cad, to: .omr)
        let rateCADToUSD = SupportedCurrency.exchangeRate(from: .cad, to: .usd)
        let expectedTxOMR = SupportedCurrency.cad.convert(100.0, to: .omr)
        let expectedSalaryOMR = SupportedCurrency.cad.convert(4000.0, to: .omr)
        let expectedBankOMR = SupportedCurrency.cad.convert(1500.0, to: .omr)
        let expectedInvoiceOMR = SupportedCurrency.cad.convert(2000.0, to: .omr)

        #expect(SupportedCurrency.cad.ratePerCAD == 1.0)
        #expect(rateCADToOMR > 0.20 && rateCADToOMR < 0.35)
        #expect(rateCADToUSD > 0.60 && rateCADToUSD < 0.85)
        #expect(SupportedCurrency.omr.cadPerUnit > 3.0)
        #expect(SupportedCurrency.usd.cadPerUnit > 1.2)
        #expect(expectedTxOMR != 100.0)

        store.updateActiveProfileSettings(currency: .omr)

        #expect(store.activeProfile?.currency == .omr)
        #expect(store.categories.first(where: { $0.id == cat.id })?.budgetLimit == SupportedCurrency.cad.convert(1000.0, to: .omr))
        #expect(store.transactions.first(where: { $0.id == tx.id })?.amount == expectedTxOMR)
        #expect(store.transactions.first(where: { $0.id == tx.id })?.runningAccountBalance == SupportedCurrency.cad.convert(900.0, to: .omr))
        #expect(store.monthlyBills.first(where: { $0.id == bill.id })?.amount == SupportedCurrency.cad.convert(1000.0, to: .omr))
        #expect(store.monthlyBills.first(where: { $0.id == bill.id })?.reimbursement == SupportedCurrency.cad.convert(100.0, to: .omr))
        #expect(store.incomeSources.first(where: { $0.id == income.id })?.amount == expectedSalaryOMR)
        #expect(store.debts.first(where: { $0.id == debt.id })?.monthlyPayment == SupportedCurrency.cad.convert(200.0, to: .omr))
        #expect(store.debts.first(where: { $0.id == debt.id })?.totalBalance == SupportedCurrency.cad.convert(2000.0, to: .omr))
        #expect(store.savingsGoals.first(where: { $0.id == goal.id })?.targetAmount == SupportedCurrency.cad.convert(5000.0, to: .omr))
        #expect(store.savingsGoals.first(where: { $0.id == goal.id })?.currentAmount == SupportedCurrency.cad.convert(500.0, to: .omr))
        #expect(store.cards.first(where: { $0.id == card.id })?.creditLimit == SupportedCurrency.cad.convert(3000.0, to: .omr))
        #expect(store.cards.first(where: { $0.id == card.id })?.currentBalance == SupportedCurrency.cad.convert(600.0, to: .omr))
        #expect(store.bankConnections.first(where: { $0.id == bank.id })?.currentBalance == expectedBankOMR)
        #expect(store.bankConnections.first(where: { $0.id == bank.id })?.availableBalance == SupportedCurrency.cad.convert(1450.0, to: .omr))
        #expect(store.bankConnections.first(where: { $0.id == bank.id })?.currencyCode == "OMR")
        #expect(store.familyMembers.first(where: { $0.id == fam.id })?.monthlyAllowance == SupportedCurrency.cad.convert(250.0, to: .omr))
        #expect(store.billSplits.first(where: { $0.id == split.id })?.totalAmount == SupportedCurrency.cad.convert(120.0, to: .omr))
        #expect(store.billSplits.first(where: { $0.id == split.id })?.shares.first?.shareAmount == SupportedCurrency.cad.convert(60.0, to: .omr))
        #expect(store.businessMembers.first(where: { $0.id == bizMember.id })?.monthlySpendLimit == SupportedCurrency.cad.convert(1000.0, to: .omr))
        #expect(store.expenseClaims.first(where: { $0.id == claim.id })?.amount == SupportedCurrency.cad.convert(500.0, to: .omr))
        #expect(store.expenseClaims.first(where: { $0.id == claim.id })?.taxAmount == SupportedCurrency.cad.convert(25.0, to: .omr))
        #expect(store.businessInvoices.first(where: { $0.id == invoice.id })?.subtotalAmount == expectedInvoiceOMR)
        #expect(store.manualAssetsBalance == SupportedCurrency.cad.convert(1000.0, to: .omr))

        // Saving the same currency again must NOT double-convert amounts
        store.updateActiveProfileSettings(displayName: "Same Currency Save", currency: .omr)
        #expect(store.transactions.first(where: { $0.id == tx.id })?.amount == expectedTxOMR)
        #expect(store.incomeSources.first(where: { $0.id == income.id })?.amount == expectedSalaryOMR)
        #expect(store.bankConnections.first(where: { $0.id == bank.id })?.currentBalance == expectedBankOMR)
    }

    @Test func signInSupportsAtPrefixAndBackupRestoreOnEmptyDevice() throws {
        let (sourceStore, sourceSuite) = makeCleanStore(enableExternalSyncEffects: false, seedSamplePlan: true)
        defer { cleanupTestSuite(sourceSuite) }

        sourceStore.signOut()
        #expect(sourceStore.isSignedIn == false)
        #expect(sourceStore.signIn(usernameOrEmail: "@jordan", password: "WrongPassword") == false)
        #expect(sourceStore.signIn(usernameOrEmail: "  @JORDAN  ", password: "TestPassword123") == true)
        #expect(sourceStore.isSignedIn == true)
        #expect(sourceStore.activeProfile?.username == "jordan")

        let backupData = try #require(sourceStore.exportBackupJSON())

        let (freshDB, freshDefaults, freshSuite) = makeTestSuite()
        defer { cleanupTestSuite(freshSuite) }
        let freshStore = AppDataStore(database: freshDB, defaults: freshDefaults, enableExternalSyncEffects: false)
        #expect(freshStore.profiles.isEmpty)

        let restoreResult = freshStore.restoreAccountBackup(from: backupData, username: "@jordan", password: "TestPassword123")
        #expect(restoreResult.success == true)
        #expect(freshStore.isSignedIn == true)
        #expect(freshStore.profiles.count == 1)
        #expect(freshStore.activeProfile?.username == "jordan")
        #expect(freshStore.categories.count == sourceStore.categories.count)
        #expect(freshStore.monthlyBills.count == sourceStore.monthlyBills.count)
    }

    @Test func ownerAccountsSeedPersistAcrossLaunchesAndKeepOtherProfiles() throws {
        let (db, defaults, suiteName) = makeTestSuite()
        defer { cleanupTestSuite(suiteName) }

        // Other profiles, including ones the app used to delete by name, alongside a pre-existing incomplete h2 account with custom data
        let legacyProfile = UserAccountProfile(
            username: "hisham",
            displayName: "Hisham Hisham",
            email: "hisham@h2finance.ca",
            passwordHash: "",
            role: .owner,
            isSeededWithBlueprint: true
        )
        let sarah = UserAccountProfile(
            username: "sarah",
            displayName: "Sarah",
            email: "sarah@example.com",
            passwordHash: "",
            role: .personal
        )
        let existingH2 = UserAccountProfile(
            username: "h2",
            displayName: "Hisham",
            email: "",
            passwordHash: "",
            role: .personal,
            workspaceMode: .personal
        )
        let customCat = BudgetCategory(name: "Custom Coffee", budgetLimit: 120, colorHex: "7C3AED", iconName: "cup.and.saucer.fill")
        let customTx = AppTransaction(title: "Latte", amount: 6.50, type: .expense, categoryId: customCat.id)
        let existingH2Bundle = AccountLedgerBundle(
            accountId: existingH2.id,
            workspaceMode: .personal,
            categories: [customCat],
            transactions: [customTx]
        )

        db.saveProfile(legacyProfile)
        db.saveProfile(sarah)
        db.saveProfile(existingH2)
        db.saveBundle(existingH2Bundle)

        let store = AppDataStore(
            database: db,
            defaults: defaults,
            enableExternalSyncEffects: false,
            seedDefaultOwnerAccounts: true,
            ownerSeedPassword: "test-owner-password"
        )

        // The owner accounts come first, and nobody else's profile is removed
        #expect(store.profiles.map(\.username) == ["h2", "h2e", "h2b", "hisham", "sarah"])
        #expect(db.fetchProfiles().count == 5)

        let h2 = try #require(store.matchingProfile(forUsernameOrEmail: "h2"))
        let h2e = try #require(store.matchingProfile(forUsernameOrEmail: "h2e"))
        let h2b = try #require(store.matchingProfile(forUsernameOrEmail: "h2b"))

        #expect(h2.id == existingH2.id)
        #expect(h2.displayName == "Hisham Hisham")
        #expect(h2.role == .owner)
        #expect(h2.workspaceMode == .personal)

        #expect(h2e.displayName == "Hisham Hisham")
        #expect(h2e.role == .owner)
        #expect(h2e.workspaceMode == .family)

        #expect(h2b.displayName == "Hisham Hisham")
        #expect(h2b.role == .owner)
        #expect(h2b.workspaceMode == .business)

        // Wrong password rejected; "test-owner-password" (and accidental trailing spaces) unlocks all 3 owner accounts
        #expect(store.signIn(usernameOrEmail: "h2", password: "wrong") == false)
        #expect(store.signIn(usernameOrEmail: "h2", password: "test-owner-password") == true)
        #expect(store.workspaceMode == .personal)
        #expect(store.transactions.map(\.title) == ["Latte"])
        #expect(store.canDeleteActiveProfile == false)
        store.deleteAccount(id: h2.id)
        #expect(store.profiles.count == 5)

        #expect(store.signIn(usernameOrEmail: "@h2e", password: " test-owner-password ") == true)
        #expect(store.workspaceMode == .family)

        #expect(store.signIn(usernameOrEmail: "h2b", password: "test-owner-password") == true)
        #expect(store.workspaceMode == .business)

        // Relaunching against the same SQLite database keeps every account and its credentials intact
        let relaunched = AppDataStore(
            database: db,
            defaults: defaults,
            enableExternalSyncEffects: false,
            seedDefaultOwnerAccounts: true,
            ownerSeedPassword: "test-owner-password"
        )
        #expect(relaunched.profiles.map(\.username) == ["h2", "h2e", "h2b", "hisham", "sarah"])
        #expect(relaunched.signIn(usernameOrEmail: "h2", password: "test-owner-password") == true)
        #expect(relaunched.transactions.map(\.title) == ["Latte"])
        #expect(relaunched.signIn(usernameOrEmail: "h2e", password: "test-owner-password") == true)
        #expect(relaunched.signIn(usernameOrEmail: "h2b", password: "test-owner-password") == true)
    }
}
