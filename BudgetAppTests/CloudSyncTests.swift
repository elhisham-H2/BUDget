import FirebaseFirestore
import Foundation
import Testing
@testable import BudgetApp

/// The comparison on its own, with no server.
@MainActor
struct CloudSyncTests {
    private let now = try! Date("2026-03-10T15:00:00Z", strategy: .iso8601)
    private let food = BudgetCategory(name: "Food", budgetLimit: 500, colorHex: "10B981", iconName: "fork.knife")
    private let visa = WalletCard(nickname: "Everyday", issuer: "Sample Bank", last4: "4242", currentBalance: 100)

    private var profile: UserAccountProfile {
        UserAccountProfile(username: "layla", displayName: "Layla Noor", currency: .cad, cycleStartDay: 1)
    }

    private func ledger() -> AccountLedgerBundle {
        AccountLedgerBundle(
            accountId: UUID(), categories: [food],
            transactions: [AppTransaction(title: "Lunch", amount: 20, type: .expense, categoryId: food.id, date: now.addingTimeInterval(-86_400),
                                          locationName: "Only here", cardId: visa.id, sourceChannel: .receiptOCR)],
            monthlyBills: [MonthlyBill(name: "Rent", amount: 1450, dayOfMonth: 1, isPaidThisMonth: true)],
            cards: [visa]
        )
    }

    /// Two sides that already match, as after a first upload.
    private func synced(_ ledger: AccountLedgerBundle) -> (CloudSync.Outcome, CloudSync.Snapshot) {
        let plan = CloudMigration.plan(profile: profile, ledger: ledger, language: .english, timeZone: .gmt, uploadedAt: now)
        let records = plan.records.mapValues { Dictionary(uniqueKeysWithValues: $0.map { ($0.id, CloudDocument(fields: $0.fields)) }) }
        let snapshot = CloudSync.Snapshot(profile: plan.profile, records: records)
        return (run(ledger, CloudSync.Memory(), snapshot), snapshot)
    }

    private func run(_ ledger: AccountLedgerBundle, _ memory: CloudSync.Memory, _ snapshot: CloudSync.Snapshot,
                     edited: Set<UUID> = [], deletion: CloudSync.LargeDeletion = .ask, at time: Date? = nil) -> CloudSync.Outcome {
        CloudSync.reconcile(profile: profile, ledger: ledger, memory: memory, snapshot: snapshot,
                            editedBalances: edited, largeDeletion: deletion, now: time ?? now.addingTimeInterval(60))
    }

    @Test func matchingSidesSendNothing() {
        let start = ledger()
        let (first, snapshot) = synced(start)
        #expect(first.changes.isEmpty)
        #expect(first.ledger.transactions == start.transactions)
        #expect(first.ledger.cards == start.cards)
        #expect(first.ledger.monthlyBills == start.monthlyBills)
        let again = run(first.ledger, first.memory, snapshot)
        #expect(again.changes.isEmpty && again.memory == first.memory)
    }

    @Test func sendsOnlyTheEditedField() throws {
        let (first, snapshot) = synced(ledger())
        var edited = first.ledger
        edited.transactions[0].title = "Dinner"
        let id = CloudMigration.cloudID(edited.transactions[0].id)
        let result = run(edited, first.memory, snapshot)
        #expect(result.changes == [.update(.transactions, id, ["title": .string("Dinner")])])
        #expect(result.ledger.transactions[0].title == "Dinner")
    }

    @Test func appliesACloudEditAndKeepsWhatIsOnlyHere() throws {
        let (first, start) = synced(ledger())
        let id = CloudMigration.cloudID(first.ledger.transactions[0].id)
        var snapshot = start
        snapshot.records[.transactions]![id]!.fields["amountMinor"] = .int(3050)
        var edited = first.ledger
        edited.transactions[0].title = "Dinner"
        let result = run(edited, first.memory, snapshot)
        // Different fields of one record, edited in two places at once.
        #expect(result.changes == [.update(.transactions, id, ["title": .string("Dinner")])])
        let transaction = result.ledger.transactions[0]
        #expect(transaction.amount == 30.5 && transaction.title == "Dinner")
        #expect(transaction.locationName == "Only here" && transaction.sourceChannel == .receiptOCR)
    }

