import SwiftUI
import Combine
import Foundation
import UniformTypeIdentifiers
import UserNotifications
#if canImport(TipKit)
import TipKit
#endif

// MARK: - 8. TipKit Contextual Coaching

#if canImport(TipKit)
@available(iOS 17.0, macOS 14.0, *)
struct CmdKSearchTip: Tip {
    var title: Text { Text("Instant Search & Commands (⌘K)") }
    var message: Text? { Text("Search transactions, passes, tools, or launch Checkout and Runway from anywhere.") }
    var image: Image? { Image(systemName: "magnifyingglass.circle.fill") }
}

@available(iOS 17.0, macOS 14.0, *)
struct WatchPinPassTip: Tip {
    var title: Text { Text("Pin Passes to Apple Watch") }
    var message: Text? { Text("Star or sync your top loyalty card to scan its barcode right from your wrist.") }
    var image: Image? { Image(systemName: "applewatch.radiowaves.left.and.right") }
}

@available(iOS 17.0, macOS 14.0, *)
struct BillMarkPaidTip: Tip {
    var title: Text { Text("Interactive Widget Actions") }
    var message: Text? { Text("Mark bills paid from the Extra-Large widget or swipe left on any row to log & manage.") }
    var image: Image? { Image(systemName: "checkmark.circle.fill") }
}

@available(iOS 17.0, macOS 14.0, *)
struct RunwayWhatIfTip: Tip {
    var title: Text { Text("Simulate Before You Spend") }
    var message: Text? { Text("Preview your 30/60/90-day balance or put big wants in the 48h Spend Freeze Vault.") }
    var image: Image? { Image(systemName: "snowflake") }
}
#endif

@MainActor
enum H2TipsCatalog {
    private static var didConfigure = false

    static func configure() {
        guard !didConfigure else { return }
        didConfigure = true
        #if canImport(TipKit) && (os(iOS) || os(macOS))
        if #available(iOS 17.0, macOS 14.0, *) {
            try? Tips.configure([
                .displayFrequency(.weekly),
                .datastoreLocation(.applicationDefault)
            ])
        }
        #endif
    }
}

struct H2CmdKTipBanner: View {
    @EnvironmentObject var store: AppDataStore

    var body: some View {
        #if canImport(TipKit) && (os(iOS) || os(macOS))
        if #available(iOS 17.0, macOS 14.0, *) {
            TipView(CmdKSearchTip(), arrowEdge: .top)
                .tipBackground(H2Theme.obsidianElevated)
                .tint(store.activeAccent.inkHighlight)
        }
        #endif
    }
}

struct H2WatchPinTipBanner: View {
    @EnvironmentObject var store: AppDataStore

    var body: some View {
        #if canImport(TipKit) && (os(iOS) || os(macOS))
        if #available(iOS 17.0, macOS 14.0, *) {
            TipView(WatchPinPassTip(), arrowEdge: .top)
                .tipBackground(H2Theme.obsidianElevated)
                .tint(store.activeAccent.inkHighlight)
        }
        #endif
    }
}

// MARK: - 13. 48-Hour Spend Freeze / Impulse Cooling-Off Vault

nonisolated enum ImpulseCooldownStatus: String, Codable, Sendable {
    case cooling = "Cooling Off"
    case skippedAndSaved = "Skipped & Saved"
    case purchased = "Bought"
}

nonisolated struct ImpulseCooldownItem: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var price: Double
    var merchant: String? = nil
    var categoryName: String? = nil
    var createdAt: Date = Date()
    var unlockAt: Date
    var status: ImpulseCooldownStatus = .cooling
    var goalId: UUID? = nil
    var goalName: String? = nil

    func isReady(at now: Date = Date()) -> Bool {
        status == .cooling && now >= unlockAt
    }

    func remainingSeconds(at now: Date = Date()) -> TimeInterval {
        max(0, unlockAt.timeIntervalSince(now))
    }

    func formattedCountdown(at now: Date = Date()) -> String {
        let secs = Int(remainingSeconds(at: now))
        if secs <= 0 { return "Ready to decide" }
        let hours = secs / 3600
        let mins = (secs % 3600) / 60
        return "\(hours)h \(mins)m left"
    }
}

@MainActor
final class ImpulseVaultStore: ObservableObject {
    static let shared = ImpulseVaultStore()

    private let defaults: UserDefaults
    private let storageKey: String
    @Published var items: [ImpulseCooldownItem] = []

