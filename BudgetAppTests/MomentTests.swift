import Foundation
import SwiftUI
import Testing
@testable import BudgetApp

struct MomentTests {
    private func at(_ hour: Int) -> Date { Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 12, hour: hour))! }
    private func ids(_ facts: DayFacts) -> [String] { MomentMaker.moments(facts, time: { _ in "3:00" }, l: { $0 }).map(\.id) }

    @Test func moneyIsAlwaysThere() {
        var facts = DayFacts()
        facts.now = at(12)
        #expect(ids(facts) == ["money"])
    }

    @Test func theMostUrgentThingComesFirst() {
        var facts = DayFacts()
        facts.now = at(12)
        facts.overBy = "$10"
        facts.weather = .snow
        facts.daysUntilBirthday = 0
        facts.event = .init(title: "Class", start: facts.now.addingTimeInterval(45 * 60), latitude: 43.6, longitude: -79.6, travel: 40 * 60)
        #expect(ids(facts) == ["birthday", "travel", "weather", "money", "slow"])
        #expect(MomentMaker.moments(facts, time: { _ in "" }, l: { $0 })[1].title == "Leave now.")
    }

    @Test func onlyTheNextTwoBillsAreShown() {
        var facts = DayFacts()
        facts.now = at(12)
        facts.bills = [(0, "A"), (9, "B"), (2, "C"), (3, "D"), (-1, "E")].map { .init(id: UUID(), name: $0.1, amount: "$1", days: $0.0) }
        let bills = MomentMaker.moments(facts, time: { _ in "" }, l: { $0 }).filter { $0.place == .bill }
        #expect(bills.map(\.title) == ["A, $1", "C, $1"])
    }

    @Test func buddySaysGoodNightLate() {
        var facts = DayFacts()
        facts.now = at(23)
        facts.weather = .snow
        #expect(ids(facts) == ["night", "money"])
    }

    @Test func theMonthAddsUpDayByDay() {
        let now = at(12), day = 86_400.0
        func item(_ amount: Double, _ type: TransactionType, _ daysAgo: Double) -> AppTransaction {
            AppTransaction(title: "", amount: amount, type: type, categoryId: UUID(), date: now.addingTimeInterval(-daysAgo * day))
        }
        let points = MonthSpending.soFar([item(5, .expense, 0), item(7, .expense, 2), item(100, .income, 1), item(50, .expense, 20)], now: now)
        #expect(points.count == 12)
        #expect(points.last?.total == 12)
        #expect(points[9].total == 7)
        #expect(points[8].total == 0)
    }

    @Test func everyDrawingCanBeRead() {
        #expect(!Path(drawing: "M10 10H20V30Q5 5 1 1C1 2 3 4 5 6Z").isEmpty)
    }
}
