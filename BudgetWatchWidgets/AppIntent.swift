import AppIntents
import WidgetKit

struct ToggleWatchPrivacyModeIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle BUDget Watch Privacy Mode"
    static var description = IntentDescription("Hide or reveal balances across BUDget Apple Watch complications.")

    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.enqueueAction(WidgetPendingAction(kind: .togglePrivacyMode))
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct WatchQuickLogPresetIntent: AppIntent {
    static var title: LocalizedStringResource = "Quick Log Preset Expense"
    static var description = IntentDescription("Log your top preset expense straight from Apple Watch Smart Stack.")

    func perform() async throws -> some IntentResult {
        guard BudgetSharedBridge.hasPersistedSnapshot() else { return .result() }
        let snap = BudgetSharedBridge.loadSnapshot()
        let entry = snap.quickEntries?.first ?? WidgetQuickEntry(title: "Coffee", amount: 5, categoryName: "Food & Groceries", icon: "cup.and.saucer.fill")
        let action = WidgetPendingAction(
            kind: .logTransaction,
            title: entry.title,
            amount: entry.amount,
            isIncome: false,
            categoryNameHint: entry.categoryName,
            paymentMethod: "Apple Pay"
        )
        BudgetSharedBridge.enqueueAction(action)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct WatchIncrementTasbihIntent: AppIntent {
    static var title: LocalizedStringResource = "Count Dhikr (+1)"
    static var description = IntentDescription("Increment your Tasbih counter straight from your Apple Watch.")

    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.incrementWidgetTasbih()
        WidgetCenter.shared.reloadTimelines(ofKind: "WatchTasbihWidget")
        return .result()
    }
}

struct WatchStart5MinTimerIntent: AppIntent {
    static var title: LocalizedStringResource = "Start 5m Timer"
    static var description = IntentDescription("Start a 5-minute countdown timer from the Watch complication.")

    func perform() async throws -> some IntentResult {
        ClockSharedBridge.startTimerFromWidget(label: "Watch 5m", seconds: 300)
        BudgetSharedBridge.enqueueAction(WidgetPendingAction(kind: .startQuickTimer, title: "Watch 5m", amount: 300))
        WidgetCenter.shared.reloadTimelines(ofKind: "WatchClockWidget")
        return .result()
    }
}

struct WatchCycleCityIntent: AppIntent {
    static var title: LocalizedStringResource = "Cycle World Clock City"
    static var description = IntentDescription("Switch to the next featured world clock city on Apple Watch.")

    func perform() async throws -> some IntentResult {
        BudgetSharedBridge.enqueueAction(WidgetPendingAction(kind: .cycleClockCity))
        WidgetCenter.shared.reloadTimelines(ofKind: "WatchClockWidget")
        return .result()
    }
}

// MARK: - Configurable Watch Clock Intent & City Entity

struct WatchClockCityEntity: AppEntity, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let identifier: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "World Clock City"
    static var defaultQuery = WatchClockCityQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: id == "__featured__" ? "Follows app featured city" : "\(identifier.replacingOccurrences(of: "_", with: " "))",
            image: .init(systemName: id == "__featured__" ? "clock.badge.checkmark.fill" : "globe")
        )
    }
}

struct WatchClockCityQuery: EntityStringQuery {
    private func allOptions() -> [WatchClockCityEntity] {
        let featured = WatchClockCityEntity(
            id: "__featured__",
            name: "App Featured City",
            identifier: TimeZone.current.identifier
        )
        let cities = BudgetSharedBridge.curatedClockCities().map { city in
            WatchClockCityEntity(
                id: "\(city.name)|\(city.identifier)",
                name: city.name,
                identifier: city.identifier
            )
        }
        return [featured] + cities
    }

    func entities(for identifiers: [String]) async throws -> [WatchClockCityEntity] {
        let options = allOptions()
        return identifiers.compactMap { id in options.first(where: { $0.id == id }) }
    }

    func entities(matching string: String) async throws -> [WatchClockCityEntity] {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let options = allOptions()
        guard !trimmed.isEmpty else { return options }
        return options.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed) ||
            $0.identifier.localizedCaseInsensitiveContains(trimmed)
        }
    }

    func suggestedEntities() async throws -> [WatchClockCityEntity] {
        allOptions()
    }

    func defaultResult() async -> WatchClockCityEntity? {
        allOptions().first
    }
}

