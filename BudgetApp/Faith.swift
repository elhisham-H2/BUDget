import CoreLocation
import SwiftUI
import UserNotifications

/// Optional sections people turn on themselves. All are off to begin with & the choice stays on this device.
enum Faith: String, CaseIterable, Identifiable {
    case christian, islamic, jewish

    var id: String { rawValue }
    var key: String { "h2_faith_\(rawValue)_v1" }
    var isOn: Bool { UserDefaults.standard.bool(forKey: key) }
    static var anyOn: Bool { allCases.contains(where: \.isOn) }

    var title: String { switch self { case .islamic: "Islamic"; case .jewish: "Jewish"; case .christian: "Christian" } }
    var icon: String { switch self { case .islamic: "moon.stars.fill"; case .jewish: "flame.fill"; case .christian: "book.closed.fill" } }

    var summary: String {
        switch self {
        case .islamic: "Zakat, halal investing, prayer times, qibla and a Hajj & Umrah plan."
        case .jewish: "Tzedakah and maaser, Shabbat times and reminders, and the holidays."
        case .christian: "Tithes and offerings, a church reminder and the holidays."
        }
    }

    var place: (title: String, search: String) {
        switch self {
        case .islamic: ("Find a mosque", "mosque")
        case .jewish: ("Find a synagogue", "synagogue")
        case .christian: ("Find a church", "church")
        }
    }
}

// MARK: - Dates

struct FaithHoliday: Identifiable, Equatable {
    var name: String
    var date: Date
    var note = ""
    var id: String { name }
}

enum FaithDates {
    /// The next time each one comes around. Jewish days begin the evening before.
    static func jewish(after now: Date, timeZone: TimeZone = .current) -> [FaithHoliday] {
        var hebrew = Calendar(identifier: .hebrew)
        hebrew.timeZone = timeZone
        let today = hebrew.startOfDay(for: now), year = hebrew.component(.year, from: now)
        // Foundation's months: Tishrei 1, Kislev 3, Adar (Adar II in a leap year) 7, Nisan 8, Sivan 10.
        return [("Rosh Hashanah", 1, 1), ("Yom Kippur", 1, 10), ("Sukkot", 1, 15), ("Hanukkah", 3, 25), ("Purim", 7, 14), ("Passover", 8, 15), ("Shavuot", 10, 6)]
            .compactMap { name, month, day in
                [year, year + 1].compactMap { hebrew.date(from: DateComponents(year: $0, month: month, day: day)) }.first { $0 >= today }
                    .map { FaithHoliday(name: name, date: $0, note: "Begins the evening before") }
            }
            .sorted { $0.date < $1.date }
    }

    /// The real days depend on the moon sighting, so they can be a day off.
    static func islamic(after now: Date, timeZone: TimeZone = .current) -> [FaithHoliday] {
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = timeZone
        let today = hijri.startOfDay(for: now), year = hijri.component(.year, from: now)
        return [("Ramadan", 9, 1), ("Eid al-Fitr", 10, 1), ("Hajj", 12, 8), ("Eid al-Adha", 12, 10)]
            .compactMap { name, month, day in
                [year, year + 1].compactMap { hijri.date(from: DateComponents(year: $0, month: month, day: day)) }.first { $0 >= today }
                    .map { FaithHoliday(name: name, date: $0, note: "Depends on the moon sighting") }
            }
            .sorted { $0.date < $1.date }
    }

    static func holidays(for faith: Faith, after now: Date, isOrthodox: Bool) -> [FaithHoliday] {
        switch faith {
        case .islamic: islamic(after: now)
        case .jewish: jewish(after: now)
        case .christian: christian(after: now, isOrthodox: isOrthodox)
        }
    }

