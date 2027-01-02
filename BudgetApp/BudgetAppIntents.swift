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
    case clock
    case calendar
    case notes
    case calculator
    case badges
    case weather
    case lists
    case business
    case receipts
    case work
    case car
    case health
    case payday
    case afford
    case recap
    case friends
    case subscriptions
    case rules
    case report
    case security
    case passwords
    case vpn
    case mailSync
    case travel

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "BUDget Tool"
    static var caseDisplayRepresentations: [H2PowerToolDestination: DisplayRepresentation] = [
        .vault: "Card & ID Vault",
        .clock: "Clock & Timers",
        .calendar: "Calendar & Reminders",
        .notes: "Notes Studio",
        .calculator: "Calculator & FX Pro",
        .badges: "Focus & Badges",
        .weather: "Weather",
        .lists: "School & Lists",
        .business: "My Business",
        .receipts: "Receipts & Warranties",
        .work: "Work & Taxes",
        .car: "My Car",
        .health: "Health",
        .payday: "Payday Mode",
        .afford: "Can I Afford It?",
        .recap: "Weekly Recap",
        .friends: "Friends & Going Out",
        .subscriptions: "Subscription Radar",
        .rules: "Merchant Rules",
        .report: "Monthly Report",
        .security: "Security Center",
        .passwords: "Password Vault",
        .vpn: "VPN & DNS Shield",
        .mailSync: "Mail & Alert Sync",
        .travel: "Travel & FX Mode"
    ]
}

enum IntentSpendPerkCategory: String, AppEnum {
    case groceries = "Groceries"
    case dining = "Dining"
    case gas = "Gas"
    case travel = "Travel"
    case everyday = "Everyday"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Purchase Category"
    static var caseDisplayRepresentations: [IntentSpendPerkCategory: DisplayRepresentation] = [
        .groceries: "Groceries",
        .dining: "Dining",
        .gas: "Gas & EV",
        .travel: "Travel",
        .everyday: "Everyday"
    ]
}

struct BestCardToSwipeAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Best Card to Swipe"
    static var description = IntentDescription("Ask Siri which wallet card earns the highest rewards for your purchase category.")

    @Parameter(title: "Category", default: .groceries)
    var category: IntentSpendPerkCategory

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let snapshot = BudgetSharedBridge.loadSnapshot()
        let perks = snapshot.bestCardPerks ?? []
        let pick = perks.first(where: { $0.category.caseInsensitiveCompare(category.rawValue) == .orderedSame })
            ?? perks.first
        guard let pick else {
            return .result(dialog: "Add a card in BUDget Wallet to unlock Best Card recommendations.")
        }
        return .result(dialog: "For \(category.rawValue), swipe \(pick.cardName) ending in \(pick.last4) for \(String(format: "%.1f", pick.cashbackPercent))% rewards.")
    }
}

enum IntentFXCurrency: String, AppEnum {
    case CAD, USD, EUR, GBP, OMR, SAR, AED, JPY, AUD, CHF, KWD, QAR, BHD, INR

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Currency"
    static var caseDisplayRepresentations: [IntentFXCurrency: DisplayRepresentation] = [
        .CAD: "CAD (Canadian Dollar)",
        .USD: "USD (US Dollar)",
        .EUR: "EUR (Euro)",
        .GBP: "GBP (British Pound)",
        .OMR: "OMR (Omani Rial)",
        .SAR: "SAR (Saudi Riyal)",
        .AED: "AED (UAE Dirham)",
        .JPY: "JPY (Japanese Yen)",
        .AUD: "AUD (Australian Dollar)",
        .CHF: "CHF (Swiss Franc)",
        .KWD: "KWD (Kuwaiti Dinar)",
        .QAR: "QAR (Qatari Riyal)",
        .BHD: "BHD (Bahraini Dinar)",
        .INR: "INR (Indian Rupee)"
    ]
}

