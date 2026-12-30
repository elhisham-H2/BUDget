import Charts
import SwiftUI
import UserNotifications

/// How one day felt. Kept with the other health details: encrypted & only on this device.
struct CycleNote: Codable, Equatable, Sendable, Identifiable {
    var day: Date
    /// 0 is none, 4 is heavy.
    var flow = 0
    var signs: Set<String> = []
    var note = ""
    var id: Date { day }
    var isEmpty: Bool { flow == 0 && signs.isEmpty && note.isEmpty }

    static let flows = ["None", "Spotting", "Light", "Medium", "Heavy"]
    static let body = ["Cramps", "Headache", "Bloating", "Tender chest", "Back pain", "Acne", "Tired", "Nausea", "Cravings", "Poor sleep"]
    static let moods = ["Happy", "Calm", "Energetic", "Low", "Anxious", "Irritable", "Sensitive"]
}

enum CyclePhase: String, CaseIterable {
    case period, follicular, ovulation, luteal

    var title: String { switch self { case .period: "Period"; case .follicular: "Follicular"; case .ovulation: "Ovulation"; case .luteal: "Luteal" } }
    var tint: Color {
        switch self {
        case .period: Color(red: 1, green: 0.56, blue: 0.7)
        case .follicular: Color(red: 0.55, green: 0.94, blue: 0.69)
        case .ovulation: Color(red: 1, green: 0.79, blue: 0.24)
        case .luteal: Color(red: 0.72, green: 0.6, blue: 1)
        }
    }
    var about: String {
        switch self {
        case .period: "Day 1 is the first day of bleeding. Cramps and low energy are common."
        case .follicular: "Many people feel their energy come back."
        case .ovulation: "Around the middle. An egg is released, about two weeks before the next period."
        case .luteal: "The weeks before your period. PMS signs like bloating or low mood can show up."
        }
    }
}

enum CycleMath {
    struct Record: Identifiable, Equatable {
        var start: Date
        var end: Date?
        /// `nil` for the one that's still going.
        var length: Int?
        var id: Date { start }
        func periodDays(_ calendar: Calendar) -> Int? { end.flatMap { calendar.dateComponents([.day], from: start, to: $0).day }.map { $0 + 1 } }
    }
    struct Summary: Equatable { var average: Int, shortest: Int, longest: Int, period: Int, count: Int }
    struct PhaseWindow: Identifiable, Equatable {
        var phase: CyclePhase
        var startDay: Int
        var endDay: Int
        var id: CyclePhase { phase }
    }

    static func phaseWindows(for summary: Summary?) -> [PhaseWindow] {
        let length = max(15, summary?.average ?? 28)
        let period = min(length - 3, max(1, summary?.period ?? 5))
        let ovulation = max(period + 2, length - 13)
        let folStart = min(length, period + 1)
        let folEnd = max(folStart, ovulation - 2)
        let ovStart = max(folEnd + 1, ovulation - 1)
        let ovEnd = min(length, max(ovStart, ovulation + 1))
        let lutStart = min(length, ovEnd + 1)
        return [
            PhaseWindow(phase: .period, startDay: 1, endDay: period),
            PhaseWindow(phase: .follicular, startDay: folStart, endDay: folEnd),
            PhaseWindow(phase: .ovulation, startDay: ovStart, endDay: ovEnd),
            PhaseWindow(phase: .luteal, startDay: lutStart, endDay: length)
        ]
    }

    static func days(_ from: Date, _ to: Date, _ calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }

    /// Every cycle, newest first.
    static func records(_ data: HealthData, calendar: Calendar = .current) -> [Record] {
        let starts = Array(Set(data.periodStarts.map { calendar.startOfDay(for: $0) })).sorted()
        return starts.enumerated().map { index, start in
            let next = index + 1 < starts.count ? starts[index + 1] : nil
            return Record(start: start, end: data.periodEnds?[start], length: next.map { days(start, $0, calendar) })
        }
        .reversed()
    }

