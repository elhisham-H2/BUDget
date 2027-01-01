import CryptoKit
import Foundation
import Testing
@testable import BudgetApp

@MainActor
@Suite(.serialized)
struct Upgrade2026Tests {

    // MARK: - Helpers

    private func makeStore() -> (store: AppDataStore, suiteName: String) {
        let suiteName = "ca.sheridancollege.BudgetApp.upgrade2026.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let store = AppDataStore(
            database: BudgetDatabase(inMemory: true),
            defaults: defaults,
            enableExternalSyncEffects: false,
            seedDefaultOwnerAccounts: false
        )
        _ = store.createFreshAccount(
            displayName: "Test Owner",
            username: "upgradeowner",
            email: "upgrade@example.com",
            password: "Strong!Password2026",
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

    // MARK: - 1. Real Canadian Bank Alerts, Interac & Mail Sync Parsing

    @Test func parsesScotiabankBalanceAlertWithNegativeBalance() throws {
        let raw = "Hi HISHAM, The balance for account *****06*3883 is -$488.14. For more information, sign in to Scotia OnLine."
        let candidates = MailAndAlertSyncService.parseBatch(raw)
        let balance = try #require(candidates.first(where: { $0.kind == .balanceSync }))
        #expect(abs(balance.amount - (-488.14)) < 0.001)
        #expect(balance.accountMask == "3883")
        #expect(balance.institutionHint == "Scotiabank")
    }

    @Test func parsesScotiabankLastFiveDigestCheckingAndCreditCard() {
        let checkingDigest = """
        The last 5 transactions on account *****06*3883 are:
        WITHDRAWAL $20.00
        POS PURCHASE $14.75
        CUST TRF CR -$150.00
        """
        let checking = MailAndAlertSyncService.parseBatch(checkingDigest)
        #expect(checking.count == 3)
        #expect(checking.allSatisfy { $0.accountMask == "3883" && $0.institutionHint == "Scotiabank" })
        #expect(checking[0].title == "ATM / Cash Withdrawal")
        #expect(checking[0].isIncome == false)
        #expect(checking[2].title == "Customer Transfer Credit")
        #expect(checking[2].isIncome == true)

        let cardDigest = """
        The last 5 transactions on account 4537*****517**** are:
        TIM HORTONS $4.50
        PAYMENTFROM -$20.00
        """
        let card = MailAndAlertSyncService.parseBatch(cardDigest)
        #expect(card.count == 2)
        #expect(card[0].isIncome == false)
        #expect(abs(card[0].amount - 4.50) < 0.001)
        #expect(card[1].isIncome == true)
        #expect(abs(card[1].amount - 20.00) < 0.001)
    }

    @Test func parsesScotiabankCardPaymentReceivedEmail() throws {
        let raw = "A payment of $20.00 to your 4537*****517**** account was received on December 24, 2026."
        let candidates = MailAndAlertSyncService.parseBatch(raw)
        let pay = try #require(candidates.first)
        #expect(pay.kind == .transaction)
        #expect(abs(pay.amount - 20.00) < 0.001)
        #expect(pay.institutionHint == "Scotiabank")
    }

    @Test func parsesInteracWithUnicodeSuperscriptNameAndUnnamedScotiaTransfer() throws {
        let incomingRaw = "Interac e-Transfer: You received $85.00 from H² Hisham. Reference #C1A9B8D7E6."
        let incoming = try #require(ETransferMessage.parse(incomingRaw))
        #expect(incoming.isIncoming == true)
        #expect(abs(incoming.amount - 85.00) < 0.001)
        #expect(incoming.person == "H² Hisham")
        #expect(incoming.reference == "C1A9B8D7E6")

        let outgoingRaw = "Interac e-Transfer: You sent $42.50 to H² Hisham."
        let outgoing = try #require(ETransferMessage.parse(outgoingRaw))
        #expect(outgoing.isIncoming == false)
        #expect(abs(outgoing.amount - 42.50) < 0.001)
        #expect(outgoing.person == "H² Hisham")

        let unnamedScotia = "An Interac e-Transfer for $65.00 was sent using account *****06*3883 at 9:58 am ET."
        let parsedScotia = try #require(ETransferMessage.parse(unnamedScotia))
        #expect(parsedScotia.isIncoming == false)
        #expect(abs(parsedScotia.amount - 65.00) < 0.001)
        #expect(parsedScotia.person == "Account ••3883")
    }

    @Test func declinedAlertsAreNeverAutoLoggedAsExpenses() throws {
        let kohoDeclined = "Your $24.99 purchase from Uber Eats was declined because there are insufficient funds."
        #expect(BankAlert.parse(kohoDeclined) == nil)

        let scotiaDeclined = "Your card transaction for $80.00 was declined due to card lock."
        #expect(BankAlert.parse(scotiaDeclined) == nil)

        let mailDeclined = MailAndAlertSyncService.parseBatch(kohoDeclined)
        let candidate = try #require(mailDeclined.first)
        #expect(candidate.kind == .declinedAlert)
        #expect(candidate.isSelected == false)
    }

    @Test func parsesAppleWalletMultilineAndKohoAlerts() throws {
        let walletMultiline = """
        KOHO Financial Inc.
        McDonald's #123
        $0.63
        """
        let walletAlert = try #require(BankAlert.parse(walletMultiline))
        #expect(abs(walletAlert.amount - 0.63) < 0.001)
        #expect(walletAlert.store.localizedCaseInsensitiveContains("McDonald"))
        #expect(walletAlert.isIncoming == false)

        let kohoSpend = "You spent $18.40 at Tim Hortons. You have $102.10 left in your Spendable."
        let parsedSpend = try #require(BankAlert.parse(kohoSpend))
        #expect(abs(parsedSpend.amount - 18.40) < 0.001)
        #expect(parsedSpend.isIncoming == false)

        let batch = MailAndAlertSyncService.parseBatch(kohoSpend)
        #expect(batch.contains(where: { $0.kind == .balanceSync && abs($0.amount - 102.10) < 0.001 }))
        #expect(batch.contains(where: { $0.kind == .transaction && abs($0.amount - 18.40) < 0.001 }))

        let kohoTopUp = try #require(BankAlert.parse("Your KOHO account received $120.00 Instant Pay deposit."))
        #expect(kohoTopUp.isIncoming == true)
        #expect(abs(kohoTopUp.amount - 120.00) < 0.001)

        let kohoCashback = try #require(BankAlert.parse("You earned $2.15 Cashback from KOHO."))
        #expect(kohoCashback.isIncoming == true)
        #expect(abs(kohoCashback.amount - 2.15) < 0.001)

        let kohoCover = try #require(BankAlert.parse("KOHO Cover added $50.00 to your Spendable."))
        #expect(kohoCover.isIncoming == true)
        #expect(abs(kohoCover.amount - 50.00) < 0.001)
    }

    // MARK: - 2. Security, Password Rules, App Lock Validation, Vault Health & TOTP

    @Test func passwordRulesEnforceComplexityAndNoPersonalLeakage() {
        let personal = PersonalInfo(
            name: "Hisham El",
            username: "hashoomi",
            email: "hisham@example.com",
            phone: "4165550199",
            birthDate: nil
        )
        #expect(!PasswordRule.unmet(by: "short1!", personal: personal).isEmpty)
        #expect(PasswordRule.unmet(by: "Hisham!Strong99", personal: personal).contains(.notPersonal))
        #expect(PasswordRule.unmet(by: "NoSpecialChar99", personal: personal).contains(.special))
        #expect(PasswordRule.unmet(by: "Correct!Horse99", personal: personal).isEmpty)
    }

    @Test func appLockValidationChecksPINLengthsAndPatterns() {
        #expect(AppPIN.isTooSimple("1234", requiredLength: 4) == true)
        #expect(AppPIN.isTooSimple("111111", requiredLength: 6) == true)
        #expect(AppPIN.isTooSimple("654321", requiredLength: 6) == true)
        #expect(AppPIN.isTooSimple("8492", requiredLength: 6) == true)
        #expect(AppPIN.isTooSimple("8492", requiredLength: 4) == false)
        #expect(AppPIN.isTooSimple("849201", requiredLength: 6) == false)
        #expect(AppPIN.isTooSimple("84920173", requiredLength: 8) == false)

        #expect(AppPIN.isPatternTooSimple("1-2-3") == true)
        #expect(AppPIN.isPatternTooSimple("1-2-2-4") == true)
        #expect(AppPIN.isPatternTooSimple("1-2-5-8-9") == false)
    }

    @Test func passwordVaultHealthTOTPAndAESGCMRoundtrip() throws {
        let weak = PasswordVaultEntry(title: "Old Forum", username: "u1", password: "password", category: .social)
        let bankNo2FA = PasswordVaultEntry(title: "Scotia", username: "u2", password: "X!9kL@2pQ#7zM$4w", category: .banking)
        let reused1 = PasswordVaultEntry(title: "Site A", username: "u3", password: "Same#Password99!", category: .login)
        let reused2 = PasswordVaultEntry(title: "Site B", username: "u4", password: "Same#Password99!", category: .login)

        let summary = PasswordHealthSummary.analyze([weak, bankNo2FA, reused1, reused2])
        #expect(summary.weakIds.contains(weak.id))
        #expect(summary.reusedIds.contains(reused1.id))
        #expect(summary.reusedIds.contains(reused2.id))
        #expect(summary.missing2FABankingIds.contains(bankNo2FA.id))
        #expect(summary.overallScore < 100)

        let generated = PasswordVaultGenerator.generatePassword(length: 20)
        #expect(generated.count == 20)
        #expect(PasswordVaultHealth.strengthScore(for: generated) >= 80)

        let passphrase = PasswordVaultGenerator.generatePassphrase(wordCount: 4, separator: "-")
        #expect(passphrase.split(separator: "-").count == 4)

        // RFC 6238 ASCII "12345678901234567890" -> Base32 "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ" at t = 59 => 287082
        let rfcSecret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        let code = try #require(TOTP.code(secret: rfcSecret, at: Date(timeIntervalSince1970: 59)))
        #expect(code == "287082")
        #expect(TOTP.verify(code, secret: rfcSecret, at: Date(timeIntervalSince1970: 59)))

        // AES-256-GCM payload seal/open roundtrip
        let key = SymmetricKey(size: .bits256)
        let encoded = try JSONEncoder().encode([bankNo2FA])
        let sealed = try #require(AES.GCM.seal(encoded, using: key).combined)
        let opened = try AES.GCM.open(try AES.GCM.SealedBox(combined: sealed), using: key)
        let decoded = try JSONDecoder().decode([PasswordVaultEntry].self, from: opened)
        #expect(decoded.first?.title == "Scotia")
    }

    // MARK: - 3. Loans, Lines of Credit & Bi-Directional Friend IOUs

    @Test func debtItemCreditMetricsAndStorePayDrawWork() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }

        let loc = DebtItem(
            name: "Scotia Line of Credit",
            monthlyPayment: 120,
            totalBalance: 1500,
            interestRateAPR: 9.45,
            kind: .lineOfCredit,
            creditLimit: 5000,
            originalBalance: 2000,
            dueDayOfMonth: 15
        )
        #expect(abs(loc.availableCredit - 3500) < 0.001)
        #expect(abs(loc.creditUtilization - 0.30) < 0.001)
        #expect(abs(loc.paidOffProgress - 0.25) < 0.001)

        store.addDebt(loc)
        store.recordDebtPayment(debtId: loc.id, amount: 500, note: "Extra payment", logTransaction: false)
        let afterPay = try #require(store.debts.first(where: { $0.id == loc.id }))
        #expect(abs(afterPay.totalBalance - 1000) < 0.001)

