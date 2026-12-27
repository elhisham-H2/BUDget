import FirebaseFirestore
import Foundation
import Testing
@testable import BudgetApp

/// The parts of deleting a cloud account that don't need a server.
@MainActor
struct CloudAccountDeletionTests {
    @Test func aStartedDeletionSurvivesARelaunchAndKeepsTheBudget() throws {
        let suite = "ca.sheridancollege.BudgetApp.clouddelete.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        let database = BudgetDatabase(inMemory: true)
        let store = AppDataStore(database: database, defaults: defaults, enableExternalSyncEffects: false)
        let id = store.createFreshAccount(displayName: "Layla", username: "layla", email: "", password: "", role: .personal,
                                          avatarEmoji: "💜", currency: .cad, themeAccent: .royalPurple).id
        store.addCategory(name: "Food", limit: 500, colorHex: "10B981", icon: "fork.knife")
        store.cloudLinks[id] = "made-up-user"
        store.beginCloudDeletion(id)

        // Sync must stay off if the app closes part way through.
        let reopened = AppDataStore(database: database, defaults: defaults, enableExternalSyncEffects: false)
        #expect(reopened.cloudDeletionPending == [id])
        #expect(reopened.cloudLinks[id] == "made-up-user")

        reopened.endCloudDeletion(id)
        #expect(reopened.cloudDeletionPending.isEmpty && reopened.cloudLinks[id] == nil)
        #expect(reopened.categories.contains { $0.name == "Food" })
    }

    @Test func deletingTheProfileForgetsAStartedDeletion() throws {
        let suite = "ca.sheridancollege.BudgetApp.clouddelete.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: try #require(UserDefaults(suiteName: suite)), enableExternalSyncEffects: false)
        let id = store.createFreshAccount(displayName: "Layla", username: "layla", email: "", password: "", role: .personal,
                                          avatarEmoji: "💜", currency: .cad, themeAccent: .royalPurple).id
        store.beginCloudDeletion(id)
        store.deleteAccount(id: id)
        #expect(store.cloudDeletionPending.isEmpty)
    }

    @Test func explainsAWrongPassword() {
        #expect(CloudAccountDeletion.message(for: CloudAccount.Problem.badLogin, during: .checkPassword) == "That password isn't right.")
        #expect(CloudAccountDeletion.message(for: CloudAccount.Problem.offline, during: .deleteAccount) == CloudAccount.Problem.offline.message)
        #expect(CloudAccountDeletion.message(for: CloudUploadProblem.offline, during: .deleteRecords) == CloudUploadProblem.offline.message)
    }

    @Test func everyStepAndMessageIsTranslated() {
        let texts = CloudAccountDeletion.Step.allCases.map(\.title) + [
            "Delete BUDget Cloud account", "This can't be undone", "Delete permanently", "Try again", "That password isn't right.",
            "This permanently deletes your BUDget Cloud account and everything saved in it, on every device and on the web.",
            "The budget on this device stays. Save a backup first if you want a copy.",
            "Syncing stays off until this finishes. Your budget on this device is safe.",
            "Your BUDget Cloud account was deleted.", "Your budget is still on this device.",
            "Delete profile only", "Delete cloud account too", "Finish deleting",
            "Your BUDget Cloud account isn't deleted with this profile. It keeps its copy of your budget unless you delete it too.",
        ]
        for text in texts { #expect(H2L10n.t(text, language: .arabic) != text, "\(text)") }
    }
}

/// Deletes made-up accounts on the test servers on this Mac, never the live project:
/// `firebase emulators:start --only auth,firestore --project demo-budget`, then test with `TEST_RUNNER_BUDGET_CLOUD_EMULATOR=1`.
@MainActor
@Suite(.serialized, .enabled(if: CloudConfiguration.usesLocalTestServer))
struct CloudAccountDeletionServerTests {
    private let password = "made-up-password"

    /// A phone with a synced budget: one category, a card, a transaction and a soft-deleted transaction.
    @MainActor
    private final class Phone {
        let store: AppDataStore
        let profileID: UUID
        let account: CloudAccount
        let email = "test-\(UUID().uuidString.lowercased())@example.com"
        let suite = "ca.sheridancollege.BudgetApp.clouddelete.\(UUID().uuidString)"
        var userID = ""
        var root: DocumentReference!

        init() throws {
            let defaults = try #require(UserDefaults(suiteName: suite))
            store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: defaults, enableExternalSyncEffects: false)
            profileID = store.createFreshAccount(displayName: "Layla Noor", username: "layla", email: "", password: "", role: .personal,
                                                 avatarEmoji: "💜", currency: .cad, themeAccent: .royalPurple, includeStarterCategories: false).id
            account = try #require(CloudAccount(profileID: profileID))
        }