    /// Gaps outside 15 to 90 days are most likely a missed entry, so they don't count.
    static func summary(_ records: [Record], calendar: Calendar = .current) -> Summary? {
        let lengths = records.compactMap(\.length).filter { (15...90).contains($0) }
        guard let shortest = lengths.min(), let longest = lengths.max() else { return nil }
        let recent = lengths.prefix(6), periods = records.compactMap { $0.periodDays(calendar) }.prefix(6)
        return Summary(average: Int((Double(recent.reduce(0, +)) / Double(recent.count)).rounded()), shortest: shortest, longest: longest,
                       period: periods.isEmpty ? 5 : Int((Double(periods.reduce(0, +)) / Double(periods.count)).rounded()), count: lengths.count)
    }

    static func upcoming(_ records: [Record], count: Int = 3, calendar: Calendar = .current) -> [Date] {
        guard let last = records.first, let summary = summary(records, calendar: calendar) else { return [] }
        return (1...count).compactMap { calendar.date(byAdding: .day, value: summary.average * $0, to: last.start) }
    }

    /// An estimate from past dates. `nil` before the first period or far past the last one.
    static func phase(on day: Date, _ records: [Record], now: Date = Date(), calendar: Calendar = .current) -> (phase: CyclePhase, dayNumber: Int, isGuess: Bool)? {
        let day = calendar.startOfDay(for: day)
        guard let summary = summary(records, calendar: calendar) ?? (records.isEmpty ? nil : Summary(average: 28, shortest: 28, longest: 28, period: 5, count: 0)), let newest = records.first else { return nil }
        var start = newest.start, length = summary.average, end = newest.end, isGuess = false
        if let past = records.first(where: { $0.start <= day }), past != newest {
            (start, length, end) = (past.start, past.length ?? summary.average, past.end)
        } else if day < newest.start {
            return nil
        } else {
            let gone = days(newest.start, day, calendar)
            if gone >= summary.average, day > calendar.startOfDay(for: now) {
                start = calendar.date(byAdding: .day, value: gone / summary.average * summary.average, to: newest.start) ?? newest.start
                (end, isGuess) = (nil, true)
            }
        }
        let number = days(start, day, calendar) + 1
        let period = end.map { days(start, $0, calendar) + 1 } ?? summary.period
        let ovulation = max(period + 2, length - 13)
        let phase: CyclePhase = number <= period ? .period : number < ovulation - 1 ? .follicular : number <= ovulation + 1 ? .ovulation : .luteal
        return (phase, number, isGuess || day > calendar.startOfDay(for: now))
    }

    /// Times it's worth asking a doctor, from the dates alone.
    static func worthAsking(_ records: [Record], now: Date = Date(), calendar: Calendar = .current) -> String? {
        if let last = records.first, days(last.start, now, calendar) > 90 { return "It's been more than 90 days. A doctor can help you find out why." }
        if records.prefix(3).contains(where: { ($0.periodDays(calendar) ?? 0) > 8 }) { return "Bleeding for more than 8 days is worth telling a doctor about." }
        let lengths = records.prefix(6).compactMap(\.length)
        if lengths.count >= 3, lengths.filter({ $0 < 21 || $0 > 45 }).count >= 2 { return "A few of your cycles were shorter than 21 days or longer than 45. A doctor can tell you if that's normal for you." }
        return nil
    }

    static func common(_ notes: [CycleNote]) -> [(name: String, count: Int)] {
        Dictionary(notes.flatMap { $0.signs.map { ($0, 1) } }, uniquingKeysWith: +).map { ($0.key, $0.value) }.sorted { ($0.1, $1.0) > ($1.1, $0.0) }
    }