    @Test func toolsSyncBothWaysAndKeepWhatIsOnlyHere() throws {
        var start = ledger()
        let friend = UUID()
        start.growth.plannedHangouts = [Hangout(title: "Dinner", date: now, latitude: 43.5512, longitude: -79.7049, friendIds: [friend])]
        start.growth.workLog.costs = [TaxCost(kind: .donation, date: now, amount: 25, isZakat: true)]
        start.growth.gold = [GoldHolding(name: "Ring", grams: 5, karat: 21)]
        let (first, before) = synced(start)
        #expect(first.changes.isEmpty && first.ledger.growth == start.growth)

        var snapshot = before
        let plan = CloudMigration.cloudID(start.growth.plannedHangouts[0].id), gift = CloudMigration.cloudID(start.growth.workLog.costs[0].id)
        snapshot.records[.hangouts]![plan]!.fields["localTime"] = .string("18:45")
        snapshot.records[.taxCosts]![gift]!.fields["amountMinor"] = .int(4_000)
        let job = UUID()
        snapshot.records[.jobs] = [CloudMigration.cloudID(job): CloudDocument(fields: ["name": .string("Courier"), "isSelfEmployed": .bool(true), "hourlyRateMinor": .int(2_000)])]
        let result = run(first.ledger, first.memory, snapshot)
        #expect(result.changes.isEmpty)
        let hangout = result.ledger.growth.plannedHangouts[0]
        #expect(hangout.date == (try Date("2026-03-10T18:45:00Z", strategy: .iso8601)))
        #expect(hangout.latitude == 43.5512 && hangout.friendIds == [friend])
        #expect(result.ledger.growth.workLog.costs[0].amount == 40 && result.ledger.growth.workLog.costs[0].isZakat == true)
        #expect(result.ledger.growth.workLog.jobs == [WorkJob(id: job, name: "Courier", isSelfEmployed: true, hourlyRate: 20)])
        #expect(result.ledger.growth.gold == start.growth.gold)

        var edited = result.ledger
        edited.growth.plannedHangouts = []
        edited.growth.workLog.jobs[0].name = "Driver"
        let sent = run(edited, result.memory, snapshot).changes
        #expect(sent.count == 2 && sent.contains(.delete(.hangouts, plan)))
        #expect(sent.contains(.update(.jobs, CloudMigration.cloudID(job), ["name": .string("Driver")])))
    }

    @Test func countsAPurchaseOnceOnEveryDevice() throws {
        let (first, start) = synced(ledger())
        #expect(first.ledger.cards[0].currentBalance == 100)
        var edited = first.ledger
        let purchase = AppTransaction(title: "Shoes", amount: 60.25, type: .expense, categoryId: food.id, date: now.addingTimeInterval(30), cardId: visa.id)
        edited.transactions.insert(purchase, at: 0)
        edited.cards[0].currentBalance = 160.25
        let result = run(edited, first.memory, start)
        guard case .create(.transactions, _, let fields)? = result.changes.first, result.changes.count == 1 else {
            Issue.record("\(result.changes)"); return
        }
        #expect(result.ledger.cards[0].currentBalance == 160.25)

        // A second device that has only the card and the new transaction.
        var snapshot = start
        snapshot.records[.transactions]![CloudMigration.cloudID(purchase.id)] = CloudDocument(fields: fields)
        let other = run(AccountLedgerBundle(accountId: UUID()), CloudSync.Memory(), snapshot)
        #expect(other.changes.isEmpty)
        #expect(other.ledger.cards[0].currentBalance == 160.25)
        #expect(other.ledger.transactions.map(\.title) == ["Shoes", "Lunch"])

        // Deleting it on one device puts the balance back on both.
        snapshot.records[.transactions]![CloudMigration.cloudID(purchase.id)]!.isDeleted = true
        #expect(run(result.ledger, result.memory, snapshot).ledger.cards[0].currentBalance == 100)
    }

    @Test func aTypedBalanceIsSentWithItsTime() throws {
        let (first, start) = synced(ledger())
        var edited = first.ledger
        edited.cards[0].currentBalance = 75
        let id = CloudMigration.cloudID(visa.id)
        let time = now.addingTimeInterval(60)
        let result = run(edited, first.memory, start, edited: [visa.id])
        #expect(result.changes == [.update(.cards, id, ["anchorBalanceMinor": .int(7500), "anchorAt": .time(time)])])
        #expect(result.ledger.cards[0].currentBalance == 75)
        // Without a typed balance, the calculated one is right.
        #expect(run(edited, first.memory, start).ledger.cards[0].currentBalance == 100)
    }

