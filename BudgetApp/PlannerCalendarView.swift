import SwiftUI
import Combine
import WidgetKit
import UserNotifications
#if canImport(EventKit)
import EventKit
#endif

// MARK: - Planner & Calendar Models (Shared bridge lives in BudgetSharedBridge.swift)

nonisolated enum PlannerPriority: String, Codable, CaseIterable, Identifiable, Sendable {
    case low = "Low"
    case medium = "Medium"
    case high = "High"
    case urgent = "Urgent"

    var id: String { rawValue }

    var sortRank: Int {
        switch self {
        case .urgent: return 0
        case .high: return 1
        case .medium: return 2
        case .low: return 3
        }
    }

    var colorHex: String {
        switch self {
        case .urgent: return "EF4444"
        case .high: return "F97316"
        case .medium: return "3B82F6"
        case .low: return "64748B"
        }
    }

    var icon: String {
        switch self {
        case .urgent: return "exclamationmark.3"
        case .high: return "exclamationmark.2"
        case .medium: return "flag.fill"
        case .low: return "arrow.down.circle"
        }
    }
}

nonisolated enum PlannerRecurrence: String, Codable, CaseIterable, Identifiable, Sendable {
    case none = "Never"
    case daily = "Daily"
    case weekly = "Weekly"
    case biweekly = "Biweekly"
    case monthly = "Monthly"

    var id: String { rawValue }

    func nextDate(after date: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .none: return nil
        case .daily: return calendar.date(byAdding: .day, value: 1, to: date)
        case .weekly: return calendar.date(byAdding: .day, value: 7, to: date)
        case .biweekly: return calendar.date(byAdding: .day, value: 14, to: date)
        case .monthly: return calendar.date(byAdding: .month, value: 1, to: date)
        }
    }
}

nonisolated enum PlannerItemKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case reminder = "Reminder"
    case event = "Time Block"
    case bill = "Money & Bill"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .reminder: return "checklist"
        case .event: return "calendar.badge.clock"
        case .bill: return "dollarsign.circle.fill"
        }
    }
}

nonisolated struct PlannerSubtask: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var isDone: Bool = false
}

nonisolated struct PlannerEntry: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var notes: String = ""
    var dueDate: Date? = Date()
    var durationMinutes: Int = 45
    var priority: PlannerPriority = .medium
    var recurrence: PlannerRecurrence = .none
    var kind: PlannerItemKind = .reminder
    var tags: [String] = []
    var subtasks: [PlannerSubtask] = []
    var linkedAmount: Double? = nil
    var isCompleted: Bool = false
    var completedAt: Date? = nil
    var createdAt: Date = Date()
}

// MARK: - Natural Language Quick-Add Parser