    static func symptomPhases(_ notes: [CycleNote], records: [Record], now: Date = Date(), calendar: Calendar = .current) -> [(name: String, count: Int, topPhase: CyclePhase?)] {
        var totals: [String: Int] = [:]
        var byPhase: [String: [CyclePhase: Int]] = [:]
        for note in notes {
            let phase = phase(on: note.day, records, now: now, calendar: calendar)?.phase
            for sign in note.signs {
                totals[sign, default: 0] += 1
                if let phase {
                    byPhase[sign, default: [:]][phase, default: 0] += 1
                }
            }
        }
        return totals
            .sorted { ($0.value, $1.key) > ($1.value, $0.key) }
            .map { sign, count in
                let top = byPhase[sign]?.max(by: { $0.value < $1.value })?.key
                return (name: sign, count: count, topPhase: top)
            }
    }

    @discardableResult
    static func quickToggleToday(data: inout HealthData, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let today = calendar.startOfDay(for: now)
        let currentRecords = records(data, calendar: calendar)
        if let newest = currentRecords.first,
           newest.end == nil,
           let elapsed = calendar.dateComponents([.day], from: newest.start, to: today).day,
           elapsed >= 0 && elapsed < 12 {
            var ends = data.periodEnds ?? [:]
            ends[newest.start] = today
            data.periodEnds = ends
            return false
        } else {
            data.periodStarts.removeAll { calendar.isDate($0, inSameDayAs: today) }
            data.periodStarts.append(today)
            return true
        }
    }

    static func removeStart(_ day: Date, from data: inout HealthData, calendar: Calendar = .current) {
        data.periodStarts.removeAll { calendar.isDate($0, inSameDayAs: day) }
        if var ends = data.periodEnds {
            for key in ends.keys where calendar.isDate(key, inSameDayAs: day) {
                ends.removeValue(forKey: key)
            }
            data.periodEnds = ends
        }
    }

    /// Plain words to show a doctor.
    static func report(_ data: HealthData, calendar: Calendar = .current) -> String {
        let records = records(data, calendar: calendar)
        var lines = ["Cycle history"]
        if let s = summary(records, calendar: calendar) { lines.append("Average cycle: \(s.average) days (shortest \(s.shortest), longest \(s.longest)). Average period: \(s.period) days.") }
        lines += records.map { "\($0.start.formatted(date: .abbreviated, time: .omitted)): cycle \($0.length.map { "\($0) days" } ?? "now"), period \($0.periodDays(calendar).map { "\($0) days" } ?? "not logged")" }
        let signs = common(data.cycleNotes ?? []).prefix(8).map { "\($0.name) (\($0.count))" }
        if !signs.isEmpty { lines.append("Most logged: " + signs.joined(separator: ", ")) }
        return lines.joined(separator: "\n")
    }
}

/// A day or two before, with nothing private on the Lock Screen.
enum CycleReminders {
    private static func id(_ account: UUID) -> String { "h2_cycle_\(account.uuidString)" }
    static func clear(_ account: UUID) async { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id(account)]) }

    static func refresh(_ data: HealthData, _ account: UUID, now: Date = Date()) async {
        await clear(account)
        guard data.parts.contains(.cycle), let before = data.cycleReminderDays, let next = CycleMath.upcoming(CycleMath.records(data)).first(where: { $0 > now }),
              let day = Calendar.current.date(byAdding: .day, value: -before, to: next), let date = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: day), date > now,
              await NotificationAndSecurityService.requestNotificationPermission() else { return }
        let content = UNMutableNotificationContent()
        content.title = "BUDget"
        content.body = H2L10n.t("A little reminder is waiting in Health.", language: H2L10n.currentLanguage)
        content.sound = .default
        let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id(account), content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
    }
}

// MARK: - Screens

