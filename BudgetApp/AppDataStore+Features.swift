import Foundation
import SwiftUI

// MARK: - Merchant Auto-Rules

extension AppDataStore {
    func addMerchantRule(_ rule: MerchantRule) {
        merchantRules.insert(rule, at: 0)
    }

    func updateMerchantRule(_ rule: MerchantRule) {
        if let idx = merchantRules.firstIndex(where: { $0.id == rule.id }) {
            merchantRules[idx] = rule
        }
    }

    func deleteMerchantRule(id: UUID) {
        merchantRules.removeAll { $0.id == id }
    }

    /// First enabled rule whose match text appears in the title (rules listed first win).
    func matchingRule(for title: String) -> MerchantRule? {
        merchantRules.first { $0.matches(title) }
    }

    /// Returns the transaction with the rule's clean name and category applied (if a rule matches).
    func applyingMerchantRules(to tx: AppTransaction) -> AppTransaction {
        guard let rule = matchingRule(for: tx.title) else { return tx }
        var updated = tx
        if let clean = rule.cleanName?.trimmingCharacters(in: .whitespacesAndNewlines), !clean.isEmpty {
            if updated.statementDescriptor == nil {
                updated.statementDescriptor = tx.title
            }
            updated.title = clean
        }
        if let categoryId = rule.categoryId, categories.contains(where: { $0.id == categoryId }) {
            updated.categoryId = categoryId
        }
        if !updated.tags.contains("rule") {
            updated.tags.append("rule")
        }
        return updated
    }

    /// Adds the transaction and, if a matching rule asks for it, creates an equal split with family/friends.
    func addTransactionApplyingRuleSplits(_ tx: AppTransaction) {
        guard tx.type == .expense, let rule = matchingRule(for: tx.statementDescriptor ?? tx.title) ?? matchingRule(for: tx.title), rule.hasSplit else {
            addTransaction(tx)
            return
        }
        var participants: [(id: UUID, name: String)] = []
        if rule.splitWithFamily {
            participants += familyMembers.map { ($0.id, $0.name) }
        }
        participants += friends.filter { rule.splitFriendIds.contains($0.id) }.map { ($0.id, $0.name) }
        guard !participants.isEmpty else {
            addTransaction(tx)
            return
        }

        let splitId = UUID()
        let perPerson = (tx.amount / Double(participants.count + 1)).roundedToCents
        let split = SharedBillSplit(
            id: splitId,
            title: tx.title,
            totalAmount: tx.amount,
            paidByName: "You",
            date: tx.date,
            categoryName: category(for: tx.categoryId)?.name ?? "Shared Bill",
            notes: "Auto-split by merchant rule \"\(rule.matchText)\"",
            shares: participants.map { BillSplitShare(memberId: $0.id, memberName: $0.name, shareAmount: perPerson) },
            linkedTransactionId: tx.id
        )
        var linked = tx
        linked.splitId = splitId
        addTransaction(linked)
        billSplits.insert(split, at: 0)
    }
}

// MARK: - Subscription Radar

extension AppDataStore {
    var detectedSubscriptions: [DetectedSubscription] {
        SubscriptionRadarService.detect(transactions: transactions, bills: monthlyBills)
    }

    /// Converts a detected subscription into a tracked monthly bill (no-op if it's already tracked).
    @discardableResult
    func trackSubscriptionAsBill(_ subscription: DetectedSubscription) -> MonthlyBill? {
        guard !subscription.isTrackedAsBill else { return nil }
        let bill = SubscriptionRadarService.makeBill(from: subscription)
        addBill(bill)
        return bill
    }
}

// MARK: - Buddy H² Executable Actions

extension AppDataStore {
    /// Moves budget limit between categories. Returns the amount actually moved (capped at the source limit).
    @discardableResult
    func moveBudget(from sourceId: UUID, to destinationId: UUID, amount: Double) -> Double {
        guard amount > 0, sourceId != destinationId,
              let fromIdx = categories.firstIndex(where: { $0.id == sourceId }),
              let toIdx = categories.firstIndex(where: { $0.id == destinationId }) else { return 0 }
        let moved = min(amount, categories[fromIdx].budgetLimit)
        guard moved > 0 else { return 0 }
        var updated = categories
        updated[fromIdx].budgetLimit -= moved
        updated[toIdx].budgetLimit += moved
        categories = updated
        return moved
    }

