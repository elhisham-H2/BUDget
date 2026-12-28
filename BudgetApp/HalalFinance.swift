import Foundation

// MARK: - What gets saved

/// Investment accounts, gold & interest given away stay on this device (& in its backups). The tools below them can sync.
struct GrowthPlan: Codable, Equatable, Sendable {
    var accounts: [InvestmentAccount] = []
    var gold: [GoldHolding] = []
    /// Price of one gram of pure (24K) gold: today's market price, or the person's own.
    var goldPricePerGram: Double = 0
    /// Interest given to charity, by year.
    var interestGivenAway: [Int: Double] = [:]
    /// Optional, because saves from before this existed don't have it. Use `workLog`.
    var work: WorkLog?
    var trials: [FreeTrial]?
    var receipts: [KeptReceipt]?
    var car: CarLog?
    var hangouts: [Hangout]?
    /// `nil` follows the market price.
    var usesOwnGoldPrice: Bool?

    var isEmpty: Bool { self == GrowthPlan() }
    var accountsTotal: Double { accounts.reduce(0) { $0 + $1.balance } }
    var goldValue: Double { gold.reduce(0) { $0 + $1.pureGrams } * goldPricePerGram }
    var total: Double { accountsTotal + goldValue }

    func converted(_ convert: (Double) -> Double) -> GrowthPlan {
        var copy = self
        copy.goldPricePerGram = convert(goldPricePerGram)
        copy.gold = gold.map { var item = $0; item.paid = item.paid.map(convert); return item }
        copy.interestGivenAway = interestGivenAway.mapValues(convert)
        copy.work = work?.converted(convert)
        copy.car = car?.converted(convert)
        copy.hangouts = hangouts?.map { var plan = $0; plan.budget = convert(plan.budget); return plan }
        copy.trials = trials?.map { var trial = $0; trial.price = convert(trial.price); return trial }
        copy.receipts = receipts?.map { var receipt = $0; receipt.amount = convert(receipt.amount); return receipt }
        copy.accounts = accounts.map {
            var account = $0
            account.balance = convert(account.balance)
            account.contributed = convert(account.contributed)
            account.ownLimit = account.ownLimit.map(convert)
            return account
        }
        return copy
    }
}

struct InvestmentAccount: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var kind: InvestmentAccountKind
    var name: String
    var balance: Double = 0
    /// Added during `contributionYear`. Counts as zero once a new year starts.
    var contributed: Double = 0
    var contributionYear: Int
    /// The person's own room, which can differ from the general yearly limit.
    var ownLimit: Double?

    func contributed(in year: Int) -> Double { contributionYear == year ? contributed : 0 }
}

enum InvestmentAccountKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case tfsa, fhsa, rrsp, resp, k401, roth401k, ira, rothIRA, other

    var id: String { rawValue }

    /// Accounts that share one yearly limit, such as a traditional & a Roth IRA.
    enum LimitGroup: String, CaseIterable, Sendable { case tfsa, fhsa, rrsp, k401, ira }

    var title: String {
        switch self {
        case .tfsa: "TFSA"
        case .fhsa: "FHSA"
        case .rrsp: "RRSP"
        case .resp: "RESP"
        case .k401: "401(k)"
        case .roth401k: "Roth 401(k)"
        case .ira: "Traditional IRA"
        case .rothIRA: "Roth IRA"
        case .other: "Other investment account"
        }
    }

    /// `nil` when it isn't tied to a country.
    var currencyCode: String? {
        switch self {
        case .tfsa, .fhsa, .rrsp, .resp: "CAD"
        case .k401, .roth401k, .ira, .rothIRA: "USD"
        case .other: nil
        }
    }

    var limitGroup: LimitGroup? {
        switch self {
        case .tfsa: .tfsa
        case .fhsa: .fhsa
        case .rrsp: .rrsp
        case .k401, .roth401k: .k401
        case .ira, .rothIRA: .ira
        case .resp, .other: nil
        }
    }

    /// Pass this through `AppDataStore.l(_:)` before showing it.
    var explanation: String {
        switch self {
        case .tfsa: "Canada. Growth and withdrawals are tax-free. Unused room carries forward."
        case .fhsa: "Canada, for a first home. Contributions are deductible and a qualifying withdrawal is tax-free. $40,000 lifetime limit."
        case .rrsp: "Canada, for retirement. Your room is 18% of last year's earned income, up to the yearly limit."
        case .resp: "Canada, for a child's education. $50,000 lifetime limit per child, plus government grants."
        case .k401: "US, through work, before tax. Ask your plan for a halal fund, and check whether your employer adds money."
        case .roth401k: "US, through work, after tax. Shares its limit with a traditional 401(k)."
        case .ira: "US. Contributions may be deductible. Shares its limit with a Roth IRA."
        case .rothIRA: "US. Paid after tax, and qualified withdrawals are tax-free. High incomes can't contribute the full amount."
        case .other: "Any other account, such as a regular brokerage account."
        }
    }

    static func available(currencyCode: String) -> [InvestmentAccountKind] {
        let matching = allCases.filter { $0.currencyCode == nil || $0.currencyCode == currencyCode }
        return matching.count > 1 ? matching : allCases
    }
}