struct WatchClockWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Watch Clock Settings"
    static var description = IntentDescription("Choose which world city clock this Watch complication tracks.")

    @Parameter(title: "City")
    var city: WatchClockCityEntity?

    init() {}

    init(city: WatchClockCityEntity?) {
        self.city = city
    }
}

// MARK: - Configurable Watch Weather Intent & Location Entity

enum WatchTempUnitChoice: String, AppEnum, Sendable {
    case system = "system"
    case celsius = "celsius"
    case fahrenheit = "fahrenheit"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Temperature Unit"
    static var caseDisplayRepresentations: [WatchTempUnitChoice: DisplayRepresentation] = [
        .system: "Follow App Setting",
        .celsius: "Celsius (°C)",
        .fahrenheit: "Fahrenheit (°F)"
    ]
}

struct WatchWeatherLocationEntity: AppEntity, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let subtitle: String
    let latitude: Double
    let longitude: Double
    let timeZoneIdentifier: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Weather Location"
    static var defaultQuery = WatchWeatherLocationQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: subtitle.isEmpty ? nil : "\(subtitle)",
            image: .init(systemName: id == "__current__" ? "location.fill" : "mappin.and.ellipse")
        )
    }
}

struct WatchWeatherLocationQuery: EntityStringQuery {
    private func allOptions() -> [WatchWeatherLocationEntity] {
        let current = BudgetSharedBridge.currentWidgetWeatherPlace()
        let currentEntity = WatchWeatherLocationEntity(
            id: "__current__",
            name: current.map { "App Location (\($0.displayName))" } ?? "App Location",
            subtitle: current?.subtitle ?? "Follows active city in BUDget Weather",
            latitude: current?.latitude ?? 43.6532,
            longitude: current?.longitude ?? -79.3832,
            timeZoneIdentifier: current?.resolvedTimeZoneIdentifier ?? TimeZone.current.identifier
        )
        let saved = BudgetSharedBridge.savedWeatherPlaces().map { place in
            WatchWeatherLocationEntity(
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

    func entities(for identifiers: [String]) async throws -> [WatchWeatherLocationEntity] {
        let options = allOptions()
        return identifiers.compactMap { id in options.first(where: { $0.id == id }) }
    }

    func entities(matching string: String) async throws -> [WatchWeatherLocationEntity] {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let options = allOptions()
        guard !trimmed.isEmpty else { return options }
        return options.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed) ||
            $0.subtitle.localizedCaseInsensitiveContains(trimmed)
        }
    }

    func suggestedEntities() async throws -> [WatchWeatherLocationEntity] {
        allOptions()
    }

    func defaultResult() async -> WatchWeatherLocationEntity? {
        allOptions().first
    }
}

struct WatchWeatherWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Watch Weather Settings"
    static var description = IntentDescription("Pick a city and optionally override °C or °F on Apple Watch.")

    @Parameter(title: "Location")
    var location: WatchWeatherLocationEntity?

    @Parameter(title: "Temperature Unit", default: .system)
    var tempUnit: WatchTempUnitChoice

    init() {
        self.tempUnit = .system
    }

    init(location: WatchWeatherLocationEntity?, tempUnit: WatchTempUnitChoice = .system) {
        self.location = location
        self.tempUnit = tempUnit
    }
}

// MARK: - Configurable Watch Cash & Accounts Intent

enum WatchWalletFocus: String, AppEnum, Sendable {
    case totalCash = "totalCash"
    case kohoSpendable = "kohoSpendable"
    case totalDebt = "totalDebt"
    case netWorth = "netWorth"
    case specificAccount = "specificAccount"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Display Focus"
    static var caseDisplayRepresentations: [WatchWalletFocus: DisplayRepresentation] = [
        .totalCash: "Total Cash Balance",
        .kohoSpendable: "KOHO Spendable & Cover",
        .totalDebt: "Total Debt",
        .netWorth: "Net Worth (Cash − Debt)",
        .specificAccount: "Specific Account / Card"
    ]
}

struct WatchWalletAccountEntity: AppEntity, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let isCredit: Bool
    let last4: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Account or Card"
    static var defaultQuery = WatchWalletAccountQuery()

    var displayRepresentation: DisplayRepresentation {
        let suffix = last4.isEmpty ? "" : " •••• \(last4)"
        return DisplayRepresentation(
            title: "\(name)\(suffix)",
            subtitle: isCredit ? "Credit Card" : "Cash / Debit Account",
            image: .init(systemName: isCredit ? "creditcard.fill" : "banknote.fill")
        )
    }
}

