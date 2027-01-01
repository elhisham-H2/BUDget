import Foundation
import SwiftUI
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

nonisolated enum BudgetSharedConstants {
    static let appGroupID = "group.ca.sheridancollege.BudgetApp"
    static let snapshotKey = "h2_widget_snapshot_v1"
    static let pendingActionsKey = "h2_widget_pending_actions_v1"
    static let privacyModeKey = "h2_privacy_mode_v1"
    static let liveActivityEnabledKey = "h2_live_activity_enabled_v1"
    static let localeIdentifierKey = "h2_active_locale_identifier_v1"
    static let currencyCodeKey = "h2_active_currency_code_v1"
    static let accentKey = "h2_accent_hex_v1"
    static let accentGlowKey = "h2_accent_glow_hex_v1"
    static let budCoinStyleKey = "h2_bud_coin_style_v1"
    static let buddyOutfitKey = "h2_active_outfit_raw_v1"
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
    static let savedWeatherPlacesKey = "h2_saved_weather_places_v1"
    /// Daily prayer log summary shared only when Islamic prayer times are enabled.
    static let prayerProgressKey = "h2_widget_prayer_progress_v1"
    /// Security shield, password vault health, and quick Tasbih state for widgets.
    static let vpnShieldActiveKey = "h2_widget_vpn_shield_active_v1"
    static let vaultSummaryKey = "h2_widget_vault_summary_v1"
    static let tasbihStateKey = "h2_widget_tasbih_state_v1"
    /// Unified in-app Widget Studio configuration & cached live weather snapshot.
    static let widgetStudioConfigKey = "h2_widget_studio_config_v1"
    static let cachedWeatherKey = "h2_widget_cached_weather_v1"
}

// MARK: - Unified In-App Widget Studio & Cross-Device Telemetry

nonisolated struct WidgetStudioConfig: Codable, Hashable, Sendable {
    enum SurfaceTheme: String, Codable, CaseIterable, Identifiable, Sendable {
        case followApp = "Follow App"
        case obsidianGlass = "Obsidian Glass"
        case appleCleanLight = "Apple Clean Light"
        case pureOLED = "Pure OLED Black"
        case auroraGlow = "Aurora Gradient"
        case royalVelvet = "Royal Velvet"
        case warmPaper = "Warm Editorial"

        var id: String { rawValue }
    }

    enum ActivityStyle: String, Codable, CaseIterable, Identifiable, Sendable {
        case numbersFirst = "Numbers"
        case ringsAndNumbers = "Rings & Numbers"
        case buddyVines = "Buddy Vines"

        var id: String { rawValue }
    }

    enum WeatherStyle: String, Codable, CaseIterable, Identifiable, Sendable {
        case appleDetailed = "Apple Detailed"
        case buddyAtmosphere = "Buddy Sky"
        case minimalAir = "Clean Minimal"

        var id: String { rawValue }
    }

    enum CalendarStyle: String, Codable, CaseIterable, Identifiable, Sendable {
        case appleMonthAndAgenda = "Calendar & Agenda"
        case todayTimeline = "Today Focus"
        case compactList = "Reminders + Note"

        var id: String { rawValue }
    }

    enum ClockStyle: String, Codable, CaseIterable, Identifiable, Sendable {
        case appleDialAndCities = "Apple Dial & Cities"
        case boldDigital = "Bold Digital"
        case standByDesk = "StandBy Desk"
        case dualWorld = "World Grid"

        var id: String { rawValue }
    }

    var surfaceTheme: SurfaceTheme = .followApp
    var activityStyle: ActivityStyle = .ringsAndNumbers
    var weatherStyle: WeatherStyle = .appleDetailed
    var calendarStyle: CalendarStyle = .appleMonthAndAgenda
    var clockStyle: ClockStyle = .appleDialAndCities
    var showMascots: Bool = true
    var showBorderGlow: Bool = true
    var preferCompactCornerNumbers: Bool = true
    var updatedAt: Date = Date()

    static func load(defaultsOverride: UserDefaults? = nil) -> WidgetStudioConfig {
        let store = defaultsOverride ?? (UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard)
        guard let data = store.data(forKey: BudgetSharedConstants.widgetStudioConfigKey),
              let decoded = try? JSONDecoder().decode(WidgetStudioConfig.self, from: data) else {
            return WidgetStudioConfig()
        }
        return decoded
    }

    static func save(_ config: WidgetStudioConfig, defaultsOverride: UserDefaults? = nil) {
        let store = defaultsOverride ?? (UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard)
        var copy = config
        copy.updatedAt = Date()
        if let data = try? JSONEncoder().encode(copy) {
            store.set(data, forKey: BudgetSharedConstants.widgetStudioConfigKey)
        }
    }
}

nonisolated struct WidgetCachedWeatherPayload: Codable, Hashable, Sendable {
    struct HourPoint: Codable, Hashable, Sendable {
        var time: Date
        var temperature: Double
        var symbol: String
        var feels: Double?
        var windSpeedKmh: Double? = nil
        var humidityPercent: Double? = nil
    }

    var placeName: String
    var timeZoneID: String
    var latitude: Double
    var longitude: Double
    var hours: [HourPoint]
    var updatedAt: Date

    static func save(_ payload: WidgetCachedWeatherPayload, defaultsOverride: UserDefaults? = nil) {
        let store = defaultsOverride ?? (UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard)
        if let data = try? JSONEncoder().encode(payload) {
            store.set(data, forKey: BudgetSharedConstants.cachedWeatherKey)
        }
    }

    static func load(defaultsOverride: UserDefaults? = nil) -> WidgetCachedWeatherPayload? {
        let store = defaultsOverride ?? (UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard)
        guard let data = store.data(forKey: BudgetSharedConstants.cachedWeatherKey),
              let decoded = try? JSONDecoder().decode(WidgetCachedWeatherPayload.self, from: data) else {
            return nil
        }
        return decoded
    }
}

