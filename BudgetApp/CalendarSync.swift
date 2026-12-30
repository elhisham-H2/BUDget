import EventKit
import SwiftUI

/// Puts money dates in a calendar of their own called BUDget. It never reads or changes anyone's other events.
@MainActor
enum CalendarSync {
    static let enabledKey = "h2_calendar_v1"
    static let amountsKey = "h2_calendar_amounts_v1"
    private static let calendarIDKey = "h2_calendar_id_v1"

    struct Entry: Equatable { var title: String, date: Date }

    /// Six months of what's coming.
    static func entries(for store: AppDataStore, showsAmounts: Bool, now: Date = Date(), calendar: Calendar = .current) -> [Entry] {
        let today = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .month, value: 6, to: today) else { return [] }
        func title(_ icon: String, _ name: String, _ text: String, _ amount: Double) -> String {
            "\(icon) \(name): \(store.l(text))" + (showsAmounts && amount > 0 ? " (\(amount.formattedCurrency(privacyHidden: false, localeIdentifier: store.activeLocaleIdentifier)))" : "")
        }
        var entries: [Entry] = []
        for bill in store.monthlyBills {
            for offset in 0..<6 {
                guard let month = calendar.date(byAdding: .month, value: offset, to: today), let length = calendar.range(of: .day, in: .month, for: month)?.count else { continue }
                var parts = calendar.dateComponents([.year, .month], from: month)
                parts.day = min(max(bill.dayOfMonth, 1), length)
                guard let due = calendar.date(from: parts), !(offset == 0 && bill.isPaidThisMonth) else { continue }
                entries.append(Entry(title: title("💸", bill.name, "due", bill.netAmount), date: due))
            }
        }
        entries += store.savingsGoals.compactMap { goal in goal.deadline.map { Entry(title: title("🎯", goal.name, "savings goal", goal.targetAmount), date: $0) } }
        entries += store.growth.freeTrials.map { Entry(title: title("🔔", $0.name, "free trial ends", $0.price), date: $0.ends) }
        entries += store.growth.plannedHangouts.map { Entry(title: title($0.emoji, $0.title, $0.place.isEmpty ? "hangout" : $0.place, $0.budget), date: $0.date) }
        for receipt in store.growth.keptReceipts {
            let name = receipt.item.isEmpty ? receipt.store : receipt.item
            if let date = receipt.returnBy { entries.append(Entry(title: title("↩️", name, "last day to return", 0), date: date)) }
            if let date = receipt.warrantyUntil { entries.append(Entry(title: title("🛡️", name, "warranty ends", 0), date: date)) }
        }
        return entries.filter { $0.date >= today && $0.date < end }.sorted { $0.date < $1.date }
    }

    enum Outcome { case done(Int), denied, failed(String) }

    @discardableResult
    static func refresh(for store: AppDataStore, asking: Bool = false) async -> Outcome {
        guard UserDefaults.standard.bool(forKey: enabledKey), store.isSignedIn else { return .done(0) }
        let events = EKEventStore()
        if EKEventStore.authorizationStatus(for: .event) != .fullAccess {
            guard asking, (try? await events.requestFullAccessToEvents()) == true else { return .denied }
        }
        do {
            let calendar = try ownCalendar(in: events)
            for old in ownEvents(in: calendar, events) { try events.remove(old, span: .thisEvent, commit: false) }
            let entries = entries(for: store, showsAmounts: UserDefaults.standard.bool(forKey: amountsKey))
            for entry in entries {
                let event = EKEvent(eventStore: events)
                (event.calendar, event.title, event.isAllDay, event.startDate, event.endDate) = (calendar, entry.title, true, entry.date, entry.date)
                event.availability = .free
                try events.save(event, span: .thisEvent, commit: false)
            }
            try events.commit()
            return .done(entries.count)
        } catch {
            events.reset()
            return .failed(error.localizedDescription)
        }
    }

    /// Takes the BUDget calendar away again.
    static func remove() {
        let events = EKEventStore()
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess, let calendar = saved(in: events) else { return }
        try? events.removeCalendar(calendar, commit: true)
        UserDefaults.standard.removeObject(forKey: calendarIDKey)
    }

    private static func saved(in events: EKEventStore) -> EKCalendar? {
        UserDefaults.standard.string(forKey: calendarIDKey).flatMap(events.calendar(withIdentifier:))
    }

    private static func ownCalendar(in events: EKEventStore) throws -> EKCalendar {
        if let saved = saved(in: events) { return saved }
        let calendar = EKCalendar(for: .event, eventStore: events)
        calendar.title = "BUDget"
        calendar.cgColor = CGColor(red: 0.486, green: 0.227, blue: 0.929, alpha: 1)
        calendar.source = events.defaultCalendarForNewEvents?.source ?? events.sources.first { $0.sourceType == .local }
        try events.saveCalendar(calendar, commit: true)
        UserDefaults.standard.set(calendar.calendarIdentifier, forKey: calendarIDKey)
        return calendar
    }

    private static func ownEvents(in calendar: EKCalendar, _ events: EKEventStore) -> [EKEvent] {
        let now = Date()
        return events.events(matching: events.predicateForEvents(withStart: now.addingTimeInterval(-400 * 86_400), end: now.addingTimeInterval(400 * 86_400), calendars: [calendar]))
    }
}

struct CalendarSettingsView: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage(CalendarSync.enabledKey) private var isOn = false
    @AppStorage(CalendarSync.amountsKey) private var showsAmounts = false
    @AppStorage(BuddyDay.calendarKey) private var seesDay = false
    @State private var status = ""

    var body: some View {
        Form {
            Section {
                Toggle(store.l("Add money dates to my calendar"), isOn: $isOn)
                if isOn { Toggle(store.l("Show amounts"), isOn: $showsAmounts) }
                if !status.isEmpty { Text(status).font(.caption).foregroundStyle(.secondary) }
            } footer: {
                Text(store.l("Bills, savings goals, free trials, returns and warranties go in a separate calendar called BUDget. It never changes your other events. If your calendar syncs with iCloud or Google, these dates will too."))
            }
            .listRowBackground(H2Theme.obsidianSurface)

            Section {
                Toggle(store.l("Let Buddy see my day"), isOn: $seesDay)
            } footer: {
                Text(store.l("Buddy looks at your next event to tell you when to leave. It stays on this device and nothing is changed."))
            }
            .listRowBackground(H2Theme.obsidianSurface)
        }
        .onChange(of: seesDay) { _, isOn in
            Task {
                if isOn, await BuddyDay.shared.allowCalendar() == false { seesDay = false; status = store.l("Allow full calendar access for BUDget in iPhone Settings.") }
                await BuddyDay.shared.refresh()
            }
        }
        .tint(store.activeAccent.primary)
        .h2HideScrollBackground()
        .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
        .navigationTitle(store.l("Calendar"))
        .h2InlineNavigationTitle()
        .onChange(of: isOn) { _, isOn in if isOn { sync() } else { CalendarSync.remove(); status = "" } }
        .onChange(of: showsAmounts) { sync() }
    }

    private func sync() {
        Task {
            switch await CalendarSync.refresh(for: store, asking: true) {
            case .done(let count): status = "\(store.l("Dates added:")) \(count)"
            case .denied:
                isOn = false
                status = store.l("Allow full calendar access for BUDget in iPhone Settings, so it can keep its own calendar up to date.")
            case .failed(let message): status = message
            }
        }
    }
}
