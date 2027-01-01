import SwiftUI
import CryptoKit
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Core Transaction & Budget Enums

enum TransactionType: String, CaseIterable, Identifiable, Codable, Sendable {
    case expense = "Expense"
    case income = "Income"

    var id: String { rawValue }
}

enum PaymentMethod: String, CaseIterable, Identifiable, Codable, Sendable {
    case applePay = "Apple Pay"
    case card = "Card"
    case debit = "Debit"
    case cash = "Cash"
    case eTransfer = "e-Transfer"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .applePay: return "applelogo"
        case .card: return "creditcard.fill"
        case .debit: return "banknote.fill"
        case .cash: return "dollarsign.circle.fill"
        case .eTransfer: return "arrow.left.arrow.right.circle.fill"
        }
    }
}

struct SupportedCurrency: RawRepresentable, Hashable, Identifiable, Codable, Sendable {
    let rawValue: String

    var id: String { rawValue }

    init(rawValue: String) {
        let cleaned = rawValue.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        self.rawValue = cleaned.isEmpty ? "CAD" : cleaned
    }

    static let usd = SupportedCurrency(rawValue: "USD")
    static let cad = SupportedCurrency(rawValue: "CAD")
    static let omr = SupportedCurrency(rawValue: "OMR")
    static let eur = SupportedCurrency(rawValue: "EUR")
    static let gbp = SupportedCurrency(rawValue: "GBP")

    /// Pinned favorite currencies displayed first across all pickers.
    static let pinned: [SupportedCurrency] = [.usd, .cad, .omr]

    /// Complete world ISO-4217 currencies with USD, CAD, and OMR pinned at the top.
    static let allCases: [SupportedCurrency] = {
        let pinnedCodes = Set(pinned.map(\.rawValue))
        let isoCodes: [String]
        if #available(iOS 16, macOS 13, watchOS 9, tvOS 16, *) {
            isoCodes = Locale.Currency.isoCurrencies.map(\.identifier)
        } else {
            isoCodes = Locale.commonISOCurrencyCodes
        }
        let uniqueCodes = Set(isoCodes.map { $0.uppercased() }).subtracting(pinnedCodes)
        let sortedOthers = uniqueCodes.sorted().map { SupportedCurrency(rawValue: $0) }
        return pinned + sortedOthers
    }()

    static var worldCurrencies: [SupportedCurrency] {
        let pinnedCodes = Set(pinned.map(\.rawValue))
        return allCases.filter { !pinnedCodes.contains($0.rawValue) }
    }

    var code: String { rawValue }

    var displayName: String {
        Locale(identifier: "en_US").localizedString(forCurrencyCode: rawValue) ?? rawValue
    }

    var flagEmoji: String {
        switch rawValue {
        case "USD": return "🇺🇸"
        case "CAD": return "🇨🇦"
        case "OMR": return "🇴🇲"
        case "EUR": return "🇪🇺"
        case "GBP": return "🇬🇧"
        case "AED": return "🇦🇪"
        case "SAR": return "🇸🇦"
        case "KWD": return "🇰🇼"
        case "BHD": return "🇧🇭"
        case "QAR": return "🇶🇦"
        case "JPY": return "🇯🇵"
        case "CNY": return "🇨🇳"
        case "INR": return "🇮🇳"
        case "AUD": return "🇦🇺"
        case "CHF": return "🇨🇭"
        case "NZD": return "🇳🇿"
        case "SGD": return "🇸🇬"
        case "MXN": return "🇲🇽"
        case "BRL": return "🇧🇷"
        case "KRW": return "🇰🇷"
        case "TRY": return "🇹🇷"
        case "EGP": return "🇪🇬"
        default: return "💱"
        }
    }

    var localeIdentifier: String {
        switch rawValue {
        case "CAD": return "en_CA"
        case "USD": return "en_US"
        case "EUR": return "en_IE"
        case "GBP": return "en_GB"
        default: return "en_US@currency=\(rawValue)"
        }
    }

    var symbolPrefix: String {
        switch rawValue {
        case "CAD": return "CA$"
        case "USD": return "US$"
        case "OMR": return "﷼"
        case "EUR": return "€"
        case "GBP": return "£"
        default:
            let formatter = NumberFormatter()
            formatter.numberStyle = .currency
            formatter.locale = Locale(identifier: "en_US@currency=\(rawValue)")
            formatter.currencyCode = rawValue
            return formatter.currencySymbol ?? rawValue
        }
    }

    var minorUnitDecimals: Int {
        switch rawValue {
        case "OMR", "KWD", "BHD", "JOD", "TND", "LYD", "IQD":
            return 3
        case "JPY", "KRW", "VND", "CLP", "HUF", "ISK", "BIF", "DJF", "GNF", "KMF", "PYG", "RWF", "UGX", "VUV", "XAF", "XOF", "XPF":
            return 0
        default:
            return 2
        }
    }

    func roundedAmount(_ value: Double) -> Double {
        let factor = pow(10.0, Double(minorUnitDecimals))
        return (value * factor).rounded() / factor
    }

    /// Units of each currency per 1.00 CAD (Dec 22, 2026 market rates; used offline or before live rates finish syncing).
    static let fallbackRatesPerCAD: [String: Double] = [
        "CAD": 1.0,
        "USD": 0.695093,
        "OMR": 0.267261,
        "AED": 2.552726,
        "AFN": 46.245537,
        "ALL": 58.094746,
        "AMD": 248.712396,
        "ANG": 1.244215,
        "AOA": 664.402872,
        "ARS": 1131.535962,
        "AUD": 1.071411,
        "AWG": 1.244215,
        "AZN": 1.178677,
        "BAM": 1.270124,
        "BBD": 1.390184,
        "BDT": 86.886064,
        "BGN": 1.270124,
        "BHD": 0.261355,
        "BIF": 2090.194175,
        "BMD": 0.695092,
        "BND": 0.903799,
        "BOB": 8.149375,
        "BRL": 3.938985,
        "BSD": 0.695092,
        "BTN": 64.109462,
        "BWP": 10.315714,
        "BYN": 2.102783,
        "BZD": 1.390184,
        "CDF": 1606.641791,
        "CHF": 0.602256,
        "CLP": 702.600245,
        "CNY": 4.665663,
        "COP": 2373.155594,
        "CRC": 306.714734,
        "CUP": 16.682211,
        "CVE": 71.606565,
        "CZK": 15.891244,
        "DJF": 123.532469,
        "DKK": 4.848959,
        "DOP": 42.669207,
        "DZD": 97.244489,
        "EGP": 37.498216,
        "ERN": 10.426382,
        "ETB": 112.18864,
        "EUR": 0.649412,
        "FJD": 1.609803,
        "FKP": 0.543945,
        "GBP": 0.543937,
        "GEL": 1.793171,
        "GGP": 0.543945,
        "GHS": 8.370499,
        "GIP": 0.543945,
        "GMD": 51.913165,
        "GNF": 6186.794098,
        "GTQ": 5.308302,
        "GYD": 145.269906,
        "HKD": 5.440268,
        "HNL": 18.634033,
        "HRK": 4.892937,
        "HTG": 91.07022,
        "HUF": 237.459491,
        "IDR": 12787.558203,
        "ILS": 2.310635,
        "IMP": 0.543945,
        "INR": 64.10954,
        "IQD": 1050.195122,
        "IRR": 1411811.023622,
        "ISK": 88.387237,
        "JEP": 0.543945,
        "JMD": 109.508848,
        "JOD": 0.49282,
        "JPY": 112.399213,
        "KES": 90.488143,
        "KGS": 60.69031,
        "KHR": 2832.763158,
        "KMF": 319.48597,
        "KRW": 926.161056,
        "KWD": 0.215449,
        "KYD": 0.579243,
        "KZT": 322.180378,
        "LAK": 15566.873548,
        "LBP": 62210.745729,
        "LKR": 231.189843,
        "LRD": 112.125198,
        "LSL": 12.323274,
        "LYD": 4.528893,
        "MAD": 7.181062,
        "MDL": 12.913914,
        "MGA": 3207.295158,
        "MKD": 38.2825,
        "MMK": 1454.304056,
        "MNT": 2507.425283,
        "MOP": 5.604418,
        "MRU": 28.45493,
        "MUR": 32.807158,
        "MVR": 10.708427,
        "MWK": 1209.688663,
        "MXN": 13.877787,
        "MYR": 2.905954,
        "MZN": 44.333309,
        "NAD": 12.323274,
        "NGN": 963.419371,
        "NIO": 25.515813,
        "NOK": 6.921654,
        "NPR": 102.575139,
        "NZD": 1.295069,
        "PAB": 0.695092,
        "PEN": 2.411255,
        "PGK": 3.159014,
        "PHP": 44.610132,
        "PKR": 192.305396,
        "PLN": 2.872713,
        "PYG": 4331.113172,
        "QAR": 2.530135,
        "RON": 3.467195,
        "RSD": 76.463453,
        "RUB": 57.570675,
        "RWF": 1063.196217,
        "SAR": 2.606595,
        "SBD": 5.701732,
        "SCR": 10.118469,
        "SDG": 310.216138,
        "SEK": 7.305206,
        "SGD": 0.9038,
        "SHP": 0.543945,
        "SLE": 15.974867,
        "SLL": 15974.75646,
        "SOS": 396.482505,
        "SRD": 26.06101,
        "SSP": 4164.162362,
        "STN": 15.910405,
        "SYP": 84.337318,
        "SZL": 12.323274,
        "THB": 23.728568,
        "TJS": 6.441762,
        "TMT": 2.428026,
        "TND": 2.150488,
        "TOP": 1.685276,
        "TRY": 35.766288,
        "TTD": 4.698037,
        "TWD": 22.946277,
        "TZS": 1926.298396,
        "UAH": 31.382686,
        "UGX": 2937.622367,
        "UYU": 28.887217,
        "UZS": 8329.48447,
        "VES": 659.270957,
        "VND": 18134.039015,
        "VUV": 85.734719,
        "WST": 1.960504,
        "XAF": 425.981293,
        "XCD": 1.876749,
        "XCG": 1.244215,
        "XOF": 425.981293,
        "XPF": 77.494713,
        "YER": 163.91048,
        "ZAR": 12.323217,
        "ZMW": 15.497934,
        "ZWL": 18.314252
    ]

    /// Units of `self` per 1.00 CAD (e.g., 1 CAD = 0.6951 USD, 1 CAD = 0.2673 OMR).
    var ratePerCAD: Double {
        if rawValue == "CAD" { return 1.0 }
        if let live = H2FXRateCache.shared.rate(for: rawValue), live > 0 {
            return live
        }
        return Self.fallbackRatesPerCAD[rawValue] ?? 1.0
    }

    /// Units of CAD per 1.00 `self` (e.g., 1 USD = 1.4387 CAD, 1 OMR = 3.7417 CAD).
    var cadPerUnit: Double {
        let r = ratePerCAD
        guard r > 0 else { return 1.0 }
        return 1.0 / r
    }

    static var fxRateSourceLabel: String {
        H2FXRateCache.shared.hasLiveRates ? "Live CAD FX" : "CAD Market FX"
    }

    static var lastFXSyncDescription: String {
        if let updated = H2FXRateCache.shared.lastUpdatedDate {
            let fmt = RelativeDateTimeFormatter()
            fmt.unitsStyle = .abbreviated
            return "Live CAD FX • \(fmt.localizedString(for: updated, relativeTo: Date()))"
        }
        return "CAD FX Benchmark"
    }

    static func exchangeRate(from source: SupportedCurrency, to target: SupportedCurrency) -> Double {
        if source == target { return 1.0 }
        let fromRate = source.ratePerCAD
        let toRate = target.ratePerCAD
        guard fromRate > 0, toRate > 0 else { return 1.0 }
        return toRate / fromRate
    }

    static func formattedExchangeRate(from source: SupportedCurrency, to target: SupportedCurrency) -> String {
        let rate = exchangeRate(from: source, to: target)
        let decimals: Int
        if rate >= 100 {
            decimals = 0
        } else if rate >= 10 {
            decimals = 2
        } else if rate >= 1 {
            decimals = 3
        } else {
            decimals = 4
        }
        return String(format: "%.\(decimals)f %@", rate, target.rawValue)
    }

    func convert(_ amount: Double, to target: SupportedCurrency) -> Double {
        if self == target { return amount }
        let converted = amount * Self.exchangeRate(from: self, to: target)
        return target.roundedAmount(converted)
    }

    @discardableResult
    static func refreshLiveRates() async -> Bool {
        // Primary: ExchangeRate-API CAD base (includes USD, OMR, and 160+ world currencies)
        if let primaryURL = URL(string: "https://open.er-api.com/v6/latest/CAD") {
            var request = URLRequest(url: primaryURL)
            request.timeoutInterval = 6.0
            if let (data, response) = try? await URLSession.shared.data(for: request),
               let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
               let decoded = try? JSONDecoder().decode(H2OpenExchangeRatesResponse.self, from: data),
               let rawRates = decoded.rates, !rawRates.isEmpty {
                var normalized: [String: Double] = ["CAD": 1.0]
                for (code, value) in rawRates where value > 0 {
                    normalized[code.uppercased()] = value
                }
                H2FXRateCache.shared.update(rates: normalized)
                return true
            }
        }

        // Backup: Currency-API CAD CDN endpoint (lowercase codes mapped to uppercase)
        if let backupURL = URL(string: "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/cad.json") {
            var request = URLRequest(url: backupURL)
            request.timeoutInterval = 6.0
            if let (data, response) = try? await URLSession.shared.data(for: request),
               let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
               let decoded = try? JSONDecoder().decode(H2BackupCADRatesResponse.self, from: data),
               let rawRates = decoded.cad, !rawRates.isEmpty {
                var normalized: [String: Double] = ["CAD": 1.0]
                for (code, value) in rawRates where code.count == 3 && value > 0 {
                    normalized[code.uppercased()] = value
                }
                H2FXRateCache.shared.update(rates: normalized)
                return true
            }
        }

        return false
    }
}

