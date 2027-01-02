import Foundation
import Testing
@testable import BudgetApp

@MainActor
struct PowerSuite2027Tests {
    private func makeDate(year: Int, month: Int, day: Int) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test func cashFlowRunwayProjectionModelsBillsPaydaysAndWhatIf() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let ref = makeDate(year: 2027, month: 3, day: 10)

        var paidRent = MonthlyBill(name: "Rent", amount: 1500, dayOfMonth: 12, group: "Housing")
        paidRent.isPaidThisMonth = true
        let unpaidInternet = MonthlyBill(name: "Fiber Internet", amount: 100, dayOfMonth: 14, group: "Utilities")
        let income = IncomeSource(name: "Salary", amount: 2000)

        let baseline = CashFlowRunwayEngine.simulate(
            startingCash: 500,
            monthlyBills: [paidRent, unpaidInternet],
            debts: [],
            incomeSources: [income],
            transactions: [],
            horizonDays: 30,
            dailySpendAdjustment: 0,
            referenceDate: ref,
            calendar: cal
        )

        #expect(baseline.points.count == 31)
        #expect(baseline.firstNegativeDate == nil)
        #expect(baseline.upcomingIncomeEventsCount == 2) // March 15 + April 1 paydays
        // Paid March 12 Rent skipped in March; April bills start after day 30 horizon
        #expect(baseline.endingBalance > 2000)

        let heavySpend = CashFlowRunwayEngine.simulate(
            startingCash: 500,
            monthlyBills: [paidRent, unpaidInternet],
            debts: [],
            incomeSources: [],
            transactions: [],
            horizonDays: 30,
            dailySpendAdjustment: 40,
            referenceDate: ref,
            calendar: cal
        )

