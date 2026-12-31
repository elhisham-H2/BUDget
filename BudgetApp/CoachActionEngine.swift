import Foundation
import FoundationModels

/// One-tap action Buddy H² can execute from a chat reply.
struct CoachAction: Identifiable, Hashable, Sendable {
    struct Entry: Hashable, Sendable { var title: String, amount: Double, isIncome: Bool, categoryId: UUID }

    enum Kind: Hashable, Sendable {
        case logTransaction(title: String, amount: Double, isIncome: Bool, categoryId: UUID)
        case moveBudget(fromId: UUID, toId: UUID, amount: Double)
        case applyBudgetRule(income: Double)
        case trackSubscription(merchantKey: String)
        case markBillPaid(billId: UUID)
        case boostGoal(goalId: UUID, amount: Double)
        case startOuting(title: String, budget: Double)
        case logMany([Entry])
        case openTool(PowerTool)
    }

    let id = UUID()
    let title: String
    let icon: String
    let kind: Kind
}

/// What Buddy H² understood the user wants. Filled by the on-device model when available,
/// otherwise by the deterministic parser.
@Generable
enum CoachIntentKind: Sendable {
    case logExpense
    case logIncome
    case moveBudget
    case buildBudgetRule
    case reviewSubscriptions
    case markBillPaid
    case boostGoal
    case whatIfIncomeChange
    case whatIfCancelSubscription
    case planNightOut
    case question
}

@Generable
struct CoachIntentPlan: Sendable {
    @Guide(description: "What the user wants to do")
    var kind: CoachIntentKind

    @Guide(description: "Main dollar amount mentioned, or 0 if none")
    var amount: Double

    @Guide(description: "Primary name: merchant, source category, bill, goal, subscription or outing name. Empty if none.")
    var primaryName: String

    @Guide(description: "Secondary name: destination category for moves. Empty if none.")
    var secondaryName: String
}

struct CoachTurn: Identifiable, Sendable {
    let id = UUID()
    let question: String
    let reply: CoachChatReply
    let actions: [CoachAction]
}

enum CoachActionEngine {

    // MARK: - Entry point

    @MainActor
    static func respond(to question: String, store: AppDataStore) async -> CoachTurn {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let topic = BuddyKnowledge.topic(of: trimmed)
        if topic == .crisis || topic == .emergency || topic == .eating, let turn = await BuddyKnowledge.answer(trimmed, store: store) { return turn }
        if let turn = help(with: trimmed, store: store) ?? logEverything(in: trimmed, store: store) ?? budCheckIn(with: trimmed, store: store) { return turn }
        if let turn = await BuddyKnowledge.answer(trimmed, store: store) { return turn }
        let plan = await understand(trimmed, store: store)
        if let turn = executePlan(plan, question: trimmed, store: store) {
            return turn
        }
        let reply = await FinanceIntelligenceService.askCoach(question: trimmed, store: store)
        return CoachTurn(question: trimmed, reply: reply, actions: suggestedFollowUps(store: store))
    }

    // MARK: - Doing it for you

    private static func help(with question: String, store: AppDataStore) -> CoachTurn? {
        guard let guide = HowTo.answer(to: question) else { return nil }
        let steps = guide.steps.enumerated().map { "\($0.offset + 1). \(store.l($0.element))" }.joined(separator: "\n")
        return CoachTurn(
            question: question,
            reply: CoachChatReply(answer: steps, suggestedAction: store.l("There's more in Settings, under Tips & How-To.")),
            actions: guide.tool.map { [CoachAction(title: "\(store.l("Open")) \(store.l($0.title))", icon: $0.icon, kind: .openTool($0))] } ?? []
        )
    }

