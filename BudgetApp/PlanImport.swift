import Foundation
import SwiftUI
import UniformTypeIdentifiers
#if canImport(PassKit)
import PassKit
#endif

/// A plan file: categories with budgets, bills, income, debts, merchant rules and paydays.
/// Importing adds to what's there. Items with the same name are updated, never doubled.
struct PlanFile: Decodable {
    struct Category: Decodable { var name: String; var limit: Double; var icon: String?; var color: String?; var essential: Bool? }
    struct Bill: Decodable {
        var name: String; var amount: Double; var day: Int
        var reimbursement: Double?; var group: String?; var icon: String?; var color: String?; var paid: Bool?
    }
    struct Income: Decodable { var name: String; var amount: Double; var notes: String? }
    struct Debt: Decodable { var name: String; var monthly: Double; var balance: Double?; var apr: Double? }
    struct Rule: Decodable { var match: String; var category: String }
    /// `replaces` is the last 4 digits the card has now, when they're wrong.
    struct Card: Decodable {
        var name: String; var last4: String; var replaces: String?; var issuer: String?; var network: String?
        var credit: Bool?; var limit: Double?; var overdraft: Double?; var balance: Double?; var color: String?
    }
    struct Rename: Decodable { var from: String; var to: String }
    struct Job: Decodable { var name: String; var selfEmployed: Bool? }
    struct Member: Decodable { var name: String; var role: AccountRole; var emoji: String? }
    struct Payday: Decodable { var start: String; var everyDays: Int }

    var categories: [Category]?
    var bills: [Bill]?
    var income: [Income]?
    var debts: [Debt]?
    var rules: [Rule]?
    var cards: [Card]?
    var payday: Payday?
    var renames: [Rename]?
    var jobs: [Job]?
    var family: [Member]?
    /// Also sorts what's already logged with this file's rules.
    var resort: Bool?
}

/// The day pay comes in, repeating every few days.
enum PaydaySchedule {
    static let startKey = "h2_payday_start_v1"
    static let everyKey = "h2_payday_every_v1"

    static func next(after date: Date, start: Date, everyDays: Int, calendar: Calendar = .current) -> Date? {
        guard everyDays > 0 else { return nil }
        let from = calendar.startOfDay(for: start), today = calendar.startOfDay(for: date)
        guard from <= today else { return from }
        let days = calendar.dateComponents([.day], from: from, to: today).day ?? 0
        return calendar.date(byAdding: .day, value: (days / everyDays + 1) * everyDays, to: from)
    }

    static func saved(after date: Date = Date(), defaults: UserDefaults = .standard) -> Date? {
        guard let start = defaults.object(forKey: startKey) as? Date else { return nil }
        return next(after: date, start: start, everyDays: defaults.integer(forKey: everyKey))
    }

    static func save(_ payday: PlanFile.Payday, defaults: UserDefaults = .standard) {
        let format = DateFormatter()
        format.calendar = Calendar(identifier: .gregorian)
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        guard payday.everyDays > 0, let start = format.date(from: payday.start) else { return }
        defaults.set(start, forKey: startKey)
        defaults.set(payday.everyDays, forKey: everyKey)
    }
}

