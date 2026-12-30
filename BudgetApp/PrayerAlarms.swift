import SwiftUI
#if os(iOS)
import BackgroundTasks
#endif
#if canImport(AlarmKit) && os(iOS)
import ActivityKit
import AlarmKit
#endif

/// Real alarms that ring in silent mode & Focus. They move with the prayer times by themselves.
@MainActor
enum PrayerAlarms {
    static let key = "h2_prayer_alarms_v1"
    static let fajrAgainKey = "h2_fajr_again_v1"
    static let fajrEarlyKey = "h2_fajr_early_v1"
    private static let savedKey = "h2_prayer_alarm_ids_v1"

    static var chosen: Set<String> { Set((UserDefaults.standard.string(forKey: key) ?? "").split(separator: ",").map(String.init)) }
    static var isAvailable: Bool {
        #if canImport(AlarmKit) && os(iOS)
        true
        #else
        false
        #endif
    }

    /// The next few days of alarms, soonest first.
    static func planned(_ upcoming: [(prayer: Prayer, date: Date)], chosen: Set<String>, fajrEarly: Int, fajrAgain: Bool, now: Date) -> [(name: String, date: Date)] {
        upcoming.filter { chosen.contains($0.prayer.rawValue) }.flatMap { item -> [(name: String, date: Date)] in
            guard item.prayer == .fajr else { return [(item.prayer.title, item.date)] }
            let first = item.date.addingTimeInterval(-Double(fajrEarly) * 60)
            return [("Fajr", first)] + (fajrAgain ? [("Fajr", first.addingTimeInterval(600))] : [])
        }
        .filter { $0.date > now }
    }

    static func ask() async -> Bool {
        #if canImport(AlarmKit) && os(iOS)
        if AlarmManager.shared.authorizationState == .authorized { return true }
        return (try? await AlarmManager.shared.requestAuthorization()) == .authorized
        #else
        return false
        #endif
    }

    /// iOS wakes BUDget about once a day, so alarms & reminders keep coming when it hasn't been opened.
    nonisolated static let topUp = "com.h2.budget.prayer-times"
    static func scheduleTopUp() {
        #if os(iOS)
        guard Faith.islamic.isOn, !chosen.isEmpty || UserDefaults.standard.bool(forKey: PrayerReminders.enabledKey) else { return }
        let id = topUp
        Task.detached {
            let request = BGAppRefreshTaskRequest(identifier: id)
            request.earliestBeginDate = Date().addingTimeInterval(12 * 3_600)
            try? await BGTaskScheduler.shared.submitTaskRequest(request)
        }
        #endif
    }

    static func refresh(language: AppLanguage, now: Date = Date()) async {
        #if canImport(AlarmKit) && os(iOS)
        let defaults = UserDefaults.standard
        for id in (defaults.stringArray(forKey: savedKey) ?? []).compactMap(UUID.init) { try? AlarmManager.shared.cancel(id: id) }
        defaults.removeObject(forKey: savedKey)
        guard Faith.islamic.isOn, !chosen.isEmpty, AlarmManager.shared.authorizationState == .authorized else { return }
        var saved: [String] = []
        for item in planned(PrayerReminders.upcoming(now: now, days: 10), chosen: chosen, fajrEarly: defaults.integer(forKey: fajrEarlyKey), fajrAgain: defaults.bool(forKey: fajrAgainKey), now: now) {
            let id = UUID()
            let name = H2L10n.t(item.name, language: language)
            let alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: "\(H2L10n.t("Time for", language: language)) \(name)"))
            let attributes = AlarmAttributes<PrayerAlarmInfo>(presentation: AlarmPresentation(alert: alert), metadata: PrayerAlarmInfo(name: item.name), tintColor: .orange)
            if (try? await AlarmManager.shared.schedule(id: id, configuration: .alarm(schedule: .fixed(item.date), attributes: attributes, sound: Athan.isReady ? .named(Athan.shortName) : .default))) != nil { saved.append(id.uuidString) }
        }
        defaults.set(saved, forKey: savedKey)
        #endif
    }
}

#if canImport(AlarmKit) && os(iOS)
nonisolated struct PrayerAlarmInfo: AlarmMetadata { var name: String }
#endif

