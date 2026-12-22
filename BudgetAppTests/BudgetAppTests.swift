import Foundation
import Testing
@testable import BudgetApp

@MainActor
@Suite(.serialized)
struct BudgetAppCoreTests {

    // MARK: - Helpers

    private func makeCleanStore() -> (store: AppDataStore, backup: Data?) {
        _ = BudgetSharedBridge.drainPendingActions()
        let store = AppDataStore()
        let originalBackup = store.exportBackupJSON()
        store.resetToExcelBlueprint()
        return (store, originalBackup)
    }

    private func restoreStore(_ store: AppDataStore, backup: Data?) {
        _ = BudgetSharedBridge.drainPendingActions()
        if let backup {
            _ = store.importBackupJSON(from: backup)
        }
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
            "title": "Tim Hortons",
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
        let amount = 1234.56
        #expect(amount.formattedCurrency(privacyHidden: true) == "••••")
        #expect(amount.formattedCurrency(privacyHidden: false).contains("1,234.56"))
        #expect(BudgetSharedBridge.formatCurrency(amount, privacyHidden: true) == "••••")
        #expect(BudgetSharedBridge.formatCurrency(2500.0, privacyHidden: false, compact: true) == "CA$2.5k")
    }

    // MARK: - AppDataStore Aggregations & Simulators

    @Test func planAggregationsAndLiveCashflow() {
        let (store, backup) = makeCleanStore()
        defer { restoreStore(store, backup: backup) }

        #expect(store.planTotalIncome == 4000.0)
        #expect(store.planTotalDebt == 1250.0)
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
        let (store, backup) = makeCleanStore()
        defer { restoreStore(store, backup: backup) }

        let foodCat = store.categories.first { $0.name.contains("Food") }!
        let smallPurchase = store.affordabilityCheck(amount: 15, categoryId: foodCat.id)
        #expect(smallPurchase.canAffordSafely == true)

        let oversizedPurchase = store.affordabilityCheck(amount: foodCat.budgetLimit + 500, categoryId: foodCat.id)
        #expect(oversizedPurchase.canAffordSafely == false)
    }

    @Test func debtPayoffSimulatorReducesTimeAndInterestWithExtraPayment() {
        let (store, backup) = makeCleanStore()
        defer { restoreStore(store, backup: backup) }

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
        let (store, backup) = makeCleanStore()
        defer { restoreStore(store, backup: backup) }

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
        let (store, backup) = makeCleanStore()
        defer { restoreStore(store, backup: backup) }

        store.handleIncomingURL(try #require(URL(string: "budgetapp://tab/budgets")))
        #expect(store.requestedTabIndex == 3)

        store.handleIncomingURL(try #require(URL(string: "budgetapp://tab/insights")))
        #expect(store.requestedTabIndex == 4)

        store.handleIncomingURL(try #require(URL(string: "budgetapp://tab/add")))
        #expect(store.shouldOpenAddTransaction == true)

        store.handleIncomingURL(try #require(URL(string: "budgetapp://ai-coach")))
        #expect(store.shouldOpenAICoach == true)

        store.handleIncomingURL(try #require(URL(string: "budgetapp://add?amount=12.50&title=Tim%20Hortons&location=Oakville")))
        let pending = try #require(store.pendingIncomingTransaction)
        #expect(pending.amount == 12.50)
        #expect(pending.title == "Tim Hortons")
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
        let (store, backup) = makeCleanStore()
        defer { restoreStore(store, backup: backup) }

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
        let store = AppDataStore()
        let ownerProfile = try #require(store.profiles.first(where: { $0.role == .owner }))
        defer {
            store.quickSignIn(profile: ownerProfile)
        }

        // Fresh user created with isolated settings and zero inherited owner bills/debts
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
        defer {
            store.deleteAccount(id: fresh.id)
        }

        #expect(store.activeProfile?.id == fresh.id)
        #expect(store.activeProfile?.currency == .usd)
        #expect(store.activeLocaleIdentifier == "en_US")
        #expect(store.monthlyBills.isEmpty)
        #expect(store.debts.isEmpty)
        #expect(!store.categories.isEmpty)

        // Password verification
        #expect(fresh.verifyPassword("VaultPassword123") == true)
        #expect(fresh.verifyPassword("WrongPass") == false)
        #expect(store.signIn(usernameOrEmail: "alextest", password: "WrongPass") == false)
        #expect(store.signIn(usernameOrEmail: "alex@example.com", password: "VaultPassword123") == true)

        // Owner retains seeded Excel blueprint
        store.quickSignIn(profile: ownerProfile)
        #expect(store.planTotalIncome == 4000.0)
        #expect(store.planTotalDebt == 1250.0)
    }

    @Test func walletCardBalancesUpdateAcrossTransactions() throws {
        let (store, backup) = makeCleanStore()
        defer { restoreStore(store, backup: backup) }

        let creditCard = WalletCard(
            nickname: "Test Royal Visa",
            issuer: "RBC",
            network: .visa,
            last4: "4242",
            isCredit: true,
            creditLimit: 2000,
            currentBalance: 100
        )
        let debitCard = WalletCard(
            nickname: "Test Checking",
            issuer: "TD",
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
        let (store, backup) = makeCleanStore()
        defer { restoreStore(store, backup: backup) }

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
        #expect(store.transactions.contains(where: { $0.splitId == split.id && $0.type == .income && $0.amount == 60.0 }))
    }

    @Test func locationGeotaggingAndNetWorthCalculation() throws {
        let (store, backup) = makeCleanStore()
        defer { restoreStore(store, backup: backup) }

        let cat = try #require(store.categories.first)
        let card = WalletCard(nickname: "Tap Visa", issuer: "RBC", network: .visa, last4: "7777", isCredit: true, creditLimit: 1000, currentBalance: 0)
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
        let (store, backup) = makeCleanStore()
        defer { restoreStore(store, backup: backup) }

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
}
