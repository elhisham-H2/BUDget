import Foundation
import SwiftUI
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

enum BudgetSharedConstants {
    static let appGroupID = "group.ca.sheridancollege.BudgetApp"
    static let snapshotKey = "h2_widget_snapshot_v1"
    static let pendingActionsKey = "h2_widget_pending_actions_v1"
    static let privacyModeKey = "h2_privacy_mode_v1"
    static let liveActivityEnabledKey = "h2_live_activity_enabled_v1"
    static let localeIdentifierKey = "h2_active_locale_identifier_v1"
    static let currencyCodeKey = "h2_active_currency_code_v1"
}

// MARK: - Shared Widget Snapshot Models

struct WidgetCategorySnapshot: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    var budgetLimit: Double
    var spent: Double
    var colorHex: String
    var iconName: String

    var remaining: Double {
        budgetLimit - spent
    }

    var progress: Double {
        guard budgetLimit > 0 else { return 0 }
        return min(max(spent / budgetLimit, 0), 1.0)
    }

    var rawPercentage: Double {
        guard budgetLimit > 0 else { return 0 }
        return (spent / budgetLimit) * 100
    }

    var color: Color {
        Color(hexString: colorHex) ?? .blue
    }
}

struct WidgetBillSnapshot: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    var amount: Double
    var reimbursement: Double
    var dayOfMonth: Int
    var group: String
    var isPaidThisMonth: Bool
    var iconName: String
    var colorHex: String

    var netAmount: Double {
        max(0, amount - reimbursement)
    }

    var color: Color {
        Color(hexString: colorHex) ?? .blue
    }

    func daysUntilDue(from referenceDate: Date = Date()) -> Int {
        let calendar = Calendar.current
        let todayDay = calendar.component(.day, from: referenceDate)
        return dayOfMonth - todayDay
    }
}

struct WidgetGoalSnapshot: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    var currentAmount: Double
    var targetAmount: Double
    var iconName: String
    var colorHex: String

    var progress: Double {
        guard targetAmount > 0 else { return 0 }
        return min(max(currentAmount / targetAmount, 0), 1.0)
    }

    var color: Color {
        Color(hexString: colorHex) ?? .green
    }
}

struct WidgetTransactionSnapshot: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var title: String
    var amount: Double
    var isIncome: Bool
    var categoryName: String
    var categoryColorHex: String
    var categoryIcon: String
    var date: Date

    var color: Color {
        Color(hexString: categoryColorHex) ?? .blue
    }
}

struct WidgetDailySpendPoint: Codable, Identifiable, Hashable, Sendable {
    var id: String { dayLabel + "-\(dayOffset)" }
    var dayOffset: Int
    var dayLabel: String
    var amount: Double
}

struct WidgetBudgetSnapshot: Codable, Sendable {
    var netBalance: Double
    var totalIncome: Double
    var totalExpense: Double
    var totalBudgetLimit: Double
    var planTotalIncome: Double
    var planFixedBills: Double
    var planTotalDebt: Double
    var planProjectedSavings: Double
    var todaySpend: Double
    var safeToSpendToday: Double
    var projectedMonthEndSpend: Double
    var daysRemainingInMonth: Int
    var categories: [WidgetCategorySnapshot]
    var upcomingBills: [WidgetBillSnapshot]
    var savingsGoals: [WidgetGoalSnapshot]
    var recentTransactions: [WidgetTransactionSnapshot]
    var dailySpendSeries: [WidgetDailySpendPoint]
    var lastUpdated: Date

    var remainingBudget: Double {
        totalBudgetLimit - totalExpense
    }

    var overallProgress: Double {
        guard totalBudgetLimit > 0 else { return 0 }
        return min(max(totalExpense / totalBudgetLimit, 0), 1.0)
    }

    var nextUnpaidBill: WidgetBillSnapshot? {
        let unpaid = upcomingBills.filter { !$0.isPaidThisMonth }
        if let upcoming = unpaid.filter({ $0.daysUntilDue() >= 0 }).sorted(by: { $0.dayOfMonth < $1.dayOfMonth }).first {
            return upcoming
        }
        return unpaid.sorted(by: { $0.dayOfMonth < $1.dayOfMonth }).first
    }

