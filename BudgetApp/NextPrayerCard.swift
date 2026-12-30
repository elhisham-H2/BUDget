import CoreLocation
import SwiftUI

/// The next prayer with Athan Utility-inspired lunar phase, Qibla badge, current + next prayer hero, 1-tap logging, five obligatory times & solar daylight arc.
struct NextPrayerCard: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage("h2_prayer_global_mute_v1") private var isAudioMuted = false
    @AppStorage(PrayerReminders.mutedKey) private var mutedBackup = ""
    @State private var isSetting = false
    @State private var isOpeningQibla = false
    @State private var isOpeningDashboard = false
    @State private var isOpeningFasting = false
    @State private var open: Prayer?
    @State private var showTomorrow = false
    @State private var prayerLog = PrayerLog.load()
    let onReminders: () -> Void

    /// How far along it is between the last prayer & the next one.
    static func part(last: Date, next: Date, now: Date) -> Double {
        min(1, max(0, now.timeIntervalSince(last) / max(1, next.timeIntervalSince(last))))
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { time in
            let now = time.date
            let coming = PrayerReminders.upcoming(now: now, days: 2)
            let moonPhase = WeatherMath.moon(now)
            let illumination = Int((((1 - cos(moonPhase * 2 * .pi)) / 2) * 100).rounded())

            if let next = coming.first {
                let targetDay = showTomorrow ? (Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now) : now
                let today = PrayerReminders.times(on: now) ?? [:]
                let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now).flatMap { PrayerReminders.times(on: $0) } ?? [:]
                let displayedTimes = PrayerReminders.times(on: targetDay) ?? [:]
                let sunrise = PrayerReminders.place.flatMap { PrayerMath.daylight(on: targetDay, latitude: $0.latitude, longitude: $0.longitude)?.rise }

                // Most recent prayer that has already entered (`date <= now`)
                let pastToday = today.map { ($0.key, $0.value) }.filter { $0.1 <= now }
                let pastYesterday = yesterday.map { ($0.key, $0.value) }.filter { $0.1 <= now }
                let currentTuple = (pastToday + pastYesterday).max(by: { $0.1 < $1.1 })
                let last = currentTuple?.1 ?? now

                let todayKey = PrayerLog.key(now)
                let currentPrayer = currentTuple?.0
                let currentMark = currentPrayer.flatMap { prayerLog.fard[todayKey]?[$0.rawValue] }
                let qiblaBearing = PrayerReminders.place.map { PrayerMath.qibla(latitude: $0.latitude, longitude: $0.longitude) }
                let fastingReasons = FaithProMath.sunnahFastingReasons(on: now)

                HalalCard {
                    // Top utility bar: Lunar sphere, Audio mute, Qibla compass badge, Full Studio, Reminders, Settings
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            MoonPhaseDisc(phase: moonPhase)
                                .frame(width: 24, height: 24)
                            VStack(alignment: .leading, spacing: 0) {
                                Text("\(illumination)% \(store.l(WeatherMath.moonName(moonPhase)))")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(H2Theme.primaryText)
                                Text(PrayerTimesCard.hijri)
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                            .lineLimit(1)
                        }

                        Spacer(minLength: 4)

                        if let bearing = qiblaBearing {
                            Button {
                                isOpeningQibla = true
                                H2Haptic.tap()
                            } label: {
                                HStack(spacing: 5) {
                                    KaabaIcon(size: 13)
                                    Text("\(Int(bearing.rounded()))° \(QiblaFinderView.points[Int((bearing / 45).rounded()) % 8])")
                                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                                }
                                .foregroundStyle(H2Theme.primaryText)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(H2Theme.obsidianElevated, in: .capsule)
                                .overlay(Capsule().stroke(H2Theme.subtleStroke, lineWidth: 1))
                            }
                            .buttonStyle(.h2Press)
                            .accessibilityLabel(store.l("Qibla"))
                        }

                        round(isAudioMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", isAudioMuted ? "Unmute prayer audio" : "Mute prayer audio", tint: isAudioMuted ? .orange : H2Theme.primaryText) {
                            toggleAudioMute()
                        }

                        round("slider.horizontal.3", "Prayer settings") { isSetting = true }
                    }

                    // Active Current Prayer & Next Prayer Hero (tapping opens Athan Prayer Dashboard)
                    Button {
                        isOpeningDashboard = true
                        H2Haptic.tap()
                    } label: {
                        HStack(alignment: .bottom, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                if let cur = currentTuple {
                                    HStack(spacing: 5) {
                                        Circle().fill(.green).frame(width: 7, height: 7)
                                        Text("\(store.l("Now")): \(store.l(PrayerReminders.displayName(for: cur.0, on: cur.1))) · \(cur.1.formatted(date: .omitted, time: .shortened))")
                                            .font(.system(size: 12, weight: .bold, design: .rounded))
                                            .foregroundStyle(.green)
                                    }
                                }
                                Text("\(store.l("Next prayer")) · \(next.date.formatted(date: .omitted, time: .shortened))")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundStyle(.secondary)
                                Text(store.l(PrayerReminders.displayName(for: next.prayer, on: next.date)))
                                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                                    .tracking(-1.1)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                    .foregroundStyle(H2Theme.primaryText)
                            }
                            Spacer(minLength: 4)
                            VStack(alignment: .trailing, spacing: 4) {
                                Text(timerInterval: now...max(now, next.date), countsDown: true)
                                    .monospacedDigit()
                                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                                    .foregroundStyle(H2Theme.pop(BuddyPlace.prayer.tint))
                                HStack(spacing: 4) {
                                    Image(systemName: "flame.fill").foregroundStyle(.orange)
                                    Text("\(prayerLog.done(now))/5")
                                }
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(H2Theme.obsidianElevated, in: .capsule)
                                Text(store.l("Open Prayer Studio"))
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)

                    // Progress Capsule between current prayer and next prayer
                    GeometryReader { box in
                        ZStack(alignment: .leading) {
                            Capsule().fill(H2Theme.pop(BuddyPlace.prayer.tint).opacity(0.2))
                            Capsule().fill(H2Theme.pop(BuddyPlace.prayer.tint))
                                .frame(width: max(8, box.size.width * Self.part(last: last, next: next.date, now: now)))
                        }
                    }
                    .frame(height: 8)
                    .accessibilityHidden(true)

                    // Quick 1-Tap Log + Fasting / Tomorrow / Reminders Pills
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            if let curPrayer = currentTuple?.0 {
                                let isLogged = currentMark?.counts == true
                                Button {
                                    toggleMark(curPrayer, on: now)
                                } label: {
                                    Label(
                                        isLogged
                                            ? "\(store.l(PrayerReminders.displayName(for: curPrayer, on: now))) · \(store.l(currentMark?.title ?? "On time"))"
                                            : "\(store.l("Mark prayed")): \(store.l(PrayerReminders.displayName(for: curPrayer, on: now)))",
                                        systemImage: isLogged ? "checkmark.circle.fill" : "circle"
                                    )
                                    .font(.caption.bold())
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(isLogged ? Color.green.opacity(0.22) : store.activeAccent.primary.opacity(0.22), in: .capsule)
                                    .foregroundStyle(isLogged ? .green : H2Theme.primaryText)
                                }
                                .buttonStyle(.h2Press)
                            }

                            Button {
                                withAnimation(.snappy) { showTomorrow.toggle() }
                                H2Haptic.tap()
                            } label: {
                                Label(store.l(showTomorrow ? "Tomorrow" : "Today"), systemImage: "calendar")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(showTomorrow ? AnyShapeStyle(H2Theme.pop(BuddyPlace.prayer.tint)) : AnyShapeStyle(H2Theme.obsidianElevated), in: .capsule)
                                    .foregroundStyle(showTomorrow ? .black : H2Theme.primaryText)
                            }
                            .buttonStyle(.plain)

                            if let firstReason = fastingReasons.first {
                                Button { isOpeningFasting = true } label: {
                                    Label(store.l(firstReason.title), systemImage: "moon.fill")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Color.mint.opacity(0.18), in: .capsule)
                                        .foregroundStyle(.mint)
                                }
                                .buttonStyle(.plain)
                            }

                            Button(action: onReminders) {
                                Label(store.l("Reminders"), systemImage: "bell.fill")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(H2Theme.obsidianElevated, in: .capsule)
                                    .foregroundStyle(H2Theme.primaryText)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // 5 Obligatory Prayer Schedule Strip (Current highlighted green ring, Next highlighted accent fill)
                    HStack(spacing: 4) {
                        ForEach(Prayer.allCases) { prayer in
                            let isNext = !showTomorrow && prayer == next.prayer
                            let isCurrent = !showTomorrow && prayer == currentPrayer
                            let isDone = prayerLog.fard[todayKey]?[prayer.rawValue]?.counts == true
                            let sound = PrayerSound.of(prayer)
                            let hasAlarm = PrayerAlarms.isAvailable && PrayerAlarms.chosen.contains(prayer.rawValue)

                            Button { open = prayer } label: {
                                VStack(spacing: 3) {
                                    HStack(spacing: 2) {
                                        Image(systemName: sound.icon)
                                            .font(.system(size: 10, weight: .bold))
                                        if hasAlarm {
                                            Image(systemName: "alarm.fill")
                                                .font(.system(size: 9, weight: .bold))
                                        }
                                        if isDone {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(isNext ? .black : .green)
                                        }
                                    }
                                    .opacity(0.85)
                                    Text(store.l(PrayerReminders.displayName(for: prayer, on: targetDay)))
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                    Text(displayedTimes[prayer]?.formatted(date: .omitted, time: .shortened) ?? "—")
                                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                                }
                                .lineLimit(1)
                                .minimumScaleFactor(0.55)
                                .foregroundStyle(isNext ? .black : H2Theme.primaryText)
                                .frame(maxWidth: .infinity, minHeight: 68)
                                .background(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(isNext ? AnyShapeStyle(H2Theme.pop(BuddyPlace.prayer.tint)) : isCurrent ? AnyShapeStyle(Color.green.opacity(0.14)) : AnyShapeStyle(.clear))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(isCurrent && !isNext ? Color.green.opacity(0.55) : Color.clear, lineWidth: 1.5)
                                )
                                .accessibilityElement(children: .combine)
                            }
                            .buttonStyle(.h2Press)
                        }
                    }

                    // Always-visible curved Solar/Daylight Arc
                    SolarPrayerCurveChart(
                        day: targetDay,
                        times: displayedTimes,
                        sunrise: sunrise,
                        nextPrayer: next.prayer,
                        isToday: !showTomorrow
                    )

                    if PrayerAlarms.isAvailable { PrayerAlarmToggle(prayer: .fajr) }
                }
            } else {
                HalalCard {
                    HStack {
                        Text(store.l("Allow location to see your prayer times.")).font(.headline)
                        Spacer()
                        round("bell.fill", "Reminders", action: onReminders)
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            prayerLog = PrayerLog.load()
        }
        .sheet(isPresented: $isSetting) {
            NavigationStack {
                PrayerSettingsView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { isSetting = false } } }
            }
            .h2Sheet(store)
        }
        .sheet(item: $open) { PrayerControlView(prayer: $0).h2Sheet(store) }
        .sheet(isPresented: $isOpeningQibla) { QiblaFinderView(place: .kaaba).h2Sheet(store) }
        .sheet(isPresented: $isOpeningFasting) { SunnahFastingView().h2Sheet(store) }
        .sheet(isPresented: $isOpeningDashboard) { AthanPrayerDashboardView().h2Sheet(store) }
    }

    private func toggleMark(_ prayer: Prayer, on date: Date) {
        let key = PrayerLog.key(date)
        var log = PrayerLog.load()
        if log.fard[key]?[prayer.rawValue]?.counts == true {
            log.fard[key]?[prayer.rawValue] = nil
            H2Haptic.tap()
        } else {
            log.fard[key, default: [:]][prayer.rawValue] = .onTime
            H2Haptic.success()
        }
        log.save()
        prayerLog = log
        SharedBuddy.savePrayerProgress(done: log.done(date), streak: log.streak(now: date), hijri: PrayerTimesCard.hijri, day: date)
    }

    private func toggleAudioMute() {
        let nextMuted = !isAudioMuted
        isAudioMuted = nextMuted
        if nextMuted {
            Athan.shared.stop()
            mutedBackup = UserDefaults.standard.string(forKey: PrayerReminders.mutedKey) ?? ""
            UserDefaults.standard.set(Prayer.allCases.map(\.rawValue).joined(separator: ","), forKey: PrayerReminders.mutedKey)
        } else {
            UserDefaults.standard.set(mutedBackup, forKey: PrayerReminders.mutedKey)
        }
        H2Haptic.tap()
        Task { await PrayerReminders.refresh(language: store.appLanguage) }
    }

    private func round(_ icon: String, _ name: String, tint: Color = H2Theme.primaryText, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(H2Theme.obsidianElevated, in: .circle)
        }
        .buttonStyle(.h2Press)
        .accessibilityLabel(store.l(name))
    }
}

