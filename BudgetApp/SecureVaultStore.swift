import Foundation
import SwiftUI
import Combine
import CryptoKit
import Security
import UserNotifications
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Vault Models

enum VaultItemKind: String, CaseIterable, Identifiable, Codable, Sendable {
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
        case .giftCard: return "PIN"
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
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    enum CodingKeys: String, CodingKey {
        case id, kind, title, issuer, holderName, number, secondaryValue, issueDate, expiryDate, notes, barcodeValue, barcodeFormat, frontImageData, backImageData, colorHex, secondaryColorHex, finishStyle, customIcon, customEmoji, tierBadge, pointsGoal, textColorHex, linkedPlaces, isFavorite, useCount, lastUsedAt, createdAt, updatedAt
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
        if lower.contains("pc optimum") || lower.contains("optimum") { return ["Shoppers Drug Mart", "Loblaws", "No Frills", "Real Canadian Superstore", "Zehrs", "Fortinos", "Esso"] }
        if lower.contains("air miles") || lower.contains("airmiles") { return ["Metro", "Rexall", "Shell"] }
        if lower.contains("triangle") || lower.contains("canadian tire") { return ["Canadian Tire", "Sport Chek", "Mark's", "Party City", "Gas+"] }
        if lower.contains("tim") { return ["Tim Hortons"] }
        if lower.contains("starbucks") { return ["Starbucks"] }
        if lower.contains("costco") { return ["Costco"] }
        if lower.contains("aeroplan") { return ["Air Canada"] }
        if lower.contains("petro") { return ["Petro-Canada"] }
        if lower.contains("indigo") || lower.contains("plum") { return ["Indigo", "Chapters", "Coles"] }
        if lower.contains("cineplex") { return ["Cineplex", "Rec Room"] }
        return []
    }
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
    private var autoLockTask: Task<Void, Never>?

    private var vaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("H2Vault", isDirectory: true)
        return base.appendingPathComponent("vault.sealed")
    }

    private init() {}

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

    /// Syncs non-sensitive open passes (Memberships, Gift Cards, Tickets) to the paired Apple Watch bridge.
    func syncWatchPasses(enabled: Bool = true) {
        guard enabled else {
            WatchPassBridge.clear()
            return
        }
        let source = (isUnlocked ? items : openItems).filter {
            ($0.kind == .membership || $0.kind == .giftCard || $0.kind == .ticket) && !$0.barcodeValue.isEmpty
        }
        let payloads = source.prefix(12).map { item in
            WatchPassCardPayload(
                id: item.id,
                label: item.title,
                issuer: item.issuer,
                number: item.barcodeValue,
                formatRaw: item.barcodeFormat.rawValue,
                colorHex: item.colorHex,
                expiresAt: item.expiryDate
            )
        }
        WatchPassBridge.save(payloads)
    }

    /// Schedules local 30-day and 60-day reminders for Vault items with expiry dates.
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
            for daysBefore in [60, 30] {
                guard let fireDay = cal.date(byAdding: .day, value: -daysBefore, to: cal.startOfDay(for: exp)),
                      let fireDate = cal.date(bySettingHour: 10, minute: 0, second: 0, of: fireDay),
                      fireDate > now else { continue }
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = "Expires in \(daysBefore) days (\(exp.formatted(date: .abbreviated, time: .omitted)))."
                content.sound = .default
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                let req = UNNotificationRequest(
                    identifier: "\(prefix)\(item.id.uuidString)_\(daysBefore)",
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                )
                try? await center.add(req)
                count += 1
                if count >= 12 { return }
            }
        }
    }

    // MARK: Lock / Unlock

    /// Reads only what opens without Face ID. Changing anything still needs `unlock()`.
    func loadOpenItems() {
        guard !isUnlocked, let all = try? decryptFromDisk() else { return }
        openItems = all.filter(\.kind.opensFreely)
    }

    /// Requires Face ID / Touch ID / passcode, then decrypts the vault into memory.
    func unlock() async -> Bool {
        let outcome = await NotificationAndSecurityService.authenticateDetailed(reason: "Unlock your Card & ID Vault")
        guard outcome.succeeded else {
            lastError = "Authentication was cancelled or failed."
            return false
        }
        load()
        isUnlocked = true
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
        do {
            try save()
        } catch {
            items = previous
            throw error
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

    /// Deletes the encrypted file, then its key, so nothing can be recovered. The next item gets a new key.
    func eraseAll() throws {
        lock()
        openItems = []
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
