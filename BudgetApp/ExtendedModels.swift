import Foundation
import SwiftUI

// MARK: - Merchant Auto-Rules

/// Rule that cleans up a merchant name and auto-assigns a category (and optionally a split) whenever a
/// transaction from Apple Pay links, Siri, bank feeds or statement imports matches `matchText`.
struct MerchantRule: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var matchText: String
    var cleanName: String?
    var categoryId: UUID?
    /// Split equally with every family member when a matching expense is logged.
    var splitWithFamily: Bool
    /// Split equally with these friends when a matching expense is logged.
    var splitFriendIds: [UUID]
    var isEnabled: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        matchText: String,
        cleanName: String? = nil,
        categoryId: UUID? = nil,
        splitWithFamily: Bool = false,
        splitFriendIds: [UUID] = [],
        isEnabled: Bool = true,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.matchText = matchText
        self.cleanName = cleanName
        self.categoryId = categoryId
        self.splitWithFamily = splitWithFamily
        self.splitFriendIds = splitFriendIds
        self.isEnabled = isEnabled
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, matchText, cleanName, categoryId, splitWithFamily, splitFriendIds, isEnabled, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        matchText = try c.decodeIfPresent(String.self, forKey: .matchText) ?? ""
        cleanName = try c.decodeIfPresent(String.self, forKey: .cleanName)
        categoryId = try c.decodeIfPresent(UUID.self, forKey: .categoryId)
        splitWithFamily = try c.decodeIfPresent(Bool.self, forKey: .splitWithFamily) ?? false
        splitFriendIds = try c.decodeIfPresent([UUID].self, forKey: .splitFriendIds) ?? []
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }

    var hasSplit: Bool { splitWithFamily || !splitFriendIds.isEmpty }

    /// Case/diacritic-insensitive "contains" on a normalised merchant string (punctuation and store numbers ignored).
    func matches(_ title: String) -> Bool {
        guard isEnabled else { return false }
        let needle = MerchantNormalizer.normalize(matchText)
        guard !needle.isEmpty else { return false }
        return MerchantNormalizer.normalize(title).contains(needle)
    }
}

enum MerchantNormalizer {
    /// Lowercases, strips diacritics, store numbers (#123), payment-processor prefixes and punctuation.
    static func normalize(_ raw: String) -> String {
        var text = raw.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current).lowercased()
        let prefixes = ["sq *", "sq*", "tst*", "tst *", "pp*", "paypal *", "pos ", "visa debit ", "interac ", "apple pay "]
        for prefix in prefixes where text.hasPrefix(prefix) {
            text.removeFirst(prefix.count)
        }
        text = text.replacingOccurrences(of: #"#\s*\d+"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"[^a-z0-9 ]"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\b\d{3,}\b"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// Stable grouping key for recurring-charge detection: first two meaningful words.
    static func merchantKey(_ raw: String) -> String {
        let stop: Set<String> = ["the", "inc", "ltd", "llc", "co", "com", "ca", "www", "online", "bill", "payment", "monthly", "subscription"]
        let words = normalize(raw).split(separator: " ").map(String.init).filter { !stop.contains($0) && $0.count > 1 }
        return words.prefix(2).joined(separator: " ")
    }
}

// MARK: - Friends, Going-Out Budgets & e-Transfer

nonisolated struct FriendLoanPayment: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var amount: Double
    var date: Date
    var note: String?
    var viaETransfer: Bool

    init(id: UUID = UUID(), amount: Double, date: Date = Date(), note: String? = nil, viaETransfer: Bool = false) {
        self.id = id
        self.amount = amount
        self.date = date
        self.note = note
        self.viaETransfer = viaETransfer
    }
}

nonisolated struct FriendLoanEntry: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var title: String
    var amount: Double
    var paidAmount: Double
    /// `true` when you lent money to the friend (they owe you); `false` when you borrowed from them (you owe them).
    var youLent: Bool
    var date: Date
    var dueDate: Date?
    var notes: String?
    var payments: [FriendLoanPayment]

    init(
        id: UUID = UUID(),
        title: String,
        amount: Double,
        paidAmount: Double = 0,
        youLent: Bool = true,
        date: Date = Date(),
        dueDate: Date? = nil,
        notes: String? = nil,
        payments: [FriendLoanPayment] = []
    ) {
        self.id = id
        self.title = title
        self.amount = amount
        self.paidAmount = paidAmount
        self.youLent = youLent
        self.date = date
        self.dueDate = dueDate
        self.notes = notes
        self.payments = payments
    }

    enum CodingKeys: String, CodingKey {
        case id, title, amount, paidAmount, youLent, date, dueDate, notes, payments
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Loan"
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
        paidAmount = try c.decodeIfPresent(Double.self, forKey: .paidAmount) ?? 0
        youLent = try c.decodeIfPresent(Bool.self, forKey: .youLent) ?? true
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        dueDate = try c.decodeIfPresent(Date.self, forKey: .dueDate)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        payments = try c.decodeIfPresent([FriendLoanPayment].self, forKey: .payments) ?? []
    }

    var remainingAmount: Double { max(0, amount - paidAmount) }
    var isSettled: Bool { remainingAmount <= 0.005 }
}

