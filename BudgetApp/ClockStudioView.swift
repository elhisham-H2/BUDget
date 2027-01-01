import SwiftUI
import Combine
import WidgetKit
import UserNotifications
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif
#if canImport(AudioToolbox)
import AudioToolbox
#endif

// MARK: - Clock Models (Shared bridge lives in BudgetSharedBridge.swift)

nonisolated struct WorldClockCity: Identifiable, Codable, Hashable, Sendable {
    var id: String { timeZoneIdentifier }
    var cityName: String
    var countryLabel: String
    var timeZoneIdentifier: String

    static let catalog: [WorldClockCity] = [
        WorldClockCity(cityName: "Toronto", countryLabel: "Canada", timeZoneIdentifier: "America/Toronto"),
        WorldClockCity(cityName: "Vancouver", countryLabel: "Canada", timeZoneIdentifier: "America/Vancouver"),
        WorldClockCity(cityName: "New York", countryLabel: "USA", timeZoneIdentifier: "America/New_York"),
        WorldClockCity(cityName: "Los Angeles", countryLabel: "USA", timeZoneIdentifier: "America/Los_Angeles"),
        WorldClockCity(cityName: "Chicago", countryLabel: "USA", timeZoneIdentifier: "America/Chicago"),
        WorldClockCity(cityName: "London", countryLabel: "UK", timeZoneIdentifier: "Europe/London"),
        WorldClockCity(cityName: "Paris", countryLabel: "France", timeZoneIdentifier: "Europe/Paris"),
        WorldClockCity(cityName: "Zurich", countryLabel: "Switzerland", timeZoneIdentifier: "Europe/Zurich"),
        WorldClockCity(cityName: "Istanbul", countryLabel: "Turkey", timeZoneIdentifier: "Europe/Istanbul"),
        WorldClockCity(cityName: "Cairo", countryLabel: "Egypt", timeZoneIdentifier: "Africa/Cairo"),
        WorldClockCity(cityName: "Riyadh", countryLabel: "Saudi Arabia", timeZoneIdentifier: "Asia/Riyadh"),
        WorldClockCity(cityName: "Makkah", countryLabel: "Saudi Arabia", timeZoneIdentifier: "Asia/Riyadh"),
        WorldClockCity(cityName: "Dubai", countryLabel: "UAE", timeZoneIdentifier: "Asia/Dubai"),
        WorldClockCity(cityName: "Muscat", countryLabel: "Oman", timeZoneIdentifier: "Asia/Muscat"),
        WorldClockCity(cityName: "Doha", countryLabel: "Qatar", timeZoneIdentifier: "Asia/Qatar"),
        WorldClockCity(cityName: "Kuwait", countryLabel: "Kuwait", timeZoneIdentifier: "Asia/Kuwait"),
        WorldClockCity(cityName: "Karachi", countryLabel: "Pakistan", timeZoneIdentifier: "Asia/Karachi"),
        WorldClockCity(cityName: "Mumbai", countryLabel: "India", timeZoneIdentifier: "Asia/Kolkata"),
        WorldClockCity(cityName: "Singapore", countryLabel: "Singapore", timeZoneIdentifier: "Asia/Singapore"),
        WorldClockCity(cityName: "Tokyo", countryLabel: "Japan", timeZoneIdentifier: "Asia/Tokyo"),
        WorldClockCity(cityName: "Seoul", countryLabel: "South Korea", timeZoneIdentifier: "Asia/Seoul"),
        WorldClockCity(cityName: "Sydney", countryLabel: "Australia", timeZoneIdentifier: "Australia/Sydney"),
        WorldClockCity(cityName: "Auckland", countryLabel: "New Zealand", timeZoneIdentifier: "Pacific/Auckland"),
        WorldClockCity(cityName: "São Paulo", countryLabel: "Brazil", timeZoneIdentifier: "America/Sao_Paulo")
    ]
}

nonisolated enum ClockAlarmChime: String, Codable, CaseIterable, Identifiable, Sendable {
    case aurora = "Aurora Chime"
    case radar = "Classic Pulse"
    case gentleHarp = "Gentle Harp"
    case fajrBell = "Dawn Bell"
    case crispPing = "Crisp Ping"

    var id: String { rawValue }

    var systemSoundID: UInt32 {
        switch self {
        case .aurora: return 1025
        case .radar: return 1005
        case .gentleHarp: return 1013
        case .fajrBell: return 1022
        case .crispPing: return 1057
        }
    }
}

nonisolated struct ClockAlarm: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var label: String = "Alarm"
    var hour: Int = 7
    var minute: Int = 0
    var weekdays: Set<Int> = [] // 1 = Sun ... 7 = Sat; empty = one-shot
    var isEnabled: Bool = true
    var snoozeEnabled: Bool = true
    var snoozeMinutes: Int = 9
    var fadeInEnabled: Bool = true
    var chime: ClockAlarmChime = .aurora

    var formattedTime: String {
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        let date = Calendar.current.date(from: comps) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    var repeatSummary: String {
        if weekdays.isEmpty { return "Once" }
        if weekdays.count == 7 { return "Every Day" }
        if weekdays == [2, 3, 4, 5, 6] { return "Weekdays" }
        if weekdays == [1, 7] { return "Weekends" }
        let names = [(1, "Sun"), (2, "Mon"), (3, "Tue"), (4, "Wed"), (5, "Thu"), (6, "Fri"), (7, "Sat")]
        return names.filter { weekdays.contains($0.0) }.map(\.1).joined(separator: " ")
    }

    func nextFireDate(after now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard isEnabled else { return nil }
        if weekdays.isEmpty {
            let today = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
            if today > now { return today }
            return calendar.date(byAdding: .day, value: 1, to: today)
        }
        var candidates: [Date] = []
        for wd in weekdays {
            var comps = DateComponents()
            comps.weekday = wd
            comps.hour = hour
            comps.minute = minute
            comps.second = 0
            if let next = calendar.nextDate(after: now, matching: comps, matchingPolicy: .nextTimePreservingSmallerComponents) {
                candidates.append(next)
            }
        }
        return candidates.min()
    }
}