    /// Warm words for each day. Solemn days don't get a "happy".
    static func greeting(for holiday: String) -> (title: String, body: String)? {
        switch holiday {
        case "Ramadan": ("Ramadan Mubarak 🌙", "May Allah accept your fasting and prayers, and fill this month with peace.")
        case "Eid al-Fitr": ("Eid Mubarak! 🎉", "May Allah accept from you. Enjoy the day with the people you love. The budget can wait.")
        case "Eid al-Adha": ("Eid Mubarak! 🐑", "May Allah accept your sacrifice and bless your family. The budget can wait.")
        case "Rosh Hashanah": ("Shanah tovah! 🍎🍯", "The new year begins tonight. Wishing you a good and sweet one.")
        case "Yom Kippur": ("G'mar chatimah tovah", "Yom Kippur begins tonight. Wishing you a meaningful day.")
        case "Sukkot": ("Chag sameach! 🌿", "Sukkot begins tonight. Enjoy it with good company.")
        case "Hanukkah": ("Happy Hanukkah! 🕎", "The first candle is tonight. Wishing you light and joy.")
        case "Purim": ("Chag Purim sameach! 🎭", "Purim begins tonight. Have fun, and enjoy the hamantaschen.")
        case "Passover": ("Chag Pesach sameach!", "Passover begins tonight. Wishing you a lovely seder.")
        case "Shavuot": ("Chag Shavuot sameach! 🌾", "Shavuot begins tonight. Enjoy the cheesecake.")
        case "Good Friday": ("Wishing you a blessed Good Friday", "A quiet day to reflect. The budget can wait.")
        case "Easter": ("Happy Easter! 🐣", "He is risen. Enjoy the day with the people you love.")
        case "Pentecost": ("Happy Pentecost! 🕊️", "Wishing you a joyful day.")
        case "Christmas": ("Merry Christmas! 🎄", "Wishing you peace, joy and good food. The budget can wait today.")
        default: nil
        }
    }

    static func christian(after now: Date, isOrthodox: Bool, timeZone: TimeZone = .current) -> [FaithHoliday] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: now), year = calendar.component(.year, from: now)
        func next(_ name: String, _ date: (Int) -> Date?) -> FaithHoliday? {
            [year, year + 1].compactMap(date).first { $0 >= today }.map { FaithHoliday(name: name, date: $0) }
        }
        func fromEaster(_ days: Int) -> (Int) -> Date? {
            { year in easter(year, isOrthodox: isOrthodox, calendar: calendar).flatMap { calendar.date(byAdding: .day, value: days, to: $0) } }
        }
        return [
            isOrthodox ? next("Great Lent begins", fromEaster(-48)) : next("Ash Wednesday", fromEaster(-46)),
            next("Palm Sunday", fromEaster(-7)), next("Good Friday", fromEaster(-2)), next("Easter", fromEaster(0)), next("Pentecost", fromEaster(49)),
            next("Christmas") { calendar.date(from: DateComponents(year: $0, month: 12, day: 25)) }
        ]
        .compactMap { $0 }
        .sorted { $0.date < $1.date }
    }

    static func easter(_ year: Int, isOrthodox: Bool, calendar: Calendar) -> Date? {
        if isOrthodox {
            // Worked out on the Julian calendar, then moved 13 days. Right until 2100.
            let d = (19 * (year % 19) + 15) % 30
            let e = (2 * (year % 4) + 4 * (year % 7) - d + 34) % 7
            let f = d + e + 114
            return calendar.date(from: DateComponents(year: year, month: f / 31, day: f % 31 + 1)).flatMap { calendar.date(byAdding: .day, value: 13, to: $0) }
        }
        let a = year % 19, b = year / 100, c = year % 100
        let g = (8 * b + 13) / 25
        let h = (19 * a + b - b / 4 - g + 15) % 30
        let l = (32 + 2 * (b % 4) + 2 * (c / 4) - h - c % 4) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let f = h + l - 7 * m + 114
        return calendar.date(from: DateComponents(year: year, month: f / 31, day: f % 31 + 1))
    }

    /// Candle lighting 18 minutes before sunset on Friday, & nightfall on Saturday.
    static func shabbat(after now: Date, latitude: Double, longitude: Double, calendar: Calendar = .current) -> (start: Date, end: Date)? {
        // Communities light at different times. 18 minutes & nightfall are the usual ones.
        let candles = Double(UserDefaults.standard.object(forKey: FaithReminders.candleKey) as? Int ?? 18), ending = UserDefaults.standard.object(forKey: FaithReminders.shabbatEndKey) as? Double ?? 8.5
        for offset in -1..<8 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now), calendar.component(.weekday, from: day) == 6,
                  let next = calendar.date(byAdding: .day, value: 1, to: day),
                  let sunset = PrayerMath.evening(on: day, latitude: latitude, longitude: longitude, degreesBelow: 0.833, calendar: calendar),
                  // A big number means minutes after sunset. A small one is how far down the sun is.
                  let nightfall = ending > 20 ? PrayerMath.evening(on: next, latitude: latitude, longitude: longitude, degreesBelow: 0.833, calendar: calendar)?.addingTimeInterval(ending * 60)
                    : PrayerMath.evening(on: next, latitude: latitude, longitude: longitude, degreesBelow: ending, calendar: calendar), nightfall > now else { continue }
            return (sunset.addingTimeInterval(-candles * 60), nightfall)
        }
        return nil
    }
}

