import Charts
import SwiftUI

// MARK: - Faith Pro+ Data & Math

/// Computations for solar prayer arcs, Qada tracking, Quran Juz/Khatmah progress, 99 Names, and Sunnah fasting.
enum FaithProMath {
    struct SolarPoint: Identifiable, Equatable {
        let hour: Double
        let elevation: Double
        let date: Date
        var id: Double { hour }
    }

    struct SolarMarker: Identifiable, Equatable {
        let id: String
        let title: String
        let icon: String
        let hour: Double
        let elevation: Double
        let date: Date
        let tint: Color
        let isNext: Bool
    }

    /// Approximate solar elevation (-1...1) across the 24-hour day, anchored smoothly to sunrise & sunset.
    static func solarElevation(hour: Double, sunriseHour: Double, sunsetHour: Double) -> Double {
        let noon = (sunriseHour + sunsetHour) / 2
        let daySpan = max(4, sunsetHour - sunriseHour)
        let halfDay = daySpan / 2
        let distFromNoon = abs(hour - noon)
        let wrappedDist = min(distFromNoon, 24 - distFromNoon)
        if wrappedDist <= halfDay {
            let phase = wrappedDist / halfDay
            return cos(phase * .pi / 2)
        }
        let nightHalf = max(2, (24 - daySpan) / 2)
        let nightPhase = min(1, (wrappedDist - halfDay) / nightHalf)
        return -sin(nightPhase * .pi / 2)
    }

    static func hourOfDay(_ date: Date, calendar: Calendar = .current) -> Double {
        let comps = calendar.dateComponents([.hour, .minute, .second], from: date)
        return Double(comps.hour ?? 0) + Double(comps.minute ?? 0) / 60.0 + Double(comps.second ?? 0) / 3600.0
    }

    static func solarCurve(on day: Date, times: [Prayer: Date], rise: Date?, set: Date?, calendar: Calendar = .current) -> [SolarPoint] {
        let startOfDay = calendar.startOfDay(for: day)
        let riseHour = rise.map { hourOfDay($0, calendar: calendar) } ?? 6.2
        let setHour = set.map { hourOfDay($0, calendar: calendar) } ?? 18.4
        return stride(from: 0.0, through: 24.0, by: 0.5).map { hr in
            SolarPoint(
                hour: hr,
                elevation: solarElevation(hour: hr, sunriseHour: riseHour, sunsetHour: setHour),
                date: startOfDay.addingTimeInterval(hr * 3600)
            )
        }
    }

    static func solarMarkers(times: [Prayer: Date], rise: Date?, nextPrayer: Prayer?, isToday: Bool, calendar: Calendar = .current) -> [SolarMarker] {
        let riseHour = rise.map { hourOfDay($0, calendar: calendar) } ?? 6.2
        let setHour = times[.maghrib].map { hourOfDay($0, calendar: calendar) } ?? 18.4
        var result: [SolarMarker] = []
        for prayer in Prayer.allCases {
            if let date = times[prayer] {
                let hr = hourOfDay(date, calendar: calendar)
                let tint: Color = switch prayer {
                case .fajr: .indigo
                case .dhuhr: .yellow
                case .asr: .orange
                case .maghrib: .pink
                case .isha: .purple
                }
                let icon = switch prayer {
                case .fajr: "sun.horizon.fill"
                case .dhuhr: "sun.max.fill"
                case .asr: "sun.min.fill"
                case .maghrib: "sunset.fill"
                case .isha: "moon.stars.fill"
                }
                result.append(SolarMarker(
                    id: prayer.rawValue,
                    title: prayer.title,
                    icon: icon,
                    hour: hr,
                    elevation: solarElevation(hour: hr, sunriseHour: riseHour, sunsetHour: setHour),
                    date: date,
                    tint: tint,
                    isNext: isToday && nextPrayer == prayer
                ))
            }
            if prayer == .fajr, let rise {
                let hr = hourOfDay(rise, calendar: calendar)
                result.append(SolarMarker(
                    id: "sunrise",
                    title: "Sunrise",
                    icon: "sunrise.fill",
                    hour: hr,
                    elevation: solarElevation(hour: hr, sunriseHour: riseHour, sunsetHour: setHour),
                    date: rise,
                    tint: .amberGlow,
                    isNext: false
                ))
            }
        }
        return result.sorted { $0.hour < $1.hour }
    }

    // MARK: Prayer Consistency & Qada

    struct DayConsistency: Identifiable, Equatable {
        let date: Date
        let key: String
        let completed: Int
        let missed: Int
        let paused: Bool
        var id: String { key }
    }

    static func monthlyGrid(log: PrayerLog, now: Date = Date(), days: Int = 30, calendar: Calendar = .current) -> [DayConsistency] {
        let today = calendar.startOfDay(for: now)
        return (0..<days).reversed().map { back in
            let date = calendar.date(byAdding: .day, value: -back, to: today) ?? today
            let k = PrayerLog.key(date, calendar: calendar)
            let marks = log.fard[k] ?? [:]
            let done = marks.values.filter(\.counts).count
            let missed = marks.values.filter { $0 == .missed }.count
            return DayConsistency(date: date, key: k, completed: done, missed: missed, paused: log.paused.contains(k))
        }
    }

    static func missedFromLog(_ log: PrayerLog) -> [Prayer: Int] {
        var counts = Dictionary(uniqueKeysWithValues: Prayer.allCases.map { ($0, 0) })
        for dayMarks in log.fard.values {
            for (rawPrayer, mark) in dayMarks where mark == .missed {
                if let p = Prayer(rawValue: rawPrayer) {
                    counts[p, default: 0] += 1
                }
            }
        }
        return counts
    }

    // MARK: Quran Juz & Khatmah

    /// Starting (surah, verse) for all 30 Juz of the Quran.
    static let juzStarts: [(juz: Int, surah: Int, verse: Int)] = [
        (1, 1, 1), (2, 2, 142), (3, 2, 253), (4, 3, 93), (5, 4, 24),
        (6, 4, 148), (7, 5, 82), (8, 6, 111), (9, 7, 88), (10, 8, 41),
        (11, 9, 93), (12, 11, 6), (13, 12, 53), (14, 15, 1), (15, 17, 1),
        (16, 18, 75), (17, 21, 1), (18, 23, 1), (19, 25, 21), (20, 27, 56),
        (21, 29, 46), (22, 33, 31), (23, 36, 28), (24, 39, 32), (25, 41, 47),
        (26, 46, 1), (27, 51, 31), (28, 58, 1), (29, 67, 1), (30, 78, 1)
    ]

    static let totalQuranVerses = 6236

    static func juzNumber(surah: Int, verse: Int) -> Int {
        var matched = 1
        for entry in juzStarts {
            if surah > entry.surah || (surah == entry.surah && verse >= entry.verse) {
                matched = entry.juz
            } else {
                break
            }
        }
        return matched
    }

    static func estimatedPage(globalVerse: Int, totalVerses: Int = totalQuranVerses) -> Int {
        let clamped = max(1, min(totalVerses, globalVerse))
        return max(1, min(604, Int((Double(clamped) / Double(max(1, totalVerses)) * 604.0).rounded(.up))))
    }

