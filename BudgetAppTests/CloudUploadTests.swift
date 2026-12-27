import FirebaseFirestore
import Foundation
import Testing
@testable import BudgetApp

@MainActor
private func samplePlan(transactions: Int = 3, currency: SupportedCurrency? = nil) -> CloudMigration.Plan {
    let food = BudgetCategory(name: "Food", budgetLimit: 500, colorHex: "10B981", iconName: "fork.knife")
    let visa = WalletCard(nickname: "Everyday", issuer: "Sample Bank", last4: "4242", currentBalance: 250.75)
    let ledger = AccountLedgerBundle(
        accountId: UUID(),
        categories: [food],
        transactions: (0..<transactions).map {
            AppTransaction(title: "Purchase \($0)", amount: 10.5, type: .expense, categoryId: food.id,
                           date: Date().addingTimeInterval(Double($0 - 1) * 86_400), cardId: visa.id)
        },
        monthlyBills: [MonthlyBill(name: "Rent", amount: 1450, dayOfMonth: 1, group: "Shelter", isPaidThisMonth: true)],
        incomeSources: [IncomeSource(name: "Job", amount: 2000)],
        debts: [DebtItem(name: "Loan", monthlyPayment: 100, totalBalance: 1200, interestRateAPR: 20.99)],
        savingsGoals: [SavingsGoal(name: "Trip", targetAmount: 1000, currentAmount: 400, deadline: Date())],
        cards: [visa]
    )
    let profile = UserAccountProfile(username: "sample", displayName: "Sample Person", currency: currency ?? .cad)
    return CloudMigration.plan(profile: profile, ledger: ledger, language: .english)
}

@MainActor
struct CloudUploadTests {
    /// Stands in for the cloud, and can lose its connection.
    private final class FakeCloud: CloudUploadTarget {
        var saved = CloudContents()
        var batchesUntilFailure: Int?

        func contents() async throws(CloudUploadProblem) -> CloudContents { saved }
        func add(_ batch: [CloudWrite]) async throws(CloudUploadProblem) {
            if batchesUntilFailure == 0 { throw .offline }
            batchesUntilFailure = batchesUntilFailure.map { $0 - 1 }
            for item in batch {
                if let kind = item.kind {
                    #expect(saved.records[kind]?[item.record.id] == nil, "Added twice")
                    saved.records[kind, default: [:]][item.record.id] = CloudDocument(fields: item.record.fields)
                } else if case .string(let code)? = item.record.fields["currency"] {
                    saved.currency = code
                }
            }
        }
    }

    @Test func putsCardsAndTheProfileLast() throws {
        let preview = CloudUploadPreview(plan: samplePlan(transactions: 450), contents: CloudContents())
        #expect(preview.addCount == 456)
        #expect(preview.batches.allSatisfy { $0.count <= 200 })
        let last = try #require(preview.batches.last)
        #expect(last.map(\.kind) == [.cards, nil])
        #expect(!preview.batches.dropLast().joined().contains { $0.kind == .cards || $0.kind == nil })
    }

    @Test func onlyAddsWhatIsMissing() {
        let plan = samplePlan()
        let existing = plan.records[.transactions]![0].id
        let contents = CloudContents(currency: "CAD", records: [.transactions: [existing: CloudDocument(fields: [:]), "from-the-web-app": CloudDocument(fields: [:])]])
        let preview = CloudUploadPreview(plan: plan, contents: contents)
        #expect(preview.addCount == plan.recordCount - 1)
        #expect(preview.alreadyThereCount == 1)
        #expect(preview.otherCloudCount == 1)
        #expect(!preview.batches.joined().contains { $0.kind == nil || $0.record.id == existing })
    }

    @Test func refusesToMixCurrencies() async {
        let cloud = FakeCloud()
        cloud.saved.currency = "USD"
        let preview = CloudUploadPreview(plan: samplePlan(), contents: cloud.saved)
        #expect(!preview.currencyMatches)
        await CloudUploader(target: cloud).upload(preview)
        #expect(cloud.saved.recordCount == 0)
    }

    @Test func finishesAnInterruptedUploadWithoutDuplicates() async {
        let cloud = FakeCloud()
        let uploader = CloudUploader(target: cloud)
        let plan = samplePlan(transactions: 450)
        cloud.batchesUntilFailure = 2
        await uploader.check(plan)
        guard case .ready(let first) = uploader.phase else { Issue.record("Not ready"); return }
        await uploader.upload(first)
        guard case .stopped(.offline) = uploader.phase else { Issue.record("Should have stopped"); return }
        #expect(cloud.saved.recordCount == 400)
        #expect(cloud.saved.currency == nil)

        cloud.batchesUntilFailure = nil
        await uploader.check(plan)
        guard case .ready(let second) = uploader.phase else { Issue.record("Not ready"); return }
        #expect(second.addCount == 56)
        await uploader.upload(second)
        #expect(cloud.saved.recordCount == plan.recordCount)
        #expect(cloud.saved.currency == "CAD")
    }

