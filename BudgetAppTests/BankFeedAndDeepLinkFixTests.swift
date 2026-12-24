import Foundation
import Testing
@testable import BudgetApp

/// Regression tests for: no invented bank-feed data, Connect Bank form defaults, and deep-link amount parsing.
@MainActor
@Suite(.serialized)
struct BankFeedAndDeepLinkFixTests {

    // MARK: - Helpers

    private func makeStore() -> (store: AppDataStore, suiteName: String) {
        let suiteName = "ca.sheridancollege.BudgetApp.fixtests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let store = AppDataStore(
            database: BudgetDatabase(inMemory: true),
            defaults: defaults,
            enableExternalSyncEffects: false,
            seedDefaultOwnerAccounts: false
        )
        _ = store.createFreshAccount(
            displayName: "Test Owner",
            username: "fixtester",
            email: "fixtester@example.com",
            password: "TestPassword123",
            role: .owner,
            avatarEmoji: "🧪",
            currency: .cad,
            themeAccent: .royalPurple,
            includeStarterCategories: true
        )
        return (store, suiteName)
    }

    private func cleanup(_ suiteName: String) {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    private func makeBank(endpoint: String?) -> BankConnection {
        BankConnection(
            institutionName: "Scotiabank",
            accountNickname: "Chequing",
            accountType: .checking,
            accountMask: "1234",
            provider: .flinksCanada,
            currencyCode: "CAD",
            currentBalance: 0,
            endpointURLString: endpoint,
            lastSyncedAt: nil
        )
    }

    private func httpResponse(_ url: URL?, status: Int) -> URLResponse {
        HTTPURLResponse(url: url ?? URL(string: "https://bank.example")!, statusCode: status, httpVersion: nil, headerFields: nil)!
    }

    // MARK: - 1. Bank feed never invents transactions

    @Test func syncWithoutFeedURLAddsNothingAndExplains() async {
        let (store, suiteName) = makeStore()
        defer { cleanup(suiteName) }
        let bank = makeBank(endpoint: nil)
        store.addBankConnection(bank)
        let before = store.transactions.count

        var fetcherCalled = false
        let result = await store.syncBankConnectionNow(bank) { _ in
            fetcherCalled = true
            throw URLError(.badURL)
        }

        #expect(result.added == 0)
        #expect(result.message.contains("no feed URL"))
        #expect(result.message.contains("nothing was synced"))
        #expect(fetcherCalled == false)
        #expect(store.transactions.count == before)
        #expect(store.bankConnections.first?.lastSyncedAt == nil)
    }

    @Test func syncWithInvalidFeedURLAddsNothing() async {
        let (store, suiteName) = makeStore()
        defer { cleanup(suiteName) }
        let bank = makeBank(endpoint: "not a url")
        store.addBankConnection(bank)

        let result = await store.syncBankConnectionNow(bank) { _ in throw URLError(.badURL) }

        #expect(result.added == 0)
        #expect(result.message.contains("isn't a valid"))
        #expect(store.transactions.isEmpty)
    }

    @Test func syncWithHTTPErrorAddsNothing() async {
        let (store, suiteName) = makeStore()
        defer { cleanup(suiteName) }
        let bank = makeBank(endpoint: "https://bank.example/feed.json")
        store.addBankConnection(bank)

        let result = await store.syncBankConnectionNow(bank) { request in
            (Data("oops".utf8), self.httpResponse(request.url, status: 500))
        }

        #expect(result.added == 0)
        #expect(result.message.contains("HTTP 500"))
        #expect(store.transactions.isEmpty)
        #expect(store.bankConnections.first?.lastSyncedAt == nil)
    }

    @Test func syncWithNetworkFailureAddsNothing() async {
        let (store, suiteName) = makeStore()
        defer { cleanup(suiteName) }
        let bank = makeBank(endpoint: "https://bank.example/feed.json")
        store.addBankConnection(bank)

        let result = await store.syncBankConnectionNow(bank) { _ in throw URLError(.notConnectedToInternet) }

        #expect(result.added == 0)
        #expect(result.message.contains("Couldn't reach"))
        #expect(store.transactions.isEmpty)
    }

    @Test func syncWithUnreadableResponseAddsNothing() async {
        let (store, suiteName) = makeStore()
        defer { cleanup(suiteName) }
        let bank = makeBank(endpoint: "https://bank.example/feed.json")
        store.addBankConnection(bank)

        let result = await store.syncBankConnectionNow(bank) { request in
            (Data("<html>login</html>".utf8), self.httpResponse(request.url, status: 200))
        }

        #expect(result.added == 0)
        #expect(result.message.contains("recognised JSON"))
        #expect(store.transactions.isEmpty)
    }

    @Test func syncWithRealFeedStillImportsExactlyWhatWasReturned() async {
        let (store, suiteName) = makeStore()
        defer { cleanup(suiteName) }
        let bank = makeBank(endpoint: "https://bank.example/feed.json")
        store.addBankConnection(bank)
        let json = """
        {"balance": 812.40, "transactions": [
          {"id": "T-1", "merchant": "Tim Hortons", "amount": -4.25, "type": "debit", "date": "2026-12-20"},
          {"id": "T-2", "merchant": "Payroll", "amount": 1500.00, "type": "credit", "date": "2026-12-19"}
        ]}
        """

        let result = await store.syncBankConnectionNow(bank) { request in
            (Data(json.utf8), self.httpResponse(request.url, status: 200))
        }

        #expect(result.added == 2)
        #expect(Set(store.transactions.map(\.title)) == ["Tim Hortons", "Payroll"])
        #expect(store.bankConnections.first?.currentBalance == 812.40)
    }

    // MARK: - 2. Connect Bank form

    @Test func connectBankFormStartsBlankWithFeedPullOff() {
        #expect(ConnectBankSheet.FormDefaults.accountMask.isEmpty)
        #expect(ConnectBankSheet.FormDefaults.currentBalance.isEmpty)
        #expect(ConnectBankSheet.FormDefaults.pullFeedImmediately == false)
    }

    @Test func immediateFeedPullRequiresAValidFeedURL() {
        #expect(ConnectBankSheet.shouldPullFeedImmediately(requested: true, endpointURLString: "") == false)
        #expect(ConnectBankSheet.shouldPullFeedImmediately(requested: true, endpointURLString: "   ") == false)
        #expect(ConnectBankSheet.shouldPullFeedImmediately(requested: true, endpointURLString: "not a url") == false)
        #expect(ConnectBankSheet.shouldPullFeedImmediately(requested: true, endpointURLString: "ftp://bank.example/tx") == false)
        #expect(ConnectBankSheet.shouldPullFeedImmediately(requested: false, endpointURLString: "https://bank.example/tx.json") == false)
        #expect(ConnectBankSheet.shouldPullFeedImmediately(requested: true, endpointURLString: "https://bank.example/tx.json") == true)
        #expect(ConnectBankSheet.shouldPullFeedImmediately(requested: true, endpointURLString: " http://192.168.1.5:8080/feed ") == true)
    }

    // MARK: - 4. Deep-link amounts

    @Test(arguments: [
        ("12.50", 12.50),
        ("$12.50", 12.50),
        ("CA$1,234.50", 1234.50),
        ("CA$ 1,234.50", 1234.50),
        ("1,234", 1234.0),
        ("12,50", 12.50),
        ("1.234,50", 1234.50),
        ("﷼ 3.250", 3.25),
        ("USD 7", 7.0)
    ])
    func parsesRealWorldAmounts(raw: String, expected: Double) throws {
        let value = try #require(AppDataStore.parseIncomingAmount(raw))
        #expect(abs(value - expected) < 0.0001)
    }

    @Test(arguments: [nil, "", "0", "0.00", "$0", "[ShortcutInput.Amount]", "AMOUNT", "abc"] as [String?])
    func rejectsMissingOrZeroAmounts(raw: String?) {
        #expect(AppDataStore.parseIncomingAmount(raw) == nil)
    }

    @Test func deepLinkAcceptsFormattedAmounts() throws {
        let (store, suiteName) = makeStore()
        defer { cleanup(suiteName) }

        store.handleIncomingURL(try #require(URL(string: "budgetapp://add?amount=%2412.50&title=Coffee")))
        #expect(store.pendingIncomingTransaction?.amount == 12.50)
        store.pendingIncomingTransaction = nil

        store.handleIncomingURL(try #require(URL(string: "budgetapp://add?amount=CA%241%2C234.50&title=Laptop")))
        #expect(store.pendingIncomingTransaction?.amount == 1234.50)
        #expect(store.pendingIncomingTransaction?.title == "Laptop")
        #expect(store.deepLinkErrorMessage == nil)
    }

    @Test(arguments: [
        "budgetapp://add?title=Coffee",
        "budgetapp://add?amount=&title=Coffee",
        "budgetapp://add?amount=0&title=Coffee",
        "budgetapp://add?amount=%5BShortcutInput.Amount%5D&title=Coffee"
    ])
    func deepLinkWithoutRealAmountStagesNothing(link: String) throws {
        let (store, suiteName) = makeStore()
        defer { cleanup(suiteName) }
        let before = store.transactions.count

        store.handleIncomingURL(try #require(URL(string: link)))

        #expect(store.pendingIncomingTransaction == nil)
        #expect(store.deepLinkErrorMessage != nil)
        #expect(store.transactions.count == before)
    }
}