nonisolated struct ClockTimerItem: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var label: String
    var totalDuration: TimeInterval
    var remainingWhenPaused: TimeInterval
    var endDate: Date?
    var isRunning: Bool = false

    func remaining(at now: Date = Date()) -> TimeInterval {
        if isRunning, let endDate {
            return max(0, endDate.timeIntervalSince(now))
        }
        return max(0, remainingWhenPaused)
    }

    func progress(at now: Date = Date()) -> Double {
        guard totalDuration > 0 else { return 0 }
        return min(1, max(0, remaining(at: now) / totalDuration))
    }

    static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(ceil(seconds)))
        let hrs = total / 3600
        let mins = (total % 3600) / 60
        let secs = total % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }
}

nonisolated struct StopwatchLap: Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var lapNumber: Int
    var splitDuration: TimeInterval
    var cumulativeDuration: TimeInterval
}

// MARK: - Clock Engine Store

@MainActor
final class ClockStudioStore: ObservableObject {
    static let shared = ClockStudioStore()

    private let citiesKey = "h2_clock_cities_v1"
    private let alarmsKey = "h2_clock_alarms_v1"
    private let timersKey = "h2_clock_timers_v1"

    @Published var worldCities: [WorldClockCity] = [
        WorldClockCity(cityName: "Toronto", countryLabel: "Canada", timeZoneIdentifier: "America/Toronto"),
        WorldClockCity(cityName: "London", countryLabel: "UK", timeZoneIdentifier: "Europe/London"),
        WorldClockCity(cityName: "Dubai", countryLabel: "UAE", timeZoneIdentifier: "Asia/Dubai"),
        WorldClockCity(cityName: "Tokyo", countryLabel: "Japan", timeZoneIdentifier: "Asia/Tokyo")
    ] {
        didSet { saveCities(); syncWidget() }
    }

    @Published var alarms: [ClockAlarm] = [
        ClockAlarm(label: "Morning Routine", hour: 6, minute: 30, weekdays: [2, 3, 4, 5, 6], isEnabled: false),
        ClockAlarm(label: "Budget Check-in", hour: 20, minute: 0, weekdays: [1], isEnabled: false)
    ] {
        didSet { saveAlarms(); syncNotificationsAndWidget() }
    }

    @Published var timers: [ClockTimerItem] = [] {
        didSet { saveTimers(); syncTimerNotificationsAndWidget() }
    }

    // Stopwatch runtime state
    @Published var stopwatchRunning = false
    @Published var stopwatchStartDate: Date?
    @Published var stopwatchAccumulated: TimeInterval = 0
    @Published var stopwatchLaps: [StopwatchLap] = []

    private init() {
        load()
        syncPendingWidgetActions()
        syncWidget()
    }

    func syncPendingWidgetActions() {
        guard let pending = ClockSharedBridge.drainPendingTimerFromWidget() else { return }
        if !timers.contains(where: { $0.id == pending.id }) {
            timers.insert(ClockTimerItem(
                id: pending.id,
                label: pending.label,
                totalDuration: pending.durationSeconds,
                remainingWhenPaused: pending.remainingWhenPaused,
                endDate: pending.endDate,
                isRunning: pending.isRunning
            ), at: 0)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: citiesKey),
           let decoded = try? JSONDecoder().decode([WorldClockCity].self, from: data), !decoded.isEmpty {
            worldCities = decoded
        }
        if let data = UserDefaults.standard.data(forKey: alarmsKey),
           let decoded = try? JSONDecoder().decode([ClockAlarm].self, from: data) {
            alarms = decoded
        }
        if let data = UserDefaults.standard.data(forKey: timersKey),
           let decoded = try? JSONDecoder().decode([ClockTimerItem].self, from: data) {
            timers = decoded
        }
    }

    private func saveCities() {
        if let data = try? JSONEncoder().encode(worldCities) {
            UserDefaults.standard.set(data, forKey: citiesKey)
        }
    }

    private func saveAlarms() {
        if let data = try? JSONEncoder().encode(alarms) {
            UserDefaults.standard.set(data, forKey: alarmsKey)
        }
    }

    private func saveTimers() {
        if let data = try? JSONEncoder().encode(timers) {
            UserDefaults.standard.set(data, forKey: timersKey)
        }
    }

    func addCity(_ city: WorldClockCity) {
        if !worldCities.contains(where: { $0.timeZoneIdentifier == city.timeZoneIdentifier && $0.cityName == city.cityName }) {
            worldCities.append(city)
        }
    }

    func removeCity(_ city: WorldClockCity) {
        worldCities.removeAll { $0.id == city.id }
    }

