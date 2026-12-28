import Foundation
import Testing
@testable import BudgetApp

@MainActor
struct AccountAndAutomationTests {
    private func makeStore(password: String = "Old-Password-77") -> (AppDataStore, String) {
        let suite = "ca.sheridancollege.BudgetApp.account.\(UUID().uuidString)"
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: UserDefaults(suiteName: suite)!, enableExternalSyncEffects: false, seedDefaultOwnerAccounts: false)
        _ = addProfile(store, name: "Layla Noor", username: "layla", password: password)
        return (store, suite)
    }

    private func addProfile(_ store: AppDataStore, name: String, username: String, password: String = "") -> UserAccountProfile {
        store.createFreshAccount(displayName: name, username: username, email: "layla.n@example.com", password: password, role: .personal,
                                 avatarEmoji: "💜", currency: .cad, themeAccent: .royalPurple)
    }

    // MARK: Paying bills & debts

    @Test func paidPurchaseIDMatchesTheOtherApps() throws {
        let id = try #require(UUID(uuidString: "11111111-1111-4111-8111-111111111111"))
        let day = CloudBudget.Day(year: 2027, month: 1, day: 1)
        #expect(BillPayment.purchaseID(for: id, cycleStart: day) == UUID(uuidString: "7b062a38-82db-574c-8f85-0d5385a28722"))
    }

    @Test func payingABillAddsOnePurchaseAndUndoingRemovesIt() {
        let (store, suite) = makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let bill = MonthlyBill(name: "Rent", amount: 900, dayOfMonth: 1, group: "Shelter")
        store.addBill(bill)
        let before = store.transactions.count
        store.toggleBillPaid(bill)
        #expect(store.transactions.count == before + 1)
        store.setBillPaid(id: bill.id, true)
        #expect(store.transactions.count == before + 1)
        store.toggleBillPaid(bill)
        #expect(store.transactions.count == before)
        #expect(store.monthlyBills.first { $0.id == bill.id }?.isPaidThisMonth == false)
    }

    @Test func payingADebtTwiceUndoesIt() {
        let (store, suite) = makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let debt = DebtItem(name: "Loan", monthlyPayment: 50, totalBalance: 30)
        store.addDebt(debt)
        let before = store.transactions.count
        store.toggleDebtPaid(debt)
        #expect(store.debts.first?.totalBalance == 0)
        #expect(store.transactions.first?.amount == 30)
        store.toggleDebtPaid(debt)
        #expect(store.debts.first?.totalBalance == 30)
        #expect(store.transactions.count == before)
    }

    // MARK: Passwords & usernames

    @Test func passwordRules() throws {
        let birthday = try #require(DateComponents(calendar: Calendar(identifier: .gregorian), year: 1999, month: 4, day: 12, hour: 12).date)
        let me = PersonalInfo(name: "Layla Noor", username: "lnoor", email: "layla.n@example.com", phone: "+1 (905) 555-0142", birthDate: birthday)
        #expect(PasswordRule.unmet(by: "Purple-Tree-58", personal: me).isEmpty)
        #expect(PasswordRule.unmet(by: "Tr-5a", personal: me) == [.length])
        #expect(PasswordRule.unmet(by: "purple-tree-58", personal: me) == [.uppercase])
        #expect(PasswordRule.unmet(by: "PURPLE-TREE-58", personal: me) == [.lowercase])
        #expect(PasswordRule.unmet(by: "Purple-Tree-Sky", personal: me) == [.number])
        #expect(PasswordRule.unmet(by: "PurpleTree58", personal: me) == [.special])
        for personal in ["My-Layla-Pass-58", "Purple-Tree-1999", "Purple-5550142-x", "Purple-041299-x"] {
            #expect(PasswordRule.unmet(by: personal, personal: me) == [.notPersonal])
        }
    }

    @Test func usernamesAreNeverShared() {
        let (store, suite) = makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        #expect(!store.isUsernameAvailable(" LAYLA "))
        #expect(!store.isUsernameAvailable("h2"))
        #expect(store.isUsernameAvailable("omar"))
        #expect(addProfile(store, name: "Other", username: "Layla").username == "layla2")
    }

    @Test func connectedAccountsSwitchWithoutSigningIn() throws {
        let (store, suite) = makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let personal = try #require(store.activeProfile)
        #expect(store.linkedAccounts.map(\.id) == [personal.id])

        // Nothing is switchable until it's connected.
        let business = addProfile(store, name: "Layla Shop", username: "laylashop", password: "Shop-Window-41")
        store.switchToLinkedAccount(personal.id)
        #expect(store.activeProfileId == business.id)
        guard case .failure(.wrongPassword) = store.confirmPassword("nope", for: personal) else { Issue.record("Wrong password"); return }

        store.connectAccounts(business.id, personal.id)
        #expect(Set(store.linkedAccounts.map(\.id)) == [personal.id, business.id])
        store.switchToLinkedAccount(personal.id)
        #expect(store.activeProfileId == personal.id)
        // Each keeps its own password.
        #expect(store.activeProfile?.verifyPassword("Shop-Window-41") == false)

        store.disconnectAccount(business.id)
        #expect(store.linkedAccounts.map(\.id) == [personal.id])
    }

    @Test func theWatchGetsOnlyMyAccountsWithoutSecrets() throws {
        let (store, suite) = makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let personal = try #require(store.activeProfile)
        _ = addProfile(store, name: "Omar", username: "omar", password: "Someone-Else-33")
        let business = addProfile(store, name: "Layla Shop", username: "laylashop", password: "Shop-Window-41")
        store.connectAccounts(business.id, personal.id)

        let packet = store.buildWatchPacket()
        #expect(Set(packet.profiles.map(\.id)) == [personal.id, business.id])
        #expect(Set(packet.bundles.map(\.accountId)) == [personal.id, business.id])
        #expect(packet.activeAccountId == business.id)
        #expect(packet.profiles.allSatisfy { $0.passwordHash.isEmpty && $0.salt.isEmpty && $0.twoFactorSecret == nil && $0.recoveryCodeHashes.isEmpty })

        // What's logged on the Watch reaches the right account, once.
        let coffee = AppTransaction(title: "Coffee", amount: 4, type: .expense, categoryId: try #require(store.categories.first).id)
        store.importCompanionTransactions([coffee], accountId: business.id)
        store.importCompanionTransactions([coffee], accountId: business.id)
        #expect(store.transactions.filter { $0.id == coffee.id }.count == 1)
    }

    @Test func kidsCannotBeConnectedToAParent() throws {
        let (store, suite) = makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let parent = try #require(store.activeProfile)
        let kid = store.createFreshAccount(displayName: "Noor", username: "noor", email: "", password: "", role: .kid,
                                           avatarEmoji: "🧒", currency: .cad, themeAccent: .royalPurple)
        store.connectAccounts(parent.id, kid.id)
        #expect(store.linkedAccounts.map(\.id) == [kid.id])
        #expect(store.connectableAccounts.isEmpty)
    }

    @Test func changingThePasswordKeepsRecoveryCodesWorking() throws {
        let (store, suite) = makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let codes = try #require(store.regenerateRecoveryCodes(password: "Old-Password-77"))
        guard case .success = store.changeActivePassword(current: "Old-Password-77", new: "Purple-Tree-58", confirm: "Purple-Tree-58") else {
            Issue.record("The password should change"); return
        }
        guard case .success = store.resetPasswordWithRecoveryCode(usernameOrEmail: "layla", recoveryCode: codes[0], newPassword: "Green-River-91", confirm: "Green-River-91") else {
            Issue.record("Recovery codes should still work"); return
        }
    }

    @Test func authenticatorCodeResetsThePasswordAndWrongCodesLockIt() throws {
        let (store, suite) = makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        func reset(_ code: String) -> Result<Void, PasswordResetError> {
            store.resetPasswordWithAuthenticator(usernameOrEmail: "layla", code: code, newPassword: "Purple-Tree-58", confirm: "Purple-Tree-58")
        }
        guard case .failure(.twoFactorNotSetUp) = reset("123456") else { Issue.record("2FA is off"); return }
        let secret = try #require(store.beginTwoFactorEnrollment()).secret
        _ = store.confirmTwoFactorEnrollment(secret: secret, code: try #require(TOTP.code(secret: secret)))
        for _ in 0..<SignInThrottle.freeAttempts { _ = reset("not-a-code") }
        guard case .failure(.lockedOut) = reset(try #require(TOTP.code(secret: secret))) else { Issue.record("Should be locked"); return }

        let later = Date().addingTimeInterval(60)
        let code = try #require(TOTP.code(secret: secret, at: later))
        guard case .success = store.resetPasswordWithAuthenticator(usernameOrEmail: "layla", code: code, newPassword: "Purple-Tree-58", confirm: "Purple-Tree-58", now: later) else {
            Issue.record("A valid code should work after the lockout"); return
        }
        #expect(store.activeProfile?.verifyPassword("Purple-Tree-58") == true)
    }

    @Test func erasingKeepsTheAccountAndLogin() throws {
        let (store, suite) = makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let id = try #require(store.activeProfileId)
        store.addTransaction(AppTransaction(title: "Lunch", amount: 12, type: .expense, categoryId: try #require(store.categories.first).id))
        store.addSavingsGoal(SavingsGoal(name: "Trip", targetAmount: 500, currentAmount: 20))
        store.eraseEverythingKeepingAccount()
        #expect(store.transactions.isEmpty && store.savingsGoals.isEmpty && !store.categories.isEmpty)
        #expect(store.activeProfileId == id && store.isSignedIn)
        #expect(store.activeProfile?.verifyPassword("Old-Password-77") == true)
    }

    @Test func erasingConnectedAccountsLeavesOthersAlone() throws {
        let (store, suite) = makeStore()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        func spend() throws { store.addTransaction(AppTransaction(title: "Lunch", amount: 12, type: .expense, categoryId: try #require(store.categories.first).id)) }
        let personal = try #require(store.activeProfile)
        try spend()
        let stranger = addProfile(store, name: "Omar", username: "omar")
        try spend()
        let business = addProfile(store, name: "Shop", username: "shop")
        try spend()
        store.connectAccounts(business.id, personal.id)

        store.eraseAllConnectedAccounts()
        #expect(store.transactions.isEmpty)
        store.switchToLinkedAccount(personal.id)
        #expect(store.activeProfileId == personal.id && store.transactions.isEmpty)
        store.quickSignIn(profile: stranger)
        #expect(store.transactions.count == 1)
    }

    @Test(arguments: [
        ("Got paid $2,000 paycheck", 2000.0, "Paycheck"),
        ("Log $18.40 lunch", 18.4, "Lunch"),
        ("Spent $1,250.75 at Costco", 1250.75, "Costco"),
        ("Corner Cafe 6.75", 6.75, "Corner Cafe"),
        ("2 tickets $30", 30.0, "2 Tickets")
    ])
    func readsTypedEntries(text: String, amount: Double, title: String) {
        let draft = FinanceIntelligenceService.deterministicParse(text, categories: [])
        #expect(draft.amount == amount)
        #expect(draft.title == title)
    }

    @Test func stalledWorkGivesUpOnTime() async throws {
        #expect(try await TimeLimit.run { 7 } == 7)
        await #expect(throws: CancellationError.self) {
            try await TimeLimit.run(.milliseconds(50)) { try await Task.sleep(for: .seconds(60)) }
        }
    }

    @Test func simplePINsAreRefused() {
        for pin in ["000000", "123456", "654321", "12345", "12a456"] { #expect(AppPIN.isTooSimple(pin)) }
        #expect(!AppPIN.isTooSimple("583920"))
    }

    // MARK: e-Transfers

    @Test(arguments: [
        ("INTERAC e-Transfer: You've received $1,250.50 from JOHN DOE and it has been automatically deposited. Reference Number: CAabc123X", 1250.50, "John Doe", true),
        ("Hi Hisham,\nSara Ali sent you $20.00 (CAD) by Interac e-Transfer.", 20, "Sara Ali", true),
        ("Your INTERAC e-Transfer to Mo Khan for $45.00 (CAD) was accepted.", 45, "Mo Khan", false),
        ("Interac e-Transfer: You sent $15.75 to Sara Ali.", 15.75, "Sara Ali", false),
        ("The money transfer you sent to OMAR for the amount of $80.00 was deposited.", 80, "Omar", false)
    ])
    func readsETransferMessages(text: String, amount: Double, person: String, isIncoming: Bool) throws {
        let transfer = try #require(ETransferMessage.parse(text))
        #expect(transfer.amount == amount)
        #expect(transfer.person == person)
        #expect(transfer.isIncoming == isIncoming)
    }

    @Test(arguments: [
        "Sara Ali has requested money: $20.00 by Interac e-Transfer.",
        "Your Interac e-Transfer of $20.00 to Mo Khan has expired.",
        "Your Interac e-Transfer to Mo Khan for $20.00 was cancelled.",
        "Your order of $20.00 from Pizza Place is ready."
    ])
    func ignoresMoneyThatDidNotMove(text: String) {
        #expect(ETransferMessage.parse(text) == nil)
    }

    @Test func namesMatchFriendsSafely() {
        #expect(AppDataStore.isSamePerson("Sam", "Sam Lee"))
        #expect(AppDataStore.isSamePerson("sam lee", "Sam Lee"))
        #expect(!AppDataStore.isSamePerson("Sam Lee", "Sam Roy"))
        #expect(!AppDataStore.isSamePerson("Sam", "Omar"))
    }

    // MARK: Friendly reminders

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @Test func checkInsStartFriendlyThenSayWeMissYou() {
        let notes = FriendlyReminders.checkIns(name: "Layla", times: [19 * 60], now: date(2027, 1, 10, 20), calendar: calendar, language: .english)
        // Tonight's time has passed, so the first one is tomorrow.
        #expect(notes.count == FriendlyReminders.days - 1)
        #expect(notes.first?.date == date(2027, 1, 11, 19))
        #expect(notes.allSatisfy { !($0.title + $0.body).contains("%@") && !($0.title + $0.body).contains("$") })
        let arabic = FriendlyReminders.checkIns(name: "Layla", times: [19 * 60], now: date(2027, 1, 10), calendar: calendar, language: .arabic)
        #expect(zip(arabic, FriendlyReminders.checkIns(name: "Layla", times: [19 * 60], now: date(2027, 1, 10), calendar: calendar, language: .english)).allSatisfy { $0.body != $1.body })
    }

    @Test func checkInsFollowTheChosenNumber() {
        let times = FriendlyReminders.suggestedTimes(3)
        let notes = FriendlyReminders.checkIns(name: "Layla", times: times, now: date(2027, 1, 10, 0), calendar: calendar, language: .english)
        // Three a day for two days, then one a day.
        #expect(notes.count == 3 * 2 + FriendlyReminders.days - 2)
        #expect(notes.prefix(3).map(\.date) == [date(2027, 1, 10, 9), date(2027, 1, 10, 14), date(2027, 1, 10, 20)])
        #expect(Set(notes.map(\.id)).count == notes.count)
        #expect(FriendlyReminders.times(from: FriendlyReminders.save(times)) == times)
        #expect(FriendlyReminders.times(from: "bad,9999") == [19 * 60])
    }

    @Test func birthdayNotesComeAMonthAWeekAndOnTheDay() {
        let born = date(2000, 6, 15)
        let notes = FriendlyReminders.birthdayNotes(name: "Layla", birthDate: born, now: date(2027, 1, 10), calendar: calendar, language: .english)
        #expect(notes.map(\.date) == [date(2027, 5, 16, 18), date(2027, 6, 8, 18), date(2027, 6, 15, 9)])
        #expect(notes.last?.title == "Happy birthday, Layla! 🎂")
        #expect(FriendlyReminders.daysUntilBirthday(born, now: date(2027, 6, 15), calendar: calendar) == 0)
        #expect(FriendlyReminders.nextBirthday(date(2004, 2, 29), after: date(2027, 1, 10), calendar: calendar) == date(2027, 2, 28, 0))
    }

    // MARK: Quick buttons

    @Test func quickButtonsFollowRealPurchases() {
        let category = UUID(), now = Date()
        func buy(_ title: String, _ amount: Double, daysAgo: Double) -> AppTransaction {
            AppTransaction(title: title, amount: amount, type: .expense, categoryId: category, date: now.addingTimeInterval(-daysAgo * 86_400))
        }
        let purchases = [
            buy("Tim Hortons", 4.5, daysAgo: 1), buy("tim hortons", 4, daysAgo: 5), buy("Tim Hortons", 4, daysAgo: 9),
            buy("Gas", 42, daysAgo: 2), buy("Gas", 38, daysAgo: 12), buy("Once", 9, daysAgo: 1), buy("Old", 9, daysAgo: 90), buy("Old", 9, daysAgo: 95)
        ]
        let entries = QuickLogSettings.habits(in: purchases, now: now) { _ in ("Food", "fork.knife") }
        #expect(entries.map(\.title) == ["Tim Hortons", "Gas"])
        #expect(entries.first?.amount == 4.5)
        #expect(QuickLogSettings.habits(in: [], now: now) { _ in nil }.isEmpty)
    }
}