nonisolated struct WatchSyncedTelemetry: Codable, Hashable, Sendable {
    var bodyDictData: Data? = nil
    var prayerTimesData: Data? = nil
    var prayerProgressData: Data? = nil
    var holidaysData: Data? = nil
    var enabledFaiths: [String]? = nil
    var weatherPlaceCoords: [Double]? = nil
    var weatherPlaceName: String? = nil
    var weatherTimezoneID: String? = nil
    var savedWeatherPlaces: [WidgetWeatherPlaceSummary]? = nil
    var cachedWeather: WidgetCachedWeatherPayload? = nil
    var clockSnapshot: WidgetClockSnapshot? = nil
    var plannerSnapshot: WidgetPlannerSnapshot? = nil
    var noteSummary: WidgetNoteSummaryPayload? = nil
    var listsData: Data? = nil
    var classesData: Data? = nil
    var growth: Int? = nil
    var widgetStudio: WidgetStudioConfig? = nil

    static func captureFromAppGroup(defaultsOverride: UserDefaults? = nil) -> WatchSyncedTelemetry {
        let store = defaultsOverride ?? (UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard)

        func encodeJSON(_ object: Any?) -> Data? {
            guard let object, JSONSerialization.isValidJSONObject(object) else { return nil }
            return try? JSONSerialization.data(withJSONObject: object)
        }

        return WatchSyncedTelemetry(
            bodyDictData: encodeJSON(store.dictionary(forKey: "h2_widget_body_v1")),
            prayerTimesData: encodeJSON(store.array(forKey: BudgetSharedConstants.prayerTimesKey)),
            prayerProgressData: encodeJSON(store.dictionary(forKey: BudgetSharedConstants.prayerProgressKey)),
            holidaysData: encodeJSON(store.array(forKey: BudgetSharedConstants.holidaysKey)),
            enabledFaiths: store.stringArray(forKey: "h2_widget_faiths_v1"),
            weatherPlaceCoords: store.array(forKey: BudgetSharedConstants.widgetPlaceKey) as? [Double],
            weatherPlaceName: store.string(forKey: BudgetSharedConstants.widgetPlaceNameKey),
            weatherTimezoneID: store.string(forKey: BudgetSharedConstants.widgetPlaceTimezoneKey),
            savedWeatherPlaces: BudgetSharedBridge.savedWeatherPlaces(defaultsOverride: store),
            cachedWeather: WidgetCachedWeatherPayload.load(defaultsOverride: store),
            clockSnapshot: store.data(forKey: ClockSharedBridge.storageKey).flatMap { try? JSONDecoder().decode(WidgetClockSnapshot.self, from: $0) } ?? ClockSharedBridge.load(),
            plannerSnapshot: store.data(forKey: PlannerSharedBridge.storageKey).flatMap { try? JSONDecoder().decode(WidgetPlannerSnapshot.self, from: $0) } ?? PlannerSharedBridge.load(),
            noteSummary: store.data(forKey: NotesSharedBridge.storageKey).flatMap { try? JSONDecoder().decode(WidgetNoteSummaryPayload.self, from: $0) } ?? NotesSharedBridge.load(),
            listsData: encodeJSON(store.array(forKey: "h2_widget_lists_v1")),
            classesData: encodeJSON(store.dictionary(forKey: "h2_widget_classes_v1")),
            growth: store.object(forKey: "h2_widget_growth_v1") as? Int,
            widgetStudio: WidgetStudioConfig.load(defaultsOverride: store)
        )
    }

    func applyToAppGroup(defaultsOverride: UserDefaults? = nil) {
        let store = defaultsOverride ?? (UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard)

        func decodeDict(_ data: Data?) -> [String: Any]? {
            guard let data else { return nil }
            return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        }

        func decodeArray(_ data: Data?) -> [[String: Any]]? {
            guard let data else { return nil }
            return (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]]
        }

        if let body = decodeDict(bodyDictData) {
            store.set(body, forKey: "h2_widget_body_v1")
        }
        if let prayers = decodeArray(prayerTimesData) {
            store.set(prayers, forKey: BudgetSharedConstants.prayerTimesKey)
        }
        if let progress = decodeDict(prayerProgressData) {
            store.set(progress, forKey: BudgetSharedConstants.prayerProgressKey)
        }
        if let holidays = decodeArray(holidaysData) {
            store.set(holidays, forKey: BudgetSharedConstants.holidaysKey)
        }
        if let enabledFaiths {
            store.set(enabledFaiths, forKey: "h2_widget_faiths_v1")
        }
        if let weatherPlaceCoords, weatherPlaceCoords.count == 2 {
            store.set(weatherPlaceCoords, forKey: BudgetSharedConstants.widgetPlaceKey)
        }
        if let weatherPlaceName, !weatherPlaceName.isEmpty {
            store.set(weatherPlaceName, forKey: BudgetSharedConstants.widgetPlaceNameKey)
        }
        if let weatherTimezoneID, !weatherTimezoneID.isEmpty {
            store.set(weatherTimezoneID, forKey: BudgetSharedConstants.widgetPlaceTimezoneKey)
        }
        if let savedWeatherPlaces, !savedWeatherPlaces.isEmpty,
           let encoded = try? JSONEncoder().encode(savedWeatherPlaces) {
            store.set(encoded, forKey: BudgetSharedConstants.savedWeatherPlacesKey)
        }
        if let cachedWeather {
            WidgetCachedWeatherPayload.save(cachedWeather, defaultsOverride: store)
        }
        if let clockSnapshot, let encoded = try? JSONEncoder().encode(clockSnapshot) {
            store.set(encoded, forKey: ClockSharedBridge.storageKey)
        }
        if let plannerSnapshot, let encoded = try? JSONEncoder().encode(plannerSnapshot) {
            store.set(encoded, forKey: PlannerSharedBridge.storageKey)
        }
        if let noteSummary, let encoded = try? JSONEncoder().encode(noteSummary) {
            store.set(encoded, forKey: NotesSharedBridge.storageKey)
        }
        if let lists = decodeArray(listsData) {
            store.set(lists, forKey: "h2_widget_lists_v1")
        }
        if let classes = decodeDict(classesData) {
            store.set(classes, forKey: "h2_widget_classes_v1")
        }
        if let growth {
            store.set(growth, forKey: "h2_widget_growth_v1")
        }
        if let widgetStudio {
            WidgetStudioConfig.save(widgetStudio, defaultsOverride: store)
        }
    }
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

/// Summary of a connected debit/cash/credit account for the Money, Debt & Transactions widget.
nonisolated struct WidgetAccountBalanceSummary: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    var balance: Double
    var isCredit: Bool
    var colorHex: String
    var last4: String

    var color: Color {
        Color(hexString: colorHex) ?? (isCredit ? .orange : .green)
    }
}

/// Best card recommendation per category for Home Screen & Apple Watch Card Perks widgets.
nonisolated struct WidgetCardPerkSummary: Codable, Identifiable, Hashable, Sendable {
    var id: String { category }
    var category: String
    var cardName: String
    var last4: String
    var cashbackPercent: Double
    var rewardsPoints: Int
    var colorHex: String
    var endColorHex: String? = nil
    var finishStyleRaw: String? = nil
    var customEmoji: String? = nil
    var customIcon: String? = nil
    var accentTagText: String? = nil
    var textColorHex: String? = nil
    var reason: String? = nil

    enum CodingKeys: String, CodingKey {
        case category, cardName, last4, cashbackPercent, rewardsPoints, colorHex
        case endColorHex, finishStyleRaw, customEmoji, customIcon, accentTagText, textColorHex, reason
    }

    init(
        category: String,
        cardName: String,
        last4: String,
        cashbackPercent: Double,
        rewardsPoints: Int,
        colorHex: String,
        endColorHex: String? = nil,
        finishStyleRaw: String? = nil,
        customEmoji: String? = nil,
        customIcon: String? = nil,
        accentTagText: String? = nil,
        textColorHex: String? = nil,
        reason: String? = nil
    ) {
        self.category = category
        self.cardName = cardName
        self.last4 = last4
        self.cashbackPercent = cashbackPercent
        self.rewardsPoints = rewardsPoints
        self.colorHex = colorHex
        self.endColorHex = endColorHex
        self.finishStyleRaw = finishStyleRaw
        self.customEmoji = customEmoji
        self.customIcon = customIcon
        self.accentTagText = accentTagText
        self.textColorHex = textColorHex
        self.reason = reason
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        category = try c.decode(String.self, forKey: .category)
        cardName = try c.decode(String.self, forKey: .cardName)
        last4 = try c.decode(String.self, forKey: .last4)
        cashbackPercent = try c.decode(Double.self, forKey: .cashbackPercent)
        rewardsPoints = try c.decode(Int.self, forKey: .rewardsPoints)
        colorHex = try c.decode(String.self, forKey: .colorHex)
        endColorHex = try c.decodeIfPresent(String.self, forKey: .endColorHex)
        finishStyleRaw = try c.decodeIfPresent(String.self, forKey: .finishStyleRaw)
        customEmoji = try c.decodeIfPresent(String.self, forKey: .customEmoji)
        customIcon = try c.decodeIfPresent(String.self, forKey: .customIcon)
        accentTagText = try c.decodeIfPresent(String.self, forKey: .accentTagText)
        textColorHex = try c.decodeIfPresent(String.self, forKey: .textColorHex)
        reason = try c.decodeIfPresent(String.self, forKey: .reason)
    }

    var color: Color {
        Color(hexString: colorHex) ?? .purple
    }

    var endColor: Color {
        if let endColorHex, let col = Color(hexString: endColorHex) { return col }
        return Color(hexString: "1E0B38") ?? color.opacity(0.6)
    }
}

/// Rich customized Wallet card snapshot for Home Screen widgets & Watch showcases.
nonisolated struct WidgetWalletCardSummary: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var nickname: String
    var issuer: String
    var networkRaw: String
    var last4: String
    var isCredit: Bool
    var available: Double
    var currentBalance: Double
    var creditLimit: Double
    var cashbackPercent: Double
    var rewardsPoints: Int
    var colorStartHex: String
    var colorEndHex: String
    var finishStyleRaw: String? = nil
    var customEmoji: String? = nil
    var customIcon: String? = nil
    var accentTagText: String? = nil
    var textColorHex: String? = nil
}

