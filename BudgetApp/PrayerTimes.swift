import Combine
import CoreLocation
import SwiftUI
import UserNotifications
#if canImport(WidgetKit)
import WidgetKit
#endif

enum Prayer: String, CaseIterable, Identifiable, Sendable {
    case fajr, dhuhr, asr, maghrib, isha
    var id: String { rawValue }
    var title: String { switch self { case .fajr: "Fajr"; case .dhuhr: "Dhuhr"; case .asr: "Asr"; case .maghrib: "Maghrib"; case .isha: "Isha" } }
}

enum PrayerMethod: String, CaseIterable, Identifiable, Sendable {
    case northAmerica, muslimWorldLeague, egypt, ummAlQura, karachi
    var id: String { rawValue }

    var title: String {
        switch self {
        case .northAmerica: "ISNA (North America)"
        case .muslimWorldLeague: "Muslim World League"
        case .egypt: "Egypt"
        case .ummAlQura: "Umm al-Qura (Makkah)"
        case .karachi: "Karachi"
        }
    }

    /// How far the sun is below the horizon at Fajr & Isha.
    var angles: (fajr: Double, isha: Double?) {
        switch self {
        case .northAmerica: (15, 15)
        case .muslimWorldLeague: (18, 17)
        case .egypt: (19.5, 17.5)
        case .ummAlQura: (18.5, nil)
        case .karachi: (18, 18)
        }
    }
}

/// Worked out on the device from the sun's position. No internet needed.
enum PrayerMath {
    static let kaaba = CLLocationCoordinate2D(latitude: 21.4225, longitude: 39.8262)

    /// When the sun is highest, & how long after that it's a given angle below the horizon.
    private struct SunDay {
        var midnight: Date
        var noon: Double
        var declination: Double
        var phi: Double

        func hours(_ angle: Double) -> Double? {
            let cosine = (-sin(radians(angle)) - sin(declination) * sin(phi)) / (cos(declination) * cos(phi))
            return abs(cosine) <= 1 ? degrees(acos(cosine)) / 15 : nil
        }

        func at(_ hour: Double) -> Date { midnight.addingTimeInterval((hour * 60).rounded() * 60) }
    }

    /// Low-precision sun position, good to about a minute.
    private static func sun(on date: Date, latitude: Double, longitude: Double, calendar: Calendar) -> SunDay? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let day = gregorian.dateComponents([.year, .month, .day], from: date)
        gregorian.timeZone = .gmt
        guard let utcMidnight = gregorian.date(from: day) else { return nil }
        let days = utcMidnight.timeIntervalSince1970 / 86_400 + 2_440_587.5 + 0.5 - longitude / 360 - 2_451_545
        let anomaly = radians(357.529 + 0.98560028 * days)
        let meanLongitude = wrap(280.459 + 0.98564736 * days, 360)
        let sunLongitude = radians(meanLongitude + 1.915 * sin(anomaly) + 0.020 * sin(2 * anomaly))
        let tilt = radians(23.439 - 0.00000036 * days)
        let ascension = wrap(degrees(atan2(cos(tilt) * sin(sunLongitude), cos(sunLongitude))) / 15, 24)
        var equation = meanLongitude / 15 - ascension
        if equation > 12 { equation -= 24 }
        if equation < -12 { equation += 24 }
        return SunDay(midnight: utcMidnight, noon: 12 - longitude / 15 - equation, declination: asin(sin(tilt) * sin(sunLongitude)), phi: radians(latitude))
    }

    static func times(on date: Date, latitude: Double, longitude: Double, method: PrayerMethod, hanafiAsr: Bool, calendar: Calendar = .current) -> [Prayer: Date]? {
        guard let sun = sun(on: date, latitude: latitude, longitude: longitude, calendar: calendar), let sunset = sun.hours(0.833),
              let asr = sun.hours(-degrees(atan(1 / ((hanafiAsr ? 2 : 1) + tan(abs(sun.phi - sun.declination)))))) else { return nil }
        // Far north or south the sky can stay light all night. Fajr & Isha then take a share of the night.
        let night = 24 - 2 * sunset
        func twilight(_ angle: Double) -> Double { min(sun.hours(angle) ?? .infinity, sunset + night * angle / 60) }
        let isha = method.angles.isha.map(twilight) ?? sunset + 1.5
        return [.fajr: sun.at(sun.noon - twilight(method.angles.fajr)), .dhuhr: sun.at(sun.noon), .asr: sun.at(sun.noon + asr),
                .maghrib: sun.at(sun.noon + sunset), .isha: sun.at(sun.noon + isha)]
    }

    static func evening(on date: Date, latitude: Double, longitude: Double, degreesBelow: Double, calendar: Calendar = .current) -> Date? {
        guard let sun = sun(on: date, latitude: latitude, longitude: longitude, calendar: calendar), let hours = sun.hours(degreesBelow) else { return nil }
        return sun.at(sun.noon + hours)
    }

    /// Degrees clockwise from true north.
    static func qibla(latitude: Double, longitude: Double) -> Double {
        let from = radians(latitude), to = radians(kaaba.latitude), turn = radians(kaaba.longitude - longitude)
        return wrap(degrees(atan2(sin(turn), cos(from) * tan(to) - sin(from) * cos(turn))), 360)
    }

    private static func radians(_ value: Double) -> Double { value * .pi / 180 }
    private static func degrees(_ value: Double) -> Double { value * 180 / .pi }
    private static func wrap(_ value: Double, _ size: Double) -> Double { (value.truncatingRemainder(dividingBy: size) + size).truncatingRemainder(dividingBy: size) }
}