    func upsertAlarm(_ alarm: ClockAlarm) {
        if let idx = alarms.firstIndex(where: { $0.id == alarm.id }) {
            alarms[idx] = alarm
        } else {
            alarms.append(alarm)
        }
        alarms.sort { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
    }

    func deleteAlarm(id: UUID) {
        alarms.removeAll { $0.id == id }
    }

    func startNewTimer(label: String, seconds: TimeInterval) {
        let clamped = max(1, seconds)
        let now = Date()
        let item = ClockTimerItem(
            label: label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Timer" : label,
            totalDuration: clamped,
            remainingWhenPaused: clamped,
            endDate: now.addingTimeInterval(clamped),
            isRunning: true
        )
        timers.insert(item, at: 0)
    }

    func toggleTimer(id: UUID) {
        guard let idx = timers.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        if timers[idx].isRunning {
            timers[idx].remainingWhenPaused = timers[idx].remaining(at: now)
            timers[idx].endDate = nil
            timers[idx].isRunning = false
        } else {
            let rem = timers[idx].remainingWhenPaused > 0 ? timers[idx].remainingWhenPaused : timers[idx].totalDuration
            timers[idx].remainingWhenPaused = rem
            timers[idx].endDate = now.addingTimeInterval(rem)
            timers[idx].isRunning = true
        }
    }

    func addOneMinuteToTimer(id: UUID) {
        guard let idx = timers.firstIndex(where: { $0.id == id }) else { return }
        timers[idx].totalDuration += 60
        if timers[idx].isRunning, let end = timers[idx].endDate {
            let base = max(Date(), end)
            timers[idx].endDate = base.addingTimeInterval(60)
        } else {
            timers[idx].remainingWhenPaused += 60
        }
    }

    func resetTimer(id: UUID) {
        guard let idx = timers.firstIndex(where: { $0.id == id }) else { return }
        timers[idx].isRunning = false
        timers[idx].endDate = nil
        timers[idx].remainingWhenPaused = timers[idx].totalDuration
    }

    func removeTimer(id: UUID) {
        timers.removeAll { $0.id == id }
    }

    // Stopwatch Actions
    func stopwatchElapsed(at now: Date = Date()) -> TimeInterval {
        if stopwatchRunning, let start = stopwatchStartDate {
            return stopwatchAccumulated + max(0, now.timeIntervalSince(start))
        }
        return stopwatchAccumulated
    }

    func toggleStopwatch() {
        let now = Date()
        if stopwatchRunning {
            stopwatchAccumulated = stopwatchElapsed(at: now)
            stopwatchStartDate = nil
            stopwatchRunning = false
        } else {
            stopwatchStartDate = now
            stopwatchRunning = true
        }
    }

    func resetStopwatch() {
        stopwatchRunning = false
        stopwatchStartDate = nil
        stopwatchAccumulated = 0
        stopwatchLaps = []
    }

    func recordLap() {
        let total = stopwatchElapsed()
        let prevTotal = stopwatchLaps.first?.cumulativeDuration ?? 0
        let split = max(0, total - prevTotal)
        let lap = StopwatchLap(lapNumber: stopwatchLaps.count + 1, splitDuration: split, cumulativeDuration: total)
        stopwatchLaps.insert(lap, at: 0)
    }

    func nextEnabledAlarm(now: Date = Date()) -> (alarm: ClockAlarm, date: Date)? {
        let pairs = alarms.compactMap { alarm -> (ClockAlarm, Date)? in
            guard let date = alarm.nextFireDate(after: now) else { return nil }
            return (alarm, date)
        }
        return pairs.min { $0.1 < $1.1 }
    }

    private func syncWidget() {
        let next = nextEnabledAlarm()
        let activeTimer = timers.first(where: \.isRunning) ?? timers.first
        let snapshot = WidgetClockSnapshot(
            cities: worldCities.map { WidgetClockCityPayload(name: $0.cityName, identifier: $0.timeZoneIdentifier) },
            nextAlarmTitle: next?.alarm.label,
            nextAlarmHour: next?.alarm.hour,
            nextAlarmMinute: next?.alarm.minute,
            nextAlarmDate: next?.date,
            activeTimer: activeTimer.map {
                WidgetClockTimerPayload(
                    id: $0.id,
                    label: $0.label,
                    durationSeconds: $0.totalDuration,
                    endDate: $0.endDate,
                    remainingWhenPaused: $0.remainingWhenPaused,
                    isRunning: $0.isRunning
                )
            },
            updatedAt: Date()
        )
        ClockSharedBridge.save(snapshot)
        NotificationCenter.default.post(name: .h2SharedTelemetryChanged, object: nil)
        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    private func syncNotificationsAndWidget() {
        syncWidget()
        let currentAlarms = alarms
        Task {
            let center = UNUserNotificationCenter.current()
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
            let pending = await center.pendingNotificationRequests()
            let alarmIDs = pending.map(\.identifier).filter { $0.hasPrefix("h2-clock-alarm-") }
            center.removePendingNotificationRequests(withIdentifiers: alarmIDs)

            for alarm in currentAlarms where alarm.isEnabled {
                let content = UNMutableNotificationContent()
                content.title = alarm.label.isEmpty ? "BUDget Alarm" : alarm.label
                content.body = "\(alarm.formattedTime) · \(alarm.repeatSummary)"
                content.sound = .default
                content.userInfo = ["deepLink": "budgetapp://tool/clock"]

                if alarm.weekdays.isEmpty {
                    var comps = Calendar.current.dateComponents([.year, .month, .day], from: alarm.nextFireDate() ?? Date())
                    comps.hour = alarm.hour
                    comps.minute = alarm.minute
                    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    let req = UNNotificationRequest(identifier: "h2-clock-alarm-\(alarm.id.uuidString)", content: content, trigger: trigger)
                    try? await center.add(req)
                } else {
                    for wd in alarm.weekdays {
                        var comps = DateComponents()
                        comps.weekday = wd
                        comps.hour = alarm.hour
                        comps.minute = alarm.minute
                        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                        let req = UNNotificationRequest(identifier: "h2-clock-alarm-\(alarm.id.uuidString)-\(wd)", content: content, trigger: trigger)
                        try? await center.add(req)
                    }
                }
            }
        }
    }

    private func syncTimerNotificationsAndWidget() {
        syncWidget()
        syncLiveActivity()
        let currentTimers = timers
        Task {
            let center = UNUserNotificationCenter.current()
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
            let pending = await center.pendingNotificationRequests()
            let timerIDs = pending.map(\.identifier).filter { $0.hasPrefix("h2-clock-timer-") }
            center.removePendingNotificationRequests(withIdentifiers: timerIDs)

            let now = Date()
            for timer in currentTimers where timer.isRunning {
                let rem = timer.remaining(at: now)
                guard rem >= 1 else { continue }
                let content = UNMutableNotificationContent()
                content.title = "\(timer.label) Finished"
                content.body = "Your \(ClockTimerItem.formatDuration(timer.totalDuration)) BUDget timer is done."
                content.sound = .default
                content.userInfo = ["deepLink": "budgetapp://tool/clock"]
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: rem, repeats: false)
                let req = UNNotificationRequest(identifier: "h2-clock-timer-\(timer.id.uuidString)", content: content, trigger: trigger)
                try? await center.add(req)
            }
        }
    }

    func syncLiveActivity() {
        #if canImport(ActivityKit) && os(iOS)
        let activeTimer = timers.first(where: \.isRunning) ?? timers.first(where: { $0.remaining() > 0 })
        let accents = BudgetSharedBridge.accentHexes()
        Task {
            guard let timer = activeTimer, timer.remaining() > 0 || timer.isRunning else {
                for activity in Activity<ClockTimerAttributes>.activities {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
                return
            }

            let state = ClockTimerAttributes.ContentState(
                label: timer.label,
                totalDuration: timer.totalDuration,
                endDate: timer.endDate ?? Date().addingTimeInterval(timer.remainingWhenPaused),
                remainingWhenPaused: timer.remainingWhenPaused,
                isRunning: timer.isRunning,
                accentHex: accents.fill,
                accentGlowHex: accents.glow,
                updatedAt: Date()
            )
            let content = ActivityContent(state: state, staleDate: timer.isRunning ? timer.endDate : nil)

            if let existing = Activity<ClockTimerAttributes>.activities.first(where: { $0.attributes.timerId == timer.id.uuidString }) {
                await existing.update(content)
            } else {
                for stale in Activity<ClockTimerAttributes>.activities {
                    await stale.end(nil, dismissalPolicy: .immediate)
                }
                guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
                let attributes = ClockTimerAttributes(timerId: timer.id.uuidString)
                _ = try? Activity<ClockTimerAttributes>.request(attributes: attributes, content: content, pushType: nil)
            }
        }
        #endif
    }

    static func previewChime(_ chime: ClockAlarmChime) {
        #if canImport(AudioToolbox) && os(iOS)
        AudioServicesPlaySystemSound(chime.systemSoundID)
        #endif
    }
}

// MARK: - Clock Studio View

struct ClockStudioView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var clock = ClockStudioStore.shared

    enum ClockTab: String, CaseIterable, Identifiable {
        case world = "World"
        case alarms = "Alarms"
        case stopwatch = "Stopwatch"
        case timers = "Timers"
        var id: String { rawValue }
    }

    @State private var tab: ClockTab = .world
    @State private var showAnalogDials = true
    @State private var showingCityPicker = false
    @State private var editingAlarm: ClockAlarm?
    @State private var customHours = 0
    @State private var customMinutes = 5
    @State private var customSeconds = 0
    @State private var customTimerLabel = "Focus"
    @State private var showingStandByClock = false

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                VStack(spacing: 12) {
                    Picker(store.l("Clock Mode"), selection: $tab) {
                        ForEach(ClockTab.allCases) { item in
                            Text(store.l(item.rawValue)).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)

                    switch tab {
                    case .world:
                        worldClockView
                    case .alarms:
                        alarmsView
                    case .stopwatch:
                        stopwatchView
                    case .timers:
                        timersView
                    }
                }
                .padding(.top, 6)
            }
            .navigationTitle(store.l("Clock & Timers"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { AskBuddyButton() }
                ToolbarItem(placement: .primaryAction) {
                    HStack(spacing: 10) {
                        Button {
                            showingStandByClock = true
                            H2Haptic.tap()
                        } label: {
                            Image(systemName: "bed.double.fill")
                        }
                        .accessibilityLabel(store.l("StandBy Clock"))

                        if tab == .world {
                            Button { showingCityPicker = true } label: {
                                Image(systemName: "plus.circle.fill")
                            }
                        } else if tab == .alarms {
                            Button { editingAlarm = ClockAlarm() } label: {
                                Image(systemName: "plus.circle.fill")
                            }
                        }
                        Button(store.l("Done")) { dismiss() }
                    }
                }
            }
            .sheet(isPresented: $showingCityPicker) {
                WorldCityPickerSheet { city in
                    clock.addCity(city)
                }
                .environmentObject(store)
            }
            .sheet(item: $editingAlarm) { alarm in
                ClockAlarmEditorSheet(alarm: alarm) { saved in
                    clock.upsertAlarm(saved)
                }
                .environmentObject(store)
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $showingStandByClock) {
                StandByClockView()
                    .environmentObject(store)
            }
            #else
            .sheet(isPresented: $showingStandByClock) {
                StandByClockView()
                    .environmentObject(store)
            }
            #endif
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    // MARK: - World Clock Tab

    private var worldClockView: some View {
        ScrollView {
            VStack(spacing: 14) {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    VStack(spacing: 14) {
                        // Local hero clock
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                Label(store.l("Local Time"), systemImage: "clock.fill")
                                    .font(.caption.bold())
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                HStack(spacing: 6) {
                                    Text(store.l("Dial"))
                                        .font(.caption2.bold())
                                        .foregroundStyle(.secondary)
                                    Toggle("", isOn: Binding(
                                        get: { showAnalogDials },
                                        set: { val in
                                            withAnimation(reducesMotion ? nil : .spring(response: 0.35, dampingFraction: 0.78)) {
                                                showAnalogDials = val
                                            }
                                            H2Haptic.tap()
                                        }
                                    ))
                                    .labelsHidden()
                                    .controlSize(.small)
                                    .tint(store.activeAccent.primary)
                                    .accessibilityLabel("Toggle Analog Dials")
                                }
                            }

                            HStack(spacing: 14) {
                                if showAnalogDials {
                                    AnalogClockCanvas(date: ctx.date, timeZone: .current, accent: store.activeAccent.inkHighlight, showSecondHand: true)
                                        .frame(width: 82, height: 82)
                                        .transition(.scale(scale: 0.72).combined(with: .opacity))
                                        .onTapGesture {
                                            withAnimation(reducesMotion ? nil : .spring(response: 0.35, dampingFraction: 0.78)) {
                                                showAnalogDials.toggle()
                                            }
                                            H2Haptic.tap()
                                        }
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    let localTimeString = ctx.date.formatted(date: .omitted, time: .standard)
                                    ViewThatFits(in: .horizontal) {
                                        Text(localTimeString)
                                            .font(.system(size: 32, weight: .heavy, design: .rounded))
                                            .monospacedDigit()
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                        Text(localTimeString)
                                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                                            .monospacedDigit()
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                        Text(localTimeString)
                                            .font(.system(size: 21, weight: .heavy, design: .rounded))
                                            .monospacedDigit()
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                        Text(localTimeString)
                                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                                            .monospacedDigit()
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.7)
                                    }
                                    Text(ctx.date.formatted(date: .complete, time: .omitted))
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .minimumScaleFactor(0.7)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(16)
                        .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent)

                        // World Cities
                        ForEach(clock.worldCities) { city in
                            let tz = TimeZone(identifier: city.timeZoneIdentifier) ?? .current
                            let diffHours = Double(tz.secondsFromGMT(for: ctx.date) - TimeZone.current.secondsFromGMT(for: ctx.date)) / 3600.0
                            let diffLabel: String = {
                                if abs(diffHours) < 0.01 { return "Same Time" }
                                let sign = diffHours > 0 ? "+" : ""
                                return diffHours.rounded() == diffHours ? "\(sign)\(Int(diffHours))h" : String(format: "%@%.1fh", sign, diffHours)
                            }()

                            HStack(spacing: 14) {
                                if showAnalogDials {
                                    AnalogClockCanvas(date: ctx.date, timeZone: tz, accent: store.activeAccent.inkHighlight, showSecondHand: true)
                                        .frame(width: 52, height: 52)
                                        .transition(.scale(scale: 0.72).combined(with: .opacity))
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(city.cityName)
                                        .font(.headline.bold())
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                    Text("\(city.countryLabel) · \(diffLabel)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                }
                                Spacer(minLength: 8)
                                Text(Self.formattedTime(date: ctx.date, timeZone: tz))
                                    .font(.system(.title2, design: .rounded, weight: .heavy))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .allowsTightening(true)
                                    .minimumScaleFactor(0.58)
                                    .fixedSize(horizontal: true, vertical: true)
                                    .layoutPriority(1)
                            }
                            .padding(14)
                            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                            .contextMenu {
                                Button(role: .destructive) {
                                    clock.removeCity(city)
                                } label: {
                                    Label(store.l("Remove City"), systemImage: "trash")
                                }
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                showingCityPicker = true
                                H2Haptic.tap()
                            } label: {
                                Label(store.l("Add World City"), systemImage: "globe.americas.fill")
                                    .font(.subheadline.bold())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .frame(maxWidth: .infinity, minHeight: 46)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.activeAccent.primary)

                            Button {
                                showingStandByClock = true
                                H2Haptic.tap()
                            } label: {
                                Label(store.l("StandBy Clock"), systemImage: "bed.double.fill")
                                    .font(.subheadline.bold())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .frame(maxWidth: .infinity, minHeight: 46)
                            }
                            .buttonStyle(.bordered)
                            .tint(store.activeAccent.inkHighlight)
                        }
                    }
                }
            }
            .padding()
        }
    }

    private static func formattedTime(date: Date, timeZone: TimeZone) -> String {
        let f = DateFormatter()
        f.timeZone = timeZone
        f.timeStyle = .short
        return f.string(from: date)
    }

    // MARK: - Alarms Tab

    private var alarmsView: some View {
        ScrollView {
            VStack(spacing: 12) {
                if let next = clock.nextEnabledAlarm() {
                    HStack(spacing: 10) {
                        Image(systemName: "alarm.waves.left.and.right.fill")
                            .foregroundStyle(.green)
                        Text("Next alarm: \(next.alarm.label) · \(next.date, style: .relative)")
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                        Spacer()
                    }
                    .padding(12)
                    .background(Color.green.opacity(0.14), in: .rect(cornerRadius: 14))
                }

                ForEach(clock.alarms) { alarm in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(alarm.formattedTime)
                                .font(.system(size: 32, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                                .foregroundStyle(alarm.isEnabled ? H2Theme.primaryText : .secondary)
                            HStack(spacing: 6) {
                                Text(alarm.label)
                                    .font(.caption.bold())
                                    .lineLimit(1)
                                Text("·")
                                Text(alarm.repeatSummary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                if alarm.fadeInEnabled {
                                    Text("Fade-in")
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(store.activeAccent.primary.opacity(0.2), in: Capsule())
                                }
                            }
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { alarm.isEnabled },
                            set: { newVal in
                                var copy = alarm
                                copy.isEnabled = newVal
                                clock.upsertAlarm(copy)
                            }
                        ))
                        .labelsHidden()
                        .tint(store.activeAccent.primary)
                    }
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                    .contentShape(Rectangle())
                    .onTapGesture { editingAlarm = alarm }
                    .contextMenu {
                        Button { editingAlarm = alarm } label: { Label("Edit", systemImage: "pencil") }
                        Button { ClockStudioStore.previewChime(alarm.chime) } label: { Label("Preview Chime", systemImage: "speaker.wave.2.fill") }
                        Button(role: .destructive) { clock.deleteAlarm(id: alarm.id) } label: { Label("Delete", systemImage: "trash") }
                    }
                }

                Button {
                    editingAlarm = ClockAlarm()
                } label: {
                    Label(store.l("New Alarm"), systemImage: "alarm.fill")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }
            .padding()
        }
    }

    // MARK: - Stopwatch Tab

    private var stopwatchView: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
            let elapsed = clock.stopwatchElapsed(at: ctx.date)
            let splits = clock.stopwatchLaps.map(\.splitDuration)
            let fastest = splits.count >= 2 ? splits.min() : nil
            let slowest = splits.count >= 2 ? splits.max() : nil

            ScrollView {
                VStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .fill(H2Theme.obsidianSurface)
                            .frame(width: 240, height: 240)
                            .overlay(Circle().stroke(H2Theme.subtleStroke, lineWidth: 1.5))

                        StopwatchDialCanvas(elapsed: elapsed, accent: store.activeAccent.inkHighlight)
                            .frame(width: 224, height: 224)

                        VStack(spacing: 4) {
                            Text(Self.formatStopwatch(elapsed))
                                .font(.system(size: 36, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.62)
                                .padding(.horizontal, 18)
                            if let lastLap = clock.stopwatchLaps.first {
                                Text("Lap \(lastLap.lapNumber + 1) · \(Self.formatStopwatch(max(0, elapsed - lastLap.cumulativeDuration)))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                        }
                    }

                    HStack(spacing: 16) {
                        Button {
                            H2Haptic.tap()
                            if clock.stopwatchRunning {
                                clock.recordLap()
                            } else {
                                clock.resetStopwatch()
                            }
                        } label: {
                            Text(clock.stopwatchRunning ? store.l("Lap") : store.l("Reset"))
                                .font(.headline.bold())
                                .frame(width: 116, height: 52)
                                .background(H2Theme.obsidianElevated, in: Capsule())
                        }
                        .buttonStyle(.h2Press)
                        .disabled(!clock.stopwatchRunning && clock.stopwatchAccumulated == 0)

                        Button {
                            H2Haptic.tap()
                            withAnimation(reducesMotion ? nil : .spring(response: 0.3, dampingFraction: 0.72)) {
                                clock.toggleStopwatch()
                            }
                        } label: {
                            Text(clock.stopwatchRunning ? store.l("Pause") : store.l("Start"))
                                .font(.headline.bold())
                                .foregroundStyle(.white)
                                .frame(width: 146, height: 52)
                                .background(clock.stopwatchRunning ? Color.orange : Color.green, in: Capsule())
                        }
                        .buttonStyle(.h2Press)
                    }

                    if !clock.stopwatchLaps.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(store.l("Laps")).h2Heading()
                            ForEach(clock.stopwatchLaps) { lap in
                                let isBest = fastest != nil && abs(lap.splitDuration - (fastest ?? -1)) < 0.001
                                let isWorst = slowest != nil && abs(lap.splitDuration - (slowest ?? -1)) < 0.001
                                HStack {
                                    Text("Lap \(lap.lapNumber)")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(isBest ? .green : (isWorst ? .red : H2Theme.primaryText))
                                    if isBest {
                                        Text("FASTEST").font(.system(size: 9, weight: .black)).foregroundStyle(.green)
                                    } else if isWorst {
                                        Text("SLOWEST").font(.system(size: 9, weight: .black)).foregroundStyle(.red)
                                    }
                                    Spacer()
                                    Text("+\(Self.formatStopwatch(lap.splitDuration))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                    Text(Self.formatStopwatch(lap.cumulativeDuration))
                                        .font(.subheadline.monospacedDigit().bold())
                                        .frame(width: 90, alignment: .trailing)
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal, 12)
                                .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 12))
                            }
                        }
                    }
                }
                .padding()
            }
        }
    }

