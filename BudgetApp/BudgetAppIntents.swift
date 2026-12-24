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
        return .result(dialog: "Logged \(formatted) for \(merchantTitle) in BUDget.")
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

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "BUDget Screen"
    static var caseDisplayRepresentations: [H2DestinationTab: DisplayRepresentation] = [
        .dashboard: "Dashboard",
        .addTransaction: "Add Transaction",
        .ledger: "Transactions Ledger",
        .budgets: "Categories & Budgets",
        .budgetPlan: "Monthly Blueprint",
        .insights: "Insights & Wealth Lab",
        .aiCoach: "Buddy H² (AI Coach)"
    ]
}

struct OpenH2ScreenAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Open BUDget Screen"
    static var description = IntentDescription("Jump straight to a specific BUDget tab or Buddy H² tool.")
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

// MARK: - Power Tool Intents

enum H2PowerToolDestination: String, AppEnum {
    case vault
    case subscriptions
    case friends
    case rules
    case report
    case security

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "BUDget Tool"
    static var caseDisplayRepresentations: [H2PowerToolDestination: DisplayRepresentation] = [
        .vault: "Card & ID Vault",
        .subscriptions: "Subscription Radar",
        .friends: "Friends & Going Out",
        .rules: "Merchant Rules",
        .report: "Monthly Report",
        .security: "Security Center"
    ]
}

struct OpenPowerToolAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Open BUDget Tool"
    static var description = IntentDescription("Open your Card & ID Vault, Subscription Radar, Friends & Going Out and more.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Tool", default: .vault)
    var tool: H2PowerToolDestination

    @MainActor
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(tool.rawValue, forKey: "h2_pending_power_tool")
        return .result()
    }
}

struct StartNightOutAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Start a Night Out Budget"
    static var description = IntentDescription("Start a live going-out budget in BUDget. Every expense you log counts until you end it.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Budget")
    var budget: Double

    @Parameter(title: "Name", default: "Night Out")
    var name: String

    static var parameterSummary: some ParameterSummary {
        Summary("Start \(\.$name) with \(\.$budget)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard budget > 0 else {
            return .result(dialog: "Please give a budget greater than zero.")
        }
        UserDefaults.standard.set(budget, forKey: "h2_pending_outing_budget")
        UserDefaults.standard.set(name, forKey: "h2_pending_outing_title")
        UserDefaults.standard.set("friends", forKey: "h2_pending_power_tool")
        return .result(dialog: "Started \(name) with \(BudgetSharedBridge.formatCurrency(budget)). Have fun!")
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
            intent: OpenPowerToolAppIntent(),
            phrases: [
                "Show my cards in \(.applicationName)",
                "Open my vault in \(.applicationName)",
                "Open \(\.$tool) in \(.applicationName)"
            ],
            shortTitle: "Card & ID Vault",
            systemImageName: "wallet.pass.fill"
        )
        AppShortcut(
            intent: StartNightOutAppIntent(),
            phrases: [
                "Start a night out in \(.applicationName)",
                "I'm going out with \(.applicationName)"
            ],
            shortTitle: "Night Out",
            systemImageName: "party.popper.fill"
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