private struct H2OpenExchangeRatesResponse: Decodable {
    let result: String?
    let rates: [String: Double]?
}

private struct H2BackupCADRatesResponse: Decodable {
    let date: String?
    let cad: [String: Double]?
}

private final class H2FXRateCache: @unchecked Sendable {
    static let shared = H2FXRateCache()
    private let lock = NSLock()
    private let storageKey = "h2_live_fx_rates_cad_v2"
    private let updatedAtKey = "h2_live_fx_updated_at_cad_v2"
    private var cachedRates: [String: Double]?
    private var cachedUpdatedAt: Date?

    func rate(for code: String) -> Double? {
        lock.lock()
        defer { lock.unlock() }
        if cachedRates == nil {
            cachedRates = UserDefaults.standard.dictionary(forKey: storageKey) as? [String: Double] ?? [:]
        }
        return cachedRates?[code]
    }

    func update(rates: [String: Double]) {
        let now = Date()
        lock.lock()
        cachedRates = rates
        cachedUpdatedAt = now
        lock.unlock()
        UserDefaults.standard.set(rates, forKey: storageKey)
        UserDefaults.standard.set(now, forKey: updatedAtKey)
    }

    var hasLiveRates: Bool {
        lock.lock()
        defer { lock.unlock() }
        if cachedRates == nil {
            cachedRates = UserDefaults.standard.dictionary(forKey: storageKey) as? [String: Double] ?? [:]
        }
        return !(cachedRates?.isEmpty ?? true)
    }

    var lastUpdatedDate: Date? {
        lock.lock()
        defer { lock.unlock() }
        if cachedUpdatedAt == nil {
            cachedUpdatedAt = UserDefaults.standard.object(forKey: updatedAtKey) as? Date
        }
        return cachedUpdatedAt
    }
}

// MARK: - Multi-User Authentication, Family & Business Mode Models

enum WorkspaceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case personal = "Personal"
    case family = "Family"
    case business = "Business"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .personal: return "person.crop.circle.fill"
        case .family: return "person.2.circle.fill"
        case .business: return "building.2.crop.circle.fill"
        }
    }

    var badgeColorHex: String {
        switch self {
        case .personal: return "9333EA"
        case .family: return "EC4899"
        case .business: return "0EA5E9"
        }
    }
}

enum AccountRole: String, CaseIterable, Identifiable, Codable, Sendable {
    case owner = "Owner"
    case personal = "Personal"
    case spouse = "Spouse / Partner"
    case kid = "Kid / Teen"
    case parent = "Parent"
    case roommate = "Roommate"
    case boss = "Boss / Executive"
    case manager = "Finance Manager"
    case employee = "Employee"

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "Personal"
        self = AccountRole(rawValue: raw) ?? .personal
    }

    var isKidMode: Bool { self == .kid }
    var isBusinessRole: Bool { self == .boss || self == .manager || self == .employee }
    var isEmployeeRestrictedMode: Bool { self == .employee }
    var canApproveExpenses: Bool { self == .owner || self == .boss || self == .manager }
    var canManageBusinessOps: Bool { self == .owner || self == .boss || self == .manager }

    var canManageDebtsAndBlueprint: Bool {
        self == .owner || self == .personal || self == .spouse || self == .boss || self == .manager
    }

    var defaultWorkspaceMode: WorkspaceMode {
        switch self {
        case .boss, .manager, .employee: return .business
        case .spouse, .kid, .parent, .roommate: return .family
        case .owner, .personal: return .personal
        }
    }

    var iconName: String {
        switch self {
        case .owner: return "crown.fill"
        case .personal: return "person.crop.circle.fill"
        case .spouse: return "heart.circle.fill"
        case .kid: return "figure.and.child.holdinghands"
        case .parent: return "figure.2.and.child.holdinghands"
        case .roommate: return "person.2.fill"
        case .boss: return "briefcase.fill"
        case .manager: return "person.badge.shield.checkmark.fill"
        case .employee: return "person.text.rectangle.fill"
        }
    }

    var badgeColorHex: String {
        switch self {
        case .owner: return "7C3AED"
        case .personal: return "9333EA"
        case .spouse: return "EC4899"
        case .kid: return "10B981"
        case .parent: return "F472B6"
        case .roommate: return "3B82F6"
        case .boss: return "0EA5E9"
        case .manager: return "F59E0B"
        case .employee: return "14B8A6"
        }
    }
}