/// Weather place summary shared between the app and Weather widgets/complications.
nonisolated struct WidgetWeatherPlaceSummary: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var subtitle: String
    var latitude: Double
    var longitude: Double
    var timeZoneIdentifier: String?
    var nickname: String?

    enum CodingKeys: String, CodingKey {
        case id, name, subtitle, latitude, longitude, timeZoneIdentifier, nickname
    }

    init(
        id: String,
        name: String,
        subtitle: String = "",
        latitude: Double,
        longitude: Double,
        timeZoneIdentifier: String? = nil,
        nickname: String? = nil
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.latitude = latitude
        self.longitude = longitude
        self.timeZoneIdentifier = timeZoneIdentifier
        self.nickname = nickname
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        latitude = try c.decode(Double.self, forKey: .latitude)
        longitude = try c.decode(Double.self, forKey: .longitude)
        timeZoneIdentifier = try c.decodeIfPresent(String.self, forKey: .timeZoneIdentifier)
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
    }

    var displayName: String {
        let trimmed = (nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? name : trimmed
    }

    var resolvedTimeZoneIdentifier: String {
        if let timeZoneIdentifier, TimeZone(identifier: timeZoneIdentifier) != nil {
            return timeZoneIdentifier
        }
        return TimeZone.current.identifier
    }

    static let curatedDefaults: [WidgetWeatherPlaceSummary] = [
        WidgetWeatherPlaceSummary(id: "preset-toronto", name: "Toronto", subtitle: "Canada", latitude: 43.6532, longitude: -79.3832, timeZoneIdentifier: "America/Toronto"),
        WidgetWeatherPlaceSummary(id: "preset-makkah", name: "Makkah", subtitle: "Saudi Arabia", latitude: 21.4225, longitude: 39.8262, timeZoneIdentifier: "Asia/Riyadh"),
        WidgetWeatherPlaceSummary(id: "preset-madinah", name: "Madinah", subtitle: "Saudi Arabia", latitude: 24.4672, longitude: 39.6112, timeZoneIdentifier: "Asia/Riyadh"),
        WidgetWeatherPlaceSummary(id: "preset-dubai", name: "Dubai", subtitle: "United Arab Emirates", latitude: 25.2048, longitude: 55.2708, timeZoneIdentifier: "Asia/Dubai"),
        WidgetWeatherPlaceSummary(id: "preset-london", name: "London", subtitle: "United Kingdom", latitude: 51.5072, longitude: -0.1276, timeZoneIdentifier: "Europe/London"),
        WidgetWeatherPlaceSummary(id: "preset-newyork", name: "New York", subtitle: "United States", latitude: 40.7128, longitude: -74.0060, timeZoneIdentifier: "America/New_York"),
        WidgetWeatherPlaceSummary(id: "preset-tokyo", name: "Tokyo", subtitle: "Japan", latitude: 35.6762, longitude: 139.6503, timeZoneIdentifier: "Asia/Tokyo"),
        WidgetWeatherPlaceSummary(id: "preset-cairo", name: "Cairo", subtitle: "Egypt", latitude: 30.0444, longitude: 31.2357, timeZoneIdentifier: "Africa/Cairo"),
        WidgetWeatherPlaceSummary(id: "preset-istanbul", name: "Istanbul", subtitle: "Türkiye", latitude: 41.0082, longitude: 28.9784, timeZoneIdentifier: "Europe/Istanbul"),
        WidgetWeatherPlaceSummary(id: "preset-sydney", name: "Sydney", subtitle: "Australia", latitude: -33.8688, longitude: 151.2093, timeZoneIdentifier: "Australia/Sydney"),
        WidgetWeatherPlaceSummary(id: "preset-vancouver", name: "Vancouver", subtitle: "Canada", latitude: 49.2827, longitude: -123.1207, timeZoneIdentifier: "America/Vancouver"),
        WidgetWeatherPlaceSummary(id: "preset-paris", name: "Paris", subtitle: "France", latitude: 48.8566, longitude: 2.3522, timeZoneIdentifier: "Europe/Paris")
    ]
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
    /// All-account Cash & Debt summary (cards, bank accounts, loans, friends).
    var totalAccountsCash: Double? = nil
    var totalCardCashAvailable: Double? = nil
    var totalCreditCardDebt: Double? = nil
    var totalAllDebt: Double? = nil
    var accountCount: Int? = nil
    var topAccountName: String? = nil
    var topAccountBalance: Double? = nil
    var accountSummaries: [WidgetAccountBalanceSummary]? = nil
    /// Super-app extended metrics (all optional for backward-compatible snapshot decoding).
    var noSpendDaysThisMonth: Int? = nil
    var activeStreakDays: Int? = nil
    var subscriptionMonthlyTotal: Double? = nil
    var subscriptionCount: Int? = nil
    var subscriptionAlertSummary: String? = nil
    var upcomingTrialAlert: String? = nil
    var workYTDEarnings: Double? = nil
    var workTaxReserve: Double? = nil
    var workKmDriven: Double? = nil
    var carLastFuelSpend: Double? = nil
    var carNextServiceText: String? = nil
    var fxRatesVsCAD: [String: Double]? = nil
    var bestCardPerks: [WidgetCardPerkSummary]? = nil
    var earnedBadgesCount: Int? = nil
    var totalBadgesCount: Int? = nil
    var walletCards: [WidgetWalletCardSummary]? = nil
    var openPasses: [WatchPassCardPayload]? = nil
    var budCoinStyleRaw: String? = nil
    var buddyOutfitRaw: String? = nil

    var resolvedAccountsCash: Double {
        totalAccountsCash ?? max(0, kohoSpendable ?? netBalance)
    }

    var resolvedAllDebt: Double {
        totalAllDebt ?? ((totalDebtRemaining ?? planTotalDebt) + (friendsYouOwe ?? 0))
    }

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
            || (totalAccountsCash ?? 0) > 0
            || (totalAllDebt ?? 0) > 0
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
                WidgetTransactionSnapshot(id: UUID(), title: "Market Run", amount: 42.00, isIncome: false, categoryName: "Food & Groceries", categoryColorHex: "34C759", categoryIcon: "fork.knife", date: Date().addingTimeInterval(-3600)),
                WidgetTransactionSnapshot(id: UUID(), title: "Paycheck Deposit", amount: 1450.00, isIncome: true, categoryName: "Income", categoryColorHex: "10B981", categoryIcon: "arrow.down.left.circle.fill", date: Date().addingTimeInterval(-86_400))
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
            topDebtAPR: 19.99,
            totalAccountsCash: 3840.00,
            totalCardCashAvailable: 3940.00,
            totalCreditCardDebt: 640.00,
            totalAllDebt: 3525.00,
            accountCount: 3,
            topAccountName: "Scotiabank Chequing",
            topAccountBalance: 2940.00,
            accountSummaries: [
                WidgetAccountBalanceSummary(id: UUID(), name: "Scotiabank", balance: 2940.00, isCredit: false, colorHex: "EF4444", last4: "4412"),
                WidgetAccountBalanceSummary(id: UUID(), name: "KOHO Spend", balance: 900.00, isCredit: false, colorHex: "10B981", last4: "8819"),
                WidgetAccountBalanceSummary(id: UUID(), name: "Visa Rewards", balance: 640.00, isCredit: true, colorHex: "F97316", last4: "9031")
            ],
            noSpendDaysThisMonth: 11,
            activeStreakDays: 5,
            subscriptionMonthlyTotal: 78.50,
            subscriptionCount: 5,
            subscriptionAlertSummary: "Streaming up CA$2.00",
            upcomingTrialAlert: "Music Plus ends in 2d",
            workYTDEarnings: 4820.00,
            workTaxReserve: 964.00,
            workKmDriven: 1420.0,
            carLastFuelSpend: 58.40,
            carNextServiceText: "Oil change in 1,400 km",
            fxRatesVsCAD: Self.defaultFXRatesVsCAD,
            bestCardPerks: [
                WidgetCardPerkSummary(category: "Groceries", cardName: "Cobalt Rewards", last4: "9031", cashbackPercent: 5.0, rewardsPoints: 18400, colorHex: "7C3AED", endColorHex: "1E0B38", finishStyleRaw: "Aurora Mesh", customEmoji: "🛒", customIcon: "cart.fill", accentTagText: "5×", reason: "Grocery multiplier bonus"),
                WidgetCardPerkSummary(category: "Dining", cardName: "Cobalt Rewards", last4: "9031", cashbackPercent: 5.0, rewardsPoints: 18400, colorHex: "F97316", endColorHex: "7C2D12", finishStyleRaw: "Gloss", customEmoji: "☕️", customIcon: "cup.and.saucer.fill", accentTagText: "5×", reason: "Dining & café accelerator"),
                WidgetCardPerkSummary(category: "Gas & EV", cardName: "KOHO Cashback", last4: "8819", cashbackPercent: 2.0, rewardsPoints: 0, colorHex: "10B981", endColorHex: "064E3B", finishStyleRaw: "Holographic", customEmoji: "⛽️", customIcon: "fuelpump.fill", accentTagText: "2%", reason: "Instant fuel cashback"),
                WidgetCardPerkSummary(category: "Travel", cardName: "Passport Visa", last4: "4412", cashbackPercent: 2.0, rewardsPoints: 24500, colorHex: "2563EB", endColorHex: "0F172A", finishStyleRaw: "Brushed Metal", customEmoji: "✈️", customIcon: "airplane", accentTagText: "NO FX", reason: "Low FX / travel points boost"),
                WidgetCardPerkSummary(category: "Everyday", cardName: "KOHO Cashback", last4: "8819", cashbackPercent: 1.5, rewardsPoints: 0, colorHex: "10B981", endColorHex: "064E3B", finishStyleRaw: "Gloss", customEmoji: "✨", customIcon: "sparkles", accentTagText: "1.5%", reason: "Top flat-rate everyday pick")
            ],
            earnedBadgesCount: 5,
            totalBadgesCount: 8,
            walletCards: [
                WidgetWalletCardSummary(id: UUID(), nickname: "Cobalt Rewards", issuer: "Amex", networkRaw: "Amex", last4: "9031", isCredit: true, available: 4360, currentBalance: 640, creditLimit: 5000, cashbackPercent: 5.0, rewardsPoints: 18400, colorStartHex: "7C3AED", colorEndHex: "1E0B38", finishStyleRaw: "Aurora Mesh", customEmoji: "✨", customIcon: "crown.fill", accentTagText: "VIP", textColorHex: "FFFFFF"),
                WidgetWalletCardSummary(id: UUID(), nickname: "KOHO Spend", issuer: "KOHO", networkRaw: "Mastercard", last4: "8819", isCredit: false, available: 900, currentBalance: 900, creditLimit: 0, cashbackPercent: 2.0, rewardsPoints: 0, colorStartHex: "10B981", colorEndHex: "064E3B", finishStyleRaw: "Holographic", customEmoji: "🌿", customIcon: "leaf.fill", accentTagText: "COVER", textColorHex: "FFFFFF")
            ],
            openPasses: [
                WatchPassCardPayload(id: UUID(), label: "Scene+", issuer: "Cineplex & Empire", number: "6014981234", formatRaw: "Code 128", colorHex: "8B5CF6", kindRaw: "Membership & Rewards", secondaryColorHex: "06B6D4", finishStyleRaw: "Holographic", customEmoji: "🍿", customIcon: "popcorn.fill", tierBadge: "GOLD", secondaryValue: "4,250 pts", pointsGoal: 5000, textColorHex: "FFFFFF"),
                WatchPassCardPayload(id: UUID(), label: "Tim Hortons Card", issuer: "Tim Hortons", number: "9102837465", formatRaw: "QR Code", colorHex: "E11D48", kindRaw: "Gift Card", secondaryColorHex: "4C0519", finishStyleRaw: "Gloss", customEmoji: "☕️", customIcon: "gift.fill", tierBadge: "GIFT", secondaryValue: "$24.50", pointsGoal: nil, textColorHex: "FFFFFF")
            ]
        )
    }

    static let defaultFXRatesVsCAD: [String: Double] = [
        "CAD": 1.0,
        "USD": 0.6951,
        "EUR": 0.6685,
        "GBP": 0.5546,
        "OMR": 0.2673,
        "SAR": 2.6066,
        "AED": 2.5528,
        "JPY": 108.45,
        "AUD": 1.1168,
        "CHF": 0.6285,
        "KWD": 0.2141,
        "QAR": 2.5305,
        "BHD": 0.2614,
        "INR": 59.42
    ]
}

