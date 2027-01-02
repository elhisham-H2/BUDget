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

struct TogglePrivacyModeButtonIntent: AppIntent {
    static var title: LocalizedStringResource = "Hide or Show Balances"
    static var description = IntentDescription("Toggle privacy masking across all BUDget Home Screen widgets.")

    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.enqueueAction(WidgetPendingAction(kind: .togglePrivacyMode))
        WidgetCenter.shared.reloadAllTimelines()
        #if os(iOS) || os(visionOS)
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
        return .result()
    }
}

struct ToggleVPNShieldWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle VPN Shield"
    static var description = IntentDescription("Toggle BUDget Encrypted DNS & VPN Shield status right from your Home Screen.")

    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.enqueueAction(WidgetPendingAction(kind: .toggleVPNShield))
        WidgetCenter.shared.reloadTimelines(ofKind: "SecurityVPNWidget")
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

struct CompletePlannerTaskWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Complete Reminder Task"
    static var description = IntentDescription("Mark a scheduled reminder done straight from your widget.")

    @Parameter(title: "Task ID")
    var taskIdString: String

    @Parameter(title: "Task Title")
    var taskTitle: String

    init() {
        self.taskIdString = ""
        self.taskTitle = ""
    }

    init(taskId: UUID, taskTitle: String) {
        self.taskIdString = taskId.uuidString
        self.taskTitle = taskTitle
    }

    func perform() async throws -> some IntentResult {
        guard let uuid = UUID(uuidString: taskIdString) else { return .result() }
        BudgetSharedBridge.enqueueAction(WidgetPendingAction(kind: .completePlannerTask, title: taskTitle, targetEntityId: uuid))
        WidgetCenter.shared.reloadTimelines(ofKind: "PlannerNotesWidget")
        return .result()
    }
}

struct StartQuickTimerWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Quick Countdown Timer"
    static var description = IntentDescription("Launch a 5m, 15m, or 25m countdown timer from the Clock widget.")

    @Parameter(title: "Label")
    var label: String

    @Parameter(title: "Duration Seconds", default: 300)
    var seconds: Double

    init() {
        self.label = "Focus"
        self.seconds = 300
    }

    init(label: String, seconds: Double) {
        self.label = label
        self.seconds = seconds
    }

    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.enqueueAction(WidgetPendingAction(kind: .startQuickTimer, title: label, amount: seconds))
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct CycleClockCityWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Next World Clock City"
    static var description = IntentDescription("Cycle the featured world clock city on your Clock widget.")

    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.enqueueAction(WidgetPendingAction(kind: .cycleClockCity))
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: - Configurable Weather Widget Intent & Location Entity

enum WidgetTempUnitChoice: String, AppEnum, Sendable {
    case system = "system"
    case celsius = "celsius"
    case fahrenheit = "fahrenheit"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Temperature Unit"
    static var caseDisplayRepresentations: [WidgetTempUnitChoice: DisplayRepresentation] = [
        .system: "Follow App Setting",
        .celsius: "Celsius (°C)",
        .fahrenheit: "Fahrenheit (°F)"
    ]
}

struct WidgetWeatherLocationEntity: AppEntity, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let subtitle: String
    let latitude: Double
    let longitude: Double
    let timeZoneIdentifier: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Weather Location"
    static var defaultQuery = WidgetWeatherLocationQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: subtitle.isEmpty ? nil : "\(subtitle)",
            image: .init(systemName: id == "__current__" ? "location.fill" : "mappin.and.ellipse")
        )
    }
}