    init(defaults: UserDefaults = .standard, storageKey: String = "h2_impulse_cooldown_vault_v1") {
        self.defaults = defaults
        self.storageKey = storageKey
        load()
    }

    func load() {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([ImpulseCooldownItem].self, from: data) else {
            items = []
            return
        }
        items = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: storageKey)
        }
    }

    var activeCoolingItems: [ImpulseCooldownItem] {
        items.filter { $0.status == .cooling }.sorted { $0.unlockAt < $1.unlockAt }
    }

    var skippedItems: [ImpulseCooldownItem] {
        items.filter { $0.status == .skippedAndSaved }.sorted { $0.createdAt > $1.createdAt }
    }

    var totalSavedBySkipping: Double {
        skippedItems.reduce(0) { $0 + $1.price }
    }

    @discardableResult
    func freezeItem(
        title: String,
        price: Double,
        merchant: String? = nil,
        categoryName: String? = nil,
        cooldownHours: Double = 48,
        scheduleNotification: Bool = true
    ) -> ImpulseCooldownItem? {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, price > 0 else { return nil }
        let now = Date()
        let item = ImpulseCooldownItem(
            title: clean,
            price: price,
            merchant: merchant?.trimmingCharacters(in: .whitespacesAndNewlines),
            categoryName: categoryName,
            createdAt: now,
            unlockAt: now.addingTimeInterval(max(1, cooldownHours) * 3600),
            status: .cooling
        )
        items.insert(item, at: 0)
        save()

        if scheduleNotification {
            Self.scheduleCooldownNotification(for: item)
        }
        return item
    }

    func markSkippedAndSave(itemId: UUID, targetGoal: SavingsGoal?, store: AppDataStore?) {
        guard let idx = items.firstIndex(where: { $0.id == itemId }) else { return }
        items[idx].status = .skippedAndSaved
        if let goal = targetGoal, let store {
            items[idx].goalId = goal.id
            items[idx].goalName = goal.name
            store.contributeToGoal(id: goal.id, amount: items[idx].price)
        }
        Self.cancelNotification(for: itemId)
        save()
    }

    func markPurchased(itemId: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == itemId }) else { return }
        items[idx].status = .purchased
        Self.cancelNotification(for: itemId)
        save()
    }

    func removeItem(id: UUID) {
        items.removeAll { $0.id == id }
        Self.cancelNotification(for: id)
        save()
    }

    private static func scheduleCooldownNotification(for item: ImpulseCooldownItem) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = "48h Cooling-Off Complete"
        content.body = "Still want \(item.title)? Skip it to move the funds into your savings goal."
        content.sound = .default

        let interval = max(5, item.unlockAt.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: "h2_impulse_\(item.id.uuidString)", content: content, trigger: trigger)
        center.add(request)
    }

    private static func cancelNotification(for itemId: UUID) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["h2_impulse_\(itemId.uuidString)"])
    }
}

struct ImpulseCooldownSection: View {
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vault = ImpulseVaultStore.shared

    var prefillPrice: Double? = nil
    var prefillCategoryName: String? = nil

    @State private var newItemName = ""
    @State private var newItemPrice = ""
    @State private var selectedGoalId: UUID? = nil

