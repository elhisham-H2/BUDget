import Foundation

/// Calculations for profiles connected to BUDget Cloud.
///
/// This follows section 5 of `shared/SPEC.md` in the BUDget-Connected repository, which the web
/// and Android apps follow too. Money is in integer minor units. If a rule has to change, change
/// the spec first.
nonisolated enum CloudBudget {}

// MARK: - Dates

nonisolated extension CloudBudget {
    /// A calendar date with no time, written as `YYYY-MM-DD`.
    struct Day: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
        let year: Int
        let month: Int
        let day: Int

        init(year: Int, month: Int, day: Int) {
            self.year = year
            self.month = month
            self.day = day
        }

        /// Returns `nil` unless the text is a real date in `YYYY-MM-DD` form.
        init?(_ text: String) {
            let parts = text.split(separator: "-", omittingEmptySubsequences: false)
            guard parts.map(\.count) == [4, 2, 2],
                  text.utf8.allSatisfy({ $0 == 45 || (48...57).contains($0) }),
                  let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
                  (1...12).contains(month),
                  (1...Self.monthLength(year: year, month: month)).contains(day)
            else { return nil }
            self.init(year: year, month: month, day: day)
        }

        /// The date it is at `instant` in `timeZone`.
        init(_ instant: Date, in timeZone: TimeZone) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            let parts = calendar.dateComponents([.year, .month, .day], from: instant)
            self.init(year: parts.year!, month: parts.month!, day: parts.day!)
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let value = Day(text) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a YYYY-MM-DD date: \(text)")
            }
            self = value
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(description)
        }

        var description: String {
            "\(Self.pad(year, 4))-\(Self.pad(month, 2))-\(Self.pad(day, 2))"
        }

        static func < (a: Day, b: Day) -> Bool {
            (a.year, a.month, a.day) < (b.year, b.month, b.day)
        }

        static func monthLength(year: Int, month: Int) -> Int {
            switch month {
            case 2: (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
            case 4, 6, 9, 11: 30
            default: 31
            }
        }

        /// Days since a fixed point, for counting the days between two dates.
        var number: Int {
            // Counting years from March puts the leap day at the end of the year.
            let y = month > 2 ? year : year - 1
            let m = month > 2 ? month - 3 : month + 9
            return 365 * y + y / 4 - y / 100 + y / 400 + (153 * m + 2) / 5 + day
        }

        /// The given day of the month `offset` months away, or that month's last day if it is shorter.
        func inMonth(offsetBy offset: Int, day: Int) -> Day {
            let index = year * 12 + (month - 1) + offset
            let (y, m) = (index / 12, index % 12 + 1)
            return Day(year: y, month: m, day: min(day, Self.monthLength(year: y, month: m)))
        }

        private static func pad(_ value: Int, _ width: Int) -> String {
            let digits = String(value)
            return String(repeating: "0", count: max(0, width - digits.count)) + digits
        }
    }

    struct Cycle: Equatable, Codable, Sendable {
        let start: Day
        /// The first day of the next cycle.
        let end: Day
        /// Includes today.
        let daysLeft: Int

        /// The cycle that `today` is in. `startDay` is 1 to 28.
        init(containing today: Day, startDay: Int) {
            start = today.inMonth(offsetBy: today.day >= startDay ? 0 : -1, day: startDay)
            end = start.inMonth(offsetBy: 1, day: startDay)
            daysLeft = end.number - today.number
        }

        func contains(_ day: Day) -> Bool { start <= day && day < end }

        func dueDate(day: Int) -> Day {
            let first = start.inMonth(offsetBy: 0, day: day)
            return first >= start ? first : start.inMonth(offsetBy: 1, day: day)
        }
    }
}

// MARK: - Records

/// Only the fields the calculations use.
nonisolated extension CloudBudget {
    struct Ledger: Codable, Sendable {
        var profile: Profile
        var categories: [Category] = []
        var transactions: [Transaction] = []
        var bills: [Bill] = []
        var debts: [Debt] = []
        var savingsGoals: [SavingsGoal] = []
        var cards: [Card] = []
    }

    struct Profile: Codable, Sendable {
        var cycleStartDay: Int
        var manualAssetsMinor: Int
    }

    struct Category: Codable, Sendable {
        var id: String
        var limitMinor: Int
        var deletedAt: Date?
    }

    enum TransactionType: String, Codable, Sendable {
        case expense, income, transfer
    }

    struct Transaction: Codable, Sendable {
        var id: String
        var type: TransactionType
        var amountMinor: Int
        var localDate: Day
        var occurredAt: Date
        var categoryId: String?
        var cardId: String?
        var toCardId: String?
        var deletedAt: Date?
    }

    struct Bill: Codable, Sendable {
        var id: String
        var amountMinor: Int
        var reimbursementMinor: Int
        var dueDay: Int
        var lastPaidCycle: Day?
        var deletedAt: Date?
    }

    struct Debt: Codable, Sendable {
        var id: String
        var balanceMinor: Int
        var deletedAt: Date?
    }

    struct SavingsGoal: Codable, Sendable {
        var id: String
        var currentMinor: Int
        var deletedAt: Date?
    }

    struct Card: Codable, Sendable {
        var id: String
        var isCredit: Bool
        var anchorBalanceMinor: Int
        var anchorAt: Date
        var cashbackBps: Int
        var deletedAt: Date?
    }
}