struct WidgetWeatherLocationQuery: EntityStringQuery {
    private func allOptions() -> [WidgetWeatherLocationEntity] {
        let current = BudgetSharedBridge.currentWidgetWeatherPlace()
        let currentEntity = WidgetWeatherLocationEntity(
            id: "__current__",
            name: current.map { "App Location (\($0.displayName))" } ?? "App Location",
            subtitle: current?.subtitle ?? "Follows active city in BUDget Weather",
            latitude: current?.latitude ?? 43.6532,
            longitude: current?.longitude ?? -79.3832,
            timeZoneIdentifier: current?.resolvedTimeZoneIdentifier ?? TimeZone.current.identifier
        )
        let saved = BudgetSharedBridge.savedWeatherPlaces().map { place in
            WidgetWeatherLocationEntity(
                id: place.id,
                name: place.displayName,
                subtitle: place.subtitle,
                latitude: place.latitude,
                longitude: place.longitude,
                timeZoneIdentifier: place.resolvedTimeZoneIdentifier
            )
        }
        return [currentEntity] + saved
    }

    func entities(for identifiers: [String]) async throws -> [WidgetWeatherLocationEntity] {
        let options = allOptions()
        return identifiers.compactMap { id in options.first(where: { $0.id == id }) }
    }

    func entities(matching string: String) async throws -> [WidgetWeatherLocationEntity] {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let options = allOptions()
        guard !trimmed.isEmpty else { return options }
        return options.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed) ||
            $0.subtitle.localizedCaseInsensitiveContains(trimmed)
        }
    }

    func suggestedEntities() async throws -> [WidgetWeatherLocationEntity] {
        allOptions()
    }

    func defaultResult() async -> WidgetWeatherLocationEntity? {
        allOptions().first
    }
}

enum WeatherWidgetLayoutChoice: String, AppEnum, Sendable {
    case studioDefault = "studioDefault"
    case appleDetailed = "appleDetailed"
    case buddyAtmosphere = "buddyAtmosphere"
    case minimalAir = "minimalAir"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Weather Layout"
    static var caseDisplayRepresentations: [WeatherWidgetLayoutChoice: DisplayRepresentation] = [
        .studioDefault: "Follow Widget Studio",
        .appleDetailed: "Apple Detailed (Humidity & Wind)",
        .buddyAtmosphere: "Buddy Sky Atmosphere",
        .minimalAir: "Clean Minimal"
    ]
}

struct WeatherWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Weather Widget Settings"
    static var description = IntentDescription("Pick which city this Weather widget tracks, choose Apple Detailed or Buddy layout, and override °C or °F.")

    @Parameter(title: "Location")
    var location: WidgetWeatherLocationEntity?

    @Parameter(title: "Temperature Unit", default: .system)
    var tempUnit: WidgetTempUnitChoice

    @Parameter(title: "Layout Style", default: .studioDefault)
    var layout: WeatherWidgetLayoutChoice
}

enum BodyWidgetStyleChoice: String, AppEnum, Sendable {
    case studioDefault = "studioDefault"
    case numbersFirst = "numbersFirst"
    case ringsAndNumbers = "ringsAndNumbers"
    case buddyVines = "buddyVines"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Activity Mode"
    static var caseDisplayRepresentations: [BodyWidgetStyleChoice: DisplayRepresentation] = [
        .studioDefault: "Follow Widget Studio",
        .numbersFirst: "Clear Numbers Dashboard",
        .ringsAndNumbers: "Rings + Numbers",
        .buddyVines: "Buddy's Vines"
    ]
}

struct BodyWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Activity Widget Settings"
    static var description = IntentDescription("Switch between bold Numbers, Rings + Numbers, or Buddy's Vines and toggle Water intake.")

    @Parameter(title: "Display Mode", default: .studioDefault)
    var style: BodyWidgetStyleChoice

    @Parameter(title: "Show Water Intake", default: true)
    var showWater: Bool
}

enum PlannerWidgetLayoutChoice: String, AppEnum, Sendable {
    case studioDefault = "studioDefault"
    case appleMonthAndAgenda = "appleMonthAndAgenda"
    case todayTimeline = "todayTimeline"
    case compactList = "compactList"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Calendar Layout"
    static var caseDisplayRepresentations: [PlannerWidgetLayoutChoice: DisplayRepresentation] = [
        .studioDefault: "Follow Widget Studio",
        .appleMonthAndAgenda: "Calendar Grid + Agenda",
        .todayTimeline: "Today Focus",
        .compactList: "Reminders + Note"
    ]
}

