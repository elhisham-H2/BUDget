import Foundation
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

    let container: ModelContainer?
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
        }
    }

    /// Keeps the SQLite store (and its WAL/SHM journals) encrypted by iOS Data Protection whenever the
    /// iPhone has not been unlocked since restart. "Until first unlock" (not "complete") is deliberate:
    /// Live Activity buttons, widgets and location alerts may wake the app while the phone is locked.
    private func applyDataProtection() {
        #if os(iOS) || os(watchOS) || os(tvOS) || os(visionOS)
        guard let url = container?.configurations.first?.url else { return }
        let paths = [url.path, url.path + "-wal", url.path + "-shm"]
        for path in paths where FileManager.default.fileExists(atPath: path) {
            try? FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: path
            )
        }
        #endif
    }

    func fetchProfiles() -> [UserAccountProfile] {
        guard let context = container?.mainContext else { return [] }
        let descriptor = FetchDescriptor<SDUserProfile>(sortBy: [SortDescriptor(\.createdAt)])
        let records = (try? context.fetch(descriptor)) ?? []
        return records.compactMap { try? decoder.decode(UserAccountProfile.self, from: $0.payloadData) }
    }

    func saveProfile(_ profile: UserAccountProfile) {
        guard let context = container?.mainContext,
              let data = try? encoder.encode(profile) else { return }

        let targetId = profile.id
        let descriptor = FetchDescriptor<SDUserProfile>(predicate: #Predicate { $0.id == targetId })
        if let existing = try? context.fetch(descriptor).first {
            existing.username = profile.username.lowercased()
            existing.displayName = profile.displayName
            existing.email = profile.email.lowercased()
            existing.roleRaw = profile.role.rawValue
            existing.avatarEmoji = profile.avatarEmoji
            existing.currencyRaw = profile.currency.rawValue
            existing.themeAccentRaw = profile.themeAccent.rawValue
            existing.cycleStartDay = profile.cycleStartDay
            existing.isSeededWithBlueprint = profile.isSeededWithBlueprint
            existing.payloadData = data
        } else {
            context.insert(SDUserProfile(profile: profile, payloadData: data))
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
        guard let vault = try? context.fetch(descriptor).first else { return nil }
        return try? decoder.decode(AccountLedgerBundle.self, from: vault.bundleData)
    }

    func saveBundle(_ bundle: AccountLedgerBundle) {
        guard let context = container?.mainContext,
              let data = try? encoder.encode(bundle) else { return }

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

        // Sync relational transaction & card tables for fast SQL queries
        let existingTxDesc = FetchDescriptor<SDTransactionRecord>(predicate: #Predicate { $0.accountId == targetId })
        if let existingTx = try? context.fetch(existingTxDesc) {
            for item in existingTx { context.delete(item) }
        }
        for tx in bundle.transactions {
            context.insert(SDTransactionRecord(accountId: targetId, tx: tx))
        }

        let existingCardsDesc = FetchDescriptor<SDWalletCardRecord>(predicate: #Predicate { $0.accountId == targetId })
        if let existingCards = try? context.fetch(existingCardsDesc) {
            for card in existingCards { context.delete(card) }
        }
        for card in bundle.cards {
            context.insert(SDWalletCardRecord(accountId: targetId, card: card))
        }

        try? context.save()
    }
}
