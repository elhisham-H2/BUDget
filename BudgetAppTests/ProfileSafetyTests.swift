import Foundation
import Testing
@testable import BudgetApp

/// The app used to delete profiles at launch if their names looked like test accounts.
@MainActor
@Suite(.serialized)
struct ProfileSafetyTests {
    private let database = BudgetDatabase(inMemory: true)

    private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
        let suite = "ca.sheridancollege.BudgetApp.profilesafety.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        try body(UserDefaults(suiteName: suite)!)
    }

    /// `seeded` starts the app the way the real app does. Sync is off, so tests never touch iCloud.
    private func launch(_ defaults: UserDefaults, seeded: Bool) -> AppDataStore {
        AppDataStore(database: database, defaults: defaults, enableExternalSyncEffects: false, seedDefaultOwnerAccounts: seeded)
    }

    @discardableResult
    private func save(_ username: String, name: String, email: String = "", seededBlueprint: Bool = false, title: String? = "Groceries") -> UserAccountProfile {
        let profile = UserAccountProfile(username: username, displayName: name, email: email, isSeededWithBlueprint: seededBlueprint)
        database.saveProfile(profile)
        let transactions = title.map { [AppTransaction(title: $0, amount: 12.5, type: .expense, categoryId: UUID())] } ?? []
        database.saveBundle(AccountLedgerBundle(accountId: profile.id, transactions: transactions))
        return profile
    }

    @Test(arguments: [true, false])
    func launchingNeverDeletesAProfile(seeded: Bool) {
        withDefaults { defaults in
            let saved = [
                save("sarah", name: "Sarah"),
                save("jordan", name: "Jordan Lee"),
                save("testa", name: "Testa Rossi"),
                save("demos", name: "Demos Pappas"),
                save("contest", name: "Contest"),
                save("sample", name: "Sample Person", email: "sample@example.com"),
                save("primary", name: "Primary Profile"),
                save("hisham", name: "Hisham", seededBlueprint: true),
                save("layla", name: "Layla Noor"),
            ]
            // The first launch used to be the most destructive, and later launches deleted by name.
            for _ in 1...3 {
                let store = launch(defaults, seeded: seeded)
                #expect(Set(store.profiles.map(\.id)) == Set(saved.map(\.id)))
            }
            for profile in saved {
                #expect(database.fetchBundle(for: profile.id)?.transactions.map(\.title) == ["Groceries"], "\(profile.username)")
            }
        }
    }

    @Test func aNewProfileSurvivesRelaunchAndStaysSignedIn() {
        withDefaults { defaults in
            let store = launch(defaults, seeded: true)
            let created = store.createFreshAccount(
                displayName: "Sarah Test", username: "sarah", email: "sarah@example.com", password: "TestPassword123",
                role: .personal, avatarEmoji: "💜", currency: .cad, themeAccent: .royalPurple
            )
            let relaunched = launch(defaults, seeded: true)
            #expect(relaunched.activeProfileId == created.id)
            #expect(relaunched.signIn(usernameOrEmail: "sarah", password: "TestPassword123"))
        }
    }

    @Test func deletingAProfileYourselfStillWorks() {
        withDefaults { defaults in
            let gone = save("sarah", name: "Sarah")
            let kept = save("layla", name: "Layla Noor")
            launch(defaults, seeded: true).deleteAccount(id: gone.id)

            #expect(launch(defaults, seeded: true).profiles.map(\.id) == [kept.id])
            #expect(database.fetchBundle(for: gone.id) == nil)
        }
    }

    @Test func aSecondOwnerProfileIsOnlyRemovedWhenEmpty() throws {
        try withDefaults { defaults in
            let main = save("h2", name: "Hisham Hisham")
            var bigger = try #require(database.fetchBundle(for: main.id))
            bigger.transactions.append(AppTransaction(title: "Rent", amount: 900, type: .expense, categoryId: UUID()))
            database.saveBundle(bigger)
            let withData = save("h2", name: "Second")
            let empty = save("h2", name: "Empty", title: nil)

            for _ in 1...2 {
                #expect(launch(defaults, seeded: true).profiles.map(\.id) == [main.id, withData.id])
            }
            #expect(database.fetchBundle(for: withData.id)?.transactions.count == 1)
            #expect(!database.fetchProfiles().contains { $0.id == empty.id })
        }
    }
}
