import Foundation
import SwiftUI
import Combine
import CryptoKit
import Security
import UserNotifications
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins
#if canImport(WidgetKit)
import WidgetKit
#endif
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Vault Models

nonisolated enum VaultItemKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case membership = "Membership & Rewards"
    case creditCard = "Credit Card"
    case debitCard = "Debit Card"
    case driversLicense = "Driver's Licence"
    case healthCard = "Health Card"
    case passport = "Passport"
    case idCard = "ID Card"
    case insurance = "Insurance"
    case giftCard = "Gift Card"
    case ticket = "Ticket & Pass"
    case other = "Other"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .membership: return "star.circle.fill"
        case .creditCard: return "creditcard.fill"
        case .debitCard: return "creditcard"
        case .driversLicense: return "car.fill"
        case .healthCard: return "cross.case.fill"
        case .passport: return "globe.americas.fill"
        case .idCard: return "person.text.rectangle.fill"
        case .insurance: return "shield.lefthalf.filled"
        case .giftCard: return "gift.fill"
        case .ticket: return "ticket.fill"
        case .other: return "wallet.pass.fill"
        }
    }

    var defaultColorHex: String {
        switch self {
        case .membership: return "1F2937"
        case .creditCard: return "7C3AED"
        case .debitCard: return "0EA5E9"
        case .driversLicense: return "2563EB"
        case .healthCard: return "059669"
        case .passport: return "1E3A8A"
        case .idCard: return "475569"
        case .insurance: return "0D9488"
        case .giftCard: return "DB2777"
        case .ticket: return "F59E0B"
        case .other: return "6B7280"
        }
    }

    /// Government IDs and payment cards hold the most sensitive data.
    var isHighlySensitive: Bool {
        switch self {
        case .creditCard, .debitCard, .driversLicense, .healthCard, .passport, .idCard: return true
        default: return false
        }
    }

    /// Opens without Face ID: passes, so they're quick at the till, & the health card, so someone helping in an emergency can find it.
    var opensFreely: Bool {
        switch self {
        case .membership, .giftCard, .ticket, .healthCard: return true
        default: return false
        }
    }

    /// Needs the documents PIN on top of Face ID, every time it's opened.
    var needsPIN: Bool { self == .driversLicense || self == .passport || self == .idCard }

    var isPaymentCard: Bool { self == .creditCard || self == .debitCard }

    var numberLabel: String {
        switch self {
        case .creditCard, .debitCard: return "Last 4 digits"
        case .driversLicense: return "Licence number"
        case .healthCard: return "Health card number"
        case .passport: return "Passport number"
        case .idCard: return "ID number"
        case .insurance: return "Policy / member ID"
        case .membership: return "Member number"
        case .giftCard: return "Card number"
        case .ticket: return "Booking / ticket number"
        case .other: return "Number"
        }
    }

    var secondaryLabel: String? {
        switch self {
        case .healthCard: return "Version code"
        case .passport: return "Nationality"
        case .driversLicense: return "Class"
        case .insurance: return "Group number"
        case .giftCard: return "Balance"
        case .membership: return "Points balance"
        default: return nil
        }
    }
}

enum VaultBarcodeFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case none = "None"
    case qr = "QR Code"
    case code128 = "Code 128"
    case pdf417 = "PDF417"
    case aztec = "Aztec"
    case ean13 = "EAN / UPC"
    case ean8 = "EAN-8"
    case code39 = "Code 39"
    case itf = "ITF"

    var id: String { rawValue }
}

struct VaultItem: Identifiable, Hashable, Codable, Sendable {
    var id: UUID = UUID()
    var kind: VaultItemKind
    var title: String
    var issuer: String = ""
    var holderName: String = ""
    var number: String = ""
    var secondaryValue: String = ""
    var issueDate: Date?
    var expiryDate: Date?
    var notes: String = ""
    var barcodeValue: String = ""
    var barcodeFormat: VaultBarcodeFormat = .none
    var frontImageData: Data?
    var backImageData: Data?
    var colorHex: String
    var secondaryColorHex: String? = nil
    var finishStyle: CardVisualFinish = .gloss
    var customIcon: String? = nil
    var customEmoji: String? = nil
    var tierBadge: String? = nil
    var pointsGoal: Int? = nil
    var textColorHex: String? = nil
    /// Place keywords (e.g. "Cineplex", "Rec Room") that trigger a "use this card" suggestion nearby.
    var linkedPlaces: [String] = []
    var isFavorite: Bool = false
    var useCount: Int = 0
    var lastUsedAt: Date? = nil
    var rawSignedPKPassData: Data? = nil
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    enum CodingKeys: String, CodingKey {
        case id, kind, title, issuer, holderName, number, secondaryValue, issueDate, expiryDate, notes, barcodeValue, barcodeFormat, frontImageData, backImageData, colorHex, secondaryColorHex, finishStyle, customIcon, customEmoji, tierBadge, pointsGoal, textColorHex, linkedPlaces, isFavorite, useCount, lastUsedAt, rawSignedPKPassData, createdAt, updatedAt
    }

