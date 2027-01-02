import Foundation
import FoundationModels

@Generable
struct ParsedTransactionDraft: Sendable {
    @Guide(description: "Short clean merchant name or income source, e.g. 'Corner Cafe' or 'Freelance Payout'")
    var title: String

    @Guide(description: "Positive numeric dollar amount extracted from text")
    var amount: Double

    @Guide(description: "True if this is money received/income/paycheck/refund, false if an expense or purchase")
    var isIncome: Bool

    @Guide(description: "Best matching category name from the user's available categories")
    var categoryHint: String

    @Guide(description: "Optional city, store branch, or location if mentioned")
    var locationName: String?

    @Guide(description: "Optional concise memo or item summary")
    var notes: String?

    @Guide(description: "True if this sounds like a recurring monthly subscription or bill")
    var isRecurring: Bool
}

/// The score & lists are worked out from the budget, so they can't be wrong. Apple Intelligence only words the summary.
struct FinancialCoachReport: Sendable {
    var headline: String
    var healthScore: Int
    var summary: String
    var wins: [String]
    var watchOuts: [String]
    var actionSteps: [String]
}

@Generable
struct CoachSummary: Sendable {
    @Guide(description: "2 friendly, plain sentences that only repeat the facts given")
    var text: String
}

@Generable
struct CoachChatReply: Sendable {
    @Guide(description: "Clear, helpful financial answer grounded in the user's actual numbers in 2-4 sentences")
    var answer: String

    @Guide(description: "One short actionable next step")
    var suggestedAction: String
}

/// Apple's on-device model can stall. This gives up on time, so the built-in answers can take over.
@MainActor
enum TimeLimit {
    private final class Waiter<Value> {
        var continuation: CheckedContinuation<Value, any Error>?

        func finish(_ result: Result<Value, any Error>) {
            continuation?.resume(with: result)
            continuation = nil
        }
    }

    static func run<Value: Sendable>(
        _ limit: Duration = .seconds(20),
        _ work: @escaping @MainActor () async throws -> Value
    ) async throws -> Value {
        let waiter = Waiter<Value>()
        return try await withCheckedThrowingContinuation { continuation in
            waiter.continuation = continuation
            let job = Task { @MainActor in
                do { waiter.finish(.success(try await work())) } catch { waiter.finish(.failure(error)) }
            }
            Task { @MainActor in
                try? await Task.sleep(for: limit)
                job.cancel()
                waiter.finish(.failure(CancellationError()))
            }
        }
    }
}

enum FinanceIntelligenceService {
    static var isAppleIntelligenceAvailable: Bool {
        SystemLanguageModel.default.isAvailable
    }

    static var availabilityLabel: String {
        switch SystemLanguageModel.default.availability {
        case .available:
            return "Apple Intelligence Active"
        case .unavailable(.deviceNotEligible):
            return "Smart Local Engine"
        case .unavailable(.appleIntelligenceNotEnabled):
            return "Smart Local Engine (Enable Apple Intelligence in Settings)"
        case .unavailable(.modelNotReady):
            return "On-Device Model Preparing…"
        @unknown default:
            return "Smart Local Engine"
        }
    }

    // MARK: - Natural Language Transaction Parsing

    static func parseNaturalLanguageTransaction(
        _ input: String,
        categories: [BudgetCategory]
    ) async -> ParsedTransactionDraft {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ParsedTransactionDraft(
                title: "",
                amount: 0,
                isIncome: false,
                categoryHint: categories.first?.name ?? "Food & Dining",
                locationName: nil,
                notes: nil,
                isRecurring: false
            )
        }

        if SystemLanguageModel.default.isAvailable {
            let categoryNames = categories.map { $0.name }.joined(separator: ", ")
            let session = LanguageModelSession(
                instructions: """
                You parse natural language financial entries into structured transactions.
                Available categories: \(categoryNames).
                Always pick the closest matching category name for categoryHint.
                Extract positive dollar amount even if written without $ sign.
                """
            )
            do {
                let response = try await TimeLimit.run {
                    try await session.respond(
                        to: "Parse this transaction entry: \"\(trimmed)\"",
                        generating: ParsedTransactionDraft.self
                    ).content
                }
                if response.amount > 0 || !response.title.isEmpty {
                    return response
                }
            } catch {
                // Fall back to deterministic parser below
            }
        }

