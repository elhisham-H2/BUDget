import Foundation
import AppIntents
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Siri & Shortcuts App Intents (In-App)

struct LogExpenseAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Expense or Income"
    static var description = IntentDescription("Quickly record a transaction into H² Finance.")

    @Parameter(title: "Merchant or Title")
    var merchantTitle: String

    @Parameter(title: "Amount (CA$)")
    var amount: Double

    @Parameter(title: "Is Income?", default: false)
    var isIncome: Bool

    @Parameter(title: "Category Name", default: "Food & Dining")
    var categoryHint: String

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$amount) at \(\.$merchantTitle) in \(\.$categoryHint)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard amount > 0 else {
            return .result(dialog: "Please specify an amount greater than zero.")
        }

        let action = WidgetPendingAction(
            kind: .logTransaction,
            title: merchantTitle,
            amount: amount,
            isIncome: isIncome,
            categoryId: nil,
            categoryNameHint: categoryHint,
            notes: "Logged via Siri / Shortcuts"
        )
        BudgetSharedBridge.enqueueAction(action)

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif

        let formatted = BudgetSharedBridge.formatCurrency(amount)
        return .result(dialog: "Logged \(formatted) for \(merchantTitle) in H² Finance.")
    }
}

struct CheckSafeToSpendAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Safe-to-Spend Budget"
    static var description = IntentDescription("Check your remaining monthly budget, daily safe-to-spend pace, and next due bill.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let snapshot = BudgetSharedBridge.loadSnapshot()
        let safeDaily = BudgetSharedBridge.formatCurrency(snapshot.safeToSpendToday)
        let remaining = BudgetSharedBridge.formatCurrency(max(0, snapshot.remainingBudget))
        let spent = BudgetSharedBridge.formatCurrency(snapshot.totalExpense)

        if let nextBill = snapshot.nextUnpaidBill {
            let billAmt = BudgetSharedBridge.formatCurrency(nextBill.netAmount)
            return .result(
                dialog: "You can safely spend \(safeDaily) today. You have \(remaining) left this month after spending \(spent). Next unpaid bill: \(nextBill.name) (\(billAmt)) on day \(nextBill.dayOfMonth)."
            )
        } else {
            return .result(
                dialog: "You can safely spend \(safeDaily) today, with \(remaining) remaining for the month."
            )
        }
    }
}

enum H2DestinationTab: String, AppEnum {
    case dashboard
    case addTransaction
    case ledger
    case budgets
    case budgetPlan
    case insights
    case aiCoach

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "H² Finance Screen"
    static var caseDisplayRepresentations: [H2DestinationTab: DisplayRepresentation] = [
        .dashboard: "Dashboard",
        .addTransaction: "Add Transaction",
        .ledger: "Transactions Ledger",
        .budgets: "Categories & Budgets",
        .budgetPlan: "Monthly Blueprint",
        .insights: "Insights & Wealth Lab",
        .aiCoach: "AI Finance Coach"
    ]
}

struct OpenH2ScreenAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Open H² Finance Screen"
    static var description = IntentDescription("Jump straight to a specific H² Finance tab or tool.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Screen", default: .addTransaction)
    var destination: H2DestinationTab

    @MainActor
    func perform() async throws -> some IntentResult {
        switch destination {
        case .dashboard:
            UserDefaults.standard.set(0, forKey: "h2_pending_deep_tab")
        case .budgetPlan:
            UserDefaults.standard.set(1, forKey: "h2_pending_deep_tab")
        case .ledger:
            UserDefaults.standard.set(2, forKey: "h2_pending_deep_tab")
        case .budgets:
            UserDefaults.standard.set(3, forKey: "h2_pending_deep_tab")
        case .insights:
            UserDefaults.standard.set(4, forKey: "h2_pending_deep_tab")
        case .addTransaction:
            UserDefaults.standard.set(true, forKey: "h2_pending_open_add_transaction")
        case .aiCoach:
            UserDefaults.standard.set(true, forKey: "h2_pending_open_ai_coach")
        }
        return .result()
    }
}

struct BudgetAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheckSafeToSpendAppIntent(),
            phrases: [
                "Check my budget in \(.applicationName)",
                "How much can I spend today in \(.applicationName)",
                "Budget status in \(.applicationName)"
            ],
            shortTitle: "Safe to Spend",
            systemImageName: "dollarsign.gauge.chart.lefthalf.righthalf"
        )
        AppShortcut(
            intent: LogExpenseAppIntent(),
            phrases: [
                "Log an expense in \(.applicationName)",
                "Add transaction in \(.applicationName)"
            ],
            shortTitle: "Log Transaction",
            systemImageName: "plus.circle.fill"
        )
        AppShortcut(
            intent: OpenH2ScreenAppIntent(),
            phrases: [
                "Open \(\.$destination) in \(.applicationName)"
            ],
            shortTitle: "Open Screen",
            systemImageName: "sparkles"
        )
    }
}