struct FriendContact: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var emoji: String
    /// Interac e-Transfer email or mobile number.
    var eTransferHandle: String
    var colorHex: String
    var loanEntries: [FriendLoanEntry]

    init(
        id: UUID = UUID(),
        name: String,
        emoji: String = "🙂",
        eTransferHandle: String = "",
        colorHex: String = "38BDF8",
        loanEntries: [FriendLoanEntry] = []
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.eTransferHandle = eTransferHandle
        self.colorHex = colorHex
        self.loanEntries = loanEntries
    }

    enum CodingKeys: String, CodingKey { case id, name, emoji, eTransferHandle, colorHex, loanEntries }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Friend"
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji) ?? "🙂"
        eTransferHandle = try c.decodeIfPresent(String.self, forKey: .eTransferHandle) ?? ""
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "38BDF8"
        loanEntries = try c.decodeIfPresent([FriendLoanEntry].self, forKey: .loanEntries) ?? []
    }

    var lentToFriendTotal: Double {
        loanEntries.filter(\.youLent).reduce(0) { $0 + $1.remainingAmount }
    }

    var borrowedFromFriendTotal: Double {
        loanEntries.filter { !$0.youLent }.reduce(0) { $0 + $1.remainingAmount }
    }

    /// Positive = friend owes you; negative = you owe friend.
    var netLoanBalance: Double {
        lentToFriendTotal - borrowedFromFriendTotal
    }
}

nonisolated enum ETransferDirection: String, CaseIterable, Identifiable, Codable, Sendable {
    case sent = "Sent"
    case requested = "Requested"
    case received = "Received"

    var id: String { rawValue }
}

nonisolated struct ETransferRecord: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var direction: ETransferDirection
    var personName: String
    var handle: String
    var amount: Double
    var reason: String
    var bankRawValue: String
    var date: Date
    var reference: String?

    init(
        id: UUID = UUID(),
        direction: ETransferDirection,
        personName: String,
        handle: String = "",
        amount: Double,
        reason: String,
        bank: ETransferBank = .koho,
        date: Date = Date(),
        reference: String? = nil
    ) {
        self.id = id
        self.direction = direction
        self.personName = personName
        self.handle = handle
        self.amount = amount
        self.reason = reason
        self.bankRawValue = bank.rawValue
        self.date = date
        self.reference = reference
    }
}

/// A night out / trip with its own budget. Every expense logged between `startedAt` and `endedAt`
/// (or now, while it's live) counts against it.
struct OutingBudget: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var title: String
    var emoji: String
    var budget: Double
    var startedAt: Date
    var endedAt: Date?
    var friendIds: [UUID]

    init(id: UUID = UUID(), title: String, emoji: String = "🎉", budget: Double, startedAt: Date = Date(), endedAt: Date? = nil, friendIds: [UUID] = []) {
        self.id = id
        self.title = title
        self.emoji = emoji
        self.budget = budget
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.friendIds = friendIds
    }

    enum CodingKeys: String, CodingKey { case id, title, emoji, budget, startedAt, endedAt, friendIds }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Night Out"
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji) ?? "🎉"
        budget = try c.decodeIfPresent(Double.self, forKey: .budget) ?? 0
        startedAt = try c.decodeIfPresent(Date.self, forKey: .startedAt) ?? Date()
        endedAt = try c.decodeIfPresent(Date.self, forKey: .endedAt)
        friendIds = try c.decodeIfPresent([UUID].self, forKey: .friendIds) ?? []
    }

    var isLive: Bool { endedAt == nil }

    /// A live outing has no upper bound, so charges stamped slightly ahead of the
    /// device clock (bank/Apple Pay timestamps) still count toward tonight's budget.
    func contains(_ date: Date, now: Date = Date()) -> Bool {
        guard date >= startedAt else { return false }
        guard let endedAt else { return true }
        return date <= endedAt
    }
}