    private static func formatStopwatch(_ elapsed: TimeInterval) -> String {
        let cs = Int((elapsed * 100).rounded(.down))
        let mins = (cs / 100) / 60
        let secs = (cs / 100) % 60
        let hundredths = cs % 100
        return String(format: "%02d:%02d.%02d", mins, secs, hundredths)
    }

    // MARK: - Multi-Timers Tab

    private var timersView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(store.l("Quick Presets")).h2Heading()

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                    timerPresetButton("Focus 25m", label: "Focus", seconds: 25 * 60, icon: "brain.head.profile")
                    timerPresetButton("Break 5m", label: "Break", seconds: 5 * 60, icon: "cup.and.saucer.fill")
                    timerPresetButton("Tea 3m", label: "Tea", seconds: 3 * 60, icon: "mug.fill")
                    timerPresetButton("Eggs 7m", label: "Eggs", seconds: 7 * 60, icon: "flame.fill")
                    timerPresetButton("Nap 20m", label: "Power Nap", seconds: 20 * 60, icon: "moon.zzz.fill")
                    timerPresetButton("Laundry 45m", label: "Laundry", seconds: 45 * 60, icon: "washer.fill")
                }

                // Custom Timer Builder
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.l("Custom Multi-Timer")).h2Heading()
                    TextField(store.l("Timer label"), text: $customTimerLabel)
                        .padding(10)
                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                    HStack {
                        Picker("H", selection: $customHours) {
                            ForEach(0..<24, id: \.self) { Text("\($0)h").tag($0) }
                        }
                        .h2WheelPickerStyle()
                        .frame(height: 92)
                        Picker("M", selection: $customMinutes) {
                            ForEach(0..<60, id: \.self) { Text("\($0)m").tag($0) }
                        }
                        .h2WheelPickerStyle()
                        .frame(height: 92)
                        Picker("S", selection: $customSeconds) {
                            ForEach(0..<60, id: \.self) { Text("\($0)s").tag($0) }
                        }
                        .h2WheelPickerStyle()
                        .frame(height: 92)
                    }
                    Button {
                        let secs = TimeInterval(customHours * 3600 + customMinutes * 60 + customSeconds)
                        clock.startNewTimer(label: customTimerLabel, seconds: max(5, secs))
                        H2Haptic.success()
                    } label: {
                        Label(store.l("Start Timer"), systemImage: "play.circle.fill")
                            .font(.headline.bold())
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)
                }
                .padding(14)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                // Active & Paused Timers
                if !clock.timers.isEmpty {
                    Text(store.l("Active Timers")).h2Heading()
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        ForEach(clock.timers) { timer in
                            let rem = timer.remaining(at: ctx.date)
                            let prog = timer.progress(at: ctx.date)
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle().stroke(.white.opacity(0.12), lineWidth: 5)
                                    Circle()
                                        .trim(from: 0, to: prog)
                                        .stroke(rem <= 0 ? Color.green : store.activeAccent.inkHighlight, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                        .rotationEffect(.degrees(-90))
                                        .animation(reducesMotion ? nil : .easeInOut(duration: 0.28), value: prog)
                                    Image(systemName: rem <= 0 ? "bell.badge.fill" : "timer")
                                        .foregroundStyle(rem <= 0 ? .green : store.activeAccent.inkHighlight)
                                }
                                .frame(width: 48, height: 48)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(timer.label)
                                        .font(.subheadline.bold())
                                        .lineLimit(1)
                                    Text(rem <= 0 ? store.l("Finished!") : ClockTimerItem.formatDuration(rem))
                                        .font(.system(.title2, design: .rounded, weight: .heavy))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.68)
                                        .foregroundStyle(rem <= 0 ? .green : H2Theme.primaryText)
                                }

                                Spacer()

                                Button("+1m") {
                                    clock.addOneMinuteToTimer(id: timer.id)
                                    H2Haptic.tap()
                                }
                                .font(.caption.bold())
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(H2Theme.obsidianElevated, in: Capsule())

                                Button {
                                    clock.toggleTimer(id: timer.id)
                                    H2Haptic.tap()
                                } label: {
                                    Image(systemName: timer.isRunning ? "pause.circle.fill" : "play.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(timer.isRunning ? .orange : .green)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    clock.removeTimer(id: timer.id)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(12)
                            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                        }
                    }
                }
            }
            .padding()
        }
    }

    private func timerPresetButton(_ title: String, label: String, seconds: TimeInterval, icon: String) -> some View {
        Button {
            withAnimation(reducesMotion ? nil : .spring(response: 0.35, dampingFraction: 0.72)) {
                clock.startNewTimer(label: label, seconds: seconds)
            }
            H2Haptic.success()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.title3.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Text(title)
                    .font(.caption.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .padding(.horizontal, 6)
            .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.h2Press)
    }
}