    @Test func transfersChangeBalancesButAreNotListed() {
        let (first, start) = synced(ledger())
        var snapshot = start
        snapshot.records[.transactions]![UUID().uuidString.lowercased()] = CloudDocument(fields: [
            "title": .string("Card payment"), "amountMinor": .int(4000), "type": .string("transfer"), "localDate": .string("2026-03-10"),
            "occurredAt": .time(now.addingTimeInterval(20)), "categoryId": .null, "cardId": .null, "toCardId": .string(CloudMigration.cloudID(visa.id)),
        ])
        let result = run(first.ledger, first.memory, snapshot)
        #expect(result.changes.isEmpty)
        #expect(result.transfers == 1)
        #expect(result.ledger.transactions.count == 1)
        #expect(result.ledger.cards[0].currentBalance == 60)
    }

    @Test func aNewCycleClearsPaidWithoutSendingAnything() {
        let (first, snapshot) = synced(ledger())
        #expect(first.ledger.monthlyBills[0].isPaidThisMonth)
        let nextMonth = now.addingTimeInterval(30 * 86_400)
        let result = run(first.ledger, first.memory, snapshot, at: nextMonth)
        #expect(result.changes.isEmpty)
        #expect(!result.ledger.monthlyBills[0].isPaidThisMonth)

        var paid = result.ledger
        paid.monthlyBills[0].isPaidThisMonth = true
        let id = CloudMigration.cloudID(paid.monthlyBills[0].id)
        #expect(run(paid, result.memory, snapshot, at: nextMonth).changes == [.update(.bills, id, ["lastPaidCycle": .string("2026-04-01")])])
    }

    @Test func deletesAndUndoes() {
        let (first, start) = synced(ledger())
        let id = CloudMigration.cloudID(first.ledger.transactions[0].id)
        var deleted = first.ledger
        deleted.transactions = []
        let result = run(deleted, first.memory, start)
        #expect(result.changes == [.delete(.transactions, id)])

        var snapshot = start
        snapshot.records[.transactions]![id]!.isDeleted = true
        #expect(run(first.ledger, result.memory, snapshot).changes == [.restore(.transactions, id, [:])])
        // Deleted elsewhere while it was being edited here: it stays deleted.
        var edited = first.ledger
        edited.transactions[0].title = "Late edit"
        let late = run(edited, first.memory, snapshot)
        #expect(late.changes.isEmpty && late.ledger.transactions.isEmpty)
    }

    @Test func asksBeforeALargeDeletion() {
        var start = ledger()
        start.transactions = (0..<40).map { AppTransaction(title: "Item \($0)", amount: 5, type: .expense, categoryId: food.id, date: now.addingTimeInterval(Double(-$0) * 3600)) }
        let (first, snapshot) = synced(start)
        var emptied = first.ledger
        emptied.transactions = []
        let asked = run(emptied, first.memory, snapshot)
        #expect(asked.deletionsToConfirm == 40)
        #expect(asked.changes.isEmpty && asked.memory == first.memory)
        #expect(run(emptied, first.memory, snapshot, deletion: .send).changes.count == 40)
        let undone = run(emptied, first.memory, snapshot, deletion: .undo)
        #expect(undone.changes.isEmpty && undone.ledger.transactions.count == 40)
    }

    @Test func missingCloudRecordsNeverDeleteLocalOnes() {
        let (first, start) = synced(ledger())
        let empty = CloudSync.Snapshot(profile: start.profile, records: [:])
        let result = run(first.ledger, first.memory, empty)
        #expect(result.changes.isEmpty)
        #expect(result.ledger.transactions.count == 1 && result.ledger.cards.count == 1)
        #expect(run(result.ledger, result.memory, start).changes.isEmpty)
    }

    @Test func leavesRecordsFromANewerAppAlone() {
        let (first, start) = synced(ledger())
        var snapshot = start
        let id = CloudMigration.cloudID(food.id)
        snapshot.records[.categories]![id]!.schemaVersion = 2
        var edited = first.ledger
        edited.categories[0].name = "Changed"
        let result = run(edited, first.memory, snapshot)
        #expect(result.changes.isEmpty && result.notSent == 1)
        #expect(result.ledger.categories[0].name == "Changed")
    }