nonisolated enum PlannerNaturalParser {
    struct ParsedResult: Equatable, Sendable {
        var title: String
        var dueDate: Date?
        var priority: PlannerPriority
        var tags: [String]
        var linkedAmount: Double?
        var kind: PlannerItemKind
    }

    static func parse(_ raw: String, referenceDate: Date = Date(), calendar: Calendar = .current) -> ParsedResult {
        let tokens = raw.split(separator: " ").map(String.init)
        var priority: PlannerPriority = .medium
        var tags: [String] = []
        var amount: Double? = nil
        var dateOffsetDays: Int? = nil
        var explicitWeekday: Int? = nil
        var explicitHour: Int? = nil
        var explicitMinute: Int = 0
        var keptTokens: [String] = []

        let weekdayMap: [String: Int] = [
            "sunday": 1, "sun": 1,
            "monday": 2, "mon": 2,
            "tuesday": 3, "tue": 3, "tues": 3,
            "wednesday": 4, "wed": 4,
            "thursday": 5, "thu": 5, "thur": 5,
            "friday": 6, "fri": 6,
            "saturday": 7, "sat": 7
        ]

        var idx = 0
        while idx < tokens.count {
            let tok = tokens[idx]
            let lower = tok.lowercased()

            if lower == "!urgent" || lower == "!!!" {
                priority = .urgent
            } else if lower == "!high" || lower == "!!" {
                priority = .high
            } else if lower == "!med" || lower == "!medium" {
                priority = .medium
            } else if lower == "!low" {
                priority = .low
            } else if lower.hasPrefix("#"), lower.count > 1 {
                tags.append(String(tok.dropFirst()))
            } else if lower.hasPrefix("$"), let parsedAmt = Double(lower.dropFirst()), parsedAmt > 0 {
                amount = parsedAmt
            } else if lower == "today" {
                dateOffsetDays = 0
            } else if lower == "tomorrow" || lower == "tmr" {
                dateOffsetDays = 1
            } else if let wd = weekdayMap[lower] {
                explicitWeekday = wd
            } else if let timeParsed = parseTimeToken(lower) {
                explicitHour = timeParsed.hour
                explicitMinute = timeParsed.minute
            } else {
                keptTokens.append(tok)
            }
            idx += 1
        }

        var due: Date? = nil
        if let offset = dateOffsetDays {
            due = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: referenceDate))
        } else if let wd = explicitWeekday {
            let currentWD = calendar.component(.weekday, from: referenceDate)
            var delta = (wd - currentWD + 7) % 7
            if delta == 0 { delta = 7 }
            due = calendar.date(byAdding: .day, value: delta, to: calendar.startOfDay(for: referenceDate))
        } else if explicitHour != nil {
            due = calendar.startOfDay(for: referenceDate)
        }

        if let base = due {
            let h = explicitHour ?? 9
            due = calendar.date(bySettingHour: h, minute: explicitMinute, second: 0, of: base)
        }

        let cleanTitle = keptTokens.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? raw.trimmingCharacters(in: .whitespacesAndNewlines) : cleanTitle
        let lowerTitle = finalTitle.lowercased()
        let isMoney = amount != nil
            || tags.contains(where: { $0.localizedCaseInsensitiveContains("bill") || $0.localizedCaseInsensitiveContains("money") })
            || lowerTitle.contains("pay ") || lowerTitle.contains("bill") || lowerTitle.contains("rent")

        return ParsedResult(
            title: finalTitle,
            dueDate: due,
            priority: priority,
            tags: tags,
            linkedAmount: amount,
            kind: isMoney ? .bill : (explicitHour != nil ? .event : .reminder)
        )
    }

    private static func parseTimeToken(_ token: String) -> (hour: Int, minute: Int)? {
        let isPM = token.hasSuffix("pm")
        let isAM = token.hasSuffix("am")
        var body = token
        if isPM || isAM {
            body = String(token.dropLast(2))
        } else if !token.contains(":") {
            return nil
        }
        let parts = body.split(separator: ":")
        guard let hRaw = parts.first.flatMap({ Int($0) }), (0...23).contains(hRaw) else { return nil }
        let mRaw = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
        guard (0...59).contains(mRaw) else { return nil }
        var hour = hRaw
        if isPM && hour < 12 { hour += 12 }
        if isAM && hour == 12 { hour = 0 }
        return (hour, mRaw)
    }
}

// MARK: - Planner Store

@MainActor
final class PlannerStore: ObservableObject {
    static let shared = PlannerStore()

    private let storageKey = "h2_planner_entries_v1"

    @Published var entries: [PlannerEntry] = [] {
        didSet { save(); syncBridgeAndNotifications() }
    }
    @Published var calendarImportStatus: String?

    private init() {
        load()
        syncPendingWidgetActions()
        syncBridge()
    }