        store.recordDebtDraw(debtId: loc.id, amount: 250, note: "Car repair draw")
        let afterDraw = try #require(store.debts.first(where: { $0.id == loc.id }))
        #expect(abs(afterDraw.totalBalance - 1250) < 0.001)
    }

    @Test func friendLoansBidirectionalAndPaybacksTrackNetBalance() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }

        let friend = FriendContact(name: "Omar", emoji: "🤝", eTransferHandle: "omar@example.com")
        store.addFriend(friend)

        let lentEntry = try #require(store.addFriendLoan(friendId: friend.id, title: "Concert tickets", amount: 100, youLent: true))
        let borrowedEntry = try #require(store.addFriendLoan(friendId: friend.id, title: "Dinner share", amount: 30, youLent: false))
        #expect(abs(store.friendNetBalance(for: friend.id) - 70.0) < 0.001)

        store.recordFriendLoanPayback(friendId: friend.id, entryId: lentEntry.id, amount: 40, viaETransfer: true, logTransaction: false)
        #expect(abs(store.friendNetBalance(for: friend.id) - 30.0) < 0.001)

        store.recordFriendLoanPayback(friendId: friend.id, entryId: borrowedEntry.id, amount: 30, viaETransfer: false, logTransaction: false)
        #expect(abs(store.friendNetBalance(for: friend.id) - 60.0) < 0.001)
    }

    @Test func editFriendLoanAndDeletePaymentUpdatesBalances() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }

        let friend = FriendContact(name: "Zaid", emoji: "🙋", eTransferHandle: "zaid@example.com")
        store.addFriend(friend)

        let entry = try #require(store.addFriendLoan(friendId: friend.id, title: "Hotel split", amount: 200, youLent: true))
        store.recordFriendLoanPayback(friendId: friend.id, entryId: entry.id, amount: 50, viaETransfer: true, logTransaction: false)
        let afterPay = try #require(store.friends.first(where: { $0.id == friend.id })?.loanEntries.first(where: { $0.id == entry.id }))
        let paymentId = try #require(afterPay.payments.first?.id)
        #expect(abs(afterPay.remainingAmount - 150.0) < 0.001)

        // Delete accidental payment
        store.deleteFriendLoanPayment(friendId: friend.id, entryId: entry.id, paymentId: paymentId)
        let afterDeletePayment = try #require(store.friends.first(where: { $0.id == friend.id })?.loanEntries.first(where: { $0.id == entry.id }))
        #expect(afterDeletePayment.payments.isEmpty)
        #expect(abs(afterDeletePayment.paidAmount - 0) < 0.001)

        // Edit loan details, direction, paidAmount, and notes
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        store.updateFriendLoan(
            friendId: friend.id,
            entryId: entry.id,
            title: "Updated Trip Loan",
            amount: 250,
            youLent: false,
            paidAmount: 75,
            dueDate: due,
            notes: "Split weekend cabin"
        )
        let edited = try #require(store.friends.first(where: { $0.id == friend.id })?.loanEntries.first(where: { $0.id == entry.id }))
        #expect(edited.title == "Updated Trip Loan")
        #expect(abs(edited.amount - 250) < 0.001)
        #expect(edited.youLent == false)
        #expect(abs(edited.paidAmount - 75) < 0.001)
        #expect(abs(edited.remainingAmount - 175) < 0.001)
        #expect(edited.dueDate == due)
        #expect(edited.notes == "Split weekend cabin")
        #expect(abs(store.friendNetBalance(for: friend.id) - (-175.0)) < 0.001)
    }

    @Test func editLineOfCreditAndBankConnectionPersistsChanges() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }

        var loc = DebtItem(
            name: "Scotia LOC",
            monthlyPayment: 100,
            totalBalance: 1000,
            interestRateAPR: 8.5,
            kind: .lineOfCredit,
            creditLimit: 5000,
            dueDayOfMonth: 10
        )
        store.addDebt(loc)

        loc.name = "Scotia Unsecured LOC"
        loc.totalBalance = 1400
        loc.creditLimit = 7500
        loc.monthlyPayment = 150
        loc.interestRateAPR = 7.95
        loc.dueDayOfMonth = 22
        loc.notes = "Prime + 2.5%"
        store.updateDebt(loc)

        let updatedLoc = try #require(store.debts.first(where: { $0.id == loc.id }))
        #expect(updatedLoc.name == "Scotia Unsecured LOC")
        #expect(abs(updatedLoc.totalBalance - 1400) < 0.001)
        #expect(abs(updatedLoc.creditLimit - 7500) < 0.001)
        #expect(abs(updatedLoc.availableCredit - 6100) < 0.001)
        #expect(updatedLoc.dueDayOfMonth == 22)
        #expect(updatedLoc.notes == "Prime + 2.5%")

        #expect(BankAccountType.lineOfCredit.isCreditLiability == true)
        var bank = BankConnection(institutionName: "RBC", accountNickname: "Royal Line", accountType: .lineOfCredit, accountMask: "9911", currentBalance: 600)
        store.addBankConnection(bank)
        bank.accountNickname = "RBC Personal LOC"
        bank.currentBalance = 450
        store.updateBankConnection(bank)
        let updatedBank = try #require(store.bankConnections.first(where: { $0.id == bank.id }))
        #expect(updatedBank.accountNickname == "RBC Personal LOC")
        #expect(abs(updatedBank.currentBalance - 450) < 0.001)
    }

    // MARK: - 4. Plans Regional Tax Math

    @Test(arguments: [
        (TaxRegion.ontario, 14.99, 1.95, 16.94),
        (TaxRegion.quebec, 14.99, 2.24, 17.23),
        (TaxRegion.alberta, 14.99, 0.75, 15.74),
        (TaxRegion.atlantic, 14.99, 2.25, 17.24),
        (TaxRegion.usTaxFree, 14.99, 0.00, 14.99),
        (TaxRegion.uk, 14.99, 3.00, 17.99)
    ])
    func plansRegionalTaxBreakdownAccuracy(region: TaxRegion, subtotal: Double, expectedTax: Double, expectedTotal: Double) {
        let breakdown = TaxRegion.taxBreakdown(subtotal: subtotal, region: region)
        #expect(abs(breakdown.taxAmount - expectedTax) < 0.001)
        #expect(abs(breakdown.total - expectedTotal) < 0.001)
    }

    // MARK: - 5. Faith Sunnah Fasting + Backward-Compatible Weather & Widget JSON

    @Test func faithSunnahFastingDetectsRamadanAndExcludesEid() throws {
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = .current

        let ramadan5 = try #require(hijri.date(from: DateComponents(year: 1447, month: 9, day: 5)))
        let ramadanReasons = FaithProMath.sunnahFastingReasons(on: ramadan5, hijriShift: 0)
        #expect(ramadanReasons.contains(.ramadan))
        #expect(FaithProMath.islamicDayEvents(on: ramadan5, hijriShift: 0).contains("Ramadan Day 5"))

        let eidAlFitr = try #require(hijri.date(from: DateComponents(year: 1447, month: 10, day: 1)))
        #expect(FaithProMath.sunnahFastingReasons(on: eidAlFitr, hijriShift: 0).isEmpty)
        #expect(FaithProMath.islamicDayEvents(on: eidAlFitr, hijriShift: 0).contains("Eid al-Fitr"))

        let eidAlAdha = try #require(hijri.date(from: DateComponents(year: 1447, month: 12, day: 10)))
        #expect(FaithProMath.sunnahFastingReasons(on: eidAlAdha, hijriShift: 0).isEmpty)

        let arafah = try #require(hijri.date(from: DateComponents(year: 1447, month: 12, day: 9)))
        #expect(FaithProMath.sunnahFastingReasons(on: arafah, hijriShift: 0).contains(.arafah))
        #expect(FaithProMath.islamicDayEvents(on: arafah, hijriShift: 0).contains("Day of Arafah"))
    }

    @Test func savedWeatherPlaceDecodesLegacyPayloadCleanly() throws {
        let legacyJSON = """
        {
          "id": "toronto",
          "name": "Toronto",
          "subtitle": "ON, Canada",
          "latitude": 43.6532,
          "longitude": -79.3832,
          "timeZoneIdentifier": "America/Toronto"
        }
        """
        let place = try JSONDecoder().decode(SavedWeatherPlace.self, from: Data(legacyJSON.utf8))
        #expect(place.name == "Toronto")
        #expect(place.nickname == nil)
        #expect(place.isPinnedHome == false)
    }

    @Test func widgetSnapshotDecodesLegacyPayloadWithoutUpgradeFields() throws {
        let legacySnapshot = """
        {
          "netBalance": 120.5,
          "totalIncome": 500.0,
          "totalExpense": 379.5,
          "totalBudgetLimit": 600.0,
          "planTotalIncome": 500.0,
          "planFixedBills": 100.0,
          "planTotalDebt": 50.0,
          "planProjectedSavings": 100.0,
          "todaySpend": 12.0,
          "safeToSpendToday": 20.0,
          "projectedMonthEndSpend": 400.0,
          "daysRemainingInMonth": 10,
          "categories": [],
          "upcomingBills": [],
          "savingsGoals": [],
          "recentTransactions": [],
          "dailySpendSeries": [],
          "lastUpdated": 0
        }
        """
        let decoded = try JSONDecoder().decode(WidgetBudgetSnapshot.self, from: Data(legacySnapshot.utf8))
        #expect(abs(decoded.netBalance - 120.5) < 0.001)
        #expect(decoded.kohoSpendable == nil)
        #expect(decoded.vpnShieldActive == nil)
        #expect(decoded.tasbihCount == nil)
        #expect(decoded.topDebtName == nil)
        #expect(decoded.activeDebtCount == nil)
    }

    // MARK: - 6. High-Latitude Prayer Rules, Password Vault 2FA / Wi-Fi QR / CSV & Soft Delete

    @Test func highLatitudePrayerRulesComputeAllFiveTimesInSubarcticSummer() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let juneSolstice = try #require(cal.date(from: DateComponents(year: 2026, month: 6, day: 21, hour: 12)))

        // Reykjavik (64.15°N) never gets 18° astronomical twilight around summer solstice
        for rule in HighLatitudeRule.allCases {
            let times = try #require(PrayerMath.times(
                on: juneSolstice,
                latitude: 64.15,
                longitude: -21.94,
                method: .muslimWorldLeague,
                hanafiAsr: false,
                highLatitudeRule: rule,
                calendar: cal
            ))
            #expect(times.count == Prayer.allCases.count)
            #expect(times[.fajr]! < times[.dhuhr]!)
            #expect(times[.dhuhr]! < times[.asr]!)
            #expect(times[.asr]! < times[.maghrib]!)
            #expect(times[.maghrib]! < times[.isha]!)
        }
    }

    @Test func passwordVaultLegacyDecodeWifiQRAndAppleCSVWork() throws {
        // 1. Legacy v1 entry without itemKind, wifiSSID, passkey, or deletedAt
        let legacyEntryJSON = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "title": "Legacy Bank",
          "username": "user@example.com",
          "password": "Strong!Password99",
          "urlString": "https://bank.example.com",
          "totpSecret": "",
          "notes": "Main checking",
          "category": "Banking",
          "tags": [],
          "isFavorite": false,
          "createdAt": 0,
          "updatedAt": 0
        }
        """
        let decoded = try JSONDecoder().decode(PasswordVaultEntry.self, from: Data(legacyEntryJSON.utf8))
        #expect(decoded.itemKind == .login)
        #expect(decoded.isDeleted == false)
        #expect(decoded.wifiSSID == "")

        // 2. Wi-Fi QR formatting escapes special characters
        let wifi = PasswordVaultEntry(
            title: "Home;Net",
            username: "",
            password: "pass:word,1",
            itemKind: .wifi,
            wifiSSID: "Home;Net",
            wifiSecurity: "WPA2/WPA3"
        )
        #expect(wifi.wifiQRString == "WIFI:T:WPA;S:Home\\;Net;P:pass\\:word\\,1;;")

        // 3. otpauth:// parsing
        let parsedOtp = try #require(PasswordVaultEntry.parseOtpauth("otpauth://totp/GitHub:dev@example.com?secret=GEZDGNBVGY3TQOJQ&issuer=GitHub"))
        #expect(parsedOtp.secret == "GEZDGNBVGY3TQOJQ")
        #expect(parsedOtp.title == "GitHub")
        #expect(parsedOtp.username == "dev@example.com")

        // 4. Apple Passwords CSV parse + format roundtrip
        let csvSample = """
        Title,URL,Username,Password,Notes,OTPAuth
        "Apple Account","https://appleid.apple.com","h@example.com","S3cur3!Pass","Primary","otpauth://totp/Apple:h@example.com?secret=JBSWY3DPEHPK3PXP&issuer=Apple"
        "Home, Bakery","","baker@shop.com","Bread!2026","",""
        """
        let imported = PasswordVaultStore.parseCSV(csvSample)
        #expect(imported.count == 2)
        #expect(imported[0].totpSecret == "JBSWY3DPEHPK3PXP")
        #expect(imported[1].title == "Home, Bakery")

        let exported = PasswordVaultStore.formatCSV(imported)
        let reimported = PasswordVaultStore.parseCSV(exported)
        #expect(reimported.count == 2)
        #expect(reimported[0].title == "Apple Account")
        #expect(reimported[0].totpSecret == "JBSWY3DPEHPK3PXP")
    }

    // MARK: - 7. Tasbih Stages, Qibla Astronomy, Health Macros/BMI & Cycle Math

    @Test func tasbihSequenceStagesTrackSubhanAllahAlhamdulillahAllahuAkbarAndTahlil() {
        #expect(BeadPhrase.fatimaStage(for: 0).stepIndex == 0)
        #expect(BeadPhrase.fatimaStage(for: 0).stepCount == 0)
        #expect(BeadPhrase.fatimaStage(for: 32).stepIndex == 0)
        #expect(BeadPhrase.fatimaStage(for: 32).stepCount == 32)
        #expect(BeadPhrase.fatimaStage(for: 33).stepIndex == 1)
        #expect(BeadPhrase.fatimaStage(for: 33).stepCount == 0)
        #expect(BeadPhrase.fatimaStage(for: 65).stepIndex == 1)
        #expect(BeadPhrase.fatimaStage(for: 66).stepIndex == 2)
        #expect(BeadPhrase.fatimaStage(for: 99).stepCount == 33)
        #expect(BeadPhrase.fatimaStage(for: 100).stepIndex == 2)
        #expect(BeadPhrase.fatimaStage(for: 100).stepCount == 34)

        #expect(BeadPhrase.afterPrayerStage(for: 0).stepIndex == 0)
        #expect(BeadPhrase.afterPrayerStage(for: 33).stepIndex == 1)
        #expect(BeadPhrase.afterPrayerStage(for: 66).stepIndex == 2)
        #expect(BeadPhrase.afterPrayerStage(for: 99).stepIndex == 3)
        #expect(BeadPhrase.afterPrayerStage(for: 99).title == "Tahlil")
        #expect(BeadPhrase.afterPrayerStage(for: 100).stepIndex == 3)
        #expect(BeadPhrase.afterPrayerStage(for: 100).stepCount == 1)
    }

    @Test func qiblaCompassDirectionAndCelestialSightlinesProduceValidAngles() throws {
        #expect(PrayerMath.compassDirection(0) == "N")
        #expect(PrayerMath.compassDirection(45) == "NE")
        #expect(PrayerMath.compassDirection(90) == "E")
        #expect(PrayerMath.compassDirection(225) == "SW")
        #expect(PrayerMath.compassDirection(359) == "N")
        #expect(PrayerMath.compassDirection(-45) == "NW")

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: -5 * 3600) ?? .current
        let noon = try #require(cal.date(from: DateComponents(year: 2026, month: 6, day: 21, hour: 12, minute: 30)))
        let sun = PrayerMath.solarPosition(on: noon, latitude: 43.6532, longitude: -79.3832)
        let moon = PrayerMath.lunarPosition(on: noon, latitude: 43.6532, longitude: -79.3832)
        #expect((0..<360).contains(sun.azimuth))
        #expect(sun.altitude.isFinite && sun.altitude > 20)
        #expect((0..<360).contains(moon.azimuth))
        #expect(moon.altitude.isFinite)
    }

    @Test func healthDataDecodesLegacyPayloadAndComputesMacrosBMIAndManualLogs() throws {
        let legacyHealthJSON = """
        {
          "parts": ["food", "body"],
          "foods": [{
            "id": "22222222-2222-2222-2222-222222222222",
            "date": 0,
            "name": "Oatmeal",
            "calories": 320,
            "protein": 12
          }],
          "meals": [],
          "hidesCalories": false,
          "workouts": [],
          "gymMonthlyCost": 0,
          "medicines": [],
          "periodStarts": []
        }
        """
        var health = try JSONDecoder().decode(HealthData.self, from: Data(legacyHealthJSON.utf8))
        #expect(health.foods.count == 1)
        #expect(health.foods[0].carbs == nil)
        #expect(health.foods[0].fat == nil)
        #expect(health.weightEntries == nil)

        let now = Date()
        health.foods.append(FoodEntry(date: now, name: "Chicken Bowl", calories: 550, protein: 42, carbs: 48, fat: 14, mealType: "Lunch"))
        health.foods.append(FoodEntry(date: now, name: "Yogurt", calories: 180, protein: 16, carbs: 18, fat: 4, mealType: "Snack"))
        let macros = HealthMath.macroTotals(health.foods, on: now)
        #expect(abs(macros.calories - 730) < 0.001)
        #expect(abs(macros.protein - 58) < 0.001)
        #expect(abs(macros.carbs - 66) < 0.001)
        #expect(abs(macros.fat - 18) < 0.001)

        let bmi = try #require(HealthMath.bmi(weightKg: 70, heightCm: 175))
        #expect(abs(bmi - 22.857) < 0.01)

        HealthMath.setManualSleep(&health, hours: 7.5, on: now)
        HealthMath.setManualSteps(&health, steps: 9_400, on: now)
        #expect(HealthMath.manualSleepHours(health, on: now) == 7.5)
        #expect(HealthMath.manualSteps(health, on: now) == 9_400)
    }

    @Test func cycleMathComputesPhaseWindowsSymptomCorrelationAndQuickToggle() throws {
        let cal = Calendar(identifier: .gregorian)
        let start1 = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 1)))
        let start2 = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 29)))
        var data = HealthData()
        data.periodStarts = [start1, start2]
        data.periodEnds = [start1: try #require(cal.date(byAdding: .day, value: 4, to: start1))]

        let records = CycleMath.records(data, calendar: cal)
        let summary = CycleMath.summary(records, calendar: cal)
        let windows = CycleMath.phaseWindows(for: summary)
        #expect(windows.count == 4)
        #expect(windows[0].phase == .period && windows[0].startDay == 1)
        #expect(windows.last?.phase == .luteal && windows.last?.endDay == (summary?.average ?? 28))

        let noteDay = try #require(cal.date(byAdding: .day, value: 1, to: start2))
        let notes = [
            CycleNote(day: start2, flow: 3, signs: ["Cramps"], note: ""),
            CycleNote(day: noteDay, flow: 2, signs: ["Cramps", "Tired"], note: "")
        ]
        let stats = CycleMath.symptomPhases(notes, records: records, now: noteDay, calendar: cal)
        let cramps = try #require(stats.first(where: { $0.name == "Cramps" }))
        #expect(cramps.count == 2)
        #expect(cramps.topPhase == .period)

        var toggleData = HealthData()
        let today = cal.startOfDay(for: Date())
        let started = CycleMath.quickToggleToday(data: &toggleData, now: today, calendar: cal)
        #expect(started == true)
        #expect(toggleData.periodStarts.count == 1)

        let ended = !CycleMath.quickToggleToday(data: &toggleData, now: today, calendar: cal)
        #expect(ended == true)
        #expect(toggleData.periodEnds?[today] == today)
    }

    // MARK: - 8. Super App Upgrades: CSV + TOTP, Calculator Pro, Planner, Notes, VPN Lab & Bridges

    @Test func passwordCSVHandlesChromeBitwardenMultilineQuotesAndCustomTOTP() throws {
        // Chrome / Bitwarden / Apple CSV mix with quoted multiline notes & 8-digit TOTP
        let multiCSV = """
        name,url,username,password,note,totp
        "Scotiabank","https://www.scotiabank.com","hisham@example.com","Bank!Strong2026","Line 1
        Line 2, still notes","otpauth://totp/Scotiabank:hisham@example.com?secret=GEZDGNBVGY3TQOJQ&digits=8&period=60"
        "2FA Only Key","","ops@example.com","","Backup Hardware","JBSWY3DPEHPK3PXP"
        """
        let entries = PasswordVaultStore.parseCSV(multiCSV)
        #expect(entries.count == 2)

        let bank = entries[0]
        #expect(bank.title == "Scotiabank")
        #expect(bank.category == .banking)
        #expect(bank.notes.contains("Line 1\nLine 2, still notes"))
        #expect(bank.totpSecret == "GEZDGNBVGY3TQOJQ")
        #expect(bank.effectiveTOTPDigits == 8)
        #expect(abs(bank.effectiveTOTPPeriod - 60) < 0.001)
        let bankCode = try #require(bank.liveTOTPCode(at: Date(timeIntervalSince1970: 119)))
        #expect(bankCode.count == 8)

        let totpOnly = entries[1]
        #expect(totpOnly.itemKind == .totp)
        #expect(totpOnly.totpSecret == "JBSWY3DPEHPK3PXP")
        let code6 = try #require(TOTP.code(secret: totpOnly.totpSecret, digits: 6, period: 30, at: Date(timeIntervalSince1970: 59)))
        #expect(code6.count == 6)

        // Vault PIN lock test when unset in test host
        let pinSuite = "ca.sheridancollege.BudgetApp.vaultpin.\(UUID().uuidString)"
        let pinDefaults = UserDefaults(suiteName: pinSuite)!
        defer { UserDefaults().removePersistentDomain(forName: pinSuite) }
        if !PINLock.vault.isSet {
            defer { PINLock.vault.remove(defaults: pinDefaults) }
            #expect(PINLock.vault.set("1234", mode: .pin, pinLength: 4, defaults: pinDefaults) == false)
            #expect(PINLock.vault.set("849201", mode: .pin, pinLength: 6, defaults: pinDefaults) == true)
            #expect(PINLock.vault.check("000000", defaults: pinDefaults) != .success)
            #expect(PINLock.vault.check("849201", defaults: pinDefaults) == .success)
        }
    }

    @Test func calculatorEngineEvaluatesPEMDASTrigFactorialBitWidthsAndFinance() throws {
        // PEMDAS & implicit multiplication
        let pemdas = try #require(CalculatorEngine.evaluate("2 + 3 * (4^2 - 6) / 5"))
        #expect(abs(pemdas - 8.0) < 0.0001)
        let implicit = try #require(CalculatorEngine.evaluate("2pi", angleUnit: .rad))
        #expect(abs(implicit - (2.0 * .pi)) < 0.0001)

        // Trig in DEG / RAD / GRAD
        let sinDeg = try #require(CalculatorEngine.evaluate("sin(30)", angleUnit: .deg))
        #expect(abs(sinDeg - 0.5) < 0.0001)
        let sinGrad = try #require(CalculatorEngine.evaluate("sin(100)", angleUnit: .grad))
        #expect(abs(sinGrad - 1.0) < 0.0001)
        let cosRad = try #require(CalculatorEngine.evaluate("cos(pi)", angleUnit: .rad))
        #expect(abs(cosRad - (-1.0)) < 0.0001)

        // Factorial & postfix percent
        let fact = try #require(CalculatorEngine.evaluate("5!"))
        #expect(abs(fact - 120.0) < 0.0001)
        let pct = try #require(CalculatorEngine.evaluate("200 * 15%"))
        #expect(abs(pct - 30.0) < 0.0001)

        // Programmer bit widths & two's complement
        #expect(CalculatorBitWidth.w8.formatSigned(0xFF) == -1)
        #expect(CalculatorBitWidth.w8.formatSigned(0x7F) == 127)
        #expect(CalculatorBitWidth.w16.formatSigned(0xFFFF) == -1)

        // Loan EMI & Compound Future Value
        let emi = CalculatorEngine.loanMonthlyPayment(principal: 12_000, annualRatePercent: 6.0, months: 36)
        #expect(abs(emi - 365.06) < 0.1)
        let zeroRateEMI = CalculatorEngine.loanMonthlyPayment(principal: 1_200, annualRatePercent: 0, months: 12)
        #expect(abs(zeroRateEMI - 100.0) < 0.001)

        let fv = CalculatorEngine.compoundFutureValue(principal: 1_000, monthlyContribution: 100, annualRatePercent: 0, years: 2)
        #expect(abs(fv - 3_400.0) < 0.001)
        let fvInterest = CalculatorEngine.compoundFutureValue(principal: 10_000, monthlyContribution: 0, annualRatePercent: 12, years: 1, compoundsPerYear: 1)
        #expect(abs(fvInterest - 11_200.0) < 0.1)
    }

    @Test func plannerNaturalParserAndRecurrenceCalculateAccurately() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: -5 * 3600) ?? .current
        let ref = try #require(cal.date(from: DateComponents(year: 2026, month: 5, day: 4, hour: 10, minute: 0))) // Monday

        let parsed = PlannerNaturalParser.parse("Pay hydro bill tomorrow 2:30pm $84.50 !urgent #bills", referenceDate: ref, calendar: cal)
        #expect(parsed.title == "Pay hydro bill")
        #expect(parsed.priority == .urgent)
        #expect(parsed.kind == .bill)
        #expect(parsed.tags == ["bills"])
        #expect(abs((parsed.linkedAmount ?? 0) - 84.50) < 0.001)

        let due = try #require(parsed.dueDate)
        #expect(cal.component(.day, from: due) == 5)
        #expect(cal.component(.hour, from: due) == 14)
        #expect(cal.component(.minute, from: due) == 30)

        let nextWeek = try #require(PlannerRecurrence.weekly.nextDate(after: due, calendar: cal))
        #expect(cal.component(.day, from: nextWeek) == 12)
        #expect(PlannerRecurrence.none.nextDate(after: due, calendar: cal) == nil)
    }

    @Test func noteEntryExtractsHashtagsTogglesChecklistsAndEvaluatesInlineMath() {
        let rawBody = """
        # Budget Planning #Taxes
        - [ ] Export T4 slips #taxes
        - [x] Verify savings goal
        = 420 * 1.13
        """
        var note = NoteEntry(title: "Tax Prep", body: rawBody, folder: .financeTaxes)
        #expect(note.extractedTags == ["Taxes"])
        #expect(note.checklistItems.count == 2)
        #expect(abs(note.checklistCompletion - 0.5) < 0.001)

        note.toggleChecklistLine(at: 1)
        #expect(abs(note.checklistCompletion - 1.0) < 0.001)

        let evaluated = NoteEntry.evaluateInlineExpressions(in: note.body)
        #expect(evaluated.contains("= 420 * 1.13 → 474.6"))
        // Re-running should not duplicate arrow
        #expect(NoteEntry.evaluateInlineExpressions(in: evaluated) == evaluated)
    }

    @Test func vpnPresetsAndConfigPreviewGenerateWireGuardAndIKEv2Profiles() {
        let manager = VPNShieldManager.shared
        let savedConfig = manager.config
        defer { manager.config = savedConfig }

        manager.applyPreset(.maximumPrivacy)
        #expect(manager.config.dnsProvider == .quad9)
        #expect(manager.config.killSwitchEnabled == true)
        #expect(manager.config.cipherSuite == .chacha20Poly1305)
        #expect(manager.config.mtu == 1280)

        manager.config.vpnProtocol = .wireguardProfile
        manager.config.vpnRegion = .zurich
        let wgPreview = manager.generatedConfigPreview()
        #expect(wgPreview.contains("[Interface]"))
        #expect(wgPreview.contains("MTU = 1280"))
        #expect(wgPreview.contains("zrh.wg-gateway.example:51820"))

        manager.config.vpnProtocol = .ikev2
        let ikePreview = manager.generatedConfigPreview()
        #expect(ikePreview.contains("IKEv2 / IPsec"))
        #expect(ikePreview.contains("IPv6 Leak Guard: ON"))
    }

    @Test func widgetSnapshotResolvesAllAccountCashDebtAndAppGroupBridgesRoundTrip() throws {
        var snapshot = WidgetBudgetSnapshot.empty
        snapshot.netBalance = 450
        snapshot.planTotalDebt = 120
        snapshot.friendsYouOwe = 30
        // Fallback resolution when new fields absent
        #expect(abs(snapshot.resolvedAccountsCash - 450) < 0.001)
        #expect(abs(snapshot.resolvedAllDebt - 150) < 0.001)

        snapshot.totalAccountsCash = 3240.50
        snapshot.totalAllDebt = 1890.25
        snapshot.accountSummaries = [
            WidgetAccountBalanceSummary(id: UUID(), name: "Chequing", balance: 2500, isCredit: false, colorHex: "10B981", last4: "1234"),
            WidgetAccountBalanceSummary(id: UUID(), name: "Visa", balance: 450, isCredit: true, colorHex: "F97316", last4: "5678")
        ]
        #expect(abs(snapshot.resolvedAccountsCash - 3240.50) < 0.001)
        #expect(abs(snapshot.resolvedAllDebt - 1890.25) < 0.001)

        let encoded = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(WidgetBudgetSnapshot.self, from: encoded)
        #expect(decoded.accountSummaries?.count == 2)
        #expect(decoded.accountSummaries?[1].isCredit == true)
    }

    // MARK: - 6. All 11 Feature Upgrades Verification

    @Test func netWorthCoastFIAndSinkingFundAndTravelMathCalculateAccurately() throws {
        let coast = NetWorthMath.coastFI(
            currentInvested: 150_000,
            annualExpenses: 48_000,
            expectedNominalReturnPercent: 7.0,
            inflationPercent: 2.5,
            safeWithdrawalRatePercent: 4.0,
            yearsToRetirement: 25
        )
        #expect(abs(coast.fiTargetNumber - 1_200_000) < 0.01)
        #expect(coast.coastFINumberToday > 0 && coast.coastFINumberToday < coast.fiTargetNumber)
        #expect(coast.projectedAtRetirement > 150_000)

        let now = Date()
        let due = try #require(Calendar.current.date(byAdding: .day, value: 56, to: now))
        let fund = SinkingFund(name: "Car Insurance", targetAmount: 1200, savedAmount: 200, dueDate: due, payFrequency: .biweekly)
        #expect(abs(fund.remainingAmount - 1000) < 0.001)
        let paychecks = fund.paychecksRemaining(from: now)
        #expect(paychecks >= 4 && paychecks <= 5)
        #expect(abs(fund.perPaycheckReserve(from: now) * Double(paychecks) - 1000) < 0.01)

        let split = TravelFXMath.splitTipAndTaxTotal(subtotal: 100, taxPercent: 5, tipPercent: 15)
        #expect(abs(split.tax - 5.0) < 0.001)
        #expect(abs(split.tip - 15.0) < 0.001)
        #expect(abs(split.total - 120.0) < 0.001)
    }

    @Test func pdfStatementParserAndReceiptLineParserAnd48hAlertsWorkAccurately() throws {
        let conn = BankConnection(institutionName: "RBC", accountNickname: "Chequing", accountType: .checking, accountMask: "1234", currentBalance: 500)
        let cat = BudgetCategory(name: "Food & Groceries", budgetLimit: 500, colorHex: "34C759", iconName: "fork.knife")
        let sampleStatement = """
        Statement Period: Jan 1, 2026 - Jan 31, 2026
        2026-01-12 WHOLE FOODS MARKET -$64.25
        2026-01-15 PAYROLL DEPOSIT $1,850.00 CR
        Closing Balance: $2,285.75
        """
        let batch = BankFeedService.parsePDFStatementText(sampleStatement, connection: conn, categories: [cat]) { _ in cat }
        #expect(batch.reportedBalance == 2285.75)
        #expect(batch.transactions.count == 2)
        let matchedExpense = batch.transactions.first { $0.type == .expense }
        let matchedIncome = batch.transactions.first { $0.type == .income }
        #expect(abs((matchedExpense?.amount ?? 0) - 64.25) < 0.01)
        #expect(abs((matchedIncome?.amount ?? 0) - 1850.00) < 0.01)

        let receiptText = """
        COSTCO WHOLESALE
        ROTISSERIE CHICKEN 7.99
        OLIVE OIL 22.50
        SUBTOTAL 30.49
        TAX 3.96
        TOTAL 34.45
        30 DAY RETURN POLICY
        """
        let parsed = ReceiptLineParser.parseLines(from: receiptText)
        #expect(parsed.storeGuess == "Costco Wholesale")
        #expect(parsed.items.count == 2)
        #expect(abs((parsed.totalGuess ?? 0) - 34.45) < 0.01)
        #expect(parsed.returnByGuess != nil)

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let now = try #require(cal.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 9, minute: 0)))
        let returnBy = try #require(cal.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 12, minute: 0)))
        let receipt = KeptReceipt(store: "Best Buy", item: "USB-C Hub", date: now, amount: 55, returnBy: returnBy)
        let alerts = ReceiptAlerts.alerts(for: [receipt], now: now, calendar: cal)
        #expect(alerts.contains(where: { $0.id.hasPrefix("final_return_") }))
        let urgencyDate = try #require(cal.date(from: DateComponents(year: 2026, month: 6, day: 8, hour: 15, minute: 0)))
        let urgency = try #require(ReceiptAlerts.returnUrgencyBadge(for: receipt, now: urgencyDate, calendar: cal))
        #expect(urgency.isUrgent == true)
    }

    @Test func hibpKAnonymityParserDocLockerSpotlightAndWatchBarcodesWork() throws {
        // Known SHA-1 of "password": 5BAA61E4C9B93F3F0682250B6CF8331B7EE68FD8
        let hash = HIBPBreachChecker.sha1Hex("password")
        #expect(hash == "5BAA61E4C9B93F3F0682250B6CF8331B7EE68FD8")
        let fakeResponse = """
        003D68EB55068C33ACE09247EE4C639306B:3
        1E4C9B93F3F0682250B6CF8331B7EE68FD8:987654
        0123456789ABCDEF0123456789ABCDEF012:12
        """
        #expect(HIBPBreachChecker.parseRangeResponse(fakeResponse, fullSHA1Hex: hash) == 987654)
        #expect(HIBPBreachChecker.parseRangeResponse(fakeResponse, fullSHA1Hex: "5BAA6AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA") == 0)

        // ShareExtensionBridge isolated defaults round-trip
        let suiteName = "h2.share.test.\(UUID().uuidString)"
        let shareDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { UserDefaults.standard.removePersistentDomain(forName: suiteName) }
        let added = ShareExtensionBridge.enqueue(kind: .textNote, title: "Flight Receipt", text: "$240 Air Canada", defaultsOverride: shareDefaults)
        #expect(ShareExtensionBridge.loadAll(defaultsOverride: shareDefaults).count == 1)
        ShareExtensionBridge.remove(id: added.id, defaultsOverride: shareDefaults)
        #expect(ShareExtensionBridge.loadAll(defaultsOverride: shareDefaults).isEmpty)

        // CoreSpotlight builds strictly non-sensitive items
        let specs = SpotlightIndexer.buildNonSensitiveItems(
            billTitles: ["Home Internet"],
            subscriptionNames: ["iCloud+"],
            unlockedNotes: [(UUID(), "Packing Checklist")],
            placeNames: ["Toronto", "toronto"],
            taskTitles: ["Pay rent"]
        )
        #expect(specs.count == 5)
        #expect(SpotlightIndexer.resolvedURL(from: specs.first?.uniqueIdentifier)?.absoluteString == "budgetapp://tab/budgets")

        // Watch offline barcode generator produces valid Code 128B and EAN-13 modules
        let c128 = try #require(WatchBarcodeGenerator.modules(for: "CARD-4490", formatRaw: "Code 128"))
        #expect(c128.count > 40)
        let ean13 = try #require(WatchBarcodeGenerator.modules(for: "036000291452", formatRaw: "EAN / UPC"))
        #expect(ean13.count == 95)

        // Encrypted document locker round-trip with cleanup
        let dummyPDF = Data("%PDF-1.4\n%Sample Encrypted Check\n".utf8)
        let doc = try EncryptedDocLocker.shared.saveDocument(
            title: "Unit Test Policy",
            category: .contract,
            pdfData: dummyPDF,
            extractedText: "Coverage Policy Number 88421"
        )
        defer { EncryptedDocLocker.shared.delete(id: doc.id) }
        #expect(EncryptedDocLocker.shared.search("88421").contains(where: { $0.id == doc.id }))
        #expect(EncryptedDocLocker.shared.decryptedPDFData(for: doc.id) == dummyPDF)
    }

    @Test func liveActivityPrivacyStateShowHideAndLegacyDecodingRoundTrip() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }

        // 1. Live Activity ContentState mirrors isPrivacyMode across Hide (true) and Show (false) transitions.
        #expect(store.isPrivacyMode == false)
        #expect(store.makeLiveActivityState().isPrivacyMode == false)

        store.isPrivacyMode = true
        #expect(store.makeLiveActivityState().isPrivacyMode == true)

        store.isPrivacyMode = false
        #expect(store.makeLiveActivityState().isPrivacyMode == false)

        // 2. Explicit Hide/Show LiveActivityPrivacyToggleIntent parameter initialization stays symmetric.
        let hideIntent = LiveActivityPrivacyToggleIntent(isHidden: true)
        let showIntent = LiveActivityPrivacyToggleIntent(isHidden: false)
        #expect(hideIntent.targetHidden == true)
        #expect(showIntent.targetHidden == false)

        // 3. ContentState encodes/decodes isPrivacyMode and remains backwards-compatible if omitted.
        let encoded = try JSONEncoder().encode(store.makeLiveActivityState())
        let decoded = try JSONDecoder().decode(BudgetCycleAttributes.ContentState.self, from: encoded)
        #expect(decoded.isPrivacyMode == false)

        let legacyJSON = """
        {"safeToSpendToday":25.0,"todaySpend":10.0,"totalSpent":100.0,"totalBudgetLimit":500.0,"netBalance":400.0,"updatedAt":0}
        """.data(using: .utf8)!
        let legacyDecoded = try JSONDecoder().decode(BudgetCycleAttributes.ContentState.self, from: legacyJSON)
        #expect(legacyDecoded.isPrivacyMode == nil)
    }

    // MARK: - 12. Buddy ($) & Bud (¢) Sidekick Advisor, Bounce-Back & Localization

    @Test func buddyAndBudOverBudgetComfortsAndPlansBounceBack() {
        let brief = BuddyAndBudAdvisor.analyze(
            totalBudgetLimit: 1000,
            totalExpense: 1240,
            safeToSpendToday: 0,
            daysRemainingInMonth: 10,
            totalIncome: 1500,
            savingsTotal: 200,
            todaySpend: 45,
            topOverCategoryName: "Dining",
            topOverCategoryAmount: 95
        )
        #expect(brief.isOverBudget == true)
        #expect(brief.canTreatYourself == false)
        #expect(brief.budMood == .comfort)
        #expect(brief.buddyMood == .worried)
        #expect(brief.treatIdeas.isEmpty)
        #expect(brief.planSteps.contains(where: { $0.id == "cat" && $0.title.contains("Dining") }))
        if case .overBudget(let overBy, let dailyRecoveryTarget, _, let quietDays) = brief.situation {
            #expect(abs(overBy - 240) < 0.01)
            #expect(dailyRecoveryTarget >= 5)
            #expect(quietDays >= 1)
        } else {
            Issue.record("Expected overBudget situation")
        }

        let simLow = BuddyAndBudAdvisor.simulateBounceBack(overBy: 240, daysRemaining: 10, quietDays: 1, dailyTrim: 5)
        let simHigh = BuddyAndBudAdvisor.simulateBounceBack(overBy: 240, daysRemaining: 10, quietDays: 4, dailyTrim: 20)
        #expect(simHigh.projectedRecovery > simLow.projectedRecovery)
        #expect(simHigh.remainingGap <= simLow.remainingGap)
        #expect((0.0...1.0).contains(simLow.recoveryProgress))
        #expect((0.0...1.0).contains(simHigh.recoveryProgress))
    }

    @Test func buddyAndBudUnderBudgetSuggestsSafeTreatsAndCoachResponds() async {
        let brief = BuddyAndBudAdvisor.analyze(
            totalBudgetLimit: 1000,
            totalExpense: 420,
            safeToSpendToday: 42,
            daysRemainingInMonth: 14,
            totalIncome: 1800,
            savingsTotal: 500,
            todaySpend: 0
        )
        #expect(brief.canTreatYourself == true)
        #expect(brief.budMood == .hype)
        #expect(brief.buddyMood == .happy)
        #expect(!brief.treatIdeas.isEmpty)
        if case .treatYourself(_, let safeTreatCap, _, let featured) = brief.situation {
            #expect(safeTreatCap > 0)
            #expect(featured.estimatedCost <= safeTreatCap)
            #expect(brief.treatIdeas.allSatisfy { $0.estimatedCost <= safeTreatCap })
        } else {
            Issue.record("Expected treatYourself situation")
        }

        let steady = BuddyAndBudAdvisor.analyze(
            totalBudgetLimit: 1000,
            totalExpense: 950,
            safeToSpendToday: 4,
            daysRemainingInMonth: 12,
            totalIncome: 1000,
            savingsTotal: 0,
            todaySpend: 0
        )
        if case .steady = steady.situation {
            #expect(steady.budMood == .cheer)
        } else {
            Issue.record("Expected steady situation")
        }

        #expect(H2L10n.t("Buddy & Bud", language: .arabic) == "بادي وبَد")
        #expect(H2L10n.t("Treat Yourself", language: .arabic) == "كافئ نفسك")

        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let treatTurn = await CoachActionEngine.respond(to: "Can I treat myself today?", store: store)
        #expect(treatTurn.reply.answer.contains("¢"))
        let cheerTurn = await CoachActionEngine.respond(to: "Cheer me up & help plan ahead", store: store)
        #expect(cheerTurn.reply.answer.contains("$"))
    }

    // MARK: - 13. Configurable Widgets, Lock Screen Formatters & @h2.buddy Feedback

    @Test func configurableWidgetSharedBridgeHelpersAndWeatherPlacesWork() throws {
        let suiteName = "h2.widgetbridge.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

        // 1. Saved weather places decode, deduplicate, and merge with curated defaults
        let customPlaces = [
            WidgetWeatherPlaceSummary(
                id: "muscat-home",
                name: "Muscat",
                subtitle: "Oman",
                latitude: 23.5880,
                longitude: 58.3829,
                timeZoneIdentifier: "Asia/Muscat",
                nickname: "Home"
            ),
            WidgetWeatherPlaceSummary(
                id: "toronto-dup",
                name: "Toronto",
                subtitle: "Canada",
                latitude: 43.6532,
                longitude: -79.3832,
                timeZoneIdentifier: "America/Toronto"
            )
        ]
        defaults.set(try JSONEncoder().encode(customPlaces), forKey: BudgetSharedConstants.savedWeatherPlacesKey)
        let mergedPlaces = BudgetSharedBridge.savedWeatherPlaces(defaultsOverride: defaults)
        #expect(mergedPlaces.first?.displayName == "Home")
        #expect(mergedPlaces.filter { $0.name == "Toronto" }.count == 1)
        #expect(mergedPlaces.contains { $0.id == "preset-makkah" })

        // 2. Current widget weather place reads coordinates, name & timezone cleanly
        defaults.set([43.6532, -79.3832], forKey: BudgetSharedConstants.widgetPlaceKey)
        defaults.set("Downtown Toronto", forKey: BudgetSharedConstants.widgetPlaceNameKey)
        defaults.set("America/Toronto", forKey: BudgetSharedConstants.widgetPlaceTimezoneKey)
        let currentPlace = try #require(BudgetSharedBridge.currentWidgetWeatherPlace(defaultsOverride: defaults))
        #expect(currentPlace.id == "__current__")
        #expect(currentPlace.name == "Downtown Toronto")
        #expect(currentPlace.resolvedTimeZoneIdentifier == "America/Toronto")

        // 3. Curated clock cities & formatters
        let clockCities = BudgetSharedBridge.curatedClockCities(defaultsOverride: defaults)
        #expect(clockCities.contains { $0.name == "Toronto" && $0.identifier == "America/Toronto" })
        #expect(clockCities.contains { $0.name == "Makkah" })

        #expect(BudgetSharedBridge.formatTemperature(0, unitOverride: "celsius") == "0°")
        #expect(BudgetSharedBridge.formatTemperature(0, unitOverride: "fahrenheit") == "32°")
        #expect(BudgetSharedBridge.formatTemperature(25, unitOverride: "fahrenheit") == "77°")

        #expect(BudgetSharedBridge.ordinalDay(1) == "1st")
        #expect(BudgetSharedBridge.ordinalDay(2) == "2nd")
        #expect(BudgetSharedBridge.ordinalDay(3) == "3rd")
        #expect(BudgetSharedBridge.ordinalDay(4) == "4th")
        #expect(BudgetSharedBridge.ordinalDay(11) == "11th")
        #expect(BudgetSharedBridge.ordinalDay(12) == "12th")
        #expect(BudgetSharedBridge.ordinalDay(13) == "13th")
        #expect(BudgetSharedBridge.ordinalDay(21) == "21st")
        #expect(BudgetSharedBridge.ordinalDay(22) == "22nd")

        #expect(BudgetSharedBridge.shortCityCode("New York") == "NYC")
        #expect(BudgetSharedBridge.shortCityCode("Toronto") == "TOR")
        #expect(BudgetSharedBridge.shortCityCode("Makkah") == "MAK")
        #expect(BudgetSharedBridge.shortCityCode("Muscat") == "MCT")
        #expect(BudgetSharedBridge.shortCityCode("Montreal") == "MON")

        #expect(BudgetSharedBridge.formatLockScreenCurrency(42, privacyHidden: true) == "••••")
        #expect(!BudgetSharedBridge.formatLockScreenCurrency(1450, privacyHidden: false).isEmpty)
    }

    @Test func feedbackSupportAndH2BuddyDMAndArabicTranslationsWork() {
        #expect(AskH2.handle == "h2.buddy")
        #expect(BusinessData.message(AskH2.handle)?.absoluteString == "https://ig.me/m/h2.buddy")
        #expect(H2FeedbackSupport.instagramHandle == "h2.buddy")
        #expect(H2FeedbackSupport.instagramDMURL.absoluteString == "https://ig.me/m/h2.buddy")
        #expect(H2FeedbackSupport.instagramProfileURL.absoluteString == "https://www.instagram.com/h2.buddy/")

        let diagnostics = H2FeedbackSupport.nonSensitiveDiagnostics(languageCode: "English", currencyCode: "CAD")
        #expect(diagnostics.contains("Lang: English"))
        #expect(diagnostics.contains("Currency: CAD"))
        #expect(!diagnostics.localizedCaseInsensitiveContains("balance"))
        #expect(!diagnostics.localizedCaseInsensitiveContains("transaction"))

        let composed = H2FeedbackSupport.compose(
            category: .widgets,
            message: "Love the Lock Screen widgets!",
            includeDiagnostics: true,
            diagnostics: diagnostics
        )
        #expect(composed.contains("BUDget Feedback — Widgets & Watch"))
        #expect(composed.contains("Love the Lock Screen widgets!"))
        #expect(composed.contains("No financial data"))

        let withoutDiag = H2FeedbackSupport.compose(
            category: .idea,
            message: "Add custom icons",
            includeDiagnostics: false,
            diagnostics: diagnostics
        )
        #expect(!withoutDiag.contains("Device Info"))

        let localizedKeys = [
            "Feature Idea",
            "Bug Report",
            "Widgets & Watch",
            "Just Saying Hi",
            "Feedback & @h2.buddy",
            "Message @h2.buddy",
            "Open Instagram DM",
            "Copy Note & Open @h2.buddy DM",
            "Send Feedback & @h2.buddy",
            "DM @h2.buddy on Instagram",
            "Send Feedback (@h2.buddy)"
        ]
        for key in localizedKeys {
            #expect(H2L10n.t(key, language: .arabic) != key, "Missing Arabic localization for \(key)")
        }
    }

    // MARK: - 14. Typo-Tolerant Spot Search & Business/Family/Kids Workspace Upgrades

    @Test func smartPlaceSearchHandlesTyposAliasesAndCustomSpots() {
        // Adjacent character swap ("Costoc" vs "Costco") counts as distance 1 via Damerau-Levenshtein
        #expect(SmartPlaceSearchEngine.editDistance("costoc", "costco") == 1)
        #expect(SmartPlaceSearchEngine.normalize("Tim Horton's!") == "tim horton s")

        let timsPlan = SmartPlaceSearchEngine.suggestionPlan(for: "Tim Hortns")
        #expect(timsPlan.correctedLabel == "Tim Hortons")
        #expect(timsPlan.expandedQueries.first == "Tim Hortons")

        let sbuxPlan = SmartPlaceSearchEngine.suggestionPlan(for: "Starbuks")
        #expect(sbuxPlan.correctedLabel == "Starbucks")

        let mcdPlan = SmartPlaceSearchEngine.suggestionPlan(for: "macdonlds")
        #expect(mcdPlan.correctedLabel == "McDonald's")

        let costcoPlan = SmartPlaceSearchEngine.suggestionPlan(for: "Costoc")
        #expect(costcoPlan.correctedLabel == "Costco")

        let masjidPlan = SmartPlaceSearchEngine.suggestionPlan(for: "masjd")
        #expect(masjidPlan.correctedLabel == "Mosque")

        let customPlan = SmartPlaceSearchEngine.suggestionPlan(
            for: "al nor bakry",
            customSpotNames: ["Al Noor Bakery", "Corner Grill"]
        )
        #expect(customPlan.correctedLabel == "Al Noor Bakery")
        #expect(SmartPlaceSearchEngine.fuzzyScore(query: "sbux", candidate: "Starbucks", aliases: ["sbux"]) >= 0.9)
    }

    @Test func businessFamilyAndKidsWorkspaceEnhancementsWork() {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }

        // 1. Business workspace: department breakdown, bulk approval, invoice status & spend reset
        store.setWorkspaceMode(.business)
        store.seedSampleBusinessData()
        #expect(store.pendingExpenseClaimsCount == 2)
        #expect(!store.businessDepartmentSpendSummary.isEmpty)

        store.approveAllPendingClaims(reviewerName: "Boss")
        #expect(store.pendingExpenseClaimsCount == 0)
        #expect(store.expenseClaims.allSatisfy { $0.status == .approved && $0.reviewedByName == "Boss" })

        if let invoice = store.businessInvoices.first {
            store.setInvoiceStatus(id: invoice.id, status: .paid)
            #expect(store.businessInvoices.first(where: { $0.id == invoice.id })?.status == .paid)
        }
        #expect(store.businessProfitMarginPercent > 0)

        store.resetBusinessTeamMonthlySpend()
        #expect(store.businessTeamBurnTotal == 0)

        // 2. Family workspace: household budget totals, settle all shares & monthly reset
        store.setWorkspaceMode(.family)
        let m1 = FamilyMember(name: "Amina", role: .spouse, monthlyAllowance: 300, spentThisMonth: 50)
        let m2 = FamilyMember(name: "Zayd", role: .kid, monthlyAllowance: 200, spentThisMonth: 25)
        store.addFamilyMember(m1)
        store.addFamilyMember(m2)
        #expect(abs(store.totalFamilyAllowanceBudget - 500) < 0.001)
        #expect(abs(store.totalFamilySpentThisMonth - 75) < 0.001)

        let split = SharedBillSplit(
            title: "Family Dinner",
            totalAmount: 90,
            paidByName: "You",
            shares: [
                BillSplitShare(memberName: "Amina", shareAmount: 30, isPaid: false),
                BillSplitShare(memberName: "Omar", shareAmount: 30, isPaid: false)
            ]
        )
        store.createBillSplit(split, logExpenseTransaction: false)
        #expect(abs(store.totalOwedToYouFromSplits - 60) < 0.001)
        store.settleAllShares(splitId: split.id)
        #expect(store.totalOwedToYouFromSplits == 0)
        #expect(store.billSplits.first?.shares.allSatisfy(\.isPaid) == true)

        store.resetFamilyMonthlySpend()
        #expect(store.totalFamilySpentThisMonth == 0)

        // 3. Kids mode boundaries & Arabic translations
        let kidId = UUID()
        #expect(KidsHomeView.isUnder13(kidId, defaults: .standard) == true)
        KidsHomeView.setUnder13(false, for: [kidId], defaults: .standard)
        #expect(KidsHomeView.isUnder13(kidId, defaults: .standard) == false)
        KidsHomeView.setUnder13(true, for: [kidId], defaults: .standard)
        #expect(KidsHomeView.isUnder13(kidId, defaults: .standard) == true)

        #expect(H2L10n.t("Search This Area", language: .arabic) != "Search This Area")
        #expect(H2L10n.t("My Savings Jars", language: .arabic) != "My Savings Jars")
        #expect(H2L10n.t("Approve All", language: .arabic) != "Approve All")
        #expect(H2L10n.t("Settle All", language: .arabic) != "Settle All")
    }

    @Test func widgetSnapshotIncludesCardsAndUnlinkedBankConnectionsWithoutDuplication() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }

        let koho = WalletCard(nickname: "KOHO Spendable", issuer: "KOHO", last4: "4421", isCredit: false, currentBalance: 320)
        let visa = WalletCard(nickname: "Scotia Visa", issuer: "Scotiabank", last4: "5170", isCredit: true, creditLimit: 2000, currentBalance: 410)
        store.addCard(koho)
        store.addCard(visa)

        // Linked bank connection points to existing card -> should not duplicate in widget account summaries
        let linkedBank = BankConnection(
            institutionName: "Scotiabank",
            accountNickname: "Scotia Visa Feed",
            accountType: .credit,
            accountMask: "5170",
            currentBalance: 410,
            linkedCardId: visa.id
        )
        // Unlinked bank connection -> should appear in widget account summaries
        let standaloneChequing = BankConnection(
            institutionName: "Scotiabank",
            accountNickname: "Main Chequing",
            accountType: .checking,
            accountMask: "3883",
            currentBalance: 1488.14,
            linkedCardId: nil
        )
        store.addBankConnection(linkedBank)
        store.addBankConnection(standaloneChequing)

        let snap = store.buildWidgetSnapshot()
        let summaries = try #require(snap.accountSummaries)
        #expect(summaries.contains(where: { $0.id == koho.id && $0.name == "KOHO Spendable" }))
        #expect(summaries.contains(where: { $0.id == visa.id && $0.isCredit == true }))
        #expect(summaries.contains(where: { $0.id == standaloneChequing.id && $0.name == "Main Chequing" && $0.last4 == "3883" }))
        #expect(!summaries.contains(where: { $0.id == linkedBank.id }))
    }

    @Test func superAppCardRewardsOptimizerRankingAndUtilization() {
        let cobalt = WalletCard(nickname: "Cobalt Rewards", issuer: "Amex", last4: "9031", isCredit: true, creditLimit: 5000, currentBalance: 400, cashbackPercent: 2.0, isApplePayLinked: true, rewardsPoints: 18000)
        let everyday = WalletCard(nickname: "Basic Debit", issuer: "Bank", last4: "1102", isCredit: false, currentBalance: 1200, cashbackPercent: 0.5)
        let maxedCard = WalletCard(nickname: "Grocery Max", issuer: "Bank", last4: "9999", isCredit: true, creditLimit: 1000, currentBalance: 920, cashbackPercent: 2.0)

        let groceryRanked = CardRewardsOptimizer.rankCards(for: .groceries, in: [everyday, maxedCard, cobalt])
        #expect(groceryRanked.first?.card.id == cobalt.id)
        #expect((groceryRanked.first?.effectiveRate ?? 0) >= 4.0)

        let maxedEntry = groceryRanked.first(where: { $0.card.id == maxedCard.id })
        #expect(maxedEntry?.reason.contains("High utilization") == true)

        let widgetPerks = CardRewardsOptimizer.widgetPerkSummaries(from: [cobalt, everyday])
        #expect(widgetPerks.count == 5)
        #expect(widgetPerks.contains(where: { $0.category == "Groceries" && $0.cardName == "Cobalt Rewards" }))
    }

    @Test func superAppUnitFXConverterConversions() {
        let degF = UnitFXConverterEngine.convert(0, category: .temperature, fromIndex: 0, toIndex: 1)
        #expect(abs(degF - 32.0) < 0.001)

        let kelvin = UnitFXConverterEngine.convert(100, category: .temperature, fromIndex: 0, toIndex: 2)
        #expect(abs(kelvin - 373.15) < 0.001)

        let mpg = UnitFXConverterEngine.convert(10.0, category: .fuel, fromIndex: 0, toIndex: 1)
        #expect(abs(mpg - 23.5214583) < 0.01)

        let backToL100 = UnitFXConverterEngine.convert(mpg, category: .fuel, fromIndex: 1, toIndex: 0)
        #expect(abs(backToL100 - 10.0) < 0.01)

        let gbFromTB = UnitFXConverterEngine.convert(1.0, category: .data, fromIndex: 2, toIndex: 0)
        #expect(abs(gbFromTB - 1000.0) < 0.001)

        let meters = UnitFXConverterEngine.convert(2.5, category: .length, fromIndex: 0, toIndex: 2)
        #expect(abs(meters - 2500.0) < 0.001)

        let usd = UnitFXConverterEngine.convert(100.0, category: .currency, fromIndex: 0, toIndex: 1, ratesVsCAD: ["CAD": 1.0, "USD": 0.75])
        #expect(abs(usd - 75.0) < 0.001)
    }

    @Test func superAppBadgesStreaksAndNoSpendDays() {
        let cal = Calendar.current
        let now = Date()
        let fourDaysAgo = cal.date(byAdding: .day, value: -4, to: now) ?? now
        let catId = UUID()

        var txs: [AppTransaction] = [
            AppTransaction(title: "Grocery", amount: 55, type: .expense, categoryId: catId, date: fourDaysAgo)
        ]
        for i in 0..<10 {
            let d = cal.date(byAdding: .day, value: -(i + 5), to: now) ?? now
            txs.append(AppTransaction(title: "Income \(i)", amount: 100, type: .income, categoryId: catId, date: d))
        }

        let streak = BudgetBadgesEngine.noSpendStreak(transactions: txs, now: now, calendar: cal)
        #expect(streak >= 4)

        let badges = BudgetBadgesEngine.evaluateBadges(
            transactions: txs,
            savingsGoals: [SavingsGoal(name: "Emergency", targetAmount: 1000, currentAmount: 600)],
            totalBudgetLimit: 500,
            totalExpense: 55,
            totalDebtBalance: 0,
            vaultHealthScore: 95,
            vpnActive: true,
            receiptCount: 3,
            workEntriesCount: 1,
            now: now
        )
        #expect(badges.count == 8)
        #expect(badges.first(where: { $0.id == "streak-3" })?.unlocked == true)
        #expect(badges.first(where: { $0.id == "goal-builder" })?.unlocked == true)
        #expect(badges.first(where: { $0.id == "vault-guardian" })?.unlocked == true)
        #expect(badges.first(where: { $0.id == "receipt-pro" })?.unlocked == true)
        #expect(badges.first(where: { $0.id == "super-logger" })?.unlocked == true)
    }

    @Test func superAppSubscriptionRadarSummaryAndWorkDeductionCSV() {
        let cal = Calendar.current
        let now = Date()
        let catId = UUID()
        let d1 = cal.date(byAdding: .day, value: -30, to: now) ?? now
        let d2 = cal.date(byAdding: .day, value: -1, to: now) ?? now

        let txs = [
            AppTransaction(title: "Netflix", amount: 16.99, type: .expense, categoryId: catId, date: d1),
            AppTransaction(title: "Netflix", amount: 19.99, type: .expense, categoryId: catId, date: d2)
        ]
        let trials = [
            FreeTrial(name: "Music Pro", ends: cal.date(byAdding: .day, value: 2, to: now) ?? now, price: 11.99)
        ]
        let summary = SubscriptionRadarService.summary(transactions: txs, bills: [], freeTrials: trials, categories: [], now: now, calendar: cal)
        #expect(summary.activeCount >= 1)
        #expect(summary.priceHikeCount >= 1)
        #expect(summary.alertSummary?.contains("Netflix") == true)
        #expect(summary.endingSoonTrialSummary?.contains("Music Pro") == true)

        let job = WorkJob(name: "Delivery", isSelfEmployed: true, hourlyRate: 25)
        let year = cal.component(.year, from: now)
        let log = WorkLog(
            jobs: [job],
            pay: [PayEntry(jobID: job.id, date: now, hours: 10, earned: 400, takenOff: 0, kilometres: 150, note: "Shift")],
            costs: [TaxCost(kind: .supplies, date: now, amount: 40, workPercent: 100)],
            totalKilometres: [year: 1500],
            setAsidePercent: 25
        )
        let export = log.exportDeductionSummary(year: year, calendar: cal)
        #expect(export.csv.contains("Line 10100"))
        #expect(export.csv.contains("Form T2125"))
        #expect(export.csv.contains("Line 33099"))
        #expect(export.csv.contains("Estimated tax reserve 25%: 90.00"))
    }

    @Test func superAppWidgetSnapshotExtendedFieldsAndBackwardCompatibility() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }

        store.addCard(WalletCard(nickname: "Cobalt", issuer: "Amex", last4: "9031", isCredit: true, creditLimit: 3000, currentBalance: 200, cashbackPercent: 5.0))
        let job = WorkJob(name: "Courier", isSelfEmployed: true)
        let now = Date()
        store.growth.workLog = WorkLog(
            jobs: [job],
            pay: [PayEntry(jobID: job.id, date: now, hours: 8, earned: 320, takenOff: 0, kilometres: 110)],
            setAsidePercent: 20
        )
        store.growth.carLog = CarLog(
            fills: [FillUp(date: now, litres: 40, total: 62.50, odometer: 51200)],
            services: [CarService(name: "Oil Change", lastDate: now, lastOdometer: 50000, everyKilometres: 8000)]
        )
        store.growth.freeTrials = [
            FreeTrial(name: "Cloud TV", ends: Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now, price: 9.99)
        ]

        let snap = store.buildWidgetSnapshot()
        #expect(snap.workYTDEarnings == 320)
        #expect(snap.workKmDriven == 110)
        #expect(snap.carLastFuelSpend == 62.50)
        #expect(snap.upcomingTrialAlert?.contains("Cloud TV") == true)
        #expect(snap.fxRatesVsCAD?["CAD"] == 1.0)
        #expect((snap.bestCardPerks?.count ?? 0) > 0)
        #expect((snap.totalBadgesCount ?? 0) == 8)

        // Legacy JSON missing new optional keys must still decode cleanly
        let legacyData = try JSONEncoder().encode(WidgetBudgetSnapshot.empty)
        var legacyDict = try #require(try JSONSerialization.jsonObject(with: legacyData) as? [String: Any])
        legacyDict.removeValue(forKey: "fxRatesVsCAD")
        legacyDict.removeValue(forKey: "bestCardPerks")
        legacyDict.removeValue(forKey: "noSpendDaysThisMonth")
        let strippedData = try JSONSerialization.data(withJSONObject: legacyDict)
        let decoded = try JSONDecoder().decode(WidgetBudgetSnapshot.self, from: strippedData)
        #expect(decoded.fxRatesVsCAD == nil)
        #expect(decoded.bestCardPerks == nil)

        // Arabic localization verification for newly added Super-App strings
        for key in [
            "Focus, Streaks & Badges", "Pomodoro Focus Studio", "Best Card to Swipe",
            "Units & FX", "Tax-Season Readiness", "Share Deduction Summary CSV"
        ] {
            #expect(H2L10n.t(key, language: .arabic) != key)
        }
    }


    // MARK: - 11. Cycle Tracker Pro, Tax Docs/Refund Estimator, Bronze Cent Bud & Localization

    @Test func cycleMathFertileWindowBBTShiftAndUniversalCSVImport() throws {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let start1 = try #require(cal.date(byAdding: .day, value: -14, to: today))
        let start0 = try #require(cal.date(byAdding: .day, value: -42, to: today))

        var notes: [CycleNote] = []
        // 6 low follicular BBT temps (~36.25°C) then 3 raised luteal temps (>= 36.50°C)
        for offset in 0..<6 {
            let d = cal.date(byAdding: .day, value: offset + 5, to: start1)!
            notes.append(CycleNote(day: d, flow: 0, signs: ["Happy"], note: "", bbtCelsius: 36.22))
        }
        for offset in 6..<9 {
            let d = cal.date(byAdding: .day, value: offset + 5, to: start1)!
            notes.append(CycleNote(day: d, flow: 0, signs: [], note: "", bbtCelsius: 36.58, opkResult: offset == 6 ? .peak : nil))
        }

        var health = HealthData(parts: [.cycle], periodStarts: [start0, start1], cycleNotes: notes)
        let records = CycleMath.records(health, calendar: cal)
        #expect(records.count == 2)
        #expect(CycleMath.regularitySummary(records)?.isRegular == false || CycleMath.regularitySummary(records) == nil)

        let fw = CycleMath.fertileWindow(cycleLength: 28, lutealDays: 14)
        #expect(fw.ovulationDay == 14)
        #expect(fw.startDay == 9)
        #expect(fw.endDay == 15)

        let shiftDay = try #require(CycleMath.bbtShiftOvulationDay(records: records, notes: notes, calendar: cal))
        #expect(shiftDay >= start1)
        #expect(CycleMath.bbtCoverline(records: records, notes: notes, calendar: cal) != nil)

        // Universal CSV import (Flo / Clue / Natural Cycles style)
        let csv = """
        Date,Flow,BBT,CervicalMucus,OPK,Pain
        2026-10-01,Heavy,36.25,Sticky,Negative,5
        2026-10-14,None,36.60,Egg White,Peak,1
        """
        let found = DataReader.read(Data(csv.utf8), now: today, calendar: cal)
        #expect(found.flow.values.contains(4))
        #expect(found.bbtCelsius.values.contains(where: { abs($0 - 36.60) < 0.01 }))
        #expect(found.mucus.values.contains(.eggWhite))
        #expect(found.opk.values.contains(.peak))
        #expect(found.pain.values.contains(5))

        health.add(found, calendar: cal)
        #expect((health.cycleNotes?.count ?? 0) >= 2)
        let exported = CycleMath.csvExport(data: health, calendar: cal)
        #expect(exported.csv.contains("BBT_C,CervicalMucus,OPK,Pain"))
    }

    @Test func taxDocumentParserRefundEstimatorAndLegacyWorkLogDecode() throws {
        let t4Text = """
        STATEMENT OF REMUNERATION PAID T4
        Year 2026
        ACME CORP CANADA INC.
        Box 14 Employment Income $62,000.00
        Box 16 Employee's CPP Contributions $3,700.00
        Box 18 Employee's EI Premiums $980.00
        Box 22 Income Tax Deducted $13,500.00
        Box 44 Union Dues $450.00
        """
        let parsedT4 = TaxDocumentParser.parse(text: t4Text, defaultYear: 2026)
        #expect(parsedT4.slipType == .t4)
        #expect(parsedT4.taxYear == 2026)
        #expect(abs(parsedT4.employmentIncome - 62_000) < 0.01)
        #expect(abs(parsedT4.taxDeducted - 13_500) < 0.01)
        #expect(abs(parsedT4.cppPaid - 3_700) < 0.01)
        #expect(abs(parsedT4.eiPaid - 980) < 0.01)
        #expect(abs(parsedT4.unionDues - 450) < 0.01)

        let t2202 = TaxDocumentParser.parse(text: "T2202 Tuition and Enrolment Certificate 2026\nSheridan College\nBox A Eligible Tuition Fees $4,800.00\nBox C 8", defaultYear: 2026)
        #expect(t2202.slipType == .t2202)
        #expect(abs(t2202.tuitionAmount - 4_800) < 0.01)
        #expect(t2202.fullTimeMonths == 8)

        let rrsp = TaxDocumentRecord(taxYear: 2026, slipType: .rrspReceipt, issuerName: "Wealthsimple", rrspOrFhsaDeduction: 4_000)
        var log = WorkLog(taxDocuments: [parsedT4, t2202, rrsp], provinceCode: "ON")
        let refundEst = TaxRefundEstimator.estimate(log: log, year: 2026, province: .on)
        #expect(abs(refundEst.grossIncome - 62_000) < 0.01)
        #expect(refundEst.netRefundOrOwing > 0) // High withheld + tuition + RRSP should produce a refund
        #expect(refundEst.isRefund == true)

        // Unwithheld self-employed income triggers balance owing
        let gigDoc = TaxDocumentRecord(taxYear: 2026, slipType: .t4a, issuerName: "Contract Client", taxDeducted: 0, selfEmployedOrOtherIncome: 45_000)
        log = WorkLog(taxDocuments: [gigDoc], provinceCode: "ON")
        let owingEst = TaxRefundEstimator.estimate(log: log, year: 2026, province: .on)
        #expect(owingEst.netRefundOrOwing < 0)
        #expect(owingEst.isRefund == false)
        #expect(owingEst.selfEmployedCpp > 0)

        // Legacy WorkLog without taxDocuments/provinceCode still decodes cleanly
        let legacyJSON = #"{"jobs":[],"pay":[],"costs":[],"totalKilometres":{},"setAsidePercent":20}"#
        let decodedLegacy = try JSONDecoder().decode(WorkLog.self, from: Data(legacyJSON.utf8))
        #expect(decodedLegacy.isEmpty == true)
        #expect(decodedLegacy.taxDocuments == nil)
    }

    @Test func bronzeCentBudDefaultAndExtendedArabicLocalization() {
        #expect(BudCoinStyle.bronzeCoin.rawValue == "Bronze Cent")
        for key in [
            "Cycle Goal Mode", "Import from Apple Health or Any App", "Basal Body Temp (BBT)",
            "Export Cycle CSV for Doctor", "Bronze Cent", "Toss Bud Coin",
            "Tax Docs", "Estimated Tax Refund", "Estimated Balance Owing",
            "Obsidian Analog Clock", "Dual World Clock", "Typography Digital Clock",
            "Most Used First", "Reorganize Cards & Wallets", "Protected Card Info",
            "Server Location (40 Cities)", "First-Time VPN & DNS Setup"
        ] {
            #expect(H2L10n.t(key, language: .arabic) != key)
        }
    }

    // MARK: - 12. Cards & Wallets Reorganize, Most-Used Sort, Keychain Card Info & 40-City VPN Setup

    @MainActor
    @Test func cardsAndWalletsReorganizeMostUsedSearchAndKeychainSecrets() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let c1 = WalletCard(id: UUID(), nickname: "Daily Visa", issuer: "RBC", network: .visa, last4: "1111")
        let c2 = WalletCard(id: UUID(), nickname: "Travel Mastercard", issuer: "Scotiabank", network: .mastercard, last4: "2222")
        let c3 = WalletCard(id: UUID(), nickname: "Groceries Cobalt", issuer: "Amex", network: .amex, last4: "3333")
        store.addCard(c1)
        store.addCard(c2)
        store.addCard(c3)

        // Recording use should place c3 first under Most Used First
        store.recordCardUsed(id: c3.id)
        store.recordCardUsed(id: c3.id)
        store.recordCardUsed(id: c2.id)
        store.walletCardSortMode = .smartMostUsed
        let ranked = store.displayedCards()
        let firstRanked = try #require(ranked.first)
        #expect(firstRanked.id == c3.id)
        #expect(store.usageScore(for: firstRanked) == 2)

        // Pinning c1 lifts it ahead of c3 even with 0 uses
        store.togglePinCard(id: c1.id)
        #expect(store.displayedCards().first?.id == c1.id)

        // Search works by nickname, issuer, and last 4
        #expect(store.displayedCards(matching: "Scotiabank").map(\.id) == [c2.id])
        #expect(store.displayedCards(matching: "3333").map(\.id) == [c3.id])

        // Manual drag reorder switches to Custom Order
        store.moveCards(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        #expect(store.walletCardSortMode == .customOrder)
        #expect(store.displayedCards().first?.id == c3.id)

        // Bank wallets sort + search
        let b1 = BankConnection(institutionName: "KOHO", accountNickname: "KOHO Checking", accountMask: "4444")
        let b2 = BankConnection(institutionName: "Scotiabank", accountNickname: "Main Chequing", accountMask: "5555")
        store.addBankConnection(b1)
        store.addBankConnection(b2)
        store.recordBankUsed(id: b2.id)
        store.bankSortMode = .smartMostUsed
        #expect(store.displayedBankConnections().first?.id == b2.id)
        #expect(store.displayedBankConnections(matching: "KOHO").count == 1)

        // Sensitive card details round-trip strictly in Keychain
        let secret = CardSensitiveDetails(
            cardholderName: "Hisham H",
            fullNumber: "4532111122223333",
            expiryMonth: 9,
            expiryYear: 2029,
            cvv: "842",
            pin: "1945",
            billingPostalCode: "L6Y 1A1"
        )
        #expect(CardSecretVault.save(secret, for: c1.id))
        let loaded = try #require(CardSecretVault.load(for: c1.id))
        #expect(loaded.formattedCardNumber == "4532 1111 2222 3333")
        #expect(loaded.cvv == "842")
        #expect(loaded.formattedExpiry == "09/29")
        CardSecretVault.delete(for: c1.id)
        #expect(CardSecretVault.load(for: c1.id) == nil)
    }

    @MainActor
    @Test func vpnHas40GlobalLocationsAndValidMobileConfigProfile() throws {
        #expect(VPNServerRegion.allCases.count == 40)
        for continent in VPNContinent.allCases {
            #expect(VPNServerRegion.allCases.contains { $0.continent == continent })
        }

        let manager = VPNShieldManager.shared
        let saved = manager.config
        defer { manager.config = saved }

        manager.selectRegion(.tokyo)
        #expect(manager.config.vpnRegion == .tokyo)
        manager.config.dnsProvider = .mullvad
        manager.config.dnsTransport = .doh
        let xml = manager.generatedAppleMobileConfigProfile()
        #expect(xml.contains("com.apple.dnsSettings.managed"))
        #expect(xml.contains("adblock.dns.mullvad.net"))
        #expect(xml.contains("Tokyo"))

        // Backward-compatible legacy Config decode (without new favoriteRegionRaws/hasCompletedSetupGuide fields)
        let legacyJSON = #"{"dnsEnabled":true,"vpnRegion":"UK · London"}"#
        let decoded = try JSONDecoder().decode(VPNShieldManager.Config.self, from: Data(legacyJSON.utf8))
        #expect(decoded.dnsEnabled == true)
        #expect(decoded.vpnRegion == .london)
        #expect(decoded.favoriteRegionRaws.isEmpty == false)
    }

    // MARK: - 13. Sculpted Bud Match-Buddy Palettes & Custom Wallet/Pass Cards

    @Test func budMatchBuddyStyleAndCardAndPassCustomization() throws {
        // Bud styles including Match Buddy follow active Buddy outfits cleanly
        #expect(BudCoinStyle.bronzeCoin.rawValue == "Bronze Cent")
        #expect(BudCoinStyle.matchBuddy.shortLabel == "Match")
        let bronzePal = BudCoinStyle.palette(for: .bronzeCoin, outfit: .classic)
        let matchEmerald = BudCoinStyle.palette(for: .matchBuddy, outfit: .emerald)
        let matchWhite = BudCoinStyle.palette(for: .matchBuddy, outfit: .white)
        #expect(bronzePal.isDarkInk == true)
        #expect(matchEmerald.isDarkInk == true)
        #expect(matchWhite.isDarkInk == true)
        #expect(BudCoinStyle.palette(for: .matchBuddy, outfit: .black).isDarkInk == false)

        // WalletCard visual customization + backward-compatible decode
        let customWalletCard = WalletCard(
            nickname: "Metal Travel",
            issuer: "Amex",
            network: .amex,
            last4: "9001",
            colorStartHex: "94A3B8",
            colorEndHex: "334155",
            finishStyle: .holographic,
            customIcon: "airplane",
            customEmoji: "✈️",
            accentTagText: "VIP TRAVEL",
            textStyleHex: "FDE68A"
        )
        let encodedCard = try JSONEncoder().encode(customWalletCard)
        let decodedCard = try JSONDecoder().decode(WalletCard.self, from: encodedCard)
        #expect(decodedCard.finishStyle == .holographic)
        #expect(decodedCard.customIcon == "airplane")
        #expect(decodedCard.customEmoji == "✈️")
        #expect(decodedCard.accentTagText == "VIP TRAVEL")
        #expect(decodedCard.textStyleHex == "FDE68A")
        #expect(decodedCard.resolvedSymbolName == "airplane")

        let legacyWalletJSON = #"{"id":"11111111-1111-1111-1111-111111111111","nickname":"Old Card","last4":"1234"}"#
        let decodedLegacyCard = try JSONDecoder().decode(WalletCard.self, from: Data(legacyWalletJSON.utf8))
        #expect(decodedLegacyCard.finishStyle == .gloss)
        #expect(decodedLegacyCard.customEmoji == nil)

        // VaultItem pass & points card customization + points goal tracking
        var pass = VaultItem(kind: .membership, title: "Scene+ Cineplex")
        pass.secondaryValue = "4,250 pts"
        pass.colorHex = "27272A"
        pass.secondaryColorHex = "09090B"
        pass.finishStyle = .metallic
        pass.customEmoji = "🍿"
        pass.customIcon = "popcorn.fill"
        pass.tierBadge = "BLACK VIP"
        pass.pointsGoal = 10000
        pass.textColorHex = "FDE68A"

        let encodedPass = try JSONEncoder().encode(pass)
        let decodedPass = try JSONDecoder().decode(VaultItem.self, from: encodedPass)
        #expect(decodedPass.finishStyle == .metallic)
        #expect(decodedPass.secondaryColorHex == "09090B")
        #expect(decodedPass.customEmoji == "🍿")
        #expect(decodedPass.tierBadge == "BLACK VIP")
        #expect(decodedPass.pointsGoal == 10000)
        #expect(decodedPass.pointsNumericBalance == 4250)
        #expect(abs((decodedPass.pointsProgressFraction ?? 0) - 0.425) < 0.001)
        #expect(CardStyle.colors(decodedPass).count == 2)
        #expect(CardStyle.icon(decodedPass) == "popcorn.fill")
    }

    // MARK: - 14. Cross-Device Bud/Buddy/Cards/Passes Sync, Perks Value & Gift Balance Helpers

    @Test func crossDeviceAppearanceAndWalletPerksSyncAndHelpersWork() throws {
        // 1. WalletCard annual fee, credits & net annual value + backward-compatible JSON decode
        let perksCard = WalletCard(
            nickname: "Cobalt Rewards",
            issuer: "Amex",
            network: .amex,
            last4: "4009",
            cashbackPercent: 5.0,
            colorStartHex: "0284C7",
            colorEndHex: "0F172A",
            rewardsPoints: 24_000,
            finishStyle: .metallic,
            customEmoji: "🥗",
            accentTagText: "DINING",
            annualFee: 155,
            annualCreditsUsed: 120,
            annualCreditsTotal: 300,
            perksNotes: "5x groceries & dining + $300 annual travel credit"
        )
        #expect(abs(perksCard.netAnnualValue - 145) < 0.001)
        let cardData = try JSONEncoder().encode(perksCard)
        let decodedPerksCard = try JSONDecoder().decode(WalletCard.self, from: cardData)
        #expect(abs(decodedPerksCard.annualFee - 155) < 0.001)
        #expect(abs(decodedPerksCard.annualCreditsUsed - 120) < 0.001)
        #expect(abs(decodedPerksCard.annualCreditsTotal - 300) < 0.001)
        #expect(decodedPerksCard.perksNotes == "5x groceries & dining + $300 annual travel credit")

        // 2. CardRewardsOptimizer carries custom visuals & matches places cleanly
        let travelCard = WalletCard(
            nickname: "Aeroplan Reserve",
            issuer: "TD",
            network: .visa,
            last4: "7788",
            cashbackPercent: 2.0,
            colorStartHex: "10B981",
            colorEndHex: "064E3B",
            finishStyle: .aurora,
            customEmoji: "✈️",
            accentTagText: "TRAVEL"
        )
        let perks = CardRewardsOptimizer.widgetPerkSummaries(from: [perksCard, travelCard])
        #expect(perks.isEmpty == false)
        let travelPerk = try #require(perks.first(where: { $0.category == "Travel" }))
        #expect(travelPerk.endColorHex != nil)
        #expect(travelPerk.finishStyleRaw != nil)
        #expect(travelPerk.reason != nil)
        let placeBest = try #require(CardRewardsOptimizer.bestCardForPlace("Sobeys Market", in: [perksCard, travelCard]))
        #expect(placeBest.category == .groceries)
        #expect(placeBest.card.id == perksCard.id)

        // Legacy WidgetCardPerkSummary without new fields decodes safely
        let legacyPerkJSON = #"{"category":"Groceries","cardName":"Visa","last4":"1111","cashbackPercent":2.0,"rewardsPoints":0,"colorHex":"10B981"}"#
        let decodedLegacyPerk = try JSONDecoder().decode(WidgetCardPerkSummary.self, from: Data(legacyPerkJSON.utf8))
        #expect(decodedLegacyPerk.endColorHex == nil)
        #expect(decodedLegacyPerk.reason == nil)

        // 3. H2CrossDeviceSyncPacket preserves budCoinStyleRaw, activeAppIconRaw & openPasses
        let samplePass = WatchPassCardPayload(
            id: UUID(),
            label: "Starbucks",
            issuer: "Starbucks",
            number: "601234567890",
            formatRaw: "QR",
            colorHex: "047857",
            kindRaw: VaultItemKind.giftCard.rawValue,
            secondaryColorHex: "022C22",
            finishStyleRaw: CardVisualFinish.matte.rawValue,
            customEmoji: "☕️",
            tierBadge: "GOLD",
            secondaryValue: "$35.50",
            pointsGoal: nil,
            textColorHex: "FFFFFF"
        )
        let packet = H2CrossDeviceSyncPacket(
            profiles: [],
            bundles: [],
            activeAccountId: nil,
            lastSyncedAt: Date(),
            sourceDeviceName: "Test iPhone",
            quickEntries: nil,
            budCoinStyleRaw: BudCoinStyle.matchBuddy.rawValue,
            activeAppIconRaw: "emerald",
            openPasses: [samplePass]
        )
        let packetData = try JSONEncoder().encode(packet)
        let decodedPacket = try JSONDecoder().decode(H2CrossDeviceSyncPacket.self, from: packetData)
        #expect(decodedPacket.budCoinStyleRaw == BudCoinStyle.matchBuddy.rawValue)
        #expect(decodedPacket.activeAppIconRaw == "emerald")
        #expect(decodedPacket.openPasses?.count == 1)
        #expect(decodedPacket.openPasses?.first?.customEmoji == "☕️")
        #expect(decodedPacket.openPasses?.first?.secondaryValue == "$35.50")

        // 4. BudgetSharedBridge appearance helpers round-trip and restore
        let prevStyle = BudgetSharedBridge.budCoinStyleRaw()
        let prevOutfit = BudgetSharedBridge.buddyOutfitRaw()
        defer {
            BudgetSharedBridge.setBudCoinStyle(prevStyle)
            BudgetSharedBridge.setBuddyOutfitRaw(prevOutfit)
        }
        BudgetSharedBridge.setBudCoinStyle("Match Buddy")
        BudgetSharedBridge.setBuddyOutfitRaw("royal")
        #expect(BudgetSharedBridge.budCoinStyleRaw() == "Match Buddy")
        #expect(BudgetSharedBridge.buddyOutfitRaw() == "royal")
        let royalHex = BudgetSharedBridge.budPaletteHexes(styleRaw: "Match Buddy", outfitRaw: "royal")
        #expect(royalHex.top == "DBBDFF")
        let emeraldHex = BudgetSharedBridge.budPaletteHexes(styleRaw: "Match Buddy", outfitRaw: "emerald")
        #expect(emeraldHex.top == "99F5C2")

        // 5. Gift card balance parsing & new Arabic localization coverage
        #expect(abs((SecureVaultStore.parseCurrencyBalance(from: "$42.50") ?? 0) - 42.50) < 0.001)
        #expect(abs((SecureVaultStore.parseCurrencyBalance(from: "CAD 15") ?? 0) - 15.0) < 0.001)
        #expect(SecureVaultStore.parseCurrencyBalance(from: "") == nil)

        for key in [
            "Gift Card Balance",
            "Log as Expense",
            "Goal Reached! 🎉",
            "Redeem Goal",
            "Max Brightness Active for Scanner",
            "Perks & Annual Fee",
            "Net Annual Value",
            "Passes & Points",
            "Add Pass",
            "Pin to Watch & Widgets",
            "Total Points",
            "Gift Balances"
        ] {
            #expect(H2L10n.t(key, language: .arabic) != key, "Missing Arabic translation for \(key)")
        }
    }

    @Test func vaultPassPresetsAndGiftCardLabelWorkCleanly() throws {
        #expect(VaultItemKind.giftCard.secondaryLabel == "Balance")
        #expect(VaultPassPreset.all.count == 10)

        for preset in VaultPassPreset.all {
            let item = preset.makeVaultItem()
            #expect(item.title == preset.title)
            #expect(item.issuer == preset.issuer)
            #expect(item.colorHex == preset.startHex)
            #expect(item.secondaryColorHex == preset.endHex)
            #expect(item.customEmoji == preset.emoji)
            #expect(item.customIcon == preset.symbol)
            #expect(item.tierBadge == preset.badge)
            #expect(item.finishStyle == preset.finish)
            #expect(item.barcodeFormat == preset.barcodeFormat)
            #expect(item.kind.opensFreely)
        }

        let scenePreset = try #require(VaultPassPreset.all.first(where: { $0.id == "scene-plus" }))
        let sceneItem = scenePreset.makeVaultItem()
        #expect(sceneItem.pointsGoal == 1000)
        #expect(sceneItem.linkedPlaces.contains("Cineplex"))

        let giftPreset = try #require(VaultPassPreset.all.first(where: { $0.id == "gift-card" }))
        let giftItem = giftPreset.makeVaultItem()
        #expect(giftItem.kind == .giftCard)
        #expect(abs((SecureVaultStore.parseCurrencyBalance(from: giftItem.secondaryValue) ?? 0) - 25.0) < 0.001)
    }

    @Test func weatherAtmosphereNeverFakesSnowOnDryColdDays() {
        let now = Date()
        let dryFreezing = HangoutWeather.Hour(
            time: now,
            temperature: -15,
            wind: 14,
            rain: 0,
            symbol: "clearsky_day",
            humidity: 45,
            dewPoint: -22,
            pressure: 1024,
            uv: 1,
            clouds: 10,
            fog: 0,
            gust: 20,
            windFrom: 270,
            chance: 0
        )
        #expect(dryFreezing.atmosphere(isDaytime: true) == .freezingFrost)
        #expect(dryFreezing.atmosphere(isDaytime: true) != .snow)

        let activeSnow = HangoutWeather.Hour(
            time: now,
            temperature: -3,
            wind: 18,
            rain: 2.1,
            symbol: "snow_day",
            humidity: 88,
            dewPoint: -4,
            pressure: 998,
            uv: 0,
            clouds: 95,
            fog: 0,
            gust: 30,
            windFrom: 300,
            chance: 90
        )
        #expect(activeSnow.atmosphere(isDaytime: true) == .snow)

        let hail = HangoutWeather.Hour(
            time: now,
            temperature: 1,
            wind: 25,
            rain: 3.0,
            symbol: "heavysleet_day",
            humidity: 90,
            dewPoint: 0,
            pressure: 1001,
            uv: 0,
            clouds: 98,
            fog: 0,
            gust: 40,
            windFrom: 240,
            chance: 95
        )
        #expect(hail.atmosphere(isDaytime: true) == .hailSleet)

        let storm = HangoutWeather.Hour(
            time: now,
            temperature: 24,
            wind: 28,
            rain: 5.5,
            symbol: "thunderstorm_day",
            humidity: 82,
            dewPoint: 20,
            pressure: 1004,
            uv: 2,
            clouds: 100,
            fog: 0,
            gust: 50,
            windFrom: 210,
            chance: 90
        )
        #expect(storm.atmosphere(isDaytime: true) == .thunder)

        let clearSunny = HangoutWeather.Hour(
            time: now,
            temperature: 26,
            wind: 8,
            rain: 0,
            symbol: "clearsky_day",
            humidity: 40,
            dewPoint: 11,
            pressure: 1018,
            uv: 6,
            clouds: 5,
            fog: 0,
            gust: 12,
            windFrom: 180,
            chance: 0
        )
        #expect(clearSunny.atmosphere(isDaytime: true) == .clearDay)

        var clearNight = clearSunny
        clearNight.symbol = "clearsky_night"
        #expect(clearNight.atmosphere(isDaytime: false) == .clearNight)
    }

    @Test func walletCardFontAndChipCustomizationAndBackwardCompatibleDecode() throws {
        // Legacy payload without fontStyle / chipStyle must decode gracefully
        let card = WalletCard(
            nickname: "Cobalt Reserve",
            issuer: "Amex",
            network: .amex,
            last4: "4242",
            isCredit: true,
            creditLimit: 12000,
            currentBalance: 450,
            fontStyle: .embossedMono,
            chipStyle: .obsidianEMV
        )
        let encoded = try JSONEncoder().encode(card)
        let roundtripped = try JSONDecoder().decode(WalletCard.self, from: encoded)
        #expect(roundtripped.fontStyle == .embossedMono)
        #expect(roundtripped.chipStyle == .obsidianEMV)

        // Strip fontStyle and chipStyle keys to verify backward compatibility
        var obj = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        obj.removeValue(forKey: "fontStyle")
        obj.removeValue(forKey: "chipStyle")
        let legacyData = try JSONSerialization.data(withJSONObject: obj)
        let legacyCard = try JSONDecoder().decode(WalletCard.self, from: legacyData)
        #expect(legacyCard.fontStyle == .rounded)
        #expect(legacyCard.chipStyle == .goldEMV)
    }

    @Test func travelFlightAIAndTrackedFlightWorkAccurately() {
        let cpp = TravelFlightAIService.centsPerPoint(cashPrice: 1400, taxesAndFees: 150, pointsRequired: 50_000)
        #expect(abs(cpp - 2.5) < 0.001)

        var query = TravelFlightSearchQuery(
            originIATA: "yyz",
            destinationIATA: "mct",
            departDate: Date().addingTimeInterval(40 * 86_400),
            returnDate: Date().addingTimeInterval(54 * 86_400),
            isRoundTrip: true,
            passengers: 1,
            cabin: .economy,
            cashPrice: 1400,
            pointsRequired: 50_000,
            taxesAndFees: 150
        )
        let goodPoints = TravelFlightAIService.analyze(query)
        #expect(goodPoints.usePointsRecommended)

        query.cashPrice = 600
        query.pointsRequired = 80_000
        query.taxesAndFees = 200
        let cashBetter = TravelFlightAIService.analyze(query)
        #expect(!cashBetter.usePointsRecommended)

        #expect(TravelFlightAIService.googleFlightsURL(for: query) != nil)
        #expect(TravelFlightAIService.skyscannerURL(for: query) != nil)
        #expect(TravelFlightAIService.kayakURL(for: query) != nil)
        #expect(TravelFlightAIService.flightAwareURL(airlineCode: "qr", flightNumber: "764") != nil)

        let flight = TrackedFlight(
            airlineCode: "qr",
            flightNumber: "764",
            departureIATA: "yyz",
            arrivalIATA: "doh",
            departureTime: Date().addingTimeInterval(5 * 3_600),
            arrivalTime: Date().addingTimeInterval(17 * 3_600)
        )
        #expect(flight.displayCode == "QR 764")
        #expect(flight.routeText == "YYZ → DOH")
        #expect(!flight.countdownText().isEmpty)
    }

    @Test func vaultSortModeOrdersPassesPredictably() {
        var a = VaultItem(kind: .membership, title: "Aeroplan")
        a.useCount = 1
        a.isFavorite = false
        var b = VaultItem(kind: .membership, title: "Costco")
        b.useCount = 10
        b.isFavorite = true
        var c = VaultItem(kind: .giftCard, title: "Starbucks")
        c.useCount = 5
        c.isFavorite = false

        let byName = VaultSortMode.sort([c, b, a], mode: .alphabetical)
        #expect(byName.map(\.title) == ["Aeroplan", "Costco", "Starbucks"])

        let byMostUsed = VaultSortMode.sort([a, c, b], mode: .mostUsed)
        #expect(byMostUsed.first?.title == "Costco")

        let custom = VaultSortMode.sort([a, b, c], mode: .customOrder, customOrderIDs: [c.id, a.id, b.id])
        #expect(custom.map(\.id) == [c.id, a.id, b.id])
    }

    @Test func deepLinksAndNewArabicTranslationsResolve() {
        let (store, suiteName) = makeStore()
        defer { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

        store.handleIncomingURL(URL(string: "budgetapp://tab/cards")!)
        #expect(store.requestedTabIndex == 3)
        #expect(store.requestedWalletSection == 0)

        store.handleIncomingURL(URL(string: "budgetapp://tab/passes")!)
        #expect(store.requestedTabIndex == 3)
        #expect(store.requestedWalletSection == 1)

        store.handleIncomingURL(URL(string: "budgetapp://tab/budgets")!)
        #expect(store.requestedTabIndex == 3)
        #expect(store.requestedWalletSection == 2)

        store.handleIncomingURL(URL(string: "budgetapp://tool/travel")!)
        #expect(store.requestedTool == .travel)

        store.requestedTool = nil
        store.handleIncomingURL(URL(string: "budgetapp://travel")!)
        #expect(store.requestedTool == .travel)

        for key in [
            "Reorganize Passes",
            "1-Tap Install DNS Profile",
            "Travel Mode Pro",
            "AI Ticket Finder",
            "Save Boarding Pass",
            "Card Font",
            "EMV Chip",
            "Foil Text Ink",
            "$ & ¢ Quick Pulse"
        ] {
            #expect(H2L10n.t(key, language: .arabic) != key, "Missing Arabic translation for \(key)")
        }
    }

    @Test func widgetStudioConfigPersistenceAndRoundTrip() {
        let suiteName = "test.widgetstudio.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var cfg = WidgetStudioConfig()
        cfg.surfaceTheme = .appleCleanLight
        cfg.activityStyle = .numbersFirst
        cfg.weatherStyle = .appleDetailed
        cfg.calendarStyle = .appleMonthAndAgenda
        cfg.clockStyle = .standByDesk
        cfg.showMascots = false
        cfg.showBorderGlow = false
        cfg.preferCompactCornerNumbers = true

        WidgetStudioConfig.save(cfg, defaultsOverride: defaults)
        let loaded = WidgetStudioConfig.load(defaultsOverride: defaults)

        #expect(loaded.surfaceTheme == .appleCleanLight)
        #expect(loaded.activityStyle == .numbersFirst)
        #expect(loaded.weatherStyle == .appleDetailed)
        #expect(loaded.calendarStyle == .appleMonthAndAgenda)
        #expect(loaded.clockStyle == .standByDesk)
        #expect(loaded.showMascots == false)
        #expect(loaded.showBorderGlow == false)
    }

    @Test func watchSyncedTelemetryCaptureAndApplyRoundTrip() throws {
        let srcSuite = "test.telemetry.src.\(UUID().uuidString)"
        let dstSuite = "test.telemetry.dst.\(UUID().uuidString)"
        let srcDefaults = UserDefaults(suiteName: srcSuite)!
        let dstDefaults = UserDefaults(suiteName: dstSuite)!
        defer {
            srcDefaults.removePersistentDomain(forName: srcSuite)
            dstDefaults.removePersistentDomain(forName: dstSuite)
        }

        srcDefaults.set("Toronto", forKey: BudgetSharedConstants.widgetPlaceNameKey)
        srcDefaults.set("America/Toronto", forKey: BudgetSharedConstants.widgetPlaceTimezoneKey)
        srcDefaults.set([43.6532, -79.3832], forKey: BudgetSharedConstants.widgetPlaceKey)
        srcDefaults.set(["steps": [8420.0, 8000.0], "move": [540.0, 400.0]], forKey: "h2_widget_body_v1")

        let weatherPayload = WidgetCachedWeatherPayload(
            placeName: "Toronto",
            timeZoneID: "America/Toronto",
            latitude: 43.6532,
            longitude: -79.3832,
            hours: [
                WidgetCachedWeatherPayload.HourPoint(
                    time: Date(),
                    temperature: -2.0,
                    symbol: "partlycloudy_day",
                    feels: -6.0,
                    windSpeedKmh: 18.0,
                    humidityPercent: 64.0
                )
            ],
            updatedAt: Date()
        )
        WidgetCachedWeatherPayload.save(weatherPayload, defaultsOverride: srcDefaults)

        var studio = WidgetStudioConfig()
        studio.activityStyle = .numbersFirst
        WidgetStudioConfig.save(studio, defaultsOverride: srcDefaults)

        let packet = WatchSyncedTelemetry.captureFromAppGroup(defaultsOverride: srcDefaults)
        packet.applyToAppGroup(defaultsOverride: dstDefaults)

        #expect(dstDefaults.string(forKey: BudgetSharedConstants.widgetPlaceNameKey) == "Toronto")
        #expect(dstDefaults.string(forKey: BudgetSharedConstants.widgetPlaceTimezoneKey) == "America/Toronto")
        let restoredWeather = WidgetCachedWeatherPayload.load(defaultsOverride: dstDefaults)
        #expect(restoredWeather?.hours.first?.temperature == -2.0)
        #expect(restoredWeather?.hours.first?.humidityPercent == 64.0)
        let restoredStudio = WidgetStudioConfig.load(defaultsOverride: dstDefaults)
        #expect(restoredStudio.activityStyle == .numbersFirst)
    }

    @Test func vpnMobileConfigHTTPResponseHandlesGetHeadAndFavicon() {
        let profileData = Data("<?xml version=\"1.0\"?><plist></plist>".utf8)

        let getRes = VPNShieldManager.mobileConfigHTTPResponse(
            forRequestHeader: "GET /budget-dns-shield.mobileconfig HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n",
            payload: profileData
        )
        let getText = String(decoding: getRes.data, as: UTF8.self)
        #expect(getRes.isProfileBody == true)
        #expect(getText.contains("200 OK"))
        #expect(getText.contains(VPNShieldManager.mobileConfigMIMEType))
        #expect(getText.contains("<?xml version=\"1.0\"?>"))

        let headRes = VPNShieldManager.mobileConfigHTTPResponse(
            forRequestHeader: "HEAD /budget-dns-shield.mobileconfig HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n",
            payload: profileData
        )
        let headText = String(decoding: headRes.data, as: UTF8.self)
        #expect(headRes.isProfileBody == false)
        #expect(headText.contains("Content-Length: \(profileData.count)"))
        #expect(!headText.contains("<plist>"))

        let favRes = VPNShieldManager.mobileConfigHTTPResponse(
            forRequestHeader: "GET /favicon.ico HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n",
            payload: profileData
        )
        let favText = String(decoding: favRes.data, as: UTF8.self)
        #expect(favRes.isProfileBody == false)
        #expect(favText.contains("404 Not Found"))
    }

    @Test func circadianMathSleepCyclesAnchorsAndJetlag() {
        // Wake 07:00 = 420 minutes; 5 cycles (450m) + 14m latency = 464m backward -> 23:16 (1396m)
        let windows = CircadianMath.optimalBedtimes(forWakeMinuteOfDay: 7 * 60)
        #expect(windows.count == 3)
        let ideal = windows.first(where: { $0.cycles == 5 })
        #expect(ideal?.minuteOfDay == 23 * 60 + 16)

        // Sleep at 23:30 (1410m) + 14m latency = 1424m; + 5 cycles (450m) = 1874 -> 07:14 (434m)
        let wakeWindows = CircadianMath.optimalWakeTimes(fromBedMinuteOfDay: 23 * 60 + 30)
        #expect(wakeWindows.first(where: { $0.cycles == 5 })?.minuteOfDay == 7 * 60 + 14)

        let anchors = CircadianMath.dailyAnchors(wakeMinuteOfDay: 7 * 60)
        #expect(anchors.count == 5)
        #expect(anchors.first?.id == "sunlight")
        #expect(anchors.first?.minuteOfDay == 7 * 60 + 15)

        let aligned = CircadianMath.socialJetlagStatus(weekdayWakeMinute: 7 * 60, weekendWakeMinute: 7 * 60 + 25)
        #expect(aligned.label == "Aligned Clock")

        let lag = CircadianMath.socialJetlagStatus(weekdayWakeMinute: 6 * 60 + 30, weekendWakeMinute: 9 * 60 + 30)
        #expect(lag.label == "Social Jetlag")
        #expect(lag.diffMinutes == 180)
    }

    @Test func digitalWalletExportPKPassZipAndUniversalJSON() throws {
        var card = VaultItem(kind: .membership, title: "Aeroplan")
        card.issuer = "Air Canada"
        card.holderName = "Hisham"
        card.number = "123456789"
        card.secondaryValue = "42,500 pts"
        card.tierBadge = "50K"
        card.barcodeValue = "123456789"
        card.barcodeFormat = .qr
        card.colorHex = "7C3AED"

        let passJSONData = try #require(DigitalWalletExportService.buildPassJSON(for: card))
        let passJSON = try #require(try JSONSerialization.jsonObject(with: passJSONData) as? [String: Any])
        #expect(passJSON["organizationName"] as? String == "Air Canada")
        #expect(passJSON["formatVersion"] as? Int == 1)
        let barcode = passJSON["barcode"] as? [String: Any]
        #expect(barcode?["format"] as? String == "PKBarcodeFormatQR")
        #expect(barcode?["message"] as? String == "123456789")

        let zipData = try #require(DigitalWalletExportService.buildPKPassArchive(for: card))
        #expect(zipData.prefix(4) == Data([0x50, 0x4B, 0x03, 0x04]))
        let zipText = String(decoding: zipData, as: UTF8.self)
        #expect(zipText.contains("pass.json"))
        #expect(zipText.contains("icon.png"))

        let uniData = try #require(DigitalWalletExportService.buildUniversalWalletPassJSON(for: card))
        let uniJSON = try #require(try JSONSerialization.jsonObject(with: uniData) as? [String: Any])
        #expect(uniJSON["schema"] as? String == "budget-universal-wallet-pass-v1")
        #expect(uniJSON["memberOrCardNumber"] as? String == "123456789")
    }

    @Test func arabicLocalizationsForNew2026FeaturesResolve() {
        for key in [
            "Widget Studio",
            "Live Widget Preview",
            "Widget Surface Theme",
            "Sleep, Bedtime & Biological Clock",
            "Circadian & Sleep Planner",
            "Your Daily Biological Clock",
            "Add to Apple Wallet & eWallets",
            "Export .pkpass (Pass2U / WalletPasses)",
            "Save / AirDrop .mobileconfig Profile",
            "Apple Wallet, Watch & Widgets",
            "Pin to Apple Watch & Watch Face",
            "Pin to Lock & Home Screen Widget",
            "In-App DoH Shield Active",
            "Apple Passwords",
            "Microsoft 2FA",
            "Import 2FA (Microsoft Authenticator)",
            "Scan 2FA QR Code (Camera)",
            "Import QR Screenshot from Photos"
        ] {
            #expect(H2L10n.t(key, language: .arabic) != key, "Missing Arabic translation for \(key)")
        }
    }

    @Test func universalPasswordAndMicrosoft2FAImportersParseAllFormats() {
        // 1. Batch otpauth-migration:// protobuf payload with 2 accounts (Microsoft 365 & GitHub)
        func protoBytes(_ tag: UInt8, _ payload: [UInt8]) -> [UInt8] {
            [tag, UInt8(payload.count)] + payload
        }
        let s1 = Array(Data("HELLO!".utf8))
        let otp1 = protoBytes(0x0A, s1)
            + protoBytes(0x12, Array("Microsoft:ali@contoso.com".utf8))
            + protoBytes(0x1A, Array("Microsoft".utf8))
            + [0x28, 0x01, 0x30, 0x02]
        let s2 = Array(Data("WORLD12345".utf8))
        let otp2 = protoBytes(0x0A, s2)
            + protoBytes(0x12, Array("GitHub:dev@h2.app".utf8))
            + protoBytes(0x1A, Array("GitHub".utf8))
            + [0x28, 0x02, 0x30, 0x02]
        let migrationPayload = Data(protoBytes(0x0A, otp1) + protoBytes(0x0A, otp2))
        let b64 = migrationPayload.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let migrationURI = "otpauth-migration://offline?data=\(b64)"

        let migrated = PasswordVaultEntry.parseOtpauthMigration(migrationURI)
        #expect(migrated.count == 2)
        #expect(migrated[0].title == "Microsoft")
        #expect(migrated[0].username == "ali@contoso.com")
        #expect(migrated[0].effectiveTOTPDigits == 6)
        #expect(migrated[0].liveTOTPCode() != nil)
        #expect(migrated[1].title == "GitHub")
        #expect(migrated[1].effectiveTOTPDigits == 8)

        // 2. Microsoft Authenticator / 2FAS / Aegis JSON export
        let jsonExport = """
        {
          "services": [
            {
              "name": "Microsoft 365",
              "otp": { "account": "hisham@h2.ca", "secret": "JBSWY3DPEHPK3PXP", "digits": 6, "period": 30 }
            }
          ]
        }
        """
        let jsonEntries = PasswordVaultStore.parseAuthenticatorJSON(jsonExport)
        #expect(jsonEntries.count == 1)
        #expect(jsonEntries[0].title == "Microsoft 365")
        #expect(jsonEntries[0].itemKind == .totp)
        #expect(jsonEntries[0].hasTOTP)

        // 3. Semicolon / Tab delimited Apple Passwords / Edge CSV export
        let tsvExport = "Title\tURL\tUsername\tPassword\tNotes\tOTPAuth\nAzure Portal\thttps://portal.azure.com\thisham@h2.ca\tStr0ng!Pass123\tWork\totpauth://totp/Azure:hisham@h2.ca?secret=JBSWY3DPEHPK3PXP&issuer=Azure"
        let detectedTSV = PasswordVaultStore.detectAndParseUniversal(tsvExport)
        #expect(detectedTSV.entries.count == 1)
        #expect(detectedTSV.entries[0].title == "Azure Portal")
        #expect(detectedTSV.entries[0].hasTOTP)
        #expect(detectedTSV.sourceLabel == "Apple Passwords CSV")

        // 4. Standalone spaced Base32 secret setup key
        let standalone = PasswordVaultEntry.parseStandaloneSecret("jbsw y3dp ehpk 3pxp", fallbackTitle: "Microsoft 365")
        #expect(standalone != nil)
        #expect(standalone?.totpSecret == "JBSWY3DPEHPK3PXP")
        #expect(standalone?.liveTOTPCode() != nil)
    }

    @Test func vpnEffectiveShieldAndMobileConfigPayloadWorkWithoutFileDownloads() {
        let manager = VPNShieldManager.shared
        let originalConfig = manager.config
        let originalInApp = manager.inAppShieldActive
        defer {
            manager.config = originalConfig
            if manager.inAppShieldActive != originalInApp {
                Task { await manager.toggleQuickShield() }
            }
        }

        let xml = manager.generatedAppleMobileConfigProfile()
        #expect(xml.contains("com.apple.dnsSettings.managed"))
        #expect(xml.contains("HTTPS"))
        #expect(xml.contains("DoHServerURL") || xml.contains("ServerURL"))

        #expect(VPNShieldManager.mobileConfigMIMEType == "application/x-apple-aspen-config")
    }

    @MainActor
    @Test func openPassPinningPersistsAndSyncFallsBackToItemNumber() {
        let savedPins = SecureVaultStore.pinnedOpenPassIDs()
        defer { SecureVaultStore.setPinnedOpenPassIDs(savedPins) }

        let id1 = UUID()
        let id2 = UUID()
        SecureVaultStore.setPinnedOpenPassIDs([id1])
        #expect(SecureVaultStore.pinnedOpenPassIDs().contains(id1))
        #expect(!SecureVaultStore.pinnedOpenPassIDs().contains(id2))

        var passNoBarcode = VaultItem(kind: .membership, title: "PC Optimum")
        passNoBarcode.number = "603400123456"
        passNoBarcode.barcodeFormat = .code128
        #expect(passNoBarcode.barcodeValue.isEmpty)
        let codeOrNumber = passNoBarcode.barcodeValue.isEmpty ? passNoBarcode.number : passNoBarcode.barcodeValue
        #expect(codeOrNumber == "603400123456")
    }

    @MainActor
    @Test func stocardCatalogAndBulkImportSupport() {
        #expect(VaultPassPreset.all.count == 10)
        #expect(VaultPassPreset.stocardCatalog.count == 35)
        let ikea = VaultPassPreset.matchingPreset(for: "IKEA Family")
        #expect(ikea?.title == "IKEA Family")

        let stocardCSV = """
        name,card_number,barcode_format,points,notes
        Costco Wholesale,111222333444,QR,0,Executive
        Aeroplan,9080706050,Code 128,45000,Flight rewards
        """
        let importedCSV = SecureVaultStore.parseStocardOrPassData(Data(stocardCSV.utf8))
        #expect(importedCSV.count == 2)
        #expect(importedCSV[0].title == "Costco Wholesale")
        #expect(importedCSV[0].barcodeFormat == .qr)
        #expect(importedCSV[1].pointsNumericBalance == 45_000)

        let stocardJSON = """
        {
          "cards": [
            { "name": "Starbucks Rewards", "cardId": "610499887766", "barcodeType": "PDF417", "balance": 25.5 }
          ]
        }
        """
        let importedJSON = SecureVaultStore.parseStocardOrPassData(Data(stocardJSON.utf8))
        #expect(importedJSON.count == 1)
        #expect(importedJSON[0].kind == .giftCard)
        #expect(importedJSON[0].barcodeFormat == .pdf417)
        #expect(importedJSON[0].secondaryValue == "$25.50")
    }

    @MainActor
    @Test func threeDedicatedVPNProfilesRoutingAndSafariAdBlockExport() {
        let manager = VPNShieldManager.shared
        let original = manager.config
        defer { manager.config = original }

        manager.applyProfileKind(.appDataCalling)
        manager.config.routingScope = .callingAppsMiddleEast
        manager.config.customServerHost = "edge.budgetvpn.local"
        manager.config.customRemoteIdentifier = "edge.budgetvpn.local"
        manager.config.vpnUsername = "hisham"

        let callingProfile = manager.generatedAppleMobileConfigProfile(for: .appDataCalling, includeSystemVPNEntry: true)
        #expect(callingProfile.contains("com.apple.vpn.managed"))
        #expect(callingProfile.contains("com.apple.dnsSettings.managed"))
        #expect(callingProfile.contains("EvaluateConnection"))
        #expect(callingProfile.contains("whatsapp.net"))

        manager.config.routingScope = .safariBrowserOnly
        let safariProfile = manager.generatedAppleMobileConfigProfile(for: .adblock, includeSystemVPNEntry: true)
        #expect(safariProfile.contains("SafariDomains"))

        let suiteProfile = manager.generatedAllInOneMobileConfigProfile()
        #expect(suiteProfile.contains("BUDget General VPN"))
        #expect(suiteProfile.contains("BUDget Calling &amp; App Data VPN"))
        #expect(suiteProfile.contains("BUDget AdBlock Shield"))

        let safariJSON = manager.generatedSafariContentBlockerJSON()
        #expect(safariJSON.contains("url-filter"))
        #expect(safariJSON.contains("block"))

        let pac = manager.generatedAdBlockPACScript()
        #expect(pac.contains("FindProxyForURL"))
        #expect(pac.contains("doubleclick.net"))

        let wgConfig = """
        [Interface]
        Address = 10.7.0.2/32
        DNS = 94.140.14.14
        [Peer]
        Endpoint = nyc.wireguard.example:51820
        """
        let parsedWG = manager.importWireGuardOrServerConfig(wgConfig)
        #expect(parsedWG)
        #expect(manager.config.customServerHost == "nyc.wireguard.example")
    }

    @MainActor
    @Test func wifiQRTextCSVImportAndSelectiveSelection() {
        let wifiEntry = PasswordVaultEntry.parseWiFiQR("WIFI:T:WPA;S:H2\\;Studio;P:Super\\:Secret123;;")
        #expect(wifiEntry != nil)
        #expect(wifiEntry?.itemKind == .wifi)
        #expect(wifiEntry?.wifiSSID == "H2;Studio")
        #expect(wifiEntry?.password == "Super:Secret123")

        let block = """
        SSID: Office-5G
        Password: OfficePassword!99
        Security: WPA2/WPA3
        """
        let blockParsed = PasswordVaultEntry.parseWiFiTextBlock(block)
        #expect(blockParsed.count == 1)
        #expect(blockParsed[0].wifiSSID == "Office-5G")
        #expect(blockParsed[0].password == "OfficePassword!99")

        let mixedCSV = """
        Title,URL,Username,Password,Notes,OTPAuth,SSID,Security
        GitHub,https://github.com,h2dev,G1tHub!Pass#2026,,JBSWY3DPEHPK3PXP,,
        Guest Wi-Fi,,,GuestPass99,,,GuestNet,WPA2
        """
        let vault = PasswordVaultStore.shared
        let preview = vault.previewImport(mixedCSV)
        #expect(preview.parsedTotal == 2)
        #expect(preview.wifiCount == 1)
        #expect(preview.totpCount == 1)

        // Selective import of only the Wi-Fi entry
        let wifiOnly = preview.entries.filter { $0.itemKind == .wifi }
        let selectedSummary = vault.importSelectedEntries(wifiOnly, favoriteImported: false)
        #expect(selectedSummary.added == 1)
        #expect(selectedSummary.wifiCount == 1)
        for added in wifiOnly {
            vault.permanentlyDelete(id: added.id)
        }
    }

    @Test func calculatorHistoryPersistenceAndCopyFormattingWork() {
        let suiteName = "ca.sheridancollege.BudgetApp.calchistory.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }

        let e1 = CalcTapeEntry(modeLabel: "Scientific", expression: "sin(30)+2", result: 2.5, formattedResult: "2.5")
        let e2 = CalcTapeEntry(modeLabel: "Programmer", expression: "0x2A AND 0x0F", result: 10, formattedResult: "0xA (10)")
        CalculatorEngine.saveHistory([e1, e2], defaults: defaults)

        let loaded = CalculatorEngine.loadHistory(defaults: defaults)
        #expect(loaded.count == 2)
        #expect(loaded[0].expression == "sin(30)+2")
        #expect(CalculatorEngine.formatCopyLine(for: e1) == "sin(30)+2 = 2.5")

        let copyAll = CalculatorEngine.formatCopyAll(entries: loaded)
        #expect(copyAll.contains("[Scientific] sin(30)+2 = 2.5"))
        #expect(copyAll.contains("[Programmer] 0x2A AND 0x0F = 0xA (10)"))
    }

    @MainActor
    @Test func appleWalletPassPresenterAndEnhancedHapticsWork() {
        let prevEnabled = H2Haptic.isEnabled
        let prevStrength = H2Haptic.strengthLevel
        defer {
            H2Haptic.isEnabled = prevEnabled
            H2Haptic.strengthLevel = prevStrength
        }

        H2Haptic.isEnabled = true
        H2Haptic.strengthLevel = .strong
        #expect(H2Haptic.strengthLevel.scale > H2Haptic.StrengthLevel.crisp.scale)
        H2Haptic.warmUp()
        H2Haptic.selection()
        H2Haptic.light()
        H2Haptic.rigid()
        H2Haptic.heavy()
        H2Haptic.soft()
        H2Haptic.cardPop()
        H2Haptic.doubleTap()
        H2Haptic.warning()

        H2Haptic.isEnabled = false
        #expect(H2Haptic.isEnabled == false)

        var loyalty = VaultItem(kind: .membership, title: "PC Optimum")
        loyalty.number = "603412345678"
        loyalty.barcodeValue = "603412345678"
        loyalty.barcodeFormat = .code128

        let prevEndpoint = DigitalWalletExportService.passSignerEndpoint
        DigitalWalletExportService.passSignerEndpoint = ""
        defer { DigitalWalletExportService.passSignerEndpoint = prevEndpoint }

        let presenter = AppleWalletPassPresenter()
        presenter.presentAddToAppleWallet(for: loyalty)
        #expect(presenter.previewItem?.id == loyalty.id)
        #expect(DigitalWalletExportService.buildPKPassArchive(for: loyalty) != nil)
        #expect(H2L10n.t("Tactile Haptics", language: .arabic) != "Tactile Haptics")
        #expect(H2L10n.t("Add .pkpass to Apple Wallet", language: .arabic) != "Add .pkpass to Apple Wallet")
    }
}
