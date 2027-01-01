import Foundation
import SwiftUI
import Combine
import CryptoKit
import SwiftData
import WatchConnectivity
import WatchKit
import WidgetKit

// MARK: - Obsidian Black & Royal Purple Theme

/// The same colours as shared/themes.json. Change that file first.
enum H2ThemeAccent: String, CaseIterable, Identifiable, Codable, Sendable {
    case royalPurple = "Royal Purple"
    case amethystNeon = "Amethyst Glow"
    case midnightViolet = "Midnight Violet"
    case emeraldObsidian = "Obsidian Emerald"
    case teal = "Deep Teal"
    case ocean = "Ocean Blue"
    case rose = "Rose Pink"
    case ruby = "Ruby Red"
    case sunset = "Sunset Orange"
    case gold = "Gold"
    case plainBlack = "Plain Black"
    case plainWhite = "Plain White"

    var id: String { rawValue }

    /// A colour from a newer version of the app falls back to purple, so the account still opens.
    init(from decoder: Decoder) throws {
        self = H2ThemeAccent(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .royalPurple
    }

    var primary: Color {
        switch self {
        case .royalPurple: return Color(red: 0.486, green: 0.227, blue: 0.929) // #7C3AED
        case .amethystNeon: return Color(red: 0.659, green: 0.333, blue: 0.969) // #A855F7
        case .midnightViolet: return Color(red: 0.388, green: 0.400, blue: 0.945) // #6366F1
        case .emeraldObsidian: return Color(red: 0.043, green: 0.561, blue: 0.400) // #0B8F66
        case .teal: return Color(red: 0.059, green: 0.522, blue: 0.482) // #0F857B
        case .ocean: return Color(red: 0.043, green: 0.455, blue: 0.769) // #0B74C4
        case .rose: return Color(red: 0.859, green: 0.153, blue: 0.467) // #DB2777
        case .ruby: return Color(red: 0.831, green: 0.169, blue: 0.169) // #D42B2B
        case .sunset: return Color(red: 0.761, green: 0.314, blue: 0.047) // #C2500C
        case .gold: return Color(red: 0.604, green: 0.420, blue: 0.031) // #9A6B08
        case .plainBlack: return Color(red: 0.322, green: 0.322, blue: 0.357) // #52525B
        case .plainWhite: return Color(red: 0.153, green: 0.153, blue: 0.165) // #27272A
        }
    }

    var highlight: Color {
        switch self {
        case .royalPurple: return Color(red: 0.753, green: 0.518, blue: 0.988) // #C084FC
        case .amethystNeon: return Color(red: 0.910, green: 0.475, blue: 0.976) // #E879F9
        case .midnightViolet: return Color(red: 0.506, green: 0.549, blue: 0.973) // #818CF8
        case .emeraldObsidian: return Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
        case .teal: return Color(red: 0.176, green: 0.831, blue: 0.749) // #2DD4BF
        case .ocean: return Color(red: 0.220, green: 0.741, blue: 0.973) // #38BDF8
        case .rose: return Color(red: 0.957, green: 0.447, blue: 0.714) // #F472B6
        case .ruby: return Color(red: 0.973, green: 0.443, blue: 0.443) // #F87171
        case .sunset: return Color(red: 0.984, green: 0.573, blue: 0.235) // #FB923C
        case .gold: return Color(red: 0.980, green: 0.800, blue: 0.082) // #FACC15
        case .plainBlack: return Color(red: 0.894, green: 0.894, blue: 0.906) // #E4E4E7
        case .plainWhite: return Color(red: 0.831, green: 0.831, blue: 0.847) // #D4D4D8
        }
    }

    var deepTint: Color {
        switch self {
        case .royalPurple: return Color(red: 0.231, green: 0.075, blue: 0.490) // #3B137D
        case .amethystNeon: return Color(red: 0.345, green: 0.098, blue: 0.545) // #58198B
        case .midnightViolet: return Color(red: 0.169, green: 0.161, blue: 0.478) // #2B297A
        case .emeraldObsidian: return Color(red: 0.024, green: 0.306, blue: 0.231) // #064E3B
        case .teal: return Color(red: 0.075, green: 0.306, blue: 0.290) // #134E4A
        case .ocean: return Color(red: 0.047, green: 0.247, blue: 0.400) // #0C3F66
        case .rose: return Color(red: 0.435, green: 0.071, blue: 0.224) // #6F1239
        case .ruby: return Color(red: 0.420, green: 0.090, blue: 0.090) // #6B1717
        case .sunset: return Color(red: 0.420, green: 0.165, blue: 0.043) // #6B2A0B
        case .gold: return Color(red: 0.329, green: 0.227, blue: 0.024) // #543A06
        case .plainBlack: return Color(red: 0.153, green: 0.153, blue: 0.165) // #27272A
        case .plainWhite: return Color(red: 0.094, green: 0.094, blue: 0.106) // #18181B
        }
    }

    var fillHex: String {
        switch self {
        case .royalPurple: return "7C3AED"
        case .amethystNeon: return "A855F7"
        case .midnightViolet: return "6366F1"
        case .emeraldObsidian: return "0B8F66"
        case .teal: return "0F857B"
        case .ocean: return "0B74C4"
        case .rose: return "DB2777"
        case .ruby: return "D42B2B"
        case .sunset: return "C2500C"
        case .gold: return "9A6B08"
        case .plainBlack: return "52525B"
        case .plainWhite: return "27272A"
        }
    }

    var glowHex: String {
        switch self {
        case .royalPurple: return "C084FC"
        case .amethystNeon: return "E879F9"
        case .midnightViolet: return "818CF8"
        case .emeraldObsidian: return "34D399"
        case .teal: return "2DD4BF"
        case .ocean: return "38BDF8"
        case .rose: return "F472B6"
        case .ruby: return "F87171"
        case .sunset: return "FB923C"
        case .gold: return "FACC15"
        case .plainBlack: return "E4E4E7"
        case .plainWhite: return "D4D4D8"
        }
    }
}

enum H2Theme {
    static let obsidianBlack = Color(red: 0.016, green: 0.008, blue: 0.035)
    static let obsidianSurface = Color(red: 0.055, green: 0.027, blue: 0.106)
    static let royalPurple = Color(red: 0.486, green: 0.227, blue: 0.929)
    static let orchidGlow = Color(red: 0.753, green: 0.518, blue: 0.988)
}

enum WatchSharedConstants {
    static let appGroupID = "group.ca.sheridancollege.BudgetApp"
    static let icloudKey = "h2_icloud_sync_packet_v1"
    static let appGroupPacketKey = "h2_shared_sync_packet_v1"
    // Must match CrossDeviceSyncService on the iPhone.
    static let watchTransactionKey = "watchTransaction"
    static let watchAccountIdKey = "accountId"
    static let watchSnapshotRequestKey = "requestSnapshot"
    nonisolated static let eraseKey = "erase"
    /// The iPhone imports only Watch transactions carrying this tag.
    static let watchOriginTag = "watch"
    static let outboxDefaultsKey = "h2_watch_outbox_v1"
    static let lastPhoneSyncKey = "h2_watch_last_phone_sync"
    static let phoneAccountKey = "h2_watch_phone_account"
}

/// An expense logged on the Watch that the iPhone hasn't confirmed yet.
struct WatchOutboxItem: Codable, Sendable {
    var accountId: UUID
    var transaction: AppTransaction
}

// MARK: - Wire-Compatible Models (Identical Schema to iPhone/iPad/Mac)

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