// MARK: - Calculations

nonisolated extension CloudBudget {
    struct Summary: Equatable, Codable, Sendable {
        var cycle: Cycle
        var income: Int
        var expense: Int
        var net: Int
        var budget: Int
        var remaining: Int
        var safeToSpendToday: Int
        var savingsRateBps: Int
        var cashback: Int
        var spentByCategory: [String: Int]
        var uncategorized: Int
        var unpaidBills: Int
        var billDueDates: [String: Day]
        var cardBalances: [String: Int]
        var assets: Int
        var liabilities: Int
        var netWorth: Int
    }

    /// Computes `value * multiplier / divisor`, rounding halves up. `divisor` must be above 0.
    static func scale(_ value: Int, by multiplier: Int, over divisor: Int) -> Int {
        // Int128 keeps the product from overflowing.
        let n = 2 * Int128(value) * Int128(multiplier) + Int128(divisor)
        let d = 2 * Int128(divisor)
        let q = n / d
        return Int(n < 0 && n % d != 0 ? q - 1 : q)
    }

    /// The balance now: the known balance plus everything on the card after it.
    /// For a credit card this is the money owed, so below 0 means overpaid.
    static func balance(of card: Card, transactions: [Transaction]) -> Int {
        var moneyIn = 0
        for t in transactions where t.deletedAt == nil && t.occurredAt > card.anchorAt {
            switch t.type {
            case .transfer:
                if t.toCardId == card.id { moneyIn += t.amountMinor }
                if t.cardId == card.id { moneyIn -= t.amountMinor }
            case .income:
                if t.cardId == card.id { moneyIn += t.amountMinor }
            case .expense:
                if t.cardId == card.id { moneyIn -= t.amountMinor }
            }
        }
        return card.anchorBalanceMinor + (card.isCredit ? -moneyIn : moneyIn)
    }

    static func summarize(_ ledger: Ledger, today: Day) -> Summary {
        let cycle = Cycle(containing: today, startDay: ledger.profile.cycleStartDay)
        let categories = ledger.categories.filter { $0.deletedAt == nil }
        let cards = ledger.cards.filter { $0.deletedAt == nil }
        let bills = ledger.bills.filter { $0.deletedAt == nil }
        let transactions = ledger.transactions.filter { $0.deletedAt == nil }
        let inCycle = transactions.filter { cycle.contains($0.localDate) }

        var income = 0
        var expense = 0
        var cashback = 0
        var uncategorized = 0
        var spent = Dictionary(categories.map { ($0.id, 0) }, uniquingKeysWith: { a, _ in a })
        let cashbackBps = Dictionary(cards.map { ($0.id, $0.cashbackBps) }, uniquingKeysWith: { a, _ in a })

        for t in inCycle {
            switch t.type {
            case .income:
                income += t.amountMinor
            case .expense:
                expense += t.amountMinor
                if let bps = t.cardId.flatMap({ cashbackBps[$0] }) {
                    cashback += scale(t.amountMinor, by: bps, over: 10_000)
                }
                if let id = t.categoryId, spent[id] != nil {
                    spent[id]! += t.amountMinor
                } else {
                    uncategorized += t.amountMinor
                }
            case .transfer:
                break
            }
        }

        let net = income - expense
        let budget = categories.reduce(0) { $0 + $1.limitMinor }
        let remaining = budget - expense

        var balances: [String: Int] = [:]
        var cash = 0
        var creditOwed = 0
        for card in cards {
            let balance = balance(of: card, transactions: transactions)
            balances[card.id] = balance
            if card.isCredit { creditOwed += balance } else { cash += balance }
        }

        let savings = ledger.savingsGoals.filter { $0.deletedAt == nil }.reduce(0) { $0 + $1.currentMinor }
        let debt = ledger.debts.filter { $0.deletedAt == nil }.reduce(0) { $0 + $1.balanceMinor }
        let assets = savings + cash + ledger.profile.manualAssetsMinor
        let liabilities = debt + creditOwed

        return Summary(
            cycle: cycle,
            income: income,
            expense: expense,
            net: net,
            budget: budget,
            remaining: remaining,
            safeToSpendToday: max(0, remaining) / cycle.daysLeft,
            savingsRateBps: income > 0 && net > 0 ? scale(net, by: 10_000, over: income) : 0,
            cashback: cashback,
            spentByCategory: spent,
            uncategorized: uncategorized,
            unpaidBills: bills.filter { $0.lastPaidCycle != cycle.start }
                .reduce(0) { $0 + $1.amountMinor - $1.reimbursementMinor },
            billDueDates: Dictionary(bills.map { ($0.id, cycle.dueDate(day: $0.dueDay)) }, uniquingKeysWith: { a, _ in a }),
            cardBalances: balances,
            assets: assets,
            liabilities: liabilities,
            netWorth: assets - liabilities
        )
    }
}