    @MainActor
    private static func budCheckIn(with question: String, store: AppDataStore) -> CoachTurn? {
        let lower = question.lowercased()
        let asksTreat = lower.contains("treat myself") || lower.contains("treat today") || lower.contains("reward myself") || lower.contains("أكافئ نفسي")
        let asksCheerOrBounce = lower.contains("cheer me up") || lower.contains("plan ahead") || lower.contains("bounce back") || lower.contains("شجعني") || lower.contains("التخطيط المسبق")
        guard asksTreat || asksCheerOrBounce else { return nil }

        let brief = store.buddyBudBrief
        let answer = """
        $ \(store.l("Buddy")): \(brief.buddyHeadline) — \(brief.buddyDetail)

        ¢ \(store.l("Bud")): \(brief.budHeadline)
        \(brief.budDetail)
        """
        let nextMove = brief.planSteps.map { "• \($0.title): \($0.detail)" }.joined(separator: "\n")
        var actions: [CoachAction] = []
        if brief.canTreatYourself, let goal = store.savingsGoals.first {
            let boost = 10.0
            actions.append(CoachAction(title: "\(store.l("Save Instead:")) +\(store.money(boost)) → \(goal.name)", icon: "leaf.fill", kind: .boostGoal(goalId: goal.id, amount: boost)))
        }
        return CoachTurn(
            question: question,
            reply: CoachChatReply(answer: answer, suggestedAction: nextMove),
            actions: actions
        )
    }