    init(kind: VaultItemKind, title: String) {
        self.kind = kind
        self.title = title
        self.colorHex = kind.defaultColorHex
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        kind = try c.decodeIfPresent(VaultItemKind.self, forKey: .kind) ?? .other
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        issuer = try c.decodeIfPresent(String.self, forKey: .issuer) ?? ""
        holderName = try c.decodeIfPresent(String.self, forKey: .holderName) ?? ""
        number = try c.decodeIfPresent(String.self, forKey: .number) ?? ""
        secondaryValue = try c.decodeIfPresent(String.self, forKey: .secondaryValue) ?? ""
        issueDate = try c.decodeIfPresent(Date.self, forKey: .issueDate)
        expiryDate = try c.decodeIfPresent(Date.self, forKey: .expiryDate)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        barcodeValue = try c.decodeIfPresent(String.self, forKey: .barcodeValue) ?? ""
        barcodeFormat = try c.decodeIfPresent(VaultBarcodeFormat.self, forKey: .barcodeFormat) ?? .none
        frontImageData = try c.decodeIfPresent(Data.self, forKey: .frontImageData)
        backImageData = try c.decodeIfPresent(Data.self, forKey: .backImageData)
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? kind.defaultColorHex
        secondaryColorHex = try c.decodeIfPresent(String.self, forKey: .secondaryColorHex)
        finishStyle = try c.decodeIfPresent(CardVisualFinish.self, forKey: .finishStyle) ?? .gloss
        customIcon = try c.decodeIfPresent(String.self, forKey: .customIcon)
        customEmoji = try c.decodeIfPresent(String.self, forKey: .customEmoji)
        tierBadge = try c.decodeIfPresent(String.self, forKey: .tierBadge)
        pointsGoal = try c.decodeIfPresent(Int.self, forKey: .pointsGoal)
        textColorHex = try c.decodeIfPresent(String.self, forKey: .textColorHex)
        linkedPlaces = try c.decodeIfPresent([String].self, forKey: .linkedPlaces) ?? []
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        useCount = try c.decodeIfPresent(Int.self, forKey: .useCount) ?? 0
        lastUsedAt = try c.decodeIfPresent(Date.self, forKey: .lastUsedAt)
        rawSignedPKPassData = try c.decodeIfPresent(Data.self, forKey: .rawSignedPKPassData)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    var effectiveTextColor: Color {
        if let textColorHex, !textColorHex.isEmpty, let col = Color(hex: textColorHex) {
            return col
        }
        return .white
    }

    /// Parses numeric points balance (e.g. "4,250" or "4250 pts") for loyalty cards & passes.
    var pointsNumericBalance: Int? {
        let digits = secondaryValue.filter(\.isNumber)
        return digits.isEmpty ? nil : Int(digits)
    }

    var pointsProgressFraction: Double? {
        guard let goal = pointsGoal, goal > 0, let pts = pointsNumericBalance else { return nil }
        return min(max(Double(pts) / Double(goal), 0), 1)
    }

    var maskedNumber: String {
        let clean = number.trimmingCharacters(in: .whitespaces)
        guard clean.count > 4 else { return clean.isEmpty ? "" : "••\(clean)" }
        return "•••• " + String(clean.suffix(4))
    }

    var expiryStatus: (text: String, color: Color)? {
        guard let expiryDate else { return nil }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: expiryDate).day ?? 0
        if days < 0 { return ("Expired \(expiryDate.formatted(date: .abbreviated, time: .omitted))", .red) }
        if days <= 60 { return ("Expires in \(days) day\(days == 1 ? "" : "s")", .orange) }
        return ("Expires \(expiryDate.formatted(.dateTime.month(.abbreviated).year()))", .secondary)
    }
}

/// Suggested place links for popular Canadian programs (user can edit).
enum VaultPlacePresets {
    static func suggestions(for title: String) -> [String] {
        let lower = title.lowercased()
        if lower.contains("scene") { return ["Cineplex", "Rec Room", "Playdium", "Sobeys", "Safeway", "FreshCo", "Foodland", "IGA", "Home Hardware"] }
        if lower.contains("pc optimum") || lower.contains("optimum") || lower.contains("shoppers") { return ["Shoppers Drug Mart", "Loblaws", "No Frills", "Real Canadian Superstore", "Zehrs", "Fortinos", "Esso"] }
        if lower.contains("air miles") || lower.contains("airmiles") { return ["Metro", "Rexall", "Shell"] }
        if lower.contains("triangle") || lower.contains("canadian tire") { return ["Canadian Tire", "Sport Chek", "Mark's", "Party City", "Gas+"] }
        if lower.contains("tim") { return ["Tim Hortons"] }
        if lower.contains("starbucks") { return ["Starbucks"] }
        if lower.contains("costco") { return ["Costco"] }
        if lower.contains("aeroplan") { return ["Air Canada"] }
        if lower.contains("petro") { return ["Petro-Canada"] }
        if lower.contains("esso") || lower.contains("mobil") { return ["Esso", "Mobil"] }
        if lower.contains("shell") { return ["Shell"] }
        if lower.contains("journie") || lower.contains("pioneer") || lower.contains("ultramar") { return ["Pioneer", "Ultramar", "Chevron"] }
        if lower.contains("moi") || lower.contains("metro") || lower.contains("jean coutu") { return ["Metro", "Super C", "Jean Coutu", "Brunet"] }
        if lower.contains("rexall") { return ["Rexall"] }
        if lower.contains("ikea") { return ["IKEA"] }
        if lower.contains("sephora") { return ["Sephora"] }
        if lower.contains("best buy") { return ["Best Buy"] }
        if lower.contains("walmart") { return ["Walmart"] }
        if lower.contains("indigo") || lower.contains("plum") { return ["Indigo", "Chapters", "Coles"] }
        if lower.contains("landmark") { return ["Landmark Cinemas"] }
        if lower.contains("cineplex") { return ["Cineplex", "Rec Room"] }
        return []
    }
}

nonisolated enum VaultPassBrandCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "All Brands"
    case grocery = "Grocery & Pharmacy"
    case coffee = "Coffee & Cinema"
    case fuelTransit = "Fuel & Transit"
    case retail = "Retail & Home"
    case travelFitness = "Travel & Gym"
    var id: String { rawValue }
}