/// Off unless someone turns it on. The choices & a rounded location stay on this device.
@MainActor
enum PrayerReminders {
    static let enabledKey = "h2_prayer_v1"
    static let qiblaKey = "h2_qibla_v1"
    static let methodKey = "h2_prayer_method_v1"
    static let hanafiKey = "h2_prayer_hanafi_v1"
    static let mutedKey = "h2_prayer_muted_v1"
    private static let placeKey = "h2_prayer_place_v1"
    private static let prefix = "h2_prayer_"
    /// iOS holds 64 waiting notifications per app, so these are topped up each time BUDget opens.
    static let days = 4

    static let messages = [
        "Prayer is worth more than any amount of money. May Allah reward you and bless you with more, in sha Allah.",
        "The budget can wait. Your prayer can't. May Allah put barakah in all you have, in sha Allah.",
        "Leave the numbers for a few minutes. What's with Allah is better and lasts longer.",
        "Rizq comes from Allah. Stand before Him first, and may He give you more than you hoped for, in sha Allah."
    ]

    static var place: CLLocationCoordinate2D? {
        get { (UserDefaults.standard.array(forKey: placeKey) as? [Double]).flatMap { $0.count == 2 ? CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) : nil } }
        // About a kilometre. Close enough for prayer times, & no exact address is kept.
        set { UserDefaults.standard.set(newValue.map { [($0.latitude * 100).rounded() / 100, ($0.longitude * 100).rounded() / 100] }, forKey: placeKey) }
    }

    static var method: PrayerMethod { UserDefaults.standard.string(forKey: methodKey).flatMap(PrayerMethod.init) ?? .northAmerica }

    static func upcoming(now: Date = Date()) -> [(prayer: Prayer, date: Date)] {
        guard let place else { return [] }
        return (0..<days).flatMap { offset -> [(prayer: Prayer, date: Date)] in
            guard let day = Calendar.current.date(byAdding: .day, value: offset, to: now),
                  let times = PrayerMath.times(on: day, latitude: place.latitude, longitude: place.longitude, method: method,
                                               hanafiAsr: UserDefaults.standard.bool(forKey: hanafiKey)) else { return [] }
            return Prayer.allCases.compactMap { prayer in times[prayer].map { (prayer, $0) } }
        }
        .filter { $0.date > now }
    }

    /// Saves the times for the faith widgets, which can't work them out themselves. Clears whatever belongs to a section that's off.
    static func shareWithWidget(now: Date = Date()) {
        guard let shared = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) else { return }
        var saved: [[String: Any]] = []
        if Faith.islamic.isOn, let place {
            let hanafi = UserDefaults.standard.bool(forKey: hanafiKey)
            for offset in 0..<30 {
                guard let day = Calendar.current.date(byAdding: .day, value: offset, to: now),
                      let times = PrayerMath.times(on: day, latitude: place.latitude, longitude: place.longitude, method: method, hanafiAsr: hanafi) else { continue }
                saved += Prayer.allCases.compactMap { prayer in times[prayer].map { ["name": prayer.title, "time": $0.timeIntervalSince1970] } }
            }
        }
        let isOrthodox = UserDefaults.standard.bool(forKey: "h2_orthodox_v1")
        let holidays: [[String: Any]] = Faith.allCases.filter(\.isOn).flatMap { faith in
            FaithDates.holidays(for: faith, after: now, isOrthodox: isOrthodox).map { ["name": $0.name, "time": $0.date.timeIntervalSince1970, "faith": faith.rawValue] }
        }
        var shabbats: [[String: Any]] = []
        if Faith.jewish.isOn, let place {
            var from = now
            for _ in 0..<6 {
                guard let shabbat = FaithDates.shabbat(after: from, latitude: place.latitude, longitude: place.longitude) else { break }
                shabbats.append(["start": shabbat.start.timeIntervalSince1970, "end": shabbat.end.timeIntervalSince1970])
                from = shabbat.end.addingTimeInterval(3_600)
            }
        }
        func share(_ list: [[String: Any]], _ key: String, _ kind: String) {
            let old = shared.array(forKey: key) ?? []
            guard !(old as NSArray).isEqual(list as NSArray) else { return }
            shared.set(list, forKey: key)
            #if canImport(WidgetKit) && !os(tvOS)
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
            #endif
        }
        share(saved, BudgetSharedConstants.prayerTimesKey, "PrayerTimesWidget")
        share(holidays, BudgetSharedConstants.holidaysKey, "FaithHolidaysWidget")
        share(shabbats, BudgetSharedConstants.shabbatKey, "ShabbatWidget")
    }

    static func refresh(language: AppLanguage, now: Date = Date()) async {
        shareWithWidget(now: now)
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard Faith.islamic.isOn, UserDefaults.standard.bool(forKey: enabledKey), await center.notificationSettings().authorizationStatus == .authorized else { return }
        let muted = Set((UserDefaults.standard.string(forKey: mutedKey) ?? "").split(separator: ",").map(String.init))
        for (index, item) in upcoming(now: now).enumerated() where !muted.contains(item.prayer.rawValue) {
            let content = UNMutableNotificationContent()
            content.title = "\(H2L10n.t("Time for", language: language)) \(H2L10n.t(item.prayer.title, language: language)) 🕌"
            let day = Calendar.current.ordinality(of: .day, in: .era, for: item.date) ?? 0
            content.body = H2L10n.t(messages[(day + index) % messages.count], language: language)
            content.sound = .default
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: item.date)
            try? await center.add(UNNotificationRequest(identifier: "\(prefix)\(index)", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}

/// Asks for the location once, & reads the compass while the qibla finder is open.
@MainActor
final class QiblaLocator: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var place = PrayerReminders.place
    @Published private(set) var heading: Double?
    @Published private(set) var isBlocked = false
    /// A big number, or below zero, means the compass needs moving in a figure 8.
    @Published private(set) var accuracy = -1.0
    private let manager = CLLocationManager()
    private var wantsHeading = false

    func start(heading: Bool) {
        wantsHeading = heading
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() } else { begin() }
    }

    func stop() {
        #if os(iOS)
        manager.stopUpdatingHeading()
        #endif
    }

    private func begin() {
        switch manager.authorizationStatus {
        case .denied, .restricted: isBlocked = true
        case .notDetermined: break
        default:
            isBlocked = false
            manager.requestLocation()
            #if os(iOS)
            if wantsHeading, CLLocationManager.headingAvailable() { manager.startUpdatingHeading() }
            #endif
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { Task { @MainActor in self.begin() } }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        let (latitude, longitude) = (coordinate.latitude, coordinate.longitude)
        Task { @MainActor in
            PrayerReminders.place = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            self.place = PrayerReminders.place
        }
    }

    #if os(iOS)
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let degrees = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        let accuracy = newHeading.headingAccuracy
        Task { @MainActor in (self.heading, self.accuracy) = (degrees, accuracy) }
    }
    #endif
}