    var localeIdentifier: String {
        switch rawValue {
        case "CAD": return "en_CA"
        case "USD": return "en_US"
        case "EUR": return "en_IE"
        case "GBP": return "en_GB"
        default: return "en_US@currency=\(rawValue)"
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
    var isKidMode: Bool { self == .kid }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "Personal"
        self = AccountRole(rawValue: raw) ?? .personal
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
    var avatarEmoji: String
    var currency: SupportedCurrency
    var themeAccent: H2ThemeAccent
    var cycleStartDay: Int
    var monthlyAllowanceCap: Double?
    var isSeededWithBlueprint: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        username: String,
        displayName: String,
        email: String = "",
        passwordHash: String = "",
        salt: String = UUID().uuidString,
        role: AccountRole = .personal,
        avatarEmoji: String = "👑",
        currency: SupportedCurrency = .cad,
        themeAccent: H2ThemeAccent = .royalPurple,
        cycleStartDay: Int = 1,
        monthlyAllowanceCap: Double? = nil,
        isSeededWithBlueprint: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.email = email
        self.passwordHash = passwordHash
        self.salt = salt
        self.role = role
        self.avatarEmoji = avatarEmoji
        self.currency = currency
        self.themeAccent = themeAccent
        self.cycleStartDay = cycleStartDay
        self.monthlyAllowanceCap = monthlyAllowanceCap
        self.isSeededWithBlueprint = isSeededWithBlueprint
        self.createdAt = createdAt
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
}

struct BillSplitShare: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var memberId: UUID
    var memberName: String
    var shareAmount: Double
    var isPaid: Bool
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
}

enum CardNetwork: String, CaseIterable, Identifiable, Codable, Sendable {
    case visa = "Visa"
    case mastercard = "Mastercard"
    case amex = "Amex"
    case interacDebit = "Interac Debit"
    case appleCash = "Apple Cash"
    case cash = "Cash Wallet"
    var id: String { rawValue }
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
    var overdraftLimit: Double?
    var rewardsPoints: Int = 0
    var finishStyle: String? = nil
    var customIcon: String? = nil
    var customEmoji: String? = nil
    var accentTagText: String? = nil
    var textStyleHex: String? = nil
    var annualFee: Double = 0
    var annualCreditsUsed: Double = 0
    var annualCreditsTotal: Double = 0

    enum CodingKeys: String, CodingKey {
        case id, nickname, issuer, network, last4, isCredit, creditLimit, currentBalance, apr, cashbackPercent, isApplePayLinked, colorStartHex, colorEndHex, dueDayOfMonth, overdraftLimit, rewardsPoints, finishStyle, customIcon, customEmoji, accentTagText, textStyleHex, annualFee, annualCreditsUsed, annualCreditsTotal
    }

    init(
        id: UUID = UUID(),
        nickname: String,
        issuer: String,
        network: CardNetwork = .visa,
        last4: String = "0000",
        isCredit: Bool = true,
        creditLimit: Double = 0,
        currentBalance: Double = 0,
        apr: Double = 0,
        cashbackPercent: Double = 0,
        isApplePayLinked: Bool = false,
        colorStartHex: String = "7C3AED",
        colorEndHex: String = "1E0B38",
        dueDayOfMonth: Int = 15,
        overdraftLimit: Double? = nil,
        rewardsPoints: Int = 0,
        finishStyle: String? = nil,
        customIcon: String? = nil,
        customEmoji: String? = nil,
        accentTagText: String? = nil,
        textStyleHex: String? = nil,
        annualFee: Double = 0,
        annualCreditsUsed: Double = 0,
        annualCreditsTotal: Double = 0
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
        self.finishStyle = finishStyle
        self.customIcon = customIcon
        self.customEmoji = customEmoji
        self.accentTagText = accentTagText
        self.textStyleHex = textStyleHex
        self.annualFee = annualFee
        self.annualCreditsUsed = annualCreditsUsed
        self.annualCreditsTotal = annualCreditsTotal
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
        finishStyle = try c.decodeIfPresent(String.self, forKey: .finishStyle)
        customIcon = try c.decodeIfPresent(String.self, forKey: .customIcon)
        customEmoji = try c.decodeIfPresent(String.self, forKey: .customEmoji)
        accentTagText = try c.decodeIfPresent(String.self, forKey: .accentTagText)
        textStyleHex = try c.decodeIfPresent(String.self, forKey: .textStyleHex)
        annualFee = try c.decodeIfPresent(Double.self, forKey: .annualFee) ?? 0
        annualCreditsUsed = try c.decodeIfPresent(Double.self, forKey: .annualCreditsUsed) ?? 0
        annualCreditsTotal = try c.decodeIfPresent(Double.self, forKey: .annualCreditsTotal) ?? 0
    }