struct PlannerWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Calendar & Planner Settings"
    static var description = IntentDescription("Show an Apple-style calendar grid with interactive reminders or focus on tasks and pinned notes.")

    @Parameter(title: "Layout Style", default: .studioDefault)
    var layout: PlannerWidgetLayoutChoice

    @Parameter(title: "Show Pinned Note", default: true)
    var showPinnedNote: Bool
}

// MARK: - Configurable Clock Widget Intent & City Entity

struct WidgetClockCityEntity: AppEntity, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let identifier: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "World Clock City"
    static var defaultQuery = WidgetClockCityQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: id == "__featured__" ? "Follows app featured city" : "\(identifier.replacingOccurrences(of: "_", with: " "))",
            image: .init(systemName: id == "__featured__" ? "clock.badge.checkmark.fill" : "globe")
        )
    }
}

struct WidgetClockCityQuery: EntityStringQuery {
    private func allOptions() -> [WidgetClockCityEntity] {
        let featured = WidgetClockCityEntity(
            id: "__featured__",
            name: "App Featured City",
            identifier: TimeZone.current.identifier
        )
        let cities = BudgetSharedBridge.curatedClockCities().map { city in
            WidgetClockCityEntity(
                id: "\(city.name)|\(city.identifier)",
                name: city.name,
                identifier: city.identifier
            )
        }
        return [featured] + cities
    }

    func entities(for identifiers: [String]) async throws -> [WidgetClockCityEntity] {
        let options = allOptions()
        return identifiers.compactMap { id in options.first(where: { $0.id == id }) }
    }

    func entities(matching string: String) async throws -> [WidgetClockCityEntity] {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let options = allOptions()
        guard !trimmed.isEmpty else { return options }
        return options.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed) ||
            $0.identifier.localizedCaseInsensitiveContains(trimmed)
        }
    }

    func suggestedEntities() async throws -> [WidgetClockCityEntity] {
        allOptions()
    }

    func defaultResult() async -> WidgetClockCityEntity? {
        allOptions().first
    }
}

enum ClockWidgetStyleChoice: String, AppEnum, Sendable {
    case studioDefault = "studioDefault"
    case appleDialAndCities = "appleDialAndCities"
    case boldDigital = "boldDigital"
    case standByDesk = "standByDesk"
    case dualWorld = "dualWorld"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Clock Mode"
    static var caseDisplayRepresentations: [ClockWidgetStyleChoice: DisplayRepresentation] = [
        .studioDefault: "Follow Widget Studio",
        .appleDialAndCities: "Apple Dial & Cities",
        .boldDigital: "Bold Digital",
        .standByDesk: "StandBy Desk",
        .dualWorld: "World Grid"
    ]
}

struct ClockProWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Clock Widget Settings"
    static var description = IntentDescription("Choose the clock layout mode, featured world clock city, analog dial, and live timer/alarm strip.")

    @Parameter(title: "Layout Mode", default: .studioDefault)
    var clockStyle: ClockWidgetStyleChoice

    @Parameter(title: "City")
    var city: WidgetClockCityEntity?

    @Parameter(title: "Show Analog Dial", default: true)
    var showDial: Bool

    @Parameter(title: "Show Timer & Alarm", default: true)
    var showTimerAndAlarm: Bool
}

enum WidgetClockDialTheme: String, AppEnum, Sendable {
    case appTheme = "appTheme"
    case obsidianMinimal = "obsidianMinimal"
    case romanLuxe = "romanLuxe"
    case solarNeon = "solarNeon"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Dial Theme"
    static var caseDisplayRepresentations: [WidgetClockDialTheme: DisplayRepresentation] = [
        .appTheme: "Active BUDget Theme",
        .obsidianMinimal: "Obsidian Minimal",
        .romanLuxe: "Roman Bronze Luxe",
        .solarNeon: "Neon Chronograph"
    ]
}