extension AppDataStore {
    /// Adds a plan file to the open profile. Returns how many items were added or updated.
    @discardableResult
    func importPlan(_ data: Data, defaults: UserDefaults = .standard) throws -> Int {
        let plan = try JSONDecoder().decode(PlanFile.self, from: data)
        func same(_ a: String, _ b: String) -> Bool { a.caseInsensitiveCompare(b) == .orderedSame }
        var count = 0

        for item in plan.renames ?? [] {
            guard var old = categories.first(where: { same($0.name, item.from) }), !categories.contains(where: { same($0.name, item.to) }) else { continue }
            old.name = item.to
            updateCategory(old)
            count += 1
        }
        for item in plan.categories ?? [] {
            if var old = categories.first(where: { same($0.name, item.name) }) {
                old.budgetLimit = item.limit
                updateCategory(old)
            } else {
                addCategory(name: item.name, limit: item.limit, colorHex: item.color ?? "7C3AED", icon: item.icon ?? "tag.fill", isEssential: item.essential ?? false)
            }
            count += 1
        }
        for item in plan.bills ?? [] {
            let day = min(max(item.day, 1), 31)
            if var old = monthlyBills.first(where: { same($0.name, item.name) }) {
                old.amount = item.amount
                old.dayOfMonth = day
                old.reimbursement = item.reimbursement ?? 0
                old.group = item.group ?? old.group
                updateBill(old)
            } else {
                addBill(MonthlyBill(name: item.name, amount: item.amount, dayOfMonth: day, reimbursement: item.reimbursement ?? 0,
                                    group: item.group ?? "Subscription", isPaidThisMonth: item.paid ?? false,
                                    iconName: item.icon ?? "creditcard.fill", colorHex: item.color ?? "7C3AED"))
            }
            count += 1
        }
        for item in plan.income ?? [] {
            if var old = incomeSources.first(where: { same($0.name, item.name) }) {
                old.amount = item.amount
                old.notes = item.notes
                updateIncomeSource(old)
            } else {
                addIncomeSource(IncomeSource(name: item.name, amount: item.amount, notes: item.notes))
            }
            count += 1
        }
        for item in plan.debts ?? [] {
            if var old = debts.first(where: { same($0.name, item.name) }) {
                old.monthlyPayment = item.monthly
                old.totalBalance = item.balance ?? old.totalBalance
                old.interestRateAPR = item.apr ?? old.interestRateAPR
                updateDebt(old)
            } else {
                addDebt(DebtItem(name: item.name, monthlyPayment: item.monthly, totalBalance: item.balance ?? 0, interestRateAPR: item.apr ?? 0))
            }
            count += 1
        }
        // The file's order matters: the first matching rule wins.
        for item in plan.rules ?? [] {
            guard let category = categories.first(where: { same($0.name, item.category) }),
                  !merchantRules.contains(where: { same($0.matchText, item.match) }) else { continue }
            merchantRules.append(MerchantRule(matchText: item.match, categoryId: category.id))
            count += 1
        }
        for item in plan.cards ?? [] {
            let digits = [item.last4, item.replaces ?? item.last4]
            if var old = cards.first(where: { digits.contains($0.last4) }) {
                old.nickname = item.name
                old.last4 = item.last4
                old.currentBalance = item.balance ?? old.currentBalance
                old.creditLimit = item.limit ?? old.creditLimit
                old.overdraftLimit = item.overdraft ?? old.overdraftLimit
                old.isApplePayLinked = true
                updateCard(old)
            } else {
                var new = WalletCard(nickname: item.name, issuer: item.issuer ?? item.name, network: item.network.flatMap(CardNetwork.init(rawValue:)) ?? .visa,
                                   last4: item.last4, isCredit: item.credit ?? false, creditLimit: item.limit ?? 0, currentBalance: item.balance ?? 0,
                                   apr: 0, cashbackPercent: 0, colorStartHex: item.color ?? "7C3AED", colorEndHex: "140726")
                new.overdraftLimit = item.overdraft
                addCard(new)
            }
            if let balance = item.balance, var bank = bankConnections.first(where: { digits.contains($0.accountMask) }) {
                bank.currentBalance = balance
                updateBankConnection(bank)
            }
            if let wrong = item.replaces, var bank = bankConnections.first(where: { $0.accountMask == wrong }) {
                bank.accountMask = item.last4
                updateBankConnection(bank)
            }
            count += 1
        }
        if plan.resort == true {
            let new = (plan.rules ?? []).compactMap { item -> MerchantRule? in
                guard let category = categories.first(where: { same($0.name, item.category) }) else { return nil }
                return MerchantRule(matchText: item.match, categoryId: category.id)
            }
            // Changed in one go, so the ledger is saved once.
            transactions = transactions.map { old in
                guard let category = new.first(where: { $0.matches(old.title) })?.categoryId, category != old.categoryId else { return old }
                var sorted = old
                sorted.categoryId = category
                count += 1
                return sorted
            }
        }
        for item in plan.jobs ?? [] where !growth.workLog.jobs.contains(where: { same($0.name, item.name) }) {
            growth.workLog.jobs.append(WorkJob(name: item.name, isSelfEmployed: item.selfEmployed ?? false))
            count += 1
        }
        for item in plan.family ?? [] where !familyMembers.contains(where: { same($0.name, item.name) }) {
            addFamilyMember(FamilyMember(name: item.name, role: item.role, avatarEmoji: item.emoji ?? "💜", monthlyAllowance: 0, pinCode: ""))
            count += 1
        }
        if let payday = plan.payday { PaydaySchedule.save(payday, defaults: defaults) }
        return count
    }
}