struct ConvertCurrencyAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Convert Currency in BUDget"
    static var description = IntentDescription("Convert between live cached world currencies powered by BUDget FX.")

    @Parameter(title: "Amount", default: 100.0)
    var amount: Double

    @Parameter(title: "From", default: .CAD)
    var fromCurrency: IntentFXCurrency

    @Parameter(title: "To", default: .USD)
    var toCurrency: IntentFXCurrency

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let converted = BudgetSharedBridge.convertFX(amount, from: fromCurrency.rawValue, to: toCurrency.rawValue)
        let formattedOut = String(format: "%.2f", converted)
        return .result(dialog: "\(String(format: "%.2f", amount)) \(fromCurrency.rawValue) equals \(formattedOut) \(toCurrency.rawValue).")
    }
}

struct StartFocusTimerAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Focus Timer"
    static var description = IntentDescription("Start a Pomodoro focus countdown in BUDget Clock Studio and Dynamic Island.")

    @Parameter(title: "Minutes", default: 25)
    var minutes: Int

    @Parameter(title: "Label", default: "Deep Focus")
    var label: String

    static var parameterSummary: some ParameterSummary {
        Summary("Start \(\.$minutes)m \(\.$label) timer")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let clampedMinutes = min(max(1, minutes), 180)
        let seconds = TimeInterval(clampedMinutes * 60)
        ClockStudioStore.shared.startNewTimer(label: label, seconds: seconds)
        ClockSharedBridge.startTimerFromWidget(label: label, seconds: seconds)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "ClockProWidget")
        #endif
        return .result(dialog: "Started \(clampedMinutes)-minute \(label) timer in BUDget.")
    }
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

enum H2FocusFilterMode: String, AppEnum {
    case standard = "Standard"
    case work = "Work Focus"
    case personal = "Personal Focus"
    case minimal = "Essential Only"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "BUDget Workspace Focus"
    static var caseDisplayRepresentations: [H2FocusFilterMode: DisplayRepresentation] = [
        .standard: "Standard (All Tools)",
        .work: "Work Focus (Hide Social & Travel)",
        .personal: "Personal Focus (Hide Business)",
        .minimal: "Essential Only"
    ]
}

struct BudgetFocusFilterIntent: SetFocusFilterIntent {
    static var title: LocalizedStringResource = "Set BUDget Workspace Focus"
    static var description: IntentDescription? = IntentDescription("Automatically declutter BUDget tools based on your active Apple Focus mode.")

    @Parameter(title: "Workspace Focus", default: .standard)
    var mode: H2FocusFilterMode

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "BUDget: \(mode.rawValue)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let preset: H2FocusPreset
        switch mode {
        case .standard: preset = .none
        case .work: preset = .work
        case .personal: preset = .personal
        case .minimal: preset = .minimal
        }
        H2WorkspaceModules.applyFocusPreset(preset)
        return .result()
    }
}

struct OpenCheckoutAssistantIntent: AppIntent {
    static var title: LocalizedStringResource = "Open At-the-Register Checkout"
    static var description = IntentDescription("See your best card to swipe, loyalty barcodes, and safe-to-spend balance.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: "h2_pending_open_checkout")
        return .result()
    }
}

struct OpenWrappedRecapIntent: AppIntent {
    static var title: LocalizedStringResource = "Open BUDget Wrapped"
    static var description = IntentDescription("View your animated monthly money story and no-spend streaks.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: "h2_pending_open_wrapped")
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
            intent: OpenCheckoutAssistantIntent(),
            phrases: [
                "Checkout mode in \(.applicationName)",
                "Open register in \(.applicationName)"
            ],
            shortTitle: "Checkout HUD",
            systemImageName: "creditcard.and.123"
        )
        AppShortcut(
            intent: OpenWrappedRecapIntent(),
            phrases: [
                "Show my wrapped in \(.applicationName)",
                "Monthly story in \(.applicationName)"
            ],
            shortTitle: "BUDget Wrapped",
            systemImageName: "sparkles.tv.fill"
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
        AppShortcut(
            intent: BestCardToSwipeAppIntent(),
            phrases: [
                "Which card should I use in \(.applicationName)",
                "Best card for \(\.$category) in \(.applicationName)"
            ],
            shortTitle: "Best Card",
            systemImageName: "creditcard.and.123"
        )
        AppShortcut(
            intent: StartFocusTimerAppIntent(),
            phrases: [
                "Start a focus timer in \(.applicationName)",
                "Start Pomodoro in \(.applicationName)"
            ],
            shortTitle: "Focus Timer",
            systemImageName: "timer"
        )
    }
}