struct UserAccountProfile: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var username: String
    var displayName: String
    var email: String
    var passwordHash: String
    var salt: String
    var role: AccountRole
    var workspaceMode: WorkspaceMode
    var avatarEmoji: String
    var currency: SupportedCurrency
    var themeAccent: H2ThemeAccent
    var cycleStartDay: Int
    var monthlyAllowanceCap: Double?
    var isSeededWithBlueprint: Bool
    var createdAt: Date
    /// Base32 TOTP secret when two-factor authentication is on (nil = off).
    var twoFactorSecret: String?
    /// Hashes of unused single-use recovery codes (see `RecoveryCodes`).
    var recoveryCodeHashes: [String]
    /// Lets the device owner (Face ID / passcode) reset a forgotten password on this device.
    var allowsDeviceOwnerPasswordReset: Bool
    var passwordChangedAt: Date?

    var isTwoFactorEnabled: Bool { !(twoFactorSecret ?? "").isEmpty }

    enum CodingKeys: String, CodingKey {
        case id, username, displayName, email, passwordHash, salt, role, workspaceMode, avatarEmoji, currency, themeAccent, cycleStartDay, monthlyAllowanceCap, isSeededWithBlueprint, createdAt
        case twoFactorSecret, recoveryCodeHashes, allowsDeviceOwnerPasswordReset, passwordChangedAt
    }

    init(
        id: UUID = UUID(),
        username: String,
        displayName: String,
        email: String = "",
        passwordHash: String = "",
        salt: String = UUID().uuidString,
        role: AccountRole = .personal,
        workspaceMode: WorkspaceMode? = nil,
        avatarEmoji: String = "👑",
        currency: SupportedCurrency = .cad,
        themeAccent: H2ThemeAccent = .royalPurple,
        cycleStartDay: Int = 1,
        monthlyAllowanceCap: Double? = nil,
        isSeededWithBlueprint: Bool = false,
        createdAt: Date = Date(),
        twoFactorSecret: String? = nil,
        recoveryCodeHashes: [String] = [],
        allowsDeviceOwnerPasswordReset: Bool = true,
        passwordChangedAt: Date? = nil
    ) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.email = email
        self.passwordHash = passwordHash
        self.salt = salt
        self.role = role
        self.workspaceMode = workspaceMode ?? role.defaultWorkspaceMode
        self.avatarEmoji = avatarEmoji
        self.currency = currency
        self.themeAccent = themeAccent
        self.cycleStartDay = cycleStartDay
        self.monthlyAllowanceCap = monthlyAllowanceCap
        self.isSeededWithBlueprint = isSeededWithBlueprint
        self.createdAt = createdAt
        self.twoFactorSecret = twoFactorSecret
        self.recoveryCodeHashes = recoveryCodeHashes
        self.allowsDeviceOwnerPasswordReset = allowsDeviceOwnerPasswordReset
        self.passwordChangedAt = passwordChangedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        username = try c.decode(String.self, forKey: .username)
        displayName = try c.decode(String.self, forKey: .displayName)
        email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
        passwordHash = try c.decodeIfPresent(String.self, forKey: .passwordHash) ?? ""
        salt = try c.decodeIfPresent(String.self, forKey: .salt) ?? UUID().uuidString
        let decodedRole = try c.decodeIfPresent(AccountRole.self, forKey: .role) ?? .personal
        role = decodedRole
        workspaceMode = try c.decodeIfPresent(WorkspaceMode.self, forKey: .workspaceMode) ?? decodedRole.defaultWorkspaceMode
        avatarEmoji = try c.decodeIfPresent(String.self, forKey: .avatarEmoji) ?? "👑"
        currency = try c.decodeIfPresent(SupportedCurrency.self, forKey: .currency) ?? .cad
        themeAccent = try c.decodeIfPresent(H2ThemeAccent.self, forKey: .themeAccent) ?? .royalPurple
        cycleStartDay = try c.decodeIfPresent(Int.self, forKey: .cycleStartDay) ?? 1
        monthlyAllowanceCap = try c.decodeIfPresent(Double.self, forKey: .monthlyAllowanceCap)
        isSeededWithBlueprint = try c.decodeIfPresent(Bool.self, forKey: .isSeededWithBlueprint) ?? false
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        twoFactorSecret = try c.decodeIfPresent(String.self, forKey: .twoFactorSecret)
        recoveryCodeHashes = try c.decodeIfPresent([String].self, forKey: .recoveryCodeHashes) ?? []
        allowsDeviceOwnerPasswordReset = try c.decodeIfPresent(Bool.self, forKey: .allowsDeviceOwnerPasswordReset) ?? true
        passwordChangedAt = try c.decodeIfPresent(Date.self, forKey: .passwordChangedAt)
    }

    /// PBKDF2-SHA512 (see `PasswordHasher`). Legacy SHA-256 hashes still verify and are upgraded at sign-in.
    static func hashPassword(_ password: String, salt: String) -> String {
        PasswordHasher.hash(password, salt: salt)
    }

    func verifyPassword(_ password: String) -> Bool {
        if passwordHash.isEmpty { return true }
        return PasswordHasher.verify(password, salt: salt, stored: passwordHash)
    }

    var hasModernPasswordHash: Bool { PasswordHasher.isModern(passwordHash) }
}

// MARK: - Business Team, Expense Approvals & Invoicing Models

struct BusinessTeamMember: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var department: String
    var role: AccountRole
    var avatarEmoji: String
    var monthlySpendLimit: Double
    var spentThisMonth: Double
    var pinCode: String
    var linkedAccountId: UUID?
    var colorHex: String

    init(
        id: UUID = UUID(),
        name: String,
        department: String = "Operations",
        role: AccountRole = .employee,
        avatarEmoji: String = "💼",
        monthlySpendLimit: Double = 1000.0,
        spentThisMonth: Double = 0.0,
        pinCode: String = "1234",
        linkedAccountId: UUID? = nil,
        colorHex: String = "0EA5E9"
    ) {
        self.id = id
        self.name = name
        self.department = department
        self.role = role
        self.avatarEmoji = avatarEmoji
        self.monthlySpendLimit = monthlySpendLimit
        self.spentThisMonth = spentThisMonth
        self.pinCode = pinCode
        self.linkedAccountId = linkedAccountId
        self.colorHex = colorHex
    }

    var remainingLimit: Double {
        max(0, monthlySpendLimit - spentThisMonth)
    }

    var limitProgress: Double {
        guard monthlySpendLimit > 0 else { return 0 }
        return min(max(spentThisMonth / monthlySpendLimit, 0), 1.0)
    }

    var color: Color {
        Color(hex: colorHex) ?? H2Theme.royalPurple
    }
}

enum ExpenseClaimStatus: String, CaseIterable, Identifiable, Codable, Sendable {
    case pending = "Pending"
    case approved = "Approved"
    case rejected = "Rejected"

    var id: String { rawValue }
}

struct BusinessExpenseClaim: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var memberId: UUID?
    var submitterName: String
    var department: String
    var title: String
    var merchant: String
    var amount: Double
    var taxAmount: Double
    var categoryName: String
    var submittedAt: Date
    var notes: String?
    var status: ExpenseClaimStatus
    var reviewedByName: String?
    var reviewedAt: Date?
    var linkedTransactionId: UUID?

    init(
        id: UUID = UUID(),
        memberId: UUID? = nil,
        submitterName: String,
        department: String = "Operations",
        title: String,
        merchant: String = "",
        amount: Double,
        taxAmount: Double = 0.0,
        categoryName: String = "Operations",
        submittedAt: Date = Date(),
        notes: String? = nil,
        status: ExpenseClaimStatus = .pending,
        reviewedByName: String? = nil,
        reviewedAt: Date? = nil,
        linkedTransactionId: UUID? = nil
    ) {
        self.id = id
        self.memberId = memberId
        self.submitterName = submitterName
        self.department = department
        self.title = title
        self.merchant = merchant
        self.amount = amount
        self.taxAmount = taxAmount
        self.categoryName = categoryName
        self.submittedAt = submittedAt
        self.notes = notes
        self.status = status
        self.reviewedByName = reviewedByName
        self.reviewedAt = reviewedAt
        self.linkedTransactionId = linkedTransactionId
    }
}

enum BusinessInvoiceStatus: String, CaseIterable, Identifiable, Codable, Sendable {
    case draft = "Draft"
    case sent = "Sent"
    case paid = "Paid"
    case overdue = "Overdue"

    var id: String { rawValue }
}

struct BusinessInvoice: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var invoiceNumber: String
    var clientName: String
    var projectTitle: String
    var subtotalAmount: Double
    var taxRatePercent: Double
    var issueDate: Date
    var dueDate: Date
    var status: BusinessInvoiceStatus
    var notes: String?
    var linkedTransactionId: UUID?

    init(
        id: UUID = UUID(),
        invoiceNumber: String,
        clientName: String,
        projectTitle: String,
        subtotalAmount: Double,
        taxRatePercent: Double = 5.0,
        issueDate: Date = Date(),
        dueDate: Date = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date(),
        status: BusinessInvoiceStatus = .sent,
        notes: String? = nil,
        linkedTransactionId: UUID? = nil
    ) {
        self.id = id
        self.invoiceNumber = invoiceNumber
        self.clientName = clientName
        self.projectTitle = projectTitle
        self.subtotalAmount = subtotalAmount
        self.taxRatePercent = taxRatePercent
        self.issueDate = issueDate
        self.dueDate = dueDate
        self.status = status
        self.notes = notes
        self.linkedTransactionId = linkedTransactionId
    }

    var taxAmount: Double {
        subtotalAmount * max(0, taxRatePercent) / 100.0
    }

    var totalWithTax: Double {
        subtotalAmount + taxAmount
    }
}

struct FamilyMember: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var role: AccountRole
    var avatarEmoji: String
    var monthlyAllowance: Double
    var spentThisMonth: Double
    var pinCode: String
    var linkedAccountId: UUID?
    var colorHex: String

    init(
        id: UUID = UUID(),
        name: String,
        role: AccountRole = .spouse,
        avatarEmoji: String = "💜",
        monthlyAllowance: Double = 250.0,
        spentThisMonth: Double = 0.0,
        pinCode: String = "1234",
        linkedAccountId: UUID? = nil,
        colorHex: String = "A855F7"
    ) {
        self.id = id
        self.name = name
        self.role = role
        self.avatarEmoji = avatarEmoji
        self.monthlyAllowance = monthlyAllowance
        self.spentThisMonth = spentThisMonth
        self.pinCode = pinCode
        self.linkedAccountId = linkedAccountId
        self.colorHex = colorHex
    }

    var remainingAllowance: Double {
        max(0, monthlyAllowance - spentThisMonth)
    }

    var allowanceProgress: Double {
        guard monthlyAllowance > 0 else { return 0 }
        return min(max(spentThisMonth / monthlyAllowance, 0), 1.0)
    }

    var color: Color {
        Color(hex: colorHex) ?? H2Theme.royalPurple
    }
}

struct BillSplitShare: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var memberId: UUID
    var memberName: String
    var shareAmount: Double
    var isPaid: Bool

    init(id: UUID = UUID(), memberId: UUID = UUID(), memberName: String, shareAmount: Double, isPaid: Bool = false) {
        self.id = id
        self.memberId = memberId
        self.memberName = memberName
        self.shareAmount = shareAmount
        self.isPaid = isPaid
    }
}

struct SharedBillSplit: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var title: String
    var totalAmount: Double
    var paidByName: String
    var date: Date
    var categoryName: String
    var notes: String?
    var shares: [BillSplitShare]
    var linkedTransactionId: UUID?

    init(
        id: UUID = UUID(),
        title: String,
        totalAmount: Double,
        paidByName: String = "You",
        date: Date = Date(),
        categoryName: String = "Shared Bill",
        notes: String? = nil,
        shares: [BillSplitShare] = [],
        linkedTransactionId: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.totalAmount = totalAmount
        self.paidByName = paidByName
        self.date = date
        self.categoryName = categoryName
        self.notes = notes
        self.shares = shares
        self.linkedTransactionId = linkedTransactionId
    }

    var outstandingAmount: Double {
        shares.filter { !$0.isPaid }.reduce(0) { $0 + $1.shareAmount }
    }

    var isFullySettled: Bool {
        shares.allSatisfy { $0.isPaid }
    }
}