    /// What can still be spent on this card, the same as on the iPhone.
    var available: Double {
        isCredit ? max(0, creditLimit - currentBalance) : currentBalance + (overdraftLimit ?? 0)
    }

    var netAnnualValue: Double { annualCreditsTotal - annualFee }
}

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

    init(id: UUID = UUID(), name: String, budgetLimit: Double, colorHex: String, iconName: String, isEssential: Bool = false) {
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

    enum CodingKeys: String, CodingKey {
        case id, title, amount, type, categoryId, date, locationName, latitude, longitude, notes, isRecurring, paymentMethod, cardId, splitId, tags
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
        paymentMethod: PaymentMethod = .applePay,
        cardId: UUID? = nil,
        splitId: UUID? = nil,
        tags: [String] = []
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
        paymentMethod = try container.decodeIfPresent(PaymentMethod.self, forKey: .paymentMethod) ?? .applePay
        cardId = try container.decodeIfPresent(UUID.self, forKey: .cardId)
        splitId = try container.decodeIfPresent(UUID.self, forKey: .splitId)
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
    }
}

struct MonthlyBill: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var amount: Double
    var dayOfMonth: Int
    var reimbursement: Double
    var group: String
    var isPaidThisMonth: Bool
    var iconName: String
    var colorHex: String

    var netAmount: Double { max(0, amount - reimbursement) }
}

struct IncomeSource: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var amount: Double
    var notes: String?
}

struct DebtItem: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var monthlyPayment: Double
    var totalBalance: Double
    var isPaidThisMonth: Bool
    var interestRateAPR: Double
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
}

struct NetWorthSnapshot: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var date: Date
    var totalAssets: Double
    var totalLiabilities: Double
}

struct AccountLedgerBundle: Codable, Sendable {
    var accountId: UUID
    var categories: [BudgetCategory]
    var transactions: [AppTransaction]
    var monthlyBills: [MonthlyBill]
    var incomeSources: [IncomeSource]
    var debts: [DebtItem]
    var savingsGoals: [SavingsGoal]
    var cards: [WalletCard]
    var familyMembers: [FamilyMember]
    var billSplits: [SharedBillSplit]
    var manualAssetsBalance: Double
    var netWorthHistory: [NetWorthSnapshot]
    var updatedAt: Date
}

struct H2CrossDeviceSyncPacket: Codable, Sendable {
    var profiles: [UserAccountProfile]
    var bundles: [AccountLedgerBundle]
    var activeAccountId: UUID?
    var lastSyncedAt: Date
    var sourceDeviceName: String
    /// Quick-log buttons chosen on the iPhone, by profile ID.
    var quickEntries: [String: [WatchQuickEntry]]? = nil
    var budCoinStyleRaw: String? = nil
    var activeAppIconRaw: String? = nil
    var openPasses: [WatchPassCardPayload]? = nil
    var watchTelemetry: WatchSyncedTelemetry? = nil
}

struct WatchQuickEntry: Codable, Hashable, Sendable {
    var title: String
    var amount: Double
    var categoryName: String?
    var icon: String
}

// MARK: - Persistent SwiftData Watch Store

@Model
final class SDWatchVault {
    @Attribute(.unique) var key: String
    var packetData: Data
    var updatedAt: Date

    init(key: String = "watch_packet_v1", packetData: Data, updatedAt: Date = Date()) {
        self.key = key
        self.packetData = packetData
        self.updatedAt = updatedAt
    }
}

extension Double {
    func watchCurrency(localeIdentifier: String = "en_CA", compact: Bool = false) -> String {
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
                if !compact && (code == "OMR" || code == "KWD" || code == "BHD") {
                    formatter.minimumFractionDigits = 3
                    formatter.maximumFractionDigits = 3
                }
            }
        }
        if compact { formatter.maximumFractionDigits = 0 }
        return formatter.string(from: NSNumber(value: self)) ?? String(format: "%.2f", self)
    }
}

extension Color {
    init?(hex: String) {
        var clean = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.hasPrefix("#") { clean.removeFirst() }
        guard let intVal = UInt64(clean, radix: 16), clean.count == 6 else { return nil }
        self.init(
            red: Double((intVal >> 16) & 0xFF) / 255.0,
            green: Double((intVal >> 8) & 0xFF) / 255.0,
            blue: Double(intVal & 0xFF) / 255.0
        )
    }
}

struct WatchCategorySpend: Identifiable, Sendable {
    var id: UUID
    var name: String
    var iconName: String
    var colorHex: String
    var spent: Double
    var limit: Double

    var progress: Double {
        guard limit > 0 else { return 0 }
        return min(max(spent / limit, 0), 1.0)
    }
}

// MARK: - Watch Sync & Finance Store

@MainActor
final class WatchFinanceStore: NSObject, ObservableObject {
    static let shared = WatchFinanceStore()

    @Published var profiles: [UserAccountProfile] = []
    @Published var bundles: [AccountLedgerBundle] = []
    @Published var activeAccountId: UUID?
    @Published var syncStatus: String = "iCloud • Watch"
    @Published var isPrivacyMode: Bool = UserDefaults.standard.bool(forKey: "h2_watch_privacy_v1") {
        didSet {
            UserDefaults.standard.set(isPrivacyMode, forKey: "h2_watch_privacy_v1")
        }
    }
    private var lastSnapshotRequest = Date.distantPast
    @Published var lastSyncAt: Date?
    @Published var quickEntriesByAccount: [String: [WatchQuickEntry]] = [:]
    @Published var openPasses: [WatchPassCardPayload] = WatchPassBridge.load()
    @Published var budCoinStyleRaw: String = BudgetSharedBridge.budCoinStyleRaw()
    @Published var buddyOutfitRaw: String = BudgetSharedBridge.buddyOutfitRaw()

    private var container: ModelContainer?
    /// Expenses waiting for the iPhone to confirm them. Kept on disk so nothing is lost if the app quits.
    private var outbox: [WatchOutboxItem] = []

    override init() {
        super.init()
        self.container = try? ModelContainer(for: SDWatchVault.self)
        loadOutbox()
        loadInitialState()
        activateSyncChannels()
    }

