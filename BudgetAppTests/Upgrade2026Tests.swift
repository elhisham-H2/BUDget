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
}