    @Test func anInvalidRecordWaitsUntilItIsFixed() {
        let (first, snapshot) = synced(ledger())
        var edited = first.ledger
        edited.transactions[0].amount = 0
        let waiting = run(edited, first.memory, snapshot)
        #expect(waiting.changes.isEmpty && waiting.notSent == 1)
        #expect(waiting.ledger.transactions.count == 1)
        edited.transactions[0].amount = 21
        let id = CloudMigration.cloudID(edited.transactions[0].id)
        #expect(run(edited, waiting.memory, snapshot).changes == [.update(.transactions, id, ["amountMinor": .int(2100)])])
    }

    @Test func remembersEverythingAfterRestarting() throws {
        let (first, _) = synced(ledger())
        let saved = try JSONEncoder().encode(first.memory)
        #expect(try JSONDecoder().decode(CloudSync.Memory.self, from: saved) == first.memory)
    }

    @Test func syncedProfilesKeepTheirCurrency() throws {
        let suite = "ca.sheridancollege.BudgetApp.cloudcurrency.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: defaults, enableExternalSyncEffects: false)
        let id = store.createFreshAccount(displayName: "Layla", username: "layla", email: "", password: "", role: .personal, avatarEmoji: "💜", currency: .cad, themeAccent: .royalPurple).id
        store.cloudLinks[id] = "made-up-user"
        store.updateActiveProfileSettings(currency: .usd)
        #expect(store.activeProfile?.currency == .cad)
    }

    @Test func aTypedBalanceIsRememberedUntilItSyncs() throws {
        let suite = "ca.sheridancollege.BudgetApp.cloudbalance.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: defaults, enableExternalSyncEffects: false)
        _ = store.createFreshAccount(displayName: "Layla", username: "layla", email: "", password: "", role: .personal, avatarEmoji: "💜", currency: .cad, themeAccent: .royalPurple)
        store.addCard(visa)
        var card = store.cards[0]
        card.nickname = "Renamed"
        store.updateCard(card)
        #expect(store.cloudEditedBalances.isEmpty)
        card.currentBalance = 75
        store.updateCard(card)

        let reopened = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: defaults, enableExternalSyncEffects: false)
        #expect(reopened.cloudEditedBalances == [card.id])

        let ledger = try #require(store.currentBundleSnapshot())
        store.applyCloudChanges(ledger, cycleStartDay: 1)
        #expect(store.cloudEditedBalances.isEmpty)
    }

    @Test func everythingShownHasAnArabicTranslation() {
        let reasons: [CloudSyncSession.Reason] = [.signedOut, .accountMissing, .currencyChanged, .notPersonal, .appTooOld, .failed]
        for text in reasons.map(\.message) + ["Changes waiting to sync", "Delete them everywhere", "Upload and sync this budget?"] {
            #expect(H2L10n.t(text, language: .arabic) != text, "\(text)")
        }
    }
}

/// Two made-up phones and a "web app" sharing one account on the test servers on this Mac.
/// See `CloudUploadServerTests` for how to run them.
@MainActor
@Suite(.serialized, .enabled(if: CloudConfiguration.usesLocalTestServer))
struct CloudSyncServerTests {
    /// One phone, with its own storage and sign-in.
    @MainActor
    private final class Phone {
        let store: AppDataStore
        let profileID: UUID
        let account: CloudAccount
        let suite = "ca.sheridancollege.BudgetApp.cloudsync.\(UUID().uuidString)"
        var session: CloudSyncSession?
        var root: DocumentReference!

        init() throws {
            let defaults = try #require(UserDefaults(suiteName: suite))
            store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: defaults, enableExternalSyncEffects: false)
            profileID = store.createFreshAccount(displayName: "Layla Noor", username: "layla", email: "", password: "", role: .personal,
                                                 avatarEmoji: "💜", currency: .cad, themeAccent: .royalPurple, includeStarterCategories: false).id
            account = try #require(CloudAccount(profileID: profileID))
        }

