import Foundation
import Testing
@testable import BudgetApp

@MainActor
struct HalalFinanceTests {
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .gmt; return c }
    private func day(_ text: String) -> Date { try! Date(text + "T12:00:00Z", strategy: .iso8601) }
    private func transaction(_ title: String, _ amount: Double = 10, _ type: TransactionType = .expense, _ date: String = "2026-06-01") -> AppTransaction {
        AppTransaction(title: title, amount: amount, type: type, categoryId: UUID(), date: day(date))
    }

    // MARK: Accounts

    @Test func bothIRAsShareOneLimit() throws {
        let accounts = [
            InvestmentAccount(kind: .ira, name: "", contributed: 3000, contributionYear: 2027),
            InvestmentAccount(kind: .rothIRA, name: "", contributed: 5000, contributionYear: 2027),
            InvestmentAccount(kind: .k401, name: "", contributed: 9999, contributionYear: 2026),
        ]
        let status = ContributionLimits.status(accounts, year: 2027, currencyCode: "USD")
        let ira = try #require(status.first { $0.group == .ira })
        #expect(ira.limit == 7500 && ira.over == 500 && ira.left == 0)
        // Last year's contributions don't use this year's room.
        let work = try #require(status.first { $0.group == .k401 })
        #expect(work.contributed == 0 && work.left == 25_500)
    }

    @Test func ownLimitReplacesTheGeneralOne() {
        let tfsa = InvestmentAccount(kind: .tfsa, name: "", contributed: 9000, contributionYear: 2027, ownLimit: 20_000)
        #expect(ContributionLimits.status([tfsa], year: 2027, currencyCode: "CAD").first?.left == 11_000)
        // The limits are dollar amounts, so they mean nothing in another currency or an unknown year.
        #expect(ContributionLimits.status([tfsa], year: 2027, currencyCode: "OMR").isEmpty)
        let unknown = InvestmentAccount(kind: .tfsa, name: "", contributionYear: 2040)
        #expect(ContributionLimits.status([unknown], year: 2040, currencyCode: "CAD").isEmpty)
    }

    @Test func offersAccountsForTheCurrency() {
        #expect(InvestmentAccountKind.available(currencyCode: "CAD") == [.tfsa, .fhsa, .rrsp, .resp, .other])
        #expect(InvestmentAccountKind.available(currencyCode: "USD") == [.k401, .roth401k, .ira, .rothIRA, .other])
        #expect(InvestmentAccountKind.available(currencyCode: "OMR").count == InvestmentAccountKind.allCases.count)
    }

    // MARK: Gold, zakat & screens

    @Test func goldIsValuedByPureWeight() {
        let plan = GrowthPlan(gold: [GoldHolding(name: "", grams: 10), GoldHolding(name: "", grams: 24, karat: 18)], goldPricePerGram: 100)
        #expect(plan.goldValue == 2800)
    }

    @Test func zakatStartsAtNisab() throws {
        #expect(HalalMath.zakat(assets: 50_000, debtsDueNow: 0, goldPricePerGram: 0) == nil)
        let due = try #require(HalalMath.zakat(assets: 12_000, debtsDueNow: 2000, goldPricePerGram: 100))
        #expect(due.nisab == 8500 && due.due == 250)
        let below = try #require(HalalMath.zakat(assets: 8499, debtsDueNow: 0, goldPricePerGram: 100))
        #expect(!below.isDue)
    }

    @Test func screensStocksAndPurifies() throws {
        let good = try #require(HalalMath.screen(marketValue: 1000, debt: 299, interestDeposits: 100, revenue: 500, impureIncome: 20))
        #expect(good.passes)
        let bad = try #require(HalalMath.screen(marketValue: 1000, debt: 300, interestDeposits: 0, revenue: 500, impureIncome: 0))
        #expect(!bad.passes && !bad.debtPasses && bad.incomePasses)
        #expect(HalalMath.screen(marketValue: 0, debt: 0, interestDeposits: 0, revenue: 1, impureIncome: 0) == nil)
        #expect(HalalMath.purification(dividends: 250, impurePercent: 3.2) == 8)
    }

    @Test func projectsGrowth() {
        let flat = HalalMath.projection(start: 1000, monthly: 100, years: 2, yearlyGrowthPercent: 0)
        #expect(flat.total == 3400 && flat.paidIn == 3400)
        let growing = HalalMath.projection(start: 1000, monthly: 0, years: 2, yearlyGrowthPercent: 5)
        #expect(abs(growing.total - 1102.5) < 0.001)
    }

    @Test(arguments: [("1,250.50", 1250.5), ("12,5", 12.5), ("1,250", 1250), ("١٢٫٥", 12.5), ("$ 40", 40), ("-5.00", -5), ("1,234,567", 1_234_567)])
    func readsAmounts(text: String, expected: Double) { #expect(HalalMath.amount(text) == expected) }

    @Test func emptyAmountsAreNothing() {
        #expect(HalalMath.amount("") == nil && HalalMath.amount("abc") == nil)
        #expect(12.5.plainNumber == "12.5" && 100.0.plainNumber == "100" && 0.0.plainNumber == "0")
    }

    // MARK: Interest coach

    @Test func findsTheNextDueDate() {
        func next(_ dueDay: Int, _ today: String) -> String {
            InterestCoach.nextDue(day: dueDay, from: calendar.startOfDay(for: day(today)), calendar: calendar).formatted(.iso8601.year().month().day())
        }
        #expect(next(15, "2026-12-15") == "2026-12-15")
        #expect(next(15, "2026-12-16") == "2027-01-15")
        #expect(next(31, "2027-02-01") == "2027-02-28")
        #expect(next(31, "2027-01-31") == "2027-01-31")
        for dueDay in 1...31 { #expect((1...28).contains(InterestCoach.reminderDay(dueDay: dueDay))) }
        #expect(InterestCoach.reminderDay(dueDay: 15) == 12 && InterestCoach.reminderDay(dueDay: 1) == 26)
    }

    @Test func putsTheMostUrgentCardFirst() throws {
        let cards = [
            WalletCard(nickname: "Later", issuer: "", currentBalance: 100, dueDayOfMonth: 20),
            WalletCard(nickname: "Clear", issuer: "", currentBalance: 0, dueDayOfMonth: 11),
            WalletCard(nickname: "Soon", issuer: "", currentBalance: 1000, apr: 20, dueDayOfMonth: 12),
            WalletCard(nickname: "Debit", issuer: "", isCredit: false, currentBalance: 500),
        ]
        let plans = InterestCoach.cards(cards, now: day("2026-12-10"), calendar: calendar)
        #expect(plans.map(\.name) == ["Soon", "Later", "Clear"])
        #expect(plans[0].daysLeft == 2 && plans[0].isUrgent && plans[0].costIfUnpaid == 16.44)
        #expect(!plans[2].isUrgent && plans[2].costIfUnpaid == 0)
    }

    @Test func putsTheHighestRateFirst() {
        let plans = InterestCoach.debts([
            DebtItem(name: "Family", monthlyPayment: 50, totalBalance: 900, interestRateAPR: 0),
            DebtItem(name: "Line of credit", monthlyPayment: 20, totalBalance: 6000, interestRateAPR: 12),
            DebtItem(name: "Car", monthlyPayment: 300, totalBalance: 9000, interestRateAPR: 7),
            DebtItem(name: "Finished", monthlyPayment: 10, totalBalance: 0, interestRateAPR: 30),
        ])
        #expect(plans.map(\.name) == ["Line of credit", "Car", "Family"])
        #expect(plans[0].costPerMonth == 60 && plans[0].isGrowing)
        #expect(!plans[1].isGrowing && !plans[2].isGrowing && plans[2].costPerMonth == 0)
    }

    @Test(arguments: [("Interest charge", true), ("INT CHG VISA", true), ("Savings interest", true), ("فائدة بنكية", true),
                      ("Pinterest ads", false), ("Interest-free loan payment", false), ("Interesting Books", false), ("Lunch", false)])
    func recognisesInterest(title: String, expected: Bool) { #expect(InterestCoach.isInterest(transaction(title)) == expected) }

    @Test func countsInterestAndInterestFreeDays() {
        let all = [transaction("Interest charge", 12.5), transaction("Interest charge", 5, .expense, "2025-06-01"),
                   transaction("Interest", 3, .income), transaction("Lunch", 9, .expense, "2026-06-20")]
        #expect(InterestCoach.interest(.expense, in: all, year: 2026, calendar: calendar) == 12.5)
        #expect(InterestCoach.interest(.income, in: all, year: 2026, calendar: calendar) == 3)
        #expect(InterestCoach.interestFreeDays(all, now: day("2026-07-01"), calendar: calendar) == 30)
        #expect(InterestCoach.interestFreeDays([], now: day("2026-07-01"), calendar: calendar) == nil)
    }

    // MARK: Saving

    private let sample = GrowthPlan(
        accounts: [InvestmentAccount(kind: .tfsa, name: "Main", balance: 1000, contributed: 500, contributionYear: 2026, ownLimit: 7000)],
        gold: [GoldHolding(name: "Bar", grams: 10)], goldPricePerGram: 100, interestGivenAway: [2026: 3]
    )

    @Test func isSavedCountedAndBackedUp() throws {
        let suite = "ca.sheridancollege.BudgetApp.growth.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        let database = BudgetDatabase(inMemory: true)
        let store = AppDataStore(database: database, defaults: defaults, enableExternalSyncEffects: false)
        let id = store.createFreshAccount(displayName: "Layla", username: "layla", email: "", password: "", role: .personal, avatarEmoji: "💜", currency: .cad, themeAccent: .royalPurple).id
        store.growth = sample
        #expect(store.totalAssets == 2000)
        #expect(database.fetchBundle(for: id)?.growth == sample)

        let backup = try #require(store.exportBackupJSON())
        store.growth = GrowthPlan()
        #expect(store.importBackupJSON(from: backup))
        #expect(store.growth == sample)

        // An older version of the app on another device leaves these out, which must not erase them.
        var older = try #require(store.currentBundleSnapshot())
        older.growth = GrowthPlan()
        older.updatedAt = Date().addingTimeInterval(60)
        store.mergeRemoteSyncPacket(H2CrossDeviceSyncPacket(profiles: store.profiles, bundles: [older], activeAccountId: id, lastSyncedAt: Date(), sourceDeviceName: "iPad"))
        #expect(store.growth == sample)
        #expect(database.fetchBundle(for: id)?.growth == sample)
    }

    @Test func opensBudgetsSavedBeforeThisFeature() throws {
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(AccountLedgerBundle(accountId: UUID(), growth: sample))) as? [String: Any])
        json["growth"] = nil
        let old = try JSONDecoder().decode(AccountLedgerBundle.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.growth.isEmpty)
    }

    @Test func convertsMoneyButNotWeight() {
        let converted = sample.converted { $0 * 2 }
        #expect(converted.total == 4000 && converted.gold == sample.gold)
        #expect(converted.accounts[0].ownLimit == 14_000 && converted.interestGivenAway[2026] == 6)
    }

    @Test func accountTypesHaveArabicExplanations() {
        for kind in InvestmentAccountKind.allCases { #expect(H2L10n.t(kind.explanation, language: .arabic) != kind.explanation, "\(kind)") }
        for section in WealthSection.allCases { #expect(H2L10n.t(section.title, language: .arabic) != section.title) }
    }
}
