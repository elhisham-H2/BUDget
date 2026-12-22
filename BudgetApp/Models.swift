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

enum SupportedCurrency: String, CaseIterable, Identifiable, Codable, Sendable {
    case cad = "CAD"
    case usd = "USD"
    case eur = "EUR"
    case gbp = "GBP"

    var id: String { rawValue }

    var localeIdentifier: String {
        switch self {
        case .cad: return "en_CA"
        case .usd: return "en_US"
        case .eur: return "en_IE"
        case .gbp: return "en_GB"
        }
    }

    var symbolPrefix: String {
        switch self {
        case .cad: return "CA$"
        case .usd: return "US$"
        case .eur: return "€"
        case .gbp: return "£"
        }
    }
}

// MARK: - Multi-User Authentication & Family Models

enum AccountRole: String, CaseIterable, Identifiable, Codable, Sendable {
    case owner = "Owner"
    case personal = "Personal"
    case spouse = "Spouse / Partner"
    case kid = "Kid / Teen"
    case roommate = "Roommate"

    var id: String { rawValue }

    var isKidMode: Bool { self == .kid }

    var canManageDebtsAndBlueprint: Bool {
        self == .owner || self == .personal || self == .spouse
    }

    var iconName: String {
        switch self {
        case .owner: return "crown.fill"
        case .personal: return "person.crop.circle.fill"
        case .spouse: return "heart.circle.fill"
        case .kid: return "figure.and.child.holdinghands"
        case .roommate: return "person.2.fill"
        }
    }

