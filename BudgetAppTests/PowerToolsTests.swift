import Foundation
import Testing
@testable import BudgetApp

@MainActor
@Suite(.serialized)
struct PowerToolsTests {

    private func makeStore() -> (store: AppDataStore, suiteName: String) {
        let suiteName = "ca.sheridancollege.BudgetApp.powertests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let store = AppDataStore(
            database: BudgetDatabase(inMemory: true),
            defaults: defaults,
            enableExternalSyncEffects: false,
            seedDefaultOwnerAccounts: false
        )
        _ = store.createFreshAccount(
            displayName: "Power Tester",
            username: "powertester",
            email: "power@example.com",
            password: "TestPassword123",
            role: .owner,
            avatarEmoji: "🧪",
            currency: .cad,
            themeAccent: .royalPurple,
            includeStarterCategories: false
        )
        store.categories = [
            BudgetCategory(name: "Housing", budgetLimit: 1500, colorHex: "7C3AED", iconName: "house.fill", isEssential: true),
            BudgetCategory(name: "Food & Dining", budgetLimit: 500, colorHex: "10B981", iconName: "fork.knife", isEssential: true),
            BudgetCategory(name: "Lifestyle", budgetLimit: 300, colorHex: "F59E0B", iconName: "sparkles", isEssential: false),
            BudgetCategory(name: "Transport", budgetLimit: 100, colorHex: "0EA5E9", iconName: "car.fill", isEssential: false)
        ]
        return (store, suiteName)
    }

    private func cleanup(_ suiteName: String) {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    private func daysAgo(_ days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: -days, to: Date())!
    }

    // MARK: Subscriptions

    @Test func detectsMonthlySubscriptionsPriceHikesAndTrackedBills() throws {
        let catId = UUID()
        let txs = [
            AppTransaction(title: "NETFLIX.COM", amount: 16.49, type: .expense, categoryId: catId, date: daysAgo(62)),
            AppTransaction(title: "NETFLIX.COM", amount: 16.49, type: .expense, categoryId: catId, date: daysAgo(31)),
            AppTransaction(title: "NETFLIX.COM", amount: 18.99, type: .expense, categoryId: catId, date: daysAgo(1)),
            AppTransaction(title: "Spotify P0123", amount: 11.99, type: .expense, categoryId: catId, date: daysAgo(3)),
            AppTransaction(title: "Joe's Gym #44", amount: 40, type: .expense, categoryId: catId, date: daysAgo(35)),
            AppTransaction(title: "Joe's Gym #44", amount: 40, type: .expense, categoryId: catId, date: daysAgo(5)),
            AppTransaction(title: "Random Bakery", amount: 7, type: .expense, categoryId: catId, date: daysAgo(2))
        ]
        let bills = [MonthlyBill(name: "Spotify", amount: 11.99, dayOfMonth: 3)]
        let found = SubscriptionRadarService.detect(transactions: txs, bills: bills)

        let netflix = try #require(found.first { $0.displayName == "Netflix" })
        #expect(netflix.cadence == .monthly)
        #expect(netflix.isPriceHike)
        #expect(abs(netflix.priceChange - 2.50) < 0.001)
        #expect(found.first { $0.displayName == "Spotify" }?.isTrackedAsBill == true)
        #expect(found.contains { $0.merchantKey.contains("gym") })
        #expect(!found.contains { $0.displayName.contains("Bakery") })
    }

    @Test func repeatVisitsAreNotSubscriptions() {
        let eating = UUID(), other = UUID()
        func buy(_ title: String, _ amount: Double, _ days: Int, _ category: UUID) -> AppTransaction {
            AppTransaction(title: title, amount: amount, type: .expense, categoryId: category, date: daysAgo(days))
        }
        let txs = [
            buy("Downtown Steakhouse", 60, 42, other), buy("Downtown Steakhouse", 80, 35, other),
            buy("Corner Cafe", 5, 60, eating), buy("Corner Cafe", 5, 30, eating),
            buy("Storage Locker", 80, 61, other), buy("Storage Locker", 80, 31, other), buy("Storage Locker", 80, 1, other)
        ]
        let found = SubscriptionRadarService.detect(transactions: txs, bills: [], everyday: [eating])
        #expect(found.map(\.displayName) == ["Storage Locker"])
    }

    @Test func removedSubscriptionsStayGoneUntilPutBack() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let cat = try #require(store.categories.first)
        store.addTransaction(AppTransaction(title: "Crave", amount: 22.59, type: .expense, categoryId: cat.id, date: daysAgo(4)))
        let sub = try #require(store.detectedSubscriptions.first)
        store.trackSubscriptionAsBill(sub)
        store.removeSubscription(sub, deletingBill: true)
        #expect(store.detectedSubscriptions.isEmpty)
        #expect(store.monthlyBills.isEmpty)
        #expect(store.transactions.count == 1)
        store.restoreSubscription(try #require(store.removedSubscriptions.first))
        #expect(store.detectedSubscriptions.count == 1)
    }

    @Test func trackingSubscriptionCreatesBillOnce() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let cat = try #require(store.categories.first)
        store.addTransaction(AppTransaction(title: "Crave", amount: 22.59, type: .expense, categoryId: cat.id, date: daysAgo(4)))
        let sub = try #require(store.detectedSubscriptions.first)
        #expect(store.trackSubscriptionAsBill(sub) != nil)
        #expect(store.monthlyBills.count == 1)
        let refreshed = try #require(store.detectedSubscriptions.first)
        #expect(refreshed.isTrackedAsBill)
        #expect(store.trackSubscriptionAsBill(refreshed) == nil)
        #expect(store.monthlyBills.count == 1)
    }

    // MARK: Merchant rules

    @Test func merchantRulesCleanNamesAssignCategoryAndAutoSplit() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let transport = try #require(store.categories.first { $0.name == "Transport" })
        let food = try #require(store.categories.first { $0.name == "Food & Dining" })
        let friend = FriendContact(name: "Sam", eTransferHandle: "sam@example.com")
        store.addFriend(friend)
        store.addMerchantRule(MerchantRule(matchText: "uber", cleanName: "Uber", categoryId: transport.id))
        store.addMerchantRule(MerchantRule(matchText: "costco", cleanName: "Costco", categoryId: food.id, splitFriendIds: [friend.id]))

        let uber = store.applyingMerchantRules(to: AppTransaction(title: "UBER* TRIP 8XK2 HELP.UBER.COM", amount: 23.10, type: .expense, categoryId: food.id))
        #expect(uber.title == "Uber")
        #expect(uber.categoryId == transport.id)
        #expect(uber.statementDescriptor == "UBER* TRIP 8XK2 HELP.UBER.COM")

        store.addTransactionApplyingRuleSplits(store.applyingMerchantRules(to: AppTransaction(title: "COSTCO WHOLESALE #552", amount: 120, type: .expense, categoryId: transport.id)))
        let split = try #require(store.billSplits.first)
        #expect(split.shares.count == 1)
        #expect(split.shares.first?.shareAmount == 60)
        #expect(store.transactions.first?.splitId == split.id)
        #expect(store.amountOwed(byFriend: friend.id) == 60)
    }

    @Test func applePayDeepLinkUsesMerchantRules() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let transport = try #require(store.categories.first { $0.name == "Transport" })
        store.addMerchantRule(MerchantRule(matchText: "uber", cleanName: "Uber", categoryId: transport.id))
        store.handleIncomingURL(try #require(URL(string: "budgetapp://add?amount=18.40&title=UBER%20*TRIP")))
        let pending = try #require(store.pendingIncomingTransaction)
        #expect(pending.title == "Uber")
        #expect(pending.categoryId == transport.id)
    }

    // MARK: Splits & outings

    @Test func billSplitCalculatorIncludesTaxTipAndRounding() {
        let result = BillSplitCalculator.split(subtotal: 100, taxPercent: 13, tipPercent: 18, people: 3)
        #expect(result.tax == 13)
        #expect(result.tip == 18)
        #expect(result.total == 131)
        #expect(result.perPerson == 43.67)
        #expect(abs(result.payerShare + result.perPerson * 2 - result.total) < 0.001)
    }

    @Test func friendSplitLogsFullPaymentAndShares() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let a = FriendContact(name: "Alex")
        let b = FriendContact(name: "Bo")
        store.addFriend(a)
        store.addFriend(b)
        let split = try #require(store.createFriendSplit(title: "Rec Room", subtotal: 90, taxPercent: 13, tipPercent: 0, friendIds: [a.id, b.id], categoryId: nil))
        #expect(split.totalAmount == 101.70)
        #expect(split.shares.allSatisfy { $0.shareAmount == 33.90 })
        #expect(store.transactions.first?.amount == 101.70)
        #expect(store.friendSplits.count == 1)
    }

    @Test func outingCountsExpensesInsideItsWindowOnly() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let cat = try #require(store.categories.first)
        store.addTransaction(AppTransaction(title: "Earlier", amount: 50, type: .expense, categoryId: cat.id, date: daysAgo(1)))
        store.startOuting(title: "Movies", budget: 60)
        let outing = try #require(store.liveOuting)
        store.addTransaction(AppTransaction(title: "Cineplex", amount: 25, type: .expense, categoryId: cat.id, date: Date().addingTimeInterval(1)))
        #expect(store.outingSpent(outing) == 25)
        store.startOuting(title: "Second", budget: 10)
        #expect(store.outings.filter(\.isLive).count == 1)
    }

    // MARK: Coach actions

    @Test func deterministicCoachPlansCommonCommands() {
        #expect(CoachActionEngine.deterministicPlan("Move $100 from Lifestyle to Housing").kind == .moveBudget)
        #expect(CoachActionEngine.deterministicPlan("Move $100 from Lifestyle to Housing").primaryName == "Lifestyle")
        #expect(CoachActionEngine.deterministicPlan("Move $100 from Lifestyle to Housing").secondaryName == "Housing")
        #expect(CoachActionEngine.deterministicPlan("Log $18 Chipotle lunch").kind == .logExpense)
        #expect(CoachActionEngine.deterministicPlan("Build a 50/30/20 budget from $4,000").amount == 4000)
        #expect(CoachActionEngine.deterministicPlan("What if I cancel Netflix?").kind == .whatIfCancelSubscription)
        #expect(CoachActionEngine.deterministicPlan("Show my subscriptions").kind == .reviewSubscriptions)
        #expect(CoachActionEngine.deterministicPlan("Plan a $80 night out").kind == .planNightOut)
    }

    @Test func coachActionsMoveBudgetAndApply503020() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let lifestyle = try #require(store.categories.first { $0.name == "Lifestyle" })
        let housing = try #require(store.categories.first { $0.name == "Housing" })
        _ = store.perform(CoachAction(title: "", icon: "", kind: .moveBudget(fromId: lifestyle.id, toId: housing.id, amount: 100)))
        #expect(store.category(for: lifestyle.id)?.budgetLimit == 200)
        #expect(store.category(for: housing.id)?.budgetLimit == 1600)

        let plan = store.plan503020(income: 4000)
        #expect(plan.needs == 2000 && plan.wants == 1200 && plan.savings == 800)
        store.apply503020(income: 4000)
        let essentials = store.categories.filter(\.isEssential).reduce(0) { $0 + $1.budgetLimit }
        let wants = store.categories.filter { !$0.isEssential }.reduce(0) { $0 + $1.budgetLimit }
        #expect(abs(essentials - 2000) < 0.05)
        #expect(abs(wants - 1200) < 0.05)
        #expect(store.savingsGoals.contains { $0.name == "50/30/20 Savings" })
    }

    // MARK: Password

    @Test func passwordChangeValidatesAndPersists() {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        func failure(_ result: Result<Void, AppDataStore.PasswordChangeError>) -> AppDataStore.PasswordChangeError? {
            if case .failure(let error) = result { return error }
            return nil
        }
        #expect(failure(store.changeActivePassword(current: "wrong", new: "NewPassword1", confirm: "NewPassword1")) == .currentPasswordIncorrect)
        #expect(failure(store.changeActivePassword(current: "TestPassword123", new: "short", confirm: "short")) == .tooShort)
        #expect(failure(store.changeActivePassword(current: "TestPassword123", new: "NewPassword1", confirm: "Different1")) == .mismatch)
        if case .failure = store.changeActivePassword(current: "TestPassword123", new: "NewPassword1!", confirm: "NewPassword1!") {
            Issue.record("Expected success")
        }
        #expect(store.activeProfile?.verifyPassword("NewPassword1!") == true)
        #expect(store.activeProfile?.verifyPassword("TestPassword123") == false)
    }

    @Test func ownerPasswordChangeSurvivesRelaunch() {
        let suiteName = "ca.sheridancollege.BudgetApp.ownerpw.\(UUID().uuidString)"
        defer { cleanup(suiteName) }
        let defaults = UserDefaults(suiteName: suiteName)!
        let db = BudgetDatabase(inMemory: true)
        let store = AppDataStore(database: db, defaults: defaults, enableExternalSyncEffects: false, seedDefaultOwnerAccounts: true, ownerSeedPassword: "test-owner-password")
        guard let owner = store.profiles.first(where: { $0.username == "h2" }) else {
            Issue.record("Owner account missing")
            return
        }
        store.quickSignIn(profile: owner)
        let seeded = "test-owner-password"
        if case .failure(let error) = store.changeActivePassword(current: seeded, new: "Brand-New-Pass-9", confirm: "Brand-New-Pass-9") {
            Issue.record("Change failed: \(error)")
        }
        let relaunched = AppDataStore(database: db, defaults: defaults, enableExternalSyncEffects: false, seedDefaultOwnerAccounts: true, ownerSeedPassword: "test-owner-password")
        #expect(relaunched.signIn(usernameOrEmail: "h2", password: "Brand-New-Pass-9") == true)
        #expect(relaunched.signIn(usernameOrEmail: "h2", password: seeded) == false)
    }

    // MARK: Sync safety

    @Test func companionPacketOnlyAddsNewTransactionsAndNeverWipesData() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let accountId = try #require(store.activeProfileId)
        let cat = try #require(store.categories.first)
        store.businessInvoices = [BusinessInvoice(invoiceNumber: "INV-1", clientName: "Client", projectTitle: "P", subtotalAmount: 100, taxRatePercent: 5)]
        store.addTransaction(AppTransaction(title: "Existing", amount: 5, type: .expense, categoryId: cat.id))

        let watchTx = AppTransaction(title: "Watch Coffee", amount: 4.5, type: .expense, categoryId: cat.id, tags: [AppDataStore.watchOriginTag])
        let watchBundle = AccountLedgerBundle(accountId: accountId, categories: store.categories, transactions: [watchTx], updatedAt: Date().addingTimeInterval(60))
        let packet = H2CrossDeviceSyncPacket(profiles: store.profiles, bundles: [watchBundle], activeAccountId: accountId, lastSyncedAt: Date(), sourceDeviceName: "Apple Watch")

        store.mergeRemoteSyncPacket(packet)
        #expect(store.transactions.contains { $0.title == "Watch Coffee" })
        #expect(store.transactions.contains { $0.title == "Existing" })
        #expect(store.businessInvoices.count == 1)

        // Deleting it locally must not let the same Watch snapshot resurrect it.
        store.deleteTransaction(id: watchTx.id)
        store.mergeRemoteSyncPacket(packet)
        #expect(!store.transactions.contains { $0.id == watchTx.id })
    }
}
