import Foundation

/// A field value in a BUDget Cloud document.
nonisolated enum CloudValue: Equatable, Codable, Sendable {
    case string(String)
    case int(Int)
    case bool(Bool)
    case timestamp(Date)
    case null
}

/// A document ready to upload. The sync code adds `schemaVersion`, `createdAt`, `updatedAt` and `deletedAt`.
nonisolated struct CloudRecord: Equatable, Sendable {
    let id: String
    let fields: [String: CloudValue]
}

nonisolated enum CloudKind: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable {
    case categories, transactions, bills, incomeSources, debts, savingsGoals, cards
    case jobs, payEntries, taxCosts, freeTrials, receipts, fillUps, carServices, hangouts
}

/// Converts a local profile to the cloud format, following section 8 of `shared/SPEC.md`.
///
/// This only reads the data it is given. Sign-in secrets, bank connections, places where money was spent,
/// receipt photos, zakat, and family, business and vault data are never included.
enum CloudMigration {
    /// Something that can't be uploaded exactly as it is. Show these before asking the user to confirm.
    struct Issue: Equatable {
        enum Problem: Equatable {
            /// Not uploaded, because the cloud wouldn't accept it.
            case skipped(reason: String)
            /// Uploaded with this field changed to fit the cloud's limits.
            case adjusted(field: String)
        }
        let kind: CloudKind
        let id: UUID
        let name: String
        let problem: Problem
    }

    struct Plan {
        var profile: [String: CloudValue]
        var records: [CloudKind: [CloudRecord]]
        var issues: [Issue]

        var recordCount: Int { records.values.reduce(0) { $0 + $1.count } }
        var skippedCount: Int {
            issues.count { if case .skipped = $0.problem { true } else { false } }
        }
    }