    static func dailyPagesForKhatmah(remainingPages: Int, targetDays: Int) -> Int {
        max(1, Int(ceil(Double(max(0, remainingPages)) / Double(max(1, targetDays)))))
    }

    // MARK: Sunnah Fasting

    enum FastingReason: String, CaseIterable, Identifiable {
        case monday, thursday, ayyamAlBid, arafah, ashura, tasua, shawwalWindow, ramadan
        var id: String { rawValue }
        var title: String {
            switch self {
            case .monday: "Monday Sunnah"
            case .thursday: "Thursday Sunnah"
            case .ayyamAlBid: "White Days (Ayyam al-Bid)"
            case .arafah: "Day of Arafah"
            case .ashura: "Day of Ashura"
            case .tasua: "9th of Muharram (Tasu'a)"
            case .shawwalWindow: "Shawwal fasting"
            case .ramadan: "Month of Ramadan"
            }
        }
    }

    static func hijriCalendar(shift: Int = 0) -> Calendar {
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = .current
        return hijri
    }

    static func shiftedHijriDate(_ date: Date, shift: Int? = nil) -> Date {
        let offset = shift ?? UserDefaults.standard.integer(forKey: "h2_hijri_shift_v1")
        return Calendar.current.date(byAdding: .day, value: offset, to: date) ?? date
    }

    static func sunnahFastingReasons(on date: Date, hijriShift: Int? = nil) -> [FastingReason] {
        let hijri = hijriCalendar()
        let shifted = shiftedHijriDate(date, shift: hijriShift)
        let parts = hijri.dateComponents([.month, .day], from: shifted)
        let month = parts.month ?? 0
        let day = parts.day ?? 0

        // Eid days and Days of Tashreeq are days of celebration where fasting is prohibited.
        if (month == 10 && day == 1) || (month == 12 && [10, 11, 12, 13].contains(day)) {
            return []
        }

        var reasons: [FastingReason] = []
        if month == 9 { reasons.append(.ramadan) }
        let weekday = Calendar.current.component(.weekday, from: date)
        if weekday == 2 { reasons.append(.monday) }
        if weekday == 5 { reasons.append(.thursday) }
        if [13, 14, 15].contains(day) { reasons.append(.ayyamAlBid) }
        if month == 1 && day == 9 { reasons.append(.tasua) }
        if month == 1 && day == 10 { reasons.append(.ashura) }
        if month == 12 && day == 9 { reasons.append(.arafah) }
        if month == 10 && day >= 2 { reasons.append(.shawwalWindow) }
        return reasons
    }

    /// Descriptive Islamic & weekly events for any Gregorian day (including Jumu'ah, Eids, Ramadan, Ashura, etc.).
    static func islamicDayEvents(on date: Date, hijriShift: Int? = nil) -> [String] {
        var events: [String] = []
        if Calendar.current.component(.weekday, from: date) == 6 {
            events.append("Jumu'ah (Friday)")
        }
        let hijri = hijriCalendar()
        let shifted = shiftedHijriDate(date, shift: hijriShift)
        let parts = hijri.dateComponents([.month, .day], from: shifted)
        let month = parts.month ?? 0
        let day = parts.day ?? 0

        if month == 1 && day == 1 { events.append("Islamic New Year (1 Muharram)") }
        if month == 1 && day == 9 { events.append("Tasu'a (9 Muharram)") }
        if month == 1 && day == 10 { events.append("Day of Ashura (10 Muharram)") }
        if month == 3 && day == 12 { events.append("12 Rabi' al-Awwal") }
        if month == 7 && day == 27 { events.append("Isra & Mi'raj (27 Rajab)") }
        if month == 8 && day == 15 { events.append("Mid-Sha'ban (15 Sha'ban)") }
        if month == 9 { events.append("Ramadan Day \(day)") }
        if month == 9 && day >= 21 && day % 2 == 1 { events.append("Odd Night (Last 10)") }
        if month == 10 && day == 1 { events.append("Eid al-Fitr") }
        if month == 12 && day >= 1 && day <= 9 { events.append("First 10 Days of Dhul Hijjah") }
        if month == 12 && day == 9 { events.append("Day of Arafah") }
        if month == 12 && day == 10 { events.append("Eid al-Adha") }
        if month == 12 && [11, 12, 13].contains(day) { events.append("Days of Tashreeq") }
        return events
    }
}

private extension Color {
    static let amberGlow = Color(red: 1.0, green: 0.72, blue: 0.25)
}

// MARK: - Qada Store

/// Tracks Qada (missed prayers to make up) across both logged `.missed` prayers and historical backlog.
enum QadaStore {
    private static let backlogKey = "h2_qada_backlog_v1"

    static func backlog() -> [Prayer: Int] {
        guard let raw = UserDefaults.standard.dictionary(forKey: backlogKey) as? [String: Int] else { return [:] }
        var map: [Prayer: Int] = [:]
        for (k, v) in raw where v > 0 {
            if let prayer = Prayer(rawValue: k) { map[prayer] = v }
        }
        return map
    }

    static func setBacklog(_ prayer: Prayer, count: Int) {
        var raw = UserDefaults.standard.dictionary(forKey: backlogKey) as? [String: Int] ?? [:]
        if count <= 0 { raw.removeValue(forKey: prayer.rawValue) } else { raw[prayer.rawValue] = count }
        UserDefaults.standard.set(raw, forKey: backlogKey)
    }

    static func totalOwed(log: PrayerLog) -> Int {
        let fromLog = log.owed
        let fromBacklog = backlog().values.reduce(0, +)
        return fromLog + fromBacklog
    }

    /// Marks one Qada prayer completed: resolves the oldest `.missed` entry in PrayerLog first, otherwise decrements backlog.
    static func completeOne(prayer: Prayer, log: inout PrayerLog) -> Bool {
        let sortedDays = log.fard.keys.sorted()
        for dayKey in sortedDays {
            if log.fard[dayKey]?[prayer.rawValue] == .missed {
                log.fard[dayKey]?[prayer.rawValue] = .late
                log.save()
                return true
            }
        }
        let currentBacklog = backlog()[prayer] ?? 0
        if currentBacklog > 0 {
            setBacklog(prayer, count: currentBacklog - 1)
            return true
        }
        return false
    }
}

// MARK: - Solar Prayer Curve Chart

struct SolarPrayerCurveChart: View {
    @EnvironmentObject private var store: AppDataStore
    let day: Date
    let times: [Prayer: Date]
    let sunrise: Date?
    let nextPrayer: Prayer?
    let isToday: Bool
    @State private var selectedHour: Double?