/// General yearly limits from the CRA & the IRS, before age 50 catch-up amounts.
enum ContributionLimits {
    static let years: [Int: [InvestmentAccountKind.LimitGroup: Double]] = [
        2026: [.tfsa: 7_000, .fhsa: 8_000, .rrsp: 33_810, .k401: 24_500, .ira: 7_500],
        2027: [.tfsa: 7_500, .fhsa: 8_000, .rrsp: 35_390, .k401: 25_500, .ira: 7_500],
    ]

    struct Status: Equatable, Identifiable, Sendable {
        var group: InvestmentAccountKind.LimitGroup
        var contributed: Double
        var limit: Double
        var isOwnLimit: Bool

        var id: InvestmentAccountKind.LimitGroup { group }
        var left: Double { max(0, limit - contributed) }
        var over: Double { max(0, contributed - limit) }
        var progress: Double { limit > 0 ? min(contributed / limit, 1) : 1 }
    }

    /// Only for accounts in the profile's currency, because the limits are fixed amounts in that currency.
    static func status(_ accounts: [InvestmentAccount], year: Int, currencyCode: String) -> [Status] {
        InvestmentAccountKind.LimitGroup.allCases.compactMap { group in
            let members = accounts.filter { $0.kind.limitGroup == group && $0.kind.currencyCode == currencyCode }
            guard !members.isEmpty else { return nil }
            let own = members.compactMap(\.ownLimit).min()
            guard let limit = own ?? years[year]?[group] else { return nil }
            return Status(group: group, contributed: members.reduce(0) { $0 + $1.contributed(in: year) }, limit: limit, isOwnLimit: own != nil)
        }
    }
}

struct GoldHolding: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var grams: Double
    var karat: Int = 24
    /// What it cost, to show how much it has gained or lost.
    var paid: Double?

    static let karats = [24, 22, 21, 18, 14, 10]
    static let gramsPerTroyOunce = 31.1034768
    var pureGrams: Double { grams * Double(karat) / 24 }
}

// MARK: - Halal calculations

enum HalalMath {
    /// 85 g of pure gold, the common measure of nisab.
    static let nisabGrams = 85.0
    static let zakatRate = 0.025

    struct Zakat: Equatable, Sendable {
        var wealth: Double
        var nisab: Double
        var due: Double
        var isDue: Bool { due > 0 }
    }

    /// `nil` until there's a gold price, because nisab can't be worked out without one.
    static func zakat(assets: Double, debtsDueNow: Double, goldPricePerGram: Double) -> Zakat? {
        guard goldPricePerGram > 0 else { return nil }
        let wealth = max(0, assets - max(0, debtsDueNow))
        let nisab = nisabGrams * goldPricePerGram
        return Zakat(wealth: wealth, nisab: nisab, due: wealth >= nisab ? (wealth * zakatRate).roundedToCents : 0)
    }

    static func purification(dividends: Double, impurePercent: Double) -> Double {
        (max(0, dividends) * min(max(impurePercent, 0), 100) / 100).roundedToCents
    }

    /// Money added at the end of each month. An example, never a promise.
    static func projection(start: Double, monthly: Double, years: Int, yearlyGrowthPercent: Double) -> (total: Double, paidIn: Double) {
        let months = max(0, years) * 12
        let rate = pow(1 + yearlyGrowthPercent / 100, 1.0 / 12) - 1
        var total = start
        for _ in 0..<months { total = total * (1 + rate) + monthly }
        return (total, start + monthly * Double(months))
    }

    /// The AAOIFI stock limits.
    struct StockScreen: Equatable, Sendable {
        var debtPercent: Double
        var interestDepositsPercent: Double
        var impureIncomePercent: Double

        var debtPasses: Bool { debtPercent < 30 }
        var depositsPass: Bool { interestDepositsPercent < 30 }
        var incomePasses: Bool { impureIncomePercent < 5 }
        var passes: Bool { debtPasses && depositsPass && incomePasses }
    }

    static func screen(marketValue: Double, debt: Double, interestDeposits: Double, revenue: Double, impureIncome: Double) -> StockScreen? {
        guard marketValue > 0, revenue > 0 else { return nil }
        return StockScreen(debtPercent: debt / marketValue * 100, interestDepositsPercent: interestDeposits / marketValue * 100,
                           impureIncomePercent: impureIncome / revenue * 100)
    }

