import Foundation
import Testing
@testable import BudgetApp

@MainActor
struct PlanImportTests {
    private func day(_ text: String) -> Date { try! Date(text + "T12:00:00Z", strategy: .iso8601) }

    @Test func paydayRepeatsEveryTwoWeeks() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let start = day("2027-01-08")
        func next(_ text: String) -> Date? { PaydaySchedule.next(after: day(text), start: start, everyDays: 14, calendar: calendar) }
        #expect(next("2026-12-29") == calendar.startOfDay(for: start))
        #expect(next("2027-01-08") == calendar.startOfDay(for: day("2027-01-22")))
        #expect(next("2027-01-21") == calendar.startOfDay(for: day("2027-01-22")))
        #expect(next("2027-01-22") == calendar.startOfDay(for: day("2027-02-05")))
    }

    @Test func importingTwiceDoesNotDouble() throws {
        let suite = "plan.import.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: defaults, enableExternalSyncEffects: false, seedDefaultOwnerAccounts: false)
        let plan = Data(#"{"categories":[{"name":"Gas","limit":450}],"bills":[{"name":"Rent","amount":1850,"day":31,"group":"Shelter"}],"rules":[{"match":"shell","category":"Gas"}]}"#.utf8)
        try store.importPlan(plan, defaults: defaults)
        try store.importPlan(plan, defaults: defaults)
        #expect(store.categories.filter { $0.name == "Gas" }.count == 1)
        #expect(store.monthlyBills.filter { $0.name == "Rent" }.count == 1)
        #expect(store.merchantRules.count == 1)
        #expect(store.matchingRule(for: "Shell Gas") != nil)
    }

    @Test func savingsCountEveryBudgetOnce() throws {
        let suite = "plan.savings.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: defaults, enableExternalSyncEffects: false, seedDefaultOwnerAccounts: false)
        store.categories = [
            BudgetCategory(name: "Housing & Utilities", budgetLimit: 1000, colorHex: "7C3AED", iconName: "house.fill"),
            BudgetCategory(name: "Gas", budgetLimit: 300, colorHex: "EF4444", iconName: "fuelpump.fill"),
            BudgetCategory(name: "Food & Groceries", budgetLimit: 200, colorHex: "10B981", iconName: "cart.fill")
        ]
        #expect(store.planMiscBudget == 500)
    }

    @Test func lastMonthDoesNotUseThisMonthsBudget() throws {
        let suite = "plan.month.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: defaults, enableExternalSyncEffects: false, seedDefaultOwnerAccounts: false)
        let gas = BudgetCategory(name: "Gas", budgetLimit: 300, colorHex: "EF4444", iconName: "fuelpump.fill")
        let lastMonth = try #require(Calendar.current.date(byAdding: .month, value: -1, to: Date()))
        store.categories = [gas]
        store.transactions = [
            AppTransaction(title: "Shell", amount: 40, type: .expense, categoryId: gas.id, date: Date()),
            AppTransaction(title: "Shell", amount: 60, type: .expense, categoryId: gas.id, date: lastMonth)
        ]
        #expect(store.totalExpense == 40)
        #expect(store.spentForCategory(id: gas.id) == 40)
        #expect(store.netBalance == -40)
    }

    @Test func moneyLeftAddsCashOverdraftAndCredit() throws {
        let suite = "plan.left.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: defaults, enableExternalSyncEffects: false, seedDefaultOwnerAccounts: false)
        var chequing = WalletCard(nickname: "Chequing", issuer: "Bank", isCredit: false, currentBalance: -300)
        chequing.overdraftLimit = 400
        store.cards = [
            WalletCard(nickname: "Cash", issuer: "Bank", isCredit: false, currentBalance: 50),
            chequing,
            WalletCard(nickname: "Visa", issuer: "Bank", isCredit: true, creditLimit: 1000, currentBalance: 700)
        ]
        #expect(abs(store.moneyLeft - 450) < 0.001)
        #expect(abs(store.moneyAfterDebt + 950) < 0.001)
    }

    @Test func renamesSortsAndAddsJobsAndFamily() throws {
        let suite = "plan.more.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: defaults, enableExternalSyncEffects: false, seedDefaultOwnerAccounts: false)
        let random = BudgetCategory(name: "Random", budgetLimit: 50, colorHex: "9CA3AF", iconName: "shuffle")
        store.categories = [random]
        store.transactions = [AppTransaction(title: "e-Transfer Received", amount: 25, type: .income, categoryId: random.id)]
        let plan = Data(#"{"renames":[{"from":"Random","to":"Miscellaneous Expenses"}],"categories":[{"name":"Miscellaneous Income","limit":0}],"rules":[{"match":"e transfer received","category":"Miscellaneous Income"}],"resort":true,"jobs":[{"name":"Courier","selfEmployed":true}],"family":[{"name":"Mom","role":"Parent"}]}"#.utf8)
        try store.importPlan(plan, defaults: defaults)
        try store.importPlan(plan, defaults: defaults)
        let income = try #require(store.categories.first { $0.name == "Miscellaneous Income" })
        #expect(store.categories.map(\.name) == ["Miscellaneous Expenses", "Miscellaneous Income"])
        #expect(store.transactions.first?.categoryId == income.id)
        #expect(store.receivedForCategory(id: income.id) == 25)
        #expect(store.growth.workLog.jobs.map(\.isSelfEmployed) == [true])
        #expect(store.familyMembers.map(\.role) == [.parent])
    }

    @Test func buddyNeverPraisesBeingOverBudget() throws {
        let suite = "buddy.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: defaults, enableExternalSyncEffects: false, seedDefaultOwnerAccounts: false)
        let food = BudgetCategory(name: "Food", budgetLimit: 100, colorHex: "9CA3AF", iconName: "cart")
        let insurance = BudgetCategory(name: "Car Insurance", budgetLimit: 60, colorHex: "9CA3AF", iconName: "car")
        store.categories = [food, insurance]
        store.transactions = [AppTransaction(title: "Groceries", amount: 200, type: .expense, categoryId: food.id)]
        let report = FinanceIntelligenceService.audit(store: store)
        #expect(store.overallBudgetProgress == 1.25)
        #expect(report.headline.hasPrefix("Over"))
        #expect(report.healthScore < 75)
        #expect(!report.wins.contains { $0.contains("Insurance") || $0.contains("within budget") })
        #expect(report.watchOuts.contains { $0.hasPrefix("Food is") })
    }

    @Test func buddySummariesCannotInventAmounts() {
        let facts = "You've spent $1,200.50 of your $900.00 budget, with 3 days left."
        #expect(FinanceIntelligenceService.usesOnlyNumbers(in: facts, "You're over: $1200.50 out of $900.00."))
        #expect(!FinanceIntelligenceService.usesOnlyNumbers(in: facts, "You're $8,982.03 over."))
    }

    @Test func onlyOfficialIDsNeedAPIN() {
        #expect(VaultItemKind.allCases.filter(\.needsPIN) == [.driversLicense, .passport, .idCard])
    }

    @Test func onlyPassesAndTheHealthCardSkipFaceID() {
        #expect(VaultItemKind.allCases.filter(\.opensFreely) == [.membership, .healthCard, .giftCard, .ticket])
        #expect(!VaultItemKind.allCases.contains { $0.opensFreely && $0.needsPIN })
    }

    @Test func passingByDoesNotCountAsAVisit() {
        let arrived = Date(timeIntervalSince1970: 1_000_000)
        #expect(NearbyCardService.wasPassingBy(arrived: arrived, now: arrived.addingTimeInterval(60), stay: 240))
        #expect(!NearbyCardService.wasPassingBy(arrived: arrived, now: arrived.addingTimeInterval(300), stay: 240))
    }

    @Test func purchasesKeepAnOverdrawnBalance() {
        let debit = WalletCard(nickname: "Debit", issuer: "Bank", network: .interacDebit, last4: "0000", isCredit: false, creditLimit: 0, currentBalance: -90)
        var cards = [debit]
        let gas = AppTransaction(title: "Gas", amount: 20, type: .expense, categoryId: UUID(), cardId: debit.id)
        AppDataStore.applyCardBalanceDelta(for: gas, multiplier: 1, cards: &cards)
        #expect(cards[0].currentBalance == -110)
        AppDataStore.applyCardBalanceDelta(for: gas, multiplier: -1, cards: &cards)
        #expect(cards[0].currentBalance == -90)
    }
}