// MARK: - Wallet, Cards, Apple Pay & Bank Connections

enum TransactionSourceChannel: String, CaseIterable, Identifiable, Codable, Sendable {
    case manual = "Manual Entry"
    case applePay = "Apple Pay Tap"
    case bankFeed = "Bank Feed"
    case statementImport = "Bank Statement"
    case receiptOCR = "Receipt Scan"
    case widget = "Widget / Siri"
    case split = "Family Split"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .manual: return "square.and.pencil"
        case .applePay: return "applelogo"
        case .bankFeed: return "building.columns.fill"
        case .statementImport: return "doc.text.fill"
        case .receiptOCR: return "doc.text.viewfinder"
        case .widget: return "apps.iphone"
        case .split: return "person.2.fill"
        }
    }

    var shortBadge: String {
        switch self {
        case .manual: return "Manual"
        case .applePay: return "Apple Pay"
        case .bankFeed: return "Bank Sync"
        case .statementImport: return "Statement"
        case .receiptOCR: return "OCR"
        case .widget: return "Shortcut"
        case .split: return "Split"
        }
    }
}

enum BankConnectionProvider: String, CaseIterable, Identifiable, Codable, Sendable {
    case openBanking = "Open Banking / Plaid"
    case flinksCanada = "Flinks Canada"
    case omanOpenBanking = "CBO / Oman Open Banking"
    case statementUpload = "CSV / OFX Statement"
    case customAPI = "Custom JSON Webhook"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .openBanking: return "building.columns.circle.fill"
        case .flinksCanada: return "leaf.circle.fill"
        case .omanOpenBanking: return "globe.europe.africa.fill"
        case .statementUpload: return "doc.badge.plus"
        case .customAPI: return "network"
        }
    }
}

enum BankAccountType: String, CaseIterable, Identifiable, Codable, Sendable {
    case checking = "Checking"
    case savings = "Savings"
    case credit = "Credit Card"
    case lineOfCredit = "Line of Credit"
    case investment = "Investment"

    var id: String { rawValue }

    var isCreditLiability: Bool { self == .credit || self == .lineOfCredit }
}

struct BankConnection: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var institutionName: String
    var accountNickname: String
    var accountType: BankAccountType
    var accountMask: String
    var provider: BankConnectionProvider
    var currencyCode: String
    var currentBalance: Double
    var availableBalance: Double?
    var routingHint: String?
    var endpointURLString: String?
    var lastSyncedAt: Date?
    var isAutoSyncEnabled: Bool
    var linkedCardId: UUID?
    var accentHex: String
    var isPinned: Bool
    var useCount: Int
    var lastUsedAt: Date?
    var institutionPhone: String?

    enum CodingKeys: String, CodingKey {
        case id, institutionName, accountNickname, accountType, accountMask, provider, currencyCode, currentBalance, availableBalance, routingHint, endpointURLString, lastSyncedAt, isAutoSyncEnabled, linkedCardId, accentHex, isPinned, useCount, lastUsedAt, institutionPhone
    }

    init(
        id: UUID = UUID(),
        institutionName: String,
        accountNickname: String,
        accountType: BankAccountType = .checking,
        accountMask: String = "0000",
        provider: BankConnectionProvider = .openBanking,
        currencyCode: String = "CAD",
        currentBalance: Double = 0.0,
        availableBalance: Double? = nil,
        routingHint: String? = nil,
        endpointURLString: String? = nil,
        lastSyncedAt: Date? = Date(),
        isAutoSyncEnabled: Bool = true,
        linkedCardId: UUID? = nil,
        accentHex: String = "7C3AED",
        isPinned: Bool = false,
        useCount: Int = 0,
        lastUsedAt: Date? = nil,
        institutionPhone: String? = nil
    ) {
        self.id = id
        self.institutionName = institutionName
        self.accountNickname = accountNickname
        self.accountType = accountType
        self.accountMask = accountMask
        self.provider = provider
        self.currencyCode = currencyCode
        self.currentBalance = currentBalance
        self.availableBalance = availableBalance
        self.routingHint = routingHint
        self.endpointURLString = endpointURLString
        self.lastSyncedAt = lastSyncedAt
        self.isAutoSyncEnabled = isAutoSyncEnabled
        self.linkedCardId = linkedCardId
        self.accentHex = accentHex
        self.isPinned = isPinned
        self.useCount = useCount
        self.lastUsedAt = lastUsedAt
        self.institutionPhone = institutionPhone
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        institutionName = try container.decode(String.self, forKey: .institutionName)
        accountNickname = try container.decodeIfPresent(String.self, forKey: .accountNickname) ?? institutionName
        accountType = try container.decodeIfPresent(BankAccountType.self, forKey: .accountType) ?? .checking
        accountMask = try container.decodeIfPresent(String.self, forKey: .accountMask) ?? "0000"
        provider = try container.decodeIfPresent(BankConnectionProvider.self, forKey: .provider) ?? .openBanking
        currencyCode = try container.decodeIfPresent(String.self, forKey: .currencyCode) ?? "CAD"
        currentBalance = try container.decodeIfPresent(Double.self, forKey: .currentBalance) ?? 0.0
        availableBalance = try container.decodeIfPresent(Double.self, forKey: .availableBalance)
        routingHint = try container.decodeIfPresent(String.self, forKey: .routingHint)
        endpointURLString = try container.decodeIfPresent(String.self, forKey: .endpointURLString)
        lastSyncedAt = try container.decodeIfPresent(Date.self, forKey: .lastSyncedAt)
        isAutoSyncEnabled = try container.decodeIfPresent(Bool.self, forKey: .isAutoSyncEnabled) ?? true
        linkedCardId = try container.decodeIfPresent(UUID.self, forKey: .linkedCardId)
        accentHex = try container.decodeIfPresent(String.self, forKey: .accentHex) ?? "7C3AED"
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        useCount = try container.decodeIfPresent(Int.self, forKey: .useCount) ?? 0
        lastUsedAt = try container.decodeIfPresent(Date.self, forKey: .lastUsedAt)
        institutionPhone = try container.decodeIfPresent(String.self, forKey: .institutionPhone)
    }

    var color: Color {
        Color(hex: accentHex) ?? H2Theme.royalPurple
    }
}

enum CardNetwork: String, CaseIterable, Identifiable, Codable, Sendable {
    case visa = "Visa"
    case mastercard = "Mastercard"
    case amex = "Amex"
    case interacDebit = "Interac Debit"
    case appleCash = "Apple Cash"
    case cash = "Cash Wallet"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .visa, .mastercard, .amex: return "creditcard.fill"
        case .interacDebit: return "building.columns.fill"
        case .appleCash: return "applelogo"
        case .cash: return "banknote.fill"
        }
    }
}

enum WalletSortMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case smartMostUsed = "Most Used First"
    case customOrder = "Custom Order"
    case availableBalance = "Balance / Limit"
    case alphabetical = "A–Z"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .smartMostUsed: return "flame.fill"
        case .customOrder: return "line.3.horizontal"
        case .availableBalance: return "dollarsign.circle.fill"
        case .alphabetical: return "textformat.abc"
        }
    }
}

enum CardVisualFinish: String, CaseIterable, Identifiable, Codable, Sendable {
    case gloss = "Gloss"
    case matte = "Matte"
    case metallic = "Brushed Metal"
    case holographic = "Holographic"
    case aurora = "Aurora Mesh"
    case carbon = "Carbon"
    case minimal = "Minimal"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .gloss: return "sparkles"
        case .matte: return "square.fill"
        case .metallic: return "rectangle.fill.on.rectangle.angled.fill"
        case .holographic: return "rainbow"
        case .aurora: return "circle.hexagongrid.fill"
        case .carbon: return "checkerboard.rectangle"
        case .minimal: return "minus.square"
        }
    }
}

enum CardFontStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case rounded = "Rounded"
    case embossedMono = "Embossed Mono"
    case serif = "Classic Serif"
    case clean = "Clean Sans"

    var id: String { rawValue }

    var design: Font.Design {
        switch self {
        case .rounded: return .rounded
        case .embossedMono: return .monospaced
        case .serif: return .serif
        case .clean: return .default
        }
    }

    var icon: String {
        switch self {
        case .rounded: return "textformat"
        case .embossedMono: return "number"
        case .serif: return "textformat.alt"
        case .clean: return "character"
        }
    }
}

enum CardChipStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case goldEMV = "Gold Chip"
    case silverEMV = "Silver Chip"
    case obsidianEMV = "Obsidian Chip"
    case none = "No Chip"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .goldEMV, .silverEMV: return "cpu.fill"
        case .obsidianEMV: return "memorychip.fill"
        case .none: return "minus.circle"
        }
    }
}