struct ObsidianAnalogClockConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Analog Clock Settings"
    static var description = IntentDescription("Customize your themed analog clock face, city time zone, and digital readout.")

    @Parameter(title: "City")
    var city: WidgetClockCityEntity?

    @Parameter(title: "Dial Style", default: .appTheme)
    var dialTheme: WidgetClockDialTheme

    @Parameter(title: "Show Digital Time", default: true)
    var showDigital: Bool
}

struct DualWorldClockConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "World Clock Grid Settings"
    static var description = IntentDescription("Display your local clock side-by-side with your saved world clock cities.")

    @Parameter(title: "Show GMT Offset", default: true)
    var showOffset: Bool
}

struct TypographyDigitalClockConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Editorial Digital Clock Settings"
    static var description = IntentDescription("Bold themed digital clock with Buddy & Bud coin cameo and quick status pill.")

    @Parameter(title: "City")
    var city: WidgetClockCityEntity?

    @Parameter(title: "Show Buddy & Bud", default: true)
    var showMascots: Bool
}

struct FocusStandByClockConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Focus & StandBy Clock Settings"
    static var description = IntentDescription("Obsidian desk clock with next alarm, countdown timer, and 1-tap focus presets.")

    @Parameter(title: "Show Focus Buttons", default: true)
    var showPresets: Bool
}

// MARK: - Configurable Wallet / Cash / Debt / Card Intents

enum WidgetWalletFocus: String, AppEnum, Sendable {
    case kohoSpendable = "kohoSpendable"
    case totalCash = "totalCash"
    case totalDebt = "totalDebt"
    case netWorth = "netWorth"
    case specificAccount = "specificAccount"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Display Focus"
    static var caseDisplayRepresentations: [WidgetWalletFocus: DisplayRepresentation] = [
        .kohoSpendable: "KOHO Spendable & Cover",
        .totalCash: "Total Cash Balance",
        .totalDebt: "Total Debt",
        .netWorth: "Net Worth (Cash − Debt)",
        .specificAccount: "Specific Account / Card"
    ]
}

struct WidgetWalletAccountEntity: AppEntity, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let isCredit: Bool
    let last4: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Account or Card"
    static var defaultQuery = WidgetWalletAccountQuery()

    var displayRepresentation: DisplayRepresentation {
        let suffix = last4.isEmpty ? "" : " •••• \(last4)"
        return DisplayRepresentation(
            title: "\(name)\(suffix)",
            subtitle: isCredit ? "Credit Card" : "Cash / Debit Account",
            image: .init(systemName: isCredit ? "creditcard.fill" : "banknote.fill")
        )
    }
}

struct WidgetWalletAccountQuery: EntityQuery {
    private func options() -> [WidgetWalletAccountEntity] {
        let saved = BudgetSharedBridge.loadSnapshot()
        let summaries = (saved.accountSummaries?.isEmpty == false ? saved.accountSummaries : WidgetBudgetSnapshot.placeholder.accountSummaries) ?? []
        return summaries.map { acct in
            WidgetWalletAccountEntity(
                id: acct.id.uuidString,
                name: acct.name,
                isCredit: acct.isCredit,
                last4: acct.last4
            )
        }
    }

    func entities(for identifiers: [String]) async throws -> [WidgetWalletAccountEntity] {
        let opts = options()
        return identifiers.compactMap { id in opts.first(where: { $0.id == id }) }
    }

    func suggestedEntities() async throws -> [WidgetWalletAccountEntity] {
        options()
    }

    func defaultResult() async -> WidgetWalletAccountEntity? {
        nil
    }
}