/// Which prayers were prayed. Kept on this device only.
struct PrayerLog: Codable, Equatable {
    enum Mark: String, Codable, CaseIterable {
        case onTime, together, late, missed
        var title: String { switch self { case .onTime: "On time"; case .together: "In congregation"; case .late: "Late"; case .missed: "Missed" } }
        var icon: String { switch self { case .onTime: "checkmark"; case .together: "person.3.fill"; case .late: "clock.fill"; case .missed: "arrow.uturn.backward" } }
        var tint: Color { switch self { case .onTime: .green; case .together: .mint; case .late: .orange; case .missed: .gray } }
        var counts: Bool { self != .missed }
    }
    /// "2027-01-05" to "fajr" to how it was prayed.
    var fard: [String: [String: Mark]] = [:]
    var sunnah: [String: Set<String>] = [:]
    /// Days someone isn't praying, like during a period or travel. They never break a streak.
    var paused: Set<String> = []

    /// The ones most Muslims add, by when they're prayed. Schools of law count them a little differently.
    static let extras: [(id: String, title: String)] = [
        ("fajr2", "2 before Fajr"), ("duha", "Duha"), ("dhuhr4", "4 before Dhuhr"), ("dhuhr2", "2 after Dhuhr"), ("asr4", "4 before Asr"),
        ("maghrib2", "2 after Maghrib"), ("isha2", "2 after Isha"), ("witr", "Witr"), ("tahajjud", "Tahajjud"), ("tarawih", "Tarawih")
    ]

    static func key(_ day: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
    func done(_ day: Date, calendar: Calendar = .current) -> Int { (fard[Self.key(day, calendar: calendar)] ?? [:]).values.filter(\.counts).count }

    /// Days in a row with all five. Today only counts once it's full, & paused days are skipped over.
    func streak(now: Date = Date(), calendar: Calendar = .current) -> Int {
        var count = 0, day = calendar.startOfDay(for: now), isToday = true
        for _ in 0..<3_650 {
            if done(day, calendar: calendar) == 5 { count += 1 } else if !paused.contains(Self.key(day, calendar: calendar)), !isToday { break }
            isToday = false
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }
    /// Missed ones still to make up.
    var owed: Int { fard.values.reduce(0) { $0 + $1.values.filter { $0 == .missed }.count } }

    static let storeKey = "h2_prayer_log_v1"
    static func load() -> PrayerLog { UserDefaults.standard.data(forKey: storeKey).flatMap { try? JSONDecoder().decode(PrayerLog.self, from: $0) } ?? PrayerLog() }
    func save() { if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.storeKey) } }
}