/// Cute 1-tap pass & points card presets so adding cards to Wallet feels effortless.
struct VaultPassPreset: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let issuer: String
    let emoji: String
    let symbol: String
    let startHex: String
    let endHex: String
    let finish: CardVisualFinish
    let textHex: String
    let badge: String
    let kind: VaultItemKind
    let barcodeFormat: VaultBarcodeFormat
    let pointsGoal: Int?
    let linkedPlaces: [String]
    let defaultSecondaryValue: String

    var brandCategory: VaultPassBrandCategory {
        switch id {
        case "pc-optimum", "shoppers-optimum", "moi-metro", "sobeys-voila", "rexall-bewell", "costco", "walmart-rewards":
            return .grocery
        case "tim-hortons", "starbucks", "scene-plus", "mcdonalds", "landmark-extras", "dunkin":
            return .coffee
        case "petro-points", "esso-extra", "shell-go", "journie", "presto", "opus-transit", "compass-transit", "caa-aaa":
            return .fuelTransit
        case "triangle", "ikea-family", "sephora-insider", "best-buy", "indigo-plum", "lululemon", "hudsons-bay", "target-circle", "library-card":
            return .retail
        case "aeroplan", "air-miles", "marriott-bonvoy", "hilton-honors", "goodlife-fitness", "planet-fitness":
            return .travelFitness
        default:
            return .retail
        }
    }

    func makeVaultItem() -> VaultItem {
        var item = VaultItem(kind: kind, title: title)
        item.issuer = issuer
        item.colorHex = startHex
        item.secondaryColorHex = endHex
        item.finishStyle = finish
        item.textColorHex = textHex
        item.customEmoji = emoji
        item.customIcon = symbol
        item.tierBadge = badge
        item.barcodeFormat = barcodeFormat
        item.pointsGoal = pointsGoal
        item.linkedPlaces = linkedPlaces
        item.secondaryValue = defaultSecondaryValue
        return item
    }

    static let all: [VaultPassPreset] = [
        VaultPassPreset(
            id: "scene-plus",
            title: "Scene+",
            issuer: "Cineplex & Empire",
            emoji: "🍿",
            symbol: "popcorn.fill",
            startHex: "27272A",
            endHex: "09090B",
            finish: .metallic,
            textHex: "FDE68A",
            badge: "POINTS",
            kind: .membership,
            barcodeFormat: .code128,
            pointsGoal: 1000,
            linkedPlaces: VaultPlacePresets.suggestions(for: "Scene+"),
            defaultSecondaryValue: "0 pts"
        ),
        VaultPassPreset(
            id: "pc-optimum",
            title: "PC Optimum",
            issuer: "Loblaws & Shoppers",
            emoji: "🛒",
            symbol: "cart.fill",
            startHex: "DC2626",
            endHex: "7F1D1D",
            finish: .gloss,
            textHex: "FFFFFF",
            badge: "OPTIMUM",
            kind: .membership,
            barcodeFormat: .code128,
            pointsGoal: 10000,
            linkedPlaces: VaultPlacePresets.suggestions(for: "PC Optimum"),
            defaultSecondaryValue: "0 pts"
        ),
        VaultPassPreset(
            id: "tim-hortons",
            title: "Tims Rewards",
            issuer: "Tim Hortons",
            emoji: "☕️",
            symbol: "cup.and.saucer.fill",
            startHex: "991B1B",
            endHex: "450A0A",
            finish: .matte,
            textHex: "FEF3C7",
            badge: "TIMS",
            kind: .membership,
            barcodeFormat: .qr,
            pointsGoal: 400,
            linkedPlaces: VaultPlacePresets.suggestions(for: "Tim Hortons"),
            defaultSecondaryValue: "0 pts"
        ),
        VaultPassPreset(
            id: "starbucks",
            title: "Starbucks",
            issuer: "Starbucks Rewards",
            emoji: "💚",
            symbol: "cup.and.saucer.fill",
            startHex: "047857",
            endHex: "022C22",
            finish: .matte,
            textHex: "FFFFFF",
            badge: "STARS",
            kind: .membership,
            barcodeFormat: .code128,
            pointsGoal: 200,
            linkedPlaces: VaultPlacePresets.suggestions(for: "Starbucks"),
            defaultSecondaryValue: "0 pts"
        ),
        VaultPassPreset(
            id: "aeroplan",
            title: "Aeroplan",
            issuer: "Air Canada",
            emoji: "✈️",
            symbol: "airplane",
            startHex: "0284C7",
            endHex: "0C4A6E",
            finish: .metallic,
            textHex: "FFFFFF",
            badge: "MILES",
            kind: .membership,
            barcodeFormat: .code128,
            pointsGoal: 25000,
            linkedPlaces: VaultPlacePresets.suggestions(for: "Aeroplan"),
            defaultSecondaryValue: "0 pts"
        ),
        VaultPassPreset(
            id: "triangle",
            title: "Triangle",
            issuer: "Canadian Tire",
            emoji: "🔴",
            symbol: "wrench.and.screwdriver.fill",
            startHex: "B91C1C",
            endHex: "450A0A",
            finish: .gloss,
            textHex: "FFFFFF",
            badge: "CT MONEY",
            kind: .membership,
            barcodeFormat: .code128,
            pointsGoal: 5000,
            linkedPlaces: VaultPlacePresets.suggestions(for: "Triangle"),
            defaultSecondaryValue: "0 pts"
        ),
        VaultPassPreset(
            id: "costco",
            title: "Costco",
            issuer: "Costco Wholesale",
            emoji: "🏷️",
            symbol: "bag.fill",
            startHex: "1D4ED8",
            endHex: "1E3A8A",
            finish: .gloss,
            textHex: "FFFFFF",
            badge: "MEMBER",
            kind: .membership,
            barcodeFormat: .code128,
            pointsGoal: nil,
            linkedPlaces: VaultPlacePresets.suggestions(for: "Costco"),
            defaultSecondaryValue: ""
        ),
        VaultPassPreset(
            id: "air-miles",
            title: "Air Miles",
            issuer: "BMO Air Miles",
            emoji: "💙",
            symbol: "sparkles",
            startHex: "0369A1",
            endHex: "0F172A",
            finish: .aurora,
            textHex: "FFFFFF",
            badge: "REWARDS",
            kind: .membership,
            barcodeFormat: .code128,
            pointsGoal: 95,
            linkedPlaces: VaultPlacePresets.suggestions(for: "Air Miles"),
            defaultSecondaryValue: "0 pts"
        ),
        VaultPassPreset(
            id: "gift-card",
            title: "Gift Card",
            issuer: "Store Credit",
            emoji: "🎁",
            symbol: "gift.fill",
            startHex: "0D9488",
            endHex: "134E4A",
            finish: .aurora,
            textHex: "FFFFFF",
            badge: "GIFT",
            kind: .giftCard,
            barcodeFormat: .code128,
            pointsGoal: nil,
            linkedPlaces: [],
            defaultSecondaryValue: "$25.00"
        ),
        VaultPassPreset(
            id: "event-pass",
            title: "Ticket & Pass",
            issuer: "Transit & Events",
            emoji: "🎟️",
            symbol: "ticket.fill",
            startHex: "7C3AED",
            endHex: "3B0764",
            finish: .holographic,
            textHex: "FFFFFF",
            badge: "PASS",
            kind: .ticket,
            barcodeFormat: .qr,
            pointsGoal: nil,
            linkedPlaces: [],
            defaultSecondaryValue: ""
        )
    ]

    static func matchingPreset(for title: String) -> VaultPassPreset? {
        let lower = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return nil }
        return stocardCatalog.first {
            lower.contains($0.title.lowercased())
            || $0.title.lowercased().contains(lower)
            || lower.contains($0.issuer.lowercased())
        }
    }

    static let stocardCatalog: [VaultPassPreset] = all + [
        VaultPassPreset(id: "shoppers-optimum", title: "Shoppers Drug Mart", issuer: "PC Optimum", emoji: "💊", symbol: "cross.case.fill", startHex: "E11D48", endHex: "881337", finish: .gloss, textHex: "FFFFFF", badge: "OPTIMUM", kind: .membership, barcodeFormat: .code128, pointsGoal: 10000, linkedPlaces: VaultPlacePresets.suggestions(for: "Shoppers"), defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "moi-metro", title: "Moi Rewards", issuer: "Metro & Jean Coutu", emoji: "🫐", symbol: "cart.fill", startHex: "1D4ED8", endHex: "172554", finish: .gloss, textHex: "FFFFFF", badge: "MOI", kind: .membership, barcodeFormat: .ean13, pointsGoal: 500, linkedPlaces: VaultPlacePresets.suggestions(for: "Metro"), defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "sobeys-voila", title: "Sobeys / FreshCo", issuer: "Scene+ Grocery", emoji: "🥬", symbol: "leaf.fill", startHex: "15803D", endHex: "052E16", finish: .matte, textHex: "FFFFFF", badge: "GROCERY", kind: .membership, barcodeFormat: .code128, pointsGoal: 1000, linkedPlaces: VaultPlacePresets.suggestions(for: "Scene"), defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "rexall-bewell", title: "Rexall Be Well", issuer: "Rexall Pharmacy", emoji: "🩺", symbol: "heart.text.square.fill", startHex: "0E7490", endHex: "164E63", finish: .gloss, textHex: "FFFFFF", badge: "BE WELL", kind: .membership, barcodeFormat: .code128, pointsGoal: 25000, linkedPlaces: VaultPlacePresets.suggestions(for: "Rexall"), defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "petro-points", title: "Petro-Points", issuer: "Petro-Canada", emoji: "⛽️", symbol: "fuelpump.fill", startHex: "DC2626", endHex: "450A0A", finish: .metallic, textHex: "FFFFFF", badge: "FUEL", kind: .membership, barcodeFormat: .code128, pointsGoal: 10000, linkedPlaces: VaultPlacePresets.suggestions(for: "Petro"), defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "esso-extra", title: "Esso & Mobil", issuer: "PC Optimum Fuel", emoji: "🚗", symbol: "fuelpump.fill", startHex: "2563EB", endHex: "1E3A8A", finish: .gloss, textHex: "FFFFFF", badge: "ESSO", kind: .membership, barcodeFormat: .code128, pointsGoal: 4000, linkedPlaces: VaultPlacePresets.suggestions(for: "Esso"), defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "shell-go", title: "Shell Go+", issuer: "Shell Stations", emoji: "🐚", symbol: "fuelpump.fill", startHex: "CA8A04", endHex: "713F12", finish: .gloss, textHex: "FFFFFF", badge: "SHELL", kind: .membership, barcodeFormat: .code128, pointsGoal: 500, linkedPlaces: VaultPlacePresets.suggestions(for: "Shell"), defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "journie", title: "Journie Rewards", issuer: "Pioneer & Ultramar", emoji: "🛣️", symbol: "road.lanes", startHex: "7C2D12", endHex: "431407", finish: .matte, textHex: "FED7AA", badge: "JOURNIE", kind: .membership, barcodeFormat: .code128, pointsGoal: 300, linkedPlaces: VaultPlacePresets.suggestions(for: "Journie"), defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "ikea-family", title: "IKEA Family", issuer: "IKEA", emoji: "🛋️", symbol: "sofa.fill", startHex: "1D4ED8", endHex: "1E40AF", finish: .matte, textHex: "FEF08A", badge: "FAMILY", kind: .membership, barcodeFormat: .code128, pointsGoal: nil, linkedPlaces: VaultPlacePresets.suggestions(for: "IKEA"), defaultSecondaryValue: ""),
        VaultPassPreset(id: "sephora-insider", title: "Beauty Insider", issuer: "Sephora", emoji: "✨", symbol: "sparkles", startHex: "18181B", endHex: "000000", finish: .metallic, textHex: "FFFFFF", badge: "ROUGE", kind: .membership, barcodeFormat: .code128, pointsGoal: 500, linkedPlaces: VaultPlacePresets.suggestions(for: "Sephora"), defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "best-buy", title: "Best Buy", issuer: "Best Buy Member", emoji: "💻", symbol: "laptopcomputer", startHex: "0369A1", endHex: "0C4A6E", finish: .gloss, textHex: "FEF08A", badge: "MEMBER", kind: .membership, barcodeFormat: .code128, pointsGoal: nil, linkedPlaces: VaultPlacePresets.suggestions(for: "Best Buy"), defaultSecondaryValue: ""),
        VaultPassPreset(id: "walmart-rewards", title: "Walmart", issuer: "Walmart Rewards", emoji: "🛍️", symbol: "bag.fill", startHex: "0284C7", endHex: "075985", finish: .gloss, textHex: "FEF08A", badge: "REWARDS", kind: .membership, barcodeFormat: .code128, pointsGoal: nil, linkedPlaces: VaultPlacePresets.suggestions(for: "Walmart"), defaultSecondaryValue: ""),
        VaultPassPreset(id: "indigo-plum", title: "plum Rewards", issuer: "Indigo & Chapters", emoji: "📚", symbol: "book.fill", startHex: "6D28D9", endHex: "4C1D95", finish: .matte, textHex: "FFFFFF", badge: "PLUM", kind: .membership, barcodeFormat: .code128, pointsGoal: 2500, linkedPlaces: VaultPlacePresets.suggestions(for: "Indigo"), defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "lululemon", title: "lululemon", issuer: "lululemon Membership", emoji: "🧘", symbol: "figure.mind.and.body", startHex: "991B1B", endHex: "18181B", finish: .matte, textHex: "FFFFFF", badge: "SWEAT", kind: .membership, barcodeFormat: .qr, pointsGoal: nil, linkedPlaces: ["lululemon"], defaultSecondaryValue: ""),
        VaultPassPreset(id: "hudsons-bay", title: "Hudson's Bay", issuer: "HBC Rewards", emoji: "🧥", symbol: "tag.fill", startHex: "3F3F46", endHex: "18181B", finish: .metallic, textHex: "FDE68A", badge: "HBC", kind: .membership, barcodeFormat: .code128, pointsGoal: 2000, linkedPlaces: ["Hudson's Bay"], defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "landmark-extras", title: "Landmark Extras", issuer: "Landmark Cinemas", emoji: "🎬", symbol: "film.fill", startHex: "B45309", endHex: "451A03", finish: .gloss, textHex: "FFFFFF", badge: "MOVIES", kind: .membership, barcodeFormat: .qr, pointsGoal: 1200, linkedPlaces: VaultPlacePresets.suggestions(for: "Landmark"), defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "presto", title: "PRESTO Card", issuer: "Metrolinx Transit", emoji: "🚆", symbol: "tram.fill", startHex: "15803D", endHex: "14532D", finish: .matte, textHex: "FFFFFF", badge: "TRANSIT", kind: .membership, barcodeFormat: .code128, pointsGoal: nil, linkedPlaces: [], defaultSecondaryValue: "$0.00"),
        VaultPassPreset(id: "opus-transit", title: "OPUS Transit", issuer: "ARTM Montréal", emoji: "🚌", symbol: "bus.fill", startHex: "0284C7", endHex: "0F172A", finish: .matte, textHex: "FFFFFF", badge: "OPUS", kind: .membership, barcodeFormat: .code128, pointsGoal: nil, linkedPlaces: [], defaultSecondaryValue: ""),
        VaultPassPreset(id: "compass-transit", title: "Compass Card", issuer: "TransLink Vancouver", emoji: "🚝", symbol: "tram.fill", startHex: "0369A1", endHex: "1E293B", finish: .gloss, textHex: "FFFFFF", badge: "COMPASS", kind: .membership, barcodeFormat: .code128, pointsGoal: nil, linkedPlaces: [], defaultSecondaryValue: "$0.00"),
        VaultPassPreset(id: "caa-aaa", title: "CAA / AAA", issuer: "Roadside Membership", emoji: "🛟", symbol: "car.side.fill", startHex: "1E40AF", endHex: "172554", finish: .metallic, textHex: "FFFFFF", badge: "MEMBER", kind: .membership, barcodeFormat: .code128, pointsGoal: nil, linkedPlaces: [], defaultSecondaryValue: ""),
        VaultPassPreset(id: "marriott-bonvoy", title: "Marriott Bonvoy", issuer: "Marriott Hotels", emoji: "🏨", symbol: "bed.double.fill", startHex: "9A3412", endHex: "27272A", finish: .metallic, textHex: "FFFFFF", badge: "BONVOY", kind: .membership, barcodeFormat: .qr, pointsGoal: 25000, linkedPlaces: [], defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "hilton-honors", title: "Hilton Honors", issuer: "Hilton Hotels", emoji: "🛎️", symbol: "building.2.fill", startHex: "1E3A8A", endHex: "09090B", finish: .metallic, textHex: "FFFFFF", badge: "HONORS", kind: .membership, barcodeFormat: .qr, pointsGoal: 25000, linkedPlaces: [], defaultSecondaryValue: "0 pts"),
        VaultPassPreset(id: "goodlife-fitness", title: "GoodLife Fitness", issuer: "Gym Access Pass", emoji: "🏋️", symbol: "dumbbell.fill", startHex: "DC2626", endHex: "18181B", finish: .matte, textHex: "FFFFFF", badge: "GYM", kind: .membership, barcodeFormat: .code128, pointsGoal: nil, linkedPlaces: ["GoodLife Fitness"], defaultSecondaryValue: ""),
        VaultPassPreset(id: "planet-fitness", title: "Planet Fitness", issuer: "Black Card / Club", emoji: "💪", symbol: "dumbbell.fill", startHex: "6B21A8", endHex: "3B0764", finish: .gloss, textHex: "FDE047", badge: "PF", kind: .membership, barcodeFormat: .code128, pointsGoal: nil, linkedPlaces: ["Planet Fitness"], defaultSecondaryValue: ""),
        VaultPassPreset(id: "library-card", title: "Public Library", issuer: "City Library Pass", emoji: "📖", symbol: "books.vertical.fill", startHex: "0F766E", endHex: "134E4A", finish: .matte, textHex: "FFFFFF", badge: "LIBRARY", kind: .membership, barcodeFormat: .code39, pointsGoal: nil, linkedPlaces: [], defaultSecondaryValue: "")
    ]
}