// MARK: - Analog & Stopwatch Canvases

private struct AnalogClockCanvas: View {
    let date: Date
    let timeZone: TimeZone
    let accent: Color
    var showSecondHand: Bool = true

    var body: some View {
        Canvas { context, size in
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = timeZone
            let hour = cal.component(.hour, from: date) % 12
            let minute = cal.component(.minute, from: date)
            let second = cal.component(.second, from: date)

            let rect = CGRect(origin: .zero, size: size)
            let radius = min(size.width, size.height) * 0.46
            let center = CGPoint(x: rect.midX, y: rect.midY)

            context.fill(Path(ellipseIn: rect.insetBy(dx: 2, dy: 2)), with: .color(Color.white.opacity(0.06)))
            context.stroke(Path(ellipseIn: rect.insetBy(dx: 2, dy: 2)), with: .color(Color.white.opacity(0.18)), lineWidth: 1.5)

            for tick in 0..<12 {
                let angle = Double(tick) * (.pi / 6) - .pi / 2
                let inner = CGPoint(x: center.x + cos(angle) * radius * 0.80, y: center.y + sin(angle) * radius * 0.80)
                let outer = CGPoint(x: center.x + cos(angle) * radius * 0.94, y: center.y + sin(angle) * radius * 0.94)
                var p = Path()
                p.move(to: inner)
                p.addLine(to: outer)
                context.stroke(p, with: .color(.white.opacity(tick % 3 == 0 ? 0.8 : 0.35)), lineWidth: tick % 3 == 0 ? 2 : 1)
            }

            let hourAngle = (Double(hour) + Double(minute) / 60.0) * (.pi / 6) - .pi / 2
            var hourPath = Path()
            hourPath.move(to: center)
            hourPath.addLine(to: CGPoint(x: center.x + cos(hourAngle) * radius * 0.52, y: center.y + sin(hourAngle) * radius * 0.52))
            context.stroke(hourPath, with: .color(.white), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))

            let minAngle = (Double(minute) + Double(second) / 60.0) * (.pi / 30) - .pi / 2
            var minPath = Path()
            minPath.move(to: center)
            minPath.addLine(to: CGPoint(x: center.x + cos(minAngle) * radius * 0.78, y: center.y + sin(minAngle) * radius * 0.78))
            context.stroke(minPath, with: .color(.white.opacity(0.92)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))

            if showSecondHand {
                let secAngle = Double(second) * (.pi / 30) - .pi / 2
                var secPath = Path()
                secPath.move(to: center)
                secPath.addLine(to: CGPoint(x: center.x + cos(secAngle) * radius * 0.86, y: center.y + sin(secAngle) * radius * 0.86))
                context.stroke(secPath, with: .color(accent), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }

            let dot = CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)
            context.fill(Path(ellipseIn: dot), with: .color(accent))
        }
    }
}