    private var resolvedGoal: SavingsGoal? {
        store.savingsGoals.first(where: { $0.id == selectedGoalId }) ?? store.savingsGoals.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.l("48-Hour Spend Freeze Vault"), systemImage: "snowflake")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(H2Theme.primaryText)
                Spacer()
                if vault.totalSavedBySkipping > 0 {
                    Text("\(store.l("Saved")) \(store.money(vault.totalSavedBySkipping))")
                        .font(.caption.bold().monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.green.opacity(0.2), in: Capsule())
                        .foregroundStyle(.green)
                }
            }

            Text(store.l("Park impulse buys for 48 hours. If you skip it after the timer, sweep the money directly into a savings goal."))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                TextField(store.l("Item name (e.g. Headphones)"), text: $newItemName)
                    .textFieldStyle(.roundedBorder)
                TextField(store.l("Price"), text: $newItemPrice)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                Button {
                    freezeNewItem()
                } label: {
                    Label(store.l("Freeze"), systemImage: "snowflake")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
                .disabled(newItemName.trimmingCharacters(in: .whitespaces).isEmpty || (Double(newItemPrice) ?? 0) <= 0)
            }

            if !store.savingsGoals.isEmpty {
                Picker(store.l("Reward Goal on Skip"), selection: $selectedGoalId) {
                    Text(store.savingsGoals.first?.name ?? store.l("Savings Goal")).tag(UUID?.none)
                    ForEach(store.savingsGoals) { goal in
                        Text(goal.name).tag(UUID?.some(goal.id))
                    }
                }
                .font(.caption)
            }

            TimelineView(.periodic(from: .now, by: 60)) { context in
                VStack(spacing: 8) {
                    ForEach(vault.activeCoolingItems) { item in
                        HStack(spacing: 10) {
                            Image(systemName: item.isReady(at: context.date) ? "bell.badge.fill" : "timer")
                                .foregroundStyle(item.isReady(at: context.date) ? .green : .cyan)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.subheadline.bold())
                                Text("\(store.money(item.price)) • \(store.l(item.formattedCountdown(at: context.date)))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                H2Haptic.success()
                                vault.markSkippedAndSave(itemId: item.id, targetGoal: resolvedGoal, store: store)
                            } label: {
                                Text(store.l("Skipped It!"))
                                    .font(.caption2.bold())
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)

                            Button(role: .destructive) {
                                H2Haptic.tap()
                                vault.markPurchased(itemId: item.id)
                            } label: {
                                Image(systemName: "bag")
                                    .font(.caption2)
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(10)
                        .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
        .onAppear {
            if newItemPrice.isEmpty, let prefillPrice, prefillPrice > 0 {
                newItemPrice = String(format: "%.2f", prefillPrice)
            }
        }
    }

    private func freezeNewItem() {
        guard let price = Double(newItemPrice.replacingOccurrences(of: ",", with: "")), price > 0 else { return }
        H2Haptic.cardPop()
        _ = vault.freezeItem(title: newItemName, price: price, categoryName: prefillCategoryName)
        newItemName = ""
        newItemPrice = ""
    }
}

struct ImpulseVaultSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        ImpulseCooldownSection()
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("48-Hour Spend Freeze"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
    }
}

// MARK: - 12. Scheduled Encrypted Backups, Diff Preview & Accountant Tax ZIP Export

nonisolated enum ScheduledBackupCadence: String, CaseIterable, Identifiable, Codable, Sendable {
    case off = "Manual Only"
    case daily = "Daily Auto-Backup"
    case weekly = "Weekly Auto-Backup"

    var id: String { rawValue }

    var intervalSeconds: TimeInterval? {
        switch self {
        case .off: return nil
        case .daily: return 86_400
        case .weekly: return 604_800
        }
    }
}

nonisolated struct ScheduledBackupEntry: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var fileName: String
    var isEncrypted: Bool
    var byteCount: Int
    var transactionCount: Int
    var categoryCount: Int
    var billCount: Int
}