struct CardDesignPreset: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let startHex: String
    let endHex: String
    let finish: CardVisualFinish
    let textHex: String

    static let presets: [CardDesignPreset] = [
        CardDesignPreset(id: "royal", name: "Royal Purple", startHex: "7C3AED", endHex: "1E0B38", finish: .gloss, textHex: "FFFFFF"),
        CardDesignPreset(id: "obsidian", name: "Obsidian Matte", startHex: "27272A", endHex: "09090B", finish: .matte, textHex: "FFFFFF"),
        CardDesignPreset(id: "titanium", name: "Titanium", startHex: "94A3B8", endHex: "334155", finish: .metallic, textHex: "FFFFFF"),
        CardDesignPreset(id: "gold", name: "Champagne Gold", startHex: "EAB308", endHex: "78350F", finish: .metallic, textHex: "FEF3C7"),
        CardDesignPreset(id: "bronze", name: "Bronze Cent", startHex: "C27849", endHex: "4A2511", finish: .metallic, textHex: "FFF7ED"),
        CardDesignPreset(id: "cobalt", name: "Cobalt Ocean", startHex: "2563EB", endHex: "0F172A", finish: .aurora, textHex: "FFFFFF"),
        CardDesignPreset(id: "emerald", name: "Emerald Mint", startHex: "10B981", endHex: "064E3B", finish: .gloss, textHex: "FFFFFF"),
        CardDesignPreset(id: "crimson", name: "Crimson Red", startHex: "E11D48", endHex: "4C0519", finish: .gloss, textHex: "FFFFFF"),
        CardDesignPreset(id: "holo", name: "Cyber Holo", startHex: "8B5CF6", endHex: "06B6D4", finish: .holographic, textHex: "FFFFFF"),
        CardDesignPreset(id: "sunset", name: "Sunset Coral", startHex: "F97316", endHex: "7C2D12", finish: .aurora, textHex: "FFFFFF"),
        CardDesignPreset(id: "rose", name: "Rose Quartz", startHex: "EC4899", endHex: "500724", finish: .gloss, textHex: "FFFFFF"),
        CardDesignPreset(id: "carbon", name: "Carbon Stealth", startHex: "3F3F46", endHex: "18181B", finish: .carbon, textHex: "FFFFFF"),
        CardDesignPreset(id: "frost", name: "Silver Frost", startHex: "E2E8F0", endHex: "94A3B8", finish: .minimal, textHex: "0F172A")
    ]

    static let symbolChoices: [String] = [
        "creditcard.fill", "sparkles", "airplane", "star.fill", "bolt.fill",
        "crown.fill", "leaf.fill", "flame.fill", "cart.fill", "cup.and.saucer.fill",
        "popcorn.fill", "fuelpump.fill", "gamecontroller.fill", "dumbbell.fill",
        "gift.fill", "ticket.fill", "cross.case.fill", "shield.fill"
    ]

    static let emojiChoices: [String] = [
        "💳", "✨", "✈️", "☕️", "🍿", "🛒", "⛽️", "🎁",
        "🎟️", "👑", "🔥", "🌿", "💎", "🏋️", "🎮", "🐾"
    ]
}

struct WalletCard: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var nickname: String
    var issuer: String
    var network: CardNetwork
    var last4: String
    var isCredit: Bool
    var creditLimit: Double
    var currentBalance: Double
    var apr: Double
    var cashbackPercent: Double
    var isApplePayLinked: Bool
    var colorStartHex: String
    var colorEndHex: String
    var dueDayOfMonth: Int
    /// How far below zero the bank lets a debit account go (e.g. KOHO Cover / Scotiabank Overdraft).
    var overdraftLimit: Double?
    /// Rewards points (e.g. Scene+ points, Aeroplan, Amex MR).
    var rewardsPoints: Int
    /// Cashback / vault rewards balance available (e.g. KOHO Cash Back).
    var cashbackAvailable: Double
    var notes: String?
    var cardholderName: String?
    var expiryMonth: Int?
    var expiryYear: Int?
    var billingPostalCode: String?
    var supportPhone: String?
    var isPinned: Bool
    var useCount: Int
    var lastUsedAt: Date?
    var finishStyle: CardVisualFinish
    var customIcon: String?
    var customEmoji: String?
    var accentTagText: String?
    var textStyleHex: String?
    var fontStyle: CardFontStyle = .rounded
    var chipStyle: CardChipStyle = .goldEMV
    var annualFee: Double = 0
    var annualCreditsUsed: Double = 0
    var annualCreditsTotal: Double = 0
    var perksNotes: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, nickname, issuer, network, last4, isCredit, creditLimit, currentBalance, apr, cashbackPercent, isApplePayLinked, colorStartHex, colorEndHex, dueDayOfMonth, overdraftLimit, rewardsPoints, cashbackAvailable, notes, cardholderName, expiryMonth, expiryYear, billingPostalCode, supportPhone, isPinned, useCount, lastUsedAt, finishStyle, customIcon, customEmoji, accentTagText, textStyleHex, fontStyle, chipStyle, annualFee, annualCreditsUsed, annualCreditsTotal, perksNotes
    }

    init(
        id: UUID = UUID(),
        nickname: String,
        issuer: String,
        network: CardNetwork = .visa,
        last4: String = "0000",
        isCredit: Bool = true,
        creditLimit: Double = 2500.0,
        currentBalance: Double = 0.0,
        apr: Double = 20.99,
        cashbackPercent: Double = 1.5,
        isApplePayLinked: Bool = true,
        colorStartHex: String = "7C3AED",
        colorEndHex: String = "1E0B38",
        dueDayOfMonth: Int = 15,
        overdraftLimit: Double? = nil,
        rewardsPoints: Int = 0,
        cashbackAvailable: Double = 0.0,
        notes: String? = nil,
        cardholderName: String? = nil,
        expiryMonth: Int? = nil,
        expiryYear: Int? = nil,
        billingPostalCode: String? = nil,
        supportPhone: String? = nil,
        isPinned: Bool = false,
        useCount: Int = 0,
        lastUsedAt: Date? = nil,
        finishStyle: CardVisualFinish = .gloss,
        customIcon: String? = nil,
        customEmoji: String? = nil,
        accentTagText: String? = nil,
        textStyleHex: String? = nil,
        fontStyle: CardFontStyle = .rounded,
        chipStyle: CardChipStyle = .goldEMV,
        annualFee: Double = 0,
        annualCreditsUsed: Double = 0,
        annualCreditsTotal: Double = 0,
        perksNotes: String? = nil
    ) {
        self.id = id
        self.nickname = nickname
        self.issuer = issuer
        self.network = network
        self.last4 = last4
        self.isCredit = isCredit
        self.creditLimit = creditLimit
        self.currentBalance = currentBalance
        self.apr = apr
        self.cashbackPercent = cashbackPercent
        self.isApplePayLinked = isApplePayLinked
        self.colorStartHex = colorStartHex
        self.colorEndHex = colorEndHex
        self.dueDayOfMonth = dueDayOfMonth
        self.overdraftLimit = overdraftLimit
        self.rewardsPoints = rewardsPoints
        self.cashbackAvailable = cashbackAvailable
        self.notes = notes
        self.cardholderName = cardholderName
        self.expiryMonth = expiryMonth
        self.expiryYear = expiryYear
        self.billingPostalCode = billingPostalCode
        self.supportPhone = supportPhone
        self.isPinned = isPinned
        self.useCount = useCount
        self.lastUsedAt = lastUsedAt
        self.finishStyle = finishStyle
        self.customIcon = customIcon
        self.customEmoji = customEmoji
        self.accentTagText = accentTagText
        self.textStyleHex = textStyleHex
        self.fontStyle = fontStyle
        self.chipStyle = chipStyle
        self.annualFee = annualFee
        self.annualCreditsUsed = annualCreditsUsed
        self.annualCreditsTotal = annualCreditsTotal
        self.perksNotes = perksNotes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname) ?? "Card"
        issuer = try c.decodeIfPresent(String.self, forKey: .issuer) ?? ""
        network = try c.decodeIfPresent(CardNetwork.self, forKey: .network) ?? .visa
        last4 = try c.decodeIfPresent(String.self, forKey: .last4) ?? "0000"
        isCredit = try c.decodeIfPresent(Bool.self, forKey: .isCredit) ?? true
        creditLimit = try c.decodeIfPresent(Double.self, forKey: .creditLimit) ?? 0
        currentBalance = try c.decodeIfPresent(Double.self, forKey: .currentBalance) ?? 0
        apr = try c.decodeIfPresent(Double.self, forKey: .apr) ?? 0
        cashbackPercent = try c.decodeIfPresent(Double.self, forKey: .cashbackPercent) ?? 0
        isApplePayLinked = try c.decodeIfPresent(Bool.self, forKey: .isApplePayLinked) ?? false
        colorStartHex = try c.decodeIfPresent(String.self, forKey: .colorStartHex) ?? "7C3AED"
        colorEndHex = try c.decodeIfPresent(String.self, forKey: .colorEndHex) ?? "1E0B38"
        dueDayOfMonth = try c.decodeIfPresent(Int.self, forKey: .dueDayOfMonth) ?? 15
        overdraftLimit = try c.decodeIfPresent(Double.self, forKey: .overdraftLimit)
        rewardsPoints = try c.decodeIfPresent(Int.self, forKey: .rewardsPoints) ?? 0
        cashbackAvailable = try c.decodeIfPresent(Double.self, forKey: .cashbackAvailable) ?? 0
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        cardholderName = try c.decodeIfPresent(String.self, forKey: .cardholderName)
        expiryMonth = try c.decodeIfPresent(Int.self, forKey: .expiryMonth)
        expiryYear = try c.decodeIfPresent(Int.self, forKey: .expiryYear)
        billingPostalCode = try c.decodeIfPresent(String.self, forKey: .billingPostalCode)
        supportPhone = try c.decodeIfPresent(String.self, forKey: .supportPhone)
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        useCount = try c.decodeIfPresent(Int.self, forKey: .useCount) ?? 0
        lastUsedAt = try c.decodeIfPresent(Date.self, forKey: .lastUsedAt)
        finishStyle = try c.decodeIfPresent(CardVisualFinish.self, forKey: .finishStyle) ?? .gloss
        customIcon = try c.decodeIfPresent(String.self, forKey: .customIcon)
        customEmoji = try c.decodeIfPresent(String.self, forKey: .customEmoji)
        accentTagText = try c.decodeIfPresent(String.self, forKey: .accentTagText)
        textStyleHex = try c.decodeIfPresent(String.self, forKey: .textStyleHex)
        fontStyle = try c.decodeIfPresent(CardFontStyle.self, forKey: .fontStyle) ?? .rounded
        chipStyle = try c.decodeIfPresent(CardChipStyle.self, forKey: .chipStyle) ?? .goldEMV
        annualFee = try c.decodeIfPresent(Double.self, forKey: .annualFee) ?? 0
        annualCreditsUsed = try c.decodeIfPresent(Double.self, forKey: .annualCreditsUsed) ?? 0
        annualCreditsTotal = try c.decodeIfPresent(Double.self, forKey: .annualCreditsTotal) ?? 0
        perksNotes = try c.decodeIfPresent(String.self, forKey: .perksNotes)
    }

    var netAnnualValue: Double { annualCreditsTotal - annualFee }

    var effectiveTextColor: Color {
        if let hex = textStyleHex, !hex.isEmpty, let col = Color(hex: hex) {
            return col
        }
        return .white
    }

    var resolvedSymbolName: String {
        if let customIcon, !customIcon.isEmpty { return customIcon }
        return network.iconName
    }

    var formattedExpiry: String? {
        guard let m = expiryMonth, let y = expiryYear, (1...12).contains(m) else { return nil }
        let shortYear = y >= 100 ? y % 100 : y
        return String(format: "%02d/%02d", m, shortYear)
    }

    /// What can still be spent: cash plus any overdraft, or the credit that's left.
    var available: Double {
        isCredit ? max(0, creditLimit - currentBalance) : currentBalance + (overdraftLimit ?? 0)
    }

    /// How much of an overdraft / KOHO Cover allowance is currently in use.
    var coverUsed: Double {
        guard !isCredit, let limit = overdraftLimit, limit > 0, currentBalance < 0 else { return 0 }
        return min(abs(currentBalance), limit)
    }

    /// How much overdraft / KOHO Cover buffer remains before declining.
    var coverRemaining: Double {
        guard !isCredit, let limit = overdraftLimit, limit > 0 else { return 0 }
        return max(0, limit - coverUsed)
    }

    var utilization: Double {
        guard isCredit, creditLimit > 0 else { return 0 }
        return min(max(currentBalance / creditLimit, 0), 1.0)
    }

    var gradient: LinearGradient {
        LinearGradient(
            colors: [Color(hex: colorStartHex) ?? H2Theme.royalPurple, Color(hex: colorEndHex) ?? H2Theme.obsidianSurface],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// Sensitive card & bank account numbers kept exclusively in device Keychain (never synced to cloud or plain defaults).
struct CardSensitiveDetails: Codable, Equatable, Sendable {
    var cardholderName: String = ""
    var fullNumber: String = ""
    var expiryMonth: Int?
    var expiryYear: Int?
    var cvv: String = ""
    var pin: String = ""
    var billingPostalCode: String = ""
    var supportPhone: String = ""
    var accountNumber: String = ""
    var transitOrRoutingNumber: String = ""
    var secretNotes: String = ""

    var formattedCardNumber: String {
        let digits = fullNumber.filter(\.isNumber)
        guard !digits.isEmpty else { return "" }
        return stride(from: 0, to: digits.count, by: 4).map { start -> String in
            let s = digits.index(digits.startIndex, offsetBy: start)
            let e = digits.index(s, offsetBy: min(4, digits.count - start))
            return String(digits[s..<e])
        }.joined(separator: " ")
    }

    var maskedCardNumber: String {
        let digits = fullNumber.filter(\.isNumber)
        guard digits.count >= 4 else { return digits.isEmpty ? "" : "••••" }
        return "•••• •••• •••• " + String(digits.suffix(4))
    }

    var formattedExpiry: String {
        guard let m = expiryMonth, let y = expiryYear, (1...12).contains(m) else { return "" }
        let shortYear = y >= 100 ? y % 100 : y
        return String(format: "%02d/%02d", m, shortYear)
    }

    var hasAnySecret: Bool {
        !fullNumber.isEmpty || !cvv.isEmpty || !pin.isEmpty || !accountNumber.isEmpty || !transitOrRoutingNumber.isEmpty || !secretNotes.isEmpty
    }
}

enum CardSecretVault {
    private static let storeAccount = "h2-card-secrets-map-v1"

    static func loadAll() -> [String: CardSensitiveDetails] {
        guard let data = PrivateKeychain.read(storeAccount),
              let map = try? JSONDecoder().decode([String: CardSensitiveDetails].self, from: data) else {
            return [:]
        }
        return map
    }

    static func load(for id: UUID) -> CardSensitiveDetails? {
        loadAll()[id.uuidString]
    }

    static func hasSecrets(for id: UUID) -> Bool {
        load(for: id)?.hasAnySecret == true
    }

    @discardableResult
    static func save(_ details: CardSensitiveDetails, for id: UUID) -> Bool {
        var map = loadAll()
        if details.hasAnySecret || !details.cardholderName.isEmpty || !details.billingPostalCode.isEmpty || details.expiryMonth != nil {
            map[id.uuidString] = details
        } else {
            map.removeValue(forKey: id.uuidString)
        }
        guard let data = try? JSONEncoder().encode(map) else { return false }
        return PrivateKeychain.write(data, storeAccount)
    }

    static func delete(for id: UUID) {
        var map = loadAll()
        map.removeValue(forKey: id.uuidString)
        if map.isEmpty {
            PrivateKeychain.delete(storeAccount)
        } else if let data = try? JSONEncoder().encode(map) {
            PrivateKeychain.write(data, storeAccount)
        }
    }
}

// MARK: - Budget Category & Transaction Models

struct BudgetCategory: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var budgetLimit: Double
    var colorHex: String
    var iconName: String
    var isEssential: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, budgetLimit, colorHex, iconName, isEssential
    }

    init(
        id: UUID = UUID(),
        name: String,
        budgetLimit: Double,
        colorHex: String,
        iconName: String,
        isEssential: Bool = false
    ) {
        self.id = id
        self.name = name
        self.budgetLimit = budgetLimit
        self.colorHex = colorHex
        self.iconName = iconName
        self.isEssential = isEssential
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        budgetLimit = try container.decode(Double.self, forKey: .budgetLimit)
        colorHex = try container.decode(String.self, forKey: .colorHex)
        iconName = try container.decode(String.self, forKey: .iconName)
        isEssential = try container.decodeIfPresent(Bool.self, forKey: .isEssential) ?? false
    }

    var color: Color {
        Color(hex: colorHex) ?? H2Theme.royalPurple
    }
}