// MARK: - Bidirectional Widget Action Queue

enum WidgetActionKind: String, Codable, Sendable {
    case logTransaction
    case markBillPaid
    case boostSavingsGoal
    case incrementTasbih
    case completePlannerTask
    case togglePrivacyMode
    case startQuickTimer
    case cycleClockCity
    case toggleVPNShield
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

    static func budCoinStyleRaw() -> String {
        sharedDefaults.string(forKey: BudgetSharedConstants.budCoinStyleKey)
            ?? UserDefaults.standard.string(forKey: BudgetSharedConstants.budCoinStyleKey)
            ?? "Bronze Cent"
    }

    static func setBudCoinStyle(_ raw: String) {
        sharedDefaults.set(raw, forKey: BudgetSharedConstants.budCoinStyleKey)
    }

    static func buddyOutfitRaw() -> String {
        sharedDefaults.string(forKey: BudgetSharedConstants.buddyOutfitKey)
            ?? UserDefaults.standard.string(forKey: "appIcon")
            ?? "classic"
    }

    static func setBuddyOutfitRaw(_ raw: String) {
        sharedDefaults.set(raw, forKey: BudgetSharedConstants.buddyOutfitKey)
    }

    /// 3-stop sculpted clay palette for Bud (`¢`) usable across App, Home/Lock Screen Widgets, Watch App, and Watch Complications.
    static func budPaletteHexes(styleRaw: String? = nil, outfitRaw: String? = nil) -> (top: String, mid: String, deep: String, darkInk: Bool) {
        let style = styleRaw ?? budCoinStyleRaw()
        switch style {
        case "Classic Gold":
            return ("FFEA8C", "F5B52E", "995C0A", true)
        case "Match Buddy":
            let outfit = (outfitRaw ?? buddyOutfitRaw()).lowercased()
            switch outfit {
            case "black", "midnight", "slate":
                return ("616161", "2E2E2E", "101010", false)
            case "white", "cream":
                return ("FFFFFF", "E0E0E0", "ADADAD", true)
            case "emerald", "forest", "mint", "lime", "olive", "christmas", "stpatricks", "earthday", "ramadan", "eidaladha":
                return ("99F5C2", "38B875", "146138", true)
            case "ocean", "teal", "sky", "cyan", "turquoise", "sapphire", "navy", "winter", "hanukkah", "passover":
                return ("A3E5FF", "3899EB", "144794", true)
            case "rose", "bubblegum", "magenta", "orchid", "cottoncandy", "valentines", "spring", "easter", "cherryblossom":
                return ("FFC7E0", "F073AD", "942961", true)
            case "sunset", "orange", "peach", "coral", "halloween", "autumn":
                return ("FFCC94", "F57A38", "993810", true)
            case "cherry", "ruby", "burgundy", "canadaday":
                return ("FFA8AD", "DB3847", "75141F", true)
            case "gold", "amber", "lemon", "bronze", "chocolate", "eid", "newyear", "newyearseve", "summer":
                return ("F5C79E", "C7854F", "6B3614", true)
            default:
                return ("DBBDFF", "945CF0", "4D24A3", true)
            }
        default:
            // Bronze Cent
            return ("F5C79E", "C7854F", "6B3614", true)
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
                if let cash = snapshot.totalAccountsCash {
                    snapshot.totalAccountsCash = cash + amount
                }
            } else {
                snapshot.totalExpense += amount
                snapshot.netBalance -= amount
                snapshot.todaySpend += amount
                if let cash = snapshot.totalAccountsCash {
                    snapshot.totalAccountsCash = max(0, cash - amount)
                }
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
        case .completePlannerTask:
            if let taskId = action.targetEntityId {
                PlannerSharedBridge.markCompletedFromWidget(taskId: taskId)
            }
        case .togglePrivacyMode:
            setPrivacyModeEnabled(!isPrivacyModeEnabled())
        case .startQuickTimer:
            let secs = max(60, action.amount ?? 300)
            let label = action.title ?? "Quick Timer"
            ClockSharedBridge.startTimerFromWidget(label: label, seconds: secs)
        case .cycleClockCity:
            ClockSharedBridge.cycleFeaturedCityIndex()
        case .toggleVPNShield:
            let next = !isVPNShieldActive()
            setVPNShieldActive(next)
            snapshot.vpnShieldActive = next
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

    /// Crisp compact currency formatting for Lock Screen & Apple Watch circular slots (`$25`, `$1.4k`).
    static func formatLockScreenCurrency(_ value: Double, privacyHidden: Bool = false) -> String {
        if privacyHidden { return "••••" }
        let locId = activeLocaleIdentifier()
        let code = activeCurrencyCode()
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: locId)
        if let range = locId.range(of: "@currency=") {
            let parsedCode = String(locId[range.upperBound...])
            if !parsedCode.isEmpty {
                formatter.currencyCode = parsedCode
                if parsedCode == "OMR" { formatter.currencySymbol = "﷼" }
            }
        }
        let prefix = shortCurrencySymbol(code: code, formatter: formatter)
        if abs(value) >= 1000 {
            let k = value / 1000.0
            return String(format: "\(prefix)%.1fk", k)
        }
        return "\(prefix)\(Int(value.rounded()))"
    }

    private static func shortCurrencySymbol(code: String, formatter: NumberFormatter) -> String {
        switch code {
        case "CAD", "USD", "AUD", "NZD", "SGD", "HKD", "MXN": return "$"
        case "EUR": return "€"
        case "GBP": return "£"
        case "OMR": return "﷼"
        case "JPY", "CNY": return "¥"
        default: return formatter.currencySymbol ?? "\(code) "
        }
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

    static func formatTemperature(_ celsius: Double, unitOverride: String? = nil) -> String {
        let targetUnit: UnitTemperature
        switch unitOverride {
        case "celsius": targetUnit = .celsius
        case "fahrenheit": targetUnit = .fahrenheit
        default: targetUnit = preferredTemperatureUnit()
        }
        let converted = Measurement(value: celsius, unit: UnitTemperature.celsius).converted(to: targetUnit).value
        return "\(Int(converted.rounded()))°"
    }

    static func ordinalDay(_ day: Int) -> String {
        let tens = day % 100
        if (11...13).contains(tens) { return "\(day)th" }
        switch day % 10 {
        case 1: return "\(day)st"
        case 2: return "\(day)nd"
        case 3: return "\(day)rd"
        default: return "\(day)th"
        }
    }

    static func shortCityCode(_ cityName: String) -> String {
        let cleaned = cityName.trimmingCharacters(in: .whitespacesAndNewlines)
        switch cleaned.lowercased() {
        case "new york": return "NYC"
        case "los angeles": return "LAX"
        case "san francisco": return "SFO"
        case "toronto": return "TOR"
        case "vancouver": return "YVR"
        case "chicago": return "CHI"
        case "london": return "LON"
        case "paris": return "PAR"
        case "zurich": return "ZRH"
        case "istanbul": return "IST"
        case "cairo": return "CAI"
        case "riyadh": return "RUH"
        case "makkah", "mecca": return "MAK"
        case "madinah", "medina": return "MED"
        case "dubai": return "DXB"
        case "muscat": return "MCT"
        case "doha": return "DOH"
        case "kuwait": return "KWI"
        case "karachi": return "KHI"
        case "mumbai": return "BOM"
        case "singapore": return "SIN"
        case "tokyo": return "TYO"
        case "seoul": return "SEL"
        case "sydney": return "SYD"
        case "auckland": return "AKL"
        case "são paulo", "sao paulo": return "GRU"
        default:
            let letters = cleaned.uppercased().filter(\.isLetter)
            return String(letters.prefix(3))
        }
    }

    static func currentWidgetWeatherPlace(defaultsOverride: UserDefaults? = nil) -> WidgetWeatherPlaceSummary? {
        let defaults = defaultsOverride ?? sharedDefaults
        guard let coords = defaults.array(forKey: BudgetSharedConstants.widgetPlaceKey) as? [Double],
              coords.count == 2 else { return nil }
        let savedName = (defaults.string(forKey: BudgetSharedConstants.widgetPlaceNameKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let tz = (defaults.string(forKey: BudgetSharedConstants.widgetPlaceTimezoneKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return WidgetWeatherPlaceSummary(
            id: "__current__",
            name: savedName.isEmpty ? "Current Area" : savedName,
            subtitle: "App Location",
            latitude: coords[0],
            longitude: coords[1],
            timeZoneIdentifier: tz.isEmpty ? TimeZone.current.identifier : tz
        )
    }

    nonisolated static func savedWeatherPlaces(defaultsOverride: UserDefaults? = nil) -> [WidgetWeatherPlaceSummary] {
        let defaults = defaultsOverride ?? (UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard)
        let rawData = defaults.data(forKey: BudgetSharedConstants.savedWeatherPlacesKey)
            ?? UserDefaults.standard.data(forKey: BudgetSharedConstants.savedWeatherPlacesKey)
        let stored = rawData.flatMap { try? JSONDecoder().decode([WidgetWeatherPlaceSummary].self, from: $0) } ?? []
        var result: [WidgetWeatherPlaceSummary] = []
        var seenIDs = Set<String>()
        for place in stored + WidgetWeatherPlaceSummary.curatedDefaults {
            let cleanName = place.displayName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let duplicateCoord = result.contains {
                abs($0.latitude - place.latitude) < 0.05 && abs($0.longitude - place.longitude) < 0.05
            }
            if !seenIDs.contains(place.id) && !duplicateCoord && !result.contains(where: { $0.displayName.lowercased() == cleanName }) {
                seenIDs.insert(place.id)
                result.append(place)
            }
        }
        return result
    }

    static func curatedClockCities(defaultsOverride: UserDefaults? = nil) -> [WidgetClockCityPayload] {
        let defaults = defaultsOverride ?? sharedDefaults
        var stored: [WidgetClockCityPayload] = []
        if let data = defaults.data(forKey: ClockSharedBridge.storageKey),
           let decoded = try? JSONDecoder().decode(WidgetClockSnapshot.self, from: data) {
            stored = decoded.cities
        }
        let catalog: [WidgetClockCityPayload] = [
            WidgetClockCityPayload(name: "Toronto", identifier: "America/Toronto"),
            WidgetClockCityPayload(name: "Vancouver", identifier: "America/Vancouver"),
            WidgetClockCityPayload(name: "New York", identifier: "America/New_York"),
            WidgetClockCityPayload(name: "Chicago", identifier: "America/Chicago"),
            WidgetClockCityPayload(name: "Los Angeles", identifier: "America/Los_Angeles"),
            WidgetClockCityPayload(name: "London", identifier: "Europe/London"),
            WidgetClockCityPayload(name: "Paris", identifier: "Europe/Paris"),
            WidgetClockCityPayload(name: "Zurich", identifier: "Europe/Zurich"),
            WidgetClockCityPayload(name: "Istanbul", identifier: "Europe/Istanbul"),
            WidgetClockCityPayload(name: "Cairo", identifier: "Africa/Cairo"),
            WidgetClockCityPayload(name: "Riyadh", identifier: "Asia/Riyadh"),
            WidgetClockCityPayload(name: "Makkah", identifier: "Asia/Riyadh"),
            WidgetClockCityPayload(name: "Dubai", identifier: "Asia/Dubai"),
            WidgetClockCityPayload(name: "Muscat", identifier: "Asia/Muscat"),
            WidgetClockCityPayload(name: "Doha", identifier: "Asia/Qatar"),
            WidgetClockCityPayload(name: "Tokyo", identifier: "Asia/Tokyo"),
            WidgetClockCityPayload(name: "Seoul", identifier: "Asia/Seoul"),
            WidgetClockCityPayload(name: "Singapore", identifier: "Asia/Singapore"),
            WidgetClockCityPayload(name: "Sydney", identifier: "Australia/Sydney")
        ]
        var merged: [WidgetClockCityPayload] = []
        var seenKeys = Set<String>()
        for city in stored + catalog {
            let key = "\(city.name.lowercased())|\(city.identifier)"
            if !seenKeys.contains(key) {
                seenKeys.insert(key)
                merged.append(city)
            }
        }
        return merged
    }

    static func formatWater(_ ml: Double, compact: Bool = false) -> String {
        if sharedMeasurementDict()?["water"] as? String == "oz" {
            let oz = Int((ml / 29.5735).rounded())
            return compact ? "\(oz) oz" : "\(oz) fl oz"
        }
        return "\(Int(ml.rounded())) mL"
    }

    static func resolvedFXRatesVsCAD(from snapshot: WidgetBudgetSnapshot? = nil) -> [String: Double] {
        var rates = WidgetBudgetSnapshot.defaultFXRatesVsCAD
        if let custom = snapshot?.fxRatesVsCAD ?? loadSnapshot().fxRatesVsCAD {
            for (k, v) in custom where v > 0 {
                rates[k.uppercased()] = v
            }
        }
        return rates
    }

    static func convertFX(_ amount: Double, from sourceCode: String, to targetCode: String, ratesVsCAD: [String: Double]? = nil) -> Double {
        let src = sourceCode.uppercased()
        let dst = targetCode.uppercased()
        if src == dst { return amount }
        let table = ratesVsCAD ?? resolvedFXRatesVsCAD()
        guard let rFrom = table[src], rFrom > 0, let rTo = table[dst], rTo > 0 else { return amount }
        return amount * (rTo / rFrom)
    }

    static func requestAppRoute(_ route: String) {
        sharedDefaults.set(route, forKey: "h2_widget_requested_route")
    }
}

// MARK: - Clock Shared App Group Bridge

nonisolated struct WidgetClockCityPayload: Codable, Identifiable, Hashable, Sendable {
    var id: String { identifier }
    var name: String
    var identifier: String
}

nonisolated struct WidgetClockTimerPayload: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var label: String
    var durationSeconds: TimeInterval
    var endDate: Date?
    var remainingWhenPaused: TimeInterval
    var isRunning: Bool
}

nonisolated struct WidgetClockSnapshot: Codable, Hashable, Sendable {
    var cities: [WidgetClockCityPayload]
    var nextAlarmTitle: String?
    var nextAlarmHour: Int?
    var nextAlarmMinute: Int?
    var nextAlarmDate: Date?
    var activeTimer: WidgetClockTimerPayload?
    var updatedAt: Date

    static var placeholder: WidgetClockSnapshot {
        WidgetClockSnapshot(
            cities: [
                WidgetClockCityPayload(name: "Toronto", identifier: "America/Toronto"),
                WidgetClockCityPayload(name: "London", identifier: "Europe/London"),
                WidgetClockCityPayload(name: "Dubai", identifier: "Asia/Dubai"),
                WidgetClockCityPayload(name: "Tokyo", identifier: "Asia/Tokyo")
            ],
            nextAlarmTitle: "Morning Routine",
            nextAlarmHour: 6,
            nextAlarmMinute: 30,
            nextAlarmDate: Date().addingTimeInterval(4 * 3600),
            activeTimer: WidgetClockTimerPayload(
                id: UUID(),
                label: "Deep Focus",
                durationSeconds: 1500,
                endDate: Date().addingTimeInterval(15 * 60),
                remainingWhenPaused: 900,
                isRunning: true
            ),
            updatedAt: Date()
        )
    }
}

nonisolated enum ClockSharedBridge {
    static let storageKey = "h2_widget_clock_v1"
    static let pendingTimerKey = "h2_widget_pending_timer_v1"
    static let featuredCityIndexKey = "h2_widget_clock_city_idx_v1"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
    }

    static func save(_ snapshot: WidgetClockSnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func load() -> WidgetClockSnapshot? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(WidgetClockSnapshot.self, from: data)
    }

    static func featuredCityIndex() -> Int {
        defaults.integer(forKey: featuredCityIndexKey)
    }

    static func cycleFeaturedCityIndex() {
        let count = max(1, load()?.cities.count ?? 4)
        let next = (featuredCityIndex() + 1) % count
        defaults.set(next, forKey: featuredCityIndexKey)
    }

    static func startTimerFromWidget(label: String, seconds: TimeInterval) {
        let now = Date()
        let timer = WidgetClockTimerPayload(
            id: UUID(),
            label: label,
            durationSeconds: seconds,
            endDate: now.addingTimeInterval(seconds),
            remainingWhenPaused: seconds,
            isRunning: true
        )
        var current = load() ?? WidgetClockSnapshot.placeholder
        current.activeTimer = timer
        current.updatedAt = now
        save(current)
        if let data = try? JSONEncoder().encode(timer) {
            defaults.set(data, forKey: pendingTimerKey)
        }
    }

    static func drainPendingTimerFromWidget() -> WidgetClockTimerPayload? {
        guard let data = defaults.data(forKey: pendingTimerKey),
              let timer = try? JSONDecoder().decode(WidgetClockTimerPayload.self, from: data) else {
            return nil
        }
        defaults.removeObject(forKey: pendingTimerKey)
        return timer
    }
}

// MARK: - Planner & Calendar Shared App Group Bridge

nonisolated struct WidgetPlannerTaskPayload: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var title: String
    var dueDate: Date?
    var priorityRaw: String
    var isCompleted: Bool
    var tag: String?
}

nonisolated struct WidgetPlannerSnapshot: Codable, Hashable, Sendable {
    var openCount: Int
    var urgentCount: Int
    var tasks: [WidgetPlannerTaskPayload]
    var updatedAt: Date

    static var placeholder: WidgetPlannerSnapshot {
        WidgetPlannerSnapshot(
            openCount: 3,
            urgentCount: 1,
            tasks: [
                WidgetPlannerTaskPayload(id: UUID(), title: "Review Monthly Budget", dueDate: Date().addingTimeInterval(3600), priorityRaw: "Urgent", isCompleted: false, tag: "finance"),
                WidgetPlannerTaskPayload(id: UUID(), title: "Pay Mobile / Internet", dueDate: Date().addingTimeInterval(7200), priorityRaw: "High", isCompleted: false, tag: "bills"),
                WidgetPlannerTaskPayload(id: UUID(), title: "Grocery Run", dueDate: Date().addingTimeInterval(18000), priorityRaw: "Medium", isCompleted: false, tag: "errands")
            ],
            updatedAt: Date()
        )
    }
}

nonisolated enum PlannerSharedBridge {
    static let storageKey = "h2_widget_planner_v1"
    static let completedQueueKey = "h2_widget_planner_completed_ids_v1"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
    }

    static func save(_ snapshot: WidgetPlannerSnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func load() -> WidgetPlannerSnapshot? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(WidgetPlannerSnapshot.self, from: data)
    }

    static func markCompletedFromWidget(taskId: UUID) {
        var existing = defaults.stringArray(forKey: completedQueueKey) ?? []
        if !existing.contains(taskId.uuidString) {
            existing.append(taskId.uuidString)
            defaults.set(existing, forKey: completedQueueKey)
        }
        guard var current = load() else { return }
        if let idx = current.tasks.firstIndex(where: { $0.id == taskId }) {
            current.tasks.remove(at: idx)
            current.openCount = max(0, current.openCount - 1)
            current.updatedAt = Date()
            save(current)
        }
    }

    static func drainCompletedIdsFromWidget() -> [UUID] {
        let strings = defaults.stringArray(forKey: completedQueueKey) ?? []
        if !strings.isEmpty {
            defaults.removeObject(forKey: completedQueueKey)
        }
        return strings.compactMap { UUID(uuidString: $0) }
    }
}

// MARK: - Notes Shared App Group Bridge

nonisolated struct WidgetNoteSummaryPayload: Codable, Hashable, Sendable {
    var totalCount: Int
    var pinnedTitle: String?
    var pinnedPreview: String?
    var updatedAt: Date

    static var placeholder: WidgetNoteSummaryPayload {
        WidgetNoteSummaryPayload(
            totalCount: 4,
            pinnedTitle: "Tax & Deduction Checklist",
            pinnedPreview: "Export FHSA slip · Back up receipts · Verify Vault recovery codes",
            updatedAt: Date()
        )
    }
}

nonisolated enum NotesSharedBridge {
    static let storageKey = "h2_widget_notes_v1"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
    }

    static func save(_ payload: WidgetNoteSummaryPayload) {
        if let data = try? JSONEncoder().encode(payload) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func load() -> WidgetNoteSummaryPayload? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(WidgetNoteSummaryPayload.self, from: data)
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
        /// Mirrors privacy mode inside ContentState so Live Activity Show/Hide transitions reliably across processes.
        var isPrivacyMode: Bool? = nil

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

nonisolated struct ClockTimerAttributes: ActivityAttributes, Sendable {
    public nonisolated struct ContentState: Codable, Hashable, Sendable {
        var label: String
        var totalDuration: TimeInterval
        var endDate: Date
        var remainingWhenPaused: TimeInterval
        var isRunning: Bool
        var accentHex: String? = nil
        var accentGlowHex: String? = nil
        var updatedAt: Date = Date()

        var progress: Double {
            guard totalDuration > 0 else { return 0 }
            let rem = isRunning ? max(0, endDate.timeIntervalSinceNow) : max(0, remainingWhenPaused)
            return min(max(rem / totalDuration, 0), 1.0)
        }
    }

    var timerId: String
}
#endif

// MARK: - Share Extension App Group Bridge

nonisolated enum SharedImportKind: String, Codable, Hashable, Sendable {
    case receiptImage
    case statementFile
    case pdfDocument
    case textNote
    case urlLink
}

nonisolated struct SharedImportPayload: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var kind: SharedImportKind
    var title: String
    var text: String? = nil
    var urlString: String? = nil
    var fileName: String? = nil
    var storedRelativePath: String? = nil
    var createdAt: Date = Date()
}

nonisolated enum ShareExtensionBridge {
    static let storageKey = "h2_share_extension_queue_v1"
    static let folderName = "SharedImports"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
    }

    static func importsDirectory(appGroupID: String = BudgetSharedConstants.appGroupID) -> URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent(folderName, isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func enqueue(
        kind: SharedImportKind,
        title: String,
        text: String? = nil,
        urlString: String? = nil,
        fileName: String? = nil,
        fileData: Data? = nil,
        appGroupID: String = BudgetSharedConstants.appGroupID,
        defaultsOverride: UserDefaults? = nil
    ) -> SharedImportPayload {
        let id = UUID()
        var relativePath: String? = nil
        if let fileData, !fileData.isEmpty {
            let ext = (fileName as NSString?)?.pathExtension
            let cleanExt = (ext?.isEmpty == false) ? ext! : "dat"
            let fileKey = "\(id.uuidString).\(cleanExt)"
            let dest = importsDirectory(appGroupID: appGroupID).appendingPathComponent(fileKey)
            try? fileData.write(to: dest, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            relativePath = fileKey
        }
        let item = SharedImportPayload(
            id: id,
            kind: kind,
            title: title,
            text: text,
            urlString: urlString,
            fileName: fileName,
            storedRelativePath: relativePath,
            createdAt: Date()
        )
        let store = defaultsOverride ?? (UserDefaults(suiteName: appGroupID) ?? .standard)
        var current = loadAll(defaultsOverride: store)
        current.insert(item, at: 0)
        if current.count > 25 {
            let overflow = Array(current.dropFirst(25))
            for old in overflow {
                if let rel = old.storedRelativePath {
                    try? FileManager.default.removeItem(at: importsDirectory(appGroupID: appGroupID).appendingPathComponent(rel))
                }
            }
            current = Array(current.prefix(25))
        }
        if let encoded = try? JSONEncoder().encode(current) {
            store.set(encoded, forKey: storageKey)
        }
        return item
    }

    static func loadAll(defaultsOverride: UserDefaults? = nil) -> [SharedImportPayload] {
        let store = defaultsOverride ?? defaults
        guard let data = store.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([SharedImportPayload].self, from: data) else {
            return []
        }
        return decoded
    }

    static func loadData(for item: SharedImportPayload, appGroupID: String = BudgetSharedConstants.appGroupID) -> Data? {
        guard let rel = item.storedRelativePath else { return nil }
        let url = importsDirectory(appGroupID: appGroupID).appendingPathComponent(rel)
        return try? Data(contentsOf: url)
    }

    static func remove(id: UUID, appGroupID: String = BudgetSharedConstants.appGroupID, defaultsOverride: UserDefaults? = nil) {
        let store = defaultsOverride ?? (UserDefaults(suiteName: appGroupID) ?? .standard)
        var current = loadAll(defaultsOverride: store)
        if let idx = current.firstIndex(where: { $0.id == id }) {
            let item = current.remove(at: idx)
            if let rel = item.storedRelativePath {
                try? FileManager.default.removeItem(at: importsDirectory(appGroupID: appGroupID).appendingPathComponent(rel))
            }
            if let encoded = try? JSONEncoder().encode(current) {
                store.set(encoded, forKey: storageKey)
            }
        }
    }

    static func clearAll(appGroupID: String = BudgetSharedConstants.appGroupID, defaultsOverride: UserDefaults? = nil) {
        let store = defaultsOverride ?? (UserDefaults(suiteName: appGroupID) ?? .standard)
        for item in loadAll(defaultsOverride: store) {
            if let rel = item.storedRelativePath {
                try? FileManager.default.removeItem(at: importsDirectory(appGroupID: appGroupID).appendingPathComponent(rel))
            }
        }
        store.removeObject(forKey: storageKey)
    }
}

// MARK: - Apple Watch Offline Pass Barcode Bridge

nonisolated struct WatchPassCardPayload: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var label: String
    var issuer: String
    var number: String
    var formatRaw: String
    var colorHex: String
    var expiresAt: Date? = nil
    var kindRaw: String? = nil
    var secondaryColorHex: String? = nil
    var finishStyleRaw: String? = nil
    var customEmoji: String? = nil
    var customIcon: String? = nil
    var tierBadge: String? = nil
    var secondaryValue: String? = nil
    var pointsGoal: Int? = nil
    var textColorHex: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, label, issuer, number, formatRaw, colorHex, expiresAt
        case kindRaw, secondaryColorHex, finishStyleRaw, customEmoji, customIcon, tierBadge, secondaryValue, pointsGoal, textColorHex
    }

    init(
        id: UUID,
        label: String,
        issuer: String,
        number: String,
        formatRaw: String,
        colorHex: String,
        expiresAt: Date? = nil,
        kindRaw: String? = nil,
        secondaryColorHex: String? = nil,
        finishStyleRaw: String? = nil,
        customEmoji: String? = nil,
        customIcon: String? = nil,
        tierBadge: String? = nil,
        secondaryValue: String? = nil,
        pointsGoal: Int? = nil,
        textColorHex: String? = nil
    ) {
        self.id = id
        self.label = label
        self.issuer = issuer
        self.number = number
        self.formatRaw = formatRaw
        self.colorHex = colorHex
        self.expiresAt = expiresAt
        self.kindRaw = kindRaw
        self.secondaryColorHex = secondaryColorHex
        self.finishStyleRaw = finishStyleRaw
        self.customEmoji = customEmoji
        self.customIcon = customIcon
        self.tierBadge = tierBadge
        self.secondaryValue = secondaryValue
        self.pointsGoal = pointsGoal
        self.textColorHex = textColorHex
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        label = try c.decode(String.self, forKey: .label)
        issuer = try c.decodeIfPresent(String.self, forKey: .issuer) ?? ""
        number = try c.decodeIfPresent(String.self, forKey: .number) ?? ""
        formatRaw = try c.decodeIfPresent(String.self, forKey: .formatRaw) ?? "None"
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "7C3AED"
        expiresAt = try c.decodeIfPresent(Date.self, forKey: .expiresAt)
        kindRaw = try c.decodeIfPresent(String.self, forKey: .kindRaw)
        secondaryColorHex = try c.decodeIfPresent(String.self, forKey: .secondaryColorHex)
        finishStyleRaw = try c.decodeIfPresent(String.self, forKey: .finishStyleRaw)
        customEmoji = try c.decodeIfPresent(String.self, forKey: .customEmoji)
        customIcon = try c.decodeIfPresent(String.self, forKey: .customIcon)
        tierBadge = try c.decodeIfPresent(String.self, forKey: .tierBadge)
        secondaryValue = try c.decodeIfPresent(String.self, forKey: .secondaryValue)
        pointsGoal = try c.decodeIfPresent(Int.self, forKey: .pointsGoal)
        textColorHex = try c.decodeIfPresent(String.self, forKey: .textColorHex)
    }

    var pointsNumericBalance: Int? {
        guard let secondaryValue else { return nil }
        let digits = secondaryValue.filter(\.isNumber)
        return digits.isEmpty ? nil : Int(digits)
    }

    var pointsProgressFraction: Double? {
        guard let goal = pointsGoal, goal > 0, let pts = pointsNumericBalance else { return nil }
        return min(max(Double(pts) / Double(goal), 0), 1)
    }
}

nonisolated enum WatchPassBridge {
    static let storageKey = "h2_watch_passes_v1"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
    }