    static var placeholder: WidgetBudgetSnapshot {
        WidgetBudgetSnapshot(
            netBalance: 1000,
            totalIncome: 1000,
            totalExpense: 1000,
            totalBudgetLimit: 1000,
            planTotalIncome: 1000,
            planFixedBills: 1000,
            planTotalDebt: 1000,
            planProjectedSavings: 1000,
            todaySpend: 18.50,
            safeToSpendToday: 1000,
            projectedMonthEndSpend: 1000,
            daysRemainingInMonth: 10,
            categories: [
                WidgetCategorySnapshot(id: UUID(), name: "Shelter & Utilities", budgetLimit: 100, spent: 50, colorHex: "007AFF", iconName: "house.fill"),
                WidgetCategorySnapshot(id: UUID(), name: "Food & Dining", budgetLimit: 100, spent: 50, colorHex: "34C759", iconName: "fork.knife"),
                WidgetCategorySnapshot(id: UUID(), name: "Subscriptions & Bills", budgetLimit: 100, spent: 50, colorHex: "AF52DE", iconName: "repeat.circle.fill"),
                WidgetCategorySnapshot(id: UUID(), name: "Random Expenses", budgetLimit: 100, spent: 50, colorHex: "FF9500", iconName: "sparkles")
            ],
            upcomingBills: [
                WidgetBillSnapshot(id: UUID(), name: "Sample Bill 1", amount: 100, reimbursement: 10, dayOfMonth: 1, group: "Subscription", isPaidThisMonth: false, iconName: "music.note", colorHex: "1DB954"),
                WidgetBillSnapshot(id: UUID(), name: "Sample Bill 2", amount: 100, reimbursement: 0, dayOfMonth: 1, group: "Subscription", isPaidThisMonth: false, iconName: "iphone", colorHex: "8E8E93")
            ],
            savingsGoals: [
                WidgetGoalSnapshot(id: UUID(), name: "Sample Goal 1", currentAmount: 100, targetAmount: 100, iconName: "shield.fill", colorHex: "34C759"),
                WidgetGoalSnapshot(id: UUID(), name: "Sample Goal 2", currentAmount: 100, targetAmount: 100, iconName: "star.fill", colorHex: "FF9500")
            ],
            recentTransactions: [
                WidgetTransactionSnapshot(id: UUID(), title: "Tim Hortons", amount: 6.45, isIncome: false, categoryName: "Food & Dining", categoryColorHex: "34C759", categoryIcon: "fork.knife", date: Date()),
                WidgetTransactionSnapshot(id: UUID(), title: "Groceries", amount: 42.10, isIncome: false, categoryName: "Food & Dining", categoryColorHex: "34C759", categoryIcon: "fork.knife", date: Date().addingTimeInterval(-3600))
            ],
            dailySpendSeries: [
                WidgetDailySpendPoint(dayOffset: -6, dayLabel: "M", amount: 24),
                WidgetDailySpendPoint(dayOffset: -5, dayLabel: "T", amount: 62),
                WidgetDailySpendPoint(dayOffset: -4, dayLabel: "W", amount: 18),
                WidgetDailySpendPoint(dayOffset: -3, dayLabel: "T", amount: 95),
                WidgetDailySpendPoint(dayOffset: -2, dayLabel: "F", amount: 44),
                WidgetDailySpendPoint(dayOffset: -1, dayLabel: "S", amount: 71),
                WidgetDailySpendPoint(dayOffset: 0, dayLabel: "S", amount: 18.5)
            ],
            lastUpdated: Date()
        )
    }
}

// MARK: - Bidirectional Widget Action Queue

enum WidgetActionKind: String, Codable, Sendable {
    case logTransaction
    case markBillPaid
    case boostSavingsGoal
}

struct WidgetPendingAction: Codable, Identifiable, Sendable {
    var id: UUID = UUID()
    var kind: WidgetActionKind
    var createdAt: Date = Date()
    var title: String?
    var amount: Double?
    var isIncome: Bool?
    var categoryId: UUID?
    var categoryNameHint: String?
    var targetEntityId: UUID?
    var notes: String?
}