// MARK: - Screens

/// A small Kaaba, drawn here: a black cube with its gold band.
struct KaabaIcon: View {
    var size: CGFloat = 16

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.12)
            .fill(Color.black)
            .overlay(alignment: .top) { Rectangle().fill(Color(red: 0.86, green: 0.68, blue: 0.27)).frame(height: size * 0.13).padding(.top, size * 0.22) }
            .overlay(alignment: .bottomTrailing) { Rectangle().fill(Color(red: 0.86, green: 0.68, blue: 0.27)).frame(width: size * 0.2, height: size * 0.38).padding(.trailing, size * 0.16) }
            .clipShape(RoundedRectangle(cornerRadius: size * 0.12))
            .overlay(RoundedRectangle(cornerRadius: size * 0.12).stroke(Color.white.opacity(0.7), lineWidth: 1))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct QiblaFinderView: View {
    @EnvironmentObject private var store: AppDataStore
    @StateObject private var locator = QiblaLocator()

    var body: some View {
        ToolPage(title: "Qibla & Prayer Times") {
            HalalCard {
                if let place = locator.place {
                    let qibla = PrayerMath.qibla(latitude: place.latitude, longitude: place.longitude)
                    let turn = qibla - (locator.heading ?? 0)
                    let isFacing = locator.heading != nil && abs(remainder(turn, 360)) < 5
                    ZStack {
                        Circle().stroke(isFacing ? Color.green : store.activeAccent.primary.opacity(0.5), lineWidth: 6)
                        Text("N").font(.caption.bold()).foregroundStyle(.red).offset(y: -92).rotationEffect(.degrees(-(locator.heading ?? 0)))
                        VStack(spacing: 6) {
                            KaabaIcon(size: 30)
                            Image(systemName: "arrow.up").font(.system(size: 70, weight: .bold)).foregroundStyle(isFacing ? Color.green : store.activeAccent.inkHighlight)
                            Spacer()
                        }
                        .padding(.top, 34)
                        .rotationEffect(.degrees(turn))
                    }
                    .frame(width: 230, height: 230)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel("\(store.l("Qibla")) \(Int(qibla))°")
                    Text(locator.heading == nil ? "\(store.l("The qibla is")) \(Int(qibla.rounded()))° \(store.l("from north"))." : store.l(isFacing ? "You're facing the qibla" : "Turn until the arrow points up"))
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                    Text(store.l(locator.heading != nil && (locator.accuracy < 0 || locator.accuracy > 20)
                                 ? "The compass isn't sure. Move your phone in a figure 8, away from metal and magnets."
                                 : "Hold your phone flat, away from metal and magnets."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                } else {
                    Text(store.l(locator.isBlocked ? "Allow location for BUDget in iPhone Settings to find the qibla." : "Finding where you are…")).font(.subheadline)
                }
            }
            if !PrayerReminders.upcoming().isEmpty {
                HalalCard {
                    Label(store.l("Next prayers"), systemImage: "clock.fill").font(.system(.title3, design: .rounded, weight: .heavy))
                    ForEach(PrayerReminders.upcoming().prefix(5), id: \.date) { item in
                        HStack { Text(store.l(item.prayer.title)); Spacer(); Text(item.date.formatted(date: .omitted, time: .shortened)).bold() }.font(.subheadline)
                    }
                    Text(store.l("Times are calculated and can differ from your mosque by a few minutes. Follow your mosque.")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .onAppear { locator.start(heading: true) }
        .onDisappear { locator.stop() }
    }
}

struct PrayerSettingsView: View {
    @EnvironmentObject private var store: AppDataStore
    @StateObject private var locator = QiblaLocator()
    @AppStorage(PrayerReminders.enabledKey) private var isOn = false
    @AppStorage(PrayerReminders.qiblaKey) private var showsQibla = false
    @AppStorage(PrayerReminders.methodKey) private var method = PrayerMethod.northAmerica
    @AppStorage(PrayerReminders.hanafiKey) private var isHanafi = false
    @AppStorage(PrayerReminders.mutedKey) private var muted = ""
    @State private var isBlocked = false

    var body: some View {
        Form {
            Section {
                Toggle(store.l("Prayer reminders"), isOn: $isOn)
                Toggle(store.l("Qibla finder on Home"), isOn: $showsQibla)
            } footer: {
                Text(store.l(PrayerReminders.messages[0]))
            }
            .listRowBackground(H2Theme.obsidianSurface)
            if isBlocked || locator.isBlocked {
                Text(store.l(locator.isBlocked ? "Allow location for BUDget in iPhone Settings to work out prayer times." : "Notifications are off for BUDget in iPhone Settings."))
                    .font(.caption).foregroundStyle(.orange).listRowBackground(H2Theme.obsidianSurface)
            }
            if isOn {
                Section {
                    ForEach(Prayer.allCases) { prayer in
                        Toggle(isOn: sound(prayer)) {
                            let next = PrayerReminders.upcoming().first { $0.prayer == prayer }?.date
                            LabeledContent(store.l(prayer.title), value: next?.formatted(date: .omitted, time: .shortened) ?? "")
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                Section {
                    Picker(store.l("Method"), selection: $method) { ForEach(PrayerMethod.allCases) { Text(store.l($0.title)).tag($0) } }
                    Picker(store.l("Asr"), selection: $isHanafi) {
                        Text(store.l("Standard")).tag(false)
                        Text(store.l("Hanafi")).tag(true)
                    }
                } footer: {
                    Text(store.l("Times are calculated on your iPhone and can differ from your mosque by a few minutes. Open BUDget every few days to keep reminders coming, and when you travel."))
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
        }
        .tint(store.activeAccent.primary)
        .h2HideScrollBackground()
        .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
        .navigationTitle(store.l("Prayer & Qibla"))
        .h2InlineNavigationTitle()
        .onChange(of: isOn) { _, isOn in
            if isOn { locator.start(heading: false) }
            Task {
                if isOn { isBlocked = !(await NotificationAndSecurityService.requestNotificationPermission()) }
                await PrayerReminders.refresh(language: store.appLanguage)
            }
        }
        .onChange(of: showsQibla) { _, isOn in if isOn { locator.start(heading: false) } }
        .onChange(of: method) { refresh() }
        .onChange(of: isHanafi) { refresh() }
        .onChange(of: muted) { refresh() }
        .onChange(of: locator.place?.latitude) { refresh() }
    }

    private func refresh() { Task { await PrayerReminders.refresh(language: store.appLanguage) } }

    private func sound(_ prayer: Prayer) -> Binding<Bool> {
        let off = Set(muted.split(separator: ",").map(String.init))
        return Binding(get: { !off.contains(prayer.rawValue) }, set: { muted = (($0 ? off.subtracting([prayer.rawValue]) : off.union([prayer.rawValue]))).sorted().joined(separator: ",") })
    }
}

// MARK: - Hajj & Umrah

/// The next 8 Dhul Hijjah, when Hajj begins. The real day depends on the moon sighting.
enum HajjDates {
    static func next(after now: Date) -> Date? {
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = .current
        let year = hijri.component(.year, from: now)
        return [year, year + 1].compactMap { hijri.date(from: DateComponents(year: $0, month: 12, day: 8)) }.first { $0 > now }
    }
}

struct HajjPlanView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State private var isHajj = false
    @State private var people = 1
    @State private var package = ""
    @State private var flights = ""
    @State private var visa = ""
    @State private var spending = ""
    @State private var saved = ""
    @State private var date = Calendar.current.date(byAdding: .year, value: 1, to: Date()) ?? Date()
    @State private var isSaved = false

    private var perPerson: Double { [package, flights, visa, spending].reduce(0) { $0 + max(0, HalalMath.amount($1) ?? 0) } }
    private var total: Double { perPerson * Double(people) }
    private var alreadySaved: Double { max(0, HalalMath.amount(saved) ?? 0) }
    private var weekly: Double { MoneyTools.perWeek(target: total, saved: alreadySaved, by: date) }

    var body: some View {
        ToolPage(title: "Hajj & Umrah Plan") {
            HalalCard {
                HStack(spacing: 12) {
                    KaabaIcon(size: 34)
                    Text(store.l("Plan your journey, and may Allah accept it from you.")).font(.subheadline)
                }
                Picker(store.l("Journey"), selection: $isHajj) {
                    Text(store.l("Umrah")).tag(false)
                    Text(store.l("Hajj")).tag(true)
                }
                .pickerStyle(.segmented)
                Stepper(value: $people, in: 1...20) { Pair("People", "\(people)").font(.subheadline) }
                DatePicker(store.l("When"), selection: $date, in: Date()..., displayedComponents: .date).font(.subheadline)
                if isHajj, let next = HajjDates.next(after: Date()) {
                    Text("\(store.l("The next Hajj is expected to begin around")) \(next.formatted(.dateTime.day().month(.wide).year().locale(store.activeAppLocale))). \(store.l("The moon sighting decides."))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            HalalCard {
                Label(store.l("Cost for each person"), systemImage: "airplane").font(.system(.title3, design: .rounded, weight: .heavy))
                AmountRow("Package or hotel", text: $package)
                AmountRow("Flights", text: $flights)
                AmountRow("Visa & vaccines", text: $visa)
                AmountRow(isHajj ? "Food, gifts & sacrifice" : "Food & gifts", text: $spending)
                Divider()
                AmountRow("Already saved", text: $saved)
            }
            if total > 0 {
                HalalCard {
                    LabeledAmount("Total", total)
                    HStack {
                        LabeledAmount("Each week", weekly)
                        LabeledAmount("Each month", weekly * 52 / 12)
                    }
                    Button {
                        store.addSavingsGoal(SavingsGoal(name: store.l(isHajj ? "Hajj" : "Umrah"), targetAmount: total, currentAmount: alreadySaved, iconName: "moon.stars.fill", colorHex: "10B981", deadline: date))
                        isSaved = true
                    } label: { Text(store.l(isSaved ? "Added to your goals" : "Start saving")).font(.headline).frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)
                        .disabled(isSaved)
                    Text(store.l("Use prices from your travel group. Check the official booking and visa rules for your country, and keep the money somewhere that doesn't earn interest.")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .onChange(of: isHajj) { _, isHajj in
            isSaved = false
            if isHajj, let next = HajjDates.next(after: Date()) { date = next }
        }
        .onChange(of: total) { isSaved = false }
        .onChange(of: date) { isSaved = false }
    }
}