// MARK: - Reminders

@MainActor
enum FaithReminders {
    static let shabbatKey = "h2_shabbat_reminder_v1"
    nonisolated static let candleKey = "h2_candle_minutes_v1"
    nonisolated static let shabbatEndKey = "h2_shabbat_end_v1"
    static let havdalahKey = "h2_havdalah_v1"
    static let serviceDayKey = "h2_service_day_v1"
    static let sundayKey = "h2_sunday_reminder_v1"
    static let sundayMinuteKey = "h2_sunday_minute_v1"
    static let greetingsKey = "h2_faith_greetings_v1"
    private static let prefix = "h2_faithday_"

    /// 9 AM on the day, or 3 PM the day before for Jewish holidays, which begin that evening.
    static func greetings(now: Date, faiths: [Faith]? = nil, calendar: Calendar = .current) -> [(title: String, body: String, date: Date)] {
        (faiths ?? Faith.allCases.filter { $0.isOn }).flatMap { faith in
            FaithDates.holidays(for: faith, after: now, isOrthodox: UserDefaults.standard.bool(forKey: "h2_orthodox_v1")).compactMap { holiday in
                guard let words = FaithDates.greeting(for: holiday.name),
                      let day = calendar.date(byAdding: .day, value: faith == .jewish ? -1 : 0, to: holiday.date),
                      let date = calendar.date(bySettingHour: faith == .jewish ? 15 : 9, minute: 0, second: 0, of: day), date > now else { return nil }
                return (words.title, words.body, date)
            }
        }
        .sorted { $0.date < $1.date }
    }

    static func refresh(language: AppLanguage, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        let defaults = UserDefaults.standard
        func add(_ id: String, _ title: String, _ body: String, _ when: DateComponents, repeats: Bool) async {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            content.userInfo = ["deepLink": "budgetapp://tool/faith"]
            try? await center.add(UNNotificationRequest(identifier: prefix + id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: repeats)))
        }
        if Faith.jewish.isOn, defaults.bool(forKey: shabbatKey), let place = PrayerReminders.place {
            var from = now
            for week in 0..<2 {
                guard let shabbat = FaithDates.shabbat(after: from, latitude: place.latitude, longitude: place.longitude) else { break }
                from = shabbat.end.addingTimeInterval(3_600)
                if defaults.bool(forKey: havdalahKey), shabbat.end > now {
                    await add("havdalah\(week)", H2L10n.t("Shabbat has ended. Shavua tov!", language: language), "", Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: shabbat.end), repeats: false)
                }
                let alert = shabbat.start.addingTimeInterval(-45 * 60)
                guard alert > now else { continue }
                await add("shabbat\(week)", "\(H2L10n.t("Candle lighting is at", language: language)) \(shabbat.start.formatted(date: .omitted, time: .shortened)) 🕯️",
                          H2L10n.t("The money can wait. Rest, and enjoy the people you love. Shabbat shalom.", language: language),
                          Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: alert), repeats: false)
            }
        }
        if defaults.object(forKey: greetingsKey) as? Bool ?? true {
            for (index, greeting) in greetings(now: now).prefix(4).enumerated() {
                await add("greeting\(index)", H2L10n.t(greeting.title, language: language), H2L10n.t(greeting.body, language: language),
                          Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: greeting.date), repeats: false)
            }
        }
        if Faith.christian.isOn, defaults.bool(forKey: sundayKey) {
            let minute = defaults.object(forKey: sundayMinuteKey) as? Int ?? 9 * 60
            await add("sunday", H2L10n.t("Time for church 🙏", language: language),
                      H2L10n.t("Time with God is worth more than money. May He bless you and the people you love.", language: language),
                      DateComponents(hour: minute / 60, minute: minute % 60, weekday: defaults.object(forKey: serviceDayKey) as? Int ?? 1), repeats: true)
        }
        for routine in FaithRoutine.all.filter({ Faith(rawValue: $0.faith)?.isOn == true }).prefix(12) {
            let prayer = routine.prayerID.flatMap { id in SavedPrayer.all.first { $0.id == id } }
            for day in routine.weekdays.isEmpty ? [0] : routine.weekdays.sorted() {
                await add("routine_\(routine.id.uuidString)_\(day)", routine.title, prayer.map { $0.meaning.isEmpty ? $0.original : $0.meaning } ?? "",
                          DateComponents(hour: routine.minute / 60, minute: routine.minute % 60, weekday: day == 0 ? nil : day), repeats: true)
            }
        }
    }
}