    /// - Parameters:
    ///   - alsoKnown: IDs of categories and cards that exist in the cloud but not in `ledger`.
    ///   - keepsFutureTimes: For profiles that already sync, where later-dated transactions count towards a balance on their own.
    static func plan(
        profile: UserAccountProfile,
        ledger: AccountLedgerBundle,
        language: AppLanguage,
        timeZone: TimeZone = .current,
        uploadedAt: Date = Date(),
        alsoKnown: Set<String> = [],
        keepsFutureTimes: Bool = false
    ) -> Plan {
        let exponent = profile.currency.minorUnitDecimals
        let cycleStartDay = min(max(profile.cycleStartDay, 1), 28)
        let today = CloudBudget.Day(uploadedAt, in: timeZone)
        let cycle = CloudBudget.Cycle(containing: today, startDay: cycleStartDay)
        let paidCycle = CloudValue.string(cycle.start.description)
        var issues: [Issue] = []

        /// Converts one kind of record, collecting anything the user should know about.
        func convert<Item: Identifiable>(
            _ kind: CloudKind, _ items: [Item], name: (Item) -> String,
            fields: (Item, inout Draft) -> [String: CloudValue]
        ) -> [CloudRecord] where Item.ID == UUID {
            var seen = Set<UUID>()
            return items.compactMap { item in
                var draft = Draft(exponent: exponent)
                let values = fields(item, &draft)
                if !seen.insert(item.id).inserted { draft.skipReason = "Another record has the same ID" }
                if let reason = draft.skipReason {
                    issues.append(Issue(kind: kind, id: item.id, name: name(item), problem: .skipped(reason: reason)))
                    return nil
                }
                issues += draft.adjusted.map { Issue(kind: kind, id: item.id, name: name(item), problem: .adjusted(field: $0)) }
                return CloudRecord(id: cloudID(item.id), fields: values)
            }
        }

        let categories = convert(.categories, ledger.categories, name: \.name) { item, draft in
            [
                "name": draft.text("name", item.name, max: 80),
                "limitMinor": draft.money("limit", item.budgetLimit),
                "color": color(item.colorHex),
                "icon": icon(item.iconName, fallback: "tag"),
                "isEssential": .bool(item.isEssential),
            ]
        }

        let cards = convert(.cards, ledger.cards, name: \.nickname) { item, draft in
            [
                "nickname": draft.text("nickname", item.nickname, max: 80),
                "issuer": draft.text("issuer", item.issuer, max: 80),
                "network": .string(network(item.network)),
                "last4": last4(item.last4),
                "isCredit": .bool(item.isCredit),
                "anchorBalanceMinor": draft.money("balance", item.currentBalance, allowsNegative: true),
                "anchorAt": .time(uploadedAt),
                "limitMinor": item.isCredit ? draft.money("credit limit", item.creditLimit) : .int(0),
                "aprBps": item.isCredit ? draft.percent("APR", item.apr, max: 100_000) : .int(0),
                "cashbackBps": draft.percent("cashback", item.cashbackPercent, max: 10_000),
                "dueDay": item.isCredit && (1...31).contains(item.dueDayOfMonth) ? .int(item.dueDayOfMonth) : .null,
            ]
        }

        let categoryIDs = Set(categories.map(\.id)).union(alsoKnown)
        let cardIDs = Set(cards.map(\.id)).union(alsoKnown)
        func link(_ id: UUID?, in known: Set<String>) -> CloudValue {
            guard let id = id.map({ cloudID($0) }), known.contains(id) else { return .null }
            return .string(id)
        }

        let transactions = convert(.transactions, ledger.transactions, name: \.title) { item, draft in
            [
                "title": draft.text("title", item.title, max: 120),
                "amountMinor": draft.money("amount", item.amount, min: 1),
                "type": .string(item.type == .income ? "income" : "expense"),
                "localDate": .string(CloudBudget.Day(item.date, in: timeZone).description),
                // The card balance shown now already includes future-dated transactions. Keeping a
                // time after the balance's own time would count them twice.
                "occurredAt": .time(keepsFutureTimes ? item.date : min(item.date, uploadedAt)),
                "categoryId": link(item.categoryId, in: categoryIDs),
                "cardId": link(item.cardId, in: cardIDs),
                "toCardId": .null,
                "paymentMethod": .string(paymentMethod(item.paymentMethod)),
                "source": .string(source(item.sourceChannel)),
                // Left empty because the app builds some bank references from part of the account number.
                "importRef": .null,
                "notes": draft.optionalText("notes", item.notes, max: 1000),
            ]
        }

        let bills = convert(.bills, ledger.monthlyBills, name: \.name) { item, draft in
            let amount = draft.money("amount", item.amount)
            var reimbursement = draft.money("reimbursement", item.reimbursement)
            if case .int(let total) = amount, case .int(let back) = reimbursement, back > total {
                reimbursement = amount
                draft.adjusted.append("reimbursement")
            }
            return [
                "name": draft.text("name", item.name, max: 80),
                "amountMinor": amount,
                "reimbursementMinor": reimbursement,
                "dueDay": draft.whole("due day", item.dayOfMonth, in: 1...31),
                "group": .string(billGroup(item.group)),
                "lastPaidCycle": item.isPaidThisMonth ? paidCycle : .null,
            ]
        }

        let incomeSources = convert(.incomeSources, ledger.incomeSources, name: \.name) { item, draft in
            [
                "name": draft.text("name", item.name, max: 80),
                "amountMinor": draft.money("amount", item.amount),
                "notes": draft.optionalText("notes", item.notes, max: 1000),
            ]
        }

        let debts = convert(.debts, ledger.debts, name: \.name) { item, draft in
            [
                "name": draft.text("name", item.name, max: 80),
                "balanceMinor": draft.money("balance", item.totalBalance),
                "paymentMinor": draft.money("payment", item.monthlyPayment),
                "aprBps": draft.percent("APR", item.interestRateAPR, max: 100_000),
                "lastPaidCycle": item.isPaidThisMonth ? paidCycle : .null,
            ]
        }

        let savingsGoals = convert(.savingsGoals, ledger.savingsGoals, name: \.name) { item, draft in
            [
                "name": draft.text("name", item.name, max: 80),
                "targetMinor": draft.money("target", item.targetAmount),
                "currentMinor": draft.money("saved amount", item.currentAmount),
                "color": color(item.colorHex),
                "icon": icon(item.iconName, fallback: "star"),
                "deadline": item.deadline.map { .string(CloudBudget.Day($0, in: timeZone).description) } ?? .null,
                "notes": draft.optionalText("notes", item.notes, max: 1000),
            ]
        }

        func day(_ date: Date) -> CloudValue { .string(CloudBudget.Day(date, in: timeZone).description) }
        let work = ledger.growth.workLog

        let jobs = convert(.jobs, work.jobs, name: \.name) { item, draft in
            [
                "name": draft.text("name", item.name, max: 80),
                "isSelfEmployed": .bool(item.isSelfEmployed),
                "hourlyRateMinor": draft.money("hourly rate", item.hourlyRate),
            ]
        }

        let payEntries = convert(.payEntries, work.pay, name: \.note) { item, draft in
            let earned = draft.money("pay", item.earned)
            return [
                "jobId": .string(cloudID(item.jobID)),
                "localDate": day(item.date),
                "minutes": draft.units("hours", item.hours, per: 60, in: 0...60_000),
                "earnedMinor": earned,
                "takenOffMinor": draft.money("tax taken off", item.takenOff, upTo: earned),
                "metres": draft.units("distance", item.kilometres, per: 1000, in: 0...100_000_000),
                "notes": draft.optionalText("notes", item.note, max: 1000),
            ]
        }

        let taxCosts = convert(.taxCosts, work.costs, name: { $0.note.isEmpty ? $0.kind.title : $0.note }) { item, draft in
            let amount = draft.money("amount", item.amount)
            return [
                "kind": .string(item.kind.rawValue),
                "localDate": day(item.date),
                "amountMinor": amount,
                "workBps": draft.percent("work share", item.workPercent, max: 10_000),
                "paidBackMinor": draft.money("amount paid back", item.paidBack, upTo: amount),
                "isOfficial": .bool(item.isOfficial == true),
                "notes": draft.optionalText("notes", item.note, max: 1000),
            ]
        }

        let freeTrials = convert(.freeTrials, ledger.growth.freeTrials, name: \.name) { item, draft in
            [
                "name": draft.text("name", item.name, max: 80),
                "endsOn": day(item.ends),
                "priceMinor": draft.money("price", item.price),
            ]
        }

        // Only the details. The photo stays on the device.
        let receipts = convert(.receipts, ledger.growth.keptReceipts, name: { $0.item.isEmpty ? $0.store : $0.item }) { item, draft in
            [
                "store": draft.text("store", item.store, max: 80),
                "item": draft.optionalText("item", item.item, max: 200),
                "localDate": day(item.date),
                "amountMinor": draft.money("amount", item.amount),
                "returnBy": item.returnBy.map(day) ?? .null,
                "warrantyUntil": item.warrantyUntil.map(day) ?? .null,
                "taxKind": item.taxKind.map { .string($0.rawValue) } ?? .null,
            ]
        }

        let fillUps = convert(.fillUps, ledger.growth.carLog.fills, name: { CloudBudget.Day($0.date, in: timeZone).description }) { item, draft in
            [
                "localDate": day(item.date),
                "millilitres": draft.units("litres", item.litres, per: 1000, in: 1...1_000_000),
                "totalMinor": draft.money("total", item.total, min: 1),
                "odometerMetres": draft.units("odometer", item.odometer, per: 1000, in: 1...5_000_000_000),
                "isFull": .bool(item.isFull),
                "missedOne": .bool(item.missedOne == true),
            ]
        }

        let carServices = convert(.carServices, ledger.growth.carLog.services, name: \.name) { item, draft in
            let reading = item.lastOdometer.flatMap { $0 > 0 ? $0 : nil }
            let distance = item.everyKilometres.flatMap { $0 > 0 ? $0 : nil }
            if item.everyMonths == nil, distance == nil || reading == nil {
                draft.skipReason = "It needs a number of months, or a distance and the odometer"
            }
            return [
                "name": draft.text("name", item.name, max: 80),
                "lastDate": day(item.lastDate),
                "lastOdometerMetres": reading.map { draft.units("odometer", $0, per: 1000, in: 1...5_000_000_000) } ?? .null,
                "everyMonths": item.everyMonths.map { draft.whole("months", $0, in: 1...120) } ?? .null,
                "everyMetres": distance.map { draft.units("distance", $0, per: 1000, in: 1...1_000_000_000) } ?? .null,
                "costMinor": draft.money("cost", item.cost),
            ]
        }

        // Friends aren't sent. A place is rounded to about 1 km first.
        let hangouts = convert(.hangouts, ledger.growth.plannedHangouts, name: \.title) { item, draft in
            var hasSpot = false
            if let latitude = item.latitude, let longitude = item.longitude {
                hasSpot = (-90...90).contains(latitude) && (-180...180).contains(longitude)
            }
            return [
                "title": draft.text("title", item.title, max: 120),
                "emoji": .string((1...16).contains(item.emoji.utf16.count) ? item.emoji : "🎉"),
                "localDate": day(item.date),
                "localTime": .string(clock(item.date, in: timeZone)),
                "place": draft.optionalText("place", item.place, max: 120),
                "latE2": hasSpot ? .int(hundredths(item.latitude!)) : .null,
                "lonE2": hasSpot ? .int(hundredths(item.longitude!)) : .null,
                "budgetMinor": draft.money("budget", item.budget),
                "notes": draft.optionalText("notes", item.notes, max: 1000),
            ]
        }

        var profileDraft = Draft(exponent: exponent)
        return Plan(
            profile: [
                "displayName": profileDraft.text("name", profile.displayName, max: 80),
                "currency": .string(profile.currency.code),
                "currencyExponent": .int(exponent),
                "cycleStartDay": .int(cycleStartDay),
                "timeZone": .string(timeZone.identifier),
                "language": .string(language == .arabic ? "ar" : "en"),
                "manualAssetsMinor": .int(max(0, minorUnits(ledger.manualAssetsBalance, exponent: exponent) ?? 0)),
            ],
            records: [
                .categories: categories, .transactions: transactions, .bills: bills, .incomeSources: incomeSources,
                .debts: debts, .savingsGoals: savingsGoals, .cards: cards,
                .jobs: jobs, .payEntries: payEntries, .taxCosts: taxCosts, .freeTrials: freeTrials,
                .receipts: receipts, .fillUps: fillUps, .carServices: carServices, .hangouts: hangouts,
            ],
            issues: issues
        )
    }