nonisolated struct BackupDiffSummary: Hashable, Sendable {
    let backupExportedAt: Date
    let accountName: String
    let incomingTxCount: Int
    let currentTxCount: Int
    let incomingBillsCount: Int
    let currentBillsCount: Int
    let incomingCategoriesCount: Int
    let currentCategoriesCount: Int
    let incomingCardsCount: Int
    let currentCardsCount: Int
    let incomingGoalsCount: Int
    let currentGoalsCount: Int
    let incomingDebtsCount: Int
    let currentDebtsCount: Int

    var txDelta: Int { incomingTxCount - currentTxCount }
    var billsDelta: Int { incomingBillsCount - currentBillsCount }
    var categoriesDelta: Int { incomingCategoriesCount - currentCategoriesCount }
    var cardsDelta: Int { incomingCardsCount - currentCardsCount }
    var goalsDelta: Int { incomingGoalsCount - currentGoalsCount }
    var debtsDelta: Int { incomingDebtsCount - currentDebtsCount }

    static func compare(
        archive: BudgetBackupArchive,
        currentTx: [AppTransaction],
        currentBills: [MonthlyBill],
        currentCategories: [BudgetCategory],
        currentCards: [WalletCard],
        currentGoals: [SavingsGoal],
        currentDebts: [DebtItem]
    ) -> BackupDiffSummary {
        BackupDiffSummary(
            backupExportedAt: archive.exportedAt,
            accountName: archive.accountName ?? "BUDget Account",
            incomingTxCount: archive.transactions.count,
            currentTxCount: currentTx.count,
            incomingBillsCount: archive.monthlyBills.count,
            currentBillsCount: currentBills.count,
            incomingCategoriesCount: archive.categories.count,
            currentCategoriesCount: currentCategories.count,
            incomingCardsCount: (archive.cards ?? []).count,
            currentCardsCount: currentCards.count,
            incomingGoalsCount: archive.savingsGoals.count,
            currentGoalsCount: currentGoals.count,
            incomingDebtsCount: archive.debts.count,
            currentDebtsCount: currentDebts.count
        )
    }

    @MainActor
    static func inspect(
        data: Data,
        password: String?,
        store: AppDataStore
    ) -> Result<BackupDiffSummary, EncryptedBackupEnvelope.EnvelopeError> {
        var jsonData = data
        if EncryptedBackupEnvelope.isEncrypted(data) {
            do {
                jsonData = try EncryptedBackupEnvelope.open(data, password: password ?? "")
            } catch let error as EncryptedBackupEnvelope.EnvelopeError {
                return .failure(error)
            } catch {
                return .failure(.wrongPassword)
            }
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let archive = try? decoder.decode(BudgetBackupArchive.self, from: jsonData) else {
            return .failure(.notEncrypted)
        }
        return .success(
            compare(
                archive: archive,
                currentTx: store.transactions,
                currentBills: store.monthlyBills,
                currentCategories: store.categories,
                currentCards: store.cards,
                currentGoals: store.savingsGoals,
                currentDebts: store.debts
            )
        )
    }
}

@MainActor
final class ScheduledBackupManager: ObservableObject {
    static let shared = ScheduledBackupManager()

    @Published var cadence: ScheduledBackupCadence {
        didSet {
            defaults.set(cadence.rawValue, forKey: cadenceKey)
        }
    }
    @Published var entries: [ScheduledBackupEntry] = []

    private let defaults: UserDefaults
    private let cadenceKey = "h2_scheduled_backup_cadence_v1"
    private let entriesKey = "h2_scheduled_backup_entries_v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let raw = defaults.string(forKey: cadenceKey) ?? ""
        self.cadence = ScheduledBackupCadence(rawValue: raw) ?? .weekly
        loadEntries()
    }

    private var directoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("BUDgetScheduledBackups", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func loadEntries() {
        guard let data = defaults.data(forKey: entriesKey),
              let list = try? JSONDecoder().decode([ScheduledBackupEntry].self, from: data) else {
            entries = []
            return
        }
        entries = list.sorted { $0.createdAt > $1.createdAt }
    }

    private func saveEntries() {
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: entriesKey)
        }
    }

    func runAutoBackupIfDue(store: AppDataStore) {
        guard store.isSignedIn, let interval = cadence.intervalSeconds else { return }
        if let latest = entries.first, Date().timeIntervalSince(latest.createdAt) < interval {
            return
        }
        _ = runBackupNow(store: store, encryptionPassword: nil)
    }

    @discardableResult
    func runBackupNow(store: AppDataStore, encryptionPassword: String?) -> ScheduledBackupEntry? {
        let data: Data
        let isEncrypted: Bool
        if let pwd = encryptionPassword, pwd.count >= 8,
           let sealed = try? store.exportEncryptedBackup(password: pwd) {
            data = sealed
            isEncrypted = true
        } else if let plain = store.exportBackupJSON() {
            data = plain
            isEncrypted = false
        } else {
            return nil
        }

        let stamp = Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false))
            .replacingOccurrences(of: ":", with: "-")
        let fileName = "BUDget-Snapshot-\(stamp)\(isEncrypted ? ".enc" : "").json"
        let url = directoryURL.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtection])
        } catch {
            return nil
        }

        let entry = ScheduledBackupEntry(
            fileName: fileName,
            isEncrypted: isEncrypted,
            byteCount: data.count,
            transactionCount: store.transactions.count,
            categoryCount: store.categories.count,
            billCount: store.monthlyBills.count
        )
        entries.insert(entry, at: 0)
        // Retain the latest 10 scheduled snapshots to keep disk usage tidy
        if entries.count > 10 {
            let trimmed = entries.dropFirst(10)
            for old in trimmed {
                try? FileManager.default.removeItem(at: directoryURL.appendingPathComponent(old.fileName))
            }
            entries = Array(entries.prefix(10))
        }
        saveEntries()
        return entry
    }

    func fileURL(for entry: ScheduledBackupEntry) -> URL {
        directoryURL.appendingPathComponent(entry.fileName)
    }

    func loadData(for entry: ScheduledBackupEntry) -> Data? {
        try? Data(contentsOf: fileURL(for: entry))
    }

    func deleteEntry(_ entry: ScheduledBackupEntry) {
        try? FileManager.default.removeItem(at: fileURL(for: entry))
        entries.removeAll { $0.id == entry.id }
        saveEntries()
    }
}