/// Full-screen Athan Utility-inspired Prayer Studio dashboard:
/// Lunar phase orb, audio toggle, Qibla bearing pill, current/next countdown, 1-tap Mark Prayed, detailed daily schedule with dual alarm/sound badges, and always-visible solar curve + shortcuts.
struct AthanPrayerDashboardView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("h2_prayer_global_mute_v1") private var isAudioMuted = false
    @AppStorage(PrayerReminders.mutedKey) private var mutedBackup = ""
    @State private var showTomorrow = false
    @State private var prayerLog = PrayerLog.load()
    @State private var editingPrayer: Prayer?
    @State private var openSettings = false
    @State private var openQibla = false
    @State private var openFasting = false
    @State private var openQada = false

    var body: some View {
        NavigationStack {
            ScrollView {
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    let now = context.date
                    let coming = PrayerReminders.upcoming(now: now, days: 2)
                    let targetDay = showTomorrow ? (Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now) : now
                    let today = PrayerReminders.times(on: now) ?? [:]
                    let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now).flatMap { PrayerReminders.times(on: $0) } ?? [:]
                    let displayedTimes = PrayerReminders.times(on: targetDay) ?? [:]
                    let sunrise = PrayerReminders.place.flatMap { PrayerMath.daylight(on: targetDay, latitude: $0.latitude, longitude: $0.longitude)?.rise }

                    let past = (today.map { ($0.key, $0.value) } + yesterday.map { ($0.key, $0.value) }).filter { $0.1 <= now }
                    let currentTuple = past.max(by: { $0.1 < $1.1 })
                    let next = coming.first
                    let moonPhase = WeatherMath.moon(now)
                    let illumination = Int((((1 - cos(moonPhase * 2 * .pi)) / 2) * 100).rounded())
                    let todayKey = PrayerLog.key(now)
                    let qiblaBearing = PrayerReminders.place.map { PrayerMath.qibla(latitude: $0.latitude, longitude: $0.longitude) }

                    VStack(spacing: 16) {
                        // Top bar: Moon sphere + Audio mute + Qibla compass badge
                        HalalCard {
                            HStack(spacing: 12) {
                                MoonPhaseDisc(phase: moonPhase)
                                    .frame(width: 44, height: 44)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(PrayerTimesCard.hijri)
                                        .font(.system(.headline, design: .rounded, weight: .heavy))
                                        .foregroundStyle(H2Theme.primaryText)
                                    Text("\(illumination)% · \(store.l(WeatherMath.moonName(moonPhase)))")
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                    if let place = PrayerReminders.place {
                                        Text(String(format: "%.2f°, %.2f°", place.latitude, place.longitude))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 4)
                                if let bearing = qiblaBearing {
                                    Button { openQibla = true } label: {
                                        VStack(spacing: 3) {
                                            KaabaIcon(size: 18)
                                            Text("\(Int(bearing.rounded()))° \(QiblaFinderView.points[Int((bearing / 45).rounded()) % 8])")
                                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                                .foregroundStyle(H2Theme.primaryText)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 16, style: .continuous))
                                    }
                                    .buttonStyle(.h2Press)
                                }
                            }
                        }

                        // Hero Countdown Card + 1-Tap Log
                        if let next {
                            let last = currentTuple?.1 ?? now
                            HalalCard {
                                HStack(alignment: .top) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        if let cur = currentTuple {
                                            HStack(spacing: 6) {
                                                Circle().fill(.green).frame(width: 8, height: 8)
                                                Text("\(store.l("Current")): \(store.l(PrayerReminders.displayName(for: cur.0, on: cur.1))) · \(cur.1.formatted(date: .omitted, time: .shortened))")
                                                    .font(.subheadline.bold())
                                                    .foregroundStyle(.green)
                                            }
                                        }
                                        Text(store.l(PrayerReminders.displayName(for: next.prayer, on: next.date)))
                                            .font(.system(size: 46, weight: .heavy, design: .rounded))
                                            .tracking(-1.2)
                                        Text(timerInterval: now...max(now, next.date), countsDown: true)
                                            .monospacedDigit()
                                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                                            .foregroundStyle(H2Theme.pop(BuddyPlace.prayer.tint))
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 6) {
                                        Text(next.date, style: .time)
                                            .font(.system(.title3, design: .rounded, weight: .heavy))
                                        Label("\(prayerLog.streak(now: now))d", systemImage: "flame.fill")
                                            .font(.caption.bold())
                                            .foregroundStyle(.orange)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Color.orange.opacity(0.15), in: .capsule)
                                    }
                                }

                                GeometryReader { box in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(H2Theme.pop(BuddyPlace.prayer.tint).opacity(0.2))
                                        Capsule().fill(H2Theme.pop(BuddyPlace.prayer.tint))
                                            .frame(width: max(8, box.size.width * NextPrayerCard.part(last: last, next: next.date, now: now)))
                                    }
                                }
                                .frame(height: 10)

                                if let curPrayer = currentTuple?.0 {
                                    let currentMark = prayerLog.fard[todayKey]?[curPrayer.rawValue]
                                    HStack(spacing: 8) {
                                        ForEach([PrayerLog.Mark.onTime, .together, .late, .missed], id: \.self) { choice in
                                            let selected = currentMark == choice
                                            Button {
                                                setMark(selected ? nil : choice, for: curPrayer, on: now)
                                            } label: {
                                                Label(store.l(choice.title), systemImage: choice.icon)
                                                    .font(.caption2.bold())
                                                    .lineLimit(1)
                                                    .minimumScaleFactor(0.75)
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 8)
                                                    .background(selected ? choice.tint.opacity(0.28) : H2Theme.obsidianElevated, in: .capsule)
                                                    .foregroundStyle(selected ? choice.tint : H2Theme.primaryText)
                                            }
                                            .buttonStyle(.h2Press)
                                        }
                                    }
                                }
                            }
                        }

                        // Today / Tomorrow Schedule Card
                        HalalCard {
                            HStack {
                                Text(store.l(showTomorrow ? "Tomorrow" : "Today's Schedule")).h2Heading()
                                Spacer()
                                Picker("", selection: $showTomorrow) {
                                    Text(store.l("Today")).tag(false)
                                    Text(store.l("Tomorrow")).tag(true)
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 170)
                            }

                            ForEach(Prayer.allCases) { prayer in
                                let time = displayedTimes[prayer]
                                let isCurrent = !showTomorrow && currentTuple?.0 == prayer
                                let isNext = !showTomorrow && next?.prayer == prayer
                                let mark = prayerLog.fard[todayKey]?[prayer.rawValue]
                                let sound = PrayerSound.of(prayer)
                                let alarmOn = PrayerAlarms.isAvailable && PrayerAlarms.chosen.contains(prayer.rawValue)

                                Button { editingPrayer = prayer } label: {
                                    HStack(spacing: 12) {
                                        Circle()
                                            .fill(isCurrent ? .green : isNext ? H2Theme.pop(BuddyPlace.prayer.tint) : Color.white.opacity(0.22))
                                            .frame(width: 9, height: 9)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(store.l(PrayerReminders.displayName(for: prayer, on: targetDay)))
                                                .font(.system(.headline, design: .rounded, weight: .heavy))
                                            if let mark {
                                                Text(store.l(mark.title))
                                                    .font(.caption2.bold())
                                                    .foregroundStyle(mark.tint)
                                            }
                                        }
                                        Spacer()
                                        HStack(spacing: 6) {
                                            Image(systemName: sound.icon)
                                                .font(.caption.bold())
                                                .foregroundStyle(sound == .off || sound == .silent ? .secondary : store.activeAccent.inkHighlight)
                                                .frame(width: 26, height: 26)
                                                .background(H2Theme.obsidianElevated, in: .circle)
                                            if PrayerAlarms.isAvailable {
                                                Image(systemName: alarmOn ? "alarm.fill" : "alarm")
                                                    .font(.caption.bold())
                                                    .foregroundStyle(alarmOn ? .orange : .secondary)
                                                    .frame(width: 26, height: 26)
                                                    .background(H2Theme.obsidianElevated, in: .circle)
                                            }
                                        }
                                        Text(time?.formatted(date: .omitted, time: .shortened) ?? "—")
                                            .font(.system(.headline, design: .rounded, weight: .heavy))
                                            .monospacedDigit()
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .fill(isNext ? store.activeAccent.primary.opacity(0.20) : isCurrent ? Color.green.opacity(0.12) : H2Theme.obsidianElevated.opacity(0.6))
                                    )
                                    .foregroundStyle(H2Theme.primaryText)
                                }
                                .buttonStyle(.h2Press)

                                if prayer == .fajr, let sunrise {
                                    HStack(spacing: 12) {
                                        Circle().fill(.yellow.opacity(0.75)).frame(width: 7, height: 7)
                                        Text(store.l(PrayerReminders.customNames()["sunrise"] ?? "Sunrise"))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Text(sunrise.formatted(date: .omitted, time: .shortened))
                                            .font(.subheadline.bold())
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 4)
                                }
                            }
                        }

                        // Always-visible Solar Curve & Shortcuts
                        HalalCard {
                            SolarPrayerCurveChart(
                                day: targetDay,
                                times: displayedTimes,
                                sunrise: sunrise,
                                nextPrayer: next?.prayer,
                                isToday: !showTomorrow
                            )

                            HStack(spacing: 8) {
                                shortcut("moon.fill", "Fasting", .mint) { openFasting = true }
                                shortcut("arrow.uturn.backward.circle.fill", "Qada", .orange) { openQada = true }
                                shortcut("location.north.line.fill", "Qibla", .cyan) { openQibla = true }
                                shortcut("gearshape.fill", "Settings", store.activeAccent.inkHighlight) { openSettings = true }
                            }
                        }
                    }
                    .padding(.vertical, 12)
                }
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Prayer Studio"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        toggleMute()
                    } label: {
                        Image(systemName: isAudioMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .foregroundStyle(isAudioMuted ? .orange : H2Theme.primaryText)
                    }
                    .accessibilityLabel(store.l(isAudioMuted ? "Unmute" : "Mute"))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
        .sheet(item: $editingPrayer) { PrayerControlView(prayer: $0).h2Sheet(store) }
        .sheet(isPresented: $openQibla) { QiblaFinderView(place: .kaaba).h2Sheet(store) }
        .sheet(isPresented: $openFasting) { SunnahFastingView().h2Sheet(store) }
        .sheet(isPresented: $openQada) { QadaManagerSheet(log: $prayerLog).h2Sheet(store) }
        .sheet(isPresented: $openSettings) {
            NavigationStack {
                PrayerSettingsView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { openSettings = false } } }
            }
            .h2Sheet(store)
        }
    }

    private func setMark(_ mark: PrayerLog.Mark?, for prayer: Prayer, on date: Date) {
        let key = PrayerLog.key(date)
        var log = PrayerLog.load()
        log.fard[key, default: [:]][prayer.rawValue] = mark
        log.save()
        prayerLog = log
        SharedBuddy.savePrayerProgress(done: log.done(date), streak: log.streak(now: date), hijri: PrayerTimesCard.hijri, day: date)
        if mark?.counts == true { H2Haptic.success() } else { H2Haptic.tap() }
    }

    private func toggleMute() {
        let nextMuted = !isAudioMuted
        isAudioMuted = nextMuted
        if nextMuted {
            Athan.shared.stop()
            mutedBackup = UserDefaults.standard.string(forKey: PrayerReminders.mutedKey) ?? ""
            UserDefaults.standard.set(Prayer.allCases.map(\.rawValue).joined(separator: ","), forKey: PrayerReminders.mutedKey)
        } else {
            UserDefaults.standard.set(mutedBackup, forKey: PrayerReminders.mutedKey)
        }
        H2Haptic.tap()
        Task { await PrayerReminders.refresh(language: store.appLanguage) }
    }

    private func shortcut(_ icon: String, _ title: String, _ tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.headline).foregroundStyle(tint)
                Text(store.l(title)).font(.caption2.bold()).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.h2Press)
        .foregroundStyle(H2Theme.primaryText)
    }
}

