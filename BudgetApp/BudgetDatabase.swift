import CryptoKit
import Foundation
import Security
import SwiftData

// MARK: - SwiftData Relational SQLite Models

@Model
final class SDUserProfile {
    @Attribute(.unique) var id: UUID
    var username: String
    var displayName: String
    var email: String
    var roleRaw: String
    var avatarEmoji: String
    var currencyRaw: String
    var themeAccentRaw: String
    var cycleStartDay: Int
    var isSeededWithBlueprint: Bool
    var createdAt: Date
    var payloadData: Data

    init(profile: UserAccountProfile, payloadData: Data) {
        self.id = profile.id
        self.username = profile.username.lowercased()
        self.displayName = profile.displayName
        self.email = profile.email.lowercased()
        self.roleRaw = profile.role.rawValue
        self.avatarEmoji = profile.avatarEmoji
        self.currencyRaw = profile.currency.rawValue
        self.themeAccentRaw = profile.themeAccent.rawValue
        self.cycleStartDay = profile.cycleStartDay
        self.isSeededWithBlueprint = profile.isSeededWithBlueprint
        self.createdAt = profile.createdAt
        self.payloadData = payloadData
    }
}

@Model
final class SDAccountVault {
    @Attribute(.unique) var accountId: UUID
    var updatedAt: Date
    var transactionCount: Int
    var cardCount: Int
    var familyCount: Int
    var bundleData: Data

    init(
        accountId: UUID,
        updatedAt: Date,
        transactionCount: Int,
        cardCount: Int,
        familyCount: Int,
        bundleData: Data
    ) {
        self.accountId = accountId
        self.updatedAt = updatedAt
        self.transactionCount = transactionCount
        self.cardCount = cardCount
        self.familyCount = familyCount
        self.bundleData = bundleData
    }
}

@Model
final class SDTransactionRecord {
    @Attribute(.unique) var id: UUID
    var accountId: UUID
    var title: String
    var amount: Double
    var typeRaw: String
    var categoryId: UUID
    var date: Date
    var locationName: String?
    var latitude: Double?
    var longitude: Double?
    var paymentMethodRaw: String
    var cardId: UUID?

    init(accountId: UUID, tx: AppTransaction) {
        self.id = tx.id
        self.accountId = accountId
        self.title = tx.title
        self.amount = tx.amount
        self.typeRaw = tx.type.rawValue
        self.categoryId = tx.categoryId
        self.date = tx.date
        self.locationName = tx.locationName
        self.latitude = tx.latitude
        self.longitude = tx.longitude
        self.paymentMethodRaw = tx.paymentMethod.rawValue
        self.cardId = tx.cardId
    }
}

@Model
final class SDWalletCardRecord {
    @Attribute(.unique) var id: UUID
    var accountId: UUID
    var nickname: String
    var issuer: String
    var networkRaw: String
    var last4: String
    var currentBalance: Double
    var creditLimit: Double
    var isApplePayLinked: Bool

    init(accountId: UUID, card: WalletCard) {
        self.id = card.id
        self.accountId = accountId
        self.nickname = card.nickname
        self.issuer = card.issuer
        self.networkRaw = card.network.rawValue
        self.last4 = card.last4
        self.currentBalance = card.currentBalance
        self.creditLimit = card.creditLimit
        self.isApplePayLinked = card.isApplePayLinked
    }
}

// MARK: - Persistent SQLite Database Manager

@MainActor
final class BudgetDatabase {
    static let shared = BudgetDatabase()

    /// Versioned header identifying AES-256-GCM sealed SwiftData blobs.
    static let sealedMagic = Data("H2DB1".utf8)
    private static let keychainService = "ca.sheridancollege.BudgetApp.db"
    private static let keychainAccount = "master-aes256-key"

