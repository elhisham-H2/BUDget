import WidgetKit
import AppIntents
import Foundation

// MARK: - Widget Display Focus Enum

enum WidgetDisplayFocus: String, AppEnum, Sendable {
    case balanceAndPace = "Balance & Safe-to-Spend"
    case spendSparkline = "7-Day Spend Velocity"
    case cashflowHealth = "Monthly Plan Health"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Display Focus"
    static var caseDisplayRepresentations: [WidgetDisplayFocus: DisplayRepresentation] = [
        .balanceAndPace: "Balance & Safe-to-Spend",
        .spendSparkline: "7-Day Spend Velocity",
        .cashflowHealth: "Monthly Plan Health"
    ]
}

// MARK: - Configurable Overview Widget Intent

struct NetBalanceWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "H² Overview Settings"
    static var description = IntentDescription("Choose what financial insight to highlight and optionally hide dollar values.")

    @Parameter(title: "Highlight Mode", default: .balanceAndPace)
    var displayFocus: WidgetDisplayFocus

    @Parameter(title: "Hide Dollar Amounts", default: false)
    var hideAmounts: Bool
}

// MARK: - Configurable Category Entity & Intent

struct WidgetCategoryEntity: AppEntity, Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let iconName: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Budget Category"
    static var defaultQuery = WidgetCategoryQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            image: .init(systemName: iconName)
        )
    }
}

struct WidgetCategoryQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [WidgetCategoryEntity] {
        let snapshot = BudgetSharedBridge.loadSnapshot()
        return snapshot.categories
            .filter { identifiers.contains($0.id) }
            .map { WidgetCategoryEntity(id: $0.id, name: $0.name, iconName: $0.iconName) }
    }

    func suggestedEntities() async throws -> [WidgetCategoryEntity] {
        let snapshot = BudgetSharedBridge.loadSnapshot()
        return snapshot.categories.map {
            WidgetCategoryEntity(id: $0.id, name: $0.name, iconName: $0.iconName)
        }
    }

    func defaultResult() async -> WidgetCategoryEntity? {
        let snapshot = BudgetSharedBridge.loadSnapshot()
        let preferred = snapshot.categories.first(where: { $0.name.localizedCaseInsensitiveContains("Food") })
            ?? snapshot.categories.first
        return preferred.map { WidgetCategoryEntity(id: $0.id, name: $0.name, iconName: $0.iconName) }
    }
}

enum QuickAmountPreset: Int, AppEnum, Sendable {
    case five = 5
    case ten = 10
    case twentyFive = 25
    case fifty = 50

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Quick Log Amount"
    static var caseDisplayRepresentations: [QuickAmountPreset: DisplayRepresentation] = [
        .five: "CA$5",
        .ten: "CA$10",
        .twentyFive: "CA$25",
        .fifty: "CA$50"
    ]
}

struct CategoryBudgetWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Category Tracker Settings"
    static var description = IntentDescription("Pick a budget category and quick-log button amount.")

    @Parameter(title: "Category")
    var category: WidgetCategoryEntity?

    @Parameter(title: "Quick Log Step", default: .ten)
    var quickAmount: QuickAmountPreset
}

// MARK: - Interactive Widget & Control Center Intents

struct QuickLogExpenseWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Quick Log Expense"
    static var description = IntentDescription("Log an instant preset expense directly from your Home Screen or Control Center.")

    @Parameter(title: "Merchant Title", default: "")
    var expenseTitle: String

    @Parameter(title: "Amount", default: 0)
    var amount: Double

    @Parameter(title: "Category ID")
    var categoryIdString: String?

    @Parameter(title: "Category Hint")
    var categoryHint: String?

    init() {}

    init(title: String, amount: Double, categoryId: UUID? = nil, categoryHint: String? = nil) {
        self.expenseTitle = title
        self.amount = amount
        self.categoryIdString = categoryId?.uuidString
        self.categoryHint = categoryHint
    }

    init(entry: WidgetQuickEntry) {
        self.init(title: entry.title, amount: entry.amount, categoryHint: entry.categoryName)
    }

    func perform() async throws -> some IntentResult {
        guard amount > 0, BudgetSharedBridge.hasPersistedSnapshot() else { return .result() }
        let parsedId = categoryIdString.flatMap { UUID(uuidString: $0) }
        let action = WidgetPendingAction(
            kind: .logTransaction,
            title: expenseTitle,
            amount: amount,
            isIncome: false,
            categoryId: parsedId,
            categoryNameHint: categoryHint,
            notes: "Logged via Widget"
        )
        BudgetSharedBridge.enqueueAction(action)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct MarkBillPaidWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Mark Bill Paid"
    static var description = IntentDescription("Mark an upcoming monthly bill paid and record it in your ledger.")

    @Parameter(title: "Bill ID")
    var billIdString: String

    @Parameter(title: "Bill Name")
    var billName: String

    init() {
        self.billIdString = ""
        self.billName = ""
    }

    init(billId: UUID, billName: String) {
        self.billIdString = billId.uuidString
        self.billName = billName
    }

    func perform() async throws -> some IntentResult {
        guard let uuid = UUID(uuidString: billIdString) else { return .result() }
        let action = WidgetPendingAction(
            kind: .markBillPaid,
            title: billName,
            targetEntityId: uuid
        )
        BudgetSharedBridge.enqueueAction(action)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct BoostSavingsGoalWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Boost Savings Goal"
    static var description = IntentDescription("Add CA$25 toward your savings goal directly from your widget.")

    @Parameter(title: "Goal ID")
    var goalIdString: String

    @Parameter(title: "Goal Name")
    var goalName: String

    @Parameter(title: "Amount", default: 25.0)
    var amount: Double

    init() {
        self.goalIdString = ""
        self.goalName = ""
        self.amount = 25.0
    }

    init(goalId: UUID, goalName: String, amount: Double = 25.0) {
        self.goalIdString = goalId.uuidString
        self.goalName = goalName
        self.amount = amount
    }

    func perform() async throws -> some IntentResult {
        guard let uuid = UUID(uuidString: goalIdString) else { return .result() }
        let action = WidgetPendingAction(
            kind: .boostSavingsGoal,
            title: goalName,
            amount: amount,
            targetEntityId: uuid
        )
        BudgetSharedBridge.enqueueAction(action)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct TogglePrivacyModeControlIntent: SetValueIntent {
    static var title: LocalizedStringResource = "Toggle BUDget Privacy Mode"
    static var description = IntentDescription("Hide or reveal financial amounts on BUDget & Buddy H² widgets.")

    @Parameter(title: "Privacy Mode Enabled")
    var value: Bool

    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.setPrivacyModeEnabled(value)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct OpenAddTransactionControlIntent: AppIntent {
    static var title: LocalizedStringResource = "Open BUDget Add Transaction"
    static var description = IntentDescription("Launches BUDget directly to log a new transaction.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        let shared = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        shared.set("add", forKey: "h2_widget_requested_route")
        return .result()
    }
}

struct IncrementTasbihWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Count Dhikr (+1)"
    static var description = IntentDescription("Increments your daily Tasbih counter directly from the widget.")

    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.incrementWidgetTasbih()
        WidgetCenter.shared.reloadTimelines(ofKind: "TasbeehQuickWidget")
        return .result()
    }
}