    /// Uploading twice writes the same documents, because the IDs don't change.
    static func cloudID(_ id: UUID) -> String { id.uuidString.lowercased() }

    static let largestAmount = 9_000_000_000_000

    /// Converts to minor units, rounding halves up. Returns `nil` if the result is outside the cloud's limits.
    static func minorUnits(_ amount: Double, exponent: Int) -> Int? {
        // Going through text keeps amounts such as 1.005 exact.
        guard amount.isFinite, abs(amount) < 1e14, var scaled = Decimal(string: "\(amount)", locale: Locale(identifier: "en_US_POSIX"))
        else { return nil }
        scaled = scaled * pow(Decimal(10), exponent) + Decimal(string: "0.5")!
        var whole = Decimal()
        NSDecimalRound(&whole, &scaled, 0, .down)
        guard abs(whole) <= Decimal(largestAmount) else { return nil }
        return NSDecimalNumber(decimal: whole).intValue
    }
}

// MARK: - Fitting values to the cloud's limits

private extension CloudMigration {
    /// Tracks what had to change, or why a record can't be uploaded, while its fields are built.
    struct Draft {
        let exponent: Int
        var skipReason: String?
        var adjusted: [String] = []

        mutating func money(_ field: String, _ amount: Double, min: Int = 0, allowsNegative: Bool = false) -> CloudValue {
            guard let minor = minorUnits(amount, exponent: exponent) else {
                skipReason = skipReason ?? "The \(field) is too large or isn't a number"
                return .null
            }
            guard allowsNegative || minor >= min else {
                skipReason = skipReason ?? (min > 0 ? "The \(field) must be more than 0" : "The \(field) is below 0")
                return .null
            }
            return .int(minor)
        }