struct AppTransaction: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var title: String
    var amount: Double
    var type: TransactionType
    var categoryId: UUID
    var date: Date
    var locationName: String?
    var latitude: Double?
    var longitude: Double?
    var notes: String?
    var isRecurring: Bool
    var paymentMethod: PaymentMethod
    var cardId: UUID?
    var splitId: UUID?
    var tags: [String]
    var sourceChannel: TransactionSourceChannel
    var bankConnectionId: UUID?
    var institutionName: String?
    var statementDescriptor: String?
    var merchantCategoryCode: String?
    var bankReferenceId: String?
    var clearingStatus: String?
    var runningAccountBalance: Double?

    enum CodingKeys: String, CodingKey {
        case id, title, amount, type, categoryId, date, locationName, latitude, longitude, notes, isRecurring, paymentMethod, cardId, splitId, tags
        case sourceChannel, bankConnectionId, institutionName, statementDescriptor, merchantCategoryCode, bankReferenceId, clearingStatus, runningAccountBalance
    }

    init(
        id: UUID = UUID(),
        title: String,
        amount: Double,
        type: TransactionType,
        categoryId: UUID,
        date: Date = Date(),
        locationName: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        notes: String? = nil,
        isRecurring: Bool = false,
        paymentMethod: PaymentMethod = .card,
        cardId: UUID? = nil,
        splitId: UUID? = nil,
        tags: [String] = [],
        sourceChannel: TransactionSourceChannel? = nil,
        bankConnectionId: UUID? = nil,
        institutionName: String? = nil,
        statementDescriptor: String? = nil,
        merchantCategoryCode: String? = nil,
        bankReferenceId: String? = nil,
        clearingStatus: String? = nil,
        runningAccountBalance: Double? = nil
    ) {
        self.id = id
        self.title = title
        self.amount = amount
        self.type = type
        self.categoryId = categoryId
        self.date = date
        self.locationName = locationName
        self.latitude = latitude
        self.longitude = longitude
        self.notes = notes
        self.isRecurring = isRecurring
        self.paymentMethod = paymentMethod
        self.cardId = cardId
        self.splitId = splitId
        self.tags = tags
        if let sourceChannel {
            self.sourceChannel = sourceChannel
        } else if splitId != nil {
            self.sourceChannel = .split
        } else if bankConnectionId != nil {
            self.sourceChannel = .bankFeed
        } else if paymentMethod == .applePay {
            self.sourceChannel = .applePay
        } else {
            self.sourceChannel = .manual
        }
        self.bankConnectionId = bankConnectionId
        self.institutionName = institutionName
        self.statementDescriptor = statementDescriptor
        self.merchantCategoryCode = merchantCategoryCode
        self.bankReferenceId = bankReferenceId
        self.clearingStatus = clearingStatus
        self.runningAccountBalance = runningAccountBalance
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        amount = try container.decode(Double.self, forKey: .amount)
        type = try container.decode(TransactionType.self, forKey: .type)
        categoryId = try container.decode(UUID.self, forKey: .categoryId)
        date = try container.decode(Date.self, forKey: .date)
        locationName = try container.decodeIfPresent(String.self, forKey: .locationName)
        latitude = try container.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try container.decodeIfPresent(Double.self, forKey: .longitude)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        isRecurring = try container.decodeIfPresent(Bool.self, forKey: .isRecurring) ?? false
        let decodedMethod = try container.decodeIfPresent(PaymentMethod.self, forKey: .paymentMethod) ?? .card
        paymentMethod = decodedMethod
        cardId = try container.decodeIfPresent(UUID.self, forKey: .cardId)
        let decodedSplitId = try container.decodeIfPresent(UUID.self, forKey: .splitId)
        splitId = decodedSplitId
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        let decodedBankId = try container.decodeIfPresent(UUID.self, forKey: .bankConnectionId)
        bankConnectionId = decodedBankId
        institutionName = try container.decodeIfPresent(String.self, forKey: .institutionName)
        statementDescriptor = try container.decodeIfPresent(String.self, forKey: .statementDescriptor)
        merchantCategoryCode = try container.decodeIfPresent(String.self, forKey: .merchantCategoryCode)
        bankReferenceId = try container.decodeIfPresent(String.self, forKey: .bankReferenceId)
        clearingStatus = try container.decodeIfPresent(String.self, forKey: .clearingStatus)
        runningAccountBalance = try container.decodeIfPresent(Double.self, forKey: .runningAccountBalance)
        if let decodedChannel = try container.decodeIfPresent(TransactionSourceChannel.self, forKey: .sourceChannel) {
            sourceChannel = decodedChannel
        } else if decodedSplitId != nil {
            sourceChannel = .split
        } else if decodedBankId != nil {
            sourceChannel = .bankFeed
        } else if decodedMethod == .applePay {
            sourceChannel = .applePay
        } else {
            sourceChannel = .manual
        }
    }
}

