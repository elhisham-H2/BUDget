import Foundation
import UIKit
import Testing
@testable import BudgetApp

@MainActor
struct WorkTaxesTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private var log: WorkLog {
        let store = WorkJob(name: "Corner Store", hourlyRate: 20)
        let delivery = WorkJob(name: "Delivery", isSelfEmployed: true)
        return WorkLog(
            jobs: [store, delivery],
            pay: [
                PayEntry(jobID: store.id, date: day(2026, 3, 1), hours: 100, earned: 2_000, takenOff: 300),
                PayEntry(jobID: delivery.id, date: day(2026, 4, 1), hours: 10, earned: 300, kilometres: 250, note: "=Downtown"),
                PayEntry(jobID: delivery.id, date: day(2025, 12, 31), hours: 5, earned: 999, kilometres: 999)
            ],
            costs: [
                TaxCost(kind: .gas, date: day(2026, 4, 2), amount: 100),
                TaxCost(kind: .phone, date: day(2026, 4, 3), amount: 60, workPercent: 50),
                TaxCost(kind: .medical, date: day(2026, 5, 1), amount: 500, paidBack: 200),
                TaxCost(kind: .tuition, date: day(2026, 9, 1), amount: 4_000)
            ],
            totalKilometres: [2026: 1_000]
        )
    }

    @Test func addsUpOneYear() {
        let year = TaxYear(log, year: 2026, calendar: calendar)
        #expect(year.jobPay == 2_000 && year.takenOff == 300 && year.gigPay == 300)
        #expect(year.carShare == 0.25 && year.carClaim == 25)
        #expect(year.otherWorkCosts == 30)
        #expect(year.gigProfit == 245 && year.gigProfitPerHour == 24.5)
        #expect(year.tuition == 4_000)
        // 3% of 2,245 is lower than the yearly amount.
        #expect(year.health == 300)
        #expect(abs(year.healthClaim - (300 - 67.35)) < 0.001)
    }

    @Test func carCostsWaitForTheTotal() {
        var log = log
        log.totalKilometres = [:]
        let year = TaxYear(log, year: 2026, calendar: calendar)
        #expect(year.carShare == nil && year.carClaim == 0)
        // A total below the work kilometres can't claim more than everything.
        log.totalKilometres = [2026: 10]
        #expect(TaxYear(log, year: 2026, calendar: calendar).carShare == 1)
    }

    @Test func olderSavesStillOpen() throws {
        let old = Data(#"{"accounts":[],"gold":[],"goldPricePerGram":5,"interestGivenAway":{}}"#.utf8)
        var plan = try JSONDecoder().decode(GrowthPlan.self, from: old)
        #expect(plan.goldPricePerGram == 5 && plan.workLog.isEmpty)
        plan.workLog = log
        #expect(try JSONDecoder().decode(GrowthPlan.self, from: JSONEncoder().encode(plan)).workLog.pay.count == 3)
        plan.workLog = WorkLog()
        #expect(plan.work == nil)
    }

    @Test func exportIsSafeToOpenInASpreadsheet() {
        let csv = log.export(year: 2026, calendar: calendar).csv
        #expect(csv.contains("2026-04-01,Self-employed income,\"Delivery\",300.00"))
        #expect(csv.contains("\"'=Downtown\""))
        #expect(!csv.contains("999"))
        #expect(csv.contains("2026,Total km driven,,,,,,1000.00,"))
    }
}

