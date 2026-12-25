import Foundation
import Testing
@testable import BudgetApp

/// Checks the iPhone calculations against the cases every BUDget app has to pass.
/// `shared-test-cases.json` is a copy of `shared/test-cases.json` in BUDget-Connected.
struct CloudBudgetTests {
    private final class BundleToken {}

    private struct CaseFile: Decodable {
        let schemaVersion: Int
        let cases: [Case]
    }

    private struct Case: Decodable {
        let name: String
        let today: CloudBudget.Day
        let data: CloudBudget.Ledger
        let expected: CloudBudget.Summary
    }

    @Test func matchesEverySharedCase() throws {
        let url = try #require(Bundle(for: BundleToken.self).url(forResource: "shared-test-cases", withExtension: "json"))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let file = try decoder.decode(CaseFile.self, from: Data(contentsOf: url))

        #expect(file.schemaVersion == 1)
        #expect(file.cases.count == 5)
        for c in file.cases {
            #expect(CloudBudget.summarize(c.data, today: c.today) == c.expected, "\(c.name)")
        }
    }

    @Test func cyclesTileTheCalendarWithNoGaps() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        // Covers a new year and a leap day.
        let first = try #require(calendar.date(from: DateComponents(year: 2027, month: 12, day: 1)))
        let days = (0..<122).map { CloudBudget.Day(first.addingTimeInterval(Double($0) * 86_400), in: .gmt) }
        #expect(days.contains(CloudBudget.Day(year: 2028, month: 2, day: 29)))
        #expect(zip(days, days.dropFirst()).allSatisfy { $1.number - $0.number == 1 })

        for startDay in 1...28 {
            for today in days {
                let cycle = CloudBudget.Cycle(containing: today, startDay: startDay)
                #expect(cycle.contains(today) && cycle.daysLeft >= 1)
                #expect(CloudBudget.Cycle(containing: cycle.end, startDay: startDay).start == cycle.end)
                for day in [1, 15, 28, 29, 30, 31] {
                    #expect(cycle.contains(cycle.dueDate(day: day)), "\(today), start \(startDay), due \(day)")
                }
            }
        }
    }

    @Test func roundsHalvesUp() {
        #expect([5, 4, 15, -5].map { CloudBudget.scale($0, by: 1, over: 10) } == [1, 0, 2, 0])
    }

    @Test func largestAllowedAmountDoesNotOverflow() {
        let largest = 9_000_000_000_000
        #expect(CloudBudget.scale(largest, by: 100_000, over: 10_000) == largest * 10)
        #expect(CloudBudget.scale(largest * 1_000, by: 10_000, over: largest * 1_000) == 10_000)
    }

    @Test func todayDependsOnTheTimeZone() throws {
        let instant = try Date("2026-03-01T03:00:00Z", strategy: .iso8601)
        let toronto = try #require(TimeZone(identifier: "America/Toronto"))
        let muscat = try #require(TimeZone(identifier: "Asia/Muscat"))
        #expect(CloudBudget.Day(instant, in: toronto).description == "2026-02-28")
        #expect(CloudBudget.Day(instant, in: muscat).description == "2026-03-01")
    }

    @Test func rejectsTextThatIsNotADate() {
        for text in ["", "2026-3-01", "2026-02-29", "2026-13-01", "2026-00-10", "2026-01-00", "+026-01-01", "2026-01-01T00:00:00Z"] {
            #expect(CloudBudget.Day(text) == nil, "\(text)")
        }
        #expect(CloudBudget.Day("2028-02-29")?.description == "2028-02-29")
    }
}
