import SwiftUI
import UserNotifications

/// Check-ins from Buddy H² & birthday notes. Written on the device, with no amounts, so nothing private shows on the Lock Screen.
@MainActor
enum FriendlyReminders {
    static let checkInsKey = "h2_check_ins_v1"
    /// Minutes after midnight, separated by commas.
    static let checkInTimesKey = "h2_check_in_times_v1"
    static let birthdayKey = "h2_birthday_reminders_v1"
    static let maximumPerDay = 5
    /// After two quiet weeks they stop, until the app is opened again.
    static let days = 14
    private static let prefix = "h2_friendly_"

    struct Note: Equatable {
        var id: String
        var title: String
        var body: String
        var date: Date
        var opensBuddy = true
    }

    // MARK: Times

    /// Spread over the day, the way most people would pick them.
    static func suggestedTimes(_ count: Int) -> [Int] {
        let hours = [[19], [12, 19], [9, 14, 20], [9, 13, 17, 21], [9, 12, 15, 18, 21]]
        return hours[min(max(count, 1), maximumPerDay) - 1].map { $0 * 60 }
    }

    static func times(from saved: String) -> [Int] {
        let minutes = saved.split(separator: ",").compactMap { Int($0) }.filter { (0..<1440).contains($0) }
        return minutes.isEmpty ? suggestedTimes(1) : Array(minutes.prefix(maximumPerDay))
    }

    static func save(_ times: [Int]) -> String { times.map(String.init).joined(separator: ",") }

    // MARK: Words

    private static let daytime = [
        ("Hey %@ ☀️", "Anything on the way today I should know about?"),
        ("Quick one, %@", "Anything to log before you forget? It takes ten seconds."),
        ("Before you spend 👀", "Want to see what's safe to spend today?"),
        ("How are you doing, %@?", "Ask me anything. Even \"can I afford this?\"")
    ]

    private static let everyday = [
        ("Hey %@ 👋", "How was today? Tell me what you spent and I'll sort it out."),
        ("Quick one, %@", "Anything to log before you forget? It takes ten seconds."),
        ("%@, got a minute?", "Let's see how your week's looking. No judgement, promise."),
        ("Gas, groceries, takeout?", "Whatever it was today, I'll remember it for you."),
        ("Checking in 💜", "Big day or quiet one, I'm around if you want to talk money."),
        ("How are you doing, %@?", "Ask me anything. Even \"can I afford this?\"")
    ]

    private static let away = [
        ("We miss you, %@ 🥺", "Come talk to your Buddy H². I saved your spot."),
        ("It's been a bit, %@", "No stress. Pop in and we'll catch up together."),
        ("Still here for you 💜", "Life gets busy. Two minutes and you're back on track."),
        ("Your buddy's bored", "Come say hi, %@. I like hearing how your day went."),
        ("Hey stranger 👀", "Come back whenever you're ready. We'll start with something small.")
    ]

    /// Two days without opening BUDget turns "how was today?" into "we miss you".
    /// From then on there's one a day, however many were chosen.
    static func checkIns(name: String, times: [Int], now: Date, calendar: Calendar = .current, language: AppLanguage) -> [Note] {
        let today = calendar.startOfDay(for: now)
        let times = Array(Set(times)).sorted()
        return (0..<days).flatMap { offset -> [Note] in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { return [] }
            let number = calendar.ordinality(of: .day, in: .era, for: day) ?? offset
            return (offset < 2 ? times : Array(times.suffix(1))).enumerated().compactMap { index, minute in
                guard let date = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day), date > now else { return nil }
                let words = offset >= 2 ? away : minute < 16 * 60 ? daytime : everyday
                let (title, body) = words[(number + index) % words.count]
                return Note(id: "checkin_\(offset)_\(index)", title: text(title, name, language), body: text(body, name, language), date: date)
            }
        }
    }

    static func birthdayNotes(name: String, birthDate: Date, now: Date, calendar: Calendar = .current, language: AppLanguage) -> [Note] {
        guard let birthday = nextBirthday(birthDate, after: now, calendar: calendar) else { return [] }
        func at(_ hour: Int, daysBefore: Int) -> Date? {
            calendar.date(byAdding: .day, value: -daysBefore, to: birthday).flatMap { calendar.date(bySettingHour: hour, minute: 0, second: 0, of: $0) }
        }
        let notes: [(String, String, String, Date?, Bool)] = [
            ("month", "Your birthday's a month away 🎈", "Want to put a little aside each week? Future you will be happy about it.", at(18, daysBefore: 30), false),
            ("week", "One week to go, %@ 🎁", "Got plans? Let's make sure your birthday money's ready.", at(18, daysBefore: 7), false),
            ("day", "Happy birthday, %@! 🎂", "Today's about you. Have some cake and don't worry about the budget. 💜", at(9, daysBefore: 0), true)
        ]
        return notes.compactMap { id, title, body, date, opensBuddy in
            guard let date, date > now else { return nil }
            return Note(id: "birthday_\(id)", title: text(title, name, language), body: text(body, name, language), date: date, opensBuddy: opensBuddy)
        }
    }

    /// The start of the next birthday, today included. 29 February becomes the 28th in other years.
    static func nextBirthday(_ birthDate: Date, after now: Date, calendar: Calendar = .current) -> Date? {
        let gregorian = calendar.identifier == .gregorian ? calendar : {
            var other = Calendar(identifier: .gregorian)
            other.timeZone = calendar.timeZone
            return other
        }()
        let born = gregorian.dateComponents([.month, .day], from: birthDate)
        let today = gregorian.startOfDay(for: now)
        let year = gregorian.component(.year, from: now)
        for candidate in [year, year + 1] {
            guard let month = born.month, var day = born.day,
                  let first = gregorian.date(from: DateComponents(year: candidate, month: month, day: 1)),
                  let length = gregorian.range(of: .day, in: .month, for: first)?.count else { return nil }
            day = min(day, length)
            if let date = gregorian.date(from: DateComponents(year: candidate, month: month, day: day)), date >= today { return date }
        }
        return nil
    }

    static func daysUntilBirthday(_ birthDate: Date, now: Date = Date(), calendar: Calendar = .current) -> Int? {
        nextBirthday(birthDate, after: now, calendar: calendar)
            .flatMap { calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: $0).day }
    }

    private static func text(_ key: String, _ name: String, _ language: AppLanguage) -> String {
        let friend = name.isEmpty ? H2L10n.t("friend", language: language) : name
        return H2L10n.t(key, language: language).replacingOccurrences(of: "%@", with: friend)
    }

    // MARK: Scheduling

    /// Called whenever the app opens, so check-ins always count from the last visit.
    static func refresh(for store: AppDataStore, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard store.isSignedIn, let profile = store.activeProfile,
              await center.notificationSettings().authorizationStatus == .authorized else { return }

        let defaults = UserDefaults.standard
        let name = profile.displayName.split(separator: " ").first.map(String.init) ?? ""
        var notes: [Note] = []
        if defaults.bool(forKey: checkInsKey) {
            notes += checkIns(name: name, times: times(from: defaults.string(forKey: checkInTimesKey) ?? ""), now: now, language: store.appLanguage)
        }
        if defaults.object(forKey: birthdayKey) as? Bool ?? true, let birthDate = ContactDetails.load(for: profile.id).birthDate {
            let birthday = birthdayNotes(name: name, birthDate: birthDate, now: now, language: store.appLanguage)
            // One message on the birthday itself is enough.
            if let day = birthday.first(where: { $0.id == "birthday_day" })?.date {
                notes.removeAll { Calendar.current.isDate($0.date, inSameDayAs: day) }
            }
            notes += birthday
        }
        for note in notes {
            let content = UNMutableNotificationContent()
            content.title = note.title
            content.body = note.body
            content.sound = .default
            content.userInfo = note.opensBuddy
                ? ["opensBuddy": true, "deepLink": "budgetapp://ai-coach"]
                : ["deepLink": "budgetapp://tab/dashboard"]
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: note.date)
            try? await center.add(UNNotificationRequest(
                identifier: prefix + note.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
            ))
        }
    }
}