enum AccountantTaxExportService {
    private static func csvEscape(_ raw: String) -> String {
        let escaped = raw.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }

    static func buildYearLedgerCSV(
        transactions: [AppTransaction],
        categories: [BudgetCategory],
        year: Int,
        calendar: Calendar = .current
    ) -> String {
        let yearTx = transactions
            .filter { calendar.component(.year, from: $0.date) == year }
            .sorted { $0.date < $1.date }
        let catMap = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0.name) })

        var rows = ["Date,Title,Type,Amount,Category,PaymentMethod,Institution,Notes"]
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withFullDate]

        for tx in yearTx {
            let dateStr = iso.string(from: tx.date)
            let catName = catMap[tx.categoryId] ?? "General"
            let line = [
                csvEscape(dateStr),
                csvEscape(tx.title),
                csvEscape(tx.type.rawValue),
                String(format: "%.2f", tx.amount),
                csvEscape(catName),
                csvEscape(tx.paymentMethod.rawValue),
                csvEscape(tx.institutionName ?? ""),
                csvEscape(tx.notes ?? "")
            ].joined(separator: ",")
            rows.append(line)
        }
        return rows.joined(separator: "\n")
    }

    static func buildWorkDeductionsCSV(
        transactions: [AppTransaction],
        categories: [BudgetCategory],
        year: Int,
        calendar: Calendar = .current
    ) -> String {
        let keywords = ["work", "office", "mileage", "fuel", "gas", "internet", "phone", "equipment", "software", "business", "tax", "deduct", "client"]
        let catMap = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0.name) })

        let filtered = transactions.filter { tx in
            guard tx.type == .expense, calendar.component(.year, from: tx.date) == year else { return false }
            let catName = (catMap[tx.categoryId] ?? "").lowercased()
            let blob = "\(tx.title) \(tx.notes ?? "") \(tx.tags.joined(separator: " ")) \(catName)".lowercased()
            return keywords.contains { blob.contains($0) }
        }.sorted { $0.date < $1.date }

        var rows = ["Date,Merchant,Amount,Category,Notes"]
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withFullDate]
        for tx in filtered {
            rows.append([
                csvEscape(iso.string(from: tx.date)),
                csvEscape(tx.title),
                String(format: "%.2f", tx.amount),
                csvEscape(catMap[tx.categoryId] ?? "General"),
                csvEscape(tx.notes ?? "")
            ].joined(separator: ","))
        }
        return rows.joined(separator: "\n")
    }

    static func buildTaxSummaryReport(
        transactions: [AppTransaction],
        categories: [BudgetCategory],
        year: Int,
        localeIdentifier: String = Locale.current.identifier,
        calendar: Calendar = .current
    ) -> String {
        let yearTx = transactions.filter { calendar.component(.year, from: $0.date) == year }
        let income = yearTx.filter { $0.type == .income }.reduce(0.0) { $0 + $1.amount }
        let expenses = yearTx.filter { $0.type == .expense }.reduce(0.0) { $0 + $1.amount }
        let net = income - expenses
        let catMap = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0.name) })
        var byCategory: [String: Double] = [:]
        for tx in yearTx where tx.type == .expense {
            let name = catMap[tx.categoryId] ?? "General"
            byCategory[name, default: 0] += tx.amount
        }

        let sortedCats = byCategory.sorted { $0.value > $1.value }
            .map { "  - \($0.key): \($0.value.formattedCurrency(localeIdentifier: localeIdentifier))" }
            .joined(separator: "\n")

        return """
        BUDget Accountant Tax-Year Package (\(year))
        Generated: \(Date().formatted(date: .abbreviated, time: .shortened))
        ============================================================
        Total Transactions: \(yearTx.count)
        Total Income:       \(income.formattedCurrency(localeIdentifier: localeIdentifier))
        Total Expenses:     \(expenses.formattedCurrency(localeIdentifier: localeIdentifier))
        Net Cashflow:       \(net.formattedCurrency(localeIdentifier: localeIdentifier))

        Category Breakdown:
        \(sortedCats.isEmpty ? "  (No expense categories recorded for \(year))" : sortedCats)
        """
    }

    /// Standard PKZIP uncompressed (STORE) writer compatible with macOS Finder, Windows Explorer, and accounting tools.
    static func makeZipData(files: [(name: String, data: Data)]) -> Data {
        var archive = Data()
        var centralDirectory = Data()
        var offset: UInt32 = 0

        for file in files {
            let nameData = Data(file.name.utf8)
            let crc = crc32(file.data)
            let size = UInt32(file.data.count)

            var localHeader = Data()
            localHeader.appendUInt32LE(0x04034B50) // Local file header signature
            localHeader.appendUInt16LE(20)         // Version needed (2.0)
            localHeader.appendUInt16LE(0x0800)     // UTF-8 filename flag
            localHeader.appendUInt16LE(0)          // Compression: 0 = Store
            localHeader.appendUInt16LE(0)          // Mod time
            localHeader.appendUInt16LE(0)          // Mod date
            localHeader.appendUInt32LE(crc)        // CRC-32
            localHeader.appendUInt32LE(size)       // Compressed size
            localHeader.appendUInt32LE(size)       // Uncompressed size
            localHeader.appendUInt16LE(UInt16(nameData.count))
            localHeader.appendUInt16LE(0)          // Extra length
            localHeader.append(nameData)

            var centralHeader = Data()
            centralHeader.appendUInt32LE(0x02014B50) // Central file header signature
            centralHeader.appendUInt16LE(20)         // Version made by
            centralHeader.appendUInt16LE(20)         // Version needed
            centralHeader.appendUInt16LE(0x0800)     // UTF-8 flag
            centralHeader.appendUInt16LE(0)          // Store
            centralHeader.appendUInt16LE(0)          // Mod time
            centralHeader.appendUInt16LE(0)          // Mod date
            centralHeader.appendUInt32LE(crc)        // CRC-32
            centralHeader.appendUInt32LE(size)       // Compressed
            centralHeader.appendUInt32LE(size)       // Uncompressed
            centralHeader.appendUInt16LE(UInt16(nameData.count))
            centralHeader.appendUInt16LE(0)          // Extra
            centralHeader.appendUInt16LE(0)          // Comment
            centralHeader.appendUInt16LE(0)          // Disk start
            centralHeader.appendUInt16LE(0)          // Internal attrs
            centralHeader.appendUInt32LE(0)          // External attrs
            centralHeader.appendUInt32LE(offset)     // Local header offset
            centralHeader.append(nameData)

            archive.append(localHeader)
            archive.append(file.data)
            centralDirectory.append(centralHeader)
            offset += UInt32(localHeader.count + file.data.count)
        }

        let cdOffset = UInt32(archive.count)
        let cdSize = UInt32(centralDirectory.count)
        archive.append(centralDirectory)

        var eocd = Data()
        eocd.appendUInt32LE(0x06054B50) // End of central directory signature
        eocd.appendUInt16LE(0)          // Disk number
        eocd.appendUInt16LE(0)          // Central dir start disk
        eocd.appendUInt16LE(UInt16(files.count))
        eocd.appendUInt16LE(UInt16(files.count))
        eocd.appendUInt32LE(cdSize)
        eocd.appendUInt32LE(cdOffset)
        eocd.appendUInt16LE(0)          // Comment length
        archive.append(eocd)
        return archive
    }

    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                let mask = (crc & 1) != 0 ? UInt32(0xEDB88320) : 0
                crc = (crc >> 1) ^ mask
            }
        }
        return crc ^ 0xFFFFFFFF
    }

    @MainActor
    static func exportTaxPackageZip(store: AppDataStore, year: Int) -> URL? {
        let ledgerCSV = buildYearLedgerCSV(transactions: store.transactions, categories: store.categories, year: year)
        let deductionsCSV = buildWorkDeductionsCSV(transactions: store.transactions, categories: store.categories, year: year)
        let summaryTXT = buildTaxSummaryReport(transactions: store.transactions, categories: store.categories, year: year, localeIdentifier: store.activeLocaleIdentifier)

        var files: [(name: String, data: Data)] = [
            ("Ledger-\(year).csv", Data(ledgerCSV.utf8)),
            ("Work-And-Tax-Deductions-\(year).csv", Data(deductionsCSV.utf8)),
            ("Tax-Summary-\(year).txt", Data(summaryTXT.utf8))
        ]

        if let pdfURL = MonthlyReportExporter.makePDF(store: store),
           let pdfData = try? Data(contentsOf: pdfURL) {
            files.append(("Monthly-Statement.pdf", pdfData))
        }

        let zipData = makeZipData(files: files)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("BUDget-Tax-Package-\(year).zip")
        do {
            try zipData.write(to: url, options: [.atomic])
            return url
        } catch {
            return nil
        }
    }
}