        /// Uploads what's here and starts syncing, as the app does.
        func connect() async throws {
            let userID = try #require(account.userID)
            let database = try #require(CloudDatabase(profileID: profileID, userID: userID))
            let uploader = CloudUploader(target: database)
            let profile = try #require(store.activeProfile)
            await uploader.check(CloudMigration.plan(profile: profile, ledger: try #require(store.currentBundleSnapshot()), language: .english))
            guard case .ready(let preview) = uploader.phase else { throw CloudUploadProblem.failed }
            await uploader.upload(preview)
            guard case .finished = uploader.phase else { throw CloudUploadProblem.failed }
            store.cloudLinks[profileID] = userID
            root = Firestore.firestore(app: try #require(CloudConfiguration.app(for: profileID))).collection("users").document(userID)
            start(database)
        }

        func start(_ database: CloudDatabase) {
            let session = CloudSyncSession(profileID: profileID, database: database, store: store)
            store.onLedgerChange = { [weak session] in session?.syncSoon() }
            self.session = session
        }

        func close() async {
            session?.stop()
            CloudSyncSession.eraseMemory(profileID)
            await CloudDatabase.eraseCache(profileID: profileID)
            CloudAccount.forget(profileID: profileID)
            UserDefaults().removePersistentDomain(forName: suite)
        }
    }

    private func wait(_ what: Comment, for condition: @MainActor () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(25)) }
        #expect(condition(), what)
    }

    private func twoPhones() async throws -> (Phone, Phone) {
        let (first, second) = (try Phone(), try Phone())
        let email = "test-\(UUID().uuidString.lowercased())@example.com"
        try await first.account.signUp(email: email, password: "made-up-password")
        try await second.account.signIn(email: email, password: "made-up-password")
        first.store.addCategory(name: "Food", limit: 500, colorHex: "10B981", icon: "fork.knife")
        first.store.addCard(WalletCard(nickname: "Everyday", issuer: "Sample Bank", last4: "4242", currentBalance: 100))
        try await first.connect()
        try await second.connect()
        try await wait("The second phone has the budget") { second.store.categories.count == 1 && second.store.cards.count == 1 }
        return (first, second)
    }

    @Test func twoPhonesAndTheWebStayTheSame() async throws {
        let (first, second) = try await twoPhones()
        let (a, b) = (first.store, second.store)
        let (food, card) = (a.categories[0], a.cards[0])

        // Add on one phone.
        a.addTransaction(AppTransaction(title: "Lunch", amount: 20, type: .expense, categoryId: food.id, cardId: card.id))
        try await wait("Lunch arrives") { b.transactions.first?.title == "Lunch" && b.cards[0].currentBalance == 120 }
        #expect(a.cards[0].currentBalance == 120)

        // Edit on the other.
        var lunch = b.transactions[0]
        lunch.amount = 25.5
        b.updateTransaction(lunch)
        try await wait("The new amount arrives") { a.transactions[0].amount == 25.5 && a.cards[0].currentBalance == 125.5 }

        // Add from the web.
        let webID = UUID().uuidString.lowercased()
        let time = FieldValue.serverTimestamp()
        try await first.root.collection("transactions").document(webID).setData([
            "title": "Bus", "amountMinor": 400, "type": "expense", "localDate": CloudBudget.Day(Date(), in: .current).description,
            "occurredAt": Timestamp(date: Date()), "categoryId": NSNull(), "cardId": CloudMigration.cloudID(card.id), "toCardId": NSNull(),
            "paymentMethod": "googlePay", "source": "manual", "importRef": NSNull(), "notes": NSNull(),
            "schemaVersion": 1, "createdAt": time, "updatedAt": time, "deletedAt": NSNull(),
        ])
        try await wait("The bus fare arrives on both") {
            [a, b].allSatisfy { (store: AppDataStore) -> Bool in
                guard store.cards[0].currentBalance == 129.5 else { return false }
                return store.transactions.contains { $0.title == "Bus" && $0.amount == 4 }
            }
        }

        // Delete on the first phone.
        a.deleteTransaction(id: lunch.id)
        try await wait("Lunch goes away on both") { [a, b].allSatisfy { $0.transactions.count == 1 && $0.cards[0].currentBalance == 104 } }
        let deleted = try await first.root.collection("transactions").document(CloudMigration.cloudID(lunch.id)).getDocument(source: .server)
        #expect(deleted["deletedAt"] is Timestamp)

        // Correct a balance.
        var corrected = b.cards[0]
        corrected.currentBalance = 80
        b.updateCard(corrected)
        try await wait("The corrected balance arrives") { a.cards[0].currentBalance == 80 }

        try await wait("Everything is saved") { first.session?.status == .upToDate && second.session?.status == .upToDate }
        #expect(first.session?.wasRefused == false && second.session?.wasRefused == false)
        await first.close()
        await second.close()
    }