    /// "Gas 40, lunch 12 and got paid 500" becomes three entries to confirm together.
    static func splitEntries(_ text: String) -> [String] {
        let lower = text.lowercased()
        // These are one request with a number in it, not a list of purchases.
        guard !["what if", "move ", "shift ", "afford", "budget", "split", "plan ", "save "].contains(where: lower.contains) else { return [] }
        // The comma in $2,000 isn't a break between two purchases.
        let parts = text.replacingOccurrences(of: #",(?!\d{3}(?!\d))|[;\n]|\s+(?:and|then|also)\s+"#, with: "\u{1}", options: [.regularExpression, .caseInsensitive])
            .split(separator: "\u{1}").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard parts.count >= 2, parts.allSatisfy({ $0.contains(where: \.isNumber) }) else { return [] }
        return parts
    }

    private static func logEverything(in text: String, store: AppDataStore) -> CoachTurn? {
        let entries = splitEntries(text).compactMap { part -> CoachAction.Entry? in
            let draft = FinanceIntelligenceService.deterministicParse(part, categories: store.categories)
            guard draft.amount > 0 else { return nil }
            let title = draft.isIncome && ["Paid", "Income Deposit"].contains(draft.title) ? store.l("Paycheque") : draft.title
            guard let category = store.matchingRule(for: title)?.categoryId ?? store.suggestedCategory(forTitle: title)?.id
                    ?? store.categories.first(where: { $0.name == draft.categoryHint })?.id ?? store.categories.first?.id else { return nil }
            return CoachAction.Entry(title: title, amount: draft.amount, isIncome: draft.isIncome, categoryId: category)
        }
        guard entries.count >= 2 else { return nil }
        let list = entries.map { "\($0.isIncome ? "+" : "−") \($0.title): \($0.amount.formattedCurrency) (\(store.category(for: $0.categoryId)?.name ?? ""))" }.joined(separator: "\n")
        return CoachTurn(
            question: text,
            reply: CoachChatReply(answer: "\(store.l("Here's what I got:"))\n\(list)", suggestedAction: store.l("Nothing is saved until you tap.")),
            actions: [CoachAction(title: "\(store.l("Add all")) (\(entries.count))", icon: "checkmark.circle.fill", kind: .logMany(entries))]
        )
    }

    // MARK: - Understanding

    @MainActor
    static func understand(_ text: String, store: AppDataStore) async -> CoachIntentPlan {
        if SystemLanguageModel.default.isAvailable {
            let categories = store.categories.map(\.name).joined(separator: ", ")
            let bills = store.monthlyBills.map(\.name).joined(separator: ", ")
            let goals = store.savingsGoals.map(\.name).joined(separator: ", ")
            let session = LanguageModelSession(instructions: """
            Classify a personal-finance chat message into an intent and extract amount and names.
            Categories: \(categories). Bills: \(bills). Savings goals: \(goals).
            "Log/spent/paid/bought X" is logExpense. "Got paid/received" is logIncome.
            "Move/shift $X from A to B" is moveBudget (primaryName=A, secondaryName=B).
            "50/30/20" or "build my budget" is buildBudgetRule. "Subscriptions/recurring" is reviewSubscriptions.
            "What if I earn/got a raise/payday" is whatIfIncomeChange. "What if I cancel X" is whatIfCancelSubscription.
            "Going out / night out / budget for tonight" is planNightOut. Anything else is question.
            """)
            if let plan = try? await TimeLimit.run(.seconds(10), { try await session.respond(to: text, generating: CoachIntentPlan.self).content }) {
                return plan
            }
        }
        return deterministicPlan(text)
    }

    static func deterministicPlan(_ text: String) -> CoachIntentPlan {
        let lower = text.lowercased()
        let amount = firstAmount(in: lower) ?? 0

        if lower.contains("50/30/20") || lower.contains("50 30 20") || (lower.contains("build") && lower.contains("budget")) {
            return CoachIntentPlan(kind: .buildBudgetRule, amount: amount, primaryName: "", secondaryName: "")
        }
        if lower.contains("what if") || lower.contains("what-if") {
            if lower.contains("cancel") {
                let name = text.components(separatedBy: .whitespaces).drop { !$0.lowercased().hasPrefix("cancel") }.dropFirst().joined(separator: " ")
                return CoachIntentPlan(kind: .whatIfCancelSubscription, amount: amount, primaryName: name.trimmingCharacters(in: .punctuationCharacters), secondaryName: "")
            }
            return CoachIntentPlan(kind: .whatIfIncomeChange, amount: amount, primaryName: "", secondaryName: "")
        }
        if let move = parseMove(text) {
            return CoachIntentPlan(kind: .moveBudget, amount: amount, primaryName: move.from, secondaryName: move.to)
        }
        if lower.contains("subscription") || lower.contains("recurring") {
            return CoachIntentPlan(kind: .reviewSubscriptions, amount: 0, primaryName: "", secondaryName: "")
        }
        if lower.contains("going out") || lower.contains("night out") || lower.contains("tonight") && lower.contains("budget") {
            return CoachIntentPlan(kind: .planNightOut, amount: amount, primaryName: "Night Out", secondaryName: "")
        }
        if lower.hasPrefix("mark") && lower.contains("paid") {
            let name = text.dropFirst(4).replacingOccurrences(of: "paid", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: "as", with: "", options: .caseInsensitive)
            return CoachIntentPlan(kind: .markBillPaid, amount: 0, primaryName: name.trimmingCharacters(in: .whitespaces), secondaryName: "")
        }
        if (lower.contains("save") || lower.contains("boost") || lower.contains("put")) && amount > 0 && (lower.contains(" to ") || lower.contains(" toward") || lower.contains("goal")) {
            let name = lower.components(separatedBy: " to ").last ?? ""
            return CoachIntentPlan(kind: .boostGoal, amount: amount, primaryName: name, secondaryName: "")
        }
        let incomeWords = ["got paid", "received", "paycheck", "salary", "refund", "deposit", "income"]
        if amount > 0 && incomeWords.contains(where: lower.contains) {
            return CoachIntentPlan(kind: .logIncome, amount: amount, primaryName: text, secondaryName: "")
        }
        let logWords = ["log", "spent", "paid", "bought", "add "]
        if amount > 0 && logWords.contains(where: lower.contains) && !lower.contains("afford") {
            return CoachIntentPlan(kind: .logExpense, amount: amount, primaryName: text, secondaryName: "")
        }
        return CoachIntentPlan(kind: .question, amount: amount, primaryName: "", secondaryName: "")
    }

    /// Finds the money amount in a sentence. Ratios like "50/30/20" are ignored, and a
    /// "$"-prefixed number wins over bare numbers ("50/30/20 budget from $4,000" → 4000).
    private static func firstAmount(in text: String) -> Double? {
        let withoutRatios = text.replacingOccurrences(
            of: #"\d+\s*/\s*\d+(?:\s*/\s*\d+)*"#,
            with: " ",
            options: .regularExpression
        )
        let range = NSRange(withoutRatios.startIndex..., in: withoutRatios)
        for pattern in [#"\$\s*([0-9][0-9,]*(?:\.[0-9]{1,3})?)"#, #"([0-9][0-9,]*(?:\.[0-9]{1,3})?)"#] {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: withoutRatios, range: range),
                  let captured = Range(match.range(at: 1), in: withoutRatios) else { continue }
            return AppDataStore.parseIncomingAmount(String(withoutRatios[captured]))
        }
        return nil
    }

    private static func parseMove(_ text: String) -> (from: String, to: String)? {
        guard let regex = try? NSRegularExpression(
            pattern: #"(?:move|shift|transfer|reallocate)\s+\$?[0-9.,]+\s+(?:from\s+)?(.+?)\s+(?:to|into)\s+(.+)"#,
            options: [.caseInsensitive]
        ),
            let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
            let fromRange = Range(match.range(at: 1), in: text),
            let toRange = Range(match.range(at: 2), in: text) else { return nil }
        return (String(text[fromRange]), String(text[toRange]).trimmingCharacters(in: .punctuationCharacters))
    }

    // MARK: - Matching helpers

    @MainActor
    static func bestCategory(named name: String, store: AppDataStore) -> BudgetCategory? {
        let needle = MerchantNormalizer.normalize(name)
        guard !needle.isEmpty else { return nil }
        if let exact = store.categories.first(where: { MerchantNormalizer.normalize($0.name) == needle }) { return exact }
        let words = needle.split(separator: " ").map(String.init).filter { $0.count > 2 }
        return store.categories.first { cat in
            let catName = MerchantNormalizer.normalize(cat.name)
            return catName.contains(needle) || words.contains { catName.contains($0) }
        }
    }

    // MARK: - Execution plans

    @MainActor
    static func executePlan(_ plan: CoachIntentPlan, question: String, store: AppDataStore) -> CoachTurn? {
        switch plan.kind {
        case .logExpense, .logIncome:
            let draft = FinanceIntelligenceService.deterministicParse(question, categories: store.categories)
            let amount = plan.amount > 0 ? plan.amount : draft.amount
            guard amount > 0 else { return nil }
            let isIncome = plan.kind == .logIncome
            let title = draft.title.isEmpty ? (isIncome ? "Income" : "Expense") : draft.title
            let rule = store.matchingRule(for: title)
            let categoryId = rule?.categoryId
                ?? store.categories.first(where: { $0.name == draft.categoryHint })?.id
                ?? store.suggestedCategory(forTitle: title)?.id
                ?? store.categories.first?.id
            guard let categoryId else {
                return CoachTurn(question: question, reply: CoachChatReply(answer: "Add a budget category first so I know where to file it.", suggestedAction: "Open Plan → Categories."), actions: [])
            }
            let catName = store.category(for: categoryId)?.name ?? "General"
            let affordability = isIncome ? nil : store.affordabilityCheck(amount: amount, categoryId: categoryId)
            let answer = isIncome
                ? "Ready to log \(amount.formattedCurrency) income from \(title)."
                : "Ready to log \(amount.formattedCurrency) at \(title) under \(catName). \(affordability?.verdictHeadline ?? "")"
            return CoachTurn(
                question: question,
                reply: CoachChatReply(answer: answer, suggestedAction: "Tap to confirm — nothing is saved until you do."),
                actions: [CoachAction(title: "Log \(amount.formattedCurrency) • \(title)", icon: isIncome ? "arrow.down.circle.fill" : "plus.circle.fill", kind: .logTransaction(title: title, amount: amount, isIncome: isIncome, categoryId: categoryId))]
            )

        case .moveBudget:
            guard let from = bestCategory(named: plan.primaryName, store: store),
                  let to = bestCategory(named: plan.secondaryName, store: store), from.id != to.id else {
                let names = store.categories.map(\.name).joined(separator: ", ")
                return CoachTurn(question: question, reply: CoachChatReply(answer: "I couldn't match both categories. Your categories are: \(names).", suggestedAction: "Try \"Move $50 from <category> to <category>\"."), actions: [])
            }
            let amount = plan.amount
            guard amount > 0 else { return nil }
            let available = from.budgetLimit
            return CoachTurn(
                question: question,
                reply: CoachChatReply(
                    answer: "\(from.name) has a \(available.formattedCurrency) limit (\(store.spentForCategory(id: from.id).formattedCurrency) spent). Moving \(min(amount, available).formattedCurrency) raises \(to.name) to \((to.budgetLimit + min(amount, available)).formattedCurrency).",
                    suggestedAction: "Tap to move it."
                ),
                actions: [CoachAction(title: "Move \(min(amount, available).formattedCurrency) → \(to.name)", icon: "arrow.left.arrow.right.circle.fill", kind: .moveBudget(fromId: from.id, toId: to.id, amount: amount))]
            )

        case .buildBudgetRule:
            let income = plan.amount > 0 ? plan.amount : store.planTotalIncome
            guard income > 0 else {
                return CoachTurn(question: question, reply: CoachChatReply(answer: "Tell me your monthly take-home pay, e.g. \"Build a 50/30/20 budget from $4,000\".", suggestedAction: "Or add income sources in Plan."), actions: [])
            }
            let rule = store.plan503020(income: income)
            return CoachTurn(
                question: question,
                reply: CoachChatReply(
                    answer: "From \(income.formattedCurrency)/mo: \(rule.needs.formattedCurrency) for needs (essential categories), \(rule.wants.formattedCurrency) for wants, and \(rule.savings.formattedCurrency) to savings. Category limits are scaled to fit each bucket.",
                    suggestedAction: "Tap to apply — it updates your category limits and a savings goal."
                ),
                actions: [CoachAction(title: "Apply 50/30/20", icon: "chart.pie.fill", kind: .applyBudgetRule(income: income))]
            )

        case .reviewSubscriptions:
            let subs = store.detectedSubscriptions
            guard !subs.isEmpty else {
                return CoachTurn(question: question, reply: CoachChatReply(answer: "I haven't spotted recurring charges in your ledger yet. They show up after a service appears once (Netflix, Spotify, gym, phone…) or any merchant repeats monthly.", suggestedAction: "Import a bank statement to scan more history."), actions: [])
            }
            let monthly = subs.reduce(0) { $0 + $1.monthlyEquivalent }
            let hikes = subs.filter(\.isPriceHike)
            var answer = "Found \(subs.count) recurring charges ≈ \(monthly.formattedCurrency)/mo (\((monthly * 12).formattedCurrency)/yr)."
            if !hikes.isEmpty {
                answer += " Price hikes: " + hikes.map { "\($0.displayName) +\($0.priceChange.formattedCurrency)" }.joined(separator: ", ") + "."
            }
            let overlaps = SubscriptionRadarService.overlappingFamilies(in: subs)
            if !overlaps.isEmpty {
                answer += " Overlap: " + overlaps.map { "\($0.key) (\($0.value.map(\.displayName).joined(separator: " + ")))" }.joined(separator: "; ") + "."
            }
            let actions = subs.filter { !$0.isTrackedAsBill }.prefix(4).map {
                CoachAction(title: "Track \($0.displayName) as bill", icon: "calendar.badge.plus", kind: .trackSubscription(merchantKey: $0.merchantKey))
            }
            return CoachTurn(question: question, reply: CoachChatReply(answer: answer, suggestedAction: "Open Plan → Subscription Radar for the full list."), actions: Array(actions))

        case .markBillPaid:
            let needle = MerchantNormalizer.normalize(plan.primaryName)
            guard let bill = store.monthlyBills.first(where: { !needle.isEmpty && MerchantNormalizer.normalize($0.name).contains(needle) })
                    ?? store.upcomingUnpaidBills.first else { return nil }
            return CoachTurn(
                question: question,
                reply: CoachChatReply(answer: "\(bill.name) is \(bill.netAmount.formattedCurrency), due day \(bill.dayOfMonth).", suggestedAction: "Tap to mark it paid and log it."),
                actions: [CoachAction(title: "Mark \(bill.name) paid", icon: "checkmark.circle.fill", kind: .markBillPaid(billId: bill.id))]
            )

        case .boostGoal:
            let needle = MerchantNormalizer.normalize(plan.primaryName)
            guard plan.amount > 0,
                  let goal = store.savingsGoals.first(where: { !needle.isEmpty && needle.contains(MerchantNormalizer.normalize($0.name)) || MerchantNormalizer.normalize($0.name).contains(needle) && !needle.isEmpty })
                    ?? store.savingsGoals.first else { return nil }
            return CoachTurn(
                question: question,
                reply: CoachChatReply(answer: "\(goal.name) is at \(goal.currentAmount.formattedCurrency) of \(goal.targetAmount.formattedCurrency).", suggestedAction: "Tap to add \(plan.amount.formattedCurrency)."),
                actions: [CoachAction(title: "Add \(plan.amount.formattedCurrency) to \(goal.name)", icon: "arrow.up.heart.fill", kind: .boostGoal(goalId: goal.id, amount: plan.amount))]
            )

        case .whatIfIncomeChange:
            let delta = plan.amount
            guard delta > 0 else { return nil }
            let lower = question.lowercased()
            let isLoss = lower.contains("lose") || lower.contains("cut") || lower.contains("less") || lower.contains("drop")
            let signed = isLoss ? -delta : delta
            let newSavings = store.planProjectedSavings + signed
            let newDaily = max(0, store.safeToSpendToday + signed / Double(max(store.daysRemainingInMonth, 1)))
            let sim = store.simulateDebtPayoff(extraMonthlyPayment: max(0, signed * 0.5), strategy: .avalanche)
            var answer = "With \(isLoss ? "" : "+")\(signed.formattedCurrency)/mo, projected savings go from \(store.planProjectedSavings.formattedCurrency) to \(newSavings.formattedCurrency)/mo and today's safe-to-spend becomes about \(newDaily.formattedCurrency)/day."
            if !isLoss && store.totalDebtBalance > 0 {
                answer += " Putting half toward debt (Avalanche) clears it in \(sim.monthsToPayoff) months and saves \(sim.interestSaved.formattedCurrency) interest."
            }
            return CoachTurn(question: question, reply: CoachChatReply(answer: answer, suggestedAction: isLoss ? "Trim wants first — ask me to build a 50/30/20 budget." : "Consider auto-saving the raise."), actions: [])

        case .whatIfCancelSubscription:
            let needle = MerchantNormalizer.normalize(plan.primaryName)
            let subs = store.detectedSubscriptions
            let billMatch = store.monthlyBills.first { !needle.isEmpty && MerchantNormalizer.normalize($0.name).contains(needle) }
            let subMatch = subs.first { !needle.isEmpty && (MerchantNormalizer.normalize($0.displayName).contains(needle) || $0.merchantKey.contains(needle)) }
            guard let monthly = billMatch?.netAmount ?? subMatch?.monthlyEquivalent else {
                return CoachTurn(question: question, reply: CoachChatReply(answer: "I couldn't find \"\(plan.primaryName)\" in your bills or recurring charges.", suggestedAction: "Ask \"show my subscriptions\" to see what I found."), actions: [])
            }
            let name = billMatch?.name ?? subMatch?.displayName ?? plan.primaryName
            let goal = store.savingsGoals.first
            var answer = "Cancelling \(name) frees \(monthly.formattedCurrency)/mo — \((monthly * 12).formattedCurrency) a year."
            if let goal, goal.targetAmount > goal.currentAmount, monthly > 0 {
                let months = Int(((goal.targetAmount - goal.currentAmount) / monthly).rounded(.up))
                answer += " Redirected to \(goal.name), that alone reaches the target in \(months) months."
            }
            var actions: [CoachAction] = []
            if let goal { actions.append(CoachAction(title: "Move \(monthly.formattedCurrency) into \(goal.name)", icon: "arrow.up.heart.fill", kind: .boostGoal(goalId: goal.id, amount: monthly))) }
            return CoachTurn(question: question, reply: CoachChatReply(answer: answer, suggestedAction: "Cancel in the provider's app, then delete the bill in Plan."), actions: actions)

        case .planNightOut:
            let budget = plan.amount > 0 ? plan.amount : (store.safeToSpendToday * 1.5).rounded()
            let check = store.affordabilityCheck(amount: budget)
            return CoachTurn(
                question: question,
                reply: CoachChatReply(answer: "A \(budget.formattedCurrency) night out: \(check.verdictHeadline). \(check.verdictDetail)", suggestedAction: "Start an outing and every expense until you end it counts against this budget."),
                actions: [CoachAction(title: "Start \(budget.formattedCurrency) night out", icon: "party.popper.fill", kind: .startOuting(title: plan.primaryName.isEmpty ? "Night Out" : plan.primaryName, budget: budget))]
            )

        case .question:
            return nil
        }
    }

    /// Generic follow-ups attached to free-form answers.
    @MainActor
    static func suggestedFollowUps(store: AppDataStore) -> [CoachAction] {
        var actions: [CoachAction] = []
        if let bill = store.upcomingUnpaidBills.first, bill.daysUntilDue() <= 3 {
            actions.append(CoachAction(title: "Mark \(bill.name) paid", icon: "checkmark.circle.fill", kind: .markBillPaid(billId: bill.id)))
        }
        if let sub = store.detectedSubscriptions.first(where: { !$0.isTrackedAsBill }) {
            actions.append(CoachAction(title: "Track \(sub.displayName) as bill", icon: "calendar.badge.plus", kind: .trackSubscription(merchantKey: sub.merchantKey)))
        }
        return actions
    }
}
