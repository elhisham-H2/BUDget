import SwiftUI

/// The next prayer with a live countdown, today's five times, & the way to every reminder.
struct NextPrayerCard: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var isSetting = false
    @State private var open: Prayer?
    @State private var showSolarCurve = false
    @State private var showTomorrow = false
    let onReminders: () -> Void

    /// How far along it is between the last prayer & the next one.
    static func part(last: Date, next: Date, now: Date) -> Double { min(1, max(0, now.timeIntervalSince(last) / max(1, next.timeIntervalSince(last)))) }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { time in
            let now = time.date, coming = PrayerReminders.upcoming(now: now, days: 2)
            if let next = coming.first {
                let targetDay = showTomorrow ? (Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now) : now
                let today = PrayerReminders.times(on: now) ?? [:], yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now).flatMap { PrayerReminders.times(on: $0) } ?? [:]
                let displayedTimes = PrayerReminders.times(on: targetDay) ?? [:]
                let sunrise = PrayerReminders.place.flatMap { PrayerMath.daylight(on: targetDay, latitude: $0.latitude, longitude: $0.longitude)?.rise }
                let last = (Array(today.values) + Array(yesterday.values)).filter { $0 <= now }.max() ?? now
                HalalCard {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.l("Next prayer")).font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
                            Text(store.l(next.prayer.title)).font(.system(size: 44, weight: .heavy, design: .rounded)).tracking(-1.2).lineLimit(1).minimumScaleFactor(0.6)
                            HStack(spacing: 6) { Text(next.date, style: .time); Text("·"); Text(timerInterval: now...max(now, next.date), countsDown: true).monospacedDigit() }.font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundStyle(H2Theme.pop(BuddyPlace.prayer.tint))
                        }
                        Spacer(minLength: 0)
                        round(showSolarCurve ? "sun.max.fill" : "chart.xyaxis.line", "Solar timeline") { withAnimation(.snappy) { showSolarCurve.toggle() } }
                        round("bell.fill", "Reminders", action: onReminders)
                        round("slider.horizontal.3", "Prayer settings") { isSetting = true }
                    }
                    GeometryReader { box in
                        Capsule().fill(H2Theme.pop(BuddyPlace.prayer.tint).opacity(0.2))
                        Capsule().fill(H2Theme.pop(BuddyPlace.prayer.tint)).frame(width: max(8, box.size.width * Self.part(last: last, next: next.date, now: now)))
                    }
                    .frame(height: 8).accessibilityHidden(true)

                    HStack(spacing: 8) {
                        Button { withAnimation(.snappy) { showTomorrow.toggle() }; H2Haptic.tap() } label: {
                            Label(store.l(showTomorrow ? "Tomorrow" : "Today"), systemImage: "calendar")
                                .font(.caption.bold())
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(showTomorrow ? AnyShapeStyle(H2Theme.pop(BuddyPlace.prayer.tint)) : AnyShapeStyle(H2Theme.primaryText.opacity(0.1)), in: .capsule)
                                .foregroundStyle(showTomorrow ? .black : H2Theme.primaryText)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Text(PrayerTimesCard.hijri).font(.caption.bold()).foregroundStyle(.secondary)
                    }

                    HStack(spacing: 4) {
                        ForEach(Prayer.allCases) { prayer in
                            let isNext = !showTomorrow && prayer == next.prayer
                            Button { open = prayer } label: {
                            VStack(spacing: 3) {
                                Image(systemName: PrayerSound.of(prayer).icon).font(.system(size: 11, weight: .bold)).opacity(0.7)
                                Text(store.l(prayer.title)).font(.system(size: 13, weight: .bold, design: .rounded))
                                Text(displayedTimes[prayer]?.formatted(date: .omitted, time: .shortened) ?? "—").font(.system(size: 15, weight: .heavy, design: .rounded))
                            }
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(isNext ? .black : H2Theme.primaryText)
                            .frame(maxWidth: .infinity, minHeight: 66).background(isNext ? AnyShapeStyle(H2Theme.pop(BuddyPlace.prayer.tint)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 18, style: .continuous))
                            .accessibilityElement(children: .combine)
                            }
                            .buttonStyle(.h2Press)
                        }
                    }

                    if showSolarCurve {
                        SolarPrayerCurveChart(
                            day: targetDay,
                            times: displayedTimes,
                            sunrise: sunrise,
                            nextPrayer: next.prayer,
                            isToday: !showTomorrow
                        )
                    }

                    Text(store.l("Tap a prayer to pick its sound, athan or alarm.")).font(.caption).foregroundStyle(.secondary)
                    if PrayerAlarms.isAvailable { PrayerAlarmToggle(prayer: .fajr) }
                }
            } else {
                HalalCard { HStack { Text(store.l("Allow location to see your prayer times.")).font(.headline); Spacer(); round("bell.fill", "Reminders", action: onReminders) } }
            }
        }
        .sheet(isPresented: $isSetting) { NavigationStack { PrayerSettingsView().toolbar { ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { isSetting = false } } } }.h2Sheet(store) }
        .sheet(item: $open) { PrayerControlView(prayer: $0).h2Sheet(store) }
    }

    private func round(_ icon: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).font(.system(size: 18, weight: .bold)).foregroundStyle(H2Theme.primaryText).frame(width: 48, height: 48).background(H2Theme.obsidianElevated, in: .circle) }.buttonStyle(.h2Press).accessibilityLabel(store.l(name))
    }
}