// MARK: - Encrypted Vault Store

enum VaultError: LocalizedError {
    case locked
    case encryptionFailed
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .locked:
            return "The vault is locked. Unlock it to save — your changes are still on this screen."
        case .encryptionFailed:
            return "Couldn't encrypt the vault. Nothing was saved."
        case .writeFailed(let reason):
            return "Couldn't save the vault: \(reason)"
        }
    }
}

@MainActor
final class SecureVaultStore: ObservableObject {
    static let shared = SecureVaultStore()

    @Published private(set) var items: [VaultItem] = []
    /// The passes & health card, which don't wait for Face ID. The rest stays encrypted until `unlock()`.
    @Published private(set) var openItems: [VaultItem] = []
    @Published private(set) var isUnlocked = false
    @Published private(set) var lastError: String?

    private let keychainService = "ca.sheridancollege.BudgetApp.vault"
    private let keychainAccount = "vault-key-v1"
    static let watchSyncDefaultsKey = "h2_watch_pass_sync"
    nonisolated static let pinnedOpenPassIDsKey = "h2_pinned_open_pass_ids_v1"
    var onOpenPassesChanged: (() -> Void)?
    private var autoLockTask: Task<Void, Never>?

    private var vaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("H2Vault", isDirectory: true)
        return base.appendingPathComponent("vault.sealed")
    }

    private init() {}

    nonisolated static func pinnedOpenPassIDs() -> Set<UUID> {
        let raw = UserDefaults.standard.stringArray(forKey: pinnedOpenPassIDsKey) ?? []
        return Set(raw.compactMap(UUID.init(uuidString:)))
    }

    nonisolated static func setPinnedOpenPassIDs(_ ids: Set<UUID>) {
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: pinnedOpenPassIDsKey)
    }

    /// What can be shown right now.
    var visibleItems: [VaultItem] { isUnlocked ? items : openItems }
    var healthCard: VaultItem? { visibleItems.first { $0.kind == .healthCard } }

    /// Items already expired or expiring within 60 days.
    var expiringSoonItems: [VaultItem] {
        let cal = Calendar.current
        let limit = cal.date(byAdding: .day, value: 60, to: Date()) ?? Date()
        return visibleItems.filter { item in
            guard let exp = item.expiryDate else { return false }
            return exp <= limit
        }
        .sorted { ($0.expiryDate ?? .distantFuture) < ($1.expiryDate ?? .distantFuture) }
    }

    /// Zero-friction pin/unpin for open passes (Loyalty, Gift Cards, Tickets, Health) without forcing Face ID or downloads.
    /// Puts the pass at the top of Apple Watch & Home/Lock Screen widgets immediately.
    @discardableResult
    func togglePinForOpenPass(id: UUID, forcePin: Bool = false) -> Bool {
        var nextState = forcePin
        var pinnedSet = Self.pinnedOpenPassIDs()

        if let openIdx = openItems.firstIndex(where: { $0.id == id }) {
            let newState = forcePin ? true : !openItems[openIdx].isFavorite
            openItems[openIdx].isFavorite = newState
            nextState = newState
        }
        if nextState {
            pinnedSet.insert(id)
        } else {
            pinnedSet.remove(id)
        }
        Self.setPinnedOpenPassIDs(pinnedSet)

        if isUnlocked, let idx = items.firstIndex(where: { $0.id == id }) {
            var copy = items[idx]
            copy.isFavorite = forcePin ? true : !copy.isFavorite
            nextState = copy.isFavorite
            try? upsert(copy)
        }

        UserDefaults.standard.set(true, forKey: Self.watchSyncDefaultsKey)
        syncWatchPasses(enabled: true)
        onOpenPassesChanged?()
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        return nextState
    }

    /// Builds lightweight open passes (Memberships, Gift Cards, Tickets, Health) for Widgets, Watch, and TV.
    /// Pinned/favorite passes always appear first so 1-tap pinning updates Watch & Widgets reliably.
    func openPassPayloadsForSync(limit: Int = 12) -> [WatchPassCardPayload] {
        let pinnedIDs = Self.pinnedOpenPassIDs()
        let base = (isUnlocked ? items : openItems).filter { $0.kind.opensFreely }
        let sorted = base.sorted { lhs, rhs in
            let lFav = lhs.isFavorite || pinnedIDs.contains(lhs.id)
            let rFav = rhs.isFavorite || pinnedIDs.contains(rhs.id)
            if lFav != rFav { return lFav && !rFav }
            return (lhs.lastUsedAt ?? lhs.updatedAt) > (rhs.lastUsedAt ?? rhs.updatedAt)
        }
        return sorted.prefix(limit).map { item in
            let codeOrNumber = item.barcodeValue.isEmpty ? item.number : item.barcodeValue
            return WatchPassCardPayload(
                id: item.id,
                label: item.title,
                issuer: item.issuer,
                number: codeOrNumber,
                formatRaw: item.barcodeFormat.rawValue,
                colorHex: item.colorHex,
                expiresAt: item.expiryDate,
                kindRaw: item.kind.rawValue,
                secondaryColorHex: item.secondaryColorHex,
                finishStyleRaw: item.finishStyle.rawValue,
                customEmoji: item.customEmoji,
                customIcon: item.customIcon,
                tierBadge: item.tierBadge,
                secondaryValue: item.secondaryValue,
                pointsGoal: item.pointsGoal,
                textColorHex: item.textColorHex
            )
        }
    }

    /// Syncs non-sensitive open passes (Memberships, Gift Cards, Tickets) to the paired Apple Watch bridge.
    func syncWatchPasses(enabled: Bool = true) {
        guard enabled else {
            WatchPassBridge.clear()
            onOpenPassesChanged?()
            return
        }
        let payloads = openPassPayloadsForSync().filter {
            ($0.kindRaw == VaultItemKind.membership.rawValue || $0.kindRaw == VaultItemKind.giftCard.rawValue || $0.kindRaw == VaultItemKind.ticket.rawValue) && !$0.number.isEmpty
        }
        WatchPassBridge.save(payloads)
        onOpenPassesChanged?()
    }

    /// Schedules local 60-day, 30-day, and 7-day reminders for Vault items with expiry dates.
    func scheduleExpiryReminders() async {
        let center = UNUserNotificationCenter.current()
        let prefix = "h2_vault_expiry_"
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        let cal = Calendar.current
        let now = Date()
        let source = isUnlocked ? items : openItems
        var count = 0
        for item in source {
            guard let exp = item.expiryDate else { continue }
            for daysBefore in [60, 30, 7] {
                guard let fireDay = cal.date(byAdding: .day, value: -daysBefore, to: cal.startOfDay(for: exp)),
                      let fireDate = cal.date(bySettingHour: 10, minute: 0, second: 0, of: fireDay),
                      fireDate > now else { continue }
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = "Expires in \(daysBefore) days (\(exp.formatted(date: .abbreviated, time: .omitted)))."
                content.sound = .default
                content.userInfo = [
                    "vaultItemId": item.id.uuidString,
                    "deepLink": "budgetapp://tab/passes"
                ]
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                let req = UNNotificationRequest(
                    identifier: "\(prefix)\(item.id.uuidString)_\(daysBefore)",
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                )
                try? await center.add(req)
                count += 1
                if count >= 18 { return }
            }
        }
    }

    // MARK: Lock / Unlock

    /// Reads only what opens without Face ID. Changing anything still needs `unlock()`.
    func loadOpenItems() {
        guard !isUnlocked, let all = try? decryptFromDisk() else { return }
        let pinnedIDs = Self.pinnedOpenPassIDs()
        openItems = all.filter(\.kind.opensFreely).map { item in
            var copy = item
            if pinnedIDs.contains(item.id) { copy.isFavorite = true }
            return copy
        }
    }

    /// Requires Face ID / Touch ID / passcode, then decrypts the vault into memory.
    func unlock(usePasscodeOnly: Bool = false) async -> Bool {
        let outcome = usePasscodeOnly
            ? await NotificationAndSecurityService.authenticateWithDevicePasscode(reason: "Unlock your Card & ID Vault")
            : await NotificationAndSecurityService.authenticateDetailed(reason: "Unlock your Card & ID Vault")
        guard outcome.succeeded else {
            lastError = outcome.failureMessage ?? "Authentication was cancelled or failed."
            return false
        }
        lastError = nil
        load()
        isUnlocked = true
        let pinnedIDs = Self.pinnedOpenPassIDs()
        if !pinnedIDs.isEmpty {
            var changed = false
            for idx in items.indices where pinnedIDs.contains(items[idx].id) && !items[idx].isFavorite {
                items[idx].isFavorite = true
                changed = true
            }
            if changed { try? save() }
        }
        openItems = items.filter(\.kind.opensFreely)
        scheduleAutoLock()
        return true
    }

    /// Clears decrypted data from memory.
    func lock() {
        if isUnlocked { openItems = items.filter(\.kind.opensFreely) }
        items = []
        isUnlocked = false
        autoLockTask?.cancel()
    }

    /// Call while you're actively using the vault (e.g. editing) so the idle timer restarts.
    func noteActivity() {
        guard isUnlocked else { return }
        scheduleAutoLock()
    }

    /// Re-locks after 5 minutes without vault activity.
    private func scheduleAutoLock() {
        autoLockTask?.cancel()
        autoLockTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(300))
            guard !Task.isCancelled else { return }
            self?.lock()
        }
    }

    // MARK: CRUD

    /// Adds or updates an item and writes the encrypted vault. Throws (and leaves the vault unchanged) on failure.
    func upsert(_ item: VaultItem) throws {
        guard isUnlocked else { throw VaultError.locked }
        let previous = items
        var copy = item
        copy.updatedAt = Date()
        if copy.isFavorite {
            var pinned = Self.pinnedOpenPassIDs()
            pinned.insert(copy.id)
            Self.setPinnedOpenPassIDs(pinned)
        } else {
            var pinned = Self.pinnedOpenPassIDs()
            pinned.remove(copy.id)
            Self.setPinnedOpenPassIDs(pinned)
        }
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items[idx] = copy
        } else {
            items.insert(copy, at: 0)
        }
        do {
            try save()
        } catch {
            items = previous
            throw error
        }
        scheduleAutoLock()
    }

    func delete(id: UUID) throws {
        guard isUnlocked else { throw VaultError.locked }
        let previous = items
        items.removeAll { $0.id == id }
        do {
            try save()
            CardSecretVault.delete(for: id)
        } catch {
            items = previous
            throw error
        }
    }

    func moveItems(fromOffsets source: IndexSet, toOffset destination: Int) throws {
        guard isUnlocked else { throw VaultError.locked }
        let previous = items
        items.move(fromOffsets: source, toOffset: destination)
        Self.setCustomOrderIDs(items.map(\.id))
        do {
            try save()
        } catch {
            items = previous
            throw error
        }
    }

    nonisolated static let customOrderDefaultsKey = "h2_vault_custom_order_ids_v1"

    nonisolated static func customOrderIDs() -> [UUID] {
        let raw = UserDefaults.standard.stringArray(forKey: customOrderDefaultsKey) ?? []
        return raw.compactMap(UUID.init(uuidString:))
    }

    nonisolated static func setCustomOrderIDs(_ ids: [UUID]) {
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: customOrderDefaultsKey)
    }

    /// Reorders visible items safely (persists to UserDefaults immediately, and also to the encrypted vault if unlocked).
    func moveVisibleItems(currentList: [VaultItem], fromOffsets source: IndexSet, toOffset destination: Int) throws {
        var reordered = currentList
        reordered.move(fromOffsets: source, toOffset: destination)
        let reorderedIDs = reordered.map(\.id)
        let existingAll = Self.customOrderIDs().filter { !reorderedIDs.contains($0) }
        Self.setCustomOrderIDs(reorderedIDs + existingAll)

        if !openItems.isEmpty {
            let orderLookup = Dictionary(uniqueKeysWithValues: reorderedIDs.enumerated().map { ($0.element, $0.offset) })
            openItems.sort {
                (orderLookup[$0.id] ?? Int.max) < (orderLookup[$1.id] ?? Int.max)
            }
        }

        if isUnlocked {
            let previous = items
            let orderLookup = Dictionary(uniqueKeysWithValues: reorderedIDs.enumerated().map { ($0.element, $0.offset) })
            items.sort {
                (orderLookup[$0.id] ?? Int.max) < (orderLookup[$1.id] ?? Int.max)
            }
            do {
                try save()
            } catch {
                items = previous
                throw error
            }
        }
    }

    func recordUse(id: UUID) {
        if isUnlocked, let idx = items.firstIndex(where: { $0.id == id }) {
            items[idx].useCount += 1
            items[idx].lastUsedAt = Date()
            try? save()
            return
        }
        if let idx = openItems.firstIndex(where: { $0.id == id }) {
            openItems[idx].useCount += 1
            openItems[idx].lastUsedAt = Date()
        }
    }

    func adjustMembershipPoints(id: UUID, delta: Int) throws {
        guard isUnlocked else { throw VaultError.locked }
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let current = items[idx].pointsNumericBalance ?? 0
        let next = max(0, current + delta)
        var copy = items[idx]
        copy.secondaryValue = "\(next) pts"
        copy.updatedAt = Date()
        try upsert(copy)
    }

    @discardableResult
    func redeemMembershipGoal(id: UUID) throws -> Bool {
        guard isUnlocked else { throw VaultError.locked }
        guard let idx = items.firstIndex(where: { $0.id == id }),
              let goal = items[idx].pointsGoal, goal > 0 else { return false }
        let current = items[idx].pointsNumericBalance ?? 0
        guard current >= goal else { return false }
        let next = max(0, current - goal)
        var copy = items[idx]
        copy.secondaryValue = "\(next) pts"
        copy.updatedAt = Date()
        try upsert(copy)
        return true
    }

    /// Parses the numeric dollar balance from a gift card's `secondaryValue` (or notes fallback), adds `delta`, and stores a clean formatted currency balance.
    @discardableResult
    func adjustGiftCardBalance(id: UUID, delta: Double) throws -> Double {
        guard isUnlocked else { throw VaultError.locked }
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return 0 }
        let current = Self.parseCurrencyBalance(from: items[idx].secondaryValue) ?? 0
        let next = max(0, current + delta)
        var copy = items[idx]
        copy.secondaryValue = String(format: "$%.2f", next)
        copy.updatedAt = Date()
        try upsert(copy)
        return next
    }

    nonisolated static func parseCurrencyBalance(from text: String) -> Double? {
        let filtered = text.filter { $0.isNumber || $0 == "." }
        return filtered.isEmpty ? nil : Double(filtered)
    }

    /// Deletes the encrypted file, then its key, so nothing can be recovered. The next item gets a new key.
    func eraseAll() throws {
        lock()
        openItems = []
        Self.setPinnedOpenPassIDs([])
        PINLock.documents.remove()
        if FileManager.default.fileExists(atPath: vaultURL.path) {
            try FileManager.default.removeItem(at: vaultURL)
        }
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ] as CFDictionary)
        lastError = nil
    }

    /// Place-linked items readable without unlocking (titles + keywords only), used for nearby suggestions.
    func placeLinkIndex() -> [(id: UUID, title: String, places: [String])] {
        let source = isUnlocked ? items : (try? decryptFromDisk()) ?? []
        return source.filter { !$0.linkedPlaces.isEmpty }.map { ($0.id, $0.title, $0.linkedPlaces) }
    }

    // MARK: Persistence

    private func load() {
        do {
            items = try decryptFromDisk() ?? []
            lastError = nil
        } catch {
            items = []
            lastError = "Couldn't open the vault: \(error.localizedDescription)"
        }
    }

    private func decryptFromDisk() throws -> [VaultItem]? {
        guard FileManager.default.fileExists(atPath: vaultURL.path) else { return [] }
        let sealedData = try Data(contentsOf: vaultURL)
        let box = try AES.GCM.SealedBox(combined: sealedData)
        let plain = try AES.GCM.open(box, using: try vaultKey())
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([VaultItem].self, from: plain)
    }

    private func save() throws {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let plain = try encoder.encode(items)
            guard let sealed = try AES.GCM.seal(plain, using: try vaultKey()).combined else {
                throw VaultError.encryptionFailed
            }
            let dir = vaultURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            #if os(iOS) || os(visionOS)
            try sealed.write(to: vaultURL, options: [.atomic, .completeFileProtection])
            #else
            try sealed.write(to: vaultURL, options: [.atomic])
            #endif
            // The key is device-only, so a backup copy would be unreadable anyway — keep it out of backups.
            var url = vaultURL
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
            openItems = items.filter(\.kind.opensFreely)
            let watchEnabled = UserDefaults.standard.object(forKey: Self.watchSyncDefaultsKey) as? Bool ?? true
            syncWatchPasses(enabled: watchEnabled)
            Task { await scheduleExpiryReminders() }
            lastError = nil
        } catch let error as VaultError {
            lastError = error.localizedDescription
            throw error
        } catch {
            let wrapped = VaultError.writeFailed(error.localizedDescription)
            lastError = wrapped.localizedDescription
            throw wrapped
        }
    }

    /// 256-bit key stored in the Keychain, available only while unlocked and never synced or migrated.
    private func vaultKey() throws -> SymmetricKey {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data {
            return SymmetricKey(data: data)
        }
        guard status == errSecItemNotFound else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        let key = SymmetricKey(size: .bits256)
        let keyData = key.withUnsafeBytes { Data($0) }
        let add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecAttrSynchronizable as String: false,
            kSecValueData as String: keyData
        ]
        let addStatus = SecItemAdd(add as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(addStatus))
        }
        return key
    }
}