    var activeProfile: UserAccountProfile? {
        profiles.first(where: { $0.id == activeAccountId }) ?? profiles.first
    }

    var activeBundle: AccountLedgerBundle? {
        guard let id = activeProfile?.id else { return nil }
        return bundles.first(where: { $0.accountId == id })
    }

    var quickEntries: [WatchQuickEntry] {
        activeProfile.flatMap { quickEntriesByAccount[$0.id.uuidString] } ?? []
    }

    var latestTransaction: AppTransaction? {
        activeBundle?.transactions.max { $0.date < $1.date }
    }

    var activeAccent: H2ThemeAccent {
        activeProfile?.themeAccent ?? .royalPurple
    }

    var localeIdentifier: String {
        activeProfile?.currency.localeIdentifier ?? "en_CA"
    }

    var totalMonthlyBudgetLimit: Double {
        activeBundle?.categories.reduce(0) { $0 + $1.budgetLimit } ?? 0
    }

    var thisMonthExpenses: Double {
        let cal = Calendar.current
        return (activeBundle?.transactions ?? [])
            .filter { $0.type == .expense && cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
    }

    var thisMonthIncome: Double {
        let cal = Calendar.current
        return (activeBundle?.transactions ?? [])
            .filter { $0.type == .income && cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
    }

    var netBalance: Double {
        let planIncome = activeBundle?.incomeSources.reduce(0) { $0 + $1.amount } ?? 0
        let incomePool = max(planIncome, thisMonthIncome)
        return incomePool - thisMonthExpenses
    }

    /// The same two numbers as the iPhone's Home: what can be spent now & what's left once everything owed is taken off.
    var moneyLeft: Double {
        let cards = activeBundle?.cards ?? []
        return cards.isEmpty ? netBalance : cards.reduce(0) { $0 + $1.available }
    }

    var moneyAfterDebt: Double {
        let cards = (activeBundle?.cards ?? []).reduce(0) { $0 + ($1.isCredit ? -$1.currentBalance : $1.currentBalance) }
        return cards - (activeBundle?.debts ?? []).reduce(0) { $0 + $1.totalBalance }
    }

    /// Unpaid bills first, then by day.
    var nextBills: [MonthlyBill] {
        (activeBundle?.monthlyBills ?? []).sorted {
            $0.isPaidThisMonth == $1.isPaidThisMonth ? $0.dayOfMonth < $1.dayOfMonth : !$0.isPaidThisMonth
        }
    }

    var recentTransactions: [AppTransaction] {
        Array((activeBundle?.transactions ?? []).sorted { $0.date > $1.date }.prefix(4))
    }

    var remainingBudget: Double {
        max(0, totalMonthlyBudgetLimit - thisMonthExpenses)
    }

    var safeToSpendToday: Double {
        let cal = Calendar.current
        let now = Date()
        let daysInMonth = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        let currentDay = cal.component(.day, from: now)
        let daysRemaining = max(1, daysInMonth - currentDay + 1)
        let todaySpend = (activeBundle?.transactions ?? [])
            .filter { $0.type == .expense && cal.isDateInToday($0.date) }
            .reduce(0) { $0 + $1.amount }
        let allowanceBeforeToday = (remainingBudget + todaySpend) / Double(daysRemaining)
        return max(0, allowanceBeforeToday - todaySpend)
    }

    var budgetProgress: Double {
        guard totalMonthlyBudgetLimit > 0 else { return 0 }
        return min(max(thisMonthExpenses / totalMonthlyBudgetLimit, 0), 1.0)
    }

    var topCategories: [WatchCategorySpend] {
        guard let bundle = activeBundle else { return [] }
        let cal = Calendar.current
        let now = Date()
        let monthExpenses = bundle.transactions.filter {
            $0.type == .expense && cal.isDate($0.date, equalTo: now, toGranularity: .month)
        }
        return bundle.categories
            .filter { $0.budgetLimit > 0 }
            .map { cat in
                let spent = monthExpenses.filter { $0.categoryId == cat.id }.reduce(0) { $0 + $1.amount }
                return WatchCategorySpend(
                    id: cat.id,
                    name: cat.name,
                    iconName: cat.iconName,
                    colorHex: cat.colorHex,
                    spent: spent,
                    limit: cat.budgetLimit
                )
            }
            .sorted { $0.progress > $1.progress }
    }

    func togglePrivacyMode() {
        isPrivacyMode.toggle()
        BudgetSharedBridge.setPrivacyModeEnabled(isPrivacyMode)
        WidgetCenter.shared.reloadAllTimelines()
        WKInterfaceDevice.current().play(.click)
    }

    var netWorth: Double {
        guard let b = activeBundle else { return 0 }
        let savings = b.savingsGoals.reduce(0) { $0 + $1.currentAmount }
        let debts = b.debts.reduce(0) { $0 + $1.totalBalance }
        return savings + b.manualAssetsBalance - debts
    }

    // MARK: - Actions

    func switchAccount(to id: UUID) {
        activeAccountId = id
        syncWatchWidgetSnapshot()
        broadcastSyncPacket()
    }

    func logQuickTransaction(
        title: String,
        amount: Double,
        type: TransactionType = .expense,
        cardId: UUID? = nil,
        categoryName: String? = nil
    ) {
        guard let profile = activeProfile,
              let idx = bundles.firstIndex(where: { $0.accountId == profile.id }) else { return }

        let fallbackCat = bundles[idx].categories.first(where: { $0.name == categoryName })?.id
            ?? bundles[idx].transactions.first(where: { $0.title == title })?.categoryId
            ?? bundles[idx].categories.first(where: {
            $0.name.localizedCaseInsensitiveContains("Food")
        })?.id ?? bundles[idx].categories.first?.id ?? UUID()

        let tx = AppTransaction(
            title: title,
            amount: amount,
            type: type,
            categoryId: fallbackCat,
            date: Date(),
            locationName: "Apple Watch",
            notes: "Quick logged via H² Watch",
            paymentMethod: .applePay,
            cardId: cardId ?? bundles[idx].cards.first?.id,
            tags: [WatchSharedConstants.watchOriginTag]
        )

        bundles[idx].transactions.insert(tx, at: 0)
        applyCardDelta(for: tx, inBundleAt: idx)

        bundles[idx].updatedAt = Date()
        WKInterfaceDevice.current().play(.success)
        persistLocally()

        // Queue the expense for guaranteed delivery; the iPhone imports each ID only once.
        let item = WatchOutboxItem(accountId: profile.id, transaction: tx)
        outbox.append(item)
        saveOutbox()
        send(item)
        broadcastSyncPacket()
    }

    private func applyCardDelta(for tx: AppTransaction, inBundleAt idx: Int) {
        guard let cid = tx.cardId,
              let cIdx = bundles[idx].cards.firstIndex(where: { $0.id == cid }) else { return }
        let delta = (tx.type == .expense ? 1.0 : -1.0) * tx.amount
        bundles[idx].cards[cIdx].currentBalance += (bundles[idx].cards[cIdx].isCredit ? delta : -delta)
    }

    // MARK: - Outbox (Watch → iPhone)

    private func loadOutbox() {
        guard let data = UserDefaults.standard.data(forKey: WatchSharedConstants.outboxDefaultsKey) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        outbox = (try? decoder.decode([WatchOutboxItem].self, from: data)) ?? []
    }

    private func saveOutbox() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(outbox) {
            UserDefaults.standard.set(data, forKey: WatchSharedConstants.outboxDefaultsKey)
        }
    }

    private func send(_ item: WatchOutboxItem) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(item.transaction) else { return }
        WCSession.default.transferUserInfo([
            WatchSharedConstants.watchTransactionKey: data,
            WatchSharedConstants.watchAccountIdKey: item.accountId.uuidString
        ])
    }

