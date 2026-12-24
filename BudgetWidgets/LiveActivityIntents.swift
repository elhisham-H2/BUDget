import Foundation
import AppIntents
#if canImport(WidgetKit)
import WidgetKit
#endif
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

// NOTE: This file is intentionally duplicated in the BudgetApp and BudgetWidgets targets (like
// BudgetSharedBridge.swift). LiveActivityIntent.perform() runs inside the app process, so both
// targets need the type: the widget renders the button, the app executes it.

enum H2LiveActivityEvents {
    /// Posted in-process after a Dynamic Island button queues work, so AppDataStore applies it immediately.
    static let actionQueued = Notification.Name("h2LiveActivityActionQueued")
}

#if canImport(ActivityKit) && os(iOS)

struct LiveActivityQuickLogIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Quick Log from Dynamic Island"
    static var description = IntentDescription("Log a preset expense straight from the BUDget Live Activity.")
    static var isDiscoverable: Bool = false

    @Parameter(title: "Merchant Title", default: "Coffee")
    var expenseTitle: String

    @Parameter(title: "Amount", default: 5.0)
    var amount: Double

    @Parameter(title: "Category Hint", default: "Food")
    var categoryHint: String

    init() {}

    init(title: String, amount: Double, categoryHint: String = "Food") {
        self.expenseTitle = title
        self.amount = amount
        self.categoryHint = categoryHint
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard amount > 0, BudgetSharedBridge.hasPersistedSnapshot() else { return .result() }
        BudgetSharedBridge.enqueueAction(
            WidgetPendingAction(
                kind: .logTransaction,
                title: expenseTitle,
                amount: amount,
                isIncome: false,
                categoryId: nil,
                categoryNameHint: categoryHint,
                notes: "Logged via Dynamic Island"
            )
        )

        // Optimistically reflect the spend on the island right away; AppDataStore replaces this
        // with authoritative numbers as soon as it drains the queue.
        for activity in Activity<BudgetCycleAttributes>.activities {
            var state = activity.content.state
            state.todaySpend += amount
            state.totalSpent += amount
            state.netBalance -= amount
            state.safeToSpendToday = max(0, state.safeToSpendToday - amount)
            state.updatedAt = Date()
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        NotificationCenter.default.post(name: H2LiveActivityEvents.actionQueued, object: nil)
        return .result()
    }
}

struct LiveActivityPrivacyToggleIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Toggle Privacy from Dynamic Island"
    static var description = IntentDescription("Hide or reveal amounts on the BUDget Live Activity and widgets.")
    static var isDiscoverable: Bool = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.setPrivacyModeEnabled(!BudgetSharedBridge.isPrivacyModeEnabled())

        // Bump the activity so the island re-renders with the new privacy state.
        for activity in Activity<BudgetCycleAttributes>.activities {
            var state = activity.content.state
            state.updatedAt = Date()
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        NotificationCenter.default.post(name: H2LiveActivityEvents.actionQueued, object: nil)
        return .result()
    }
}

#endif