// MARK: - Shared App Group Store Bridge

enum BudgetSharedBridge {
    private static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
    }

    static func loadSnapshot() -> WidgetBudgetSnapshot {
        guard let data = sharedDefaults.data(forKey: BudgetSharedConstants.snapshotKey),
              let decoded = try? JSONDecoder().decode(WidgetBudgetSnapshot.self, from: data) else {
            return .placeholder
        }
        return decoded
    }

    static func hasPersistedSnapshot() -> Bool {
        sharedDefaults.data(forKey: BudgetSharedConstants.snapshotKey) != nil
    }

    static func saveSnapshot(_ snapshot: WidgetBudgetSnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) {
            sharedDefaults.set(data, forKey: BudgetSharedConstants.snapshotKey)
        }
    }

    static func isPrivacyModeEnabled() -> Bool {
        sharedDefaults.bool(forKey: BudgetSharedConstants.privacyModeKey)
    }

    static func setPrivacyModeEnabled(_ enabled: Bool) {
        sharedDefaults.set(enabled, forKey: BudgetSharedConstants.privacyModeKey)
    }

    static func enqueueAction(_ action: WidgetPendingAction) {
        var queue = peekPendingActions()
        queue.append(action)
        if let data = try? JSONEncoder().encode(queue) {
            sharedDefaults.set(data, forKey: BudgetSharedConstants.pendingActionsKey)
        }

        // Optimistically update the shared snapshot so widgets reflect changes instantaneously
        var snapshot = loadSnapshot()
        switch action.kind {
        case .logTransaction:
            let amount = action.amount ?? 0
            let isIncome = action.isIncome ?? false
            let title = action.title ?? "Quick Log"
            if isIncome {
                snapshot.totalIncome += amount
                snapshot.netBalance += amount
            } else {
                snapshot.totalExpense += amount
                snapshot.netBalance -= amount
                snapshot.todaySpend += amount
                let remaining = max(0, snapshot.totalBudgetLimit - snapshot.totalExpense)
                snapshot.safeToSpendToday = remaining / Double(max(1, snapshot.daysRemainingInMonth))

                if let idx = snapshot.categories.firstIndex(where: { cat in
                    if let cid = action.categoryId, cat.id == cid { return true }
                    if let hint = action.categoryNameHint {
                        return cat.name.localizedCaseInsensitiveContains(hint)
                    }
                    return false
                }) ?? snapshot.categories.indices.first {
                    snapshot.categories[idx].spent += amount
                    let cat = snapshot.categories[idx]
                    snapshot.recentTransactions.insert(
                        WidgetTransactionSnapshot(
                            id: action.id,
                            title: title,
                            amount: amount,
                            isIncome: false,
                            categoryName: cat.name,
                            categoryColorHex: cat.colorHex,
                            categoryIcon: cat.iconName,
                            date: Date()
                        ),
                        at: 0
                    )
                }
                if !snapshot.dailySpendSeries.isEmpty {
                    let lastIdx = snapshot.dailySpendSeries.count - 1
                    snapshot.dailySpendSeries[lastIdx].amount += amount
                }
            }
        case .markBillPaid:
            if let billId = action.targetEntityId,
               let idx = snapshot.upcomingBills.firstIndex(where: { $0.id == billId }),
               !snapshot.upcomingBills[idx].isPaidThisMonth {
                snapshot.upcomingBills[idx].isPaidThisMonth = true
                let bill = snapshot.upcomingBills[idx]
                snapshot.totalExpense += bill.amount
                snapshot.netBalance -= bill.amount
                snapshot.todaySpend += bill.amount
            }
        case .boostSavingsGoal:
            if let goalId = action.targetEntityId,
               let idx = snapshot.savingsGoals.firstIndex(where: { $0.id == goalId }) {
                snapshot.savingsGoals[idx].currentAmount += (action.amount ?? 25)
            }
        }
        snapshot.lastUpdated = Date()
        saveSnapshot(snapshot)
    }

    static func peekPendingActions() -> [WidgetPendingAction] {
        guard let data = sharedDefaults.data(forKey: BudgetSharedConstants.pendingActionsKey),
              let decoded = try? JSONDecoder().decode([WidgetPendingAction].self, from: data) else {
            return []
        }
        return decoded
    }

    static func drainPendingActions() -> [WidgetPendingAction] {
        let actions = peekPendingActions()
        if !actions.isEmpty {
            sharedDefaults.removeObject(forKey: BudgetSharedConstants.pendingActionsKey)
        }
        return actions
    }

    static func activeLocaleIdentifier() -> String {
        sharedDefaults.string(forKey: BudgetSharedConstants.localeIdentifierKey) ?? "en_CA"
    }

    static func activeCurrencyCode() -> String {
        sharedDefaults.string(forKey: BudgetSharedConstants.currencyCodeKey) ?? "CAD"
    }

    static func setActiveCurrency(code: String, localeIdentifier: String) {
        sharedDefaults.set(code, forKey: BudgetSharedConstants.currencyCodeKey)
        sharedDefaults.set(localeIdentifier, forKey: BudgetSharedConstants.localeIdentifierKey)
    }

    static func formatCurrency(_ value: Double, privacyHidden: Bool = false, compact: Bool = false) -> String {
        if privacyHidden {
            return "••••"
        }
        let locId = activeLocaleIdentifier()
        let code = activeCurrencyCode()
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: locId)
        if let range = locId.range(of: "@currency=") {
            let parsedCode = String(locId[range.upperBound...])
            if !parsedCode.isEmpty {
                formatter.currencyCode = parsedCode
                if parsedCode == "OMR" {
                    formatter.currencySymbol = "﷼"
                }
                if parsedCode == "OMR" || parsedCode == "KWD" || parsedCode == "BHD" {
                    formatter.minimumFractionDigits = 3
                    formatter.maximumFractionDigits = 3
                }
            }
        }
        if compact && abs(value) >= 1000 {
            let k = value / 1000.0
            let prefix: String
            switch code {
            case "CAD": prefix = "CA$"
            case "USD": prefix = "$"
            case "EUR": prefix = "€"
            case "GBP": prefix = "£"
            case "OMR": prefix = "﷼"
            default: prefix = formatter.currencySymbol ?? "\(code) "
            }
            return String(format: "\(prefix)%.1fk", k)
        }
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}