    var badgeColorHex: String {
        switch self {
        case .owner: return "7C3AED"
        case .personal: return "9333EA"
        case .spouse: return "EC4899"
        case .kid: return "10B981"
        case .roommate: return "3B82F6"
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

    static func hashPassword(_ password: String, salt: String) -> String {
        let combined = "\(salt)::\(password)"
        let digest = SHA256.hash(data: Data(combined.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    func verifyPassword(_ password: String) -> Bool {
        if passwordHash.isEmpty { return true }
        return Self.hashPassword(password, salt: salt) == passwordHash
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

// MARK: - Wallet, Cards & Apple Pay Models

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
        dueDayOfMonth: Int = 15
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
        paymentMethod: PaymentMethod = .card,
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
        paymentMethod = try container.decodeIfPresent(PaymentMethod.self, forKey: .paymentMethod) ?? .card
        cardId = try container.decodeIfPresent(UUID.self, forKey: .cardId)
        splitId = try container.decodeIfPresent(UUID.self, forKey: .splitId)
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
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

struct DebtItem: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var monthlyPayment: Double
    var totalBalance: Double
    var isPaidThisMonth: Bool
    var interestRateAPR: Double

    enum CodingKeys: String, CodingKey {
        case id, name, monthlyPayment, totalBalance, isPaidThisMonth, interestRateAPR
    }

    init(
        id: UUID = UUID(),
        name: String,
        monthlyPayment: Double,
        totalBalance: Double = 0.0,
        isPaidThisMonth: Bool = false,
        interestRateAPR: Double = 19.99
    ) {
        self.id = id
        self.name = name
        self.monthlyPayment = monthlyPayment
        self.totalBalance = totalBalance
        self.isPaidThisMonth = isPaidThisMonth
        self.interestRateAPR = interestRateAPR
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        monthlyPayment = try container.decode(Double.self, forKey: .monthlyPayment)
        totalBalance = try container.decode(Double.self, forKey: .totalBalance)
        isPaidThisMonth = try container.decodeIfPresent(Bool.self, forKey: .isPaidThisMonth) ?? false
        interestRateAPR = try container.decodeIfPresent(Double.self, forKey: .interestRateAPR) ?? 19.99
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

    enum CodingKeys: String, CodingKey {
        case accountId, categories, transactions, monthlyBills, incomeSources, debts, savingsGoals, cards, familyMembers, billSplits, manualAssetsBalance, netWorthHistory, updatedAt
    }

    init(
        accountId: UUID,
        categories: [BudgetCategory] = [],
        transactions: [AppTransaction] = [],
        monthlyBills: [MonthlyBill] = [],
        incomeSources: [IncomeSource] = [],
        debts: [DebtItem] = [],
        savingsGoals: [SavingsGoal] = [],
        cards: [WalletCard] = [],
        familyMembers: [FamilyMember] = [],
        billSplits: [SharedBillSplit] = [],
        manualAssetsBalance: Double = 0.0,
        netWorthHistory: [NetWorthSnapshot] = [],
        updatedAt: Date = Date()
    ) {
        self.accountId = accountId
        self.categories = categories
        self.transactions = transactions
        self.monthlyBills = monthlyBills
        self.incomeSources = incomeSources
        self.debts = debts
        self.savingsGoals = savingsGoals
        self.cards = cards
        self.familyMembers = familyMembers
        self.billSplits = billSplits
        self.manualAssetsBalance = manualAssetsBalance
        self.netWorthHistory = netWorthHistory
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        accountId = try container.decode(UUID.self, forKey: .accountId)
        categories = try container.decodeIfPresent([BudgetCategory].self, forKey: .categories) ?? []
        transactions = try container.decodeIfPresent([AppTransaction].self, forKey: .transactions) ?? []
        monthlyBills = try container.decodeIfPresent([MonthlyBill].self, forKey: .monthlyBills) ?? []
        incomeSources = try container.decodeIfPresent([IncomeSource].self, forKey: .incomeSources) ?? []
        debts = try container.decodeIfPresent([DebtItem].self, forKey: .debts) ?? []
        savingsGoals = try container.decodeIfPresent([SavingsGoal].self, forKey: .savingsGoals) ?? []
        cards = try container.decodeIfPresent([WalletCard].self, forKey: .cards) ?? []
        familyMembers = try container.decodeIfPresent([FamilyMember].self, forKey: .familyMembers) ?? []
        billSplits = try container.decodeIfPresent([SharedBillSplit].self, forKey: .billSplits) ?? []
        manualAssetsBalance = try container.decodeIfPresent(Double.self, forKey: .manualAssetsBalance) ?? 0.0
        netWorthHistory = try container.decodeIfPresent([NetWorthSnapshot].self, forKey: .netWorthHistory) ?? []
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

struct BudgetBackupArchive: Codable, Sendable {
    let exportedAt: Date
    let appVersion: String
    let accountName: String?
    let categories: [BudgetCategory]
    let transactions: [AppTransaction]
    let monthlyBills: [MonthlyBill]
    let incomeSources: [IncomeSource]
    let debts: [DebtItem]
    let savingsGoals: [SavingsGoal]
    let cards: [WalletCard]?
    let familyMembers: [FamilyMember]?
    let billSplits: [SharedBillSplit]?

    init(
        exportedAt: Date = Date(),
        appVersion: String = "3.0",
        accountName: String? = nil,
        categories: [BudgetCategory],
        transactions: [AppTransaction],
        monthlyBills: [MonthlyBill],
        incomeSources: [IncomeSource],
        debts: [DebtItem],
        savingsGoals: [SavingsGoal],
        cards: [WalletCard]? = nil,
        familyMembers: [FamilyMember]? = nil,
        billSplits: [SharedBillSplit]? = nil
    ) {
        self.exportedAt = exportedAt
        self.appVersion = appVersion
        self.accountName = accountName
        self.categories = categories
        self.transactions = transactions
        self.monthlyBills = monthlyBills
        self.incomeSources = incomeSources
        self.debts = debts
        self.savingsGoals = savingsGoals
        self.cards = cards
        self.familyMembers = familyMembers
        self.billSplits = billSplits
    }
}

struct H2CrossDeviceSyncPacket: Codable, Sendable {
    var profiles: [UserAccountProfile]
    var bundles: [AccountLedgerBundle]
    var activeAccountId: UUID?
    var lastSyncedAt: Date
    var sourceDeviceName: String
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
        return formatter.string(from: NSNumber(value: self)) ?? String(format: "CA$%.2f", self)
    }

    func formattedCurrency(privacyHidden: Bool, localeIdentifier: String = ActiveCurrencyConfig.localeIdentifier) -> String {
        privacyHidden ? "••••" : formattedCurrency(localeIdentifier: localeIdentifier)
    }
}