        return deterministicParse(trimmed, categories: categories)
    }

    // MARK: - Receipt OCR Parsing

    static func parseReceiptText(
        _ rawText: String,
        categories: [BudgetCategory]
    ) async -> ParsedTransactionDraft {
        if SystemLanguageModel.default.isAvailable {
            let categoryNames = categories.map { $0.name }.joined(separator: ", ")
            let session = LanguageModelSession(
                instructions: """
                You extract merchant name, final total paid (not subtotal or tax alone), and best category from noisy OCR receipt text.
                Available categories: \(categoryNames).
                """
            )
            do {
                let clipped = String(rawText.prefix(2500))
                let response = try await TimeLimit.run {
                    try await session.respond(
                        to: "Extract the merchant and final total from this receipt OCR:\n\(clipped)",
                        generating: ParsedTransactionDraft.self
                    ).content
                }
                if response.amount > 0 {
                    return response
                }
            } catch {
                // Fall through to deterministic receipt parser
            }
        }

        return deterministicReceiptParse(rawText, categories: categories)
    }

    // MARK: - Financial Coach Audit

    @MainActor
    static func generateFinancialAudit(store: AppDataStore) async -> FinancialCoachReport {
        if store.transactions.isEmpty, store.monthlyBills.isEmpty, store.planTotalIncome == 0 { return starterReport }
        var report = audit(store: store)
        guard SystemLanguageModel.default.isAvailable else { return report }

        let facts = ([report.headline, report.summary] + report.watchOuts + report.wins).joined(separator: "\n")
        let session = LanguageModelSession(
            instructions: """
            You are H², the friendly financial buddy inside the BUDget app. Say the facts you're given in 2 short, kind, plain sentences.
            Keep every number exactly as written. Don't add numbers, advice or opinions, and never say something is going well unless the facts do.
            """
        )
        let words = try? await TimeLimit.run { try await session.respond(to: facts, generating: CoachSummary.self).content.text }
        if let words, !words.isEmpty, usesOnlyNumbers(in: facts, words) {
            report.summary = words
        }
        return report
    }

    /// Catches made-up amounts: every number in `text` has to be in `facts` too.
    static func usesOnlyNumbers(in facts: String, _ text: String) -> Bool {
        func numbers(_ value: String) -> Set<String> {
            Set(value.matches(of: /\d[\d,]*(?:\.\d+)?/).map { String($0.output).replacingOccurrences(of: ",", with: "") })
        }
        return numbers(text).isSubset(of: numbers(facts))
    }

    /// For a budget with nothing in it yet, where any advice would be made up.
    private static let starterReport = FinancialCoachReport(
        headline: "Fresh start, ready when you are",
        healthScore: 100,
        summary: "There's nothing in this budget yet. Add your income and a few bills, and I'll have real advice for you.",
        wins: ["A clean slate, nothing to fix"],
        watchOuts: ["Nothing to watch yet"],
        actionSteps: ["Add your monthly income in Plan", "Add your regular bills", "Log your first purchase"]
    )

    // MARK: - On-Device Conversational Tool Calling Context

    nonisolated struct CoachToolContext: Sendable {
        struct TxItem: Sendable {
            let title: String
            let amount: Double
            let isIncome: Bool
            let dateString: String
        }
        struct CardPickItem: Sendable {
            let categoryTitle: String
            let cardName: String
            let effectiveRate: Double
            let reason: String
        }

        let currentLowestRunway30: Double
        let currentEndingRunway30: Double
        let safeToSpendToday: Double
        let moneyLeft: Double
        let currencyLocale: String
        let transactions: [TxItem]
        let cardPicks: [CardPickItem]
    }

    @MainActor
    private static func makeToolContext(store: AppDataStore) -> CoachToolContext {
        let runway30 = CashFlowRunwayEngine.simulate(
            startingCash: store.moneyLeft,
            monthlyBills: store.monthlyBills,
            debts: store.debts,
            incomeSources: store.incomeSources,
            transactions: store.transactions,
            horizonDays: 30
        )
        let txItems = store.transactions.prefix(300).map {
            CoachToolContext.TxItem(
                title: $0.title,
                amount: $0.amount,
                isIncome: $0.type == .income,
                dateString: $0.date.formatted(date: .abbreviated, time: .omitted)
            )
        }
        let picks: [CoachToolContext.CardPickItem] = SpendPerkCategory.allCases.compactMap { cat in
            guard let best = CardRewardsOptimizer.bestCard(for: cat, in: store.cards) else { return nil }
            return CoachToolContext.CardPickItem(
                categoryTitle: cat.title,
                cardName: "\(best.card.nickname) (••\(best.card.last4))",
                effectiveRate: best.effectiveRate,
                reason: best.reason
            )
        }
        return CoachToolContext(
            currentLowestRunway30: runway30.lowestBalance,
            currentEndingRunway30: runway30.endingBalance,
            safeToSpendToday: store.safeToSpendToday,
            moneyLeft: store.moneyLeft,
            currencyLocale: store.activeLocaleIdentifier,
            transactions: txItems,
            cardPicks: picks
        )
    }

    private nonisolated static func toolMoney(_ value: Double, localeId: String) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = Locale(identifier: localeId)
        f.maximumFractionDigits = 2
        return f.string(from: NSNumber(value: value)) ?? String(format: "$%.2f", value)
    }

    nonisolated struct RunwayWhatIfTool: Tool {
        let name = "simulateCashflowRunway"
        let description = "Simulates 30-day Cash-Flow Runway impact of a one-time purchase"
        let context: CoachToolContext

        @Generable
        struct Arguments: Sendable {
            @Guide(description: "Planned one-time expense amount in currency")
            var purchaseAmount: Double
        }

        func call(arguments: Arguments) async throws -> String {
            let amt = max(0, arguments.purchaseAmount)
            let afterLowest = context.currentLowestRunway30 - amt
            let afterEnding = context.currentEndingRunway30 - amt
            let healthy = afterLowest >= 0
            return "Planned purchase of \(toolMoney(amt, localeId: context.currencyLocale)): 30-day lowest projected balance shifts from \(toolMoney(context.currentLowestRunway30, localeId: context.currencyLocale)) to \(toolMoney(afterLowest, localeId: context.currencyLocale)), ending balance \(toolMoney(afterEnding, localeId: context.currencyLocale)). Status: \(healthy ? "Healthy (stays positive)" : "Warning (dips below zero)")."
        }
    }

    nonisolated struct BestCardTool: Tool {
        let name = "pickBestRewardsCard"
        let description = "Finds the highest cashback or rewards wallet card for a spend category"
        let context: CoachToolContext

        @Generable
        struct Arguments: Sendable {
            @Guide(description: "Category or merchant keyword such as groceries, dining, gas, travel, bills, or everyday")
            var categoryOrMerchant: String
        }

        func call(arguments: Arguments) async throws -> String {
            let q = arguments.categoryOrMerchant.lowercased()
            if let hit = context.cardPicks.first(where: { q.contains($0.categoryTitle.lowercased()) || $0.categoryTitle.lowercased().contains(q) }) ?? context.cardPicks.last {
                return "Best card for \(hit.categoryTitle): \(hit.cardName) earning \(String(format: "%.1f", hit.effectiveRate))% (\(hit.reason))."
            }
            return "No wallet cards configured yet; pay from chequing or log a card in Wallet."
        }
    }

    nonisolated struct QueryMerchantSpendTool: Tool {
        let name = "queryMerchantSpend"
        let description = "Totals spending and visit count for a specific merchant or keyword from the user's ledger"
        let context: CoachToolContext

        @Generable
        struct Arguments: Sendable {
            @Guide(description: "Merchant name or keyword to search")
            var merchantName: String
        }

        func call(arguments: Arguments) async throws -> String {
            let q = arguments.merchantName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !q.isEmpty else { return "Empty merchant query." }
            let matches = context.transactions.filter { !$0.isIncome && $0.title.localizedCaseInsensitiveContains(q) }
            let total = matches.reduce(0.0) { $0 + $1.amount }
            if matches.isEmpty {
                return "No expense entries matching '\(q)' found in recent transactions."
            }
            let latest = matches.first?.dateString ?? ""
            return "Found \(matches.count) charges matching '\(q)' totaling \(toolMoney(total, localeId: context.currencyLocale)) (most recent: \(latest))."
        }
    }

    // MARK: - Interactive Coach Q&A

    @MainActor
    static func askCoach(question: String, store: AppDataStore) async -> CoachChatReply {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let contextPrompt = buildFinancialContext(store: store)
        let toolCtx = makeToolContext(store: store)

        if SystemLanguageModel.default.isAvailable {
            let session = LanguageModelSession(
                tools: [
                    RunwayWhatIfTool(context: toolCtx),
                    BestCardTool(context: toolCtx),
                    QueryMerchantSpendTool(context: toolCtx)
                ],
                instructions: """
                You are H², the financial buddy inside the BUDget app. Answer the user's money question concisely using their real budget data below and call tools when simulating a purchase, checking merchant history, or recommending the best card.
                Be practical, specific, and encouraging like a smart financial buddy.
                Use only the numbers provided by the context and tool outputs. Never call unpaid bills or missed insurance a saving, and say so plainly when they're over budget.
                \(contextPrompt)\(BuddyMemory.shared.context)
                """
            )
            do {
                let response = try await TimeLimit.run {
                    try await session.respond(
                        to: trimmed,
                        generating: CoachChatReply.self
                    ).content
                }
                return response
            } catch {
                // Fallback
            }
        }

        return deterministicQA(question: trimmed, store: store)
    }

    // MARK: - Context Builder & Deterministic Engines

    @MainActor
    private static func buildFinancialContext(store: AppDataStore) -> String {
        let cats = store.categories.map { cat in
            let spent = store.spentForCategory(id: cat.id)
            return "- \(cat.name): spent \(spent.formattedCurrency) / limit \(cat.budgetLimit.formattedCurrency)"
        }.joined(separator: "\n")

        let unpaidBills = store.upcomingUnpaidBills.prefix(5).map {
            "\($0.name) (\($0.netAmount.formattedCurrency) due day \($0.dayOfMonth))"
        }.joined(separator: ", ")

        let debtSummary = store.debts.filter { $0.totalBalance > 0 }.map {
            "\($0.name): \($0.totalBalance.formattedCurrency) @ \($0.interestRateAPR)% APR"
        }.joined(separator: ", ")

        return """
        Plan Monthly Income: \(store.planTotalIncome.formattedCurrency)
        Plan Reimbursements: \(store.planTotalReimbursements.formattedCurrency)
        Plan Fixed Bills: \(store.planFixedBills.formattedCurrency)
        Plan Debt Payments: \(store.planTotalDebt.formattedCurrency)
        Plan Projected Savings: \(store.planProjectedSavings.formattedCurrency)
        Live Income Logged: \(store.totalIncome.formattedCurrency)
        Live Expenses Logged: \(store.totalExpense.formattedCurrency)
        Live Net Balance: \(store.netBalance.formattedCurrency)
        Total Budget Limit: \(store.totalBudgetLimit.formattedCurrency)
        Budget Status: \(store.totalExpense > store.totalBudgetLimit ? "OVER BUDGET by \((store.totalExpense - store.totalBudgetLimit).formattedCurrency)" : "Within budget")
        Money Left In Accounts: \(store.moneyLeft.formattedCurrency)
        Safe-to-Spend Today: \(store.safeToSpendToday.formattedCurrency) (\(store.daysRemainingInMonth) days left in month)
        Projected Month-End Spend: \(store.projectedMonthEndSpend.formattedCurrency)
        Annualized Subscriptions: \(store.annualizedSubscriptionCost.formattedCurrency)/year
        Categories:
        \(cats)
        Upcoming Unpaid Bills: \(unpaidBills.isEmpty ? "None" : unpaidBills)
        Active Debts: \(debtSummary.isEmpty ? "None" : debtSummary)
        Total Savings Accumulated: \(store.totalSavingsAccumulated.formattedCurrency) of \(store.totalSavingsTarget.formattedCurrency)
        """
    }

    static func deterministicParse(_ input: String, categories: [BudgetCategory]) -> ParsedTransactionDraft {
        let lower = input.lowercased()
        let isIncome = lower.contains("income") || lower.contains("salary") ||
            lower.contains("paycheck") || lower.contains("freelance") ||
            lower.contains("bonus") || lower.contains("refund") ||
            lower.contains("received") || lower.contains("deposit") ||
            lower.contains("got ")

        let isRecurring = lower.contains("monthly") || lower.contains("subscription") ||
            lower.contains("rent") || lower.contains("streaming") ||
            lower.contains("music") || lower.contains("bill")

        // A number with a $ wins over a bare one. Thousands can have commas, as in $2,000.
        var extractedAmount = 0.0
        var cleanedTitle = input
        let number = #"([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)"#
        for pattern in [#"\$\s*"# + number, #"\s*"# + number] {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
                  let numRange = Range(match.range(at: 1), in: input),
                  let fullRange = Range(match.range, in: input),
                  let val = Double(input[numRange].replacingOccurrences(of: ",", with: "")) else { continue }
            extractedAmount = val
            cleanedTitle.removeSubrange(fullRange)
            break
        }

        // Remove common filler words
        let fillers = ["spent ", "paid ", "bought ", "logged ", "log ", "add ", "got ", "received ", "i ", "a ", "at ", "for ", "on ", "from "]
        var titleCandidate = cleanedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        while let filler = fillers.first(where: { titleCandidate.lowercased().hasPrefix($0) }) {
            titleCandidate = titleCandidate.dropFirst(filler.count).trimmingCharacters(in: .whitespaces)
        }
        titleCandidate = titleCandidate
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if titleCandidate.isEmpty {
            titleCandidate = isIncome ? "Income Deposit" : "Quick Expense"
        } else {
            titleCandidate = titleCandidate.capitalized
        }

        let categoryMatch = matchCategory(for: lower, categories: categories)

        return ParsedTransactionDraft(
            title: titleCandidate,
            amount: extractedAmount,
            isIncome: isIncome,
            categoryHint: categoryMatch,
            locationName: nil,
            notes: "Parsed via Smart Entry",
            isRecurring: isRecurring
        )
    }

    static func deterministicReceiptParse(_ rawText: String, categories: [BudgetCategory]) -> ParsedTransactionDraft {
        let lines = rawText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let merchant = lines.first(where: { line in
            line.count >= 3 && line.rangeOfCharacter(from: .letters) != nil
        }) ?? "Scanned Receipt"

        // Look for lines containing TOTAL / AMOUNT DUE / BALANCE first, else pick max reasonable amount
        let amountRegex = try? NSRegularExpression(pattern: #"\$?\s*([0-9]+\.[0-9]{2})"#)
        var prioritizedAmount: Double?
        var maxAmount = 0.0

        for line in lines {
            let lower = line.lowercased()
            let nsLine = line as NSString
            let matches = amountRegex?.matches(in: line, range: NSRange(location: 0, length: nsLine.length)) ?? []
            for m in matches {
                let numStr = nsLine.substring(with: m.range(at: 1))
                if let val = Double(numStr) {
                    if val > maxAmount && val < 50000 {
                        maxAmount = val
                    }
                    if lower.contains("total") && !lower.contains("sub") {
                        prioritizedAmount = val
                    }
                }
            }
        }

        let finalAmount = prioritizedAmount ?? maxAmount
        let catHint = matchCategory(for: rawText.lowercased(), categories: categories)

        return ParsedTransactionDraft(
            title: merchant.capitalized,
            amount: finalAmount,
            isIncome: false,
            categoryHint: catHint,
            locationName: nil,
            notes: "Scanned from receipt",
            isRecurring: false
        )
    }

    private static func matchCategory(for lowerText: String, categories: [BudgetCategory]) -> String {
        if lowerText.contains("coffee") || lowerText.contains("cafe") || lowerText.contains("starbucks") ||
            lowerText.contains("lunch") || lowerText.contains("dinner") || lowerText.contains("grocer") ||
            lowerText.contains("food") || lowerText.contains("uber eats") || lowerText.contains("restaurant") ||
            lowerText.contains("pizza") || lowerText.contains("chipotle") {
            return categories.first(where: { $0.name.localizedCaseInsensitiveContains("Food") })?.name ?? categories.first?.name ?? "Food & Dining"
        }
        if lowerText.contains("rent") || lowerText.contains("hydro") || lowerText.contains("util") || lowerText.contains("electric") {
            return categories.first(where: { $0.name.localizedCaseInsensitiveContains("Shelter") })?.name ?? categories.first?.name ?? "Shelter & Utilities"
        }
        if lowerText.contains("streaming") || lowerText.contains("music") || lowerText.contains("internet") ||
            lowerText.contains("telecom") || lowerText.contains("subscription") || lowerText.contains("cloud") {
            return categories.first(where: { $0.name.localizedCaseInsensitiveContains("Sub") })?.name ?? categories.first?.name ?? "Subscriptions & Bills"
        }
        if lowerText.contains("visa") || lowerText.contains("loan") || lowerText.contains("debt") || lowerText.contains("credit") {
            return categories.first(where: { $0.name.localizedCaseInsensitiveContains("Debt") })?.name ?? categories.first?.name ?? "Debt Payments"
        }
        return categories.first(where: { $0.name.localizedCaseInsensitiveContains("Random") || $0.name.localizedCaseInsensitiveContains("Miscellaneous Exp") })?.name ?? categories.first?.name ?? "General"
    }

    @MainActor
    static func audit(store: AppDataStore) -> FinancialCoachReport {
        let limit = store.totalBudgetLimit, spent = store.totalExpense
        let used = store.overallBudgetProgress
        let over = max(0, spent - limit)
        let saves = store.planProjectedSavings
        let unpaid = store.upcomingUnpaidBills.filter { $0.netAmount > 0 }
        let overCategories = store.categories
            .map { (name: $0.name, over: store.spentForCategory(id: $0.id) - $0.budgetLimit, limit: $0.budgetLimit) }
            .filter { $0.limit > 0 && $0.over > 0.005 }
            .sorted { $0.over > $1.over }
        let costlyDebt = store.debts.filter { $0.interestRateAPR >= 15 && $0.totalBalance > 0 }.max { $0.interestRateAPR < $1.interestRateAPR }
        let hasLimit = limit > 0

        var score = 90
        if hasLimit, used > 1 { score -= min(45, 20 + Int((used - 1) * 50)) } else if hasLimit, used > 0.85 { score -= 12 }
        if saves < 0 { score -= 10 }
        if store.moneyLeft < unpaid.reduce(0, { $0 + $1.netAmount }) { score -= 10 }
        if costlyDebt != nil { score -= 5 }
        score = min(max(score, 10), 99)

        let headline: String
        if spent == 0 { headline = "Clean slate, ready to track" }
        else if !hasLimit { headline = "Add budget limits to see your pace" }
        else if over > 0 { headline = "Over this month's budget by \(over.formattedCurrency)" }
        else if used > 0.85 { headline = "Close to this month's budget" }
        else { headline = "On track, with room left" }

        var summary = hasLimit
            ? "You've spent \(spent.formattedCurrency) of your \(limit.formattedCurrency) budget, with \(store.daysRemainingInMonth) days left in the month."
            : "You've spent \(spent.formattedCurrency) this month."
        summary += " You have \(store.moneyLeft.formattedCurrency) left in your accounts."

        var wins: [String] = []
        if hasLimit, over == 0, spent > 0 { wins.append("You're within budget, with \((limit - spent).formattedCurrency) to go.") }
        if saves > 0 { wins.append("Your plan leaves \(saves.formattedCurrency) after bills & debt.") }
        if store.totalIncome > spent, spent > 0 { wins.append("You brought in \((store.totalIncome - spent).formattedCurrency) more than you spent.") }
        if store.planTotalReimbursements > 0 { wins.append("\(store.planTotalReimbursements.formattedCurrency) of your bills gets paid back to you.") }
        if store.totalSavingsAccumulated > 0 { wins.append("You've saved \(store.totalSavingsAccumulated.formattedCurrency) toward your goals.") }
        if wins.isEmpty { wins.append("You're keeping track, and that's where every fix starts.") }

        var watchOuts: [String] = []
        if let first = unpaid.first {
            let total = unpaid.reduce(0) { $0 + $1.netAmount }
            watchOuts.append("\(unpaid.count) unpaid bill\(unpaid.count == 1 ? "" : "s"), \(total.formattedCurrency) in total. Next is \(first.name), \(first.netAmount.formattedCurrency).")
        }
        for item in overCategories.prefix(2) { watchOuts.append("\(item.name) is \(item.over.formattedCurrency) over its limit.") }
        if saves < 0 { watchOuts.append("Your plan is short by \((-saves).formattedCurrency) a month.") }
        if let costlyDebt { watchOuts.append("\(costlyDebt.name) charges \(costlyDebt.interestRateAPR.formatted())% interest.") }
        if watchOuts.isEmpty { watchOuts.append("Nothing urgent right now.") }

        var steps: [String] = []
        if let first = unpaid.first { steps.append("Set aside \(first.netAmount.formattedCurrency) for \(first.name) before anything extra.") }
        if let item = overCategories.first { steps.append("Pause \(item.name) if you can, or raise its limit if it's too low to be real.") }
        else if store.safeToSpendToday > 0 { steps.append("Keep today under \(store.safeToSpendToday.formattedCurrency).") }
        if saves < 0 { steps.append("Look through your subscriptions in Plan and remove one you don't use.") }
        if let costlyDebt { steps.append("Put anything extra on \(costlyDebt.name) first, since it costs the most.") }
        if steps.isEmpty { steps.append("Keep logging as you go.") }

        return FinancialCoachReport(
            headline: headline,
            healthScore: score,
            summary: summary,
            wins: Array(wins.prefix(3)),
            watchOuts: Array(watchOuts.prefix(4)),
            actionSteps: Array(steps.prefix(3))
        )
    }

    @MainActor
    private static func deterministicQA(question: String, store: AppDataStore) -> CoachChatReply {
        let lower = question.lowercased()

        // Detect affordability or runway what-if question like "can i afford 450" or "spend $120"
        if let regex = try? NSRegularExpression(pattern: #"\$?\s*([0-9]+(?:\.[0-9]{1,2})?)"#),
           let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
           let numRange = Range(match.range(at: 1), in: lower),
           let amount = Double(lower[numRange]),
           (lower.contains("afford") || lower.contains("buy") || lower.contains("spend") || lower.contains("runway")) {
            let check = store.affordabilityCheck(amount: amount)
            let runway = CashFlowRunwayEngine.simulate(
                startingCash: store.moneyLeft,
                monthlyBills: store.monthlyBills,
                debts: store.debts,
                incomeSources: store.incomeSources,
                transactions: store.transactions,
                horizonDays: 30
            )
            let lowestAfter = runway.lowestBalance - amount
            let runwayLine = "30d runway lowest balance shifts to \(lowestAfter.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier))."
            return CoachChatReply(
                answer: "\(check.verdictHeadline): \(check.verdictDetail) \(runwayLine)",
                suggestedAction: check.canAffordSafely && lowestAfter >= 0
                    ? "Open Checkout HUD to pick your highest-rewards card or log it directly."
                    : "Park this item in the 48-Hour Spend Freeze Vault or wait until next payday."
            )
        }

        if lower.contains("best card") || lower.contains("which card") || lower.contains("cashback") {
            if let best = CardRewardsOptimizer.bestCardForPlace(question, in: store.cards) {
                return CoachChatReply(
                    answer: "Top pick: \(best.card.nickname) (••\(best.card.last4)) earning \(String(format: "%.1f", best.effectiveRate))% (\(best.reason)).",
                    suggestedAction: "Open Checkout HUD from Home or Search (⌘K) at the register."
                )
            }
        }

        if lower.contains("debt") || lower.contains("visa") || lower.contains("payoff") {
            let sim = store.simulateDebtPayoff(extraMonthlyPayment: 100, strategy: .avalanche)
            return CoachChatReply(
                answer: "You have \(store.totalDebtBalance.formattedCurrency) in active debt with \(store.planTotalDebt.formattedCurrency)/mo allocated. Adding \(100.0.formattedCurrency)/mo via Avalanche clears all debt in \(sim.monthsToPayoff) months and saves \(sim.interestSaved.formattedCurrency) in interest.",
                suggestedAction: "Open Insights → Debt Simulator to test extra payments."
            )
        }

        if lower.contains("bill") || lower.contains("due") || lower.contains("sub") {
            if let next = store.upcomingUnpaidBills.first {
                return CoachChatReply(
                    answer: "Next unpaid bill is \(next.name) (\(next.netAmount.formattedCurrency) net) due on day \(next.dayOfMonth). You have \(store.upcomingUnpaidBills.count) unpaid bills totaling \(store.unpaidBillsRemainingTotal.formattedCurrency) left this month.",
                    suggestedAction: "Mark bills paid from the Plan tab or Upcoming Bills widget."
                )
            }
        }

        return CoachChatReply(
            answer: "Your safe-to-spend pace is \(store.safeToSpendToday.formattedCurrency)/day across \(store.daysRemainingInMonth) days left. Total logged spending is \(store.totalExpense.formattedCurrency) out of \(store.totalBudgetLimit.formattedCurrency), and your monthly blueprint projects \(store.planProjectedSavings.formattedCurrency) in savings.",
            suggestedAction: "Check Insights for detailed category pacing & cashflow forecasts."
        )
    }
}
