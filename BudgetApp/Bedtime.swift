import SwiftUI
import UserNotifications

/// Two small nudges before bed for people who sleep with their Apple Watch on: charge it, then wear it.
enum Bedtime {
    static let onKey = "h2_bed_on_v1", timeKey = "h2_bed_time_v1"
    static let charge = 60, wear = 15
    private static let ids = ["h2_bed_charge", "h2_bed_wear"]

    /// Minutes after midnight, going back over midnight when it has to.
    static func before(_ bed: Int, by minutes: Int) -> Int { ((bed - minutes) % 1_440 + 1_440) % 1_440 }

    /// The middle one of the times you fell asleep lately, to the nearest 5 minutes. Nights are counted from noon, so 23:50 & 00:10 are close.
    static func usual(_ asleep: [Date], calendar: Calendar = .current) -> Int? {
        let nights = Dictionary(grouping: asleep) { calendar.startOfDay(for: $0.addingTimeInterval(-43_200)) }.values.compactMap { $0.min() }
        let times = nights.map { date in (calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date) - 720 + 1_440) % 1_440 }.sorted()
        guard times.count >= 3 else { return nil }
        return ((times[times.count / 2] + 2) / 5 * 5 + 720) % 1_440
    }

    /// `false` means notifications are off.
    @discardableResult
    static func refresh() async -> Bool {
        let center = UNUserNotificationCenter.current(), saved = UserDefaults.standard
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard saved.bool(forKey: onKey) else { return true }
        guard await NotificationAndSecurityService.requestNotificationPermission() else { return false }
        let bed = saved.object(forKey: timeKey) as? Int ?? 23 * 60
        let words = [("Charge your Apple Watch", "Bed's in an hour. A quick charge now covers the whole night.", charge), ("Put your Apple Watch on", "Bed's in 15 minutes. Wear it so it can track your sleep.", wear)]
        for (id, item) in zip(ids, words) {
            let content = UNMutableNotificationContent(), at = before(bed, by: item.2)
            (content.title, content.body, content.sound) = (H2L10n.t(item.0, language: H2L10n.currentLanguage), H2L10n.t(item.1, language: H2L10n.currentLanguage), .default)
            content.userInfo = ["deepLink": "budgetapp://tool/health"]
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: at / 60, minute: at % 60), repeats: true)))
        }
        return true
    }
}