struct CycleCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @State private var isOpen = false
    @State private var logging: CycleDay?

    var body: some View {
        let records = CycleMath.records(vault.data)
        let today = Calendar.current.startOfDay(for: Date())
        let activePeriodOpen = records.first.map { r in
            r.end == nil && CycleMath.days(r.start, today, .current) >= 0 && CycleMath.days(r.start, today, .current) < 12
        } ?? false
        let currentPhase = CycleMath.phase(on: today, records)?.phase

        HalalCard {
            HStack {
                HStack(spacing: 8) {
                    Text(store.l("Cycle")).h2Heading()
                    if let currentPhase {
                        Text(store.l(currentPhase.title))
                            .font(.caption2.weight(.heavy))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(currentPhase.tint.opacity(0.2), in: .capsule)
                            .foregroundStyle(currentPhase.tint)
                    }
                }
                Spacer()
                Button { logging = CycleDay(day: today) } label: { Label(store.l("Log today"), systemImage: "plus.circle.fill").font(.subheadline.bold()) }
                    .buttonStyle(.plain).foregroundStyle(CyclePhase.period.tint)
            }
            if records.isEmpty {
                Text(store.l("Add the first day of your last period to begin. Two dates are enough to guess the next one.")).font(.subheadline).foregroundStyle(.secondary)
                BringDataButton()
            } else {
                CycleRing(records: records)
            }
            Button {
                vault.change { _ = CycleMath.quickToggleToday(data: &$0) }
                Task { _ = await vault.remind() }
                H2Haptic.success()
            } label: {
                Label(
                    store.l(activePeriodOpen ? "Period ended today" : "Period started today"),
                    systemImage: activePeriodOpen ? "checkmark.circle.fill" : "drop.fill"
                )
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
            }
            .buttonStyle(.bordered)
            .tint(CyclePhase.period.tint)

            Button { isOpen = true } label: { Text(store.l("Calendar & every cycle")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8) }
                .buttonStyle(.borderedProminent).tint(CyclePhase.period.tint).foregroundStyle(.black)
        }
        .sheet(isPresented: $isOpen) { CycleView().h2Sheet(store) }
        .sheet(item: $logging) { CycleDayEditor(day: $0.day).h2Sheet(store) }
    }
}

struct CycleDay: Identifiable { var day: Date; var id: Date { day } }

/// Where today is in the cycle, as a ring in the colours of the four phases.
private struct CycleRing: View {
    @EnvironmentObject private var store: AppDataStore
    let records: [CycleMath.Record]