    static func save(_ passes: [WatchPassCardPayload], defaultsOverride: UserDefaults? = nil) {
        let store = defaultsOverride ?? defaults
        if let data = try? JSONEncoder().encode(passes) {
            store.set(data, forKey: storageKey)
        }
    }

    static func load(defaultsOverride: UserDefaults? = nil) -> [WatchPassCardPayload] {
        let store = defaultsOverride ?? defaults
        guard let data = store.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([WatchPassCardPayload].self, from: data) else {
            return []
        }
        return decoded
    }

    static func clear(defaultsOverride: UserDefaults? = nil) {
        (defaultsOverride ?? defaults).removeObject(forKey: storageKey)
    }
}

/// Pure-Swift 1D barcode module encoder (works offline on watchOS & iOS without CoreImage).
nonisolated enum WatchBarcodeGenerator {
    static func modules(for value: String, formatRaw: String) -> [Bool]? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        switch formatRaw {
        case "EAN / UPC", "EAN13":
            if let ean = ean13(trimmed) { return ean }
            return code128B(trimmed)
        case "EAN-8", "EAN8":
            if let ean = ean8(trimmed) { return ean }
            return code128B(trimmed)
        case "Code 39":
            if let c39 = code39(trimmed.uppercased()) { return c39 }
            return code128B(trimmed)
        case "ITF":
            if let i = itf(trimmed) { return i }
            return code128B(trimmed)
        case "None":
            return nil
        default:
            return code128B(trimmed)
        }
    }

    static func code128B(_ value: String) -> [Bool]? {
        guard !value.isEmpty else { return nil }
        var codes: [Int] = [104] // Start Code B
        var checksum = 104
        for (idx, scalar) in value.unicodeScalars.enumerated() {
            let ascii = Int(scalar.value)
            guard (32...126).contains(ascii) else { return nil }
            let symbol = ascii - 32
            codes.append(symbol)
            checksum += symbol * (idx + 1)
        }
        codes.append(checksum % 103)
        codes.append(106) // Stop

        var result: [Bool] = []
        for code in codes {
            let pattern = code128Patterns[code]
            for (offset, ch) in pattern.enumerated() {
                let count = ch.wholeNumberValue ?? 1
                result.append(contentsOf: Array(repeating: offset.isMultiple(of: 2), count: count))
            }
        }
        return result
    }

    private static let code128Patterns: [String] = [
        "212222", "222122", "222221", "121223", "121322", "131222", "122213", "122312", "132212", "221213",
        "221312", "231212", "112232", "122132", "122231", "113222", "123122", "123221", "223211", "221132",
        "221231", "213212", "223112", "312131", "311222", "321122", "321221", "312212", "322112", "322211",
        "212123", "212321", "232121", "111323", "131123", "131321", "112313", "132113", "132311", "211313",
        "231113", "231311", "112133", "112331", "132131", "113123", "113321", "133121", "313121", "211331",
        "231131", "213113", "213311", "213131", "311123", "311321", "331121", "312113", "312311", "332111",
        "314111", "221411", "431111", "111224", "111422", "121124", "121421", "141122", "141221", "112214",
        "112412", "122114", "122411", "142112", "142211", "241211", "221114", "413111", "241112", "134111",
        "111242", "121142", "121241", "114212", "124112", "124211", "411212", "421112", "421211", "212141",
        "214121", "412121", "111143", "111341", "131141", "114113", "114311", "411113", "411311", "113141",
        "114131", "311141", "411131", "211412", "211214", "211232", "2331112"
    ]

    private static let left = ["0001101", "0011001", "0010011", "0111101", "0100011", "0110001", "0101111", "0111011", "0110111", "0001011"]
    private static let parity = ["LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG", "LGGLLG", "LGGGLL", "LGLGLG", "LGLGGL", "LGGLGL"]
    private static func right(_ digit: Int) -> String { String(left[digit].map { $0 == "0" ? "1" : "0" }) }
    private static func bits(_ text: String) -> [Bool] { text.map { $0 == "1" } }

    private static func digits(_ value: String, count: Int) -> [Int]? {
        let all = value.compactMap { $0.isASCII ? $0.wholeNumberValue : nil }
        guard all.count == value.count, all.count == count else { return nil }
        let sum = all.dropLast().reversed().enumerated().reduce(0) { $0 + $1.element * ($1.offset.isMultiple(of: 2) ? 3 : 1) }
        return (10 - sum % 10) % 10 == all.last ? all : nil
    }

    private static func ean13(_ value: String) -> [Bool]? {
        guard let d = digits(value.count == 12 ? "0" + value : value, count: 13) else { return nil }
        let first = zip(d[1...6], parity[d[0]]).map { digit, side in side == "L" ? left[digit] : String(right(digit).reversed()) }
        return bits("101" + first.joined() + "01010" + d[7...12].map(right).joined() + "101")
    }

    private static func ean8(_ value: String) -> [Bool]? {
        guard let d = digits(value, count: 8) else { return nil }
        return bits("101" + d[0...3].map { left[$0] }.joined() + "01010" + d[4...7].map(right).joined() + "101")
    }

    private static let code39Letters = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%*")
    private static let code39Wide = [
        "000110100", "100100001", "001100001", "101100000", "000110001", "100110000", "001110000", "000100101", "100100100", "001100100",
        "100001001", "001001001", "101001000", "000011001", "100011000", "001011000", "000001101", "100001100", "001001100", "000011100",
        "100000011", "001000011", "101000010", "000010011", "100010010", "001010010", "000000111", "100000110", "001000110", "000010110",
        "110000001", "011000001", "111000000", "010010001", "110010000", "011010000", "010000101", "110000100", "011000100", "010101000",
        "010100010", "010001010", "000101010", "010010100",
    ]

    private static func code39(_ value: String) -> [Bool]? {
        guard !value.isEmpty, !value.contains("*") else { return nil }
        var result: [Bool] = []
        for letter in "*" + value + "*" {
            guard let index = code39Letters.firstIndex(of: letter) else { return nil }
            if !result.isEmpty { result.append(false) }
            for (place, size) in code39Wide[index].enumerated() {
                result += Array(repeating: place.isMultiple(of: 2), count: size == "1" ? 3 : 1)
            }
        }
        return result
    }

    private static let two5 = ["00110", "10001", "01001", "11000", "00101", "10100", "01100", "00011", "10010", "01010"]

    private static func itf(_ value: String) -> [Bool]? {
        let d = value.compactMap { $0.isASCII ? $0.wholeNumberValue : nil }
        guard d.count == value.count, !d.isEmpty, d.count.isMultiple(of: 2) else { return nil }
        var result = bits("1010")
        for pair in stride(from: 0, to: d.count, by: 2) {
            for (bar, space) in zip(two5[d[pair]], two5[d[pair + 1]]) {
                result += Array(repeating: true, count: bar == "1" ? 3 : 1) + Array(repeating: false, count: space == "1" ? 3 : 1)
            }
        }
        return result + bits("11101")
    }
}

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
    nonisolated init?(hexString: String) {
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
extension Notification.Name {
    nonisolated static let h2SharedTelemetryChanged = Notification.Name("h2SharedTelemetryChanged")
}