struct BedtimeCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var book = BodyBook.shared
    @AppStorage(Bedtime.onKey) private var isOn = false
    @AppStorage(Bedtime.timeKey) private var bed = 23 * 60
    @AppStorage("h2_wake_time_v1") private var wakeMinute = 7 * 60
    @State private var isBlocked = false
    @State private var showingCircadianSheet = false

    private var recommendedWindows: [CircadianMath.SleepWindow] {
        CircadianMath.optimalBedtimes(forWakeMinuteOfDay: wakeMinute)
    }

    var body: some View {
        HalalCard {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Label(store.l("Sleep, Bedtime & Biological Clock"), systemImage: "moon.stars.fill")
                        .font(.headline)
                        .foregroundStyle(H2Theme.primaryText)
                    Text(store.l("Plan 90-min sleep cycles, caffeine cutoffs & Watch bedtime nudges."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Button {
                    H2Haptic.tap()
                    showingCircadianSheet = true
                } label: {
                    Text(store.l("Sleep Planner"))
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(store.activeAccent.primary, in: .capsule)
                }
                .buttonStyle(.h2Press)
            }

            HStack(spacing: 8) {
                ForEach(recommendedWindows) { win in
                    Button {
                        bed = win.minuteOfDay
                        H2Haptic.success()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(win.sleepHours.formatted(.number.precision(.fractionLength(0...1))))h · \(win.cycles) cyc")
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(win.cycles == 5 ? store.activeAccent.inkHighlight : .secondary)
                            Text(ClassTime.clock(win.minuteOfDay))
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .foregroundStyle(H2Theme.primaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(9)
                        .background(
                            (bed == win.minuteOfDay ? store.activeAccent.primary.opacity(0.22) : H2Theme.obsidianSurface),
                            in: .rect(cornerRadius: 12, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(bed == win.minuteOfDay ? store.activeAccent.primary : .clear, lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Toggle(isOn: $isOn) {
                VStack(alignment: .leading, spacing: 3) {
                    Label(store.l("Apple Watch at bedtime"), systemImage: "applewatch").font(.subheadline.bold())
                    Text(store.l("Charge it an hour before bed, then put it on 15 minutes before.")).font(.caption).foregroundStyle(.secondary)
                }
            }
            .tint(store.activeAccent.primary)

            if isOn {
                DatePicker(store.l("Bedtime"), selection: Binding(get: { Calendar.current.date(bySettingHour: bed / 60, minute: bed % 60, second: 0, of: Date()) ?? Date() }, set: { let parts = Calendar.current.dateComponents([.hour, .minute], from: $0); bed = (parts.hour ?? 23) * 60 + (parts.minute ?? 0) }), displayedComponents: .hourAndMinute).font(.headline)
                HStack { HealthNumber("Charge", ClassTime.clock(Bedtime.before(bed, by: Bedtime.charge))); HealthNumber("Wear", ClassTime.clock(Bedtime.before(bed, by: Bedtime.wear))) }
                if let usual = book.usualBedtime, abs(usual - bed) >= 15 {
                    Button { bed = usual; H2Haptic.success() } label: { Label("\(store.l("Use my usual bedtime")), \(ClassTime.clock(usual))", systemImage: "sparkles").font(.subheadline.bold()).frame(minHeight: 44) }.buttonStyle(.plain)
                }
                if isBlocked { Text(store.l("Notifications are off for BUDget. Turn them on in iPhone Settings.")).font(.caption).foregroundStyle(H2Theme.notice) }
            }
        }
        .onChange(of: isOn) { update() }
        .onChange(of: bed) { update() }
        .sheet(isPresented: $showingCircadianSheet) {
            CircadianSleepSheet(bedMinute: $bed, wakeMinute: $wakeMinute)
                .h2Sheet(store)
        }
    }
    private func update() { Task { isBlocked = !(await Bedtime.refresh()) } }
}

/// Interactive circadian rhythm, when-to-sleep cycle calculator, biological clock schedule, and sleep hygiene coach.
struct CircadianSleepSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var vault = HealthVault.shared
    @Binding var bedMinute: Int
    @Binding var wakeMinute: Int

    @AppStorage("h2_weekend_wake_time_v1") private var weekendWakeMinute = 8 * 60
    @State private var mode: PlannerMode = .wakeToSleep
    @State private var quickLogHours: Double = 7.5
    @State private var loggedBanner = false

    private enum PlannerMode: String, CaseIterable, Identifiable {
        case wakeToSleep = "When to Sleep"
        case sleepNow = "Sleep Right Now"
        var id: String { rawValue }
    }

    private var nowMinute: Int {
        let p = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return (p.hour ?? 22) * 60 + (p.minute ?? 0)
    }

    private var cycleWindows: [CircadianMath.SleepWindow] {
        mode == .wakeToSleep
            ? CircadianMath.optimalBedtimes(forWakeMinuteOfDay: wakeMinute)
            : CircadianMath.optimalWakeTimes(fromBedMinuteOfDay: nowMinute)
    }

    private var anchors: [CircadianMath.CircadianAnchor] {
        CircadianMath.dailyAnchors(wakeMinuteOfDay: wakeMinute, targetCycles: 5)
    }

    private var jetlag: (diffMinutes: Int, label: String, guidance: String) {
        CircadianMath.socialJetlagStatus(weekdayWakeMinute: wakeMinute, weekendWakeMinute: weekendWakeMinute)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    cycleCalculatorCard
                    biologicalClockCard
                    consistencyCard
                    sleepScienceCard
                    quickLogCard
                }
                .padding(.vertical)
            }
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Circadian & Sleep Planner"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
        .onAppear {
            if let logged = HealthMath.manualSleepHours(vault.data, on: Date()) {
                quickLogHours = logged
            }
        }
    }

    private var cycleCalculatorCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 12) {
                Label(store.l("90-Minute Sleep Cycle Calculator"), systemImage: "bed.double.fill")
                    .font(.headline)

                Picker("", selection: $mode) {
                    ForEach(PlannerMode.allCases) { item in
                        Text(store.l(item.rawValue)).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                if mode == .wakeToSleep {
                    DatePicker(
                        store.l("I want to wake up at"),
                        selection: Binding(
                            get: { Calendar.current.date(bySettingHour: wakeMinute / 60, minute: wakeMinute % 60, second: 0, of: Date()) ?? Date() },
                            set: {
                                let p = Calendar.current.dateComponents([.hour, .minute], from: $0)
                                wakeMinute = (p.hour ?? 7) * 60 + (p.minute ?? 0)
                            }
                        ),
                        displayedComponents: .hourAndMinute
                    )
                    .font(.subheadline.bold())
                    Text(store.l("Includes 14 min average time to fall asleep. Waking between 90-min cycles avoids groggy sleep inertia."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    HStack {
                        Text(store.l("If you wind down now"))
                            .font(.subheadline.bold())
                        Spacer()
                        Text(ClassTime.clock(nowMinute))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    Text(store.l("Best alarm times ending a full sleep cycle (+14 min sleep onset):"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 8) {
                    ForEach(cycleWindows) { win in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(ClassTime.clock(win.minuteOfDay))")
                                    .font(.system(.title3, design: .rounded, weight: .heavy))
                                Text("\(win.cycles) cycles · \(win.sleepHours.formatted(.number.precision(.fractionLength(0...1)))) hrs · \(store.l(win.qualityLabel))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if mode == .wakeToSleep {
                                Button {
                                    bedMinute = win.minuteOfDay
                                    H2Haptic.success()
                                } label: {
                                    Text(bedMinute == win.minuteOfDay ? store.l("Active") : store.l("Set Bedtime"))
                                        .font(.caption.bold())
                                        .foregroundStyle(bedMinute == win.minuteOfDay ? .white : .black)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(bedMinute == win.minuteOfDay ? Color.green : store.activeAccent.inkHighlight, in: .capsule)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(10)
                        .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 14, style: .continuous))
                    }
                }
            }
        }
    }

    private var biologicalClockCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 12) {
                Label(store.l("Your Daily Biological Clock"), systemImage: "clock.badge.checkmark.fill")
                    .font(.headline)
                Text(store.l("Anchored to your wake-up time so light, caffeine, meals, and core body temperature work with your circadian rhythm."))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(anchors) { anchor in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: anchor.icon)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .frame(width: 30, height: 30)
                            .background(store.activeAccent.primary.opacity(0.16), in: .circle)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(store.l(anchor.title))
                                    .font(.subheadline.bold())
                                Spacer()
                                Text(ClassTime.clock(anchor.minuteOfDay))
                                    .font(.caption.bold().monospacedDigit())
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            Text(store.l(anchor.detail))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var consistencyCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 10) {
                Label(store.l("Weekend Consistency (Social Jetlag)"), systemImage: "calendar.badge.clock")
                    .font(.headline)
                DatePicker(
                    store.l("Typical weekend wake-up"),
                    selection: Binding(
                        get: { Calendar.current.date(bySettingHour: weekendWakeMinute / 60, minute: weekendWakeMinute % 60, second: 0, of: Date()) ?? Date() },
                        set: {
                            let p = Calendar.current.dateComponents([.hour, .minute], from: $0)
                            weekendWakeMinute = (p.hour ?? 8) * 60 + (p.minute ?? 0)
                        }
                    ),
                    displayedComponents: .hourAndMinute
                )
                .font(.subheadline.bold())

                HStack {
                    Text(store.l(jetlag.label))
                        .font(.subheadline.bold())
                        .foregroundStyle(jetlag.diffMinutes <= 30 ? .green : jetlag.diffMinutes <= 75 ? .orange : .red)
                    Spacer()
                    Text("\(jetlag.diffMinutes) min drift")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
                Text(store.l(jetlag.guidance))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var sleepScienceCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 8) {
                Label(store.l("How to Improve Sleep Quality"), systemImage: "sparkles")
                    .font(.headline)
                tipRow(icon: "sun.max.fill", title: "1. Morning light within 30 min", detail: "Outdoor light is 10–50× brighter than indoor bulbs and starts a ~15 hour countdown to evening melatonin.")
                tipRow(icon: "thermometer.snowflake", title: "2. Cool bedroom (18–19°C / 65–67°F)", detail: "Core temperature must drop ~1°C to enter deep slow-wave sleep. Warm showers 90 min before bed accelerate cooling.")
                tipRow(icon: "cup.and.saucer.fill", title: "3. Respect caffeine's half-life", detail: "Caffeine lingers 8–10 hours later, subtly cutting deep sleep even if you fall asleep normally.")
                tipRow(icon: "moon.fill", title: "4. Avoid late heavy meals & bright blue light", detail: "Dim screens and overhead lamps 60 min before bed; bright light suppresses melatonin by up to 50%.")
            }
        }
    }

    private func tipRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(store.activeAccent.inkHighlight)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(store.l(title)).font(.caption.bold())
                Text(store.l(detail)).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private var quickLogCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 10) {
                Label(store.l("Log Last Night's Sleep"), systemImage: "square.and.pencil")
                    .font(.headline)
                Stepper(
                    "\(quickLogHours.formatted(.number.precision(.fractionLength(1)))) \(store.l("hrs"))",
                    value: $quickLogHours,
                    in: 1...16,
                    step: 0.5
                )
                HStack {
                    Button {
                        vault.change { HealthMath.setManualSleep(&$0, hours: quickLogHours, on: Date()) }
                        BodyBook.shared.share(vault.data)
                        H2Haptic.success()
                        loggedBanner = true
                    } label: {
                        Text(store.l("Save Sleep"))
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)
                }
                if loggedBanner {
                    Label(store.l("Saved to Health & synced to widgets"), systemImage: "checkmark.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                }
            }
        }
    }
}
