import Foundation
import Testing
@testable import BudgetApp

/// Investing data and the gold price, across relaunches, backups, currencies and profiles.
@MainActor
struct InvestingReleaseTests {
    private let sample = GrowthPlan(
        accounts: [InvestmentAccount(kind: .tfsa, name: "Main", balance: 1000, contributed: 500, contributionYear: 2026, ownLimit: 7000)],
        gold: [GoldHolding(name: "Bar", grams: 10, karat: 22)], goldPricePerGram: 100, interestGivenAway: [2026: 3]
    )

    private func makeStore() throws -> (AppDataStore, BudgetDatabase, UserDefaults, String) {
        let suite = "ca.sheridancollege.BudgetApp.investing.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let database = BudgetDatabase(inMemory: true)
        return (AppDataStore(database: database, defaults: defaults, enableExternalSyncEffects: false), database, defaults, suite)
    }

    private func addProfile(_ store: AppDataStore, _ name: String, currency: SupportedCurrency? = nil) -> UUID {
        store.createFreshAccount(displayName: name, username: name.lowercased(), email: "", password: "", role: .personal,
                                 avatarEmoji: "💜", currency: currency ?? .cad, themeAccent: .royalPurple).id
    }

    // MARK: Saved data

    @Test func accountsGoldLimitsAndInterestSurviveARelaunch() throws {
        let (store, database, defaults, suite) = try makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let id = addProfile(store, "Layla")
        store.growth = sample

        let reopened = AppDataStore(database: database, defaults: defaults, enableExternalSyncEffects: false)
        #expect(reopened.activeProfileId == id)
        #expect(reopened.growth == sample)
        #expect(reopened.growth.accounts.first?.ownLimit == 7000)
        #expect(reopened.growth.gold.first?.karat == 22)
    }

    @Test func backupsIncludeEveryInvestingDetail() throws {
        let (store, _, _, suite) = try makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        _ = addProfile(store, "Layla")
        store.growth = sample
        let backup = try #require(store.exportBackupJSON())

        let (other, _, _, otherSuite) = try makeStore()
        defer { UserDefaults().removePersistentDomain(forName: otherSuite) }
        _ = addProfile(other, "Omar")
        #expect(other.growth.isEmpty)
        #expect(other.importBackupJSON(from: backup))
        #expect(other.growth == sample)
    }

    // MARK: Gold price

    @Test func goldPriceFollowsACurrencyChange() throws {
        let (store, _, _, suite) = try makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        _ = addProfile(store, "Layla")
        store.growth = sample
        let shown = GoldPriceField.text(for: store.growth.goldPricePerGram)

        store.updateActiveProfileSettings(currency: .usd)
        let converted = SupportedCurrency.cad.convert(100, to: .usd)
        #expect(abs(store.growth.goldPricePerGram - converted) < 0.0001)
        #expect(store.growth.gold == sample.gold)

        // The field shows the new price, and showing it doesn't round what's saved.
        let text = try #require(GoldPriceField.textToShow(typed: shown, saved: store.growth.goldPricePerGram))
        #expect(text == store.growth.goldPricePerGram.plainNumber)
        #expect(GoldPriceField.priceToSave(typed: text, saved: store.growth.goldPricePerGram) == nil)
    }

    @Test func goldPriceFollowsARestoredBackup() throws {
        let (store, _, _, suite) = try makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        _ = addProfile(store, "Layla")
        store.growth = sample
        let backup = try #require(store.exportBackupJSON())
        store.growth.goldPricePerGram = 80

        #expect(store.importBackupJSON(from: backup))
        #expect(store.growth.goldPricePerGram == 100)
        #expect(GoldPriceField.textToShow(typed: "80", saved: store.growth.goldPricePerGram) == "100")
    }

    @Test func goldPriceFollowsTheActiveProfile() throws {
        let (store, _, _, suite) = try makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let layla = addProfile(store, "Layla")
        store.growth = sample

        _ = addProfile(store, "Omar")
        #expect(store.growth.goldPricePerGram == 0)
        #expect(GoldPriceField.textToShow(typed: "100", saved: 0) == "")
        store.growth.goldPricePerGram = 55

        let laylaProfile = try #require(store.profiles.first { $0.id == layla })
        store.quickSignIn(profile: laylaProfile)
        #expect(store.growth.goldPricePerGram == 100)
        #expect(GoldPriceField.textToShow(typed: "55", saved: 100) == "100")
    }

    @Test(arguments: [("١٢٫٥", 12.5), ("12.50", 12.5), ("", 0), ("100", 100)])
    func goldPriceKeepsWhatWasTypedForTheSameAmount(typed: String, saved: Double) {
        #expect(GoldPriceField.textToShow(typed: typed, saved: saved) == nil)
        #expect(GoldPriceField.priceToSave(typed: typed, saved: saved) == nil)
    }

    @Test func typingAGoldPriceSavesIt() {
        #expect(GoldPriceField.priceToSave(typed: "95.5", saved: 100) == 95.5)
        #expect(GoldPriceField.priceToSave(typed: "", saved: 100) == 0)
        #expect(GoldPriceField.text(for: 0) == "")
    }

    // MARK: Release

    @Test func aNewUserStartsWithAnEmptyBudget() throws {
        let suite = "ca.sheridancollege.BudgetApp.release.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        // The same settings as the App Store build: owner profiles are allowed, but there's no password to make them with.
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: defaults, enableExternalSyncEffects: false,
                                 seedDefaultOwnerAccounts: true, ownerSeedPassword: nil)
        #expect(store.profiles.isEmpty)
        #expect(!store.isSignedIn)

        _ = addProfile(store, "Layla")
        #expect(store.activeProfile?.displayName == "Layla")
        #expect(store.transactions.isEmpty && store.monthlyBills.isEmpty && store.incomeSources.isEmpty)
        #expect(store.debts.isEmpty && store.savingsGoals.isEmpty && store.cards.isEmpty)
        #expect(store.growth.isEmpty && store.manualAssetsBalance == 0)
        #expect(store.cloudLinks.isEmpty && store.cloudDeletionPending.isEmpty)
    }

    @Test(arguments: ["h2", "H2E", " h2b "])
    func ownerUsernamesAreReserved(username: String) {
        #expect(AppDataStore.isReservedOwnerUsername(username.trimmingCharacters(in: .whitespaces).lowercased()))
    }

    @Test func ordinaryUsernamesAreFree() {
        #expect(!AppDataStore.isReservedOwnerUsername("layla"))
    }

    // MARK: Arabic

    @Test func investingAndInsightsScreensAreTranslated() {
        let texts = [
            "TOTAL NET WORTH", "ASSETS", "LIABILITIES", "Update Assets", "MONTH FORECAST", "Budget vs Actual by Category",
            "SAVINGS RATE", "Top Merchants", "TOTAL DEBT BALANCE", "Payoff Strategy", "Payoff Trajectory", "Goal Details",
            "New Savings Goal", "Edit Goal", "%ldK", "%ld days left", "%@ of %@", "Yes — Fits Comfortably",
            "Over Budget Warning", "This purchase exceeds your remaining limit by %@.", "That username is taken. Choose another one.",
        ]
        for text in texts { #expect(H2L10n.t(text, language: .arabic) != text, "\(text)") }
        #expect(String(format: H2L10n.t("%ldK", language: .arabic), 22) == "عيار 22")
    }
}