    /// Re-queues unconfirmed expenses that aren't already waiting in WatchConnectivity's queue.
    private func resendUnconfirmedOutbox() {
        guard !outbox.isEmpty, WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let queuedIds: Set<UUID> = Set(WCSession.default.outstandingUserInfoTransfers.compactMap { transfer in
            guard let data = transfer.userInfo[WatchSharedConstants.watchTransactionKey] as? Data else { return nil }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return (try? decoder.decode(AppTransaction.self, from: data))?.id
        })
        for item in outbox where !queuedIds.contains(item.transaction.id) {
            send(item)
        }
    }

    /// Drops expenses the iPhone now has, and keeps showing the rest until it does.
    private func reconcileOutbox(with packet: H2CrossDeviceSyncPacket, allowedIds: Set<UUID>) {
        guard !outbox.isEmpty else { return }
        var remoteIds: [UUID: Set<UUID>] = [:]
        for bundle in packet.bundles {
            remoteIds[bundle.accountId, default: []].formUnion(bundle.transactions.map(\.id))
        }
        let before = outbox.count
        outbox.removeAll { item in
            !allowedIds.contains(item.accountId) || remoteIds[item.accountId]?.contains(item.transaction.id) == true
        }
        for item in outbox {
            guard let idx = bundles.firstIndex(where: { $0.accountId == item.accountId }),
                  !bundles[idx].transactions.contains(where: { $0.id == item.transaction.id }) else { continue }
            bundles[idx].transactions.insert(item.transaction, at: 0)
            applyCardDelta(for: item.transaction, inBundleAt: idx)
        }
        if outbox.count != before { saveOutbox() }
    }

    /// Asks the iPhone for data when the Watch has none yet.
    /// Asks when the app opens or the iPhone comes back in range. This also wakes BUDget on the iPhone, so not more than once a minute.
    private func requestFreshSnapshot() {
        guard profiles.isEmpty || Date().timeIntervalSince(lastSnapshotRequest) > 60 else { return }
        requestSnapshot()
    }

