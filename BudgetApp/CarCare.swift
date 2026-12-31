import Foundation
import UserNotifications

// MARK: - What gets saved

/// Fill-ups & services for one car. Gas & service costs also count in Work & Taxes, under the same IDs.
struct CarLog: Codable, Equatable, Sendable {
    var fills: [FillUp] = []
    var services: [CarService] = []

    func converted(_ convert: (Double) -> Double) -> CarLog {
        var copy = self
        copy.fills = fills.map { var fill = $0; fill.total = convert(fill.total); return fill }
        copy.services = services.map { var item = $0; item.cost = convert(item.cost); return item }
        return copy
    }
}

struct FillUp: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var date = Date()
    var litres: Double = 0
    var total: Double = 0
    /// The number on the dashboard, in km.
    var odometer: Double = 0
    /// Fuel use can only be worked out between two full tanks.
    var isFull = true
    /// A fill-up before this one was never logged, so the count starts again here.
    var missedOne: Bool?
}

struct CarService: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var lastDate = Date()
    var lastOdometer: Double?
    var everyMonths: Int?
    var everyKilometres: Double?
    /// About what it costs, to put money aside.
    var cost: Double = 0
}

extension GrowthPlan {
    var carLog: CarLog {
        get { car ?? CarLog() }
        set { car = newValue == CarLog() ? nil : newValue }
    }
}

// MARK: - The numbers

enum CarMath {
    struct FuelUse: Equatable { var kilometres: Double, litres: Double, cost: Double
        var per100: Double { litres / kilometres * 100 }
        var costPerKilometre: Double { cost / kilometres }
    }

    /// One stretch for each pair of full tanks. Part fills in between are added to it.
    static func stretches(_ fills: [FillUp]) -> [FuelUse] {
        var result: [FuelUse] = []
        var start: Double?
        var litres = 0.0, cost = 0.0
        for fill in fills.sorted(by: { $0.odometer < $1.odometer }) {
            if fill.missedOne == true { (start, litres, cost) = (nil, 0, 0) }
            if start != nil { litres += fill.litres; cost += fill.total }
            guard fill.isFull else { continue }
            if let from = start, fill.odometer > from, litres > 0 {
                result.append(FuelUse(kilometres: fill.odometer - from, litres: litres, cost: cost))
            }
            (start, litres, cost) = (fill.odometer, 0, 0)
        }
        return result
    }

    static func overall(_ fills: [FillUp]) -> FuelUse? {
        let all = stretches(fills)
        guard !all.isEmpty else { return nil }
        return FuelUse(kilometres: all.reduce(0) { $0 + $1.kilometres }, litres: all.reduce(0) { $0 + $1.litres }, cost: all.reduce(0) { $0 + $1.cost })
    }

    /// Every date with a known odometer reading, oldest first.
    static func readings(_ log: CarLog) -> [(date: Date, odometer: Double)] {
        (log.fills.map { ($0.date, $0.odometer) } + log.services.compactMap { item in item.lastOdometer.map { (item.lastDate, $0) } })
            .filter { $0.1 > 0 }
            .sorted { ($0.0, $0.1) < ($1.0, $1.1) }
    }

    static func odometer(_ log: CarLog) -> Double? { readings(log).map(\.odometer).max() }

    /// Needs a week of readings, so one long drive doesn't throw it off.
    static func kilometresPerDay(_ log: CarLog) -> Double? {
        let all = readings(log)
        guard let first = all.first, let last = all.last else { return nil }
        let days = last.date.timeIntervalSince(first.date) / 86_400
        guard days >= 7, last.odometer > first.odometer else { return nil }
        return (last.odometer - first.odometer) / days
    }

    static func kilometres(_ log: CarLog, in year: Int, calendar: Calendar = .current) -> Double {
        let all = readings(log).filter { calendar.component(.year, from: $0.date) == year }.map(\.odometer)
        return (all.max() ?? 0) - (all.min() ?? 0)
    }