    var body: some View {
        let curve = FaithProMath.solarCurve(on: day, times: times, rise: sunrise, set: times[.maghrib])
        let markers = FaithProMath.solarMarkers(times: times, rise: sunrise, nextPrayer: nextPrayer, isToday: isToday)
        let nowHour = FaithProMath.hourOfDay(Date())
        let riseHour = sunrise.map { FaithProMath.hourOfDay($0) } ?? 6.2
        let setHour = times[.maghrib].map { FaithProMath.hourOfDay($0) } ?? 18.4
        let currentElevation = FaithProMath.solarElevation(hour: nowHour, sunriseHour: riseHour, sunsetHour: setHour)
        let focusedMarker = selectedHour.flatMap { sel in markers.min(by: { abs($0.hour - sel) < abs($1.hour - sel) }) }

        VStack(alignment: .leading, spacing: 8) {
            if let focusedMarker {
                HStack(spacing: 6) {
                    Image(systemName: focusedMarker.icon).foregroundStyle(focusedMarker.tint)
                    Text(store.l(focusedMarker.title)).bold()
                    Text("·")
                    Text(focusedMarker.date, style: .time)
                    Spacer()
                }
                .font(.caption)
                .foregroundStyle(H2Theme.primaryText)
            } else {
                HStack {
                    Text(store.l("Solar timeline")).font(.caption.bold()).foregroundStyle(.secondary)
                    Spacer()
                    Text(store.l("Slide across to inspect")).font(.caption2).foregroundStyle(.secondary)
                }
            }

            Chart {
                RuleMark(y: .value("Horizon", 0))
                    .foregroundStyle(.white.opacity(0.16))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))

                ForEach(curve) { point in
                    AreaMark(
                        x: .value("Hour", point.hour),
                        yStart: .value("Horizon", 0),
                        yEnd: .value("Sun", point.elevation)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        point.elevation >= 0
                        ? AnyShapeStyle(LinearGradient(colors: [.orange.opacity(0.32), .yellow.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                        : AnyShapeStyle(LinearGradient(colors: [.indigo.opacity(0.05), .indigo.opacity(0.28)], startPoint: .top, endPoint: .bottom))
                    )

                    LineMark(
                        x: .value("Hour", point.hour),
                        y: .value("Sun", point.elevation)
                    )
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .foregroundStyle(H2Theme.pop(BuddyPlace.prayer.tint))
                }

                ForEach(markers) { marker in
                    PointMark(
                        x: .value("Hour", marker.hour),
                        y: .value("Sun", marker.elevation)
                    )
                    .symbolSize(marker.isNext ? 90 : 45)
                    .foregroundStyle(marker.isNext ? .white : marker.tint)
                }

                if isToday {
                    PointMark(
                        x: .value("Now", nowHour),
                        y: .value("NowElevation", currentElevation)
                    )
                    .symbolSize(110)
                    .foregroundStyle(Color.yellow)
                }
            }
            .chartXScale(domain: 0...24)
            .chartYScale(domain: -1.1...1.15)
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18, 24]) { value in
                    AxisValueLabel {
                        if let hr = value.as(Int.self) {
                            Text(hr == 0 || hr == 24 ? "12a" : hr == 12 ? "12p" : hr < 12 ? "\(hr)a" : "\(hr - 12)p")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .chartXSelection(value: $selectedHour)
            .frame(height: 120)
        }
        .padding(12)
        .background(H2Theme.obsidianElevated.opacity(0.7), in: .rect(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - Qada Manager Sheet

struct QadaManagerSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @Binding var log: PrayerLog
    @State private var backlog = QadaStore.backlog()
    @State private var completedFlash: Prayer?

    var body: some View {
        let logMissed = FaithProMath.missedFromLog(log)
        let total = QadaStore.totalOwed(log: log)
        ToolPage(title: "To make up") {
            HalalCard {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.l("Qada tracker")).font(.caption.bold()).foregroundStyle(.secondary)
                        Text("\(total)").font(.system(size: 46, weight: .heavy, design: .rounded)).contentTransition(.numericText())
                    }
                    Spacer()
                    Image(systemName: total == 0 ? "checkmark.seal.fill" : "arrow.uturn.backward.circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(total == 0 ? .green : store.activeAccent.primary)
                }
                Text(store.l("Track missed prayers from your log and add any past prayers you want to gradually make up."))
                    .font(.caption).foregroundStyle(.secondary)
            }

            ForEach(Prayer.allCases) { prayer in
                let logCount = logMissed[prayer] ?? 0
                let backCount = backlog[prayer] ?? 0
                let owed = logCount + backCount
                HalalCard {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.l(prayer.title)).h2Heading()
                            Text("\(owed) \(store.l("remaining"))").font(.caption.bold()).foregroundStyle(owed > 0 ? .orange : .green)
                        }
                        Spacer()
                        Button {
                            var copy = log
                            if QadaStore.completeOne(prayer: prayer, log: &copy) {
                                log = copy
                                backlog = QadaStore.backlog()
                                H2Haptic.success()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { completedFlash = prayer }
                            }
                        } label: {
                            Label(store.l("Made up 1"), systemImage: "checkmark.circle.fill")
                                .font(.subheadline.bold())
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(owed > 0 ? Color.green : H2Theme.obsidianElevated, in: .capsule)
                                .foregroundStyle(owed > 0 ? .black : .secondary)
                        }
                        .buttonStyle(.h2Press)
                        .disabled(owed == 0)
                    }
                    HStack(spacing: 8) {
                        Text(store.l("Add backlog:")).font(.caption).foregroundStyle(.secondary)
                        ForEach([1, 5, 30], id: \.self) { delta in
                            Button("+\(delta)") {
                                QadaStore.setBacklog(prayer, count: backCount + delta)
                                backlog = QadaStore.backlog()
                                H2Haptic.tap()
                            }
                            .font(.caption.bold())
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(H2Theme.primaryText.opacity(0.1), in: .capsule)
                            .buttonStyle(.plain)
                        }
                        if backCount > 0 {
                            Spacer()
                            Button("-1") {
                                QadaStore.setBacklog(prayer, count: max(0, backCount - 1))
                                backlog = QadaStore.backlog()
                            }
                            .font(.caption.bold()).foregroundStyle(.secondary)
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 30-Day Prayer Consistency Heatmap

struct PrayerConsistencyHeatmap: View {
    @EnvironmentObject private var store: AppDataStore
    let log: PrayerLog
    @Binding var selectedDay: Date

    var body: some View {
        let cells = FaithProMath.monthlyGrid(log: log, days: 30)
        let fullDays = cells.filter { $0.completed == 5 }.count
        let totalDone = cells.reduce(0) { $0 + $1.completed }
        let activeDays = max(1, cells.filter { !$0.paused }.count * 5)
        let rate = Int((Double(totalDone) / Double(activeDays) * 100).rounded())

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.l("30-day consistency")).font(.subheadline.bold())
                Spacer()
                Text("\(rate)% · \(fullDays)/30 \(store.l("full days"))").font(.caption.bold()).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 10), spacing: 5) {
                ForEach(cells) { cell in
                    let isSelected = Calendar.current.isDate(cell.date, inSameDayAs: selectedDay)
                    Button { selectedDay = cell.date; H2Haptic.tap() } label: {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(color(for: cell))
                            .frame(height: 24)
                            .overlay {
                                Text("\(Calendar.current.component(.day, from: cell.date))")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(cell.completed >= 4 ? .black : H2Theme.primaryText.opacity(0.8))
                            }
                            .overlay {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(store.activeAccent.primary, lineWidth: 2)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(cell.date.formatted(date: .abbreviated, time: .omitted)), \(cell.completed)/5")
                }
            }
        }
        .padding(12)
        .background(H2Theme.obsidianElevated.opacity(0.65), in: .rect(cornerRadius: 18, style: .continuous))
    }

    private func color(for cell: FaithProMath.DayConsistency) -> Color {
        if cell.paused { return .purple.opacity(0.35) }
        switch cell.completed {
        case 5: return .green
        case 4: return .mint.opacity(0.85)
        case 3: return .yellow.opacity(0.65)
        case 1, 2: return .orange.opacity(0.55)
        default: return H2Theme.primaryText.opacity(0.08)
        }
    }
}

// MARK: - Guided Adhkar Swipe Deck

struct AdhkarDeckView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    enum DeckSet: String, CaseIterable, Identifiable {
        case morning, evening, afterPrayer, sleep
        var id: String { rawValue }
        var title: String {
            switch self {
            case .morning: "Morning"
            case .evening: "Evening"
            case .afterPrayer: "After prayer"
            case .sleep: "Before sleep"
            }
        }
    }

    struct DhikrCard: Identifiable {
        let id: String
        let title: String
        let arabic: String
        let latin: String
        let meaning: String
        let target: Int
        let source: String
    }

    @State private var chosenSet = DeckSet.morning
    @State private var index = 0
    @State private var taps = 0
    @State private var burst = false

    private var cards: [DhikrCard] {
        let islamic = SavedPrayer.of(.islamic)
        func fromSaved(_ group: String, filter: (SavedPrayer) -> Bool = { _ in true }, defaultTarget: Int = 1) -> [DhikrCard] {
            islamic.filter { $0.group == group && filter($0) }.map { item in
                let target = item.title.localizedCaseInsensitiveContains("three") ? 3 : defaultTarget
                return DhikrCard(id: item.id, title: item.title, arabic: item.original, latin: item.latin, meaning: item.meaning, target: target, source: item.source)
            }
        }
        switch chosenSet {
        case .morning:
            return fromSaved("Morning & evening", filter: { $0.id != "sleep" }) + [
                DhikrCard(id: "morning-tasbih", title: "SubhanAllahi wa bihamdihi", arabic: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", latin: "SubhanAllahi wa bihamdihi", meaning: "Glory and praise be to Allah.", target: 100, source: "Bukhari, Muslim")
            ]
        case .evening:
            return fromSaved("Morning & evening", filter: { $0.id != "wake" && $0.id != "sleep" }) + [
                DhikrCard(id: "evening-istighfar", title: "Astaghfirullah", arabic: "أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ", latin: "Astaghfirullaha al-'Azim wa atubu ilayh", meaning: "I seek forgiveness from Allah the Almighty and turn to Him.", target: 3, source: "Abu Dawud, Tirmidhi")
            ]
        case .afterPrayer:
            return [
                DhikrCard(id: "ap-astaghfir", title: "Seek forgiveness (3x)", arabic: "أَسْتَغْفِرُ اللَّهَ", latin: "Astaghfirullah", meaning: "I ask Allah for forgiveness.", target: 3, source: "Muslim"),
                DhikrCard(id: "ap-salam", title: "Peace after prayer", arabic: "اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالْإِكْرَامِ", latin: "Allahumma antas-salam wa minkas-salam, tabarakta ya Dhal-Jalali wal-Ikram", meaning: "O Allah, You are Peace and from You comes peace. Blessed are You, O Possessor of Majesty and Honour.", target: 1, source: "Muslim"),
                DhikrCard(id: "ap-subhan", title: "SubhanAllah", arabic: "سُبْحَانَ اللَّهِ", latin: "SubhanAllah", meaning: "Glory be to Allah.", target: 33, source: "Bukhari, Muslim"),
                DhikrCard(id: "ap-hamd", title: "Alhamdulillah", arabic: "الْحَمْدُ لِلَّهِ", latin: "Alhamdulillah", meaning: "All praise belongs to Allah.", target: 33, source: "Bukhari, Muslim"),
                DhikrCard(id: "ap-akbar", title: "Allahu Akbar", arabic: "اللَّهُ أَكْبَرُ", latin: "Allahu Akbar", meaning: "Allah is the Greatest.", target: 34, source: "Bukhari, Muslim")
            ]
        case .sleep:
            let base = islamic.filter { $0.id == "sleep" }.map {
                DhikrCard(id: $0.id, title: $0.title, arabic: $0.original, latin: $0.latin, meaning: $0.meaning, target: 1, source: $0.source)
            }
            return base + [
                DhikrCard(id: "sleep-33", title: "Tasbih before sleep", arabic: "سُبْحَانَ اللَّهِ (33) · الْحَمْدُ لِلَّهِ (33) · اللَّهُ أَكْبَرُ (34)", latin: "SubhanAllah, Alhamdulillah, Allahu Akbar", meaning: "A gift better than a helper.", target: 33, source: "Bukhari, Muslim")
            ]
        }
    }

    var body: some View {
        let deck = cards
        let safeIndex = min(index, max(0, deck.count - 1))
        let card = deck[safeIndex]
        let progress = Double(min(taps, card.target)) / Double(max(1, card.target))

        ToolPage(title: "Guided Adhkar") {
            PillPicker(
                selection: Binding(get: { chosenSet }, set: { chosenSet = $0; index = 0; taps = 0 }),
                options: DeckSet.allCases.map { ($0, store.l($0.title)) }
            )
            .padding(.horizontal)

            HalalCard {
                HStack {
                    Text("\(safeIndex + 1) / \(deck.count)").font(.caption.bold()).foregroundStyle(.secondary)
                    Spacer()
                    Text(store.l(card.title)).font(.subheadline.bold()).foregroundStyle(store.activeAccent.primary)
                }

                Text(card.arabic)
                    .font(.custom(ReaderView.quranFont, size: 28))
                    .lineSpacing(12)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .environment(\.layoutDirection, .leftToRight)
                    .padding(.vertical, 6)

                if !card.latin.isEmpty {
                    Text(card.latin).font(.subheadline.italic()).foregroundStyle(.secondary)
                }
                Text(card.meaning).font(.subheadline)
                Text(card.source).font(.caption).foregroundStyle(.secondary)
            }

            Button {
                taps += 1
                if taps >= card.target {
                    H2Haptic.success()
                    if !reducesMotion { withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { burst = true } }
                    Task {
                        try? await Task.sleep(for: .milliseconds(380))
                        burst = false
                        if safeIndex + 1 < deck.count {
                            withAnimation(.snappy) { index = safeIndex + 1; taps = 0 }
                        }
                    }
                } else {
                    H2Haptic.bead()
                }
            } label: {
                ZStack {
                    Circle().stroke(H2Theme.primaryText.opacity(0.14), lineWidth: 12)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(store.activeAccent.primary, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.snappy(duration: 0.2), value: progress)
                    VStack(spacing: 4) {
                        Text("\(min(taps, card.target)) / \(card.target)")
                            .font(.system(size: 32, weight: .heavy, design: .rounded))
                            .contentTransition(.numericText())
                        Text(store.l(taps >= card.target ? "Completed" : "Tap to count"))
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 170, height: 170)
                .scaleEffect(burst ? 1.07 : 1)
                .shadow(color: burst ? store.activeAccent.primary.opacity(0.45) : .clear, radius: 22)
            }
            .buttonStyle(.h2Press)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)

            HStack(spacing: 12) {
                Button {
                    if safeIndex > 0 { withAnimation(.snappy) { index = safeIndex - 1; taps = 0 } }
                } label: {
                    Label(store.l("Previous"), systemImage: "chevron.backward")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.bordered).disabled(safeIndex == 0)

                Button {
                    if safeIndex + 1 < deck.count { withAnimation(.snappy) { index = safeIndex + 1; taps = 0 } }
                } label: {
                    Label(store.l("Next"), systemImage: "chevron.forward")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent).tint(store.activeAccent.primary).disabled(safeIndex + 1 >= deck.count)
            }
            .padding(.horizontal)
        }
    }
}

// MARK: - 99 Names of Allah

struct AsmaUlHusnaItem: Identifiable, Hashable {
    let number: Int
    let arabic: String
    let transliteration: String
    let meaning: String
    var id: Int { number }

    static let all: [AsmaUlHusnaItem] = [
        .init(number: 1, arabic: "ٱلرَّحْمَـٰنُ", transliteration: "Ar-Rahman", meaning: "The Most Compassionate"),
        .init(number: 2, arabic: "ٱلرَّحِيمُ", transliteration: "Ar-Rahim", meaning: "The Most Merciful"),
        .init(number: 3, arabic: "ٱلْمَلِكُ", transliteration: "Al-Malik", meaning: "The Sovereign King"),
        .init(number: 4, arabic: "ٱلْقُدُّوسُ", transliteration: "Al-Quddus", meaning: "The Most Sacred"),
        .init(number: 5, arabic: "ٱلسَّلَامُ", transliteration: "As-Salam", meaning: "The Source of Peace"),
        .init(number: 6, arabic: "ٱلْمُؤْمِنُ", transliteration: "Al-Mu'min", meaning: "The Granter of Security"),
        .init(number: 7, arabic: "ٱلْمُهَيْمِنُ", transliteration: "Al-Muhaymin", meaning: "The Guardian & Overseer"),
        .init(number: 8, arabic: "ٱلْعَزِيزُ", transliteration: "Al-Aziz", meaning: "The Almighty"),
        .init(number: 9, arabic: "ٱلْجَبَّارُ", transliteration: "Al-Jabbar", meaning: "The Compeller & Restorer"),
        .init(number: 10, arabic: "ٱلْمُتَكَبِّرُ", transliteration: "Al-Mutakabbir", meaning: "The Supreme in Greatness"),
        .init(number: 11, arabic: "ٱلْخَالِقُ", transliteration: "Al-Khaliq", meaning: "The Creator"),
        .init(number: 12, arabic: "ٱلْبَارِئُ", transliteration: "Al-Bari'", meaning: "The Maker from Nothing"),
        .init(number: 13, arabic: "ٱلْمُصَوِّرُ", transliteration: "Al-Musawwir", meaning: "The Fashioner of Forms"),
        .init(number: 14, arabic: "ٱلْغَفَّارُ", transliteration: "Al-Ghaffar", meaning: "The Repeatedly Forgiving"),
        .init(number: 15, arabic: "ٱلْقَهَّارُ", transliteration: "Al-Qahhar", meaning: "The All-Subduer"),
        .init(number: 16, arabic: "ٱلْوَهَّابُ", transliteration: "Al-Wahhab", meaning: "The Supreme Bestower"),
        .init(number: 17, arabic: "ٱلرَّزَّاقُ", transliteration: "Ar-Razzaq", meaning: "The Total Provider"),
        .init(number: 18, arabic: "ٱلْفَتَّاحُ", transliteration: "Al-Fattah", meaning: "The Opener & Judge"),
        .init(number: 19, arabic: "ٱلْعَلِيمُ", transliteration: "Al-Alim", meaning: "The All-Knowing"),
        .init(number: 20, arabic: "ٱلْقَابِضُ", transliteration: "Al-Qabid", meaning: "The Withholder"),
        .init(number: 21, arabic: "ٱلْبَاسِطُ", transliteration: "Al-Basit", meaning: "The Expander"),
        .init(number: 22, arabic: "ٱلْخَافِضُ", transliteration: "Al-Khafid", meaning: "The Reducer"),
        .init(number: 23, arabic: "ٱلرَّافِعُ", transliteration: "Ar-Rafi'", meaning: "The Exalter"),
        .init(number: 24, arabic: "ٱلْمُعِزُّ", transliteration: "Al-Mu'izz", meaning: "The Honourer"),
        .init(number: 25, arabic: "ٱلْمُذِلُّ", transliteration: "Al-Mudhill", meaning: "The Humbler"),
        .init(number: 26, arabic: "ٱلسَّمِيعُ", transliteration: "As-Sami'", meaning: "The All-Hearing"),
        .init(number: 27, arabic: "ٱلْبَصِيرُ", transliteration: "Al-Basir", meaning: "The All-Seeing"),
        .init(number: 28, arabic: "ٱلْحَكَمُ", transliteration: "Al-Hakam", meaning: "The Impartial Judge"),
        .init(number: 29, arabic: "ٱلْعَدْلُ", transliteration: "Al-Adl", meaning: "The Utterly Just"),
        .init(number: 30, arabic: "ٱللَّطِيفُ", transliteration: "Al-Latif", meaning: "The Subtle & Most Kind"),
        .init(number: 31, arabic: "ٱلْخَبِيرُ", transliteration: "Al-Khabir", meaning: "The All-Aware"),
        .init(number: 32, arabic: "ٱلْحَلِيمُ", transliteration: "Al-Halim", meaning: "The Most Forbearing"),
        .init(number: 33, arabic: "ٱلْعَظِيمُ", transliteration: "Al-Azim", meaning: "The Magnificent"),
        .init(number: 34, arabic: "ٱلْغَفُورُ", transliteration: "Al-Ghafur", meaning: "The Forgiving"),
        .init(number: 35, arabic: "ٱلشَّكُورُ", transliteration: "Ash-Shakur", meaning: "The Most Appreciative"),
        .init(number: 36, arabic: "ٱلْعَلِيُّ", transliteration: "Al-Aliyy", meaning: "The Most High"),
        .init(number: 37, arabic: "ٱلْكَبِيرُ", transliteration: "Al-Kabir", meaning: "The Greatest"),
        .init(number: 38, arabic: "ٱلْحَفِيظُ", transliteration: "Al-Hafiz", meaning: "The Preserver"),
        .init(number: 39, arabic: "ٱلْمُقِيتُ", transliteration: "Al-Muqit", meaning: "The Sustainer"),
        .init(number: 40, arabic: "ٱلْحَسِيبُ", transliteration: "Al-Hasib", meaning: "The Reckoner"),
        .init(number: 41, arabic: "ٱلْجَلِيلُ", transliteration: "Al-Jalil", meaning: "The Majestic"),
        .init(number: 42, arabic: "ٱلْكَرِيمُ", transliteration: "Al-Karim", meaning: "The Most Generous"),
        .init(number: 43, arabic: "ٱلرَّقِيبُ", transliteration: "Ar-Raqib", meaning: "The Watchful"),
        .init(number: 44, arabic: "ٱلْمُجِيبُ", transliteration: "Al-Mujib", meaning: "The Responsive"),
        .init(number: 45, arabic: "ٱلْوَاسِعُ", transliteration: "Al-Wasi'", meaning: "The All-Encompassing"),
        .init(number: 46, arabic: "ٱلْحَكِيمُ", transliteration: "Al-Hakim", meaning: "The All-Wise"),
        .init(number: 47, arabic: "ٱلْوَدُودُ", transliteration: "Al-Wadud", meaning: "The Most Loving"),
        .init(number: 48, arabic: "ٱلْمَجِيدُ", transliteration: "Al-Majid", meaning: "The Glorious"),
        .init(number: 49, arabic: "ٱلْبَاعِثُ", transliteration: "Al-Ba'ith", meaning: "The Resurrector"),
        .init(number: 50, arabic: "ٱلشَّهِيدُ", transliteration: "Ash-Shahid", meaning: "The Witness"),
        .init(number: 51, arabic: "ٱلْحَقُّ", transliteration: "Al-Haqq", meaning: "The Absolute Truth"),
        .init(number: 52, arabic: "ٱلْوَكِيلُ", transliteration: "Al-Wakil", meaning: "The Trustee & Disposer of Affairs"),
        .init(number: 53, arabic: "ٱلْقَوِيُّ", transliteration: "Al-Qawiyy", meaning: "The All-Strong"),
        .init(number: 54, arabic: "ٱلْمَتِينُ", transliteration: "Al-Matin", meaning: "The Firm & Steadfast"),
        .init(number: 55, arabic: "ٱلْوَلِيُّ", transliteration: "Al-Waliyy", meaning: "The Protecting Friend"),
        .init(number: 56, arabic: "ٱلْحَمِيدُ", transliteration: "Al-Hamid", meaning: "The Praiseworthy"),
        .init(number: 57, arabic: "ٱلْمُحْصِي", transliteration: "Al-Muhsi", meaning: "The Accounter"),
        .init(number: 58, arabic: "ٱلْمُبْدِئُ", transliteration: "Al-Mubdi'", meaning: "The Originator"),
        .init(number: 59, arabic: "ٱلْمُعِيدُ", transliteration: "Al-Mu'id", meaning: "The Restorer"),
        .init(number: 60, arabic: "ٱلْمُحْيِي", transliteration: "Al-Muhyi", meaning: "The Giver of Life"),
        .init(number: 61, arabic: "ٱلْمُمِيتُ", transliteration: "Al-Mumit", meaning: "The Creator of Death"),
        .init(number: 62, arabic: "ٱلْحَيُّ", transliteration: "Al-Hayy", meaning: "The Ever-Living"),
        .init(number: 63, arabic: "ٱلْقَيُّومُ", transliteration: "Al-Qayyum", meaning: "The Self-Subsisting"),
        .init(number: 64, arabic: "ٱلْوَاجِدُ", transliteration: "Al-Wajid", meaning: "The Perceiver & Finder"),
        .init(number: 65, arabic: "ٱلْمَاجِدُ", transliteration: "Al-Majid", meaning: "The Illustrious"),
        .init(number: 66, arabic: "ٱلْوَاحِدُ", transliteration: "Al-Wahid", meaning: "The One"),
        .init(number: 67, arabic: "ٱلْأَحَدُ", transliteration: "Al-Ahad", meaning: "The Unique"),
        .init(number: 68, arabic: "ٱلصَّمَدُ", transliteration: "As-Samad", meaning: "The Eternal Refuge"),
        .init(number: 69, arabic: "ٱلْقَادِرُ", transliteration: "Al-Qadir", meaning: "The All-Capable"),
        .init(number: 70, arabic: "ٱلْمُقْتَدِرُ", transliteration: "Al-Muqtadir", meaning: "The Omnipotent"),
        .init(number: 71, arabic: "ٱلْمُقَدِّمُ", transliteration: "Al-Muqaddim", meaning: "The Expediter"),
        .init(number: 72, arabic: "ٱلْمُؤَخِّرُ", transliteration: "Al-Mu'akhkhir", meaning: "The Delayer"),
        .init(number: 73, arabic: "ٱلْأَوَّلُ", transliteration: "Al-Awwal", meaning: "The First"),
        .init(number: 74, arabic: "ٱلْآخِرُ", transliteration: "Al-Akhir", meaning: "The Last"),
        .init(number: 75, arabic: "ٱلظَّاهِرُ", transliteration: "Az-Zahir", meaning: "The Manifest"),
        .init(number: 76, arabic: "ٱلْبَاطِنُ", transliteration: "Al-Batin", meaning: "The Hidden"),
        .init(number: 77, arabic: "ٱلْوَالِي", transliteration: "Al-Wali", meaning: "The Governor"),
        .init(number: 78, arabic: "ٱلْمُتَعَالِي", transliteration: "Al-Muta'ali", meaning: "The Most Exalted"),
        .init(number: 79, arabic: "ٱلْبَرُّ", transliteration: "Al-Barr", meaning: "The Source of Goodness"),
        .init(number: 80, arabic: "ٱلتَّوَّابُ", transliteration: "At-Tawwab", meaning: "The Accepter of Repentance"),
        .init(number: 81, arabic: "ٱلْمُنْتَقِمُ", transliteration: "Al-Muntaqim", meaning: "The Avenger"),
        .init(number: 82, arabic: "ٱلْعَفُوُّ", transliteration: "Al-Afuww", meaning: "The Pardoner"),
        .init(number: 83, arabic: "ٱلرَّؤُوفُ", transliteration: "Ar-Ra'uf", meaning: "The Most Kind"),
        .init(number: 84, arabic: "مَالِكُ ٱلْمُلْكِ", transliteration: "Malik-ul-Mulk", meaning: "Owner of All Sovereignty"),
        .init(number: 85, arabic: "ذُو ٱلْجَلَالِ وَٱلْإِكْرَامِ", transliteration: "Dhul-Jalali wal-Ikram", meaning: "Lord of Majesty & Generosity"),
        .init(number: 86, arabic: "ٱلْمُقْسِطُ", transliteration: "Al-Muqsit", meaning: "The Equitable"),
        .init(number: 87, arabic: "ٱلْجَامِعُ", transliteration: "Al-Jami'", meaning: "The Gatherer"),
        .init(number: 88, arabic: "ٱلْغَنِيُّ", transliteration: "Al-Ghaniyy", meaning: "The Self-Sufficient"),
        .init(number: 89, arabic: "ٱلْمُغْنِي", transliteration: "Al-Mughni", meaning: "The Enricher"),
        .init(number: 90, arabic: "ٱلْمَانِعُ", transliteration: "Al-Mani'", meaning: "The Preventer"),
        .init(number: 91, arabic: "ٱلضَّارُّ", transliteration: "Ad-Darr", meaning: "The Distresser"),
        .init(number: 92, arabic: "ٱلنَّافِعُ", transliteration: "An-Nafi'", meaning: "The Propitious"),
        .init(number: 93, arabic: "ٱلنُّورُ", transliteration: "An-Nur", meaning: "The Light"),
        .init(number: 94, arabic: "ٱلْهَادِي", transliteration: "Al-Hadi", meaning: "The Guide"),
        .init(number: 95, arabic: "ٱلْبَدِيعُ", transliteration: "Al-Badi'", meaning: "The Incomparable Originator"),
        .init(number: 96, arabic: "ٱلْبَاقِي", transliteration: "Al-Baqi", meaning: "The Everlasting"),
        .init(number: 97, arabic: "ٱلْوَارِثُ", transliteration: "Al-Warith", meaning: "The Inheritor"),
        .init(number: 98, arabic: "ٱلرَّشِيدُ", transliteration: "Ar-Rashid", meaning: "The Guide to the Right Path"),
        .init(number: 99, arabic: "ٱلصَّبُورُ", transliteration: "As-Sabur", meaning: "The Most Patient")
    ]
}

struct AsmaUlHusnaView: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage("h2_asma_favs_v1") private var favs = ""
    @State private var search = ""
    @State private var onlyFavs = false

    var body: some View {
        let favSet = Set(favs.split(separator: ",").compactMap { Int($0) })
        let items = AsmaUlHusnaItem.all.filter { item in
            let matchSearch = search.isEmpty || "\(item.number) \(item.arabic) \(item.transliteration) \(item.meaning)".localizedCaseInsensitiveContains(search)
            return matchSearch && (!onlyFavs || favSet.contains(item.number))
        }
        ToolPage(title: "99 Names of Allah") {
            HStack(spacing: 10) {
                TextField(store.l("Search"), text: $search)
                    .font(.headline)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 50)
                    .background(H2Theme.obsidianElevated, in: .capsule)
                Button {
                    onlyFavs.toggle()
                    H2Haptic.tap()
                } label: {
                    Image(systemName: onlyFavs ? "heart.fill" : "heart")
                        .font(.headline)
                        .foregroundStyle(onlyFavs ? .black : .pink)
                        .frame(width: 50, height: 50)
                        .background(onlyFavs ? AnyShapeStyle(Color.pink) : AnyShapeStyle(H2Theme.obsidianElevated), in: .circle)
                }
                .buttonStyle(.h2Press)
            }
            .padding(.horizontal)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(items) { item in
                    let liked = favSet.contains(item.number)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("#\(item.number)").font(.caption.bold()).foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                let next = liked ? favSet.subtracting([item.number]) : favSet.union([item.number])
                                favs = next.sorted().map(String.init).joined(separator: ",")
                                H2Haptic.tap()
                            } label: {
                                Image(systemName: liked ? "heart.fill" : "heart")
                                    .font(.caption.bold())
                                    .foregroundStyle(.pink)
                            }
                            .buttonStyle(.plain)
                        }
                        Text(item.arabic)
                            .font(.custom(ReaderView.quranFont, size: 28))
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .environment(\.layoutDirection, .leftToRight)
                        Text(item.transliteration).font(.system(.headline, design: .rounded, weight: .heavy))
                        Text(item.meaning).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, minHeight: 145, alignment: .topLeading)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 24, style: .continuous))
                }
            }
            .padding(.horizontal)
        }
    }
}