// MARK: - Live Activity Attributes (Dynamic Island & Lock Screen)

#if canImport(ActivityKit) && os(iOS)
nonisolated struct BudgetCycleAttributes: ActivityAttributes, Sendable {
    public nonisolated struct ContentState: Codable, Hashable, Sendable {
        var safeToSpendToday: Double
        var todaySpend: Double
        var totalSpent: Double
        var totalBudgetLimit: Double
        var netBalance: Double
        var nextBillName: String?
        var nextBillDays: Int?
        var updatedAt: Date

        var progress: Double {
            guard totalBudgetLimit > 0 else { return 0 }
            return min(max(totalSpent / totalBudgetLimit, 0), 1.0)
        }

        var remainingBudget: Double {
            totalBudgetLimit - totalSpent
        }
    }

    var monthTitle: String
}
#endif

// MARK: - Color Hex Helper for Shared Targets

extension Color {
    init?(hexString: String) {
        var cleanHex = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanHex.hasPrefix("#") { cleanHex.removeFirst() }
        guard let intVal = UInt64(cleanHex, radix: 16) else { return nil }
        let r, g, b: Double
        if cleanHex.count == 6 {
            r = Double((intVal >> 16) & 0xFF) / 255.0
            g = Double((intVal >> 8) & 0xFF) / 255.0
            b = Double(intVal & 0xFF) / 255.0
            self.init(red: r, green: g, blue: b)
        } else if cleanHex.count == 8 {
            let a = Double((intVal >> 24) & 0xFF) / 255.0
            r = Double((intVal >> 16) & 0xFF) / 255.0
            g = Double((intVal >> 8) & 0xFF) / 255.0
            b = Double(intVal & 0xFF) / 255.0
            self.init(red: r, green: g, blue: b, opacity: a)
        } else {
            return nil
        }
    }
}
