import Foundation
import UIKit
import Testing
@testable import BudgetApp

/// Weather, faith, cycle, Buddy's topics & bank alerts. Every store and amount here is made up.
@MainActor
struct EverydayTests {
    private var toronto: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }
    private func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date { toronto.date(from: DateComponents(year: year, month: month, day: day, hour: hour))! }

    private func store() -> AppDataStore {
        AppDataStore(database: BudgetDatabase(inMemory: true), defaults: UserDefaults(suiteName: "everyday-\(UUID().uuidString)")!, enableExternalSyncEffects: false, seedDefaultOwnerAccounts: false)
    }

    @Test func bankAlerts() {
        #expect(BankAlert.parse("💳 You spent $12.34 at CORNER BAKERY. You have $50.00 left in your Spendable.") == BankAlert(amount: 12.34, store: "Corner Bakery"))
        #expect(BankAlert.parse("You spent $1,204.00 at Test Store. You have $9.00 left.")?.amount == 1_204)
        #expect(BankAlert.parse("A purchase of $8.50 at PIZZA PLACE #0042 was made on your debit card.") == BankAlert(amount: 8.5, store: "Pizza Place"))
        #expect(BankAlert.parse("Your card was used at Test Cafe for $4.25") == BankAlert(amount: 4.25, store: "Test Cafe"))
        #expect(BankAlert.parse("💰 $20.00 was added to your account.")?.isIncoming == true)
        #expect(BankAlert.parse("Transaction declined. A transaction from TEST SHOP for $30.00 was declined because there wasn't enough.") == nil)
        #expect(BankAlert.parse("Your verification code is 123456") == nil)
        #expect(BankAlert.parse("A payment of $75.00 to your card account was received.") == nil)
        #expect(BankAlert.parse("Good morning! Check out our new offer: $50 bonus") == nil)
    }

    @Test func alertAndApplePayCountOnce() {
        let store = store()
        store.transactions = []
        let now = Date()
        func tap(_ amount: Double, _ minutes: Double) -> WidgetPendingAction { WidgetPendingAction(kind: .logTransaction, createdAt: now.addingTimeInterval(minutes * 60), title: "Test Cafe", amount: amount, isIncome: false, notes: "Logged via Apple Pay", paymentMethod: PaymentMethod.applePay.rawValue) }
        func alert(_ amount: Double, _ minutes: Double) -> WidgetPendingAction { var a = BankAlert(amount: amount, store: "TEST CAFE").pendingAction(card: nil); a.createdAt = now.addingTimeInterval(minutes * 60); return a }
        _ = BudgetSharedBridge.drainPendingActions()
        [tap(5.5, 0), alert(5.5, 1), alert(5.5, 2), alert(7, 2), tap(7, 3)].forEach(BudgetSharedBridge.enqueueAction)
        store.syncPendingWidgetActions()
        // One 5.50 by phone, a second 5.50 by card, & one 7.00.
        #expect(store.transactions.map(\.amount).sorted() == [5.5, 5.5, 7])
    }

    @Test func buddyKnowsTheTopic() {
        let topics: [(String, BuddyKnowledge.Topic?)] = [
            ("How much did I spend on medicine?", nil), ("Can I afford a gym membership?", nil), ("lunch 12", nil), ("What should I do today?", nil),
            ("When is Fajr?", .faith), ("Do I need an umbrella?", .weather), ("How did I sleep last night?", .health), ("when is my next period", .health),
            ("I want to die", .crisis), ("my dad has chest pain", .emergency), ("how do I purge", .eating), ("Why is the sky blue?", .general), ("Pay my phone bill", nil)
        ]
        for (text, topic) in topics { #expect(BuddyKnowledge.topic(of: text) == topic, "\(text)") }
    }

    @Test func urgentWordsAlwaysGetTheHelpLine() async {
        let turn = await CoachActionEngine.respond(to: "I want to kill myself", store: store())
        #expect(turn.reply.answer.contains("9-8-8"))
        #expect(turn.actions.isEmpty)
    }

    @Test func cycles() {
        var data = HealthData()
        data.periodStarts = [day(2026, 9, 1), day(2026, 9, 29), day(2026, 10, 29), day(2026, 11, 26)]
        let first = toronto.startOfDay(for: day(2026, 11, 26))
        data.periodEnds = [first: day(2026, 11, 30, 0)]
        let records = CycleMath.records(data, calendar: toronto)
        #expect(records.map(\.length) == [nil, 28, 30, 28])
        #expect(CycleMath.summary(records, calendar: toronto) == .init(average: 29, shortest: 28, longest: 30, period: 5, count: 3))
        #expect(CycleMath.upcoming(records, calendar: toronto).first == toronto.startOfDay(for: day(2026, 12, 25)))
        #expect(CycleMath.phase(on: day(2026, 11, 27), records, now: day(2026, 12, 1), calendar: toronto)?.phase == .period)
        #expect(CycleMath.phase(on: day(2026, 12, 11), records, now: day(2026, 12, 12), calendar: toronto)?.phase == .ovulation)
        #expect(CycleMath.worthAsking(records, now: day(2026, 12, 1), calendar: toronto) == nil)
        #expect(CycleMath.worthAsking(records, now: day(2027, 4, 1), calendar: toronto) != nil)
    }

    @Test func wholeQuran() {
        #expect(QuranSurah.all.count == 114)
        #expect(QuranSurah.all.reduce(0) { $0 + $1.v.count } == 6_236)
        #expect(UIFont(name: ReaderView.quranFont, size: 20) != nil)
        // These codes would be drawn as other marks in the Quran font.
        #expect(!QuranSurah.all.contains { $0.v.contains { $0.unicodeScalars.contains { [0x656, 0x657, 0x65E].contains($0.value) } } })
        #expect(QuranSurah.position(1, 1) == 1)
        #expect(QuranSurah.position(2, 255) == 262)
        #expect(QuranSurah.position(114, 6) == 6_236)
        #expect(Scripture.recitation(surah: 2, verse: 255, reciter: "ar.alafasy")?.absoluteString == "https://cdn.islamic.network/quran/audio/128/ar.alafasy/262.mp3")
    }

    @Test func bibleChapter() throws {
        let json = #"{"thisChapterAudioLinks":{"hays":"https://example.com/a.mp3"},"chapter":{"number":1,"content":[{"type":"heading","content":["Title"]},{"type":"verse","number":1,"content":["First part,",{"noteId":0},{"text":"second part."}]},{"type":"line_break"},{"type":"verse","number":2,"content":["Next."]}]}}"#
        let chapter = try Scripture.parse(Data(json.utf8))
        #expect(chapter.verses == [Verse(number: 1, text: "First part, second part."), Verse(number: 2, text: "Next.")])
        #expect(chapter.readers.keys.first == "hays")
    }

    @Test func prayersForEveryFaith() {
        for faith in Faith.allCases {
            #expect(!SavedPrayer.of(faith).isEmpty)
            #expect(!BeadPhrase.of(faith).isEmpty)
        }
        #expect(Set(SavedPrayer.all.map(\.id)).count == SavedPrayer.all.count)
    }

    @Test func prayerLogStreak() {
        var log = PrayerLog()
        let now = day(2026, 12, 20), full = Dictionary(uniqueKeysWithValues: Prayer.allCases.map { ($0.rawValue, PrayerLog.Mark.onTime) })
        for back in [1, 2, 4] { log.fard[PrayerLog.key(day(2026, 12, 20 - back), calendar: toronto)] = full }
        #expect(log.streak(now: now, calendar: toronto) == 2)
        // A paused day is skipped over, not counted.
        log.paused.insert(PrayerLog.key(day(2026, 12, 17), calendar: toronto))
        #expect(log.streak(now: now, calendar: toronto) == 3)
        log.fard[PrayerLog.key(now, calendar: toronto)] = ["fajr": .missed]
        #expect(log.owed == 1)
        #expect(log.done(now, calendar: toronto) == 0)
    }

    @Test func prayerAlarms() {
        let fajr = day(2026, 12, 20, 6), dhuhr = day(2026, 12, 20, 12), now = day(2026, 12, 20, 1)
        let plan = PrayerAlarms.planned([(.fajr, fajr), (.dhuhr, dhuhr)], chosen: ["fajr"], fajrEarly: 15, fajrAgain: true, now: now)
        #expect(plan.map(\.date) == [fajr.addingTimeInterval(-900), fajr.addingTimeInterval(-300)])
    }

    @Test func directionsAndDaylight() throws {
        let qibla = PrayerMath.qibla(latitude: 43.55, longitude: -79.65)
        #expect(abs(qibla - 54.5) < 1)
        let sun = try #require(PrayerMath.daylight(on: day(2026, 12, 21), latitude: 43.55, longitude: -79.65, calendar: toronto))
        #expect(abs(sun.set.timeIntervalSince(sun.rise) / 3_600 - 8.95) < 0.15)
        #expect(PrayerReminders.adjustments("fajr:2,isha:-3") == [.fajr: 2, .isha: -3])
    }

    @Test func rainAcrossTheDay() {
        let start = toronto.startOfDay(for: day(2026, 12, 20))
        let hours = (0..<24).map { HangoutWeather.Hour(time: start.addingTimeInterval(Double($0) * 3_600), temperature: Double($0), wind: 5, rain: $0 < 3 ? 1 : 0, symbol: "cloudy") }
        let today = WeatherDay.days(hours, calendar: toronto)
        #expect(today.count == 1)
        #expect(today.first.map { [$0.low, $0.high, $0.rain] } == [0, 23, 3])
    }

    @Test func shoppingAndMarks() {
        let milk = EverydayLists.readItem("2 oat milk 4.50")
        #expect([milk.name, "\(milk.quantity)", "\(milk.price ?? 0)"] == ["oat milk", "2", "4.5"])
        #expect(EverydayLists.readItem("eggs").quantity == 1)
        #expect(EverydayLists.readItem("7 up").name == "up")
        var lists = EverydayLists()
        lists.shopping = [milk, ShoppingItem(name: "Bread", price: 3, isInCart: true)]
        #expect([lists.cartTotal, lists.inCartTotal] == [12, 3])
        lists.todos = [ToDo(title: "Quiz", course: "Math", worth: 20, mark: 90, isSchool: true), ToDo(title: "Midterm", course: "Math", worth: 30, mark: 70, isSchool: true), ToDo(title: "Final", course: "Math", worth: 50, isSchool: true)]
        #expect(lists.courseMark("Math")?.mark == 78)
        #expect(lists.needed(for: 80, in: "Math") == 82)
        #expect(lists.needed(for: 80, in: "New course") == 80)
    }

    @Test func remindersComeInTime() {
        let now = day(2026, 12, 20)
        var lists = EverydayLists()
        lists.todos = [ToDo(title: "Essay", due: day(2026, 12, 25), remindBefore: 1_440), ToDo(title: "Old", due: day(2026, 12, 1), remindBefore: 0), ToDo(title: "No reminder", due: day(2026, 12, 25))]
        lists.expiring = [ExpiryItem(name: "Milk", kind: .food, date: day(2026, 12, 23))]
        let found = ListKeeper.reminders(lists, now: now, calendar: toronto)
        #expect(found.map(\.title) == ["Milk", "Milk", "Essay"])
        #expect(found.last?.date == day(2026, 12, 24))
    }

    @Test func cropStraightensACard() async throws {
        // A white card on black, a little off to one side.
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { context in
            UIColor.black.setFill(); context.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
            UIColor.white.setFill(); context.fill(CGRect(x: 160, y: 150, width: 476, height: 300))
        }
        let data = try #require(photo.jpegData(compressionQuality: 0.95)), scale = photo.scale
        let corners = CardCorners(topLeft: CGPoint(x: 0.2, y: 0.25), topRight: CGPoint(x: 0.795, y: 0.25), bottomRight: CGPoint(x: 0.795, y: 0.75), bottomLeft: CGPoint(x: 0.2, y: 0.75))
        let cropped = try #require(await CardCropper.crop(data, corners).flatMap(UIImage.init(data:)))
        #expect(abs(cropped.size.width / cropped.size.height - CardCropper.cardShape) < 0.05)
        #expect(abs(cropped.size.width - 476 * scale) < 12 * scale)
    }

    @Test func cardsMatchTheirPlace() {
        var card = VaultItem(kind: .membership, title: "Coffee at Starbucks")
        #expect(CardStyle.of(card)?.icon == "cup.and.heat.waves.fill")
        #expect(CardStyle.of(VaultItem(kind: .other, title: "Corner store")) == nil)
        card.title = "SCENE+"
        #expect(CardStyle.of(card)?.icon == "popcorn.fill")
    }

    @Test func payFromHours() throws {
        var job = WorkJob(name: "Corner Store", hourlyRate: 20)
        func pay(_ month: Int, _ hours: Double, _ earned: Double, _ off: Double) -> PayEntry { PayEntry(jobID: job.id, date: day(2026, month, 1), hours: hours, earned: earned, takenOff: off) }
        #expect(PayEstimate.guess(job, hours: 30, pay: []) == .init(before: 600, takeHome: 600, knowsDeductions: false))
        // The third pay had a bonus in it. The next guess stays the same.
        let past = [pay(9, 40, 800, 80), pay(10, 40, 800, 80), pay(11, 40, 1_800, 360)]
        job.hourlyRate = 0
        let guess = try #require(PayEstimate.guess(job, hours: 30, pay: past))
        #expect(guess.before == 600)
        #expect(abs(guess.takeHome - 540) < 0.01)
        #expect(PayEstimate.guess(job, hours: 30, extra: 100, pay: past)?.before == 700)
        #expect(PayEstimate.guess(job, hours: 0, pay: past) == nil)
        #expect(PayEstimate.guess(WorkJob(name: "New"), hours: 10, pay: past) == nil)
    }

    @Test func rewardsForStoresYouVisit() {
        let now = day(2026, 12, 20), category = UUID()
        func buy(_ title: String, _ daysAgo: Double) -> AppTransaction { AppTransaction(title: title, amount: 10, type: .expense, categoryId: category, date: now.addingTimeInterval(-daysAgo * 86_400)) }
        let list = [1, 5, 9, 20].map { buy("Shoppers Drug Mart", $0) } + [buy("Shoppers Drug Mart", 90)] + [2, 3].map { buy("Tim Hortons", $0) }
        let hints = RewardsHint.find(list, cards: [], now: now)
        #expect(hints == [.init(program: "PC Optimum", store: "Shoppers Drug Mart", visits: 4, spent: 40)])
        #expect(RewardsHint.find(list, cards: ["My PC Optimum"], now: now).isEmpty)
        #expect(RewardsHint.find(list, cards: [], dismissed: ["PC Optimum"], now: now).isEmpty)
    }

    @Test func digitsRollFromZero() {
        #expect(RollingText.start("$1,240.35 to spend.") == "$0,000.00 to spend.")
        #expect(RollingText.start("Good night.") == "Good night.")
    }

    @Test func plantGrowsWithMoneyPutAside() {
        #expect([-50, 100, 600, 1_500, 3_200].map { BuddyGrowth.stage(left: $0, monthly: 1_000) } == [0, 1, 2, 3, 4])
        #expect(BuddyGrowth.stage(left: 100, monthly: 1_000, savings: 3_000) == 4)
        #expect(BuddyGrowth.names.count == 5 && BuddyGrowth.words.count == 5)
        // Buddy never makes anyone feel bad about money.
        let said = (BuddyGrowth.words + BuddyReactor.words.values.flatMap { $0 }).joined(separator: " ").lowercased()
        #expect(!["bad", "fail", "poor", "broke", "ashamed", "should have"].contains { said.contains($0) })
    }

    @Test func outfitsFollowTheYear() {
        func look(_ month: Int, _ date: Int, _ faiths: Set<Faith> = []) -> AppIconChoice { SeasonLook.today(day(2026, month, date), faiths: faiths, calendar: toronto) }
        #expect([look(12, 24), look(12, 30), look(2, 14), look(7, 15), look(10, 31), look(1, 20)] == [.christmas, .newyearseve, .valentines, .summer, .halloween, .winter])
        #expect(look(12, 24, [.islamic]) == .winter)
        #expect(look(12, 24, [.christian]) == .christmas)
        #expect(SeasonLook.today(day(2027, 2, 20), faiths: [.islamic], calendar: toronto) == .ramadan)
        #expect(SeasonLook.today(day(2027, 2, 20), faiths: [], calendar: toronto) == .winter)
    }

    @Test func buddyRemembersOnlyWhatHeShould() {
        #expect(MemoryWords.read("Remember that I get paid on Fridays.") == .remember("I get paid on Fridays"))
        #expect(MemoryWords.read("don't forget my rent is due on the 1st") == .remember("my rent is due on the 1st"))
        #expect(MemoryWords.read("Forget about my rent") == .forget("my rent"))
        #expect(MemoryWords.read("What do you remember?") == .list)
        #expect(MemoryWords.read("Can I afford lunch?") == nil)
        #expect(MemoryWords.isSecret("my card is 4111 1111 1111 1111"))
        #expect(MemoryWords.isSecret("my wifi password is cat"))
        #expect(!MemoryWords.isSecret("I get paid $1,200 on Fridays"))
        #expect(MemoryWords.matches(["I get paid on Fridays", "Sam likes sushi"], "that sam likes sushi") == [1])
        #expect(MemoryWords.matches(["a", "b"], "everything") == [0, 1])
    }

    @Test func memoryStaysOutOfHealth() {
        let memory = BuddyMemory.shared, account = UUID()
        memory.use(account)
        defer { BuddyMemory.erase(account) }
        #expect(memory.answer("remember I get paid on Fridays", l: { $0 })?.contains("Fridays") == true)
        #expect(memory.saved.facts == ["I get paid on Fridays"])
        _ = memory.answer("remember my period started today", l: { $0 })
        _ = memory.answer("remember my password is cat", l: { $0 })
        #expect(memory.saved.facts.count == 1)
        memory.add(ChatLine(isMine: true, text: "Can I afford lunch?"))
        memory.add(ChatLine(isMine: true, text: "when is my next period", isPrivate: true))
        memory.add(ChatLine(isMine: true, text: "and dinner?"))
        #expect(!memory.context.contains("period"))
        #expect(memory.context.contains("Fridays") && memory.context.contains("lunch"))
        #expect(BuddyMemory.kept(memory.open)?.lines.count == 2)
        #expect(memory.open.title == "Can I afford lunch?")
        _ = memory.answer("forget fridays", l: { $0 })
        #expect(memory.saved.facts.isEmpty)
    }

    @Test func readsATimetable() {
        let found = ClassReader.read(["Winter Schedule", "MONDAY", "8:00 AM – 9:00 AM • INFO 10001 (P02)", "First Course", "Room: ABC-101 • Prof. A. Person", "11:00 - 1:00 PM PROG 20002", "Second Course", "Room: B2", "TUESDAY", "6:00 PM – 9:00 PM • LITT 30003GD (P01)", "Third: A Course"])
        #expect(found.map(\.name) == ["First Course", "Second Course", "Third: A Course"])
        #expect(found.map(\.code) == ["INFO 10001", "PROG 20002", "LITT 30003GD"])
        #expect(found.map(\.weekday) == [2, 2, 3])
        #expect(found.map(\.start) == [480, 660, 1_080] && found.map(\.end) == [540, 780, 1_260])
        #expect(found[0].room == "ABC-101" && found[0].teacher == "A. Person")
        var lists = EverydayLists()
        lists.classes = found
        #expect(lists.upcoming(after: day(2027, 1, 4, 10), count: 2, calendar: toronto).map(\.item.name) == ["Second Course", "Third: A Course"])
        lists.termEnd = day(2027, 1, 4, 0)
        #expect(lists.upcoming(after: day(2027, 1, 4, 10), count: 9, calendar: toronto).map(\.item.name) == ["Second Course"])
        // Lists saved before classes existed still open.
        #expect((try? JSONDecoder().decode(EverydayLists.self, from: Data(#"{"todos":[],"shopping":[],"expiring":[],"prices":{}}"#.utf8)))?.classes == nil)
    }

    @Test func businessNamesAndMoney() {
        #expect(["@some.one", "https://www.instagram.com/some.one/?hl=en", "ig.me/m/some.one", " some.one "].map(BusinessData.cleanHandle) == Array(repeating: "some.one", count: 4))
        #expect(BusinessData.message("some.one")?.absoluteString == "https://ig.me/m/some.one" && BusinessData.message("") == nil)
        #expect(BusinessData.fill("Hey {name}! That's {price}.", name: "Sam Lee", price: "$40") == "Hey Sam! That's $40." && BusinessData.fill("Hey {name}!", name: "", price: nil) == "Hey!")
        var data = BusinessData()
        data.requests = [ClientRequest(price: 40, stage: .done), ClientRequest(price: 60, stage: .paid, paidAt: day(2026, 12, 3)), ClientRequest(price: 90, stage: .paid, paidAt: day(2026, 11, 3))]
        #expect(data.owed == 40 && data.earned(in: day(2026, 12, 30), calendar: toronto) == 60 && data.open.count == 1)
    }

    @Test func bedtimeGoesBackOverMidnight() {
        #expect(Bedtime.before(0, by: 60) == 23 * 60 && Bedtime.before(10, by: 15) == 23 * 60 + 55 && Bedtime.before(22 * 60, by: 60) == 21 * 60)
        let nights = [day(2026, 12, 1, 23), day(2026, 12, 3, 0), day(2026, 12, 4, 1), day(2026, 12, 4, 5)]
        #expect(Bedtime.usual(nights, calendar: toronto) == 0)
        #expect(Bedtime.usual([day(2026, 12, 1, 23)], calendar: toronto) == nil)
    }

    @Test func eachPrayerKeepsItsOwnSound() {
        let picked: [Prayer: PrayerSound] = [.fajr: .fullAthan, .asr: .silent]
        #expect(PrayerSound.write(picked) == "asr:silent,fajr:fullAthan" && PrayerSound.read("asr:silent,fajr:fullAthan,oops") == picked)
        #expect(PrayerSound.read(nil).isEmpty)
        let start = day(2026, 12, 30, 6), end = day(2026, 12, 30, 12)
        #expect(NextPrayerCard.part(last: start, next: end, now: day(2026, 12, 30, 9)) == 0.5 && NextPrayerCard.part(last: start, next: end, now: day(2026, 12, 30, 13)) == 1)
    }

    @Test func goalsStayKind() {
        let today = toronto.startOfDay(for: day(2026, 12, 30)), back = { (days: Int) in self.toronto.date(byAdding: .day, value: -days, to: today)! }
        // A slow start today doesn't break the streak.
        #expect(BodyMath.streak([today: 10, back(1): 30, back(2): 45, back(4): 60], goal: 30, now: day(2026, 12, 30), calendar: toronto) == 2)
        #expect(BodyMath.streak([today: 30, back(1): 30], goal: 30, now: day(2026, 12, 30), calendar: toronto) == 2)
        #expect(BodyMath.goal(.move, nil) == 400 && BodyMath.goal(.move, ["move": 90_000]) == 1_500 && BodyMath.goal(.sleep, ["sleep": 2]) == 6)
        let said = (0...3).flatMap { done in [8, 14, 23].map { BodyMath.cheer(done, hour: $0) } }.joined(separator: " ").lowercased()
        #expect(!["lazy", "bad", "fail", "burn", "should"].contains { said.contains($0) })
    }

    @Test func feelsLikeAndTheMoon() {
        let start = day(2026, 12, 30)
        #expect(Int(HangoutWeather.Hour(time: start, temperature: -10, wind: 30, rain: 0, symbol: "cloudy").feelsLike.rounded()) == -20)
        #expect(Int(HangoutWeather.Hour(time: start, temperature: 30, wind: 5, rain: 0, symbol: "cloudy", dewPoint: 20).feelsLike.rounded()) == 38)
        #expect(HangoutWeather.Hour(time: start, temperature: 15, wind: 40, rain: 0, symbol: "cloudy").feelsLike == 15)
        #expect(WeatherMath.moonName(WeatherMath.moon(day(2026, 12, 24, 0))) == "Full moon")
    }

    @Test func weatherProUnitsAndMath() throws {
        var metric = MeasurementPrefs(temperature: .celsius, wind: .kmh, rain: .mm, pressure: .kpa, distance: .km, weight: .kg, water: .ml)
        #expect(metric.formatTemperatureDetailed(25) == "25°C")
        #expect(metric.formatWind(36) == "36 km/h")
        #expect(metric.formatPressure(1013) == "101.3 kPa")
        #expect(metric.formatWeight(70) == "70 kg")
        #expect(metric.formatWater(500) == "500 mL")

        metric.temperature = .fahrenheit
        metric.wind = .mph
        metric.rain = .inches
        metric.pressure = .inhg
        metric.weight = .lb
        metric.water = .oz
        #expect(metric.formatTemperatureDetailed(0) == "32°F")
        #expect(abs(metric.wind.convert(kmh: 100) - 62.1371) < 0.01)
        #expect(abs(metric.rain.convert(mm: 25.4) - 1.0) < 0.001)
        #expect(abs(metric.weight.convert(kg: 10) - 22.0462) < 0.01)
        #expect(abs(metric.water.convert(ml: 295.735) - 10.0) < 0.01)

        let curve = WeatherProMath.lunarCycleCurve(from: day(2026, 12, 20), days: 30)
        #expect(curve.count == 30)
        #expect(curve.allSatisfy { $0.illuminationPercent >= 0 && $0.illuminationPercent <= 100 })
        #expect(WeatherProMath.beaufort(kmh: 25).level == 4)
        #expect(WeatherProMath.uvAdvice(uv: 9).label == "Very high")
        #expect(WeatherProMath.dewComfort(celsius: 13).zone == "Comfortable")

        let rise = day(2026, 12, 30, 7)
        let set = day(2026, 12, 30, 17)
        let solar = SolarSchedule.compute(
            sunrise: rise,
            sunset: set,
            tomorrowSunrise: rise.addingTimeInterval(86_400),
            tomorrowSunset: set.addingTimeInterval(86_400 + 120)
        )
        #expect(Int(solar.daylightSeconds) == 36_000)
        #expect(solar.solarNoon == day(2026, 12, 30, 12))
        #expect(Int(solar.deltaVsTomorrowSeconds) == 120)

        let clearHour = HangoutWeather.Hour(time: rise, temperature: 18, wind: 10, rain: 0, symbol: "clearsky_day", humidity: 50, clouds: 5, fog: 0)
        let stormHour = HangoutWeather.Hour(time: rise, temperature: 2, wind: 55, rain: 4, symbol: "heavyrain_day", humidity: 90, clouds: 95, fog: 40)
        let clearRun = try #require(WeatherProMath.outdoorReadiness(for: clearHour).first { $0.id == "run" })
        let stormRun = try #require(WeatherProMath.outdoorReadiness(for: stormHour).first { $0.id == "run" })
        #expect(clearRun.score > stormRun.score)
    }

    @Test func healthProHydrationPRsAndRecovery() throws {
        var data = HealthData()
        let today = day(2026, 12, 30, 9)
        HealthMath.addWater(&data, ml: 500, on: today, calendar: toronto)
        HealthMath.addWater(&data, ml: 250, on: today, calendar: toronto)
        #expect(HealthMath.waterML(data, on: today, calendar: toronto) == 750)
        HealthMath.addWater(&data, ml: -1_000, on: today, calendar: toronto)
        #expect(HealthMath.waterML(data, on: today, calendar: toronto) == 0)

        data.foods = [
            FoodEntry(date: today, name: "Breakfast", calories: 500, protein: 35),
            FoodEntry(date: today.addingTimeInterval(-86_400), name: "Dinner", calories: 700, protein: 40)
        ]
        let sevenDays = HealthMath.sevenDayNutrition(data.foods, now: today, calendar: toronto)
        #expect(sevenDays.count == 7)
        #expect(sevenDays.last?.calories == 500)
        #expect(sevenDays.dropLast().last?.protein == 40)

        let workouts = [
            Workout(date: today, name: "Push", minutes: 50, exercises: [
                .init(name: "Bench Press", sets: 3, reps: 10, weight: 80),
                .init(name: "Overhead Shoulder Press", sets: 3, reps: 8, weight: 50)
            ])
        ]
        let groups = HealthMath.muscleGroupSummary(workouts)
        #expect(groups.contains { $0.group == "Chest" && $0.sets == 3 })
        #expect(groups.contains { $0.group == "Shoulders" && $0.sets == 3 })

        let prs = HealthMath.exercisePRs(workouts)
        let benchPR = try #require(prs.first { $0.exercise == "Bench Press" })
        #expect(abs(benchPR.estimated1RM - (80.0 * (1.0 + 10.0 / 30.0))) < 0.01)

        let ready = try #require(HealthMath.recoveryScore(sleepHours: 8.2, usualSleepHours: 7.5, rhr: 54, hrv: 68))
        let tired = try #require(HealthMath.recoveryScore(sleepHours: 4.5, usualSleepHours: 8.0, rhr: 82, hrv: 20))
        #expect(ready.score > tired.score)
        #expect(ready.label == "Ready to push")
    }

    @Test func faithProSolarQadaQuranAndFasting() throws {
        #expect(AsmaUlHusnaItem.all.count == 99)
        #expect(FaithProMath.juzStarts.count == 30)
        #expect(FaithProMath.juzNumber(surah: 1, verse: 1) == 1)
        #expect(FaithProMath.juzNumber(surah: 2, verse: 255) == 3)
        #expect(FaithProMath.juzNumber(surah: 114, verse: 1) == 30)
        #expect(FaithProMath.estimatedPage(globalVerse: 1) == 1)
        #expect(FaithProMath.estimatedPage(globalVerse: 6236) == 604)
        #expect(FaithProMath.dailyPagesForKhatmah(remainingPages: 600, targetDays: 30) == 20)

        let noonElev = FaithProMath.solarElevation(hour: 12.0, sunriseHour: 6.0, sunsetHour: 18.0)
        let midNightElev = FaithProMath.solarElevation(hour: 0.0, sunriseHour: 6.0, sunsetHour: 18.0)
        #expect(noonElev > 0.9 && midNightElev < -0.9)

        let monday = day(2026, 12, 21, 12) // Dec 21 2026 is a Monday
        #expect(FaithProMath.sunnahFastingReasons(on: monday, hijriShift: 0).contains(.monday))

        var log = PrayerLog()
        let key = PrayerLog.key(monday, calendar: toronto)
        log.fard[key] = [Prayer.fajr.rawValue: .missed]
        let suite = UserDefaults.standard
        let old = suite.dictionary(forKey: "h2_qada_backlog_v1")
        defer { suite.set(old, forKey: "h2_qada_backlog_v1") }
        QadaStore.setBacklog(.dhuhr, count: 2)
        #expect(QadaStore.totalOwed(log: log) == 3)
        #expect(QadaStore.completeOne(prayer: .fajr, log: &log))
        #expect(QadaStore.totalOwed(log: log) == 2)
        #expect(QadaStore.completeOne(prayer: .dhuhr, log: &log))
        #expect(QadaStore.totalOwed(log: log) == 1)
    }

    // MARK: Bringing data from other apps

    private func read(_ text: String) -> FoundData { DataReader.read(Data(text.utf8), now: day(2026, 12, 30, 0), calendar: toronto) }

    @Test func readsPeriodsFromOtherApps() {
        // First & last days, the way Flo lists them. A guess about the future is never history.
        let listed = read(#"{"operationalData":{"cycles":[{"period_start_date":"2026-10-02 00:00:00","period_end_date":"2026-10-06 00:00:00"},{"period_start_date":"2026-10-30","period_end_date":"2026-11-03"}],"predictions":[{"period_start_date":"2026-11-27"}]}}"#)
        #expect(listed.starts == [day(2026, 10, 2, 0), day(2026, 10, 30, 0)])
        #expect(listed.ends[day(2026, 10, 2, 0)] == day(2026, 10, 6, 0))
        // One entry for each day, the way Clue lists them.
        let marked = read(#"[{"date":"2026-10-02","type":"period","value":{"option":"heavy"}},{"date":"2026-10-03","type":"period","value":{"option":"light"}},{"date":"2026-10-05","type":"period","value":{"option":"medium"}},{"date":"2026-10-20","type":"spotting","value":{"option":"red"}},{"date":"2026-10-03","type":"pain","value":[{"option":"cramps"}]}]"#)
        let found = marked.periods(calendar: toronto)
        #expect(found.count == 1 && found.first?.start == day(2026, 10, 2, 0) && found.first?.end == day(2026, 10, 5, 0))
        #expect(marked.flow[day(2026, 10, 2, 0)] == 4 && marked.flow[day(2026, 10, 3, 0)] == 2)
        #expect(marked.signs[day(2026, 10, 3, 0)] == ["Cramps"])
        // A spreadsheet with days first.
        let sheet = read("Date;Menstruation;Symptoms\n25/10/2026;Heavy;\"Headache; cramps\"\n26/10/2026;Light;\n05/11/2026;;\n")
        #expect(sheet.flow == [day(2026, 10, 25, 0): 4, day(2026, 10, 26, 0): 2])
        #expect(sheet.signs[day(2026, 10, 25, 0)] == ["Headache", "Cramps"])
    }

    @Test func bringingTheSameFileTwiceChangesNothing() {
        var data = HealthData()
        data.periodStarts = [day(2026, 10, 3, 0)]
        data.cycleNotes = [CycleNote(day: day(2026, 10, 30, 0), flow: 1, note: "Mine")]
        let found = read(#"{"periods":[{"start":"2026-10-02","end":"2026-10-06"},{"start":"2026-10-30","end":"2026-11-03"}],"days":[{"date":"2026-10-30","flow":"heavy"},{"date":"2026-10-31","flow":"medium"}]}"#)
        let first = data.add(found, calendar: toronto)
        #expect(first.cycles == 1 && first.days == 1)
        #expect(data.periodStarts.count == 2 && data.parts.contains(.cycle))
        #expect(data.cycleNotes?.first { $0.day == day(2026, 10, 30, 0) }?.note == "Mine")
        let again = data, second = data.add(found, calendar: toronto)
        #expect(second.cycles + second.days == 0 && data == again)
    }

    @Test func readsWorkoutsFoodAndToDos() {
        let gym = read("Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps\n2026-12-01 18:00:00,Push,1h 5m,Bench,1,60,10\n2026-12-01 18:00:00,Push,1h 5m,Bench,2,70,8\n2026-12-01 18:00:00,Push,1h 5m,Dips,1,0,12\n")
        #expect(gym.sessions == [.init(day: day(2026, 12, 1, 0), name: "Push", minutes: 65, exercises: [.init(name: "Bench", sets: 2, reps: 9, weight: 70), .init(name: "Dips", sets: 1, reps: 12, weight: 0)])])
        let food = read("Date,Meal,Calories,Protein (g)\n2026-12-01,Lunch,640,32\n")
        #expect(food.foods == [.init(day: day(2026, 12, 1, 0), name: "Lunch", calories: 640, protein: 32)])
        let tasks = read("TYPE,CONTENT,PRIORITY,DATE\ntask,Call the dentist,1,2027-01-04\nsection,Home,1,\n")
        #expect(tasks.tasks == [.init(title: "Call the dentist", due: day(2027, 1, 4, 0))])
        // Bank files go to the statement reader instead.
        #expect(read("Date,Description,Amount\n2026-12-01,Coffee,-4.50\n").isEmpty)
    }

    @Test func readsAppleHealthExport() {
        let xml = #"<HealthData><Record type="HKCategoryTypeIdentifierMenstrualFlow" startDate="2026-10-02 08:00:00 -0400" value="HKCategoryValueMenstrualFlowHeavy"/><Record type="HKCategoryTypeIdentifierMenstrualFlow" startDate="2026-10-09 08:00:00 -0400" value="HKCategoryValueMenstrualFlowNone"/><Record type="HKCategoryTypeIdentifierAbdominalCramps" startDate="2026-10-02 08:00:00 -0400" value="HKCategoryValueSeverityMild"/><Workout workoutActivityType="HKWorkoutActivityTypeRunning" duration="31.5" startDate="2026-10-04 08:00:00 -0400"/></HealthData>"#
        let found = HealthExportReader.read(XMLParser(data: Data(xml.utf8)))
        #expect(found.flow.values.sorted() == [4])
        #expect(found.signs.values.first == ["Cramps"])
        #expect(found.sessions.first?.name == "Running" && found.sessions.first?.minutes == 31)
    }
}