    /// Why a reading can't be right next to the others, or `nil` when it can.
    static func fits(_ odometer: Double, on date: Date, in log: CarLog, ignoring id: UUID, calendar: Calendar = .current) -> Bool {
        var others = log
        others.fills.removeAll { $0.id == id }
        others.services.removeAll { $0.id == id }
        let day = calendar.startOfDay(for: date)
        return readings(others).allSatisfy { other in
            let otherDay = calendar.startOfDay(for: other.date)
            return otherDay == day || (otherDay < day ? other.odometer <= odometer : other.odometer >= odometer)
        }
    }

    enum Status: Int, Comparable { case overdue, soon, fine
        static func < (a: Status, b: Status) -> Bool { a.rawValue < b.rawValue }
    }
    struct Due: Equatable { var status: Status, date: Date?, kilometresLeft: Double? }

    /// Whichever comes first: the months or the distance.
    static func due(_ item: CarService, in log: CarLog, now: Date = Date(), calendar: Calendar = .current) -> Due {
        let today = calendar.startOfDay(for: now)
        var dates: [Date] = []
        if let months = item.everyMonths, let date = calendar.date(byAdding: .month, value: months, to: calendar.startOfDay(for: item.lastDate)) { dates.append(date) }
        var left: Double?
        if let every = item.everyKilometres, let last = item.lastOdometer, let current = odometer(log) {
            let remaining = last + every - current
            left = remaining
            if remaining <= 0 { dates.append(today) }
            else if let perDay = kilometresPerDay(log), perDay > 0, let date = calendar.date(byAdding: .day, value: Int(min(remaining / perDay, 3_650)), to: today) { dates.append(date) }
        }
        let date = dates.min()
        let days = date.flatMap { calendar.dateComponents([.day], from: today, to: $0).day }
        let status: Status = if (left ?? 1) <= 0 || (days ?? 1) < 0 { .overdue } else if (left ?? .infinity) <= 500 || (days ?? .max) <= 14 { .soon } else { .fine }
        return Due(status: status, date: date, kilometresLeft: left)
    }

    /// What to put aside each month so the next services are already paid for.
    static func monthlySetAside(_ log: CarLog) -> Double {
        let perMonth = kilometresPerDay(log).map { $0 * 365.25 / 12 }
        return log.services.reduce(0) { sum, item in
            var months = item.everyMonths.map(Double.init) ?? .infinity
            if let every = item.everyKilometres, let perMonth, perMonth > 0 { months = min(months, every / perMonth) }
            return months.isFinite && months > 0 ? sum + item.cost / months : sum
        }
    }

    static let ideas: [(name: String, months: Int?, kilometres: Double?)] = [
        ("Oil change", 6, 8_000), ("Tire rotation", 6, 10_000), ("Swap winter & summer tires", 6, nil),
        ("Brake check", 12, 20_000), ("Cabin & air filters", 12, 20_000), ("Battery check", 12, nil), ("Insurance renewal", 12, nil),
    ]

    // MARK: Reminders

    private static let prefix = "h2_car_"

    /// The two services due soonest, a week ahead at 10 AM, or tomorrow when that has passed.
    static func refreshReminders(for store: AppDataStore, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard store.isSignedIn else { return }
        let log = store.growth.carLog
        for (item, date) in log.services.compactMap({ item in due(item, in: log, now: now).date.map { (item, $0) } }).sorted(by: { $0.1 < $1.1 }).prefix(2) {
            guard let when = reminderDate(due: date, now: now) else { continue }
            let content = UNMutableNotificationContent()
            content.title = "🚗 \(item.name)"
            content.body = store.l("It's coming up for your car. Book it when you have a minute.")
            content.sound = .default
            content.userInfo = ["deepLink": "budgetapp://tool/car"]
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: when)
            try? await center.add(UNNotificationRequest(identifier: prefix + item.id.uuidString, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    static func reminderDate(due: Date, now: Date, calendar: Calendar = .current) -> Date? {
        let choices = [calendar.date(byAdding: .day, value: -7, to: due), calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))]
        return choices.compactMap { $0.flatMap { calendar.date(bySettingHour: 10, minute: 0, second: 0, of: $0) } }.first { $0 > now }
    }
}