@MainActor
struct AssistantTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }

    private func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @Test func splitsSeveralEntries() {
        #expect(CoachActionEngine.splitEntries("Gas 40, lunch 12 and got paid $2,000") == ["Gas 40", "lunch 12", "got paid $2,000"])
        #expect(CoachActionEngine.splitEntries("Got paid $2,000").isEmpty)
        #expect(CoachActionEngine.splitEntries("Move $50 from Fun to Food, then $20 to Gas").isEmpty)
        #expect(CoachActionEngine.splitEntries("Lunch 12 with Sam and Omar").isEmpty)
    }

    @Test func answersHowToQuestions() {
        #expect(HowTo.answer(to: "How do I keep a receipt?")?.tool == .receipts)
        #expect(HowTo.answer(to: "how to lock the app with a pin")?.icon == "lock.fill")
        #expect(HowTo.answer(to: "Lunch 12") == nil)
    }

    @Test func splitsPayday() {
        #expect(MoneyTools.splitPay(1_000, bills: 400, savingsPercent: 20) == .init(bills: 400, savings: 120, spending: 480, short: 0))
        #expect(MoneyTools.splitPay(300, bills: 400, savingsPercent: 20) == .init(bills: 300, savings: 0, spending: 0, short: 100))
    }

    @Test func findsBillsBeforeTheNextPayday() {
        let rent = MonthlyBill(name: "Rent", amount: 900, dayOfMonth: 1), phone = MonthlyBill(name: "Phone", amount: 50, dayOfMonth: 20)
        let paid = MonthlyBill(name: "Paid", amount: 10, dayOfMonth: 28, isPaidThisMonth: true)
        let due = MoneyTools.billsDue([rent, phone, paid], from: day(2026, 12, 26), until: day(2027, 1, 9), calendar: calendar)
        #expect(due.map(\.name) == ["Rent"])
    }

    @Test func warnsBeforeTrialsAndReturns() {
        let trial = FreeTrial(name: "Movies", ends: day(2027, 1, 10))
        #expect(MoneyTools.alertDate(for: trial, now: day(2027, 1, 1), calendar: calendar) == day(2027, 1, 8, 10))
        #expect(MoneyTools.alertDate(for: trial, now: day(2027, 1, 9, 9), calendar: calendar) == day(2027, 1, 9, 18))
        let receipt = KeptReceipt(store: "Shop", returnBy: day(2027, 1, 20), warrantyUntil: day(2028, 1, 1))
        #expect(ReceiptAlerts.alerts(for: [receipt], now: day(2027, 1, 1), calendar: calendar).map(\.date) == [day(2027, 1, 17, 10), day(2027, 1, 18, 10), day(2027, 12, 18, 10)])
    }

    @Test func taxReceiptsStayInStep() {
        var plan = GrowthPlan()
        var receipt = KeptReceipt(store: "Pharmacy", amount: 40, taxKind: .medicine)
        plan.keep(receipt)
        #expect(plan.workLog.costs.map(\.amount) == [40])
        receipt.amount = 45
        plan.keep(receipt)
        #expect(plan.workLog.costs.map(\.amount) == [45])
        receipt.taxKind = nil
        plan.keep(receipt)
        #expect(plan.work == nil && plan.keptReceipts.count == 1)
    }

    /// Checked against aladhan.com, within two minutes.
    @Test func prayerTimesMatchToronto() throws {
        let times = try #require(PrayerMath.times(on: day(2026, 12, 26), latitude: 43.65, longitude: -79.38, method: .northAmerica, hanafiAsr: false, calendar: calendar))
        for (prayer, hour, minute) in [(Prayer.fajr, 6, 23), (.dhuhr, 12, 18), (.asr, 14, 29), (.maghrib, 16, 47), (.isha, 18, 13)] {
            let expected = calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: hour, minute: minute))!
            #expect(abs(try #require(times[prayer]).timeIntervalSince(expected)) <= 120)
        }
        // Summer nights in the far north never get fully dark.
        #expect(PrayerMath.times(on: day(2026, 6, 21), latitude: 57, longitude: -2, method: .muslimWorldLeague, hanafiAsr: false, calendar: calendar)?.count == 5)
    }

    @Test func qiblaPointsNorthEastFromToronto() {
        #expect(abs(PrayerMath.qibla(latitude: 43.65, longitude: -79.38) - 54.6) < 0.5)
    }

    @Test func holidaysMatchKnownDates() throws {
        let toronto = calendar.timeZone
        func date(_ list: [FaithHoliday], _ name: String) -> Date? { list.first { $0.name == name }?.date }
        let jewish = FaithDates.jewish(after: day(2027, 1, 1), timeZone: toronto)
        #expect(date(jewish, "Purim") == day(2027, 3, 23, 0))
        #expect(date(jewish, "Passover") == day(2027, 4, 22, 0))
        #expect(date(jewish, "Rosh Hashanah") == day(2027, 10, 2, 0))
        #expect(date(FaithDates.christian(after: day(2027, 1, 1), isOrthodox: false, timeZone: toronto), "Easter") == day(2027, 3, 28, 0))
        #expect(date(FaithDates.christian(after: day(2027, 1, 1), isOrthodox: true, timeZone: toronto), "Easter") == day(2027, 5, 2, 0))
        let shabbat = try #require(FaithDates.shabbat(after: day(2026, 12, 28), latitude: 43.65, longitude: -79.38, calendar: calendar))
        #expect(calendar.isDate(shabbat.start, inSameDayAs: day(2027, 1, 1)) && calendar.isDate(shabbat.end, inSameDayAs: day(2027, 1, 2)))
    }

    @Test func holidaysGetTheRightWords() {
        let greetings = FaithReminders.greetings(now: day(2026, 12, 1), faiths: Faith.allCases)
        #expect(["Eid Mubarak! 🎉", "Happy Hanukkah! 🕎", "Merry Christmas! 🎄"].allSatisfy { title in greetings.contains { $0.title == title } })
        // Nobody gets another faith's greetings.
        #expect(!FaithReminders.greetings(now: day(2026, 12, 1), faiths: [.islamic]).contains { $0.title.contains("Christmas") })
        #expect(FaithReminders.greetings(now: day(2026, 12, 1), faiths: []).isEmpty)
        #expect(FaithDates.greeting(for: "Yom Kippur")?.title.contains("Happy") == false)
    }

    @Test func emptyBudgetsAreNeverBackedUp() throws {
        let suite = "backup-\(UUID().uuidString)"
        let store = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: try #require(UserDefaults(suiteName: suite)), enableExternalSyncEffects: false, seedDefaultOwnerAccounts: false)
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        _ = store.createFreshAccount(displayName: "Layla Noor", username: "layla", email: "layla.n@example.com", password: "", role: .personal, avatarEmoji: "💜", currency: .cad, themeAccent: .royalPurple)
        #expect(!store.hasSomethingToBackUp)
        #expect(CloudBackup.fileName("Lay/la.1") == "BUDget backup (Layla1).json")
    }

    /// The Android app has the same test, so each can always open the other's locked files.
    @Test func opensTheSharedLockedFile() throws {
        #expect(try EncryptedBackupEnvelope.open(Data(#"{"createdAt":"2027-01-01T00:00:00Z","format":"h2-encrypted-backup","iterations":1000,"kdf":"pbkdf2","salt":"AAECAwQFBgcICQoLDA0ODw==","sealed":"AAECAwQFBgcICQoLgweofkLPs8UwhHDHuiomX1nFjKd/4Fwk9nGSZjB3mdGeUA==","version":1}"#.utf8), password: "made-up-password") == Data("{\"hello\":\"BUDget\"}".utf8))
    }

    // MARK: My Car

    private func day(_ text: String) -> Date { try! Date(text + "T12:00:00Z", strategy: .iso8601) }

    @Test func fuelUseNeedsFullTanks() {
        let fills = [
            FillUp(date: day("2026-01-01"), litres: 40, total: 60, odometer: 10_000),
            FillUp(date: day("2026-01-08"), litres: 15, total: 22, odometer: 10_200, isFull: false),
            FillUp(date: day("2026-01-15"), litres: 30, total: 45, odometer: 10_500),
        ]
        // The first tank isn't counted, because nobody knows how far it went. The part fill is.
        #expect(CarMath.overall(fills) == CarMath.FuelUse(kilometres: 500, litres: 45, cost: 67))
        #expect(CarMath.overall(fills)?.per100 == 9)
        #expect(CarMath.overall(Array(fills.prefix(2))) == nil)
        var missed = fills
        missed[2].missedOne = true
        #expect(CarMath.overall(missed) == nil)
    }

    @Test func servicesComeDueByDateOrDistance() {
        var log = CarLog(fills: [FillUp(date: day("2026-01-01"), litres: 40, total: 60, odometer: 10_000), FillUp(date: day("2026-01-31"), litres: 40, total: 60, odometer: 13_000)])
        #expect(CarMath.kilometresPerDay(log) == 100)
        let now = day("2026-01-31")
        let oil = CarService(name: "Oil change", lastDate: day("2026-01-01"), lastOdometer: 10_000, everyMonths: 6, everyKilometres: 8_000, cost: 80)
        // 5,000 km left at 100 km a day comes before six months.
        #expect(CarMath.due(oil, in: log, now: now).kilometresLeft == 5_000)
        #expect(CarMath.due(oil, in: log, now: now).date == Calendar.current.date(byAdding: .day, value: 50, to: Calendar.current.startOfDay(for: now)))
        #expect(CarMath.due(oil, in: log, now: now).status == .fine)
        log.fills.append(FillUp(date: day("2026-03-15"), litres: 40, total: 60, odometer: 17_600))
        #expect(CarMath.due(oil, in: log, now: day("2026-03-15")).status == .soon)
        log.fills.append(FillUp(date: day("2026-03-20"), litres: 40, total: 60, odometer: 18_100))
        #expect(CarMath.due(oil, in: log, now: day("2026-03-20")).status == .overdue)
        let battery = CarService(name: "Battery check", lastDate: day("2025-01-01"), everyMonths: 12)
        #expect(CarMath.due(battery, in: CarLog(), now: now).status == .overdue)
        #expect(CarMath.monthlySetAside(CarLog(services: [CarService(name: "Insurance renewal", everyMonths: 12, cost: 1_200)])) == 100)
    }

    @Test func odometerTyposAreCaught() {
        let log = CarLog(fills: [FillUp(date: day("2026-01-01"), litres: 40, total: 60, odometer: 10_000), FillUp(date: day("2026-01-20"), litres: 40, total: 60, odometer: 11_000)])
        #expect(CarMath.fits(10_500, on: day("2026-01-10"), in: log, ignoring: UUID()))
        #expect(!CarMath.fits(1_050, on: day("2026-01-10"), in: log, ignoring: UUID()))
        #expect(!CarMath.fits(105_000, on: day("2026-01-10"), in: log, ignoring: UUID()))
        #expect(CarMath.fits(105_000, on: day("2026-01-25"), in: log, ignoring: UUID()))
    }

    @Test func healthMath() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        func at(_ day: Int, _ hour: Int = 12) -> Date { utc.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour))! }
        // Checking a dose off & back on keeps the count right.
        var pill = Medicine(name: "Example", times: [540, 1_260], left: 10, perDose: 1)
        #expect(pill.daysLeft == 5)
        HealthMath.toggle(&pill, 540, on: at(3), calendar: utc)
        #expect(pill.left == 9 && pill.taken == ["2027-01-03 540"])
        HealthMath.toggle(&pill, 540, on: at(3), calendar: utc)
        #expect(pill.left == 10 && pill.taken.isEmpty)
        // Cycles of 28 & 30 days.
        let starts = [utc.date(from: DateComponents(year: 2026, month: 11, day: 1))!, utc.date(from: DateComponents(year: 2026, month: 11, day: 29))!, utc.date(from: DateComponents(year: 2026, month: 12, day: 29))!]
        #expect(HealthMath.cycle(starts, calendar: utc) == HealthMath.Cycle(length: 29, spread: 2, next: utc.date(from: DateComponents(year: 2027, month: 1, day: 27))!))
        #expect(HealthMath.cycle([starts[0]], calendar: utc) == nil)
        // A phone & a watch logging the same hours count once.
        let night = BodyReader.sleepByNight([DateInterval(start: at(1, 23), end: at(2, 5)), DateInterval(start: at(2, 1), end: at(2, 7))], calendar: utc)
        #expect(night == [utc.startOfDay(for: at(2)): 8 * 3_600])
        let gym = HealthData(workouts: [Workout(date: at(5)), Workout(date: at(9))], gymMonthlyCost: 50)
        #expect(HealthMath.costPerVisit(gym, now: at(10))?.each == 25)
        #expect(TypicalFood.matching(["food", "pizza"]).first?.name == "Pizza (2 slices)")
        #expect(MealPrep(portions: 5, cost: 20).costEach == 4)
    }

    @Test func healthIsEncryptedAndErased() throws {
        let account = UUID()
        var data = HealthData()
        data.foods = [FoodEntry(name: "Example meal", calories: 500)]
        try HealthVault.write(data, account)
        #expect(try HealthVault.read(account) == data)
        HealthVault.erase(account)
        #expect(try HealthVault.read(account) == nil)
    }

    @Test func readsTheWeatherForAPlan() throws {
        func step(_ hour: Int, _ temperature: Double, _ rain: Double, _ symbol: String) -> String {
            #"{"time":"2027-06-05T\#(String(format: "%02d", hour)):00:00Z","data":{"instant":{"details":{"air_temperature":\#(temperature),"wind_speed":5}},"next_1_hours":{"summary":{"symbol_code":"\#(symbol)"},"details":{"precipitation_amount":\#(rain)}}}}"#
        }
        let json = #"{"properties":{"timeseries":[\#([step(15, 21, 0, "fair_day"), step(18, 19, 2.1, "rain"), step(20, 17, 0, "cloudy")].joined(separator: ","))]}}"#
        let hours = HangoutWeather.decode(Data(json.utf8))
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        func at(_ hour: Int) -> Date { utc.date(from: DateComponents(year: 2027, month: 6, day: 5, hour: hour))! }
        let wet = try #require(HangoutWeather.at(at(18), in: hours, calendar: utc))
        #expect(wet.advice == .wet && wet.dryTime == at(20) && wet.icon == "cloud.rain.fill")
        let dry = try #require(HangoutWeather.at(at(15), in: hours, calendar: utc))
        #expect(dry.advice == .good && dry.dryTime == nil && dry.hour.wind == 18)
        // Too far from any forecast.
        #expect(HangoutWeather.at(at(3), in: hours, calendar: utc) == nil && HangoutWeather.decode(Data("{}".utf8)).isEmpty)
    }

    @Test func readsGoldPrices() throws {
        let prices = try #require(GoldMarket.decode(Data(#"{"date":"2027-01-01","xau":{"cad":3110.34768,"usd":2000,"btc":0.02,"1inch":9}}"#.utf8)))
        #expect(abs(try #require(prices.gram("CAD")) - 100) < 0.0001)
        #expect(prices.ounce["1INCH"] == nil && GoldMarket.decode(Data("{}".utf8)) == nil)
        #expect(GoldMarket.change(from: 100, to: 110).map { ($0 * 10).rounded() } == 100)
    }

    /// Every kind of code is read back from its own picture, the way a till would.
    @Test func passesScanAsTheSameCode() async throws {
        let codes: [(VaultBarcodeFormat, String)] = [(.qr, "https://example.com/pass/42"), (.code128, "MEMBER-0042"), (.pdf417, "TICKET 42"), (.aztec, "BOARD 42"),
                                                     (.ean13, "4006381333931"), (.ean8, "96385074"), (.code39, "BUDGET-42"), (.itf, "1234567890")]
        for (format, value) in codes {
            let image = try #require(VaultBarcodeService.image(for: value, format: format), "\(format)")
            let data = try #require(UIImage(cgImage: image).pngData())
            let found = await VaultBarcodeService.detectBarcode(in: data)
            #expect(found?.value == value && found?.format == format, "\(format): \(String(describing: found))")
        }
        #expect(VaultBarcodeService.image(for: "4006381333932", format: .ean13) == nil)
    }

    @Test func plansUnlockWhatTheyInclude() {
        #expect(Plan.from(productID: Plan.gold.productID(.yearly)) == .gold)
        #expect(Plan.from(productID: "something.else") == nil)
        #expect(PlanStore.allows(.coach, on: .silver, isSelling: true) && !PlanStore.allows(.work, on: .silver, isSelling: true))
        // $4.99 a month next to $47.99 a year.
        #expect(PlanStore.saving(price: 47.99, perYear: 1, comparedTo: 4.99, otherPerYear: 12) == 19)
        #expect(PlanStore.saving(price: 70, perYear: 1, comparedTo: 5, otherPerYear: 12) == nil)
        // Bigger plans save more over a year.
        #expect([Plan.silver, .gold, .diamond].map { $0.plannedSaving(.yearly) } == [19, 25, 33])
        #expect(Plan.bronze.plannedPrice(.monthly) == nil)
        #expect(PlanStore.allows(.cloud, on: .bronze, isSelling: false))
    }
}