    /// Reads "1,250.50", "12,5" & Arabic digits.
    static func amount(_ text: String) -> Double? {
        var cleaned = ""
        for character in text {
            if let digit = character.wholeNumberValue, (0...9).contains(digit) { cleaned += String(digit) }
            else if character == "٫" { cleaned += "." }
            else if character == "." || character == "," { cleaned.append(character) }
        }
        if !cleaned.contains("."), let comma = cleaned.lastIndex(of: ","), cleaned.filter({ $0 == "," }).count == 1,
           cleaned.distance(from: comma, to: cleaned.endIndex) != 4 {
            cleaned = cleaned.replacingOccurrences(of: ",", with: ".")
        }
        guard let value = Double(cleaned.replacingOccurrences(of: ",", with: "")) else { return nil }
        // An overpaid card has a balance below zero.
        let beforeDigits = text.prefix { !$0.isNumber }
        return beforeDigits.contains("-") || beforeDigits.contains("−") ? -value : value
    }
}

// MARK: - Staying free of interest

enum InterestCoach {
    struct CardPlan: Identifiable, Equatable, Sendable {
        var id: UUID
        var name: String
        var balance: Double
        var dueDate: Date
        var daysLeft: Int
        /// Roughly what 30 days of interest costs if this balance isn't paid.
        var costIfUnpaid: Double

        var isClear: Bool { balance <= 0 }
        var isUrgent: Bool { !isClear && daysLeft <= 5 }
    }

    struct DebtPlan: Identifiable, Equatable, Sendable {
        var id: UUID
        var name: String
        var balance: Double
        var rate: Double
        var costPerMonth: Double
        /// The payment doesn't even cover the interest, so the debt grows.
        var isGrowing: Bool
    }

    /// Unpaid cards first, in the order they're due.
    static func cards(_ cards: [WalletCard], now: Date = Date(), calendar: Calendar = .current) -> [CardPlan] {
        let today = calendar.startOfDay(for: now)
        return cards.filter(\.isCredit).map { card in
            let due = nextDue(day: card.dueDayOfMonth, from: today, calendar: calendar)
            return CardPlan(
                id: card.id, name: card.nickname, balance: card.currentBalance, dueDate: due,
                daysLeft: calendar.dateComponents([.day], from: today, to: due).day ?? 0,
                costIfUnpaid: cost(card.currentBalance, rate: card.apr, days: 30)
            )
        }
        .sorted { ($0.isClear ? 1 : 0, $0.daysLeft, $0.name) < ($1.isClear ? 1 : 0, $1.daysLeft, $1.name) }
    }

    /// Highest rate first, because that's where extra money saves the most.
    static func debts(_ debts: [DebtItem]) -> [DebtPlan] {
        debts.filter { $0.totalBalance > 0 }.map {
            let monthly = cost($0.totalBalance, rate: $0.interestRateAPR, days: 365.0 / 12)
            return DebtPlan(id: $0.id, name: $0.name, balance: $0.totalBalance, rate: $0.interestRateAPR, costPerMonth: monthly,
                            isGrowing: monthly > 0 && $0.monthlyPayment <= monthly)
        }
        .sorted { ($0.rate, $0.balance) > ($1.rate, $1.balance) }
    }

    static func cost(_ balance: Double, rate: Double, days: Double) -> Double {
        (max(0, balance) * max(0, rate) / 100 * days / 365).roundedToCents
    }

    /// Uses the last day of shorter months.
    static func nextDue(day: Int, from today: Date, calendar: Calendar) -> Date {
        for offset in 0...1 {
            guard let month = calendar.date(byAdding: .month, value: offset, to: today),
                  let start = calendar.dateInterval(of: .month, for: month)?.start,
                  let length = calendar.range(of: .day, in: .month, for: month)?.count,
                  let due = calendar.date(byAdding: .day, value: min(max(day, 1), length) - 1, to: start) else { continue }
            if due >= today { return due }
        }
        return today
    }

    /// Three days before the due day, on a day that every month has.
    static func reminderDay(dueDay: Int) -> Int {
        let day = min(max(dueDay, 1), 31) - 3
        return day >= 1 ? day : day + 28
    }

    static func isInterest(_ transaction: AppTransaction) -> Bool {
        let text = [transaction.title, transaction.statementDescriptor ?? ""].joined(separator: " ").lowercased()
        guard text.range(of: #"\binterest[- ]free\b|\b(no|zero|0%) interest\b"#, options: .regularExpression) == nil else { return false }
        return text.range(of: #"\binterest\b|\bint (chg|charge|pymt|paid)\b|فائدة|فوائد|الفوائد"#, options: .regularExpression) != nil
    }

    static func interest(_ type: TransactionType, in transactions: [AppTransaction], year: Int, calendar: Calendar = .current) -> Double {
        transactions.filter { $0.type == type && calendar.component(.year, from: $0.date) == year && isInterest($0) }
            .reduce(0) { $0 + $1.amount }
    }

    /// Days since the last interest charge, or since the first transaction if there never was one.
    static func interestFreeDays(_ transactions: [AppTransaction], now: Date = Date(), calendar: Calendar = .current) -> Int? {
        let past = transactions.filter { $0.date <= now }
        let lastCharge = past.filter { $0.type == .expense && isInterest($0) }.map(\.date).max()
        guard let start = lastCharge ?? past.map(\.date).min() else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: now)).day
    }
}