    /// Someone types their cloud email on a device that has never seen the account.
    @Test func aNewDeviceBringsTheBudgetOver() async throws {
        let first = try Phone()
        let email = "test-\(UUID().uuidString.lowercased())@example.com"
        try await first.account.signUp(email: email, password: "made-up-password")
        first.store.addCategory(name: "Food", limit: 500, colorHex: "10B981", icon: "fork.knife")
        try await first.connect()

        let suite = "ca.sheridancollege.BudgetApp.arrival.\(UUID().uuidString)"
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: try #require(UserDefaults(suiteName: suite)), enableExternalSyncEffects: false)
        #expect(store.attemptSignIn(usernameOrEmail: email, password: "made-up-password") == .noSuchAccount)

        // A wrong password leaves nothing behind.
        await #expect(throws: CloudArrival.Problem.signIn(.badLogin)) { try await CloudArrival.signIn(email: email, password: "wrong-password", store: store) }
        #expect(store.profiles.isEmpty && store.cloudLinks.isEmpty)

        let profile = try await CloudArrival.signIn(email: " \(email) ", password: "made-up-password", store: store)
        #expect(profile.displayName == "Layla Noor" && profile.email == email && profile.currency == .cad)
        #expect(store.categories.isEmpty && store.cloudLinks[profile.id] == first.account.userID)
        let userID = try #require(first.account.userID)
        let database = try #require(CloudDatabase(profileID: profile.id, userID: userID))
        let session = CloudSyncSession(profileID: profile.id, database: database, store: store)
        try await wait("The budget arrives") { store.categories.map(\.name) == ["Food"] }
        #expect(first.store.categories.count == 1)

        // From now on the same email & password work here, even offline.
        store.signOut()
        #expect(store.attemptSignIn(usernameOrEmail: email, password: "made-up-password") == .success)
        // The cloud password can't be used to get around this profile's own lock.
        await #expect(throws: CloudArrival.Problem.alreadyHere(username: profile.username)) { try await CloudArrival.signIn(email: email, password: "made-up-password", store: store) }
        #expect(store.profiles.count == 1)

        session.stop()
        CloudSyncSession.eraseMemory(profile.id)
        await CloudDatabase.eraseCache(profileID: profile.id)
        CloudAccount.forget(profileID: profile.id)
        UserDefaults().removePersistentDomain(forName: suite)
        await first.close()
    }

    /// One of everything the tools save goes to the other phone through the real security rules, & edits come back.
    @Test func theToolsStayTheSameOnBothPhones() async throws {
        let (first, second) = try await twoPhones()
        let (a, b) = (first.store, second.store)
        let today = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let job = WorkJob(name: "Courier", isSelfEmployed: true, hourlyRate: 20)
        let receipt = KeptReceipt(store: "Shoe shop", item: "Boots", date: today, amount: 80, returnBy: today, taxKind: .supplies, hasPhoto: true)
        var growth = a.growth
        growth.workLog.jobs = [job]
        growth.workLog.pay = [PayEntry(jobID: job.id, date: today, hours: 4.5, earned: 90, takenOff: 10, kilometres: 61.25, note: "Downtown")]
        growth.workLog.costs = [TaxCost(id: receipt.id, kind: .supplies, date: today, amount: 80, workPercent: 50)]
        growth.freeTrials = [FreeTrial(name: "Music", ends: today, price: 11.99)]
        growth.keptReceipts = [receipt]
        growth.carLog.fills = [FillUp(date: today, litres: 41.237, total: 60, odometer: 120_500)]
        growth.carLog.services = [CarService(name: "Oil change", lastDate: today, lastOdometer: 118_000, everyMonths: 6, everyKilometres: 8_000, cost: 70)]
        growth.plannedHangouts = [Hangout(title: "Dinner", date: today, place: "Port Credit", latitude: 43.5512, longitude: -79.5824, budget: 40)]
        a.growth = growth

        try await wait("Everything arrives") {
            let got = b.growth
            return got.workLog.jobs == [job] && got.workLog.pay.first?.kilometres == 61.25 && got.workLog.costs.first?.workPercent == 50
                && got.freeTrials.first?.price == 11.99 && got.keptReceipts.first?.item == "Boots" && got.carLog.fills.first?.litres == 41.237
                && got.carLog.services.first?.everyKilometres == 8_000 && got.plannedHangouts.first?.place == "Port Credit"
        }
        // The photo stays on the first phone & the place was rounded before it was sent.
        #expect(b.growth.keptReceipts.first?.hasPhoto == false && a.growth.keptReceipts.first?.hasPhoto == true)
        #expect(b.growth.plannedHangouts.first?.latitude == 43.55 && a.growth.plannedHangouts.first?.latitude == 43.5512)

        b.growth.plannedHangouts[0].budget = 55
        b.growth.freeTrials = []
        try await wait("The other phone's changes come back") { a.growth.plannedHangouts.first?.budget == 55 && a.growth.freeTrials.isEmpty }
        try await wait("Everything is saved") { first.session?.status == .upToDate && second.session?.status == .upToDate }
        #expect(first.session?.wasRefused == false && second.session?.wasRefused == false)
        await first.close()
        await second.close()
    }