    struct BudgetRulePlan: Equatable {
        let needs: Double
        let wants: Double
        let savings: Double
        let limits: [UUID: Double]
    }

    /// 50/30/20: essentials share 50% of income, non-essentials 30% (each split in proportion to current
    /// limits, or evenly when they're all zero), and 20% is earmarked for savings.
    func plan503020(income: Double) -> BudgetRulePlan {
        let needsPool = (income * 0.5).roundedToCents
        let wantsPool = (income * 0.3).roundedToCents
        let savingsPool = (income * 0.2).roundedToCents
        var limits: [UUID: Double] = [:]

        func distribute(_ pool: Double, over cats: [BudgetCategory]) {
            guard !cats.isEmpty else { return }
            let currentTotal = cats.reduce(0) { $0 + $1.budgetLimit }
            for cat in cats {
                let weight = currentTotal > 0 ? cat.budgetLimit / currentTotal : 1.0 / Double(cats.count)
                limits[cat.id] = (pool * weight).roundedToCents
            }
        }
        distribute(needsPool, over: categories.filter(\.isEssential))
        distribute(wantsPool, over: categories.filter { !$0.isEssential })
        return BudgetRulePlan(needs: needsPool, wants: wantsPool, savings: savingsPool, limits: limits)
    }

    func apply503020(income: Double) {
        guard income > 0 else { return }
        let plan = plan503020(income: income)
        categories = categories.map { cat in
            var copy = cat
            if let limit = plan.limits[cat.id] { copy.budgetLimit = limit }
            return copy
        }
        if let idx = savingsGoals.firstIndex(where: { $0.name == "50/30/20 Savings" }) {
            savingsGoals[idx].targetAmount = max(savingsGoals[idx].targetAmount, plan.savings * 12)
        } else {
            addSavingsGoal(SavingsGoal(name: "50/30/20 Savings", targetAmount: plan.savings * 12, currentAmount: 0, iconName: "banknote.fill", colorHex: "10B981"))
        }
    }

    func perform(_ action: CoachAction) -> String {
        switch action.kind {
        case let .logTransaction(title, amount, isIncome, categoryId):
            let tx = applyingMerchantRules(to: AppTransaction(
                title: title,
                amount: amount,
                type: isIncome ? .income : .expense,
                categoryId: categoryId,
                notes: "Logged by Buddy H²"
            ))
            addTransactionApplyingRuleSplits(tx)
            return "Logged \(amount.formattedCurrency) for \(tx.title)."
        case let .moveBudget(fromId, toId, amount):
            let moved = moveBudget(from: fromId, to: toId, amount: amount)
            let fromName = category(for: fromId)?.name ?? "source"
            let toName = category(for: toId)?.name ?? "destination"
            return moved > 0 ? "Moved \(moved.formattedCurrency) from \(fromName) to \(toName)." : "\(fromName) has no budget left to move."
        case let .applyBudgetRule(income):
            apply503020(income: income)
            return "Built a 50/30/20 budget from \(income.formattedCurrency)/mo income."
        case let .trackSubscription(merchantKey):
            if let sub = detectedSubscriptions.first(where: { $0.merchantKey == merchantKey }), trackSubscriptionAsBill(sub) != nil {
                return "Now tracking \(sub.displayName) as a monthly bill."
            }
            return "That subscription is already tracked."
        case let .markBillPaid(billId):
            guard let bill = monthlyBills.first(where: { $0.id == billId }) else { return "Bill not found." }
            if !bill.isPaidThisMonth { toggleBillPaid(bill) }
            return "Marked \(bill.name) paid."
        case let .boostGoal(goalId, amount):
            contributeToGoal(id: goalId, amount: amount)
            let name = savingsGoals.first(where: { $0.id == goalId })?.name ?? "goal"
            return "Added \(amount.formattedCurrency) to \(name)."
        case let .startOuting(title, budget):
            startOuting(title: title, budget: budget)
            return "Started \"\(title)\" with a \(budget.formattedCurrency) budget."
        }
    }
}