struct PrayerLogCard: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var log = PrayerLog.load()
    @State private var day = Calendar.current.startOfDay(for: Date())
    @State private var showsAll = false
    @State private var showsHeatmap = false
    @State private var showsQada = false
    private var key: String { PrayerLog.key(day) }

    var body: some View {
        let totalOwed = QadaStore.totalOwed(log: log)
        let streak = log.streak()
        HalalCard {
            HStack {
                Text(store.l("Prayer log")).h2Heading()
                Spacer()
                if streak > 1 {
                    Label("\(streak) \(store.l("days"))", systemImage: "flame.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(H2Theme.notice)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(H2Theme.notice.opacity(0.14), in: .capsule)
                }
                Button { withAnimation(.snappy) { showsHeatmap.toggle() }; H2Haptic.tap() } label: {
                    Image(systemName: showsHeatmap ? "calendar.circle.fill" : "square.grid.3x3.fill")
                        .font(.subheadline.bold())
                        .frame(width: 34, height: 34)
                        .background(showsHeatmap ? AnyShapeStyle(store.activeAccent.primary.opacity(0.25)) : AnyShapeStyle(H2Theme.primaryText.opacity(0.1)), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.l("30-day consistency"))
            }
            if showsHeatmap {
                PrayerConsistencyHeatmap(log: log, selectedDay: $day)
            } else {
                week
            }
            ForEach(Prayer.allCases) { prayer in row(prayer) }
            DisclosureGroup(isExpanded: $showsAll) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 8)], spacing: 8) {
                    ForEach(PrayerLog.extras, id: \.id) { extra in
                        let isOn = log.sunnah[key]?.contains(extra.id) ?? false
                        Button {
                            if isOn { log.sunnah[key]?.remove(extra.id) } else { log.sunnah[key, default: []].insert(extra.id); H2Haptic.success() }
                            log.save()
                        } label: {
                            Text(store.l(extra.title)).font(.system(.subheadline, design: .rounded, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                                .foregroundStyle(isOn ? .black : H2Theme.primaryText).frame(maxWidth: .infinity, minHeight: 44).background(isOn ? Color.mint : H2Theme.primaryText.opacity(0.1), in: .capsule)
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
                .padding(.top, 8)
            } label: { Text(store.l("Sunnah & extra prayers")).font(.headline) }
            .tint(H2Theme.primaryText)
            Toggle(store.l("Not praying today"), isOn: Binding(get: { log.paused.contains(key) }, set: { if $0 { log.paused.insert(key) } else { log.paused.remove(key) }; log.save(); syncWidgetProgress() })).font(.subheadline)
            Button { showsQada = true } label: {
                HStack {
                    Label(totalOwed > 0 ? "\(store.l("To make up")): \(totalOwed)" : store.l("Qada tracker"), systemImage: "arrow.uturn.backward.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(totalOwed > 0 ? .orange : .secondary)
                    Spacer()
                    Image(systemName: "chevron.forward").font(.caption2.bold()).foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Text(store.l("Only you can see this. It never leaves your device.")).font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { syncWidgetProgress() }
        .sheet(isPresented: $showsQada) {
            NavigationStack { QadaManagerSheet(log: $log) }.h2Sheet(store)
        }
    }

    private var week: some View {
        HStack(spacing: 6) {
            ForEach((0..<7).reversed(), id: \.self) { back in
                let date = Calendar.current.date(byAdding: .day, value: -back, to: Calendar.current.startOfDay(for: Date())) ?? Date()
                let done = log.done(date), isPicked = date == day
                Button { day = date } label: {
                    VStack(spacing: 6) {
                        Text(date.formatted(.dateTime.weekday(.narrow).locale(store.activeAppLocale))).font(.caption.bold()).foregroundStyle(.secondary)
                        ZStack {
                            Circle().stroke(H2Theme.primaryText.opacity(0.14), lineWidth: 5)
                            Circle().trim(from: 0, to: Double(done) / 5).stroke(Color.green, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                            Text("\(done)").font(.system(.subheadline, design: .rounded, weight: .heavy))
                        }
                        .frame(width: 34, height: 34)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(isPicked ? H2Theme.primaryText.opacity(0.1) : .clear, in: .rect(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(date.formatted(date: .complete, time: .omitted)), \(done) / 5")
            }
        }
    }

    private func row(_ prayer: Prayer) -> some View {
        let mark = log.fard[key]?[prayer.rawValue]
        let time = PrayerReminders.times(on: day)?[prayer]
        return HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(store.l(prayer.title)).font(.system(.headline, design: .rounded, weight: .heavy))
                if let time { Text(time.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            Menu {
                ForEach(PrayerLog.Mark.allCases, id: \.self) { choice in Button { set(prayer, choice) } label: { Label(store.l(choice.title), systemImage: choice.icon) } }
                if mark != nil { Button(store.l("Clear"), role: .destructive) { set(prayer, nil) } }
            } label: {
                Image(systemName: mark?.icon ?? "circle").font(.headline).foregroundStyle(mark == nil ? H2Theme.primaryText : .black)
                    .frame(width: 52, height: 44).background(mark?.tint ?? H2Theme.primaryText.opacity(0.1), in: .capsule)
            } primaryAction: { set(prayer, mark == nil ? .onTime : nil) }
            .buttonStyle(.plain)
            .accessibilityLabel("\(store.l(prayer.title)), \(store.l(mark?.title ?? "Not logged"))")
        }
    }

    private func set(_ prayer: Prayer, _ mark: PrayerLog.Mark?) {
        log.fard[key, default: [:]][prayer.rawValue] = mark
        log.save()
        syncWidgetProgress()
        if mark?.counts == true { H2Haptic.success() } else { H2Haptic.tap() }
    }

    private func syncWidgetProgress() {
        let now = Date()
        SharedBuddy.savePrayerProgress(
            done: log.done(now),
            streak: log.streak(now: now),
            hijri: PrayerTimesCard.hijri,
            day: now
        )
    }
}