    @Test func everythingShownHasAnArabicTranslation() {
        let texts = CloudKind.allCases.map(\.title) + [CloudUploadProblem.offline, .rejected, .failed].map(\.message) + [
            "Sync this budget", "See what will upload", "Save a backup first", "Upload and sync", "Up to date", "Bring them back",
            "On this device only", "Card and ID vault", "Items to add",
        ]
        for text in texts { #expect(H2L10n.t(text, language: .arabic) != text, "\(text)") }
    }
}

/// Runs only against the test servers on this Mac, which use the real security rules:
/// `npm run emulators` from the repository root, then test with `TEST_RUNNER_BUDGET_CLOUD_EMULATOR=1`.
@MainActor
@Suite(.serialized, .enabled(if: CloudConfiguration.usesLocalTestServer))
struct CloudUploadServerTests {
    private func connect() async throws -> (cloud: CloudDatabase, root: DocumentReference, profileID: UUID) {
        let profileID = UUID()
        let account = try #require(CloudAccount(profileID: profileID))
        try await account.signUp(email: "test-\(profileID.uuidString.lowercased())@example.com", password: "made-up-password")
        let userID = try #require(account.userID)
        let cloud = try #require(CloudDatabase(profileID: profileID, userID: userID))
        _ = try await cloud.contents()
        let app = try #require(CloudConfiguration.app(for: profileID))
        return (cloud, Firestore.firestore(app: app).collection("users").document(userID), profileID)
    }

    private func upload(_ plan: CloudMigration.Plan, to cloud: CloudDatabase) async throws -> Int {
        let uploader = CloudUploader(target: cloud)
        await uploader.check(plan)
        guard case .ready(let preview) = uploader.phase else { Issue.record("\(uploader.phase)"); return -1 }
        await uploader.upload(preview)
        guard case .finished(let added) = uploader.phase else { Issue.record("\(uploader.phase)"); return -1 }
        return added
    }

    @Test func theRealRulesAcceptEveryKindOfRecord() async throws {
        let (cloud, root, profileID) = try await connect()
        defer { CloudAccount.forget(profileID: profileID) }
        let plan = samplePlan(transactions: 450)
        #expect(plan.issues.isEmpty)
        #expect(try await upload(plan, to: cloud) == plan.recordCount)

        let contents = try await cloud.contents()
        #expect(contents.currency == "CAD")
        for kind in CloudKind.allCases { #expect(contents.records[kind]?.count == plan.records[kind]?.count, "\(kind)") }

        // The card shows the same balance as on the phone: no transaction is dated after it.
        let card = try #require(try await root.collection("cards").getDocuments(source: .server).documents.first)
        #expect(card["anchorBalanceMinor"] as? Int == 25075)
        let anchor = try #require(card["anchorAt"] as? Timestamp)
        let later = try await root.collection("transactions").whereField("occurredAt", isGreaterThan: anchor).getDocuments(source: .server)
        #expect(later.isEmpty)
    }

    @Test func uploadingAgainKeepsChangesMadeElsewhere() async throws {
        let (cloud, root, profileID) = try await connect()
        defer { CloudAccount.forget(profileID: profileID) }
        let plan = samplePlan()
        _ = try await upload(plan, to: cloud)

        // As if the web app edited one and deleted another.
        let ids = try #require(plan.records[.transactions]).map(\.id)
        let edited = root.collection("transactions").document(ids[0])
        let deleted = root.collection("transactions").document(ids[1])
        try await edited.updateData(["title": "Edited on the web", "updatedAt": FieldValue.serverTimestamp()])
        try await deleted.updateData(["deletedAt": FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp()])

        #expect(try await upload(plan, to: cloud) == 0)
        #expect(try await edited.getDocument(source: .server)["title"] as? String == "Edited on the web")
        #expect(try await deleted.getDocument(source: .server)["deletedAt"] is Timestamp)
        #expect(try await cloud.contents().recordCount == plan.recordCount)
    }

    /// If something appears between the preview and the upload, the server refuses to replace it.
    @Test func anOldPreviewCannotOverwrite() async throws {
        let (cloud, root, profileID) = try await connect()
        defer { CloudAccount.forget(profileID: profileID) }
        let plan = samplePlan()
        let oldPreview = CloudUploadPreview(plan: plan, contents: try await cloud.contents())
        _ = try await upload(plan, to: cloud)
        let bill = root.collection("bills").document(try #require(plan.records[.bills]?.first?.id))
        try await bill.updateData(["name": "Edited", "updatedAt": FieldValue.serverTimestamp()])

        let uploader = CloudUploader(target: cloud)
        await uploader.upload(oldPreview)
        guard case .stopped(.rejected) = uploader.phase else { Issue.record("\(uploader.phase)"); return }
        #expect(try await bill.getDocument(source: .server)["name"] as? String == "Edited")
    }

    @Test func worksAgainAfterLosingTheConnection() async throws {
        let (cloud, root, profileID) = try await connect()
        defer { CloudAccount.forget(profileID: profileID) }
        try await root.firestore.disableNetwork()
        await #expect(throws: CloudUploadProblem.offline) { try await cloud.contents() }

        let plan = samplePlan()
        #expect(try await upload(plan, to: cloud) == plan.recordCount)
    }

    @Test func anotherAccountIsRefused() async throws {
        let (_, root, firstProfile) = try await connect()
        let (_, _, secondProfile) = try await connect()
        defer { [firstProfile, secondProfile].forEach { CloudAccount.forget(profileID: $0) } }
        let intruder = try #require(CloudDatabase(profileID: secondProfile, userID: root.documentID))
        await #expect(throws: CloudUploadProblem.rejected) { try await intruder.contents() }
    }
}