// MARK: - Going-Out Budgets

extension AppDataStore {
    var liveOuting: OutingBudget? {
        outings.first(where: \.isLive)
    }

    func startOuting(title: String, budget: Double, emoji: String = "🎉", friendIds: [UUID] = []) {
        // Only one live outing at a time.
        let now = Date()
        outings = outings.map { outing in
            var copy = outing
            if copy.isLive { copy.endedAt = now }
            return copy
        }
        outings.insert(OutingBudget(title: title, emoji: emoji, budget: max(0, budget), startedAt: now, friendIds: friendIds), at: 0)
    }

    func endOuting(id: UUID) {
        if let idx = outings.firstIndex(where: { $0.id == id }) {
            outings[idx].endedAt = Date()
        }
    }

    func deleteOuting(id: UUID) {
        outings.removeAll { $0.id == id }
    }

    func outingTransactions(_ outing: OutingBudget) -> [AppTransaction] {
        let now = Date()
        return transactions.filter { $0.type == .expense && outing.contains($0.date, now: now) }
    }

    func outingSpent(_ outing: OutingBudget) -> Double {
        outingTransactions(outing).reduce(0) { $0 + $1.amount }
    }
}

// MARK: - Friends & Friend Splits

extension AppDataStore {
    func addFriend(_ friend: FriendContact) {
        friends.append(friend)
    }

    func updateFriend(_ friend: FriendContact) {
        if let idx = friends.firstIndex(where: { $0.id == friend.id }) {
            friends[idx] = friend
        }
    }

    func deleteFriend(id: UUID) {
        friends.removeAll { $0.id == id }
        merchantRules = merchantRules.map { rule in
            var copy = rule
            copy.splitFriendIds.removeAll { $0 == id }
            return copy
        }
    }

    /// Creates a split with friends (tip/tax included), logs your full payment, and returns the split.
    @discardableResult
    func createFriendSplit(
        title: String,
        subtotal: Double,
        taxPercent: Double,
        tipPercent: Double,
        friendIds: [UUID],
        categoryId: UUID?
    ) -> SharedBillSplit? {
        let chosen = friends.filter { friendIds.contains($0.id) }
        guard subtotal > 0, !chosen.isEmpty else { return nil }
        let result = BillSplitCalculator.split(subtotal: subtotal, taxPercent: taxPercent, tipPercent: tipPercent, people: chosen.count + 1)
        let catId = categoryId ?? suggestedCategory(forTitle: title)?.id ?? categories.first?.id ?? UUID()
        let splitId = UUID()
        let tx = AppTransaction(
            title: title,
            amount: result.total,
            type: .expense,
            categoryId: catId,
            notes: "Split with \(chosen.map(\.name).joined(separator: ", "))",
            paymentMethod: .card,
            splitId: splitId
        )
        let split = SharedBillSplit(
            id: splitId,
            title: title,
            totalAmount: result.total,
            paidByName: "You",
            categoryName: category(for: catId)?.name ?? "Going Out",
            notes: "Subtotal \(subtotal.formattedCurrency) • tax \(result.tax.formattedCurrency) • tip \(result.tip.formattedCurrency)",
            shares: chosen.map { BillSplitShare(memberId: $0.id, memberName: $0.name, shareAmount: result.perPerson) },
            linkedTransactionId: tx.id
        )
        addTransaction(tx)
        billSplits.insert(split, at: 0)
        return split
    }

    /// Outstanding amount a given friend owes across all splits.
    func amountOwed(byFriend friendId: UUID) -> Double {
        billSplits.flatMap(\.shares).filter { $0.memberId == friendId && !$0.isPaid }.reduce(0) { $0 + $1.shareAmount }
    }

    var friendSplits: [SharedBillSplit] {
        let friendIds = Set(friends.map(\.id))
        return billSplits.filter { split in split.shares.contains { friendIds.contains($0.memberId) } }
    }
}