/// "Import Plan" in the Plan menu.
struct PlanImporter: ViewModifier {
    @EnvironmentObject private var store: AppDataStore
    @Binding var isPresented: Bool
    @State private var message: String?

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do {
                    let count = try store.importPlan(Data(contentsOf: url))
                    message = "\(store.l("Added or updated")): \(count)"
                } catch {
                    message = store.l("This file isn't a BUDget plan.")
                }
            }
            .alert(store.l("Import Plan"), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button(store.l("Done")) { message = nil }
            } message: { Text(message ?? "") }
    }
}

/// Store cards and passes for the Card & ID Vault. They're encrypted as soon as they're added.
struct PassFile: Decodable {
    struct Pass: Decodable {
        var title: String; var issuer: String?; var number: String?; var barcode: String?
        var format: VaultBarcodeFormat?; var holder: String?; var places: [String]?; var color: String?
        /// Dates are yyyy-MM-dd. The photo is Base64.
        var kind: VaultItemKind?; var issued: String?; var expires: String?; var notes: String?; var photo: Data?
    }
    var passes: [Pass]
}

extension SecureVaultStore {
    private static func day(_ text: String) -> Date? {
        let format = DateFormatter()
        format.calendar = Calendar(identifier: .gregorian)
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        return format.date(from: text)
    }

    /// Adds the passes that aren't in the vault yet. Returns how many were added.
    func importPasses(_ data: Data) throws -> Int {
        if let file = try? JSONDecoder().decode(PassFile.self, from: data) {
            var added = 0
            for pass in file.passes.reversed() {
                let barcode = pass.barcode ?? ""
                let kind = pass.kind ?? .membership
                let known = items.contains {
                    barcode.isEmpty ? $0.kind == kind && $0.title == pass.title && $0.number == (pass.number ?? "") : $0.barcodeValue == barcode
                }
                guard !known else { continue }
                var item = VaultItem(kind: kind, title: pass.title)
                item.issuer = pass.issuer ?? ""
                item.number = pass.number ?? ""
                item.holderName = pass.holder ?? ""
                item.barcodeValue = barcode
                item.barcodeFormat = barcode.isEmpty ? .none : pass.format ?? .code128
                item.linkedPlaces = pass.places ?? []
                item.issueDate = pass.issued.flatMap(Self.day)
                item.expiryDate = pass.expires.flatMap(Self.day)
                item.notes = pass.notes ?? ""
                item.frontImageData = pass.photo
                if let color = pass.color { item.colorHex = color }
                try upsert(item)
                added += 1
            }
            return added
        }
        #if canImport(PassKit) && (os(iOS) || os(macOS) || os(visionOS))
        let pkPass = try PKPass(data: data)
        let title = pkPass.organizationName.isEmpty ? pkPass.localizedDescription : pkPass.organizationName
        let number = pkPass.serialNumber
        let known = items.contains { $0.title == title && $0.number == number }
        guard !known else { return 0 }
        let kind: VaultItemKind = (pkPass.localizedName.localizedCaseInsensitiveContains("ticket") || pkPass.localizedName.localizedCaseInsensitiveContains("boarding")) ? .ticket : .membership
        var item = VaultItem(kind: kind, title: title.isEmpty ? "Wallet Pass" : title)
        item.issuer = pkPass.organizationName
        item.number = number
        item.barcodeValue = number
        item.barcodeFormat = number.isEmpty ? .none : .qr
        item.notes = pkPass.localizedDescription
        item.customEmoji = kind == .ticket ? "🎟️" : "⭐️"
        item.tierBadge = "PASS"
        item.rawSignedPKPassData = data
        try upsert(item)
        return 1
        #else
        _ = try JSONDecoder().decode(PassFile.self, from: data)
        return 0
        #endif
    }
}

/// "Import cards" in the vault's + menu.
struct PassImporter: ViewModifier {
    @EnvironmentObject private var store: AppDataStore
    @Binding var isPresented: Bool
    @State private var message: String?

    func body(content: Content) -> some View {
        let pkpassType = UTType(filenameExtension: "pkpass") ?? .data
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.json, pkpassType]) { result in
                guard case .success(let url) = result else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do {
                    message = "\(store.l("Added or updated")): \(try SecureVaultStore.shared.importPasses(Data(contentsOf: url)))"
                } catch {
                    message = store.l(error.localizedDescription)
                }
            }
            .alert(store.l("Import cards"), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button(store.l("Done")) { message = nil }
            } message: { Text(message ?? "") }
    }
}