    var body: some View {
        let calendar = Calendar.current, today = CycleMath.phase(on: Date(), records)
        let summary = CycleMath.summary(records), length = max(summary?.average ?? 28, 1), number = today?.dayNumber ?? 1
        let start = records.first?.start ?? Date()
        VStack(spacing: 14) {
            ZStack {
                ForEach(0..<length, id: \.self) { index in
                    let phase = calendar.date(byAdding: .day, value: index, to: start).flatMap { CycleMath.phase(on: $0, records, now: .distantFuture)?.phase } ?? .follicular
                    Capsule()
                        .fill(phase.tint.opacity(index < number ? 1 : 0.28))
                        .frame(width: index + 1 == number ? 12 : 7, height: index + 1 == number ? 30 : 20)
                        .offset(y: -96)
                        .rotationEffect(.degrees(Double(index) / Double(length) * 360))
                }
                VStack(spacing: 0) {
                    Text(store.l("Day")).font(.headline).foregroundStyle(.secondary)
                    Text("\(number)").font(.system(size: 62, weight: .heavy, design: .rounded)).tracking(-2)
                    if let today { Text(store.l(today.phase.title)).font(.headline).foregroundStyle(today.phase.tint) }
                }
            }
            .frame(width: 224, height: 224)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            if let next = CycleMath.upcoming(records).first {
                let left = CycleMath.days(Date(), next, calendar)
                Text(left > 0 ? "\(store.l("Next one in about")) \(left) \(store.l(left == 1 ? "day" : "days"))" : left == 0 ? store.l("It could start today") : "\(-left) \(store.l(left == -1 ? "day later than usual" : "days later than usual"))")
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                if let summary, summary.longest - summary.shortest > 7 { Text(store.l("Your dates vary a lot, so this is a rough guess.")).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

struct CycleView: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @State private var month = Date()
    @State private var logging: CycleDay?
    @State private var inspectingFuture: CycleDay?
    private var calendar: Calendar { .current }

    var body: some View {
        let records = CycleMath.records(vault.data), notes = vault.data.cycleNotes ?? []
        let todayInfo = CycleMath.phase(on: Date(), records)
        let summary = CycleMath.summary(records)
        ToolPage(title: "Cycle") {
            if !records.isEmpty {
                HalalCard {
                    CycleRing(records: records)
                    if let phase = todayInfo?.phase { Text(store.l(phase.about)).font(.subheadline).foregroundStyle(.secondary) }
                }
            }
            HalalCard { monthGrid(records, notes) }
            if !records.isEmpty {
                phaseBreakdownCard(windows: CycleMath.phaseWindows(for: summary), currentPhase: todayInfo?.phase)
            }
            if let words = CycleMath.worthAsking(records) {
                HalalCard { Label(store.l(words), systemImage: "stethoscope").font(.subheadline.bold()) }
            }
            if let summary {
                HalalCard {
                    Text(store.l("Your cycles")).h2Heading()
                    HStack { HealthNumber("Average", "\(summary.average) \(store.l("days"))"); HealthNumber("Period", "\(summary.period) \(store.l("days"))") }
                    HStack { HealthNumber("Shortest", "\(summary.shortest) \(store.l("days"))"); HealthNumber("Longest", "\(summary.longest) \(store.l("days"))") }
                    if summary.count >= 2 {
                        Chart(records.filter { $0.length != nil }.prefix(12).reversed()) { record in
                            BarMark(x: .value("Start", record.start.formatted(.dateTime.month(.abbreviated).day())), y: .value("Days", record.length ?? 0), width: 18)
                                .foregroundStyle(CyclePhase.luteal.tint).cornerRadius(9)
                                .annotation(position: .top) { Text("\(record.length ?? 0)").font(.caption2.bold()) }
                            RuleMark(y: .value("Average", summary.average)).lineStyle(StrokeStyle(lineWidth: 2, dash: [5])).foregroundStyle(.secondary)
                        }
                        .chartYAxis(.hidden)
                        .frame(height: 170)
                    }
                }
                HalalCard {
                    Text(store.l("Coming up")).h2Heading()
                    ForEach(CycleMath.upcoming(records, count: 4), id: \.self) { date in
                        HStack { Circle().fill(CyclePhase.period.tint).frame(width: 12, height: 12); Text("\(store.l("About")) \(date.formatted(.dateTime.weekday(.abbreviated).month().day().locale(store.activeAppLocale)))"); Spacer() }.font(.subheadline.bold())
                    }
                }
            }
            let symptomStats = CycleMath.symptomPhases(notes, records: records)
            if !symptomStats.isEmpty {
                HalalCard {
                    Text(store.l("What you notice most")).h2Heading()
                    ForEach(symptomStats.prefix(6), id: \.name) { sign in
                        HStack {
                            Text(store.l(sign.name))
                            Spacer()
                            if let phase = sign.topPhase {
                                Text(store.l(phase.title))
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(phase.tint.opacity(0.2), in: .capsule)
                                    .foregroundStyle(phase.tint)
                            }
                            Text("\(sign.count)×")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .font(.subheadline.bold())
                    }
                }
            }
            HalalCard {
                CardHeader("Every cycle", systemImage: "list.bullet") { logging = CycleDay(day: calendar.startOfDay(for: Date())) }
                BringDataButton()
                if records.isEmpty { Text(store.l("Tap a day on the calendar to add your first one.")).font(.subheadline).foregroundStyle(.secondary) }
                ForEach(records) { record in
                    HStack(spacing: 10) {
                        Button { logging = CycleDay(day: record.start) } label: { row(record) }.buttonStyle(.plain)
                        Button(role: .destructive) {
                            vault.change { CycleMath.removeStart(record.start, from: &$0, calendar: calendar) }
                            Task { _ = await vault.remind() }
                            H2Haptic.tap()
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption.bold())
                                .foregroundStyle(.red.opacity(0.85))
                                .padding(8)
                                .background(H2Theme.obsidianElevated, in: .circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(store.l("Delete"))
                    }
                }
            }
            HalalCard {
                Toggle(store.l("Show ovulation"), isOn: Binding(get: { vault.data.hidesFertility != true }, set: { shows in vault.change { $0.hidesFertility = !shows } })).tint(CyclePhase.period.tint)
                Picker(store.l("Remind me"), selection: Binding(get: { vault.data.cycleReminderDays ?? -1 }, set: { days in
                    vault.change { $0.cycleReminderDays = days < 0 ? nil : days }
                    Task { _ = await vault.remind() }
                })) {
                    Text(store.l("Off")).tag(-1)
                    Text(store.l("On the day")).tag(0)
                    Text(store.l("1 day before")).tag(1)
                    Text(store.l("2 days before")).tag(2)
                    Text(store.l("5 days before")).tag(5)
                }
                Text(store.l("The reminder never says what it's about.")).font(.caption).foregroundStyle(.secondary)
                if !records.isEmpty { ShareLink(item: CycleMath.report(vault.data)) { Label(store.l("Share a summary with a doctor"), systemImage: "square.and.arrow.up") }.buttonStyle(.plain).font(.subheadline.bold()) }
            }
            Text(store.l("These are estimates from your past dates. Don't use them as birth control or to find out if you're pregnant. If something feels wrong, talk to a doctor."))
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 34)
        }
        .sheet(item: $logging) { CycleDayEditor(day: $0.day).h2Sheet(store) }
        .sheet(item: $inspectingFuture) { futureInspectorSheet($0.day, records: records).h2Sheet(store) }
    }

    private func phaseBreakdownCard(windows: [CycleMath.PhaseWindow], currentPhase: CyclePhase?) -> some View {
        HalalCard {
            Text(store.l("Cycle phases")).h2Heading()
            ForEach(windows) { window in
                let isNow = window.phase == currentPhase
                HStack(spacing: 10) {
                    Circle().fill(window.phase.tint).frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(store.l(window.phase.title)).font(.subheadline.bold())
                            if isNow {
                                Text(store.l("Now"))
                                    .font(.caption2.weight(.heavy))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(window.phase.tint.opacity(0.22), in: .capsule)
                                    .foregroundStyle(window.phase.tint)
                            }
                        }
                        Text(store.l(window.phase.about))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(store.l("Days")) \(window.startDay)–\(window.endDay)")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 3)
            }
        }
    }

    private func futureInspectorSheet(_ day: Date, records: [CycleMath.Record]) -> some View {
        let estimate = CycleMath.phase(on: day, records)
        return ToolPage(title: "Predicted day") {
            HalalCard {
                Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(store.activeAppLocale)))
                    .h2Heading()
                if let estimate {
                    HStack(spacing: 10) {
                        Circle().fill(estimate.phase.tint).frame(width: 12, height: 12)
                        Text("\(store.l(estimate.phase.title)) · \(store.l("Day")) \(estimate.dayNumber)")
                            .font(.title3.weight(.heavy))
                            .foregroundStyle(estimate.phase.tint)
                    }
                    Text(store.l(estimate.phase.about))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text(store.l("Log at least one period start date to forecast upcoming phases."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text(store.l("Future dates are estimates based on your past cycle lengths and cannot be logged in advance."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ record: CycleMath.Record) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(record.start.formatted(.dateTime.day().month(.wide).year().locale(store.activeAppLocale))).font(.subheadline.bold())
                Text(record.periodDays(calendar).map { "\(store.l("Period")): \($0) \(store.l("days"))" } ?? store.l("Tap to add the last day")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(record.length.map { "\($0) \(store.l("days"))" } ?? store.l("Now")).font(.subheadline.bold()).foregroundStyle(record.length == nil ? CyclePhase.period.tint : H2Theme.primaryText)
        }
        .contentShape(.rect)
    }

    private func monthGrid(_ records: [CycleMath.Record], _ notes: [CycleNote]) -> some View {
        let first = calendar.dateInterval(of: .month, for: month)?.start ?? month
        let count = calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let noteMap = Dictionary(notes.map { (calendar.startOfDay(for: $0.day), $0) }, uniquingKeysWith: { $1 })
        return VStack(spacing: 14) {
            HStack {
                Button { move(-1) } label: { Image(systemName: "chevron.backward").font(.headline).frame(width: 44, height: 44) }.accessibilityLabel(store.l("Previous month"))
                Spacer()
                Text(first.formatted(.dateTime.month(.wide).year().locale(store.activeAppLocale))).h2Heading()
                Spacer()
                Button { move(1) } label: { Image(systemName: "chevron.forward").font(.headline).frame(width: 44, height: 44) }.accessibilityLabel(store.l("Next month"))
            }
            .buttonStyle(.plain)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(0..<7, id: \.self) { index in Text(calendar.veryShortWeekdaySymbols[(index + calendar.firstWeekday - 1) % 7]).font(.caption.bold()).foregroundStyle(.secondary) }
                ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 42) }
                ForEach(0..<count, id: \.self) { index in
                    let day = calendar.date(byAdding: .day, value: index, to: first) ?? first
                    cell(day, CycleMath.phase(on: day, records), noteMap[calendar.startOfDay(for: day)])
                }
            }
            HStack(spacing: 12) {
                ForEach([CyclePhase.period] + (vault.data.hidesFertility == true ? [] : [.ovulation]), id: \.self) { phase in
                    HStack(spacing: 5) { Circle().fill(phase.tint).frame(width: 9, height: 9); Text(store.l(phase.title)) }
                }
                HStack(spacing: 5) { Circle().stroke(CyclePhase.period.tint, style: StrokeStyle(lineWidth: 1.5, dash: [3])).frame(width: 10, height: 10); Text(store.l("Expected")) }
                Spacer()
            }
            .font(.caption.bold()).foregroundStyle(.secondary)
        }
    }

    private func cell(_ day: Date, _ found: (phase: CyclePhase, dayNumber: Int, isGuess: Bool)?, _ dayNote: CycleNote?) -> some View {
        let shows = found.map { $0.phase == .period || ($0.phase == .ovulation && vault.data.hidesFertility != true) } ?? false
        let tint = found?.phase.tint ?? .clear, isGuess = found?.isGuess ?? false
        let isFuture = calendar.startOfDay(for: day) > calendar.startOfDay(for: Date())
        let flowLevel = dayNote?.flow ?? 0
        let hasNote = dayNote.map { !$0.isEmpty } ?? false
        return Button {
            H2Haptic.tap()
            if isFuture {
                inspectingFuture = CycleDay(day: day)
            } else {
                logging = CycleDay(day: day)
            }
        } label: {
            Text("\(calendar.component(.day, from: day))")
                .font(.system(.subheadline, design: .rounded, weight: .heavy))
                .foregroundStyle(shows && !isGuess ? .black : isFuture && !shows ? .secondary : H2Theme.primaryText)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background { if shows { if isGuess { Circle().stroke(tint, style: StrokeStyle(lineWidth: 2, dash: [4])) } else { Circle().fill(tint) } } }
                .overlay { if calendar.isDateInToday(day) { Circle().stroke(H2Theme.primaryText, lineWidth: 2) } }
                .overlay(alignment: .bottom) {
                    if flowLevel > 0 {
                        HStack(spacing: 2) {
                            ForEach(0..<min(4, flowLevel), id: \.self) { _ in
                                Circle()
                                    .fill(shows && !isGuess ? Color.black.opacity(0.65) : CyclePhase.period.tint)
                                    .frame(width: 4, height: 4)
                            }
                        }
                        .offset(y: 2)
                    } else if hasNote {
                        Circle().fill(CyclePhase.luteal.tint).frame(width: 6, height: 6).offset(y: 3)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(day.formatted(date: .long, time: .omitted))\(shows ? ", \(store.l(found?.phase.title ?? ""))\(isGuess ? ", \(store.l("Expected"))" : "")" : "")")
    }

    private func move(_ by: Int) { month = calendar.date(byAdding: .month, value: by, to: month) ?? month }
}

private struct CycleDayEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State private var note: CycleNote
    @State private var starts = false
    @State private var ends = false

    init(day: Date) { _note = State(initialValue: CycleNote(day: Calendar.current.startOfDay(for: day))) }

    /// The period this day could belong to.
    private var current: CycleMath.Record? { CycleMath.records(HealthVault.shared.data).first { $0.start <= note.day && CycleMath.days($0.start, note.day, .current) < 15 } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(store.l("My period started this day"), isOn: $starts)
                    if starts || current != nil { Toggle(store.l("This was the last day"), isOn: $ends) }
                } header: { Text(note.day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(store.activeAppLocale))) }
                .listRowBackground(H2Theme.obsidianSurface)
                Section(store.l("Flow")) {
                    Picker(store.l("Flow"), selection: $note.flow) { ForEach(0..<CycleNote.flows.count, id: \.self) { Text(store.l(CycleNote.flows[$0])).tag($0) } }.pickerStyle(.segmented)
                }
                .listRowBackground(H2Theme.obsidianSurface)
                signs("Body", CycleNote.body)
                signs("Mood", CycleNote.moods)
                Section { TextField(store.l("Anything else?"), text: $note.note, axis: .vertical).lineLimit(2...6) }.listRowBackground(H2Theme.obsidianSurface)
                if starts {
                    Section {
                        Button(store.l("Remove period start"), role: .destructive) {
                            HealthVault.shared.change { CycleMath.removeStart(note.day, from: &$0) }
                            Task { _ = await HealthVault.shared.remind() }
                            dismiss()
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .tint(CyclePhase.period.tint)
            .h2Editor(store, title: "How was this day?", canSave: true, save: save)
        }
        .onAppear {
            let data = HealthVault.shared.data
            if let saved = data.cycleNotes?.first(where: { $0.day == note.day }) { note = saved }
            starts = data.periodStarts.contains { Calendar.current.isDate($0, inSameDayAs: note.day) }
            ends = data.periodEnds?.values.contains(note.day) ?? false
        }
    }

    private func signs(_ title: String, _ names: [String]) -> some View {
        Section(store.l(title)) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                ForEach(names, id: \.self) { name in
                    let isOn = note.signs.contains(name)
                    Button { if isOn { note.signs.remove(name) } else { note.signs.insert(name) } } label: {
                        Text(store.l(name)).font(.system(.subheadline, design: .rounded, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(isOn ? .black : H2Theme.primaryText)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(isOn ? CyclePhase.period.tint : H2Theme.primaryText.opacity(0.1), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private func save() {
        let calendar = Calendar.current, day = note.day, record = current
        HealthVault.shared.change { data in
            data.cycleNotes = (data.cycleNotes ?? []).filter { $0.day != day } + (note.isEmpty ? [] : [note])
            data.periodStarts.removeAll { calendar.isDate($0, inSameDayAs: day) }
            if starts { data.periodStarts.append(day) } else { data.periodEnds?[day] = nil }
            var ended = (data.periodEnds ?? [:]).filter { $0.value != day }
            if ends, let start = starts ? day : record.map(\.start), data.periodStarts.contains(where: { calendar.isDate($0, inSameDayAs: start) }) { ended[start] = day }
            data.periodEnds = ended
        }
        Task { _ = await HealthVault.shared.remind() }
        dismiss()
    }
}