        func connect(password: String) async throws {
            try await account.signUp(email: email, password: password)
            userID = try #require(account.userID)
            store.addCategory(name: "Food", limit: 500, colorHex: "10B981", icon: "fork.knife")
            store.addCard(WalletCard(nickname: "Everyday", issuer: "Sample Bank", last4: "4242", currentBalance: 100))
            store.addTransaction(AppTransaction(title: "Lunch", amount: 20, type: .expense, categoryId: store.categories[0].id))
            store.addTransaction(AppTransaction(title: "Coffee", amount: 4, type: .expense, categoryId: store.categories[0].id))

            let database = try #require(CloudDatabase(profileID: profileID, userID: userID))
            let uploader = CloudUploader(target: database)
            let profile = try #require(store.activeProfile)
            await uploader.check(CloudMigration.plan(profile: profile, ledger: try #require(store.currentBundleSnapshot()), language: .english))
            guard case .ready(let preview) = uploader.phase else { throw CloudUploadProblem.failed }
            await uploader.upload(preview)
            guard case .finished = uploader.phase else { throw CloudUploadProblem.failed }
            store.cloudLinks[profileID] = userID

            // Soft-deletes one transaction the way the apps do, so the deletion must find records marked as deleted.
            root = Firestore.firestore(app: try #require(CloudConfiguration.app(for: profileID))).collection("users").document(userID)
            let coffee = try #require(try await root.collection("transactions").getDocuments(source: .server).documents.first { $0["title"] as? String == "Coffee" })
            try await coffee.reference.updateData(["deletedAt": FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp()])
        }

        func close() async {
            CloudSyncSession.eraseMemory(profileID)
            await CloudDatabase.eraseCache(profileID: profileID)
            CloudAccount.forget(profileID: profileID)
            UserDefaults().removePersistentDomain(forName: suite)
        }
    }

    /// Reads the test server with the emulator's owner access, which skips the security rules.
    private func serverDocuments(_ path: String) async throws -> (status: Int, documents: [[String: Any]]) {
        let url = try #require(URL(string: "http://127.0.0.1:8080/v1/projects/demo-budget/databases/(default)/documents/\(path)"))
        var request = URLRequest(url: url)
        request.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return (status, json["documents"] as? [[String: Any]] ?? (json["fields"] != nil ? [json] : []))
    }

    private func count(_ phone: Phone) async throws -> Int {
        var total = 0
        for kind in CloudKind.allCases { total += try await serverDocuments("users/\(phone.userID)/\(kind.rawValue)").documents.count }
        return total
    }

    @Test func deletesEveryRecordTheRootAndTheUserButKeepsTheBudget() async throws {
        let phone = try Phone()
        try await phone.connect(password: password)
        let (store, id) = (phone.store, phone.profileID)

        let transactions = try await serverDocuments("users/\(phone.userID)/transactions").documents
        #expect(transactions.count == 2)
        #expect(transactions.contains { (($0["fields"] as? [String: Any])?["deletedAt"] as? [String: Any])?["timestampValue"] != nil })
        #expect(try await count(phone) >= 4)
        #expect(try await serverDocuments("users/\(phone.userID)").status == 200)

        let deletion = CloudAccountDeletion(account: phone.account, store: store)
        #expect(!deletion.needsEmail)
        await deletion.delete(password: password)
        #expect(deletion.phase == .finished)

        #expect(try await count(phone) == 0)
        #expect(try await serverDocuments("users/\(phone.userID)").status == 404)
        #expect(!phone.account.isSignedIn)
        await #expect(throws: CloudAccount.Problem.badLogin) {
            try await phone.account.signIn(email: phone.email, password: password)
        }

        // The budget stays on the phone, unlinked.
        #expect(store.cloudLinks[id] == nil && store.cloudDeletionPending.isEmpty)
        #expect(store.categories.count == 1 && store.cards.count == 1 && store.transactions.count == 2)
        #expect(store.profiles.contains { $0.id == id })
        await phone.close()
    }

    @Test func aWrongPasswordStopsBeforeAnythingIsDeletedThenRetryWorks() async throws {
        let phone = try Phone()
        try await phone.connect(password: password)
        let before = try await count(phone)

        let deletion = CloudAccountDeletion(account: phone.account, store: phone.store)
        await deletion.delete(password: "not-the-password")
        #expect(deletion.phase == .failed(.checkPassword, "That password isn't right."))
        #expect(phone.store.cloudDeletionPending.isEmpty)
        #expect(phone.store.cloudLinks[phone.profileID] == phone.userID)
        #expect(try await count(phone) == before)
        #expect(phone.account.isSignedIn)

        await deletion.delete(password: password)
        #expect(deletion.phase == .finished)
        #expect(try await count(phone) == 0)
        #expect(try await serverDocuments("users/\(phone.userID)").status == 404)
        await phone.close()
    }

    @Test func aSignedOutProfileSignsInToDelete() async throws {
        let phone = try Phone()
        try await phone.connect(password: password)
        try phone.account.signOut()

        let deletion = CloudAccountDeletion(account: phone.account, store: phone.store)
        #expect(deletion.needsEmail && !deletion.onlyDeviceStepLeft)
        await deletion.delete(email: phone.email, password: password)
        #expect(deletion.phase == .finished)
        #expect(try await count(phone) == 0)
        #expect(try await serverDocuments("users/\(phone.userID)").status == 404)
        await phone.close()
    }

    @Test func finishesOnThisDeviceAfterTheAccountIsAlreadyGone() async throws {
        let phone = try Phone()
        try await phone.connect(password: password)
        // As if the app closed straight after deleting the account.
        phone.store.beginCloudDeletion(phone.profileID)
        try await #require(CloudDatabase(profileID: phone.profileID, userID: phone.userID)).deleteEverything()
        try await phone.account.deleteUser()

        let deletion = CloudAccountDeletion(account: phone.account, store: phone.store)
        #expect(deletion.onlyDeviceStepLeft)
        await deletion.delete(password: "")
        #expect(deletion.phase == .finished)
        #expect(phone.store.cloudLinks[phone.profileID] == nil && phone.store.cloudDeletionPending.isEmpty)
        #expect(phone.store.categories.count == 1)
        await phone.close()
    }
}