// MARK: - Barcodes & Images

enum VaultBarcodeService {
    private static let context = CIContext()

    /// Renders a crisp barcode image (nearest-neighbour scaled) for display at the checkout.
    static func image(for value: String, format: VaultBarcodeFormat) -> CGImage? {
        guard !value.isEmpty, format != .none else { return nil }
        let data = Data(value.utf8)
        let output: CIImage?
        switch format {
        case .qr:
            let filter = CIFilter.qrCodeGenerator()
            filter.message = data
            filter.correctionLevel = "M"
            output = filter.outputImage
        case .code128:
            let filter = CIFilter.code128BarcodeGenerator()
            filter.message = Data(value.utf8)
            filter.quietSpace = 10
            output = filter.outputImage
        case .pdf417:
            let filter = CIFilter.pdf417BarcodeGenerator()
            filter.message = data
            output = filter.outputImage
        case .aztec:
            let filter = CIFilter.aztecCodeGenerator()
            filter.message = data
            output = filter.outputImage
        case .ean13, .ean8, .code39, .itf:
            return StripedCode.image(value, format)
        case .none:
            output = nil
        }
        guard let output else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        return context.createCGImage(scaled, from: scaled.extent)
    }

    /// Finds the first barcode / QR code in a photo of a card.
    static func detectBarcode(in imageData: Data) async -> (value: String, format: VaultBarcodeFormat)? {
        guard let cgImage = cgImage(from: imageData) else { return nil }
        return await Task.detached(priority: .userInitiated) {
            // The newest reader first. The older ones can still find a code when it fails or sees nothing.
            for revision in VNDetectBarcodesRequest.supportedRevisions.reversed() {
                let request = VNDetectBarcodesRequest()
                request.revision = revision
                try? VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
                if let first = (request.results ?? []).first(where: { $0.payloadStringValue?.isEmpty == false }),
                   let payload = first.payloadStringValue { return (payload, format(for: first.symbology, value: payload)) }
            }
            return nil
        }.value
    }

