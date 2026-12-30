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
    static let accentKey = "h2_accent_hex_v1"
    static let accentGlowKey = "h2_accent_glow_hex_v1"
    /// The next 30 days of prayer times: [["name": String, "time": Double]].
    static let prayerTimesKey = "h2_widget_prayer_times_v1"
    /// The next holidays for each section that's on: [["name": String, "time": Double, "faith": String]].
    static let holidaysKey = "h2_widget_holidays_v1"
    /// The next Shabbats: [["start": Double, "end": Double]].
    static let shabbatKey = "h2_widget_shabbat_v1"
    /// Shared measurement unit preferences (`MeasurementPrefs` JSON).
    static let measurementPrefsKey = "h2_measurement_prefs_v1"
    /// Selected place metadata written by WeatherCenter for widgets.
    static let widgetPlaceKey = "h2_widget_place_v1"
    static let widgetPlaceNameKey = "h2_widget_place_name_v1"
    static let widgetPlaceTimezoneKey = "h2_widget_timezone_v1"
    /// Daily prayer log summary shared only when Islamic prayer times are enabled.
    static let prayerProgressKey = "h2_widget_prayer_progress_v1"
    /// Security shield, password vault health, and quick Tasbih state for widgets.
    static let vpnShieldActiveKey = "h2_widget_vpn_shield_active_v1"
    static let vaultSummaryKey = "h2_widget_vault_summary_v1"
    static let tasbihStateKey = "h2_widget_tasbih_state_v1"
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

/// A one-tap button that logs a purchase.
struct WidgetQuickEntry: Codable, Hashable, Sendable {
    var title: String
    var amount: Double
    var categoryName: String?
    var icon: String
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
    /// Missing in snapshots saved by older versions.
    var quickEntries: [WidgetQuickEntry]? = nil
    var kohoSpendable: Double? = nil
    var kohoCoverRemaining: Double? = nil
    var kohoCoverLimit: Double? = nil
    var totalDebtRemaining: Double? = nil
    var friendsOwedYou: Double? = nil
    var friendsYouOwe: Double? = nil
    var vpnShieldActive: Bool? = nil
    var vaultItemCount: Int? = nil
    var passwordHealthScore: Int? = nil
    var tasbihPhrase: String? = nil
    var tasbihCount: Int? = nil
    var tasbihGoal: Int? = nil
    var activeDebtCount: Int? = nil
    var topDebtName: String? = nil
    var topDebtBalance: Double? = nil
    var topDebtAPR: Double? = nil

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

    var hasActiveData: Bool {
        totalBudgetLimit > 0
            || totalIncome > 0
            || totalExpense > 0
            || planTotalIncome > 0
            || planFixedBills > 0
            || planTotalDebt > 0
            || !categories.isEmpty
            || !upcomingBills.isEmpty
            || !savingsGoals.isEmpty
            || !recentTransactions.isEmpty
    }

    static var empty: WidgetBudgetSnapshot {
        WidgetBudgetSnapshot(
            netBalance: 0,
            totalIncome: 0,
            totalExpense: 0,
            totalBudgetLimit: 0,
            planTotalIncome: 0,
            planFixedBills: 0,
            planTotalDebt: 0,
            planProjectedSavings: 0,
            todaySpend: 0,
            safeToSpendToday: 0,
            projectedMonthEndSpend: 0,
            daysRemainingInMonth: 30,
            categories: [],
            upcomingBills: [],
            savingsGoals: [],
            recentTransactions: [],
            dailySpendSeries: [],
            lastUpdated: Date()
        )
    }