/// The switches in Settings.
struct FriendlyRemindersSettings: View {
    @EnvironmentObject var store: AppDataStore
    @AppStorage(FriendlyReminders.checkInsKey) private var checkIns = false
    @AppStorage(FriendlyReminders.checkInTimesKey) private var savedTimes = ""
    @AppStorage(FriendlyReminders.birthdayKey) private var birthday = true
    @State private var isBlocked = false

    var body: some View {
        Toggle(isOn: $checkIns) {
            Label(store.l("Check-ins from Buddy H²"), systemImage: "bubble.left.and.text.bubble.right.fill")
        }
        .tint(store.activeAccent.primary)
        .onChange(of: checkIns) { _, isOn in update(asking: isOn) }
        if checkIns {
            Stepper(value: count, in: 1...FriendlyReminders.maximumPerDay) {
                Text("\(store.l("Times a day:")) \(times.count)")
            }
            ForEach(times.indices, id: \.self) { index in
                DatePicker(times.count == 1 ? store.l("Time") : "\(store.l("Check-in")) \(index + 1)", selection: time(index), displayedComponents: .hourAndMinute)
            }
        }
        Toggle(isOn: $birthday) {
            Label(store.l("Birthday wishes & saving reminders"), systemImage: "birthday.cake.fill")
        }
        .tint(store.activeAccent.primary)
        .onChange(of: birthday) { _, isOn in update(asking: isOn) }
        if isBlocked {
            Text(store.l("Notifications are off for BUDget in iPhone Settings."))
                .font(.caption)
                .foregroundStyle(H2Theme.notice)
        }
    }

    private var times: [Int] { FriendlyReminders.times(from: savedTimes) }

    /// Changing the number spreads the times over the day again.
    private var count: Binding<Int> {
        Binding(
            get: { times.count },
            set: { number in
                savedTimes = FriendlyReminders.save(FriendlyReminders.suggestedTimes(number))
                update(asking: false)
            }
        )
    }

    private func time(_ index: Int) -> Binding<Date> {
        Binding(
            get: {
                let minute = times.indices.contains(index) ? times[index] : 0
                return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                var changed = times
                guard changed.indices.contains(index) else { return }
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                changed[index] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                savedTimes = FriendlyReminders.save(changed)
                update(asking: false)
            }
        )
    }

    private func update(asking: Bool) {
        Task {
            if asking { isBlocked = !(await NotificationAndSecurityService.requestNotificationPermission()) }
            await FriendlyReminders.refresh(for: store)
        }
    }
}

/// On Home for the month before a birthday, & on the day.
struct BirthdayCard: View {
    @EnvironmentObject var store: AppDataStore
    let days: Int
    var openSavings: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(days == 0 ? "🎂" : "🎈").font(.largeTitle)
            VStack(alignment: .leading, spacing: 3) {
                Text(store.l(days == 0 ? "Happy birthday!" : "Your birthday's coming up"))
                    .h2Heading()
                Text(days == 0 ? store.l("Have a great day. The budget can wait.") : "\(store.l("Days to go:")) \(days)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if days > 0 {
                Button(store.l("Save for it"), action: openSavings)
                    .font(.caption.bold())
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
        .padding(.horizontal)
    }
}