// MARK: - Screens

struct FaithSettingsView: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage(Faith.islamic.key) private var islamic = false
    @AppStorage(Faith.jewish.key) private var jewish = false
    @AppStorage(Faith.christian.key) private var christian = false
    @AppStorage(FaithReminders.shabbatKey) private var shabbat = false
    @AppStorage(FaithReminders.sundayKey) private var sunday = false
    @AppStorage(FaithReminders.sundayMinuteKey) private var sundayMinute = 9 * 60
    @AppStorage("h2_orthodox_v1") private var isOrthodox = false
    @AppStorage(FaithReminders.serviceDayKey) private var serviceDay = 1
    @AppStorage(FaithReminders.candleKey) private var candles = 18
    @AppStorage(FaithReminders.shabbatEndKey) private var shabbatEnd = 8.5
    @AppStorage(FaithReminders.havdalahKey) private var havdalah = false
    @AppStorage(FaithReminders.greetingsKey) private var greetings = true
    @StateObject private var locator = QiblaLocator()

    var body: some View {
        Form {
            VStack(alignment: .leading, spacing: 6) {
                Text(store.l("Want to budget with your faith? ✨")).font(.system(.title2, design: .rounded, weight: .heavy))
                Text(store.l("Giving, holidays and a little reminder of what matters more than money. Pick what fits you, or skip it. It's all optional, and only you can see it.")).font(.subheadline).foregroundStyle(.secondary)
            }
            .listRowBackground(Color.clear)
            section(.christian, $christian) {
                Toggle(store.l("Remind me to go to church"), isOn: $sunday)
                if sunday {
                    Picker(store.l("Day"), selection: $serviceDay) { ForEach(1...7, id: \.self) { Text(Calendar.current.weekdaySymbols[$0 - 1]).tag($0) } }
                    DatePicker(store.l("At"), selection: sundayTime, displayedComponents: .hourAndMinute)
                }
                Picker(store.l("Easter dates"), selection: $isOrthodox) {
                    Text(store.l("Western")).tag(false)
                    Text(store.l("Orthodox")).tag(true)
                }
            }
            section(.islamic, $islamic) {
                NavigationLink { PrayerSettingsView().environmentObject(store) } label: { Label(store.l("Prayer & Qibla"), systemImage: "location.north.line.fill") }
            }
            section(.jewish, $jewish) {
                Toggle(store.l("Remind me before Shabbat"), isOn: $shabbat)
                Toggle(store.l("Tell me when Shabbat ends"), isOn: $havdalah)
                Picker(store.l("Candle lighting"), selection: $candles) { ForEach([15, 18, 20, 22, 30, 40], id: \.self) { Text("\($0) \(store.l("minutes before sunset"))").tag($0) } }
                Picker(store.l("Shabbat ends"), selection: $shabbatEnd) {
                    Text(store.l("Three medium stars")).tag(7.08)
                    Text(store.l("Three small stars")).tag(8.5)
                    Text(store.l("50 minutes after sunset")).tag(50.0)
                    Text(store.l("72 minutes after sunset")).tag(72.0)
                }
                if shabbat, locator.isBlocked { Text(store.l("Allow location for BUDget in iPhone Settings to work out the times.")).font(.caption).foregroundStyle(H2Theme.notice) }
            }
            if christian || islamic || jewish {
                Section {
                    Toggle(store.l("Holiday greetings"), isOn: $greetings)
                } footer: {
                    Text(store.l("A kind message on your holidays, like Eid Mubarak, Happy Hanukkah or Merry Christmas."))
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
        }
        .tint(store.activeAccent.primary)
        .h2HideScrollBackground()
        .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
        .navigationTitle(store.l("Budget With Your Faith"))
        .onChange(of: greetings) { _, isOn in refresh(asking: isOn) }
        .onChange(of: isOrthodox) { refresh() }
        .h2InlineNavigationTitle()
        .onChange(of: islamic) { _, isOn in refresh(asking: isOn && greetings) }
        .onChange(of: jewish) { _, isOn in refresh(asking: isOn && greetings) }
        .onChange(of: christian) { _, isOn in refresh(asking: isOn && greetings) }
        .onChange(of: shabbat) { _, isOn in
            if isOn { locator.start(heading: false) }
            refresh(asking: isOn)
        }
        .onChange(of: sunday) { _, isOn in refresh(asking: isOn) }
        .onChange(of: sundayMinute) { refresh() }
        .onChange(of: serviceDay) { refresh() }
        .onChange(of: candles) { refresh() }
        .onChange(of: shabbatEnd) { refresh() }
        .onChange(of: havdalah) { _, isOn in if isOn { locator.start(heading: false) }; refresh(asking: isOn) }
        .onChange(of: locator.place?.latitude) { refresh() }
    }

    private func section<Content: View>(_ faith: Faith, _ isOn: Binding<Bool>, @ViewBuilder content: () -> Content) -> some View {
        Section {
            Toggle(isOn: isOn) { Label(store.l(faith.title), systemImage: faith.icon) }
            if isOn.wrappedValue { content() }
        } footer: {
            Text(store.l(faith.summary))
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private var sundayTime: Binding<Date> {
        Binding(
            get: { Calendar.current.date(bySettingHour: sundayMinute / 60, minute: sundayMinute % 60, second: 0, of: Date()) ?? Date() },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                sundayMinute = (parts.hour ?? 9) * 60 + (parts.minute ?? 0)
            }
        )
    }

    private func refresh(asking: Bool = false) {
        Task {
            if asking { _ = await NotificationAndSecurityService.requestNotificationPermission() }
            await FaithReminders.refresh(language: store.appLanguage)
            await PrayerReminders.refresh(language: store.appLanguage)
        }
    }
}

/// One page for each section that's turned on.
struct FaithView: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage("h2_orthodox_v1") private var isOrthodox = false
    @State private var faith = Faith.allCases.first(where: \.isOn) ?? .christian
    @State private var tool: PowerTool?
    @StateObject private var locator = QiblaLocator()

    var body: some View {
        ToolPage(title: "Faith") {
            let enabled = Faith.allCases.filter(\.isOn)
            if enabled.isEmpty { HalalCard { Text(store.l("Turn on a section in Settings, under Faith.")).font(.subheadline) } }
            if enabled.count > 1 {
                Picker(store.l("Faith"), selection: $faith) { ForEach(enabled) { Text(store.l($0.title)).tag($0) } }.pickerStyle(.segmented).padding(.horizontal)
            }
            if faith.isOn {
                FaithDoors(faith: faith)
                switch faith {
                case .islamic: islamic
                case .jewish: jewish
                case .christian: christian
                }
                nearby
            }
        }
        .sheet(item: $tool) { PowerToolDestination(tool: $0).h2Sheet(store) }
    }

    @ViewBuilder private var christian: some View {
        GivingGoalCard(title: "Tithes & offerings", key: "h2_tithe_percent_v1", hint: "Many people give a tenth. Choose any amount that's right for you.")
        holidays(FaithDates.christian(after: Date(), isOrthodox: isOrthodox))
        saving("Saving for a pilgrimage, a mission trip or Christmas gifts?")
    }

    @ViewBuilder private var islamic: some View {
        PrayerLogCard()
        HalalCard {
            Button { tool = .hajj } label: { HStack { Image(systemName: "airplane"); Text(store.l("Hajj & Umrah Plan")); Spacer(); Image(systemName: "chevron.forward") }.font(.headline).contentShape(.rect) }.buttonStyle(.plain)
        }
        holidays(FaithDates.islamic(after: Date()))
        ZakatCard()
        GivingCard()
        PurificationCard()
        HalalFundsCard()
        StockScreenCard()
    }

    @ViewBuilder private var jewish: some View {
        HalalCard {
            Label(store.l("Shabbat"), systemImage: "flame.fill").font(.system(.title3, design: .rounded, weight: .heavy))
            if let place = locator.place, let shabbat = FaithDates.shabbat(after: Date(), latitude: place.latitude, longitude: place.longitude) {
                time("Candle lighting", shabbat.start)
                time("Shabbat ends", shabbat.end)
                Text(store.l("Candle lighting is 18 minutes before sunset, and Shabbat ends at nightfall. Customs differ, so follow your community.")).font(.caption).foregroundStyle(.secondary)
            } else {
                Text(store.l(locator.isBlocked ? "Allow location for BUDget in iPhone Settings to work out the times." : "Finding where you are…")).font(.subheadline)
            }
        }
        .onAppear { locator.start(heading: false) }
        GivingGoalCard(title: "Tzedakah & maaser", key: "h2_maaser_percent_v1", hint: "Maaser is traditionally a tenth. Choose any amount that's right for you.")
        holidays(FaithDates.jewish(after: Date()))
        saving("Saving for Passover, a bar or bat mitzvah, or a trip to Israel?")
    }

    @ViewBuilder private var nearby: some View {
        if let url = URL(string: "https://maps.apple.com/?q=\(faith.place.search)") {
            HalalCard { Link(destination: url) { Label(store.l(faith.place.title), systemImage: "map.fill").font(.system(.title3, design: .rounded, weight: .heavy)) }.tint(store.activeAccent.inkHighlight) }
        }
    }

    private func time(_ title: String, _ date: Date) -> some View {
        HStack { Text(store.l(title)); Spacer(); Text(date.formatted(.dateTime.weekday(.wide).hour().minute().locale(store.activeAppLocale))).bold() }.font(.subheadline)
    }

    private func holidays(_ list: [FaithHoliday]) -> some View {
        HalalCard {
            Label(store.l("Coming up"), systemImage: "calendar").font(.system(.title3, design: .rounded, weight: .heavy))
            ForEach(list) { holiday in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l(holiday.name)).font(.subheadline.bold())
                        if !holiday.note.isEmpty { Text(store.l(holiday.note)).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Text(holiday.date.formatted(.dateTime.day().month(.abbreviated).year().locale(store.activeAppLocale))).font(.subheadline)
                }
            }
        }
    }

    private func saving(_ text: String) -> some View {
        HalalCard {
            Text(store.l(text)).font(.subheadline)
            Button(store.l("Save for a Date")) { tool = .dates }.buttonStyle(.bordered)
        }
    }
}