private extension Data {
    mutating func appendUInt16LE(_ value: UInt16) {
        var le = value.littleEndian
        append(Swift.withUnsafeBytes(of: &le) { Data($0) })
    }

    mutating func appendUInt32LE(_ value: UInt32) {
        var le = value.littleEndian
        append(Swift.withUnsafeBytes(of: &le) { Data($0) })
    }
}

struct BackupAndTaxHubView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var backupManager = ScheduledBackupManager.shared

    @State private var backupPassword = ""
    @State private var showingImporter = false
    @State private var pendingImportData: Data? = nil
    @State private var importPasswordPromptData: Data? = nil
    @State private var importPassword = ""
    @State private var pendingDiffSummary: BackupDiffSummary? = nil
    @State private var taxYear: Int = Calendar.current.component(.year, from: Date())
    @State private var taxZipURL: URL? = nil
    @State private var statusMessage: String? = nil

    private var availableYears: [Int] {
        let cur = Calendar.current.component(.year, from: Date())
        return [cur, cur - 1, cur - 2]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    if let statusMessage {
                        Section {
                            Label(statusMessage, systemImage: "checkmark.circle.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
                        }
                        .listRowBackground(H2Theme.obsidianSurface)
                    }

                    Section(header: Text(store.l("Scheduled Snapshots"))) {
                        Picker(store.l("Auto-Backup Cadence"), selection: $backupManager.cadence) {
                            ForEach(ScheduledBackupCadence.allCases) { item in
                                Text(store.l(item.rawValue)).tag(item)
                            }
                        }

                        SecureField(store.l("Optional encryption password (8+ chars)"), text: $backupPassword)

                        Button {
                            H2Haptic.success()
                            let entry = backupManager.runBackupNow(
                                store: store,
                                encryptionPassword: backupPassword.count >= 8 ? backupPassword : nil
                            )
                            backupPassword = ""
                            statusMessage = entry != nil ? store.l("Local snapshot saved!") : store.l("Could not create backup.")
                        } label: {
                            Label(store.l("Create Snapshot Now"), systemImage: "clock.badge.checkmark.fill")
                                .fontWeight(.bold)
                        }

                        ForEach(backupManager.entries) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 4) {
                                        if entry.isEncrypted {
                                            Image(systemName: "lock.fill")
                                                .foregroundStyle(.green)
                                                .font(.caption2)
                                        }
                                        Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                                            .font(.subheadline.bold())
                                    }
                                    Text("\(entry.transactionCount) tx • \(entry.billCount) bills • \(ByteCountFormatter.string(fromByteCount: Int64(entry.byteCount), countStyle: .file))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(store.l("Preview Diff")) {
                                    if let data = backupManager.loadData(for: entry) {
                                        inspectIncomingData(data)
                                    }
                                }
                                .font(.caption.bold())
                                .buttonStyle(.bordered)
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                backupManager.deleteEntry(backupManager.entries[index])
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section(header: Text(store.l("Diff-Preview Restore"))) {
                        Button {
                            showingImporter = true
                        } label: {
                            Label(store.l("Inspect Backup File Before Restoring"), systemImage: "doc.text.magnifyingglass")
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section(header: Text(store.l("Accountant Tax-Year ZIP Export"))) {
                        Picker(store.l("Tax Year"), selection: $taxYear) {
                            ForEach(availableYears, id: \.self) { yr in
                                Text(String(yr)).tag(yr)
                            }
                        }

                        Button {
                            H2Haptic.cardPop()
                            taxZipURL = AccountantTaxExportService.exportTaxPackageZip(store: store, year: taxYear)
                            statusMessage = taxZipURL != nil ? "Tax package BUDget-Tax-Package-\(taxYear).zip ready!" : store.l("Could not export ZIP.")
                        } label: {
                            Label(store.l("Build Tax ZIP (CSV + Summary + PDF)"), systemImage: "archivebox.fill")
                                .fontWeight(.bold)
                        }

                        if let taxZipURL {
                            ShareLink(item: taxZipURL) {
                                Label(store.l("Share Accountant Tax ZIP"), systemImage: "square.and.arrow.up.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                .h2HideScrollBackground()
            }
            .navigationTitle(store.l("Backups & Tax Export"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
                guard case .success(let urls) = result, let url = urls.first else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    inspectIncomingData(data)
                }
            }
            .alert(store.l("Encrypted Snapshot Password"), isPresented: Binding(
                get: { importPasswordPromptData != nil },
                set: { if !$0 { importPasswordPromptData = nil } }
            )) {
                SecureField(store.l("Password"), text: $importPassword)
                Button(store.l("Cancel"), role: .cancel) { importPasswordPromptData = nil }
                Button(store.l("Inspect Diff")) {
                    if let data = importPasswordPromptData {
                        inspectIncomingData(data, password: importPassword)
                    }
                    importPassword = ""
                    importPasswordPromptData = nil
                }
            }
            .sheet(item: Binding(
                get: { pendingDiffSummary.map { BackupDiffIdentifiable(summary: $0) } },
                set: { if $0 == nil { pendingDiffSummary = nil } }
            )) { wrapper in
                BackupDiffConfirmationSheet(
                    summary: wrapper.summary,
                    onConfirmRestore: {
                        if let data = pendingImportData {
                            let pwd = importPassword.isEmpty ? nil : importPassword
                            switch store.importBackupFile(data, password: pwd) {
                            case .success:
                                statusMessage = store.l("Backup restored after diff preview!")
                            case .failure(let err):
                                statusMessage = err.localizedDescription
                            }
                        }
                        pendingImportData = nil
                        pendingDiffSummary = nil
                    }
                )
                .h2Sheet(store)
            }
        }
    }

    private func inspectIncomingData(_ data: Data, password: String? = nil) {
        if EncryptedBackupEnvelope.isEncrypted(data), (password == nil || password?.isEmpty == true) {
            pendingImportData = data
            importPasswordPromptData = data
            return
        }
        switch BackupDiffSummary.inspect(data: data, password: password, store: store) {
        case .success(let diff):
            pendingImportData = data
            pendingDiffSummary = diff
        case .failure(let error):
            statusMessage = error.localizedDescription
        }
    }
}

private struct BackupDiffIdentifiable: Identifiable {
    let id = UUID()
    let summary: BackupDiffSummary
}

private struct BackupDiffConfirmationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    let summary: BackupDiffSummary
    let onConfirmRestore: () -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                VStack(alignment: .leading, spacing: 14) {
                    Text("\(summary.accountName) • \(summary.backupExportedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.subheadline.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)

                    VStack(spacing: 8) {
                        diffRow(store.l("Transactions"), current: summary.currentTxCount, incoming: summary.incomingTxCount, delta: summary.txDelta)
                        diffRow(store.l("Monthly Bills"), current: summary.currentBillsCount, incoming: summary.incomingBillsCount, delta: summary.billsDelta)
                        diffRow(store.l("Categories"), current: summary.currentCategoriesCount, incoming: summary.incomingCategoriesCount, delta: summary.categoriesDelta)
                        diffRow(store.l("Wallet Cards"), current: summary.currentCardsCount, incoming: summary.incomingCardsCount, delta: summary.cardsDelta)
                        diffRow(store.l("Savings Goals"), current: summary.currentGoalsCount, incoming: summary.incomingGoalsCount, delta: summary.goalsDelta)
                        diffRow(store.l("Debt Accounts"), current: summary.currentDebtsCount, incoming: summary.incomingDebtsCount, delta: summary.debtsDelta)
                    }
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

                    Text(store.l("Restoring replaces your current local account items with this snapshot."))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button {
                        H2Haptic.success()
                        onConfirmRestore()
                        dismiss()
                    } label: {
                        Label(store.l("Restore This Snapshot"), systemImage: "arrow.counterclockwise.circle.fill")
                            .font(.headline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)

                    Spacer()
                }
                .padding()
            }
            .navigationTitle(store.l("Backup Diff Preview"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Cancel")) { dismiss() }
                }
            }
        }
    }

    private func diffRow(_ label: String, current: Int, incoming: Int, delta: Int) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
            Spacer()
            Text("\(current) → \(incoming)")
                .font(.subheadline.bold().monospacedDigit())
            if delta != 0 {
                Text(delta > 0 ? "+\(delta)" : "\(delta)")
                    .font(.caption.bold().monospacedDigit())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background((delta > 0 ? Color.green : Color.orange).opacity(0.2), in: Capsule())
                    .foregroundStyle(delta > 0 ? .green : .orange)
            }
        }
    }
}