    @Test func offlineEditsAreSentLaterAndNothingIsLost() async throws {
        let (first, second) = try await twoPhones()
        let (a, b) = (first.store, second.store)
        try await first.root.firestore.disableNetwork()

        a.addTransaction(AppTransaction(title: "Offline snack", amount: 3, type: .expense, categoryId: a.categories[0].id, cardId: a.cards[0].id))
        var renamed = a.categories[0]
        renamed.name = "Groceries"
        a.updateCategory(renamed)
        try await wait("The first phone says it's waiting") { first.session?.status == .waiting }
        #expect(a.cards[0].currentBalance == 103)

        // Meanwhile the other phone changes a different field of the same category.
        var limit = b.categories[0]
        limit.budgetLimit = 650
        b.updateCategory(limit)
        try await wait("The second phone is saved") { second.session?.status == .upToDate }
        #expect(b.transactions.isEmpty)

        try await first.root.firestore.enableNetwork()
        try await wait("Both have both edits") {
            [a, b].allSatisfy { (store: AppDataStore) -> Bool in
                let category = store.categories[0]
                guard category.name == "Groceries", category.budgetLimit == 650 else { return false }
                return store.transactions.count == 1 && store.cards[0].currentBalance == 103
            }
        }
        #expect(first.session?.wasRefused == false && second.session?.wasRefused == false)
        await first.close()
        await second.close()
    }

    @Test func editsMadeWhileSyncWasOffAreFoundAfterRestarting() async throws {
        let (first, second) = try await twoPhones()
        let (a, b) = (first.store, second.store)
        try await wait("Saved") { first.session?.status == .upToDate }

        // As if the app closed before it could send anything.
        first.session?.stop()
        a.addTransaction(AppTransaction(title: "Unsent", amount: 7, type: .expense, categoryId: a.categories[0].id))
        b.addIncomeSource(IncomeSource(name: "Job", amount: 2000))
        try await Task.sleep(for: .milliseconds(200))
        #expect(b.transactions.isEmpty)

        let userID = try #require(first.account.userID)
        first.start(try #require(CloudDatabase(profileID: first.profileID, userID: userID)))
        try await wait("Both catch up") { a.incomeSources.count == 1 && b.transactions.first?.title == "Unsent" }
        #expect(a.transactions.count == 1 && b.incomeSources.count == 1)
        await first.close()
        await second.close()
    }

    @Test func deletingTheCloudAccountKeepsThePhoneBudget() async throws {
        let (first, second) = try await twoPhones()
        for kind in ["categories", "cards"] {
            for document in try await first.root.collection(kind).getDocuments(source: .server).documents { try await document.reference.delete() }
        }
        try await first.root.delete()
        try await wait("Syncing stops") { first.session?.status == .stopped(.accountMissing) }
        #expect(first.store.categories.count == 1 && first.store.cards.count == 1)
        #expect(second.store.categories.count == 1 && second.store.cards.count == 1)
        await first.close()
        await second.close()
    }
}