    static var placeholder: WidgetBudgetSnapshot {
        WidgetBudgetSnapshot(
            netBalance: 1200.00,
            totalIncome: 3000.00,
            totalExpense: 800.00,
            totalBudgetLimit: 1800.00,
            planTotalIncome: 3000.00,
            planFixedBills: 1100.00,
            planTotalDebt: 200.00,
            planProjectedSavings: 500.00,
            todaySpend: 15.00,
            safeToSpendToday: 50.00,
            projectedMonthEndSpend: 1500.00,
            daysRemainingInMonth: 15,
            categories: [
                WidgetCategorySnapshot(id: UUID(), name: "Housing & Utilities", budgetLimit: 1000, spent: 500, colorHex: "007AFF", iconName: "house.fill"),
                WidgetCategorySnapshot(id: UUID(), name: "Food & Groceries", budgetLimit: 400, spent: 150, colorHex: "34C759", iconName: "fork.knife"),
                WidgetCategorySnapshot(id: UUID(), name: "Subscriptions", budgetLimit: 100, spent: 40, colorHex: "AF52DE", iconName: "repeat.circle.fill"),
                WidgetCategorySnapshot(id: UUID(), name: "Transportation", budgetLimit: 300, spent: 110, colorHex: "FF9500", iconName: "car.fill")
            ],
            upcomingBills: [
                WidgetBillSnapshot(id: UUID(), name: "Home Internet", amount: 65.00, reimbursement: 0, dayOfMonth: 15, group: "Utility", isPaidThisMonth: false, iconName: "wifi", colorHex: "7C3AED"),
                WidgetBillSnapshot(id: UUID(), name: "Cloud Storage", amount: 10.00, reimbursement: 0, dayOfMonth: 22, group: "Subscription", isPaidThisMonth: false, iconName: "icloud.fill", colorHex: "8E8E93")
            ],
            savingsGoals: [
                WidgetGoalSnapshot(id: UUID(), name: "Emergency Fund", currentAmount: 500, targetAmount: 2000, iconName: "shield.fill", colorHex: "34C759"),
                WidgetGoalSnapshot(id: UUID(), name: "Travel Reserve", currentAmount: 800, targetAmount: 3000, iconName: "airplane", colorHex: "FF9500")
            ],
            recentTransactions: [
                WidgetTransactionSnapshot(id: UUID(), title: "Corner Cafe", amount: 5.50, isIncome: false, categoryName: "Food & Groceries", categoryColorHex: "34C759", categoryIcon: "fork.knife", date: Date()),
                WidgetTransactionSnapshot(id: UUID(), title: "Market Run", amount: 42.00, isIncome: false, categoryName: "Food & Groceries", categoryColorHex: "34C759", categoryIcon: "fork.knife", date: Date().addingTimeInterval(-3600))
            ],
            dailySpendSeries: [
                WidgetDailySpendPoint(dayOffset: -6, dayLabel: "M", amount: 20),
                WidgetDailySpendPoint(dayOffset: -5, dayLabel: "T", amount: 45),
                WidgetDailySpendPoint(dayOffset: -4, dayLabel: "W", amount: 15),
                WidgetDailySpendPoint(dayOffset: -3, dayLabel: "T", amount: 60),
                WidgetDailySpendPoint(dayOffset: -2, dayLabel: "F", amount: 35),
                WidgetDailySpendPoint(dayOffset: -1, dayLabel: "S", amount: 50),
                WidgetDailySpendPoint(dayOffset: 0, dayLabel: "S", amount: 15)
            ],
            lastUpdated: Date(),
            quickEntries: [
                WidgetQuickEntry(title: "Lunch", amount: 12, categoryName: nil, icon: "fork.knife"),
                WidgetQuickEntry(title: "Gas", amount: 40, categoryName: nil, icon: "fuelpump.fill")
            ],
            kohoSpendable: 425.00,
            kohoCoverRemaining: 100.00,
            kohoCoverLimit: 100.00,
            totalDebtRemaining: 2850.00,
            friendsOwedYou: 145.00,
            friendsYouOwe: 35.00,
            vpnShieldActive: true,
            vaultItemCount: 14,
            passwordHealthScore: 94,
            tasbihPhrase: "Fatima Tasbih (33·33·34)",
            tasbihCount: 33,
            tasbihGoal: 100,
            activeDebtCount: 2,
            topDebtName: "Visa Rewards",
            topDebtBalance: 1950.0,
            topDebtAPR: 19.99
        )
    }
}

// MARK: - Bidirectional Widget Action Queue

enum WidgetActionKind: String, Codable, Sendable {
    case logTransaction
    case markBillPaid
    case boostSavingsGoal
    case incrementTasbih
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
    /// Card name or last four digits, as Apple Pay reports it.
    var cardHint: String?
    var paymentMethod: String?
    /// Bank or Interac reference, so the same transfer is never logged twice.
    var reference: String?
    var person: String?
}

// MARK: - Shared App Group Store Bridge

