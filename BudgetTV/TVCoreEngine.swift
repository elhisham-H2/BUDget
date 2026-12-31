import Foundation
import SwiftUI
import Combine
import CryptoKit
import SwiftData
import Network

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
}

enum H2Theme {
    static let obsidianBlack = Color(red: 0.016, green: 0.008, blue: 0.035)
    static let obsidianSurface = Color(red: 0.055, green: 0.027, blue: 0.106)
    static let royalPurple = Color(red: 0.486, green: 0.227, blue: 0.929)
    static let orchidGlow = Color(red: 0.753, green: 0.518, blue: 0.988)
}

enum TVSharedConstants {
    static let appGroupID = "group.ca.sheridancollege.BudgetApp"
    static let icloudKey = "h2_icloud_sync_packet_v1"
    static let icloudBudStyleKey = "h2_bud_coin_style_v1"
    static let icloudBuddyOutfitKey = "h2_active_outfit_raw_v1"
    static let appGroupPacketKey = "h2_shared_sync_packet_v1"
    static let bonjourType = "_h2finance-sync._tcp"
}

// MARK: - Wire-Compatible Models (Identical Schema to iPhone/iPad/Mac/Watch)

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

    var remainingAllowance: Double { max(0, monthlyAllowance - spentThisMonth) }
    var allowanceProgress: Double {
        guard monthlyAllowance > 0 else { return 0 }
        return min(max(spentThisMonth / monthlyAllowance, 0), 1.0)
    }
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

    var outstandingAmount: Double {
        shares.filter { !$0.isPaid }.reduce(0) { $0 + $1.shareAmount }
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
        case id, nickname, issuer, network, last4, isCredit, creditLimit, currentBalance, apr, cashbackPercent, isApplePayLinked, colorStartHex, colorEndHex, dueDayOfMonth, rewardsPoints, finishStyle, customIcon, customEmoji, accentTagText, textStyleHex, annualFee, annualCreditsUsed, annualCreditsTotal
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

    var utilization: Double {
        guard isCredit, creditLimit > 0 else { return 0 }
        return min(max(currentBalance / creditLimit, 0), 1.0)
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
        paymentMethod = try container.decodeIfPresent(PaymentMethod.self, forKey: .paymentMethod) ?? .card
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

    var progress: Double {
        guard targetAmount > 0 else { return 0 }
        return min(currentAmount / targetAmount, 1.0)
    }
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

struct TVOpenPassPayload: Codable, Identifiable, Hashable, Sendable {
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

struct H2CrossDeviceSyncPacket: Codable, Sendable {
    var profiles: [UserAccountProfile]
    var bundles: [AccountLedgerBundle]
    var activeAccountId: UUID?
    var lastSyncedAt: Date
    var sourceDeviceName: String
    var budCoinStyleRaw: String? = nil
    var activeAppIconRaw: String? = nil
    var openPasses: [TVOpenPassPayload]? = nil
}

struct TVSpendDayPoint: Identifiable {
    var id: String { label }
    let label: String
    let amount: Double
}

struct TVCategoryProgress: Identifiable, Sendable {
    let id: UUID
    let name: String
    let iconName: String
    let colorHex: String
    let spent: Double
    let limit: Double

    var progress: Double {
        guard limit > 0 else { return 0 }
        return min(max(spent / limit, 0), 1.0)
    }

    var percentage: Int {
        guard limit > 0 else { return 0 }
        return Int((spent / limit) * 100)
    }
}

// MARK: - SwiftData TV Vault

@Model
final class SDTVVault {
    @Attribute(.unique) var key: String
    var packetData: Data
    var updatedAt: Date

    init(key: String = "tv_packet_v1", packetData: Data, updatedAt: Date = Date()) {
        self.key = key
        self.packetData = packetData
        self.updatedAt = updatedAt
    }
}

extension Double {
    func tvCurrency(localeIdentifier: String = "en_CA", hidden: Bool = false) -> String {
        if hidden { return "••••" }
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: localeIdentifier)
        if let range = localeIdentifier.range(of: "@currency=") {
            let code = String(localeIdentifier[range.upperBound...])
            if !code.isEmpty {
                formatter.currencyCode = code
                if code == "OMR" || code == "KWD" || code == "BHD" {
                    formatter.minimumFractionDigits = 3
                    formatter.maximumFractionDigits = 3
                }
            }
        }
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

// MARK: - TV Finance Store + Bonjour & iCloud Sync

@MainActor
final class TVFinanceStore: ObservableObject {
    static let shared = TVFinanceStore()

    @Published var profiles: [UserAccountProfile] = []
    @Published var bundles: [AccountLedgerBundle] = []
    @Published var activeAccountId: UUID?
    @Published var isPrivacyMode: Bool = false
    @Published var isP2PSyncActive: Bool = false
    @Published var connectedPeers: [String] = []
    @Published var syncStatus: String = "iCloud KVS"
    @Published var openPasses: [TVOpenPassPayload] = []
    @Published var budCoinStyleRaw: String = UserDefaults.standard.string(forKey: TVSharedConstants.icloudBudStyleKey) ?? "Bronze Cent"
    @Published var buddyOutfitRaw: String = UserDefaults.standard.string(forKey: TVSharedConstants.icloudBuddyOutfitKey) ?? "classic"

    private var container: ModelContainer?
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var peerNames: [ObjectIdentifier: String] = [:]

    init() {
        self.container = try? ModelContainer(for: SDTVVault.self)
        loadInitialState()
        setupICloudObserver()
    }

    var activeProfile: UserAccountProfile? {
        profiles.first(where: { $0.id == activeAccountId }) ?? profiles.first
    }

    var activeBundle: AccountLedgerBundle? {
        guard let id = activeProfile?.id else { return nil }
        return bundles.first(where: { $0.accountId == id })
    }

    var activeAccent: H2ThemeAccent {
        activeProfile?.themeAccent ?? .royalPurple
    }

    var localeIdentifier: String {
        activeProfile?.currency.localeIdentifier ?? "en_CA"
    }

    var totalBudgetLimit: Double {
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
        return max(planIncome, thisMonthIncome) - thisMonthExpenses
    }

    var safeToSpendToday: Double {
        let cal = Calendar.current
        let now = Date()
        let daysInMonth = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        let currentDay = cal.component(.day, from: now)
        let daysRemaining = max(1, daysInMonth - currentDay + 1)
        let remaining = max(0, totalBudgetLimit - thisMonthExpenses)
        return remaining / Double(daysRemaining)
    }

    var netWorth: Double {
        guard let b = activeBundle else { return 0 }
        let savings = b.savingsGoals.reduce(0) { $0 + $1.currentAmount }
        let debts = b.debts.reduce(0) { $0 + $1.totalBalance }
        return savings + b.manualAssetsBalance - debts
    }

    var owedToYouTotal: Double {
        (activeBundle?.billSplits ?? []).reduce(0) { $0 + $1.outstandingAmount }
    }

    var last7DaysSpendPoints: [TVSpendDayPoint] {
        let cal = Calendar.current
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        let txs = activeBundle?.transactions ?? []
        return (0..<7).reversed().map { offset in
            let day = cal.date(byAdding: .day, value: -offset, to: Date()) ?? Date()
            let total = txs.filter { $0.type == .expense && cal.isDate($0.date, inSameDayAs: day) }
                .reduce(0) { $0 + $1.amount }
            return TVSpendDayPoint(label: formatter.string(from: day), amount: total)
        }
    }

    var categoryProgressRows: [TVCategoryProgress] {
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
                return TVCategoryProgress(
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

    // MARK: - Actions

    func switchAccount(to id: UUID) {
        activeAccountId = id
        broadcastSyncPacket()
    }

    func toggleBillPaid(_ billId: UUID) {
        guard let profile = activeProfile,
              let idx = bundles.firstIndex(where: { $0.accountId == profile.id }),
              let bIdx = bundles[idx].monthlyBills.firstIndex(where: { $0.id == billId }) else { return }
        bundles[idx].monthlyBills[bIdx].isPaidThisMonth.toggle()
        bundles[idx].updatedAt = Date()
        persistLocally()
        broadcastSyncPacket()
    }

    func pullRemoteSync() {
        NSUbiquitousKeyValueStore.default.synchronize()
        if let style = NSUbiquitousKeyValueStore.default.string(forKey: TVSharedConstants.icloudBudStyleKey), !style.isEmpty {
            budCoinStyleRaw = style
            UserDefaults.standard.set(style, forKey: TVSharedConstants.icloudBudStyleKey)
        }
        if let outfit = NSUbiquitousKeyValueStore.default.string(forKey: TVSharedConstants.icloudBuddyOutfitKey), !outfit.isEmpty {
            buddyOutfitRaw = outfit
            UserDefaults.standard.set(outfit, forKey: TVSharedConstants.icloudBuddyOutfitKey)
        }
        if let cloud = NSUbiquitousKeyValueStore.default.data(forKey: TVSharedConstants.icloudKey),
           let packet = decodePacket(cloud) {
            mergeRemotePacket(packet)
        }
        let shared = UserDefaults(suiteName: TVSharedConstants.appGroupID) ?? .standard
        if let groupData = shared.data(forKey: TVSharedConstants.appGroupPacketKey),
           let packet = decodePacket(groupData) {
            mergeRemotePacket(packet)
        }
    }

    func toggleP2PSync(_ enabled: Bool) {
        stopNetworkSync()
        isP2PSyncActive = false
    }

    // MARK: - Persistence

    private func loadInitialState() {
        pullRemoteSync()

        if profiles.isEmpty, let container {
            let ctx = container.mainContext
            if let saved = try? ctx.fetch(FetchDescriptor<SDTVVault>()).first,
               let packet = decodePacket(saved.packetData) {
                // Reuse the owner-only merge so a cached vault can't revive stale test profiles.
                mergeRemotePacket(packet)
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
            sourceDeviceName: "Apple TV",
            budCoinStyleRaw: budCoinStyleRaw,
            activeAppIconRaw: buddyOutfitRaw,
            openPasses: openPasses
        )
    }

    private func persistLocally() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(makePacket()), let container else { return }
        let ctx = container.mainContext
        if let existing = try? ctx.fetch(FetchDescriptor<SDTVVault>()).first {
            existing.packetData = data
            existing.updatedAt = Date()
        } else {
            ctx.insert(SDTVVault(packetData: data))
        }
        try? ctx.save()
    }

    func broadcastSyncPacket() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let raw = try? encoder.encode(makePacket()) else { return }
        let compressed = (try? (raw as NSData).compressed(using: .lzfse) as Data) ?? raw

        if compressed.count < 900_000 {
            NSUbiquitousKeyValueStore.default.set(compressed, forKey: TVSharedConstants.icloudKey)
            NSUbiquitousKeyValueStore.default.synchronize()
        }
        syncStatus = "Synced • Apple TV"
    }

    private func mergeRemotePacket(_ packet: H2CrossDeviceSyncPacket) {
        // Only the owner vaults (h2 / h2e / h2b) are mirrored on companion devices. The iPhone is the
        // source of truth for the account list, so stale test or demo profiles are dropped instead of merged.
        let ownerUsernames: Set<String> = ["h2", "h2e", "h2b"]
        let incomingOwners = packet.profiles.filter {
            ownerUsernames.contains($0.username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        }
        guard !incomingOwners.isEmpty else { return }

        profiles = incomingOwners
        let allowedIds = Set(incomingOwners.map(\.id))
        bundles.removeAll { !allowedIds.contains($0.accountId) }

        for remote in packet.bundles where allowedIds.contains(remote.accountId) {
            if let idx = bundles.firstIndex(where: { $0.accountId == remote.accountId }) {
                if remote.updatedAt > bundles[idx].updatedAt {
                    bundles[idx] = remote
                }
            } else {
                bundles.append(remote)
            }
        }
        if activeAccountId == nil || !allowedIds.contains(activeAccountId ?? UUID()) {
            activeAccountId = packet.activeAccountId.flatMap { allowedIds.contains($0) ? $0 : nil } ?? profiles.first?.id
        }
        if let style = packet.budCoinStyleRaw, !style.isEmpty {
            budCoinStyleRaw = style
            UserDefaults.standard.set(style, forKey: TVSharedConstants.icloudBudStyleKey)
        }
        if let outfit = packet.activeAppIconRaw, !outfit.isEmpty {
            buddyOutfitRaw = outfit
            UserDefaults.standard.set(outfit, forKey: TVSharedConstants.icloudBuddyOutfitKey)
        }
        if let passes = packet.openPasses {
            openPasses = passes
        }
        syncStatus = "Synced from \(packet.sourceDeviceName)"
        persistLocally()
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

    private func setupICloudObserver() {
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default,
            queue: .main
        ) { [weak self] _ in
            let service = self
            Task { @MainActor in service?.pullRemoteSync() }
        }
        NSUbiquitousKeyValueStore.default.synchronize()
    }

    // MARK: - Bonjour LAN Sync (iPhone / iPad / Mac <-> Apple TV)

    private func startNetworkSync() {
        guard listener == nil else { return }
        let params = NWParameters.tcp
        params.includePeerToPeer = true

        if let newListener = try? NWListener(using: params) {
            newListener.service = NWListener.Service(name: "Apple TV", type: TVSharedConstants.bonjourType)
            newListener.newConnectionHandler = { [weak self] conn in
                let service = self
                Task { @MainActor in service?.registerConnection(conn, label: "Apple Device") }
            }
            newListener.start(queue: .main)
            listener = newListener
        }

        let browseDesc = NWBrowser.Descriptor.bonjour(type: TVSharedConstants.bonjourType, domain: nil)
        let newBrowser = NWBrowser(for: browseDesc, using: params)
        newBrowser.browseResultsChangedHandler = { [weak self] results, _ in
            let service = self
            Task { @MainActor in
                guard let service else { return }
                for result in results {
                    if case let .service(name: name, type: _, domain: _, interface: _) = result.endpoint,
                       name != "Apple TV",
                       !service.peerNames.values.contains(name) {
                        let conn = NWConnection(to: result.endpoint, using: params)
                        service.registerConnection(conn, label: name)
                    }
                }
            }
        }
        newBrowser.start(queue: .main)
        browser = newBrowser
    }

    private func stopNetworkSync() {
        listener?.cancel()
        listener = nil
        browser?.cancel()
        browser = nil
        for c in connections.values { c.cancel() }
        connections.removeAll()
        peerNames.removeAll()
        connectedPeers = []
    }

    private func registerConnection(_ conn: NWConnection, label: String) {
        let key = ObjectIdentifier(conn)
        connections[key] = conn
        peerNames[key] = label
        conn.stateUpdateHandler = { [weak self] state in
            let service = self
            Task { @MainActor in
                guard let service else { return }
                switch state {
                case .ready:
                    service.connectedPeers = Array(Set(service.peerNames.values)).sorted()
                    service.receiveFramedData(from: conn)
                case .failed, .cancelled:
                    service.connections.removeValue(forKey: key)
                    service.peerNames.removeValue(forKey: key)
                    service.connectedPeers = Array(Set(service.peerNames.values)).sorted()
                default:
                    break
                }
            }
        }
        conn.start(queue: .main)
    }

    private func sendFramedData(_ data: Data, over conn: NWConnection) {
        var length = UInt32(data.count).bigEndian
        var frame = Data(bytes: &length, count: 4)
        frame.append(data)
        conn.send(content: frame, completion: .contentProcessed { _ in })
    }

    private func receiveFramedData(from conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] headerData, _, isComplete, error in
            guard let self, let headerData, headerData.count == 4, error == nil else {
                if isComplete || error != nil {
                    Task { @MainActor in conn.cancel() }
                }
                return
            }
            let length = headerData.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian }
            guard length > 0 && length < 5_000_000 else { return }

            conn.receive(minimumIncompleteLength: Int(length), maximumLength: Int(length)) { [weak self] bodyData, _, _, bodyError in
                guard let self else { return }
                if let bodyData, bodyError == nil {
                    Task { @MainActor in
                        if let packet = self.decodePacket(bodyData) {
                            self.mergeRemotePacket(packet)
                        }
                        self.receiveFramedData(from: conn)
                    }
                }
            }
        }
    }
}