    let container: ModelContainer?
    private let isInMemory: Bool
    private var ephemeralKey: SymmetricKey?
    private let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        return enc
    }()
    private let decoder: JSONDecoder = {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }()

    var databaseLocationDescription: String {
        if let url = container?.configurations.first?.url {
            return url.lastPathComponent
        }
        return "Local UserDefaults Fallback"
    }

    init(inMemory: Bool = false) {
        self.isInMemory = inMemory
        if inMemory {
            self.ephemeralKey = SymmetricKey(size: .bits256)
        }
        let schema = Schema([
            SDUserProfile.self,
            SDAccountVault.self,
            SDTransactionRecord.self,
            SDWalletCardRecord.self
        ])

        do {
            if inMemory {
                let config = ModelConfiguration("H2FinanceTest", schema: schema, isStoredInMemoryOnly: true)
                self.container = try ModelContainer(for: schema, configurations: [config])
            } else if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: BudgetSharedConstants.appGroupID) {
                let storeURL = groupURL.appendingPathComponent("H2FinanceDatabase.sqlite")
                let config = ModelConfiguration("H2Finance", schema: schema, url: storeURL)
                self.container = try ModelContainer(for: schema, configurations: [config])
            } else {
                let config = ModelConfiguration("H2Finance", schema: schema)
                self.container = try ModelContainer(for: schema, configurations: [config])
            }
        } catch {
            // Fallback to default in-app SQLite location
            self.container = try? ModelContainer(for: schema)
        }
        if !inMemory {
            applyDataProtection()
            migrateUnsealedRowsIfNeeded()
        }
    }

    /// 256-bit AES-GCM key stored in the local device Keychain (never synced or backed up).
    private func masterKey() -> SymmetricKey? {
        if isInMemory { return ephemeralKey }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 {
            return SymmetricKey(data: data)
        }
        let key = SymmetricKey(size: .bits256)
        let keyData = key.withUnsafeBytes { Data($0) }
        if status == errSecItemNotFound {
            let add: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: Self.keychainService,
                kSecAttrAccount as String: Self.keychainAccount,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                kSecAttrSynchronizable as String: false,
                kSecValueData as String: keyData
            ]
            if SecItemAdd(add as CFDictionary, nil) == errSecSuccess {
                return key
            }
        }
        return nil
    }

    func seal(_ plain: Data) -> Data? {
        guard let key = masterKey(),
              let combined = try? AES.GCM.seal(plain, using: key).combined else {
            return nil
        }
        return Self.sealedMagic + combined
    }

    func open(_ stored: Data) -> Data? {
        if stored.starts(with: Self.sealedMagic) {
            let payload = stored.dropFirst(Self.sealedMagic.count)
            guard let key = masterKey(),
                  let box = try? AES.GCM.SealedBox(combined: payload),
                  let plain = try? AES.GCM.open(box, using: key) else {
                return nil
            }
            return plain
        }
        // Backward compatibility for legacy unencrypted JSON rows created prior to database sealing.
        return stored
    }

    /// Re-seals any legacy plaintext rows on disk and removes mirrored unencrypted transaction/card rows.
    private func migrateUnsealedRowsIfNeeded() {
        guard let context = container?.mainContext else { return }
        var changed = false
        if let profiles = try? context.fetch(FetchDescriptor<SDUserProfile>()) {
            for record in profiles {
                let needsSeal = !record.payloadData.starts(with: Self.sealedMagic)
                let needsRedact = !record.username.isEmpty || !record.displayName.isEmpty || !record.email.isEmpty
                if needsSeal, let sealed = seal(record.payloadData) {
                    record.payloadData = sealed
                    changed = true
                }
                if needsRedact {
                    record.username = ""
                    record.displayName = ""
                    record.email = ""
                    changed = true
                }
            }
        }
        if let vaults = try? context.fetch(FetchDescriptor<SDAccountVault>()) {
            for vault in vaults where !vault.bundleData.starts(with: Self.sealedMagic) {
                if let sealed = seal(vault.bundleData) {
                    vault.bundleData = sealed
                    changed = true
                }
            }
        }
        if let legacyTx = try? context.fetch(FetchDescriptor<SDTransactionRecord>()), !legacyTx.isEmpty {
            for item in legacyTx { context.delete(item) }
            changed = true
        }
        if let legacyCards = try? context.fetch(FetchDescriptor<SDWalletCardRecord>()), !legacyCards.isEmpty {
            for card in legacyCards { context.delete(card) }
            changed = true
        }
        if changed { try? context.save() }
    }

    /// Keeps the SQLite store (and its WAL/SHM journals) encrypted by iOS Data Protection whenever the
    /// iPhone has not been unlocked since restart and excludes them from unencrypted backups.
    private func applyDataProtection() {
        #if os(iOS) || os(watchOS) || os(tvOS) || os(visionOS)
        guard let url = container?.configurations.first?.url else { return }
        let paths = [url.path, url.path + "-wal", url.path + "-shm"]
        for path in paths where FileManager.default.fileExists(atPath: path) {
            try? FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: path
            )
            var fileURL = URL(fileURLWithPath: path)
            var resourceValues = URLResourceValues()
            resourceValues.isExcludedFromBackup = true
            try? fileURL.setResourceValues(resourceValues)
        }
        #endif
    }

    func fetchProfiles() -> [UserAccountProfile] {
        guard let context = container?.mainContext else { return [] }
        let descriptor = FetchDescriptor<SDUserProfile>(sortBy: [SortDescriptor(\.createdAt)])
        let records = (try? context.fetch(descriptor)) ?? []
        return records.compactMap { record in
            guard let plain = open(record.payloadData) else { return nil }
            return try? decoder.decode(UserAccountProfile.self, from: plain)
        }
    }

    func saveProfile(_ profile: UserAccountProfile) {
        guard let context = container?.mainContext,
              let plain = try? encoder.encode(profile),
              let data = seal(plain) else { return }

        let targetId = profile.id
        let descriptor = FetchDescriptor<SDUserProfile>(predicate: #Predicate { $0.id == targetId })
        if let existing = try? context.fetch(descriptor).first {
            existing.username = ""
            existing.displayName = ""
            existing.email = ""
            existing.roleRaw = profile.role.rawValue
            existing.avatarEmoji = ""
            existing.currencyRaw = profile.currency.rawValue
            existing.themeAccentRaw = profile.themeAccent.rawValue
            existing.cycleStartDay = profile.cycleStartDay
            existing.isSeededWithBlueprint = profile.isSeededWithBlueprint
            existing.payloadData = data
        } else {
            var redacted = profile
            redacted.username = ""
            redacted.displayName = ""
            redacted.email = ""
            redacted.avatarEmoji = ""
            context.insert(SDUserProfile(profile: redacted, payloadData: data))
        }
        try? context.save()
    }

    func deleteProfile(id: UUID) {
        guard let context = container?.mainContext else { return }
        let targetId = id
        let profileDesc = FetchDescriptor<SDUserProfile>(predicate: #Predicate { $0.id == targetId })
        if let found = try? context.fetch(profileDesc).first {
            context.delete(found)
        }
        let vaultDesc = FetchDescriptor<SDAccountVault>(predicate: #Predicate { $0.accountId == targetId })
        if let vault = try? context.fetch(vaultDesc).first {
            context.delete(vault)
        }
        let txDesc = FetchDescriptor<SDTransactionRecord>(predicate: #Predicate { $0.accountId == targetId })
        if let txRecords = try? context.fetch(txDesc) {
            for item in txRecords { context.delete(item) }
        }
        let cardDesc = FetchDescriptor<SDWalletCardRecord>(predicate: #Predicate { $0.accountId == targetId })
        if let cardRecords = try? context.fetch(cardDesc) {
            for card in cardRecords { context.delete(card) }
        }
        try? context.save()
    }

    func fetchBundle(for accountId: UUID) -> AccountLedgerBundle? {
        guard let context = container?.mainContext else { return nil }
        let targetId = accountId
        let descriptor = FetchDescriptor<SDAccountVault>(predicate: #Predicate { $0.accountId == targetId })
        guard let vault = try? context.fetch(descriptor).first,
              let plain = open(vault.bundleData) else { return nil }
        return try? decoder.decode(AccountLedgerBundle.self, from: plain)
    }

    func saveBundle(_ bundle: AccountLedgerBundle) {
        guard let context = container?.mainContext,
              let plain = try? encoder.encode(bundle),
              let data = seal(plain) else { return }

        let targetId = bundle.accountId
        let vaultDesc = FetchDescriptor<SDAccountVault>(predicate: #Predicate { $0.accountId == targetId })
        if let existing = try? context.fetch(vaultDesc).first {
            existing.updatedAt = bundle.updatedAt
            existing.transactionCount = bundle.transactions.count
            existing.cardCount = bundle.cards.count
            existing.familyCount = bundle.familyMembers.count
            existing.bundleData = data
        } else {
            context.insert(
                SDAccountVault(
                    accountId: bundle.accountId,
                    updatedAt: bundle.updatedAt,
                    transactionCount: bundle.transactions.count,
                    cardCount: bundle.cards.count,
                    familyCount: bundle.familyMembers.count,
                    bundleData: data
                )
            )
        }

        // Purge any legacy unencrypted mirror rows; the full bundle is AES-256-GCM encrypted in SDAccountVault.
        let existingTxDesc = FetchDescriptor<SDTransactionRecord>(predicate: #Predicate { $0.accountId == targetId })
        if let existingTx = try? context.fetch(existingTxDesc) {
            for item in existingTx { context.delete(item) }
        }
        let existingCardsDesc = FetchDescriptor<SDWalletCardRecord>(predicate: #Predicate { $0.accountId == targetId })
        if let existingCards = try? context.fetch(existingCardsDesc) {
            for card in existingCards { context.delete(card) }
        }

        try? context.save()
    }
}