// MARK: - Personal Budget Blueprint Models

struct MonthlyBill: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var amount: Double
    var dayOfMonth: Int
    var reimbursement: Double
    var group: String // "Shelter", "Subscription", "Utility"
    var isPaidThisMonth: Bool
    var iconName: String
    var colorHex: String

    init(
        id: UUID = UUID(),
        name: String,
        amount: Double,
        dayOfMonth: Int,
        reimbursement: Double = 0.0,
        group: String = "Subscription",
        isPaidThisMonth: Bool = false,
        iconName: String = "creditcard.fill",
        colorHex: String = "7C3AED"
    ) {
        self.id = id
        self.name = name
        self.amount = amount
        self.dayOfMonth = dayOfMonth
        self.reimbursement = reimbursement
        self.group = group
        self.isPaidThisMonth = isPaidThisMonth
        self.iconName = iconName
        self.colorHex = colorHex
    }

    var netAmount: Double {
        max(0, amount - reimbursement)
    }

    var color: Color {
        Color(hex: colorHex) ?? H2Theme.royalPurple
    }

    func daysUntilDue(from date: Date = Date()) -> Int {
        let todayDay = Calendar.current.component(.day, from: date)
        return dayOfMonth - todayDay
    }
}

struct IncomeSource: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var amount: Double
    var notes: String?

    init(id: UUID = UUID(), name: String, amount: Double, notes: String? = nil) {
        self.id = id
        self.name = name
        self.amount = amount
        self.notes = notes
    }
}

nonisolated enum DebtKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case creditCard = "Credit Card"
    case lineOfCredit = "Line of Credit"
    case personalLoan = "Personal Loan"
    case studentLoan = "Student Loan"
    case autoLoan = "Auto Loan"
    case friendLoan = "Borrowed from Friend"
    case bnpl = "Pay Later / BNPL"
    case mortgage = "Mortgage"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .creditCard: return "creditcard.fill"
        case .lineOfCredit: return "chart.line.uptrend.xyaxis"
        case .personalLoan: return "banknote.fill"
        case .studentLoan: return "graduationcap.fill"
        case .autoLoan: return "car.fill"
        case .friendLoan: return "person.2.fill"
        case .bnpl: return "calendar.badge.clock"
        case .mortgage: return "house.fill"
        }
    }

    var tintHex: String {
        switch self {
        case .creditCard: return "A855F7"
        case .lineOfCredit: return "06B6D4"
        case .personalLoan: return "F97316"
        case .studentLoan: return "3B82F6"
        case .autoLoan: return "10B981"
        case .friendLoan: return "EC4899"
        case .bnpl: return "EAB308"
        case .mortgage: return "6366F1"
        }
    }

    var supportsCreditLimit: Bool {
        self == .creditCard || self == .lineOfCredit || self == .bnpl
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let raw = (try? c.decode(String.self)) ?? ""
        self = Self(rawValue: raw) ?? .creditCard
    }
}

struct DebtItem: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var monthlyPayment: Double
    var totalBalance: Double
    var isPaidThisMonth: Bool
    var interestRateAPR: Double
    var kind: DebtKind
    var creditLimit: Double
    var originalBalance: Double
    var dueDayOfMonth: Int?
    var linkedFriendId: UUID?
    var notes: String?

    enum CodingKeys: String, CodingKey {
        case id, name, monthlyPayment, totalBalance, isPaidThisMonth, interestRateAPR
        case kind, creditLimit, originalBalance, dueDayOfMonth, linkedFriendId, notes
    }

    init(
        id: UUID = UUID(),
        name: String,
        monthlyPayment: Double,
        totalBalance: Double = 0.0,
        isPaidThisMonth: Bool = false,
        interestRateAPR: Double = 19.99,
        kind: DebtKind = .creditCard,
        creditLimit: Double = 0.0,
        originalBalance: Double = 0.0,
        dueDayOfMonth: Int? = nil,
        linkedFriendId: UUID? = nil,
        notes: String? = nil
    ) {
        self.id = id
        self.name = name
        self.monthlyPayment = monthlyPayment
        self.totalBalance = totalBalance
        self.isPaidThisMonth = isPaidThisMonth
        self.interestRateAPR = interestRateAPR
        self.kind = kind
        self.creditLimit = creditLimit
        self.originalBalance = originalBalance
        self.dueDayOfMonth = dueDayOfMonth
        self.linkedFriendId = linkedFriendId
        self.notes = notes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        monthlyPayment = try container.decode(Double.self, forKey: .monthlyPayment)
        totalBalance = try container.decode(Double.self, forKey: .totalBalance)
        isPaidThisMonth = try container.decodeIfPresent(Bool.self, forKey: .isPaidThisMonth) ?? false
        interestRateAPR = try container.decodeIfPresent(Double.self, forKey: .interestRateAPR) ?? 19.99
        kind = try container.decodeIfPresent(DebtKind.self, forKey: .kind) ?? .creditCard
        creditLimit = try container.decodeIfPresent(Double.self, forKey: .creditLimit) ?? 0.0
        originalBalance = try container.decodeIfPresent(Double.self, forKey: .originalBalance) ?? 0.0
        dueDayOfMonth = try container.decodeIfPresent(Int.self, forKey: .dueDayOfMonth)
        linkedFriendId = try container.decodeIfPresent(UUID.self, forKey: .linkedFriendId)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
    }

    var availableCredit: Double {
        guard creditLimit > 0 else { return 0 }
        return max(0, creditLimit - totalBalance)
    }

    var creditUtilization: Double {
        guard creditLimit > 0 else { return 0 }
        return min(max(totalBalance / creditLimit, 0), 1)
    }

    var paidOffProgress: Double {
        guard originalBalance > 0 else { return 0 }
        return min(max((originalBalance - totalBalance) / originalBalance, 0), 1)
    }
}

struct SavingsGoal: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var targetAmount: Double
    var currentAmount: Double
    var iconName: String
    var colorHex: String
    var deadline: Date?
    var notes: String?

    enum CodingKeys: String, CodingKey {
        case id, name, targetAmount, currentAmount, iconName, colorHex, deadline, notes
    }

    init(
        id: UUID = UUID(),
        name: String,
        targetAmount: Double,
        currentAmount: Double = 0.0,
        iconName: String = "target",
        colorHex: String = "A855F7",
        deadline: Date? = nil,
        notes: String? = nil
    ) {
        self.id = id
        self.name = name
        self.targetAmount = targetAmount
        self.currentAmount = currentAmount
        self.iconName = iconName
        self.colorHex = colorHex
        self.deadline = deadline
        self.notes = notes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        targetAmount = try container.decode(Double.self, forKey: .targetAmount)
        currentAmount = try container.decode(Double.self, forKey: .currentAmount)
        iconName = try container.decode(String.self, forKey: .iconName)
        colorHex = try container.decode(String.self, forKey: .colorHex)
        deadline = try container.decodeIfPresent(Date.self, forKey: .deadline)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
    }

    var progress: Double {
        guard targetAmount > 0 else { return 0 }
        return min(currentAmount / targetAmount, 1.0)
    }

    var remainingAmount: Double {
        max(0, targetAmount - currentAmount)
    }

    var color: Color {
        Color(hex: colorHex) ?? H2Theme.royalViolet
    }
}

struct NetWorthSnapshot: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var date: Date
    var totalAssets: Double
    var totalLiabilities: Double

    init(id: UUID = UUID(), date: Date = Date(), totalAssets: Double, totalLiabilities: Double) {
        self.id = id
        self.date = date
        self.totalAssets = totalAssets
        self.totalLiabilities = totalLiabilities
    }

    var netWorth: Double {
        totalAssets - totalLiabilities
    }
}

// MARK: - Analytics & Simulator Models

enum DebtPayoffStrategy: String, CaseIterable, Identifiable, Sendable {
    case avalanche = "Avalanche (Highest APR)"
    case snowball = "Snowball (Lowest Balance)"

    var id: String { rawValue }
}

struct DebtPayoffPoint: Identifiable, Sendable {
    var id: Int { month }
    let month: Int
    let remainingDebt: Double
}

struct DebtPayoffSimulation: Sendable {
    let strategy: DebtPayoffStrategy
    let monthsToPayoff: Int
    let totalInterestPaid: Double
    let baselineMonths: Int
    let baselineInterest: Double
    let trajectory: [DebtPayoffPoint]

    var monthsSaved: Int {
        max(0, baselineMonths - monthsToPayoff)
    }

    var interestSaved: Double {
        max(0, baselineInterest - totalInterestPaid)
    }
}

struct AffordabilityResult: Sendable {
    let canAffordSafely: Bool
    let currentSafeToSpendToday: Double
    let newSafeToSpendToday: Double
    let remainingBudgetAfter: Double
    let categoryRemainingAfter: Double?
    let projectedSavingsAfter: Double
    let verdictHeadline: String
    let verdictDetail: String
}

// MARK: - Per-Account Bundle, Archive & Sync Models