enum BudgetSharedBridge {
    private static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
    }

    static func loadSnapshot() -> WidgetBudgetSnapshot {
        guard let data = sharedDefaults.data(forKey: BudgetSharedConstants.snapshotKey),
              let decoded = try? JSONDecoder().decode(WidgetBudgetSnapshot.self, from: data) else {
            return .empty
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

    static func clearSnapshot() {
        sharedDefaults.removeObject(forKey: BudgetSharedConstants.snapshotKey)
    }

    /// The theme picked in the app, so the widgets match it. Royal Purple until one is saved.
    static func accentHexes() -> (fill: String, glow: String) {
        (sharedDefaults.string(forKey: BudgetSharedConstants.accentKey) ?? "7C3AED", sharedDefaults.string(forKey: BudgetSharedConstants.accentGlowKey) ?? "C084FC")
    }

    static func setAccent(fill: String, glow: String) {
        sharedDefaults.set(fill, forKey: BudgetSharedConstants.accentKey)
        sharedDefaults.set(glow, forKey: BudgetSharedConstants.accentGlowKey)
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
            let category = snapshot.categories.first { cat in
                if let id = action.categoryId { return cat.id == id }
                return action.categoryNameHint.map { cat.name.localizedCaseInsensitiveContains($0) } ?? false
            }
            snapshot.recentTransactions.insert(
                WidgetTransactionSnapshot(
                    id: action.id,
                    title: title,
                    amount: amount,
                    isIncome: isIncome,
                    categoryName: category?.name ?? "General",
                    categoryColorHex: category?.colorHex ?? "7C3AED",
                    categoryIcon: category?.iconName ?? (isIncome ? "arrow.down.left" : "cart.fill"),
                    date: action.createdAt
                ),
                at: 0
            )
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
                }) {
                    snapshot.categories[idx].spent += amount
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
        case .incrementTasbih:
            let state = tasbihState()
            let nextCount = state.count + 1
            let phrase = action.title ?? state.phrase
            setTasbihState(phrase: phrase, count: nextCount, goal: state.goal)
            snapshot.tasbihPhrase = phrase
            snapshot.tasbihCount = nextCount
            snapshot.tasbihGoal = state.goal
        }
        snapshot.lastUpdated = Date()
        saveSnapshot(snapshot)
    }

    static func setVPNShieldActive(_ active: Bool) {
        sharedDefaults.set(active, forKey: BudgetSharedConstants.vpnShieldActiveKey)
        var snapshot = loadSnapshot()
        if snapshot.vpnShieldActive != active {
            snapshot.vpnShieldActive = active
            saveSnapshot(snapshot)
        }
    }

    static func isVPNShieldActive() -> Bool {
        sharedDefaults.bool(forKey: BudgetSharedConstants.vpnShieldActiveKey)
    }

    static func setVaultMetrics(count: Int, healthScore: Int) {
        let clampedScore = max(0, min(100, healthScore))
        sharedDefaults.set(["count": max(0, count), "score": clampedScore], forKey: BudgetSharedConstants.vaultSummaryKey)
        var snapshot = loadSnapshot()
        if snapshot.vaultItemCount != count || snapshot.passwordHealthScore != clampedScore {
            snapshot.vaultItemCount = count
            snapshot.passwordHealthScore = clampedScore
            saveSnapshot(snapshot)
        }
    }

    static func vaultMetrics() -> (count: Int, healthScore: Int) {
        guard let dict = sharedDefaults.dictionary(forKey: BudgetSharedConstants.vaultSummaryKey) else {
            return (0, 100)
        }
        return (dict["count"] as? Int ?? 0, dict["score"] as? Int ?? 100)
    }

    static func setTasbihState(phrase: String, count: Int, goal: Int) {
        let cleanGoal = max(1, goal)
        let cleanCount = max(0, count)
        sharedDefaults.set([
            "phrase": phrase,
            "count": cleanCount,
            "goal": cleanGoal,
            "day": Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        ], forKey: BudgetSharedConstants.tasbihStateKey)
        var snapshot = loadSnapshot()
        snapshot.tasbihPhrase = phrase
        snapshot.tasbihCount = cleanCount
        snapshot.tasbihGoal = cleanGoal
        saveSnapshot(snapshot)
    }

    static func tasbihState(now: Date = Date()) -> (phrase: String, count: Int, goal: Int) {
        guard let dict = sharedDefaults.dictionary(forKey: BudgetSharedConstants.tasbihStateKey) else {
            return ("SubhanAllah", 0, 33)
        }
        let phrase = (dict["phrase"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "SubhanAllah"
        let goal = max(1, dict["goal"] as? Int ?? 33)
        let dayTime = dict["day"] as? Double ?? 0
        let isToday = dayTime > 0 && Calendar.current.isDate(Date(timeIntervalSince1970: dayTime), inSameDayAs: now)
        let count = isToday ? max(0, dict["count"] as? Int ?? 0) : 0
        return (phrase, count, goal)
    }

    static func incrementWidgetTasbih() {
        let state = tasbihState()
        enqueueAction(WidgetPendingAction(kind: .incrementTasbih, title: state.phrase))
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
            let prefix = currencySymbolPrefix(code: code, formatter: formatter)
            return String(format: "\(prefix)%.1fk", k)
        }
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }

    private static func currencySymbolPrefix(code: String, formatter: NumberFormatter) -> String {
        switch code {
        case "CAD": return "CA$"
        case "USD": return "$"
        case "EUR": return "€"
        case "GBP": return "£"
        case "OMR": return "﷼"
        default: return formatter.currencySymbol ?? "\(code) "
        }
    }

    static func formatQuickButton(_ value: Double, labelSuffix: String? = nil, privacyHidden: Bool = false) -> String {
        let base: String
        if privacyHidden {
            base = "+••••"
        } else if abs(value) < 1000 && value.rounded() == value {
            let locId = activeLocaleIdentifier()
            let code = activeCurrencyCode()
            let formatter = NumberFormatter()
            formatter.numberStyle = .currency
            formatter.locale = Locale(identifier: locId)
            if let range = locId.range(of: "@currency=") {
                let parsedCode = String(locId[range.upperBound...])
                if !parsedCode.isEmpty { formatter.currencyCode = parsedCode }
            }
            base = "+\(currencySymbolPrefix(code: code, formatter: formatter))\(Int(value))"
        } else {
            base = "+\(formatCurrency(value, privacyHidden: false, compact: true))"
        }
        if let labelSuffix, !labelSuffix.isEmpty {
            return "\(base) \(labelSuffix)"
        }
        return base
    }

    private static func sharedMeasurementDict() -> [String: Any]? {
        guard let data = sharedDefaults.data(forKey: BudgetSharedConstants.measurementPrefsKey) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func preferredTemperatureUnit() -> UnitTemperature {
        switch sharedMeasurementDict()?["temperature"] as? String {
        case "celsius": return .celsius
        case "fahrenheit": return .fahrenheit
        default: return Locale.current.measurementSystem == .us ? .fahrenheit : .celsius
        }
    }

    static func formatTemperature(_ celsius: Double) -> String {
        let converted = Measurement(value: celsius, unit: UnitTemperature.celsius).converted(to: preferredTemperatureUnit()).value
        return "\(Int(converted.rounded()))°"
    }

    static func formatWater(_ ml: Double, compact: Bool = false) -> String {
        if sharedMeasurementDict()?["water"] as? String == "oz" {
            let oz = Int((ml / 29.5735).rounded())
            return compact ? "\(oz) oz" : "\(oz) fl oz"
        }
        return "\(Int(ml.rounded())) mL"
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
        /// Active account accent (fill + glow) so the Dynamic Island follows account / theme switches.
        var accentHex: String? = nil
        var accentGlowHex: String? = nil
        /// Your most recent real transaction.
        var latestTitle: String? = nil
        var latestAmount: Double? = nil
        var latestIsIncome: Bool? = nil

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

// MARK: - Separate looks for the Dynamic Island & Lock Screen

enum LiveActivityLook {
    enum IslandFocus: String, CaseIterable, Sendable { case automatic, latest, spentToday, nextBill }
    enum LockStyle: String, CaseIterable, Sendable { case full, compact }

    private static let islandKey = "h2_island_focus_v1"
    private static let lockKey = "h2_lock_style_v1"
    private static var defaults: UserDefaults { UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard }

    static func islandFocus() -> IslandFocus {
        defaults.string(forKey: islandKey).flatMap(IslandFocus.init) ?? .automatic
    }

    static func lockStyle() -> LockStyle {
        defaults.string(forKey: lockKey).flatMap(LockStyle.init) ?? .full
    }

    static func set(islandFocus: IslandFocus, lockStyle: LockStyle) {
        defaults.set(islandFocus.rawValue, forKey: islandKey)
        defaults.set(lockStyle.rawValue, forKey: lockKey)
    }

    /// Shows a new entry on a running Live Activity right away. The app replaces it with exact numbers.
    static func record(title: String, amount: Double, isIncome: Bool) async {
        #if canImport(ActivityKit) && os(iOS)
        for activity in Activity<BudgetCycleAttributes>.activities {
            var state = activity.content.state
            if isIncome {
                state.netBalance += amount
            } else {
                state.todaySpend += amount
                state.totalSpent += amount
                state.netBalance -= amount
                state.safeToSpendToday = max(0, state.safeToSpendToday - amount)
            }
            state.latestTitle = title
            state.latestAmount = amount
            state.latestIsIncome = isIncome
            state.updatedAt = Date()
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
        #endif
    }
}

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