        /// An amount that can't be more than another one, such as tax taken off a pay.
        mutating func money(_ field: String, _ amount: Double, upTo total: CloudValue) -> CloudValue {
            let value = money(field, amount)
            guard case .int(let part) = value, case .int(let whole) = total, part > whole else { return value }
            adjusted.append(field)
            return total
        }

        /// Hours to minutes, kilometres to metres & litres to millilitres.
        mutating func units(_ field: String, _ value: Double, per scale: Double, in range: ClosedRange<Int>) -> CloudValue {
            let scaled = (value * scale).rounded()
            guard scaled.isFinite, scaled >= Double(range.lowerBound), scaled <= Double(range.upperBound) else {
                skipReason = skipReason ?? "The \(field) is missing or too large"
                return .null
            }
            return .int(Int(scaled))
        }

        mutating func percent(_ field: String, _ value: Double, max: Int) -> CloudValue {
            let bps = minorUnits(value, exponent: 2) ?? 0
            let fitted = Swift.min(Swift.max(bps, 0), max)
            if fitted != bps || !value.isFinite { adjusted.append(field) }
            return .int(fitted)
        }

        mutating func whole(_ field: String, _ value: Int, in range: ClosedRange<Int>) -> CloudValue {
            let fitted = min(max(value, range.lowerBound), range.upperBound)
            if fitted != value { adjusted.append(field) }
            return .int(fitted)
        }