/// Banks offering Interac e-Transfer. URLs are the banks' official web/universal-link entry points;
/// if the bank's app is installed iOS opens it, otherwise Safari.
enum ETransferBank: String, CaseIterable, Identifiable, Codable, Sendable {
    case koho = "KOHO"
    case scotiabank = "Scotiabank"
    case rbc = "RBC"
    case td = "TD"
    case bmo = "BMO"
    case cibc = "CIBC"
    case tangerine = "Tangerine"
    case simplii = "Simplii"
    case wealthsimple = "Wealthsimple"
    case desjardins = "Desjardins"
    case national = "National Bank"
    case eq = "EQ Bank"
    case neo = "Neo Financial"
    case rogers = "Rogers Bank"

    var id: String { rawValue }

    var entryURL: URL {
        let raw: String
        switch self {
        case .koho: raw = "https://web.koho.ca"
        case .scotiabank: raw = "https://www.scotiaonline.scotiabank.com"
        case .rbc: raw = "https://www1.royalbank.com/sgw1/olb/index-en/#/summary"
        case .td: raw = "https://easyweb.td.com"
        case .bmo: raw = "https://www1.bmo.com/banking/digital/login"
        case .cibc: raw = "https://www.cibconline.cibc.com"
        case .tangerine: raw = "https://www.tangerine.ca/app/"
        case .simplii: raw = "https://online.simplii.com"
        case .wealthsimple: raw = "https://my.wealthsimple.com/app/home"
        case .desjardins: raw = "https://accesd.mouv.desjardins.com"
        case .national: raw = "https://bvi.bnc.ca"
        case .eq: raw = "https://secure.eqbank.ca"
        case .neo: raw = "https://member.neofinancial.com"
        case .rogers: raw = "https://www.rogersbank.com/en/login"
        }
        return URL(string: raw)!
    }
}

enum ETransferComposer {
    /// Message to send a friend asking them to e-Transfer their share.
    static func requestMessage(friendName: String, amount: Double, reason: String, payeeHandle: String, localeIdentifier: String) -> String {
        let amountText = amount.formattedCurrency(localeIdentifier: localeIdentifier)
        var text = "Hey \(friendName)! Your share for \(reason) is \(amountText)."
        if !payeeHandle.trimmingCharacters(in: .whitespaces).isEmpty {
            text += " Please send it by Interac e-Transfer to \(payeeHandle)."
        } else {
            text += " Please send it by Interac e-Transfer when you can."
        }
        return text + " Thanks! 💜 (sent from BUDget)"
    }

    /// Note to paste into the bank's e-Transfer memo when paying someone.
    static func sendMemo(amount: Double, reason: String, localeIdentifier: String) -> String {
        "\(reason) — \(amount.formattedCurrency(localeIdentifier: localeIdentifier))"
    }

    /// `sms:` link with a prefilled body (iMessage / SMS) when the handle looks like a phone number.
    static func smsURL(handle: String, body: String) -> URL? {
        let digits = handle.filter { $0.isNumber || $0 == "+" }
        guard digits.count >= 7 else { return nil }
        var components = URLComponents()
        components.scheme = "sms"
        components.path = digits
        components.queryItems = [URLQueryItem(name: "body", value: body)]
        return components.url
    }

    /// `mailto:` link with a prefilled message when the handle looks like an email.
    static func mailURL(handle: String, subject: String, body: String) -> URL? {
        guard handle.contains("@") else { return nil }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = handle.trimmingCharacters(in: .whitespaces)
        components.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        return components.url
    }
}

/// Splits a bill with tip and tax. Rounds each share to the cent; the payer absorbs rounding drift.
enum BillSplitCalculator {
    struct Result: Equatable {
        let subtotal: Double
        let tax: Double
        let tip: Double
        let total: Double
        let perPerson: Double
        let payerShare: Double
    }

    static func split(subtotal: Double, taxPercent: Double, tipPercent: Double, people: Int) -> Result {
        let count = max(people, 1)
        let tax = (subtotal * taxPercent / 100).roundedToCents
        let tip = (subtotal * tipPercent / 100).roundedToCents
        let total = subtotal + tax + tip
        let perPerson = (total / Double(count)).roundedToCents
        let payerShare = (total - perPerson * Double(count - 1)).roundedToCents
        return Result(subtotal: subtotal, tax: tax, tip: tip, total: total, perPerson: perPerson, payerShare: payerShare)
    }
}

extension Double {
    var roundedToCents: Double { (self * 100).rounded() / 100 }
}