        #expect(!heavySpend.isHealthy)
        #expect(heavySpend.firstNegativeDate != nil)
        #expect(heavySpend.endingBalance < baseline.endingBalance)
    }

    @Test func vaultPointsValuationCalculatesCashValuesAccurately() {
        var scene = VaultItem(kind: .membership, title: "Scene+")
        scene.issuer = "Cineplex"
        scene.secondaryValue = "4,500 pts"

        var aeroplan = VaultItem(kind: .membership, title: "Aeroplan")
        aeroplan.issuer = "Air Canada"
        aeroplan.secondaryValue = "10,000 pts"

        var gift = VaultItem(kind: .giftCard, title: "Tim Hortons")
        gift.secondaryValue = "$25.50"

        #expect(abs(VaultPointsValuation.estimatedCashValue(for: scene) - 45.0) < 0.01)
        #expect(abs(VaultPointsValuation.estimatedCashValue(for: aeroplan) - 180.0) < 0.01)
        #expect(abs(VaultPointsValuation.estimatedCashValue(for: gift) - 25.50) < 0.01)

        let summary = VaultPointsValuation.summarize([scene, aeroplan, gift])
        #expect(summary.totalPoints == 14_500)
        #expect(abs(summary.estimatedPointsCashValue - 225.0) < 0.01)
        #expect(abs(summary.giftCardBalanceValue - 25.50) < 0.01)
        #expect(abs(summary.combinedEstimatedValue - 250.50) < 0.01)

        let watchValue = VaultPointsValuation.estimatedCashValueFromWatchPayload(
            kindRaw: VaultItemKind.membership.rawValue,
            label: "Air Miles Cash",
            issuer: "BMO",
            secondaryValue: "950 pts"
        )
        #expect(abs(watchValue - 99.75) < 0.01)
    }

    @Test func budgetWrappedCalculatesStreaksMerchantsAndArchetype() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let ref = makeDate(year: 2027, month: 4, day: 10)
        let groceries = BudgetCategory(name: "Groceries", budgetLimit: 600, colorHex: "10B981", iconName: "cart.fill", isEssential: true)
        let card = WalletCard(nickname: "Cobalt Rewards", issuer: "Amex", last4: "9031", isCredit: true, creditLimit: 5000, currentBalance: 200, cashbackPercent: 5.0)

        let txs = [
            AppTransaction(title: "Paycheck", amount: 3000, type: .income, categoryId: groceries.id, date: makeDate(year: 2027, month: 4, day: 1)),
            AppTransaction(title: "Sobeys", amount: 120, type: .expense, categoryId: groceries.id, date: makeDate(year: 2027, month: 4, day: 2), paymentMethod: .card, cardId: card.id),
            AppTransaction(title: "Sobeys", amount: 80, type: .expense, categoryId: groceries.id, date: makeDate(year: 2027, month: 4, day: 10), paymentMethod: .card, cardId: card.id)
        ]

        let report = BudgetWrappedEngine.generate(
            period: .thisMonth,
            transactions: txs,
            categories: [groceries],
            cards: [card],
            vaultItems: [],
            referenceDate: ref,
            calendar: cal
        )

        #expect(report.transactionCount == 3)
        #expect(abs(report.totalIncome - 3000) < 0.01)
        #expect(abs(report.totalSpent - 200) < 0.01)
        #expect(abs(report.netSaved - 2800) < 0.01)
        #expect(report.topCategoryName == "Groceries")
        #expect(report.topMerchantName == "Sobeys")
        #expect(report.topMerchantVisits == 2)
        #expect(report.longestNoSpendStreak == 7) // Apr 3..9 inclusive
        #expect(abs(report.estimatedCashback - 10.0) < 0.01)
        #expect(report.personalityTitle == "Vault Builder")
    }

    @Test func workspaceModulesAndFocusPresetsIsolateTools() {
        let suiteName = "PowerSuite2027.Workspace.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(H2WorkspaceModules.isEnabled(.business, defaults: defaults))
        #expect(H2WorkspaceModules.isToolEnabled(.business, defaults: defaults))

        H2WorkspaceModules.setEnabled(false, for: .business, defaults: defaults)
        #expect(!H2WorkspaceModules.isEnabled(.business, defaults: defaults))
        #expect(!H2WorkspaceModules.isToolEnabled(.business, defaults: defaults))
        #expect(H2WorkspaceModules.isToolEnabled(.vault, defaults: defaults))

        H2WorkspaceModules.resetAll(defaults: defaults)
        #expect(H2WorkspaceModules.isToolEnabled(.business, defaults: defaults))

        H2WorkspaceModules.applyFocusPreset(.work, defaults: defaults)
        #expect(!H2WorkspaceModules.isToolEnabled(.travel, defaults: defaults))
        #expect(H2WorkspaceModules.isToolEnabled(.business, defaults: defaults))

        H2WorkspaceModules.applyFocusPreset(.minimal, defaults: defaults)
        #expect(H2WorkspaceModules.isToolEnabled(.vault, defaults: defaults))
        #expect(!H2WorkspaceModules.isToolEnabled(.business, defaults: defaults))
    }

    @Test func spotlightSearchMatchesEntitiesAndProtectsLockedNotes() {
        let unlockedNote = NoteEntry(title: "Grocery List", body: "Organic apples and Oat milk", folder: .personal)
        var lockedNote = NoteEntry(title: "Secret Note", body: "TopSecretVaultPhrase99", folder: .personal)
        lockedNote.isLocked = true

        var pass = VaultItem(kind: .membership, title: "Costco Executive")
        pass.issuer = "Costco Wholesale"
        pass.linkedPlaces = ["Costco"]

        let card = WalletCard(nickname: "Cobalt Rewards", issuer: "Amex", last4: "9031")

        let results = SpotlightSearchEngine.search(
            query: "Costco",
            tools: PowerTool.allCases,
            transactions: [],
            bills: [],
            debts: [],
            goals: [],
            cards: [card],
            vaultItems: [pass],
            subscriptions: [],
            plannerEntries: [],
            notes: [unlockedNote, lockedNote]
        )
        #expect(results.contains(where: { $0.kind == SpotlightResultKind.vaultPass && $0.title == "Costco Executive" }))

        let lockedBodyResults = SpotlightSearchEngine.search(
            query: "TopSecretVaultPhrase99",
            tools: PowerTool.allCases,
            transactions: [],
            bills: [],
            debts: [],
            goals: [],
            cards: [],
            vaultItems: [],
            subscriptions: [],
            plannerEntries: [],
            notes: [unlockedNote, lockedNote]
        )
        #expect(lockedBodyResults.isEmpty)

        let bodyResults = SpotlightSearchEngine.search(
            query: "Organic apples",
            tools: PowerTool.allCases,
            transactions: [],
            bills: [],
            debts: [],
            goals: [],
            cards: [],
            vaultItems: [],
            subscriptions: [],
            plannerEntries: [],
            notes: [unlockedNote, lockedNote]
        )
        #expect(bodyResults.contains(where: { $0.kind == SpotlightResultKind.note && $0.title == "Grocery List" }))
    }
}