    private func requestSnapshot() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return }
        lastSnapshotRequest = Date()
        session.sendMessage([WatchSharedConstants.watchSnapshotRequestKey: true], replyHandler: nil, errorHandler: nil)
    }

    func toggleBillPaid(_ billId: UUID) {
        guard let profile = activeProfile,
              let idx = bundles.firstIndex(where: { $0.accountId == profile.id }),
              let bIdx = bundles[idx].monthlyBills.firstIndex(where: { $0.id == billId }) else { return }
        bundles[idx].monthlyBills[bIdx].isPaidThisMonth.toggle()
        bundles[idx].updatedAt = Date()
        WKInterfaceDevice.current().play(.click)
        persistLocally()
        broadcastSyncPacket()
    }

    /// Coming back to the app shows the latest, even if it was open earlier.
    func appOpened() {
        pullRemoteSync()
        requestFreshSnapshot()
    }

    /// "Sync Now" reads what already arrived, then asks the iPhone for anything newer.
    func syncNow() {
        pullRemoteSync()
        requestSnapshot()
    }

    /// When the iPhone last sent a snapshot. From then on only the iPhone decides what's shown,
    /// because the iCloud copy leaves out accounts that sync with BUDget Cloud.
    private var lastPhoneSync: Date? {
        get { UserDefaults.standard.object(forKey: WatchSharedConstants.lastPhoneSyncKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: WatchSharedConstants.lastPhoneSyncKey) }
    }

    func pullRemoteSync() {
        if lastPhoneSync == nil {
            NSUbiquitousKeyValueStore.default.synchronize()
            if let cloud = NSUbiquitousKeyValueStore.default.data(forKey: WatchSharedConstants.icloudKey),
               let packet = decodePacket(cloud) {
                mergeRemotePacket(packet)
            }
            let shared = UserDefaults(suiteName: WatchSharedConstants.appGroupID) ?? .standard
            if let groupData = shared.data(forKey: WatchSharedConstants.appGroupPacketKey),
               let packet = decodePacket(groupData) {
                mergeRemotePacket(packet)
            }
        }
        if WCSession.isSupported(), WCSession.default.activationState == .activated {
            let ctx = WCSession.default.receivedApplicationContext
            if ctx[WatchSharedConstants.eraseKey] != nil {
                eraseEverything()
            } else if let data = ctx["syncPacket"] as? Data,
               let packet = decodePacket(data) {
                mergeRemotePacket(packet, fromPairedPhone: true)
            }
        }
    }

    // MARK: - Persistence & Sync Transport

    private func loadInitialState() {
        // Try iCloud KVS -> App Group -> SwiftData (never seed personal data on clean install)
        pullRemoteSync()

        if profiles.isEmpty, let container {
            let ctx = container.mainContext
            if let saved = try? ctx.fetch(FetchDescriptor<SDWatchVault>()).first,
               let packet = decodePacket(saved.packetData) {
                mergeRemotePacket(packet, fromPairedPhone: true)
                return
            }
        }
    }

    private func makePacket() -> H2CrossDeviceSyncPacket {
        H2CrossDeviceSyncPacket(
            profiles: profiles,
            bundles: bundles,
            activeAccountId: activeAccountId,
            lastSyncedAt: Date(),
            sourceDeviceName: "Apple Watch",
            quickEntries: quickEntriesByAccount,
            budCoinStyleRaw: budCoinStyleRaw,
            activeAppIconRaw: buddyOutfitRaw,
            openPasses: openPasses
        )
    }

    private static func buildWatchCardPerks(from cards: [WalletCard]) -> [WidgetCardPerkSummary] {
        guard !cards.isEmpty else { return [] }
        let slots: [(cat: String, keywords: [String])] = [
            ("Groceries", ["cobalt", "grocer", "scene", "scotiabank gold", "koho", "tangerine"]),
            ("Dining", ["cobalt", "amex", "dining", "restaurant", "scene", "koho"]),
            ("Gas & EV", ["gas", "fuel", "triangle", "costco", "cibc"]),
            ("Travel", ["passport", "aeroplan", "avion", "travel", "wealthsimple", "koho"]),
            ("Everyday", ["rogers", "koho", "wealthsimple"])
        ]
        return slots.compactMap { slot in
            let ranked = cards.max { lhs, rhs in
                let lScore = perkScore(card: lhs, keywords: slot.keywords)
                let rScore = perkScore(card: rhs, keywords: slot.keywords)
                return lScore < rScore
            }
            guard let best = ranked else { return nil }
            let bonus = slot.keywords.contains { kw in
                "\(best.nickname) \(best.issuer)".lowercased().contains(kw)
            } ? 2.0 : 0.0
            return WidgetCardPerkSummary(
                category: slot.cat,
                cardName: best.nickname.isEmpty ? best.issuer : best.nickname,
                last4: best.last4,
                cashbackPercent: max(best.cashbackPercent, best.cashbackPercent + bonus),
                rewardsPoints: best.rewardsPoints,
                colorHex: best.colorStartHex,
                endColorHex: best.colorEndHex,
                finishStyleRaw: best.finishStyle,
                customEmoji: best.customEmoji,
                customIcon: best.customIcon,
                accentTagText: best.accentTagText,
                textColorHex: best.textStyleHex
            )
        }
    }

    private static func perkScore(card: WalletCard, keywords: [String]) -> Double {
        let hay = "\(card.nickname) \(card.issuer)".lowercased()
        let bonus = keywords.contains(where: { hay.contains($0) }) ? 20.0 : 0.0
        return card.cashbackPercent * 10.0 + bonus + (card.isApplePayLinked ? 2.5 : 0)
    }

    private func persistLocally() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(makePacket()) else { return }

        if let container {
            let ctx = container.mainContext
            if let existing = try? ctx.fetch(FetchDescriptor<SDWatchVault>()).first {
                existing.packetData = data
                existing.updatedAt = Date()
            } else {
                ctx.insert(SDWatchVault(packetData: data))
            }
            try? ctx.save()
        }
        syncWatchWidgetSnapshot()
    }

    private func syncWatchWidgetSnapshot() {
        let profile = activeProfile
        BudgetSharedBridge.setActiveCurrency(
            code: profile?.currency.rawValue ?? "CAD",
            localeIdentifier: localeIdentifier
        )
        BudgetSharedBridge.setAccent(
            fill: activeAccent.fillHex,
            glow: activeAccent.glowHex
        )
        BudgetSharedBridge.setPrivacyModeEnabled(isPrivacyMode)

        guard let bundle = activeBundle else {
            WidgetCenter.shared.reloadAllTimelines()
            return
        }

        let cal = Calendar.current
        let now = Date()
        let monthExpenses = bundle.transactions.filter {
            $0.type == .expense && cal.isDate($0.date, equalTo: now, toGranularity: .month)
        }
        let todaySpend = bundle.transactions
            .filter { $0.type == .expense && cal.isDateInToday($0.date) }
            .reduce(0) { $0 + $1.amount }
        let daysInMonth = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        let currentDay = cal.component(.day, from: now)
        let daysRemaining = max(1, daysInMonth - currentDay + 1)

        let catSnapshots = bundle.categories.map { cat in
            let spent = monthExpenses.filter { $0.categoryId == cat.id }.reduce(0) { $0 + $1.amount }
            return WidgetCategorySnapshot(
                id: cat.id,
                name: cat.name,
                budgetLimit: cat.budgetLimit,
                spent: spent,
                colorHex: cat.colorHex,
                iconName: cat.iconName
            )
        }

        let billSnapshots = bundle.monthlyBills.map { bill in
            WidgetBillSnapshot(
                id: bill.id,
                name: bill.name,
                amount: bill.amount,
                reimbursement: bill.reimbursement,
                dayOfMonth: bill.dayOfMonth,
                group: bill.group,
                isPaidThisMonth: bill.isPaidThisMonth,
                iconName: bill.iconName,
                colorHex: bill.colorHex
            )
        }

        let goalSnapshots = bundle.savingsGoals.map { goal in
            WidgetGoalSnapshot(
                id: goal.id,
                name: goal.name,
                currentAmount: goal.currentAmount,
                targetAmount: goal.targetAmount,
                iconName: goal.iconName,
                colorHex: goal.colorHex
            )
        }

        let catLookup = Dictionary(uniqueKeysWithValues: bundle.categories.map { ($0.id, $0) })
        let txSnapshots = bundle.transactions.sorted { $0.date > $1.date }.prefix(6).map { tx in
            let cat = catLookup[tx.categoryId]
            return WidgetTransactionSnapshot(
                id: tx.id,
                title: tx.title,
                amount: tx.amount,
                isIncome: tx.type == .income,
                categoryName: cat?.name ?? "General",
                categoryColorHex: cat?.colorHex ?? activeAccent.fillHex,
                categoryIcon: cat?.iconName ?? (tx.type == .income ? "arrow.down.left.circle.fill" : "cart.fill"),
                date: tx.date
            )
        }

        let planIncome = bundle.incomeSources.reduce(0) { $0 + $1.amount }
        let planBills = bundle.monthlyBills.reduce(0) { $0 + $1.netAmount }
        let planDebt = bundle.debts.reduce(0) { $0 + $1.monthlyPayment }
        let activeDebts = bundle.debts.filter { $0.totalBalance > 0 }.sorted { $0.totalBalance > $1.totalBalance }
        let totalLoansDebt = activeDebts.reduce(0) { $0 + $1.totalBalance }

        let debitCards = bundle.cards.filter { !$0.isCredit }
        let creditCards = bundle.cards.filter(\.isCredit)
        let accountsCash = debitCards.reduce(0) { $0 + max(0, $1.currentBalance) } + max(0, bundle.manualAssetsBalance)
        let creditCardDebt = creditCards.reduce(0) { $0 + max(0, $1.currentBalance) }
        let allDebt = totalLoansDebt + creditCardDebt
        let cardSpendable = bundle.cards.reduce(0) { $0 + $1.available }
        let sortedAccounts = bundle.cards.sorted { $0.currentBalance > $1.currentBalance }
        let accountSummaries = sortedAccounts.prefix(4).map { card in
            WidgetAccountBalanceSummary(
                id: card.id,
                name: card.nickname,
                balance: card.currentBalance,
                isCredit: card.isCredit,
                colorHex: card.colorStartHex,
                last4: card.last4
            )
        }
        let koho = bundle.cards.first { $0.nickname.localizedCaseInsensitiveContains("KOHO") || $0.issuer.localizedCaseInsensitiveContains("KOHO") }
        let quick = quickEntries.prefix(4).map {
            WidgetQuickEntry(title: $0.title, amount: $0.amount, categoryName: $0.categoryName, icon: $0.icon)
        }

        let walletCardSummaries = sortedAccounts.prefix(8).map { card in
            WidgetWalletCardSummary(
                id: card.id,
                nickname: card.nickname.isEmpty ? card.issuer : card.nickname,
                issuer: card.issuer,
                networkRaw: card.network.rawValue,
                last4: card.last4,
                isCredit: card.isCredit,
                available: card.available,
                currentBalance: card.currentBalance,
                creditLimit: card.creditLimit,
                cashbackPercent: card.cashbackPercent,
                rewardsPoints: card.rewardsPoints,
                colorStartHex: card.colorStartHex,
                colorEndHex: card.colorEndHex,
                finishStyleRaw: card.finishStyle,
                customEmoji: card.customEmoji,
                customIcon: card.customIcon,
                accentTagText: card.accentTagText,
                textColorHex: card.textStyleHex
            )
        }
        let bestCardPerks = Self.buildWatchCardPerks(from: bundle.cards)
        let currentPasses = openPasses.isEmpty ? WatchPassBridge.load() : openPasses

        let snapshot = WidgetBudgetSnapshot(
            netBalance: netBalance,
            totalIncome: thisMonthIncome,
            totalExpense: thisMonthExpenses,
            totalBudgetLimit: totalMonthlyBudgetLimit,
            planTotalIncome: planIncome,
            planFixedBills: planBills,
            planTotalDebt: planDebt,
            planProjectedSavings: planIncome - planBills - planDebt,
            todaySpend: todaySpend,
            safeToSpendToday: safeToSpendToday,
            projectedMonthEndSpend: (thisMonthExpenses / Double(max(1, currentDay))) * Double(daysInMonth),
            daysRemainingInMonth: daysRemaining,
            categories: catSnapshots,
            upcomingBills: billSnapshots,
            savingsGoals: goalSnapshots,
            recentTransactions: txSnapshots,
            dailySpendSeries: [],
            lastUpdated: now,
            quickEntries: quick.isEmpty ? nil : quick,
            kohoSpendable: koho?.available ?? (bundle.cards.isEmpty ? nil : cardSpendable),
            kohoCoverRemaining: koho?.overdraftLimit.map { max(0, $0 + min(0, koho?.currentBalance ?? 0)) },
            kohoCoverLimit: koho?.overdraftLimit,
            totalDebtRemaining: totalLoansDebt,
            activeDebtCount: activeDebts.count,
            topDebtName: activeDebts.first?.name,
            topDebtBalance: activeDebts.first?.totalBalance,
            topDebtAPR: activeDebts.first?.interestRateAPR,
            totalAccountsCash: accountsCash,
            totalCardCashAvailable: cardSpendable,
            totalCreditCardDebt: creditCardDebt,
            totalAllDebt: allDebt,
            accountCount: bundle.cards.count,
            topAccountName: sortedAccounts.first?.nickname,
            topAccountBalance: sortedAccounts.first?.currentBalance,
            accountSummaries: accountSummaries,
            bestCardPerks: bestCardPerks.isEmpty ? nil : bestCardPerks,
            walletCards: walletCardSummaries.isEmpty ? nil : walletCardSummaries,
            openPasses: currentPasses.isEmpty ? nil : currentPasses,
            budCoinStyleRaw: budCoinStyleRaw,
            buddyOutfitRaw: buddyOutfitRaw
        )
        BudgetSharedBridge.saveSnapshot(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func broadcastSyncPacket() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let raw = try? encoder.encode(makePacket()) else { return }

        let shared = UserDefaults(suiteName: WatchSharedConstants.appGroupID) ?? .standard
        shared.set(raw, forKey: WatchSharedConstants.appGroupPacketKey)

        let compressed = (try? (raw as NSData).compressed(using: .lzfse) as Data) ?? raw
        if lastPhoneSync == nil, compressed.count < 900_000 {
            NSUbiquitousKeyValueStore.default.set(compressed, forKey: WatchSharedConstants.icloudKey)
            NSUbiquitousKeyValueStore.default.synchronize()
        }

        if WCSession.isSupported() {
            let session = WCSession.default
            if session.activationState == .activated {
                try? session.updateApplicationContext(["syncPacket": compressed])
                if session.isReachable {
                    session.sendMessageData(compressed, replyHandler: nil, errorHandler: nil)
                }
            }
        }
        lastSyncAt = Date()
        syncStatus = "Synced • Watch"
    }

    /// The iPhone deleted its last account, so nothing of it stays here.
    private func eraseEverything() {
        guard !profiles.isEmpty || !outbox.isEmpty else { return }
        lastPhoneSync = nil
        UserDefaults.standard.removeObject(forKey: WatchSharedConstants.phoneAccountKey)
        profiles = []
        bundles = []
        quickEntriesByAccount = [:]
        activeAccountId = nil
        outbox = []
        saveOutbox()
        BudgetSharedBridge.clearSnapshot()
        persistLocally()
    }

    /// The paired iPhone decides which accounts are shown here. It only sends the open account & the ones connected to it.
    /// Anything that comes another way is limited to the owner accounts, so old test profiles can't come back.
    func mergeRemotePacket(_ packet: H2CrossDeviceSyncPacket, fromPairedPhone: Bool = false) {
        let ownerUsernames: Set<String> = ["h2", "h2e", "h2b"]
        let incomingOwners = fromPairedPhone ? packet.profiles : packet.profiles.filter {
            ownerUsernames.contains($0.username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        }
        guard !incomingOwners.isEmpty else { return }
        let isPhone = fromPairedPhone && packet.sourceDeviceName != "Apple Watch"
        // Every new snapshot from the iPhone replaces the copy here. One that was already read must not undo a tap made since.
        let isNewFromPhone = isPhone && packet.lastSyncedAt > (lastPhoneSync ?? .distantPast)
        if isPhone {
            // An older snapshot can arrive late, since big ones come as files.
            if let lastPhoneSync, packet.lastSyncedAt < lastPhoneSync, !profiles.isEmpty { return }
            lastPhoneSync = packet.lastSyncedAt
        }

        profiles = incomingOwners
        let allowedIds = Set(incomingOwners.map(\.id))
        for (id, entries) in packet.quickEntries ?? [:] { quickEntriesByAccount[id] = entries }
        bundles.removeAll { !allowedIds.contains($0.accountId) }

        for remote in packet.bundles where allowedIds.contains(remote.accountId) {
            if let idx = bundles.firstIndex(where: { $0.accountId == remote.accountId }) {
                if isNewFromPhone || remote.updatedAt > bundles[idx].updatedAt {
                    bundles[idx] = remote
                }
            } else {
                bundles.append(remote)
            }
        }
        if activeAccountId == nil || !allowedIds.contains(activeAccountId ?? UUID()) {
            activeAccountId = packet.activeAccountId.flatMap { allowedIds.contains($0) ? $0 : nil } ?? profiles.first?.id
        }
        // Opening another account on the iPhone opens it here too. Picking one here holds until then.
        if isPhone, let open = packet.activeAccountId, allowedIds.contains(open),
           UserDefaults.standard.string(forKey: WatchSharedConstants.phoneAccountKey) != open.uuidString {
            UserDefaults.standard.set(open.uuidString, forKey: WatchSharedConstants.phoneAccountKey)
            activeAccountId = open
        }
        // Only an iPhone snapshot can confirm delivery; the Watch's own cached copy must not.
        if packet.sourceDeviceName != "Apple Watch" {
            reconcileOutbox(with: packet, allowedIds: allowedIds)
        }
        if let style = packet.budCoinStyleRaw, !style.isEmpty {
            budCoinStyleRaw = style
            BudgetSharedBridge.setBudCoinStyle(style)
        }
        if let outfit = packet.activeAppIconRaw, !outfit.isEmpty {
            buddyOutfitRaw = outfit
            BudgetSharedBridge.setBuddyOutfitRaw(outfit)
        }
        if let remotePasses = packet.openPasses {
            openPasses = remotePasses
            WatchPassBridge.save(remotePasses)
        }
        if let telemetry = packet.watchTelemetry {
            telemetry.applyToAppGroup()
        }
        lastSyncAt = Date()
        syncStatus = "Synced from \(packet.sourceDeviceName)"
        persistLocally()
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    private func decodePacket(_ data: Data) -> H2CrossDeviceSyncPacket? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let direct = try? decoder.decode(H2CrossDeviceSyncPacket.self, from: data) {
            return direct
        }
        if let decompressed = try? (data as NSData).decompressed(using: .lzfse) as Data,
           let packet = try? decoder.decode(H2CrossDeviceSyncPacket.self, from: decompressed) {
            return packet
        }
        return nil
    }

    private func activateSyncChannels() {
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default,
            queue: .main
        ) { [weak self] _ in
            let store = self
            Task { @MainActor in
                store?.pullRemoteSync()
            }
        }
        NSUbiquitousKeyValueStore.default.synchronize()

        if WCSession.isSupported() {
            let session = WCSession.default
            session.delegate = self
            session.activate()
        }
    }
}

extension WatchFinanceStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            self.pullRemoteSync()
            self.resendUnconfirmedOutbox()
            self.requestFreshSnapshot()
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.requestFreshSnapshot()
        }
    }

    /// Large snapshots arrive as a file when they don't fit in an application context.
    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        // The file is removed once this method returns, so read it now.
        guard let data = try? Data(contentsOf: file.fileURL) else { return }
        Task { @MainActor in
            if let packet = self.decodePacket(data) {
                self.mergeRemotePacket(packet, fromPairedPhone: true)
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        if applicationContext[WatchSharedConstants.eraseKey] != nil {
            Task { @MainActor in self.eraseEverything() }
            return
        }
        guard let data = applicationContext["syncPacket"] as? Data else { return }
        Task { @MainActor in
            if let packet = self.decodePacket(data) {
                self.mergeRemotePacket(packet, fromPairedPhone: true)
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData messageData: Data) {
        Task { @MainActor in
            if let packet = self.decodePacket(messageData) {
                self.mergeRemotePacket(packet, fromPairedPhone: true)
            }
        }
    }
}