    func syncPendingWidgetActions() {
        let completedIds = PlannerSharedBridge.drainCompletedIdsFromWidget()
        guard !completedIds.isEmpty else { return }
        for taskId in completedIds {
            if let idx = entries.firstIndex(where: { $0.id == taskId }), !entries[idx].isCompleted {
                toggleComplete(id: taskId)
            }
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([PlannerEntry].self, from: data) {
            entries = decoded
            return
        }
        // Seed welcoming sample items once
        let cal = Calendar.current
        let today = Date()
        entries = [
            PlannerEntry(
                title: "Review Monthly Budget & Upcoming Bills",
                dueDate: cal.date(bySettingHour: 18, minute: 0, second: 0, of: today),
                priority: .high,
                recurrence: .weekly,
                kind: .bill,
                tags: ["finance", "bills"]
            ),
            PlannerEntry(
                title: "Weekly Grocery Run",
                dueDate: cal.date(byAdding: .day, value: 1, to: cal.date(bySettingHour: 10, minute: 30, second: 0, of: today) ?? today),
                priority: .medium,
                kind: .reminder,
                tags: ["errands"],
                subtasks: [
                    PlannerSubtask(title: "Fresh produce & dairy"),
                    PlannerSubtask(title: "Scan receipt in BUDget")
                ]
            )
        ]
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    func addQuick(_ naturalInput: String) {
        let trimmed = naturalInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let parsed = PlannerNaturalParser.parse(trimmed)
        let entry = PlannerEntry(
            title: parsed.title,
            dueDate: parsed.dueDate ?? Date(),
            priority: parsed.priority,
            kind: parsed.kind,
            tags: parsed.tags,
            linkedAmount: parsed.linkedAmount
        )
        entries.insert(entry, at: 0)
    }

    func upsert(_ entry: PlannerEntry) {
        if let idx = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[idx] = entry
        } else {
            entries.insert(entry, at: 0)
        }
    }

    func toggleComplete(id: UUID) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].isCompleted.toggle()
        entries[idx].completedAt = entries[idx].isCompleted ? Date() : nil

