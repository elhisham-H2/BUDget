import Foundation
import Testing
@testable import BudgetApp

@MainActor
struct CloudMigrationTests {
    private let toronto = TimeZone(identifier: "America/Toronto")!
    private let now = try! Date("2026-03-10T15:00:00Z", strategy: .iso8601)

    private func date(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

    private func plan(_ ledger: AccountLedgerBundle, currency: SupportedCurrency? = nil, startDay: Int = 25) -> CloudMigration.Plan {
        var profile = UserAccountProfile(username: "sample", displayName: "Sample Person", currency: currency ?? .cad)
        profile.email = "sample@example.com"
        profile.passwordHash = "SECRET-HASH"
        profile.salt = "SECRET-SALT"
        profile.twoFactorSecret = "SECRET-TOTP"
        profile.recoveryCodeHashes = ["SECRET-CODE"]
        profile.cycleStartDay = startDay
        return CloudMigration.plan(profile: profile, ledger: ledger, language: .english, timeZone: toronto, uploadedAt: now)
    }

    private var sample: AccountLedgerBundle {
        let food = BudgetCategory(name: "Food", budgetLimit: 500, colorHex: "#10b981", iconName: "fork.knife", isEssential: true)
        let visa = WalletCard(nickname: "Everyday", issuer: "Sample Bank", last4: "4242", currentBalance: 250.75)
        let debit = WalletCard(nickname: "Chequing", issuer: "Sample Bank", network: .interacDebit, last4: "0000", isCredit: false, currentBalance: 1000)
        return AccountLedgerBundle(
            accountId: UUID(),
            categories: [food],
            transactions: [
                AppTransaction(title: "Lunch", amount: 18.45, type: .expense, categoryId: food.id, date: date("2026-03-01T03:00:00Z"),
                               locationName: "SECRET-PLACE", latitude: 43.1, longitude: -79.1, cardId: visa.id),
                AppTransaction(title: "Pay", amount: 2000, type: .income, categoryId: UUID(), date: date("2026-03-20T12:00:00Z"), cardId: debit.id,
                               sourceChannel: .bankFeed, statementDescriptor: "SECRET-DESCRIPTOR", bankReferenceId: "SECRET-1234-1", runningAccountBalance: 9),
            ],
            monthlyBills: [
                MonthlyBill(name: "Rent", amount: 1450, dayOfMonth: 1, group: "Shelter", isPaidThisMonth: true),
                MonthlyBill(name: "Phone", amount: 50, dayOfMonth: 20, reimbursement: 20, group: "Phone plan"),
            ],
            incomeSources: [IncomeSource(name: "Job", amount: 2000)],
            debts: [DebtItem(name: "Loan", monthlyPayment: 100, totalBalance: 1200, interestRateAPR: 20.99)],
            savingsGoals: [SavingsGoal(name: "Trip", targetAmount: 1000, currentAmount: 400, deadline: date("2026-07-02T03:00:00Z"))],
            cards: [visa, debit],
            bankConnections: [],
            manualAssetsBalance: 50,
            growth: tools
        )
    }

    /// One of everything the tools save.
    private var tools: GrowthPlan {
        var growth = GrowthPlan()
        let job = WorkJob(name: "Courier", isSelfEmployed: true, hourlyRate: 20)
        growth.workLog.jobs = [job]
        growth.workLog.pay = [PayEntry(jobID: job.id, date: date("2026-03-05T17:00:00Z"), hours: 4.5, earned: 90, takenOff: 100, kilometres: 61.25)]
        growth.workLog.costs = [TaxCost(kind: .donation, date: date("2026-03-05T17:00:00Z"), amount: 25, isOfficial: true, isZakat: true)]
        growth.freeTrials = [FreeTrial(name: "Music", ends: date("2026-04-01T17:00:00Z"), price: 11.99)]
        growth.keptReceipts = [KeptReceipt(store: "Shoe shop", date: date("2026-03-05T17:00:00Z"), amount: 80, returnBy: date("2026-04-04T17:00:00Z"), hasPhoto: true)]
        growth.carLog.fills = [FillUp(date: date("2026-03-05T17:00:00Z"), litres: 41.237, total: 60, odometer: 120_500)]
        growth.carLog.services = [CarService(name: "Oil change", lastDate: date("2026-03-05T17:00:00Z"), everyMonths: 6)]
        growth.plannedHangouts = [Hangout(title: "Dinner", date: date("2026-03-20T23:30:00Z"), latitude: 43.5512, longitude: -79.7049, friendIds: [UUID()])]
        return growth
    }

    @Test func convertsTheTools() throws {
        let result = plan(sample)
        func fields(_ kind: CloudKind) throws -> [String: CloudValue] { try #require(result.records[kind]?.first).fields }
        let pay = try fields(.payEntries)
        #expect(pay["jobId"] == .string(try #require(result.records[.jobs]?.first).id))
        #expect(pay["minutes"] == .int(270) && pay["metres"] == .int(61_250))
        #expect(pay["takenOffMinor"] == .int(9_000))
        #expect(try fields(.taxCosts)["isOfficial"] == .bool(true))
        #expect(try fields(.fillUps)["millilitres"] == .int(41_237))
        let hangout = try fields(.hangouts)
        #expect(hangout["localDate"] == .string("2026-03-20") && hangout["localTime"] == .string("19:30"))
        #expect(hangout["latE2"] == .int(4355) && hangout["lonE2"] == .int(-7970))
        // Whether a gift was zakat stays on the phone.
        #expect(!"\(result)".lowercased().contains("zakat"))
    }

    /// The security rules reject a document with a missing or extra field.
    @Test func everyDocumentHasExactlyTheFieldsInTheSpec() throws {
        let expected: [CloudKind: Set<String>] = [
            .categories: ["name", "limitMinor", "color", "icon", "isEssential"],
            .transactions: ["title", "amountMinor", "type", "localDate", "occurredAt", "categoryId", "cardId", "toCardId", "paymentMethod", "source", "importRef", "notes"],
            .bills: ["name", "amountMinor", "reimbursementMinor", "dueDay", "group", "lastPaidCycle"],
            .incomeSources: ["name", "amountMinor", "notes"],
            .debts: ["name", "balanceMinor", "paymentMinor", "aprBps", "lastPaidCycle"],
            .savingsGoals: ["name", "targetMinor", "currentMinor", "color", "icon", "deadline", "notes"],
            .cards: ["nickname", "issuer", "network", "last4", "isCredit", "anchorBalanceMinor", "anchorAt", "limitMinor", "aprBps", "cashbackBps", "dueDay"],
            .jobs: ["name", "isSelfEmployed", "hourlyRateMinor"],
            .payEntries: ["jobId", "localDate", "minutes", "earnedMinor", "takenOffMinor", "metres", "notes"],
            .taxCosts: ["kind", "localDate", "amountMinor", "workBps", "paidBackMinor", "isOfficial", "notes"],
            .freeTrials: ["name", "endsOn", "priceMinor"],
            .receipts: ["store", "item", "localDate", "amountMinor", "returnBy", "warrantyUntil", "taxKind"],
            .fillUps: ["localDate", "millilitres", "totalMinor", "odometerMetres", "isFull", "missedOne"],
            .carServices: ["name", "lastDate", "lastOdometerMetres", "everyMonths", "everyMetres", "costMinor"],
            .hangouts: ["title", "emoji", "localDate", "localTime", "place", "latE2", "lonE2", "budgetMinor", "notes"],
        ]
        let result = plan(sample)
        #expect(result.recordCount == 18)
        // More tax than pay is fitted to the pay.
        #expect(result.issues.map(\.problem) == [.adjusted(field: "tax taken off")])
        for kind in CloudKind.allCases {
            let records = try #require(result.records[kind])
            #expect(!records.isEmpty, "\(kind)")
            for record in records {
                #expect(Set(record.fields.keys) == expected[kind], "\(kind)")
                #expect(record.id == record.id.lowercased() && UUID(uuidString: record.id) != nil)
            }
        }
        #expect(Set(result.profile.keys) == ["displayName", "currency", "currencyExponent", "cycleStartDay", "timeZone", "language", "manualAssetsMinor"])
    }

    @Test func convertsValues() throws {
        let result = plan(sample)
        let transactions = try #require(result.records[.transactions])
        #expect(transactions[0].fields["amountMinor"] == .int(1845))
        #expect(transactions[0].fields["localDate"] == .string("2026-02-28"))
        #expect(transactions[0].fields["categoryId"] == .string(result.records[.categories]![0].id))
        #expect(transactions[1].fields["categoryId"] == .null)
        #expect(transactions[1].fields["source"] == .string("import"))

        #expect(result.records[.categories]![0].fields["color"] == .string("10B981"))
        let bills = try #require(result.records[.bills])
        #expect(bills[0].fields["lastPaidCycle"] == .string("2026-02-25"))
        #expect(bills[1].fields["lastPaidCycle"] == .null)
        #expect(bills[1].fields["group"] == .string("other"))
        #expect(result.records[.debts]![0].fields["aprBps"] == .int(2099))
        #expect(result.records[.savingsGoals]![0].fields["deadline"] == .string("2026-07-01"))
        let cards = try #require(result.records[.cards])
        #expect(cards[0].fields["last4"] == .string("4242"))
        #expect(cards[1].fields["last4"] == .null)
        #expect(cards[1].fields["network"] == .string("interac"))
        #expect(result.profile["manualAssetsMinor"] == .int(5000))
    }

    @Test func neverIncludesSecretsLocationsOrBankReferences() {
        let result = plan(sample)
        #expect(!"\(result)".contains("SECRET"))
        #expect(!"\(result)".contains("sample@example.com"))
    }

    @Test func uploadingTwiceWritesTheSameDocuments() {
        let ledger = sample
        #expect(plan(ledger).records == plan(ledger).records)
    }

    /// Balances must look the same after the move, including with a future-dated transaction.
    @Test func cardBalancesDoNotChange() throws {
        let result = plan(sample)
        let transactions = try #require(result.records[.transactions]).map { record -> CloudBudget.Transaction in
            guard case .int(let amount) = record.fields["amountMinor"], case .string(let type) = record.fields["type"],
                  case .string(let day) = record.fields["localDate"], case .timestamp(let time) = record.fields["occurredAt"],
                  case .string(let card) = record.fields["cardId"] else { throw CocoaError(.coderInvalidValue) }
            return .init(id: record.id, type: try #require(.init(rawValue: type)), amountMinor: amount,
                         localDate: try #require(.init(day)), occurredAt: time, cardId: card)
        }
        let balances = try #require(result.records[.cards]).map { record -> Int in
            guard case .int(let balance) = record.fields["anchorBalanceMinor"], case .timestamp(let time) = record.fields["anchorAt"],
                  case .bool(let isCredit) = record.fields["isCredit"] else { throw CocoaError(.coderInvalidValue) }
            let card = CloudBudget.Card(id: record.id, isCredit: isCredit, anchorBalanceMinor: balance, anchorAt: time, cashbackBps: 0)
            return CloudBudget.balance(of: card, transactions: transactions)
        }
        #expect(balances == [25_075, 100_000])
        // It still belongs to the cycle of its own date.
        #expect(transactions[1].localDate.description == "2026-03-20")
    }

    @Test func roundsMoneyExactly() {
        #expect(CloudMigration.minorUnits(1.005, exponent: 2) == 101)
        #expect(CloudMigration.minorUnits(0.1 + 0.2, exponent: 2) == 30)
        #expect(CloudMigration.minorUnits(18.4505, exponent: 3) == 18_451)
        #expect(CloudMigration.minorUnits(-0.005, exponent: 2) == 0)
        #expect(CloudMigration.minorUnits(-12.34, exponent: 2) == -1234)
        #expect(CloudMigration.minorUnits(1500.5, exponent: 0) == 1501)
        #expect(CloudMigration.minorUnits(90_000_000_000, exponent: 2) == 9_000_000_000_000)
        #expect(CloudMigration.minorUnits(90_000_000_000.01, exponent: 2) == nil)
        for bad in [Double.nan, .infinity, 1e300] { #expect(CloudMigration.minorUnits(bad, exponent: 2) == nil) }
    }

    @Test func usesThreeDecimalsForOMR() {
        let ledger = AccountLedgerBundle(accountId: UUID(), incomeSources: [IncomeSource(name: "Job", amount: 450.125)])
        let result = plan(ledger, currency: .omr)
        #expect(result.profile["currencyExponent"] == .int(3))
        #expect(result.records[.incomeSources]![0].fields["amountMinor"] == .int(450_125))
    }

    @Test func reportsWhatItSkipsOrChanges() throws {
        let lost = WalletCard(nickname: "Broken", issuer: "Sample Bank", currentBalance: .nan)
        let twin = AppTransaction(title: "Twin", amount: 5, type: .expense, categoryId: UUID())
        let ledger = AccountLedgerBundle(
            accountId: UUID(),
            transactions: [
                AppTransaction(title: "Zero", amount: 0, type: .expense, categoryId: UUID()),
                AppTransaction(title: String(repeating: "👨‍👩‍👧", count: 40), amount: 5, type: .expense, categoryId: UUID(), cardId: lost.id),
                twin, twin,
            ],
            monthlyBills: [MonthlyBill(name: " ", amount: 10, dayOfMonth: 40, reimbursement: 15)],
            debts: [DebtItem(name: "Overpaid", monthlyPayment: 0, totalBalance: -5)],
            cards: [lost]
        )
        let result = plan(ledger)
        #expect(result.skippedCount == 4)
        #expect(result.recordCount == 3)

        let long = try #require(result.records[.transactions]?.first)
        // Each family emoji is 8 UTF-16 units, so 15 fit in 120.
        #expect(long.fields["title"] == .string(String(repeating: "👨‍👩‍👧", count: 15)))
        #expect(long.fields["cardId"] == .null)

        let bill = try #require(result.records[.bills]?.first)
        #expect(bill.fields["name"] == .string("Untitled"))
        #expect(bill.fields["dueDay"] == .int(31))
        #expect(bill.fields["reimbursementMinor"] == .int(1000))
        let changes = result.issues.filter { $0.kind == .bills }.map(\.problem)
        #expect(changes == [.adjusted(field: "reimbursement"), .adjusted(field: "name"), .adjusted(field: "due day")])
    }
}