// MARK: - Hijri Calendar & Sunnah Fasting Tracker

struct SunnahFastingView: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage("h2_fasting_days_v1") private var fastedRaw = ""
    @State private var monthOffset = 0
    @State private var selectedDay: Date = Calendar.current.startOfDay(for: Date())

    private var fastedSet: Set<String> { Set(fastedRaw.split(separator: ",").map(String.init)) }

    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let monthAnchor = cal.date(byAdding: .month, value: monthOffset, to: today) ?? today
        let monthDays = daysInMonth(monthAnchor, calendar: cal)
        let reasonsToday = FaithProMath.sunnahFastingReasons(on: today)
        let eventsToday = FaithProMath.islamicDayEvents(on: today)
        let todayKey = PrayerLog.key(today)
        let fastedToday = fastedSet.contains(todayKey)
        let yearPrefix = "\(cal.component(.year, from: today))-"
        let yearlyTotal = fastedSet.filter { $0.hasPrefix(yearPrefix) }.count

        let gregorianFull = today.formatted(.dateTime.weekday(.wide).month(.wide).day().year().locale(store.activeAppLocale))
        let hijriToday = FaithProMath.shiftedHijriDate(today).formatted(Date.FormatStyle(date: .long, time: .omitted, calendar: FaithProMath.hijriCalendar()).locale(store.activeAppLocale))

        let inspectedKey = PrayerLog.key(selectedDay)
        let inspectedReasons = FaithProMath.sunnahFastingReasons(on: selectedDay)
        let inspectedEvents = FaithProMath.islamicDayEvents(on: selectedDay)
        let inspectedFasted = fastedSet.contains(inspectedKey)
        let inspectedHijri = FaithProMath.shiftedHijriDate(selectedDay).formatted(Date.FormatStyle(date: .long, time: .omitted, calendar: FaithProMath.hijriCalendar()).locale(store.activeAppLocale))

        ToolPage(title: "Fasting & Hijri") {
            HalalCard {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(gregorianFull)
                            .font(.caption.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                        Text(hijriToday)
                            .font(.system(.title3, design: .rounded, weight: .heavy))
                        Text("\(yearlyTotal) \(store.l("days fasted this year"))")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        toggleDay(todayKey)
                    } label: {
                        Label(store.l(fastedToday ? "Fasted today" : "Log fast"), systemImage: fastedToday ? "moon.fill" : "plus.circle.fill")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .background(fastedToday ? Color.mint : store.activeAccent.primary, in: .capsule)
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.h2Press)
                }
                if !reasonsToday.isEmpty || !eventsToday.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(reasonsToday) { reason in
                                Label(store.l(reason.title), systemImage: "sparkles")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(.mint.opacity(0.2), in: .capsule)
                                    .foregroundStyle(.mint)
                            }
                            ForEach(eventsToday, id: \.self) { ev in
                                Label(store.l(ev), systemImage: "moon.stars.fill")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(store.activeAccent.primary.opacity(0.2), in: .capsule)
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                        }
                    }
                }
            }

            HalalCard {
                HStack {
                    Button { monthOffset -= 1 } label: { Image(systemName: "chevron.backward").frame(width: 38, height: 38).background(H2Theme.primaryText.opacity(0.08), in: .circle) }
                    Spacer()
                    Text(monthAnchor.formatted(.dateTime.month(.wide).year().locale(store.activeAppLocale))).h2Heading()
                    Spacer()
                    Button { monthOffset += 1 } label: { Image(systemName: "chevron.forward").frame(width: 38, height: 38).background(H2Theme.primaryText.opacity(0.08), in: .circle) }
                }
                .buttonStyle(.plain)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(monthDays, id: \.self) { day in
                        let k = PrayerLog.key(day)
                        let didFast = fastedSet.contains(k)
                        let reasons = FaithProMath.sunnahFastingReasons(on: day)
                        let hijriDay = FaithProMath.hijriCalendar().component(.day, from: FaithProMath.shiftedHijriDate(day))
                        let isSelected = cal.isDate(day, inSameDayAs: selectedDay)
                        Button {
                            selectedDay = cal.startOfDay(for: day)
                            H2Haptic.tap()
                        } label: {
                            VStack(spacing: 1) {
                                Text("\(cal.component(.day, from: day))").font(.system(.subheadline, design: .rounded, weight: .heavy))
                                Text("\(hijriDay)").font(.system(size: 9, weight: .medium)).opacity(0.7)
                            }
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .foregroundStyle(didFast ? .black : H2Theme.primaryText)
                            .background(
                                didFast ? AnyShapeStyle(Color.mint)
                                : !reasons.isEmpty ? AnyShapeStyle(Color.mint.opacity(0.16))
                                : AnyShapeStyle(H2Theme.primaryText.opacity(0.05)),
                                in: .rect(cornerRadius: 12)
                            )
                            .overlay {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 12).stroke(Color.white, lineWidth: 2)
                                } else if cal.isDateInToday(day) {
                                    RoundedRectangle(cornerRadius: 12).stroke(store.activeAccent.primary, lineWidth: 2)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text(store.l("Green-tinted days are Sunnah fasts (Mon, Thu, White Days 13-15, Ramadan, Ashura, Arafah). Tap any day to inspect or toggle fasting."))
                    .font(.caption).foregroundStyle(.secondary)
            }

            HalalCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(selectedDay.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().year().locale(store.activeAppLocale)))
                            .font(.subheadline.bold())
                        Text(inspectedHijri)
                            .font(.caption)
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    Spacer()
                    Button {
                        toggleDay(inspectedKey)
                    } label: {
                        Label(inspectedFasted ? "Fasted ✓" : "Mark Fasted", systemImage: inspectedFasted ? "checkmark.circle.fill" : "moon.fill")
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(inspectedFasted ? Color.mint : H2Theme.obsidianElevated, in: .capsule)
                            .foregroundStyle(inspectedFasted ? .black : H2Theme.primaryText)
                    }
                    .buttonStyle(.plain)
                }
                if !inspectedReasons.isEmpty || !inspectedEvents.isEmpty {
                    Text((inspectedReasons.map(\.title) + inspectedEvents).joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func toggleDay(_ key: String) {
        var next = fastedSet
        if next.contains(key) { next.remove(key) } else { next.insert(key); H2Haptic.success() }
        fastedRaw = next.sorted().joined(separator: ",")
    }

    private func daysInMonth(_ anchor: Date, calendar: Calendar) -> [Date] {
        guard let range = calendar.range(of: .day, in: .month, for: anchor),
              let first = calendar.date(from: calendar.dateComponents([.year, .month], from: anchor)) else { return [] }
        return range.compactMap { day -> Date? in
            calendar.date(byAdding: .day, value: day - 1, to: first)
        }
    }
}

// MARK: - Quran Khatmah Card, Bookmarks Sheet & Recitation Waveform

struct QuranKhatmahCard: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage("h2_quran_khatmah_days_v1") private var goalDays = 30
    let surahNumber: Int
    let verseNumber: Int
    let onOpenJuz: (Int, Int) -> Void
    @State private var expanded = false

    var body: some View {
        let globalPos = max(1, QuranSurah.position(max(1, surahNumber), max(1, verseNumber)))
        let juz = FaithProMath.juzNumber(surah: max(1, surahNumber), verse: max(1, verseNumber))
        let page = FaithProMath.estimatedPage(globalVerse: globalPos)
        let pct = min(1, Double(globalPos) / Double(FaithProMath.totalQuranVerses))
        let dailyPages = FaithProMath.dailyPagesForKhatmah(remainingPages: max(0, 604 - page), targetDays: goalDays)

        HalalCard {
            Button { withAnimation(.snappy) { expanded.toggle() } } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().stroke(.green.opacity(0.2), lineWidth: 5)
                        Circle().trim(from: 0, to: pct).stroke(Color.green, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                        Text("\(Int((pct * 100).rounded()))%").font(.system(size: 11, weight: .heavy, design: .rounded))
                    }
                    .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Khatmah planner")).font(.system(.headline, design: .rounded, weight: .heavy))
                        Text("\(store.l("Juz")) \(juz)/30 · \(store.l("Page")) \(page)/604 · ~\(dailyPages) \(store.l("pages/day"))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption.bold()).foregroundStyle(.secondary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if expanded {
                Picker(store.l("Target"), selection: $goalDays) {
                    Text("15d").tag(15)
                    Text("30d").tag(30)
                    Text("60d").tag(60)
                    Text("90d").tag(90)
                }
                .pickerStyle(.segmented)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                    ForEach(FaithProMath.juzStarts, id: \.juz) { item in
                        let passed = item.juz < juz
                        let current = item.juz == juz
                        Button { onOpenJuz(item.surah, item.verse) } label: {
                            Text("\(item.juz)")
                                .font(.system(.caption, design: .rounded, weight: .heavy))
                                .frame(maxWidth: .infinity, minHeight: 32)
                                .foregroundStyle(current ? .black : H2Theme.primaryText)
                                .background(
                                    current ? AnyShapeStyle(Color.green)
                                    : passed ? AnyShapeStyle(Color.green.opacity(0.25))
                                    : AnyShapeStyle(H2Theme.primaryText.opacity(0.08)),
                                    in: .rect(cornerRadius: 10)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct QuranBookmarksSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("h2_verse_marks_v1") private var marks = ""
    let onSelect: (QuranSurah, Int) -> Void

    private struct BookmarkEntry: Identifiable {
        let raw: String
        let surah: QuranSurah
        let verse: Int
        var id: String { raw }
    }

    private var entries: [BookmarkEntry] {
        marks.split(separator: ",").map(String.init).compactMap { token in
            guard token.hasPrefix("Q") else { return nil }
            let parts = token.dropFirst().split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2, let surah = QuranSurah.all.first(where: { $0.n == parts[0] }) else { return nil }
            return BookmarkEntry(raw: token, surah: surah, verse: parts[1])
        }
    }

    var body: some View {
        ToolPage(title: "Bookmarks") {
            if entries.isEmpty {
                HalalCard {
                    Text(store.l("Long-press any verse while reading to add a bookmark."))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            } else {
                ForEach(entries) { entry in
                    HalalCard {
                        Button {
                            onSelect(entry.surah, entry.verse)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(entry.surah.t) · \(store.l("Verse")) \(entry.verse)")
                                        .font(.system(.headline, design: .rounded, weight: .heavy))
                                    if entry.surah.v.indices.contains(entry.verse - 1) {
                                        Text(entry.surah.v[entry.verse - 1])
                                            .font(.caption).lineLimit(1).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.forward").font(.caption.bold()).foregroundStyle(.secondary)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct RecitationWaveformView: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let isPlaying: Bool
    let tint: Color

    var body: some View {
        if isPlaying && !reducesMotion {
            TimelineView(.animation(minimumInterval: 0.08)) { ctx in
                bars(phase: ctx.date.timeIntervalSinceReferenceDate)
            }
        } else {
            bars(phase: 0)
        }
    }

    private func bars(phase: Double) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { index in
                let raw = isPlaying ? abs(sin(phase * 4.5 + Double(index) * 0.95)) : 0.25
                let h = 6 + raw * 16
                Capsule()
                    .fill(tint)
                    .frame(width: 3, height: h)
            }
        }
        .frame(height: 24)
        .accessibilityHidden(true)
    }
}