struct WatchWalletAccountQuery: EntityQuery {
    private func options() -> [WatchWalletAccountEntity] {
        let saved = BudgetSharedBridge.loadSnapshot()
        let summaries = (saved.accountSummaries?.isEmpty == false ? saved.accountSummaries : WidgetBudgetSnapshot.placeholder.accountSummaries) ?? []
        return summaries.map { acct in
            WatchWalletAccountEntity(
                id: acct.id.uuidString,
                name: acct.name,
                isCredit: acct.isCredit,
                last4: acct.last4
            )
        }
    }

    func entities(for identifiers: [String]) async throws -> [WatchWalletAccountEntity] {
        let opts = options()
        return identifiers.compactMap { id in opts.first(where: { $0.id == id }) }
    }

    func suggestedEntities() async throws -> [WatchWalletAccountEntity] {
        options()
    }

    func defaultResult() async -> WatchWalletAccountEntity? {
        nil
    }
}

struct WatchCashWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Accounts & Cash Settings"
    static var description = IntentDescription("Choose Total Cash, KOHO Spendable, Debt, Net Worth, or a specific card/account.")

    @Parameter(title: "Show Balance", default: .totalCash)
    var focus: WatchWalletFocus

    @Parameter(title: "Account / Card")
    var account: WatchWalletAccountEntity?

    @Parameter(title: "Hide Dollar Amounts", default: false)
    var hideAmounts: Bool

    init() {
        self.focus = .totalCash
        self.hideAmounts = false
    }

    init(focus: WatchWalletFocus, account: WatchWalletAccountEntity? = nil, hideAmounts: Bool = false) {
        self.focus = focus
        self.account = account
        self.hideAmounts = hideAmounts
    }
}

// MARK: - Watch FX & Card Perks Config Intents

enum WatchFXCurrencyChoice: String, AppEnum, Sendable {
    case cad = "CAD"
    case usd = "USD"
    case eur = "EUR"
    case gbp = "GBP"
    case omr = "OMR"
    case sar = "SAR"
    case aed = "AED"
    case jpy = "JPY"
    case aud = "AUD"
    case chf = "CHF"
    case kwd = "KWD"
    case qar = "QAR"
    case bhd = "BHD"
    case inr = "INR"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Currency"
    static var caseDisplayRepresentations: [WatchFXCurrencyChoice: DisplayRepresentation] = [
        .cad: "CAD",
        .usd: "USD",
        .eur: "EUR",
        .gbp: "GBP",
        .omr: "OMR",
        .sar: "SAR",
        .aed: "AED",
        .jpy: "JPY",
        .aud: "AUD",
        .chf: "CHF",
        .kwd: "KWD",
        .qar: "QAR",
        .bhd: "BHD",
        .inr: "INR"
    ]
}

struct WatchFXWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Watch Live FX Settings"
    static var description = IntentDescription("Choose your base and target currency pair on Apple Watch.")

    @Parameter(title: "From", default: .cad)
    var baseCurrency: WatchFXCurrencyChoice

    @Parameter(title: "To", default: .usd)
    var targetCurrency: WatchFXCurrencyChoice

    init() {
        self.baseCurrency = .cad
        self.targetCurrency = .usd
    }

    init(baseCurrency: WatchFXCurrencyChoice = .cad, targetCurrency: WatchFXCurrencyChoice = .usd) {
        self.baseCurrency = baseCurrency
        self.targetCurrency = targetCurrency
    }
}

enum WatchPerkCategoryChoice: String, AppEnum, Sendable {
    case groceries = "Groceries"
    case dining = "Dining"
    case gas = "Gas"
    case travel = "Travel"
    case everyday = "Everyday"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Spend Category"
    static var caseDisplayRepresentations: [WatchPerkCategoryChoice: DisplayRepresentation] = [
        .groceries: "Groceries",
        .dining: "Dining",
        .gas: "Gas & EV",
        .travel: "Travel",
        .everyday: "Everyday"
    ]
}

struct WatchCardPerksConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Best Card Category"
    static var description = IntentDescription("Pick a spend category to see your highest-rewards card on Apple Watch.")

    @Parameter(title: "Category", default: .everyday)
    var category: WatchPerkCategoryChoice

    init() {
        self.category = .everyday
    }

    init(category: WatchPerkCategoryChoice) {
        self.category = category
    }
}

