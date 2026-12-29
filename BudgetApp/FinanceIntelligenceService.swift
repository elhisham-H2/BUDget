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

@Generable
struct FinancialCoachReport: Sendable {
    @Guide(description: "Punchy 4-8 word financial status headline")
    var headline: String

    @Guide(description: "Overall monthly budget health score from 0 to 100")
    @Guide(.range(0...100))
    var healthScore: Int

    @Guide(description: "2-sentence personalized summary referencing exact CA$ numbers")
    var summary: String

    @Guide(description: "2 to 3 specific financial wins or strengths", .count(3))
    var wins: [String]

    @Guide(description: "2 to 3 spending risks, upcoming bills, or debt alerts", .count(3))
    var watchOuts: [String]

    @Guide(description: "3 concrete, immediate steps to improve savings this month", .count(3))
    var actionSteps: [String]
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
        let contextPrompt = buildFinancialContext(store: store)

        if SystemLanguageModel.default.isAvailable {
            let session = LanguageModelSession(
                instructions: """
                You are H², the friendly, sharp personal financial buddy inside the BUDget app.
                Analyze the user's budget snapshot and provide grounded, numeric insights in a supportive buddy tone.
                Never invent numbers; use only the figures provided.
                """
            )
            do {
                let response = try await TimeLimit.run {
                    try await session.respond(
                        to: "Generate a complete monthly budget health report from this live data:\n\(contextPrompt)",
                        generating: FinancialCoachReport.self
                    ).content
                }
                return response
            } catch {
                // Fallback to rule-based financial audit
            }
        }

        return deterministicAudit(store: store)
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

    // MARK: - Interactive Coach Q&A

    @MainActor
    static func askCoach(question: String, store: AppDataStore) async -> CoachChatReply {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let contextPrompt = buildFinancialContext(store: store)

        if SystemLanguageModel.default.isAvailable {
            let session = LanguageModelSession(
                instructions: """
                You are H², the financial buddy inside the BUDget app. Answer the user's money question concisely using their real budget data below.
                Be practical, specific, and encouraging like a smart financial buddy.
                \(contextPrompt)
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
    private static func deterministicAudit(store: AppDataStore) -> FinancialCoachReport {
        let utilization = store.totalBudgetLimit > 0 ? (store.totalExpense / store.totalBudgetLimit) : 0
        var score = 85
        if utilization > 1.0 { score -= 30 }
        else if utilization > 0.85 { score -= 12 }
        if store.planProjectedSavings > 0 { score += 8 }
        if store.totalDebtBalance > 0 { score -= 5 }
        score = min(max(score, 15), 99)

        let headline: String = {
            if store.totalExpense == 0 { return "Clean Slate — Ready to Track" }
            if utilization <= 0.75 { return "Strong Pace With Healthy Buffer" }
            if utilization <= 1.0 { return "Approaching Monthly Cap — Watch Pace" }
            return "Over Monthly Budget — Trim Discretionary"
        }()

        let summary = "You have \(store.safeToSpendToday.formattedCurrency)/day safe to spend over the remaining \(store.daysRemainingInMonth) days. Projected month-end spending is \(store.projectedMonthEndSpend.formattedCurrency) against your \(store.totalBudgetLimit.formattedCurrency) total budget."

        let overCategories = store.categories.filter { store.spentForCategory(id: $0.id) > $0.budgetLimit }
        let topWin1 = "Monthly blueprint projects \(store.planProjectedSavings.formattedCurrency) net savings after fixed bills & debt."
        let topWin2 = "\(store.planTotalReimbursements.formattedCurrency)/mo in bill reimbursements offsets recurring costs."
        let topWin3 = "Savings goals currently hold \(store.totalSavingsAccumulated.formattedCurrency) toward your \(store.totalSavingsTarget.formattedCurrency) target."

        let watch1 = overCategories.isEmpty
            ? "All \(store.categories.count) budget categories are currently within their monthly limits."
            : "\(overCategories.map { $0.name }.joined(separator: ", ")) exceeded budget limit."
        let watch2 = store.upcomingUnpaidBills.isEmpty
            ? "All monthly bills are marked paid for this cycle."
            : "\(store.upcomingUnpaidBills.count) unpaid bills (\(store.unpaidBillsRemainingTotal.formattedCurrency)) remain this month."
        let watch3 = "Subscriptions total \(store.monthlySubscriptionTotal.formattedCurrency)/mo (\(store.annualizedSubscriptionCost.formattedCurrency)/yr)."

        let step1 = "Keep daily discretionary spending under \(store.safeToSpendToday.formattedCurrency) to finish on budget."
        let step2 = store.debts.contains(where: { $0.interestRateAPR >= 15 && $0.totalBalance > 0 })
            ? "Prioritize high-APR debt first (Avalanche) to eliminate \(String(format: "%.1f", store.debts.map { $0.interestRateAPR }.max() ?? 0))% interest."
            : "Stay consistent on monthly debt allocations to clear balances on schedule."
        let step3 = "Audit unused subscriptions (ChatGPT/Disney/streaming) to boost Emergency Fund faster."

        return FinancialCoachReport(
            headline: headline,
            healthScore: score,
            summary: summary,
            wins: [topWin1, topWin2, topWin3],
            watchOuts: [watch1, watch2, watch3],
            actionSteps: [step1, step2, step3]
        )
    }

    @MainActor
    private static func deterministicQA(question: String, store: AppDataStore) -> CoachChatReply {
        let lower = question.lowercased()

        // Detect affordability question like "can i afford 120"
        if let regex = try? NSRegularExpression(pattern: #"\$?\s*([0-9]+(?:\.[0-9]{1,2})?)"#),
           let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
           let numRange = Range(match.range(at: 1), in: lower),
           let amount = Double(lower[numRange]),
           (lower.contains("afford") || lower.contains("buy") || lower.contains("spend")) {
            let check = store.affordabilityCheck(amount: amount)
            return CoachChatReply(
                answer: "\(check.verdictHeadline): \(check.verdictDetail)",
                suggestedAction: check.canAffordSafely
                    ? "Log under Random or Food & Dining if you proceed."
                    : "Wait until next cycle or split across two weeks."
            )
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