        mutating func text(_ field: String, _ value: String, max: Int) -> CloudValue {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                adjusted.append(field)
                return .string("Untitled")
            }
            return .string(shorten(field, trimmed, max: max))
        }

        mutating func optionalText(_ field: String, _ value: String?, max: Int) -> CloudValue {
            let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? .null : .string(shorten(field, trimmed, max: max))
        }

        private mutating func shorten(_ field: String, _ value: String, max: Int) -> String {
            guard value.utf16.count > max else { return value }
            adjusted.append(field)
            var result = ""
            var length = 0
            // Whole characters only, so an emoji is never cut in half.
            for character in value {
                length += character.utf16.count
                if length > max { break }
                result.append(character)
            }
            return result
        }
    }

    static func hundredths(_ degrees: Double) -> Int { Int((degrees * 100).rounded()) }

    /// The time as `HH:MM`, on a 24-hour clock.
    static func clock(_ date: Date, in timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        func pad(_ value: Int?) -> String { (value ?? 0) < 10 ? "0\(value ?? 0)" : "\(value ?? 0)" }
        return "\(pad(parts.hour)):\(pad(parts.minute))"
    }

    static func color(_ hex: String) -> CloudValue {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# ")).uppercased()
        let isHex = cleaned.utf8.count == 6 && cleaned.utf8.allSatisfy { (48...57).contains($0) || (65...70).contains($0) }
        return .string(isHex ? cleaned : "7C3AED")
    }

    static func icon(_ name: String, fallback: String) -> CloudValue {
        .string((1...40).contains(name.utf16.count) ? name : fallback)
    }

    /// `0000` is the app's placeholder for a card with no number.
    static func last4(_ digits: String) -> CloudValue {
        let isValid = digits.utf8.count == 4 && digits.utf8.allSatisfy { (48...57).contains($0) } && digits != "0000"
        return isValid ? .string(digits) : .null
    }

    static func network(_ network: CardNetwork) -> String {
        switch network {
        case .visa: "visa"
        case .mastercard: "mastercard"
        case .amex: "amex"
        case .interacDebit: "interac"
        case .cash: "cash"
        case .appleCash: "other"
        }
    }

    static func paymentMethod(_ method: PaymentMethod) -> String {
        switch method {
        case .applePay: "applePay"
        case .card: "card"
        case .debit: "debit"
        case .cash: "cash"
        case .eTransfer: "eTransfer"
        }
    }

    static func source(_ channel: TransactionSourceChannel) -> String {
        switch channel {
        case .applePay: "applePay"
        case .bankFeed, .statementImport: "import"
        case .manual, .receiptOCR, .widget, .split: "manual"
        }
    }

    static func billGroup(_ group: String) -> String {
        let name = group.trimmingCharacters(in: .whitespaces).lowercased()
        return ["shelter", "utility", "subscription"].contains(name) ? name : "other"
    }
}