private struct StopwatchDialCanvas: View {
    let elapsed: TimeInterval
    let accent: Color

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) * 0.45
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for tick in 0..<60 {
                let angle = Double(tick) * (.pi / 30) - .pi / 2
                let isMajor = tick % 5 == 0
                let inner = CGPoint(x: center.x + cos(angle) * radius * (isMajor ? 0.82 : 0.89),
                                    y: center.y + sin(angle) * radius * (isMajor ? 0.82 : 0.89))
                let outer = CGPoint(x: center.x + cos(angle) * radius * 0.96, y: center.y + sin(angle) * radius * 0.96)
                var p = Path()
                p.move(to: inner)
                p.addLine(to: outer)
                context.stroke(p, with: .color(.white.opacity(isMajor ? 0.6 : 0.25)), lineWidth: isMajor ? 2 : 1)
            }
            let secAngle = elapsed.truncatingRemainder(dividingBy: 60.0) * (.pi / 30) - .pi / 2
            var hand = Path()
            hand.move(to: center)
            hand.addLine(to: CGPoint(x: center.x + cos(secAngle) * radius * 0.88, y: center.y + sin(secAngle) * radius * 0.88))
            context.stroke(hand, with: .color(accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
    }
}

// MARK: - Sub-Sheets

private struct WorldCityPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    var onSelect: (WorldClockCity) -> Void
    @State private var query = ""

    private var filtered: [WorldClockCity] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return WorldClockCity.catalog }
        return WorldClockCity.catalog.filter {
            $0.cityName.localizedCaseInsensitiveContains(q) || $0.countryLabel.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { city in
                Button {
                    onSelect(city)
                    dismiss()
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(city.cityName).font(.headline)
                            Text(city.countryLabel).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(city.timeZoneIdentifier.components(separatedBy: "/").last ?? "")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .searchable(text: $query, prompt: store.l("Search city or country"))
            .navigationTitle(store.l("Choose City"))
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { dismiss() } } }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

private struct ClockAlarmEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State var alarm: ClockAlarm
    var onSave: (ClockAlarm) -> Void

    @State private var pickedDate: Date = Date()

    private let weekdayTags = [(1, "Sun"), (2, "Mon"), (3, "Tue"), (4, "Wed"), (5, "Thu"), (6, "Fri"), (7, "Sat")]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(store.l("Time"), selection: $pickedDate, displayedComponents: .hourAndMinute)
                        #if os(iOS)
                        .datePickerStyle(.wheel)
                        #endif
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l("Repeat & Label")) {
                    TextField(store.l("Alarm label"), text: $alarm.label)
                    HStack(spacing: 6) {
                        ForEach(weekdayTags, id: \.0) { wd, short in
                            let on = alarm.weekdays.contains(wd)
                            Button(short) {
                                if on { alarm.weekdays.remove(wd) } else { alarm.weekdays.insert(wd) }
                            }
                            .font(.caption2.bold())
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(on ? store.activeAccent.primary : H2Theme.obsidianElevated, in: .rect(cornerRadius: 8))
                            .foregroundStyle(.white)
                            .buttonStyle(.plain)
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l("Sound & Options")) {
                    Picker(store.l("Chime"), selection: $alarm.chime) {
                        ForEach(ClockAlarmChime.allCases) { chime in
                            Text(chime.rawValue).tag(chime)
                        }
                    }
                    .onChange(of: alarm.chime) { _, newChime in
                        ClockStudioStore.previewChime(newChime)
                    }
                    Toggle(store.l("Progressive Fade-In"), isOn: $alarm.fadeInEnabled)
                    Toggle(store.l("Snooze"), isOn: $alarm.snoozeEnabled)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Edit Alarm"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Save")) {
                        let comps = Calendar.current.dateComponents([.hour, .minute], from: pickedDate)
                        alarm.hour = comps.hour ?? 7
                        alarm.minute = comps.minute ?? 0
                        alarm.isEnabled = true
                        onSave(alarm)
                        dismiss()
                    }
                }
            }
            .onAppear {
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                comps.hour = alarm.hour
                comps.minute = alarm.minute
                pickedDate = Calendar.current.date(from: comps) ?? Date()
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

// MARK: - OLED StandBy Bedside Clock

struct StandByClockView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var clock = ClockStudioStore.shared

    @State private var redNightMode = false
    @State private var dimLevel: Double = 0.85
    @State private var showControls = true

    private var clockTint: Color {
        redNightMode ? Color(red: 0.92, green: 0.24, blue: 0.24) : store.activeAccent.inkHighlight
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let now = ctx.date
                let activeTimer = clock.timers.first(where: \.isRunning) ?? clock.timers.first(where: { $0.remaining(at: now) > 0 })
                let nextAlarm = clock.nextEnabledAlarm(now: now)
                let nextPrayer = Faith.islamic.isOn ? PrayerReminders.upcoming(now: now, days: 2).first : nil

                VStack(spacing: 18) {
                    if showControls {
                        HStack(spacing: 12) {
                            Button {
                                redNightMode.toggle()
                                H2Haptic.tap()
                            } label: {
                                Label(store.l(redNightMode ? "Night Red" : "Theme Tint"), systemImage: redNightMode ? "moon.fill" : "paintpalette.fill")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.08), in: Capsule())
                            }

                            Button {
                                withAnimation {
                                    dimLevel = dimLevel > 0.65 ? 0.42 : 0.88
                                }
                                H2Haptic.tap()
                            } label: {
                                Label(dimLevel < 0.65 ? store.l("Dimmed") : store.l("Normal"), systemImage: dimLevel < 0.65 ? "sun.min.fill" : "sun.max.fill")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.08), in: Capsule())
                            }

                            Spacer()

                            Button {
                                dismiss()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                            .accessibilityLabel(store.l("Done"))
                        }
                        .foregroundStyle(clockTint)
                        .padding(.horizontal, 24)
                        .padding(.top, 16)
                    }

                    Spacer()

                    VStack(spacing: 6) {
                        Text(Self.largeHourMinute(now))
                            .font(.system(size: 104, weight: .thin, design: .rounded))
                            .monospacedDigit()
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                            .foregroundStyle((redNightMode ? clockTint : Color.white).opacity(dimLevel))

                        HStack(spacing: 10) {
                            Text(now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(clockTint.opacity(dimLevel))
                            Text(Self.secondsPart(now))
                                .font(.title3.monospacedDigit().weight(.bold))
                                .foregroundStyle(.white.opacity(dimLevel * 0.55))
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            if let timer = activeTimer {
                                let rem = timer.remaining(at: now)
                                Button {
                                    clock.toggleTimer(id: timer.id)
                                    H2Haptic.tap()
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: timer.isRunning ? "timer" : "pause.fill")
                                        Text(timer.label).lineLimit(1)
                                        Text(ClockTimerItem.formatDuration(rem))
                                            .monospacedDigit()
                                            .fontWeight(.heavy)
                                    }
                                    .font(.subheadline.bold())
                                    .foregroundStyle(clockTint.opacity(dimLevel))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(Color.white.opacity(0.06), in: Capsule())
                                }
                                .buttonStyle(.h2Press)
                            }

                            if let nextAlarm {
                                HStack(spacing: 6) {
                                    Image(systemName: "alarm.fill")
                                    Text(nextAlarm.alarm.formattedTime)
                                        .monospacedDigit()
                                }
                                .font(.subheadline.bold())
                                .foregroundStyle(.white.opacity(dimLevel * 0.78))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Color.white.opacity(0.06), in: Capsule())
                            }

                            if let nextPrayer {
                                HStack(spacing: 6) {
                                    Image(systemName: "moon.stars.fill")
                                    Text("\(store.l(nextPrayer.prayer.title)) \(nextPrayer.date.formatted(date: .omitted, time: .shortened))")
                                        .monospacedDigit()
                                        .lineLimit(1)
                                }
                                .font(.subheadline.bold())
                                .foregroundStyle(clockTint.opacity(dimLevel * 0.9))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Color.white.opacity(0.06), in: Capsule())
                            }
                        }
                        .padding(.horizontal, 20)
                    }

                    Spacer()

                    Text(store.l("Tap anywhere to toggle controls"))
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(showControls ? 0.32 : 0))
                        .padding(.bottom, 16)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) {
                showControls.toggle()
            }
        }
        .h2StatusBarHidden(true)
        .onAppear {
            #if os(iOS)
            UIApplication.shared.isIdleTimerDisabled = true
            #endif
        }
        .onDisappear {
            #if os(iOS)
            UIApplication.shared.isIdleTimerDisabled = false
            #endif
        }
        .preferredColorScheme(.dark)
    }

    private static func largeHourMinute(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = DateFormatter.dateFormat(fromTemplate: "jj:mm", options: 0, locale: .current) ?? "HH:mm"
        let s = formatter.string(from: date)
        return s.replacingOccurrences(of: " AM", with: "").replacingOccurrences(of: " PM", with: "").trimmingCharacters(in: .whitespaces)
    }

    private static func secondsPart(_ date: Date) -> String {
        let sec = Calendar.current.component(.second, from: date)
        return String(format: ":%02d", sec)
    }
}