/// Giving next to a share of this year's income that the person picks.
private struct GivingGoalCard: View {
    @EnvironmentObject private var store: AppDataStore
    let title: String
    let hint: String
    @AppStorage private var percent: Double
    @State private var editing: TaxCost?

    init(title: String, key: String, hint: String) {
        self.title = title
        self.hint = hint
        _percent = AppStorage(wrappedValue: 10, key)
    }

    var body: some View {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: Date())
        let income = store.transactions.filter { $0.type == .income && calendar.component(.year, from: $0.date) == year }.reduce(0) { $0 + $1.amount }
        let gifts = store.growth.workLog.costs.filter { $0.kind == .donation && calendar.component(.year, from: $0.date) == year }.sorted { $0.date > $1.date }
        let given = gifts.reduce(0) { $0 + $1.amount }
        let goal = income * percent / 100
        HalalCard {
            CardHeader(title, systemImage: "hands.sparkles.fill") { editing = TaxCost(kind: .donation) }
            HStack {
                LabeledAmount("Given this year", given)
                LabeledAmount("My goal", goal)
            }
            if goal > 0 { ProgressView(value: min(1, given / goal)).tint(.green) }
            Stepper(value: $percent, in: 0...50, step: 1) { Pair("Share of income", "\(Int(percent))%").font(.subheadline) }
            ForEach(gifts.prefix(8)) { gift in
                Button { editing = gift } label: {
                    HStack { Text(gift.note.isEmpty ? store.l("Donation") : gift.note); Spacer(); Text(store.money(gift.amount)).bold() }.font(.subheadline).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            Text(store.l(hint)).font(.caption).foregroundStyle(.secondary)
        }
        .sheet(item: $editing) { CostEditor(cost: $0).h2Sheet(store) }
    }
}