struct AccountLedgerBundle: Codable, Sendable {
    var accountId: UUID
    var workspaceMode: WorkspaceMode
    var categories: [BudgetCategory]
    var transactions: [AppTransaction]
    var monthlyBills: [MonthlyBill]
    var incomeSources: [IncomeSource]
    var debts: [DebtItem]
    var savingsGoals: [SavingsGoal]
    var cards: [WalletCard]
    var bankConnections: [BankConnection]
    var familyMembers: [FamilyMember]
    var billSplits: [SharedBillSplit]
    var businessMembers: [BusinessTeamMember]
    var expenseClaims: [BusinessExpenseClaim]
    var businessInvoices: [BusinessInvoice]
    var businessTaxRatePercent: Double
    var manualAssetsBalance: Double
    var netWorthHistory: [NetWorthSnapshot]
    var merchantRules: [MerchantRule]
    var friends: [FriendContact]
    var outings: [OutingBudget]
    var growth: GrowthPlan
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case accountId, workspaceMode, categories, transactions, monthlyBills, incomeSources, debts, savingsGoals, cards, bankConnections, familyMembers, billSplits
        case businessMembers, expenseClaims, businessInvoices, businessTaxRatePercent
        case manualAssetsBalance, netWorthHistory, merchantRules, friends, outings, growth, updatedAt
    }

    init(
        accountId: UUID,
        workspaceMode: WorkspaceMode = .personal,
        categories: [BudgetCategory] = [],
        transactions: [AppTransaction] = [],
        monthlyBills: [MonthlyBill] = [],
        incomeSources: [IncomeSource] = [],
        debts: [DebtItem] = [],
        savingsGoals: [SavingsGoal] = [],
        cards: [WalletCard] = [],
        bankConnections: [BankConnection] = [],
        familyMembers: [FamilyMember] = [],
        billSplits: [SharedBillSplit] = [],
        businessMembers: [BusinessTeamMember] = [],
        expenseClaims: [BusinessExpenseClaim] = [],
        businessInvoices: [BusinessInvoice] = [],
        businessTaxRatePercent: Double = 5.0,
        manualAssetsBalance: Double = 0.0,
        netWorthHistory: [NetWorthSnapshot] = [],
        merchantRules: [MerchantRule] = [],
        friends: [FriendContact] = [],
        outings: [OutingBudget] = [],
        growth: GrowthPlan = GrowthPlan(),
        updatedAt: Date = Date()
    ) {
        self.accountId = accountId
        self.merchantRules = merchantRules
        self.friends = friends
        self.outings = outings
        self.growth = growth
        self.workspaceMode = workspaceMode
        self.categories = categories
        self.transactions = transactions
        self.monthlyBills = monthlyBills
        self.incomeSources = incomeSources
        self.debts = debts
        self.savingsGoals = savingsGoals
        self.cards = cards
        self.bankConnections = bankConnections
        self.familyMembers = familyMembers
        self.billSplits = billSplits
        self.businessMembers = businessMembers
        self.expenseClaims = expenseClaims
        self.businessInvoices = businessInvoices
        self.businessTaxRatePercent = businessTaxRatePercent
        self.manualAssetsBalance = manualAssetsBalance
        self.netWorthHistory = netWorthHistory
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        accountId = try container.decode(UUID.self, forKey: .accountId)
        workspaceMode = try container.decodeIfPresent(WorkspaceMode.self, forKey: .workspaceMode) ?? .personal
        categories = try container.decodeIfPresent([BudgetCategory].self, forKey: .categories) ?? []
        transactions = try container.decodeIfPresent([AppTransaction].self, forKey: .transactions) ?? []
        monthlyBills = try container.decodeIfPresent([MonthlyBill].self, forKey: .monthlyBills) ?? []
        incomeSources = try container.decodeIfPresent([IncomeSource].self, forKey: .incomeSources) ?? []
        debts = try container.decodeIfPresent([DebtItem].self, forKey: .debts) ?? []
        savingsGoals = try container.decodeIfPresent([SavingsGoal].self, forKey: .savingsGoals) ?? []
        cards = try container.decodeIfPresent([WalletCard].self, forKey: .cards) ?? []
        bankConnections = try container.decodeIfPresent([BankConnection].self, forKey: .bankConnections) ?? []
        familyMembers = try container.decodeIfPresent([FamilyMember].self, forKey: .familyMembers) ?? []
        billSplits = try container.decodeIfPresent([SharedBillSplit].self, forKey: .billSplits) ?? []
        businessMembers = try container.decodeIfPresent([BusinessTeamMember].self, forKey: .businessMembers) ?? []
        expenseClaims = try container.decodeIfPresent([BusinessExpenseClaim].self, forKey: .expenseClaims) ?? []
        businessInvoices = try container.decodeIfPresent([BusinessInvoice].self, forKey: .businessInvoices) ?? []
        businessTaxRatePercent = try container.decodeIfPresent(Double.self, forKey: .businessTaxRatePercent) ?? 5.0
        manualAssetsBalance = try container.decodeIfPresent(Double.self, forKey: .manualAssetsBalance) ?? 0.0
        netWorthHistory = try container.decodeIfPresent([NetWorthSnapshot].self, forKey: .netWorthHistory) ?? []
        merchantRules = try container.decodeIfPresent([MerchantRule].self, forKey: .merchantRules) ?? []
        friends = try container.decodeIfPresent([FriendContact].self, forKey: .friends) ?? []
        outings = try container.decodeIfPresent([OutingBudget].self, forKey: .outings) ?? []
        growth = try container.decodeIfPresent(GrowthPlan.self, forKey: .growth) ?? GrowthPlan()
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

struct BudgetBackupArchive: Codable, Sendable {
    let exportedAt: Date
    let appVersion: String
    let accountName: String?
    let workspaceMode: WorkspaceMode?
    let categories: [BudgetCategory]
    let transactions: [AppTransaction]
    let monthlyBills: [MonthlyBill]
    let incomeSources: [IncomeSource]
    let debts: [DebtItem]
    let savingsGoals: [SavingsGoal]
    let cards: [WalletCard]?
    let bankConnections: [BankConnection]?
    let familyMembers: [FamilyMember]?
    let billSplits: [SharedBillSplit]?
    let businessMembers: [BusinessTeamMember]?
    let expenseClaims: [BusinessExpenseClaim]?
    let businessInvoices: [BusinessInvoice]?
    let businessTaxRatePercent: Double?
    let growth: GrowthPlan?

    init(
        exportedAt: Date = Date(),
        appVersion: String = "3.5",
        accountName: String? = nil,
        workspaceMode: WorkspaceMode? = nil,
        categories: [BudgetCategory],
        transactions: [AppTransaction],
        monthlyBills: [MonthlyBill],
        incomeSources: [IncomeSource],
        debts: [DebtItem],
        savingsGoals: [SavingsGoal],
        cards: [WalletCard]? = nil,
        bankConnections: [BankConnection]? = nil,
        familyMembers: [FamilyMember]? = nil,
        billSplits: [SharedBillSplit]? = nil,
        businessMembers: [BusinessTeamMember]? = nil,
        expenseClaims: [BusinessExpenseClaim]? = nil,
        businessInvoices: [BusinessInvoice]? = nil,
        businessTaxRatePercent: Double? = nil,
        growth: GrowthPlan? = nil
    ) {
        self.exportedAt = exportedAt
        self.appVersion = appVersion
        self.accountName = accountName
        self.workspaceMode = workspaceMode
        self.categories = categories
        self.transactions = transactions
        self.monthlyBills = monthlyBills
        self.incomeSources = incomeSources
        self.debts = debts
        self.savingsGoals = savingsGoals
        self.cards = cards
        self.bankConnections = bankConnections
        self.familyMembers = familyMembers
        self.billSplits = billSplits
        self.businessMembers = businessMembers
        self.expenseClaims = expenseClaims
        self.businessInvoices = businessInvoices
        self.businessTaxRatePercent = businessTaxRatePercent
        self.growth = growth
    }
}

struct H2CrossDeviceSyncPacket: Codable, Sendable {
    var profiles: [UserAccountProfile]
    var bundles: [AccountLedgerBundle]
    var activeAccountId: UUID?
    var lastSyncedAt: Date
    var sourceDeviceName: String
    /// Quick-log buttons for the Apple Watch, by profile ID.
    var quickEntries: [String: [WidgetQuickEntry]]? = nil
    var budCoinStyleRaw: String? = nil
    var activeAppIconRaw: String? = nil
    var openPasses: [WatchPassCardPayload]? = nil
    var watchTelemetry: WatchSyncedTelemetry? = nil
}

// MARK: - Color Hex Helpers

extension Color {
    init?(hex: String) {
        var cleanHex = hex.trimmingCharacters(in: .whitespacesAndNewlines)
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

    func toHex() -> String? {
        #if canImport(UIKit)
        let uiColor = UIColor(self)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return String(format: "%02lX%02lX%02lX", lroundf(Float(red * 255)), lroundf(Float(green * 255)), lroundf(Float(blue * 255)))
        #elseif canImport(AppKit)
        guard let nsColor = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        return String(
            format: "%02lX%02lX%02lX",
            lroundf(Float(nsColor.redComponent * 255)),
            lroundf(Float(nsColor.greenComponent * 255)),
            lroundf(Float(nsColor.blueComponent * 255))
        )
        #else
        return nil
        #endif
    }
}

// MARK: - Double Currency Formatter

enum ActiveCurrencyConfig {
    static var localeIdentifier: String = "en_CA"
}

extension Double {
    var formattedCurrency: String {
        formattedCurrency(localeIdentifier: ActiveCurrencyConfig.localeIdentifier)
    }

    func formattedCurrency(localeIdentifier: String = ActiveCurrencyConfig.localeIdentifier) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: localeIdentifier)
        if let range = localeIdentifier.range(of: "@currency=") {
            let code = String(localeIdentifier[range.upperBound...])
            if !code.isEmpty {
                formatter.currencyCode = code
                if code == "OMR" {
                    formatter.currencySymbol = "﷼"
                }
                let decimals = SupportedCurrency(rawValue: code).minorUnitDecimals
                if decimals != 2 {
                    formatter.minimumFractionDigits = decimals
                    formatter.maximumFractionDigits = decimals
                }
            }
        }
        return formatter.string(from: NSNumber(value: self)) ?? String(format: "%.2f", self)
    }

    func formattedCurrency(privacyHidden: Bool, localeIdentifier: String = ActiveCurrencyConfig.localeIdentifier) -> String {
        privacyHidden ? "••••" : formattedCurrency(localeIdentifier: localeIdentifier)
    }
}