    /// Keeps the card's own kind of code, because some tills only read that one.
    nonisolated static func format(for symbology: VNBarcodeSymbology, value: String) -> VaultBarcodeFormat {
        let striped: VaultBarcodeFormat? = switch symbology {
        case .ean13: .ean13
        case .ean8: .ean8
        case .code39, .code39Checksum, .code39FullASCII, .code39FullASCIIChecksum: .code39
        case .i2of5, .i2of5Checksum, .itf14: .itf
        default: nil
        }
        if let striped, StripedCode.modules(value, striped) != nil { return striped }
        switch symbology {
        case .qr, .microQR: return .qr
        case .pdf417, .microPDF417: return .pdf417
        case .aztec: return .aztec
        default: return .code128
        }
    }

    nonisolated static func cgImage(from data: Data) -> CGImage? {
        #if canImport(UIKit)
        return UIImage(data: data)?.cgImage
        #elseif canImport(AppKit)
        guard let image = NSImage(data: data) else { return nil }
        var rect = NSRect(origin: .zero, size: image.size)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        #else
        return nil
        #endif
    }

    /// Downscales and JPEG-compresses card photos so the encrypted vault stays small.
    static func compressedPhoto(_ data: Data, maxDimension: CGFloat = 1600) -> Data? {
        #if canImport(UIKit)
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        let scale = min(1, maxDimension / max(longest, 1))
        let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.72)
        #else
        return data
        #endif
    }
}

extension Image {
    /// Builds a SwiftUI image from stored photo data on any platform.
    init?(vaultData: Data?) {
        guard let vaultData else { return nil }
        #if canImport(UIKit)
        guard let image = UIImage(data: vaultData) else { return nil }
        self.init(uiImage: image)
        #elseif canImport(AppKit)
        guard let image = NSImage(data: vaultData) else { return nil }
        self.init(nsImage: image)
        #else
        return nil
        #endif
    }
}