struct WalletCoverWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Wallet & Card Settings"
    static var description = IntentDescription("Choose whether to display KOHO Spendable, Total Cash, Debt, Net Worth, or a specific card/account.")

    @Parameter(title: "Show Balance", default: .kohoSpendable)
    var focus: WidgetWalletFocus

    @Parameter(title: "Account / Card")
    var account: WidgetWalletAccountEntity?

    @Parameter(title: "Hide Dollar Amounts", default: false)
    var hideAmounts: Bool
}

// MARK: - Configurable Card Perks, FX Converter & Super Controls

enum WidgetPerkCategoryChoice: String, AppEnum, Sendable {
    case groceries = "Groceries"
    case dining = "Dining"
    case gas = "Gas"
    case travel = "Travel"
    case everyday = "Everyday"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Spend Category"
    static var caseDisplayRepresentations: [WidgetPerkCategoryChoice: DisplayRepresentation] = [
        .groceries: "Groceries",
        .dining: "Dining",
        .gas: "Gas & EV",
        .travel: "Travel",
        .everyday: "Everyday"
    ]
}

struct CardPerksWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Best Card Widget Settings"
    static var description = IntentDescription("Choose which purchase category to highlight or show your best overall pick.")

    @Parameter(title: "Category", default: .groceries)
    var category: WidgetPerkCategoryChoice
}

enum WidgetFXCurrencyChoice: String, AppEnum, Sendable {
    case CAD, USD, EUR, GBP, OMR, SAR, AED, JPY, AUD, CHF, KWD, QAR, BHD, INR

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Target Currency"
    static var caseDisplayRepresentations: [WidgetFXCurrencyChoice: DisplayRepresentation] = [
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

struct FXConverterWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Live FX Pair Settings"
    static var description = IntentDescription("Pick your base and target currencies for live conversion on the Home Screen.")

    @Parameter(title: "From Currency", default: .CAD)
    var baseCurrency: WidgetFXCurrencyChoice

    @Parameter(title: "To Currency", default: .USD)
    var targetCurrency: WidgetFXCurrencyChoice
}

struct ToggleVPNShieldControlIntent: SetValueIntent {
    static var title: LocalizedStringResource = "Toggle BUDget VPN & DNS Shield"
    static var description = IntentDescription("Switch BUDget Encrypted DNS & VPN Shield on or off from Control Center.")

    @Parameter(title: "VPN Shield Active")
    var value: Bool

    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.setVPNShieldActive(value)
        WidgetCenter.shared.reloadTimelines(ofKind: "SecurityVPNWidget")
        #if os(iOS) || os(visionOS)
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
        return .result()
    }
}

struct OpenBUDgetToolControlIntent: AppIntent {
    static var title: LocalizedStringResource = "Open BUDget Super Tool"
    static var description = IntentDescription("Launch BUDget directly into Clock, Calculator, Notes, Password Vault or another tool.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Tool Slug", default: "clock")
    var toolSlug: String

    init() {
        self.toolSlug = "clock"
    }

    init(toolSlug: String) {
        self.toolSlug = toolSlug
    }

    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.requestAppRoute("tool:\(toolSlug)")
        return .result()
    }
}

struct OpenBUDgetRouteControlIntent: AppIntent {
    static var title: LocalizedStringResource = "Open BUDget Feature"
    static var description = IntentDescription("Jump straight into Checkout HUD, Spotlight Search, or BUDget Wrapped.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Route Slug", default: "checkout")
    var routeSlug: String

    init() {
        self.routeSlug = "checkout"
    }

    init(routeSlug: String) {
        self.routeSlug = routeSlug
    }

    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.requestAppRoute(routeSlug)
        return .result()
    }
}


struct MoneyDebtWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Money & Accounts Settings"
    static var description = IntentDescription("Choose whether to highlight Total Cash, Debt, Net Worth, or a specific bank account/card.")

    @Parameter(title: "Show Balance", default: .totalCash)
    var focus: WidgetWalletFocus

    @Parameter(title: "Account / Card")
    var account: WidgetWalletAccountEntity?

    @Parameter(title: "Hide Dollar Amounts", default: false)
    var hideAmounts: Bool
}