        // Spawn next occurrence automatically when recurring reminder completed
        if entries[idx].isCompleted,
           entries[idx].recurrence != .none,
           let due = entries[idx].dueDate,
           let nextDue = entries[idx].recurrence.nextDate(after: due) {
            var nextCopy = entries[idx]
            nextCopy.id = UUID()
            nextCopy.isCompleted = false
            nextCopy.completedAt = nil
            nextCopy.dueDate = nextDue
            nextCopy.subtasks = nextCopy.subtasks.map { PlannerSubtask(title: $0.title, isDone: false) }
            entries.insert(nextCopy, at: 0)
        }
    }

    func toggleSubtask(entryId: UUID, subtaskId: UUID) {
        guard let eIdx = entries.firstIndex(where: { $0.id == entryId }),
              let sIdx = entries[eIdx].subtasks.firstIndex(where: { $0.id == subtaskId }) else { return }
        entries[eIdx].subtasks[sIdx].isDone.toggle()
    }

    func snooze(id: UUID, hours: Int) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        let base = max(Date(), entries[idx].dueDate ?? Date())
        entries[idx].dueDate = Calendar.current.date(byAdding: .hour, value: hours, to: base)
    }

    func delete(id: UUID) {
        entries.removeAll { $0.id == id }
    }

    func importAppleCalendarEvents() async {
        #if canImport(EventKit)
        guard Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") != nil else {
            calendarImportStatus = "Calendar permission key missing in Info.plist."
            return
        }
        let store = EKEventStore()
        do {
            let granted = try await store.requestFullAccessToEvents()
            guard granted else {
                calendarImportStatus = "Calendar access denied in iOS Settings."
                return
            }
            let start = Calendar.current.startOfDay(for: Date())
            let end = Calendar.current.date(byAdding: .day, value: 14, to: start) ?? start.addingTimeInterval(14 * 86_400)
            let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
            let ekEvents = store.events(matching: predicate)
            var added = 0
            for ev in ekEvents.prefix(25) {
                let title = ev.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !title.isEmpty else { continue }
                let dup = entries.contains { $0.title == title && $0.dueDate == ev.startDate }
                if !dup {
                    let mins = max(15, Int(ev.endDate.timeIntervalSince(ev.startDate) / 60))
                    entries.append(PlannerEntry(
                        title: title,
                        notes: ev.notes ?? "",
                        dueDate: ev.startDate,
                        durationMinutes: mins,
                        priority: .medium,
                        kind: .event,
                        tags: ["calendar"]
                    ))
                    added += 1
                }
            }
            calendarImportStatus = added > 0 ? "Imported \(added) upcoming Apple Calendar events." : "All upcoming events are already synced."
        } catch {
            calendarImportStatus = "Calendar import error: \(error.localizedDescription)"
        }
        #else
        calendarImportStatus = "Apple Calendar import is unavailable on this platform."
        #endif
    }

    func syncBridge() {
        let open = entries.filter { !$0.isCompleted }.sorted {
            ($0.priority.sortRank, $0.dueDate ?? .distantFuture) < ($1.priority.sortRank, $1.dueDate ?? .distantFuture)
        }
        let urgentCount = open.filter { $0.priority == .urgent || $0.priority == .high }.count
        let payload = WidgetPlannerSnapshot(
            openCount: open.count,
            urgentCount: urgentCount,
            tasks: open.prefix(8).map {
                WidgetPlannerTaskPayload(
                    id: $0.id,
                    title: $0.title,
                    dueDate: $0.dueDate,
                    priorityRaw: $0.priority.rawValue,
                    isCompleted: $0.isCompleted,
                    tag: $0.tags.first
                )
            },
            updatedAt: Date()
        )
        PlannerSharedBridge.save(payload)
        NotificationCenter.default.post(name: .h2SharedTelemetryChanged, object: nil)
        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    private func syncBridgeAndNotifications() {
        syncBridge()
        let openTasks = entries.filter { !$0.isCompleted && ($0.dueDate ?? .distantPast) > Date() }
        Task {
            let center = UNUserNotificationCenter.current()
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
            let pending = await center.pendingNotificationRequests()
            let ids = pending.map(\.identifier).filter { $0.hasPrefix("h2-planner-") }
            center.removePendingNotificationRequests(withIdentifiers: ids)

            for task in openTasks.prefix(20) {
                guard let due = task.dueDate else { continue }
                let content = UNMutableNotificationContent()
                content.title = task.title
                content.body = task.kind == .bill ? "BUDget Money Reminder" : "BUDget Planner · \(task.priority.rawValue)"
                content.sound = .default
                content.userInfo = ["deepLink": "budgetapp://tool/calendar"]
                let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: due)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let req = UNNotificationRequest(identifier: "h2-planner-\(task.id.uuidString)", content: content, trigger: trigger)
                try? await center.add(req)
            }
        }
    }
}

// MARK: - Planner & Calendar Studio View

struct PlannerCalendarView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var planner = PlannerStore.shared

    enum PlannerTab: String, CaseIterable, Identifiable {
        case month = "Month"
        case timeline = "Day Timeline"
        case reminders = "Reminders"
        var id: String { rawValue }
    }

    enum SmartFilter: String, CaseIterable, Identifiable {
        case open = "Open"
        case today = "Today"
        case scheduled = "Scheduled"
        case urgent = "High / Urgent"
        case recurring = "Recurring"
        case money = "Money & Bills"
        case completed = "Completed"
        var id: String { rawValue }
    }

    @State private var tab: PlannerTab = .month
    @State private var smartFilter: SmartFilter = .open
    @State private var selectedDate: Date = Date()
    @State private var displayedMonth: Date = Date()
    @State private var quickInput = ""
    @State private var editingEntry: PlannerEntry?

    private var calendar: Calendar { .current }

    private var dayEntries: [PlannerEntry] {
        planner.entries
            .filter {
                guard let due = $0.dueDate else { return false }
                return calendar.isDate(due, inSameDayAs: selectedDate)
            }
            .sorted { ($0.isCompleted ? 1 : 0, $0.dueDate ?? .distantFuture) < ($1.isCompleted ? 1 : 0, $1.dueDate ?? .distantFuture) }
    }

    private var filteredReminders: [PlannerEntry] {
        planner.entries.filter { entry in
            switch smartFilter {
            case .open: return !entry.isCompleted
            case .today:
                guard !entry.isCompleted, let due = entry.dueDate else { return false }
                return calendar.isDateInToday(due)
            case .scheduled: return !entry.isCompleted && entry.dueDate != nil
            case .urgent: return !entry.isCompleted && (entry.priority == .high || entry.priority == .urgent)
            case .recurring: return !entry.isCompleted && entry.recurrence != .none
            case .money: return !entry.isCompleted && (entry.kind == .bill || entry.linkedAmount != nil)
            case .completed: return entry.isCompleted
            }
        }
        .sorted { ($0.priority.sortRank, $0.dueDate ?? .distantFuture) < ($1.priority.sortRank, $1.dueDate ?? .distantFuture) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                VStack(spacing: 10) {
                    quickAddBar

                    Picker(store.l("Planner Mode"), selection: $tab) {
                        ForEach(PlannerTab.allCases) { item in
                            Text(store.l(item.rawValue)).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)

                    if let status = planner.calendarImportStatus {
                        Text(status)
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                            .padding(.horizontal)
                    }

                    switch tab {
                    case .month:
                        monthCalendarTab
                    case .timeline:
                        dayTimelineTab
                    case .reminders:
                        remindersTab
                    }
                }
                .padding(.top, 6)
            }
            .navigationTitle(store.l("Calendar & Reminders"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { AskBuddyButton() }
                ToolbarItem(placement: .primaryAction) {
                    HStack(spacing: 10) {
                        Menu {
                            Button {
                                editingEntry = PlannerEntry(title: "", dueDate: selectedDate)
                            } label: {
                                Label(store.l("New Reminder / Block"), systemImage: "plus.circle.fill")
                            }
                            Button {
                                Task { await planner.importAppleCalendarEvents() }
                            } label: {
                                Label(store.l("Import Apple Calendar Events"), systemImage: "calendar.badge.plus")
                            }
                        } label: {
                            Image(systemName: "plus.circle.fill")
                        }
                        Button(store.l("Done")) { dismiss() }
                    }
                }
            }
            .sheet(item: $editingEntry) { entry in
                PlannerEntryEditorSheet(entry: entry) { saved in
                    planner.upsert(saved)
                }
                .environmentObject(store)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private var quickAddBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .foregroundStyle(store.activeAccent.inkHighlight)
            TextField(store.l("Try: Pay rent tomorrow 9am !high #bills $950"), text: $quickInput)
                .font(.subheadline)
                .onSubmit { submitQuickAdd() }
            VoiceMicButton(destination: .planner) { spoken in
                quickInput = spoken
                submitQuickAdd()
            }
            Button {
                submitQuickAdd()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title3)
                    .foregroundStyle(quickInput.trimmingCharacters(in: .whitespaces).isEmpty ? .secondary : store.activeAccent.inkHighlight)
            }
            .buttonStyle(.plain)
            .disabled(quickInput.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(H2Theme.subtleStroke, lineWidth: 1))
        .padding(.horizontal)
    }

    private func submitQuickAdd() {
        planner.addQuick(quickInput)
        quickInput = ""
        H2Haptic.success()
    }

    // MARK: - Month Tab

    private var monthCalendarTab: some View {
        ScrollView {
            VStack(spacing: 14) {
                monthGridCard

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(selectedDate.formatted(date: .abbreviated, time: .omitted))
                            .h2Heading()
                        Spacer()
                        Button {
                            editingEntry = PlannerEntry(title: "", dueDate: selectedDate)
                        } label: {
                            Label(store.l("Add for Day"), systemImage: "plus")
                                .font(.caption.bold())
                        }
                        .buttonStyle(.bordered)
                    }

                    if dayEntries.isEmpty {
                        Text(store.l("Nothing scheduled on this day yet. Tap + or type above to add."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 8)
                    } else {
                        ForEach(dayEntries) { entry in
                            plannerRow(entry)
                        }
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 20)
        }
    }

    private var monthGridCard: some View {
        let monthTitle = displayedMonth.formatted(.dateTime.month(.wide).year())
        let days = buildMonthDays(for: displayedMonth)
        let symbols = ["S", "M", "T", "W", "T", "F", "S"]

        return VStack(spacing: 10) {
            HStack {
                Button {
                    displayedMonth = calendar.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
                } label: {
                    Image(systemName: "chevron.left").padding(6)
                }
                Spacer()
                Text(monthTitle).font(.headline.bold())
                Spacer()
                Button("Today") {
                    displayedMonth = Date()
                    selectedDate = Date()
                }
                .font(.caption.bold())
                Button {
                    displayedMonth = calendar.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
                } label: {
                    Image(systemName: "chevron.right").padding(6)
                }
            }

            HStack {
                ForEach(0..<7, id: \.self) { idx in
                    Text(symbols[idx])
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(days.indices, id: \.self) { i in
                    if let day = days[i] {
                        let isSelected = calendar.isDate(day, inSameDayAs: selectedDate)
                        let isToday = calendar.isDateInToday(day)
                        let countForDay = planner.entries.filter {
                            !$0.isCompleted && ($0.dueDate.map { calendar.isDate($0, inSameDayAs: day) } ?? false)
                        }.count
                        let hasBill = store.monthlyBills.contains { $0.dayOfMonth == calendar.component(.day, from: day) }

                        Button {
                            selectedDate = day
                            H2Haptic.tap()
                        } label: {
                            VStack(spacing: 2) {
                                Text("\(calendar.component(.day, from: day))")
                                    .font(.system(.subheadline, design: .rounded, weight: isSelected || isToday ? .black : .medium))
                                    .foregroundStyle(isSelected ? .white : (isToday ? store.activeAccent.inkHighlight : H2Theme.primaryText))
                                HStack(spacing: 3) {
                                    if countForDay > 0 {
                                        Circle().fill(store.activeAccent.inkHighlight).frame(width: 4, height: 4)
                                    }
                                    if hasBill {
                                        Circle().fill(Color.orange).frame(width: 4, height: 4)
                                    }
                                }
                                .frame(height: 5)
                            }
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(isSelected ? store.activeAccent.primary : (isToday ? store.activeAccent.primary.opacity(0.16) : Color.clear), in: .rect(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear.frame(height: 38)
                    }
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
        .padding(.horizontal)
    }

    private func buildMonthDays(for monthDate: Date) -> [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: monthDate),
              let firstOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: monthDate)) else {
            return []
        }
        let firstWeekday = calendar.component(.weekday, from: firstOfMonth) - 1
        var cells: [Date?] = Array(repeating: nil, count: firstWeekday)
        for day in range {
            if let d = calendar.date(byAdding: .day, value: day - 1, to: firstOfMonth) {
                cells.append(d)
            }
        }
        return cells
    }

    // MARK: - Day Timeline Tab (Time-Blocking)

    private var dayTimelineTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(selectedDate.formatted(date: .complete, time: .omitted))
                        .font(.subheadline.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    Spacer()
                }
                .padding(.horizontal)

                ForEach(6..<23, id: \.self) { hour in
                    let hourTasks = dayEntries.filter {
                        guard let d = $0.dueDate else { return false }
                        return calendar.component(.hour, from: d) == hour
                    }
                    HStack(alignment: .top, spacing: 10) {
                        Text(formatHour(hour))
                            .font(.caption.monospacedDigit().bold())
                            .foregroundStyle(.secondary)
                            .frame(width: 54, alignment: .trailing)

                        VStack(alignment: .leading, spacing: 6) {
                            Rectangle()
                                .fill(Color.white.opacity(0.08))
                                .frame(height: 1)

                            if hourTasks.isEmpty {
                                Button {
                                    let slotDate = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: selectedDate) ?? selectedDate
                                    editingEntry = PlannerEntry(title: "", dueDate: slotDate, kind: .event)
                                } label: {
                                    Text("+ Block \(formatHour(hour))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary.opacity(0.65))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.vertical, 8)
                                }
                                .buttonStyle(.plain)
                            } else {
                                ForEach(hourTasks) { task in
                                    Button {
                                        editingEntry = task
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(task.title)
                                                    .font(.subheadline.bold())
                                                    .strikethrough(task.isCompleted)
                                                Text("\(task.durationMinutes)m · \(task.priority.rawValue)")
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : task.kind.icon)
                                                .foregroundStyle(task.isCompleted ? .green : Color(hex: task.priority.colorHex) ?? store.activeAccent.inkHighlight)
                                        }
                                        .padding(10)
                                        .background((Color(hex: task.priority.colorHex) ?? store.activeAccent.primary).opacity(0.18), in: .rect(cornerRadius: 12))
                                        .overlay(RoundedRectangle(cornerRadius: 12).stroke((Color(hex: task.priority.colorHex) ?? store.activeAccent.primary).opacity(0.45), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.bottom, 20)
        }
    }

    private func formatHour(_ hour: Int) -> String {
        let h12 = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour)
        let suffix = hour >= 12 ? "PM" : "AM"
        return "\(h12) \(suffix)"
    }

    // MARK: - Smart Reminders Tab

    private var remindersTab: some View {
        ScrollView {
            VStack(spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(SmartFilter.allCases) { f in
                            let selected = smartFilter == f
                            Button {
                                smartFilter = f
                            } label: {
                                Text(store.l(f.rawValue))
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(selected ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }

                if filteredReminders.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.largeTitle)
                            .foregroundStyle(.green)
                        Text(store.l("All caught up!"))
                            .font(.headline.bold())
                        Text(store.l("Add reminders with dates, priorities (!high), #tags, or amounts ($40)."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                    .padding(.horizontal)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredReminders) { entry in
                            plannerRow(entry)
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.bottom, 20)
        }
    }

    private func plannerRow(_ entry: PlannerEntry) -> some View {
        let pColor = Color(hex: entry.priority.colorHex) ?? store.activeAccent.inkHighlight
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Button {
                    planner.toggleComplete(id: entry.id)
                    H2Haptic.success()
                } label: {
                    Image(systemName: entry.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(entry.isCompleted ? .green : pColor)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(entry.title)
                            .font(.subheadline.bold())
                            .strikethrough(entry.isCompleted)
                            .foregroundStyle(entry.isCompleted ? .secondary : H2Theme.primaryText)
                        if entry.recurrence != .none {
                            Image(systemName: "repeat")
                                .font(.caption2.bold())
                                .foregroundStyle(.cyan)
                        }
                    }

                    HStack(spacing: 8) {
                        if let due = entry.dueDate {
                            Label(due.formatted(date: .abbreviated, time: .shortened), systemImage: "clock")
                                .font(.caption2)
                                .foregroundStyle(due < Date() && !entry.isCompleted ? .red : .secondary)
                        }
                        if let amt = entry.linkedAmount {
                            Text(amt.formattedCurrency())
                                .font(.caption2.bold())
                                .foregroundStyle(.orange)
                        }
                        ForEach(entry.tags, id: \.self) { tag in
                            Text("#\(tag)")
                                .font(.caption2.bold())
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                    }
                }
                Spacer()
                Text(entry.priority.rawValue)
                    .font(.system(size: 10, weight: .black))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(pColor.opacity(0.2), in: Capsule())
                    .foregroundStyle(pColor)
            }

            if !entry.subtasks.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(entry.subtasks) { sub in
                        Button {
                            planner.toggleSubtask(entryId: entry.id, subtaskId: sub.id)
                            H2Haptic.tap()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: sub.isDone ? "checkmark.square.fill" : "square")
                                    .font(.caption)
                                    .foregroundStyle(sub.isDone ? .green : .secondary)
                                Text(sub.title)
                                    .font(.caption)
                                    .strikethrough(sub.isDone)
                                    .foregroundStyle(sub.isDone ? .secondary : H2Theme.primaryText)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.leading, 30)
            }
        }
        .padding(12)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
        .contentShape(Rectangle())
        .onTapGesture { editingEntry = entry }
        .contextMenu {
            Button { planner.snooze(id: entry.id, hours: 1) } label: { Label("Snooze +1 Hour", systemImage: "clock.arrow.circlepath") }
            Button { planner.snooze(id: entry.id, hours: 24) } label: { Label("Snooze Tomorrow", systemImage: "sunrise") }
            Button { editingEntry = entry } label: { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive) { planner.delete(id: entry.id) } label: { Label("Delete", systemImage: "trash") }
        }
    }
}

private struct PlannerEntryEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State var entry: PlannerEntry
    var onSave: (PlannerEntry) -> Void

    @State private var hasDueDate = true
    @State private var dueDate = Date()
    @State private var newSubtaskTitle = ""
    @State private var tagsText = ""
    @State private var amountText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(store.l("Task / Event")) {
                    TextField(store.l("Title"), text: $entry.title)
                    Picker(store.l("Type"), selection: $entry.kind) {
                        ForEach(PlannerItemKind.allCases) { k in
                            Label(k.rawValue, systemImage: k.icon).tag(k)
                        }
                    }
                    Picker(store.l("Priority"), selection: $entry.priority) {
                        ForEach(PlannerPriority.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    TextField(store.l("Linked Amount (optional)"), text: $amountText)
                        .h2DecimalKeyboard()
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l("Schedule & Repeat")) {
                    Toggle(store.l("Has Due Date / Time"), isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker(store.l("When"), selection: $dueDate)
                        Stepper("Block Duration: \(entry.durationMinutes) min", value: $entry.durationMinutes, in: 15...240, step: 15)
                    }
                    Picker(store.l("Repeat"), selection: $entry.recurrence) {
                        ForEach(PlannerRecurrence.allCases) { r in
                            Text(r.rawValue).tag(r)
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l("Subtasks")) {
                    ForEach(entry.subtasks) { sub in
                        HStack {
                            Image(systemName: sub.isDone ? "checkmark.square.fill" : "square")
                            Text(sub.title)
                            Spacer()
                            Button(role: .destructive) {
                                entry.subtasks.removeAll { $0.id == sub.id }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack {
                        TextField(store.l("Add subtask..."), text: $newSubtaskTitle)
                        Button(store.l("Add")) {
                            let t = newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !t.isEmpty {
                                entry.subtasks.append(PlannerSubtask(title: t))
                                newSubtaskTitle = ""
                            }
                        }
                        .disabled(newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l("Tags & Notes")) {
                    TextField(store.l("Tags (comma separated)"), text: $tagsText)
                    TextField(store.l("Notes"), text: $entry.notes, axis: .vertical)
                        .lineLimit(3...6)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(entry.title.isEmpty ? store.l("New Reminder") : store.l("Edit Item"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Save")) {
                        entry.dueDate = hasDueDate ? dueDate : nil
                        entry.linkedAmount = Double(amountText.replacingOccurrences(of: ",", with: ""))
                        entry.tags = tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                        onSave(entry)
                        dismiss()
                    }
                    .disabled(entry.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                hasDueDate = entry.dueDate != nil
                dueDate = entry.dueDate ?? Date()
                tagsText = entry.tags.joined(separator: ", ")
                amountText = entry.linkedAmount.map { String(format: "%.2f", $0) } ?? ""
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}
