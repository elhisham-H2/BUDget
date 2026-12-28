import Foundation

/// A saved cloud record, without its server times.
nonisolated struct CloudDocument: Equatable, Codable, Sendable {
    var fields: [String: CloudValue]
    var isDeleted = false
    var schemaVersion = 1

    /// A newer app wrote this, so this version must not change it.
    var isTooNew: Bool { schemaVersion > 1 }
}

/// Keeps a local profile and its cloud copy the same, following section 6 of `shared/SPEC.md`.
///
/// It remembers how both sides looked after the last sync. Anything that differs from that on the
/// phone gets sent, and anything that differs in the cloud gets applied here, one field at a time.
/// This part only does the comparing. `CloudSyncSession` does the sending and saving.
enum CloudSync {
    typealias Records = [CloudKind: [String: CloudDocument]]

    struct Snapshot {
        var profile: [String: CloudValue]
        var records: Records
    }

    /// Both sides after the last sync.
    struct Memory: Codable, Equatable {
        var cloud: Records = [:]
        var local: [CloudKind: [String: [String: CloudValue]]] = [:]
        var localProfile: [String: CloudValue] = [:]
    }

    enum Change: Equatable {
        case create(CloudKind, String, [String: CloudValue])
        case update(CloudKind, String, [String: CloudValue])
        case delete(CloudKind, String)
        /// Undoes a deletion.
        case restore(CloudKind, String, [String: CloudValue])
        case profile([String: CloudValue])
    }

    /// What to do when a large part of the budget was deleted on this phone.
    enum LargeDeletion { case ask, send, undo }

    struct Outcome {
        var ledger: AccountLedgerBundle
        var cycleStartDay: Int
        var memory: Memory
        var changes: [Change] = []
        /// Above 0 when nothing was synced because so much was deleted that the user should confirm it.
        var deletionsToConfirm = 0
        /// Records on this phone that the cloud wouldn't accept, such as one with an amount of 0.
        var notSent = 0
        /// The iPhone app has no transfers yet. They still count towards card balances.
        var transfers = 0
    }

    static func needsConfirmation(deleting count: Int, of total: Int) -> Bool { count > 10 && count * 4 > total }

    static func reconcile(
        profile: UserAccountProfile, ledger: AccountLedgerBundle, memory: Memory, snapshot: Snapshot,
        editedBalances: Set<UUID> = [], largeDeletion: LargeDeletion = .ask, now: Date = Date()
    ) -> Outcome {
        var cloud = snapshot
        var changes: [Change] = []
        let exponent = profile.currency.minorUnitDecimals
        let timeZone = snapshot.profile["timeZone"]?.text.flatMap(TimeZone.init(identifier:)) ?? .current

        // Profile: the cycle start day and manual assets.
        let localProfile: [String: CloudValue] = [
            "cycleStartDay": .int(min(max(profile.cycleStartDay, 1), 28)),
            "manualAssetsMinor": .int(max(0, CloudMigration.minorUnits(ledger.manualAssetsBalance, exponent: exponent) ?? 0)),
        ]
        let profileEdits = localProfile.filter { key, value in
            memory.localProfile[key] != nil && memory.localProfile[key] != value && cloud.profile[key] != value
        }
        if !profileEdits.isEmpty {
            changes.append(.profile(profileEdits))
            cloud.profile.merge(profileEdits) { $1 }
        }
        let cycleStartDay = cloud.profile["cycleStartDay"]?.number ?? profile.cycleStartDay
        let cycle = CloudBudget.Cycle(containing: CloudBudget.Day(now, in: timeZone), startDay: cycleStartDay)
        let paidNow = CloudValue.string(cycle.start.description)

        let before = LocalForm(profile: profile, ledger: ledger, cloud: cloud.records, timeZone: timeZone)

        // Deleted on this phone.
        var deletions: [(CloudKind, String)] = []
        for kind in CloudKind.allCases {
            for id in (memory.local[kind] ?? [:]).keys.sorted()
            where before.records[kind]?[id] == nil && before.unusable[kind]?.contains(id) != true {
                if let document = cloud.records[kind]?[id], !document.isDeleted, !document.isTooNew { deletions.append((kind, id)) }
            }
        }
        let known = memory.local.values.reduce(0) { $0 + $1.count }
        if largeDeletion == .ask, needsConfirmation(deleting: deletions.count, of: known) {
            return Outcome(ledger: ledger, cycleStartDay: profile.cycleStartDay, memory: memory, deletionsToConfirm: deletions.count)
        }
        if largeDeletion != .undo {
            for (kind, id) in deletions {
                changes.append(.delete(kind, id))
                cloud.records[kind]?[id]?.isDeleted = true
            }
        }

        // Added or edited on this phone. Cards go last, because their balance depends on the transactions.
        var sentFields: [CloudKind: [String: Set<String>]] = [:]
        var waiting: [CloudKind: Set<String>] = before.unusable
        for kind in CloudKind.allCases {
            for (id, fields) in (before.records[kind] ?? [:]).sorted(by: { $0.key < $1.key }) {
                let old = memory.local[kind]?[id]
                let document = cloud.records[kind]?[id]
                if document?.isTooNew == true {
                    waiting[kind, default: []].insert(id)
                    continue
                }

                func forCloud(_ values: [String: CloudValue]) -> [String: CloudValue] {
                    var result = values
                    if let paid = result.removeValue(forKey: LocalForm.paid) { result["lastPaidCycle"] = paid == .bool(true) ? paidNow : .null }
                    return result
                }
                /// A balance the user typed, or a new card's. Later-dated purchases are already in what this phone shows.
                func anchor() -> [String: CloudValue] {
                    guard kind == .cards, let card = ledger.cards.first(where: { CloudMigration.cloudID($0.id) == id }),
                          let shown = CloudMigration.minorUnits(card.currentBalance, exponent: exponent) else { return [:] }
                    let time = CloudValue.time(now)
                    let later = balance(id, isCredit: card.isCredit, anchor: 0, at: time.date ?? now, in: cloud.records)
                    return ["anchorBalanceMinor": .int(shown - later), "anchorAt": time]
                }

                switch (old, document) {
                case (nil, nil):
                    let values = forCloud(fields).merging(anchor()) { $1 }
                    changes.append(.create(kind, id, values))
                    cloud.records[kind, default: [:]][id] = CloudDocument(fields: values)
                    sentFields[kind, default: [:]][id] = Set(values.keys)
                case (nil, let document?) where document.isDeleted && memory.cloud[kind]?[id] != nil:
                    var values = forCloud(fields)
                    if values["lastPaidCycle"] != nil { values["lastPaidCycle"] = document.fields["lastPaidCycle"] ?? .null }
                    let edits = values.filter { document.fields[$0.key] != $0.value }
                    changes.append(.restore(kind, id, edits))
                    cloud.records[kind]?[id]?.isDeleted = false
                    cloud.records[kind]?[id]?.fields.merge(edits) { $1 }
                    sentFields[kind, default: [:]][id] = Set(values.keys)
                case (let old?, let document?) where !document.isDeleted:
                    var edits = forCloud(fields.filter { old[$0.key] != $0.value })
                    if let cardID = UUID(uuidString: id), editedBalances.contains(cardID) { edits.merge(anchor()) { $1 } }
                    sentFields[kind, default: [:]][id] = Set(edits.keys)
                    edits = edits.filter { document.fields[$0.key] != $0.value }
                    guard !edits.isEmpty else { break }
                    changes.append(.update(kind, id, edits))
                    cloud.records[kind]?[id]?.fields.merge(edits) { $1 }
                case (let old?, nil):
                    // The cloud's copy hasn't loaded, or it refused this record. Keep both as they are.
                    if old != fields { waiting[kind, default: []].insert(id) }
                default:
                    break // Already in the cloud, or deleted there. The cloud's version is used.
                }
            }
        }

        var after = ledger
        apply(cloud.records, to: &after, before: before, memory: memory, keeping: sentFields, skipping: waiting,
              context: Context(exponent: exponent, timeZone: timeZone, paidNow: paidNow))
        if let assets = cloud.profile["manualAssetsMinor"]?.number, localProfile["manualAssetsMinor"] != .int(assets) {
            after.manualAssetsBalance = amount(assets, exponent)
        }

        var updatedProfile = profile
        updatedProfile.cycleStartDay = cycleStartDay
        let form = LocalForm(profile: updatedProfile, ledger: after, cloud: cloud.records, timeZone: timeZone)
        var result = Memory(cloud: cloud.records)
        for kind in CloudKind.allCases {
            for (id, fields) in form.records[kind] ?? [:] where cloud.records[kind]?[id] != nil && waiting[kind]?.contains(id) != true {
                result.local[kind, default: [:]][id] = fields
            }
            // Not sent yet, so remember the old version and try again next time.
            for id in waiting[kind] ?? [] { result.local[kind, default: [:]][id] = memory.local[kind]?[id] }
            for (id, old) in memory.local[kind] ?? [:] where cloud.records[kind]?[id] == nil { result.local[kind, default: [:]][id] = old }
        }
        result.localProfile = [
            "cycleStartDay": .int(cycleStartDay),
            "manualAssetsMinor": .int(max(0, CloudMigration.minorUnits(after.manualAssetsBalance, exponent: exponent) ?? 0)),
        ]
        return Outcome(
            ledger: after, cycleStartDay: cycleStartDay, memory: result, changes: changes,
            notSent: waiting.values.reduce(0) { $0 + $1.count },
            transfers: (cloud.records[.transactions] ?? [:]).values.count { !$0.isDeleted && $0.fields["type"] == .string("transfer") }
        )
    }

    /// How many records already on this phone would change or be removed to match the cloud when sync is turned on.
    static func differences(_ plan: CloudMigration.Plan, _ records: Records) -> Int {
        // These depend on when they were written, not on what the user entered.
        let ignored: Set<String> = ["anchorAt", "anchorBalanceMinor", "occurredAt", "lastPaidCycle", "source", "importRef"]
        return plan.records.reduce(0) { total, entry in
            total + entry.value.count { record in
                guard let document = records[entry.key]?[record.id] else { return false }
                return document.isDeleted || record.fields.contains { !ignored.contains($0.key) && document.fields[$0.key] != $0.value }
            }
        }
    }
}

// MARK: - This phone's records in the cloud's format

private extension CloudSync {
    /// Paid status is kept as yes or no, so a new cycle doesn't look like an edit. Card balances are
    /// left out, because they're calculated.
    struct LocalForm {
        static let paid = "isPaid"
        var records: [CloudKind: [String: [String: CloudValue]]] = [:]
        /// Records the cloud wouldn't accept.
        var unusable: [CloudKind: Set<String>] = [:]

        init(profile: UserAccountProfile, ledger: AccountLedgerBundle, cloud: Records, timeZone: TimeZone) {
            let plan = CloudMigration.plan(
                profile: profile, ledger: ledger, language: .english, timeZone: timeZone,
                alsoKnown: Set((cloud[.categories] ?? [:]).keys).union((cloud[.cards] ?? [:]).keys), keepsFutureTimes: true
            )
            for (kind, list) in plan.records {
                for record in list {
                    var fields = record.fields
                    fields["anchorBalanceMinor"] = nil
                    fields["anchorAt"] = nil
                    if let cycle = fields.removeValue(forKey: "lastPaidCycle") { fields[Self.paid] = .bool(cycle != .null) }
                    records[kind, default: [:]][record.id] = fields
                }
            }
            for issue in plan.issues {
                let id = CloudMigration.cloudID(issue.id)
                if case .skipped = issue.problem, records[issue.kind]?[id] == nil { unusable[issue.kind, default: []].insert(id) }
            }
        }
    }

    struct Context {
        let exponent: Int
        let timeZone: TimeZone
        let paidNow: CloudValue
    }

    static func amount(_ minor: Int, _ exponent: Int) -> Double {
        NSDecimalNumber(decimal: Decimal(minor) / pow(Decimal(10), exponent)).doubleValue
    }

    static func balance(_ id: String, isCredit: Bool, anchor: Int, at time: Date, in records: Records) -> Int {
        let transactions = (records[.transactions] ?? [:]).compactMap { key, document -> CloudBudget.Transaction? in
            let fields = document.fields
            guard !document.isDeleted, let type = fields["type"]?.text.flatMap(CloudBudget.TransactionType.init),
                  let minor = fields["amountMinor"]?.number, let date = fields["occurredAt"]?.date,
                  let day = fields["localDate"]?.text.flatMap(CloudBudget.Day.init) else { return nil }
            return CloudBudget.Transaction(id: key, type: type, amountMinor: minor, localDate: day, occurredAt: date,
                                           cardId: fields["cardId"]?.text, toCardId: fields["toCardId"]?.text)
        }
        let card = CloudBudget.Card(id: id, isCredit: isCredit, anchorBalanceMinor: anchor, anchorAt: time, cashbackBps: 0)
        return CloudBudget.balance(of: card, transactions: transactions)
    }

    // MARK: Applying the cloud's records

    static func apply(
        _ records: Records, to ledger: inout AccountLedgerBundle, before: LocalForm, memory: Memory,
        keeping sent: [CloudKind: [String: Set<String>]], skipping waiting: [CloudKind: Set<String>], context: Context
    ) {
        /// Updates one list. Only fields that changed in the cloud are set, so details that exist only on this phone stay.
        func update<Item: Identifiable>(
            _ kind: CloudKind, _ list: inout [Item], isShown: ([String: CloudValue]) -> Bool = { _ in true },
            new: (UUID) -> Item, set: (inout Item, [String: CloudValue], Set<String>) -> Void
        ) where Item.ID == UUID {
            let documents = records[kind] ?? [:]
            list.removeAll { item in
                let id = CloudMigration.cloudID(item.id)
                guard let document = documents[id], !document.isTooNew else { return false }
                return document.isDeleted || !isShown(document.fields)
            }
            var present = Set<String>()
            for index in list.indices {
                let id = CloudMigration.cloudID(list[index].id)
                present.insert(id)
                guard let document = documents[id], waiting[kind]?.contains(id) != true else { continue }
                let reference = memory.cloud[kind]?[id]?.fields ?? before.records[kind]?[id] ?? [:]
                let keep = sent[kind]?[id] ?? []
                let changed = Set(document.fields.filter { reference[$0.key] != $0.value && !keep.contains($0.key) }.keys)
                set(&list[index], document.fields, changed)
            }
            for (id, document) in documents.sorted(by: { $0.key < $1.key })
            where !document.isDeleted && !document.isTooNew && !present.contains(id) && isShown(document.fields) {
                guard let uuid = UUID(uuidString: id) else { continue }
                var item = new(uuid)
                set(&item, document.fields, Set(document.fields.keys))
                list.append(item)
            }
        }

        func money(_ value: CloudValue?) -> Double { amount(value?.number ?? 0, context.exponent) }
        func percent(_ value: CloudValue?) -> Double { amount(value?.number ?? 0, 2) }

        update(.categories, &ledger.categories, new: { BudgetCategory(id: $0, name: "", budgetLimit: 0, colorHex: "7C3AED", iconName: "tag") }) { item, fields, changed in
            if changed.contains("name") { item.name = fields["name"]?.text ?? item.name }
            if changed.contains("limitMinor") { item.budgetLimit = money(fields["limitMinor"]) }
            if changed.contains("color") { item.colorHex = fields["color"]?.text ?? item.colorHex }
            if changed.contains("icon") { item.iconName = fields["icon"]?.text ?? item.iconName }
            if changed.contains("isEssential") { item.isEssential = fields["isEssential"] == .bool(true) }
        }

        update(.transactions, &ledger.transactions, isShown: { $0["type"] != .string("transfer") },
               new: { AppTransaction(id: $0, title: "", amount: 0, type: .expense, categoryId: uncategorized) }) { item, fields, changed in
            if changed.contains("title") { item.title = fields["title"]?.text ?? item.title }
            if changed.contains("amountMinor") { item.amount = money(fields["amountMinor"]) }
            if changed.contains("type") { item.type = fields["type"] == .string("income") ? .income : .expense }
            if changed.contains("localDate") || changed.contains("occurredAt") {
                item.date = date(fields, context.timeZone) ?? item.date
            }
            if changed.contains("categoryId") { item.categoryId = fields["categoryId"]?.text.flatMap(UUID.init) ?? uncategorized }
            if changed.contains("cardId") { item.cardId = fields["cardId"]?.text.flatMap(UUID.init) }
            if changed.contains("paymentMethod") { item.paymentMethod = paymentMethod(fields["paymentMethod"]?.text) }
            if changed.contains("source") { item.sourceChannel = source(fields["source"]?.text) }
            if changed.contains("notes") { item.notes = fields["notes"]?.text }
        }
        ledger.transactions.sort { $0.date > $1.date }

        update(.bills, &ledger.monthlyBills, new: { MonthlyBill(id: $0, name: "", amount: 0, dayOfMonth: 1) }) { item, fields, changed in
            if changed.contains("name") { item.name = fields["name"]?.text ?? item.name }
            if changed.contains("amountMinor") { item.amount = money(fields["amountMinor"]) }
            if changed.contains("reimbursementMinor") { item.reimbursement = money(fields["reimbursementMinor"]) }
            if changed.contains("dueDay") { item.dayOfMonth = fields["dueDay"]?.number ?? item.dayOfMonth }
            if changed.contains("group") { item.group = (fields["group"]?.text ?? "other").capitalized }
            item.isPaidThisMonth = fields["lastPaidCycle"] == context.paidNow
        }

        update(.incomeSources, &ledger.incomeSources, new: { IncomeSource(id: $0, name: "", amount: 0) }) { item, fields, changed in
            if changed.contains("name") { item.name = fields["name"]?.text ?? item.name }
            if changed.contains("amountMinor") { item.amount = money(fields["amountMinor"]) }
            if changed.contains("notes") { item.notes = fields["notes"]?.text }
        }

        update(.debts, &ledger.debts, new: { DebtItem(id: $0, name: "", monthlyPayment: 0) }) { item, fields, changed in
            if changed.contains("name") { item.name = fields["name"]?.text ?? item.name }
            if changed.contains("balanceMinor") { item.totalBalance = money(fields["balanceMinor"]) }
            if changed.contains("paymentMinor") { item.monthlyPayment = money(fields["paymentMinor"]) }
            if changed.contains("aprBps") { item.interestRateAPR = percent(fields["aprBps"]) }
            item.isPaidThisMonth = fields["lastPaidCycle"] == context.paidNow
        }

        update(.savingsGoals, &ledger.savingsGoals, new: { SavingsGoal(id: $0, name: "", targetAmount: 0) }) { item, fields, changed in
            if changed.contains("name") { item.name = fields["name"]?.text ?? item.name }
            if changed.contains("targetMinor") { item.targetAmount = money(fields["targetMinor"]) }
            if changed.contains("currentMinor") { item.currentAmount = money(fields["currentMinor"]) }
            if changed.contains("color") { item.colorHex = fields["color"]?.text ?? item.colorHex }
            if changed.contains("icon") { item.iconName = fields["icon"]?.text ?? item.iconName }
            if changed.contains("deadline") { item.deadline = fields["deadline"]?.text.flatMap(CloudBudget.Day.init)?.noon(in: context.timeZone) }
            if changed.contains("notes") { item.notes = fields["notes"]?.text }
        }

        update(.cards, &ledger.cards, new: { WalletCard(id: $0, nickname: "", issuer: "", isApplePayLinked: false) }) { item, fields, changed in
            if changed.contains("nickname") { item.nickname = fields["nickname"]?.text ?? item.nickname }
            if changed.contains("issuer") { item.issuer = fields["issuer"]?.text ?? item.issuer }
            if changed.contains("isCredit") { item.isCredit = fields["isCredit"] == .bool(true) }
            if changed.contains("network") { item.network = network(fields["network"]?.text, isCredit: item.isCredit) }
            if changed.contains("last4") { item.last4 = fields["last4"]?.text ?? "0000" }
            if changed.contains("limitMinor") { item.creditLimit = money(fields["limitMinor"]) }
            if changed.contains("aprBps") { item.apr = percent(fields["aprBps"]) }
            if changed.contains("cashbackBps") { item.cashbackPercent = percent(fields["cashbackBps"]) }
            if changed.contains("dueDay"), let day = fields["dueDay"]?.number { item.dueDayOfMonth = day }

            guard let anchor = fields["anchorBalanceMinor"]?.number, let time = fields["anchorAt"]?.date else { return }
            let now = balance(CloudMigration.cloudID(item.id), isCredit: item.isCredit, anchor: anchor, at: time, in: records)
            if CloudMigration.minorUnits(item.currentBalance, exponent: context.exponent) != now {
                item.currentBalance = amount(now, context.exponent)
            }
        }

        func day(_ value: CloudValue?) -> Date? { value?.text.flatMap(CloudBudget.Day.init)?.noon(in: context.timeZone) }
        func thousandths(_ value: CloudValue?) -> Double? { value?.number.map { Double($0) / 1000 } }

        update(.jobs, &ledger.growth.workLog.jobs, new: { WorkJob(id: $0, name: "") }) { item, fields, changed in
            if changed.contains("name") { item.name = fields["name"]?.text ?? item.name }
            if changed.contains("isSelfEmployed") { item.isSelfEmployed = fields["isSelfEmployed"] == .bool(true) }
            if changed.contains("hourlyRateMinor") { item.hourlyRate = money(fields["hourlyRateMinor"]) }
        }

        update(.payEntries, &ledger.growth.workLog.pay, new: { PayEntry(id: $0, jobID: uncategorized) }) { item, fields, changed in
            if changed.contains("jobId") { item.jobID = fields["jobId"]?.text.flatMap(UUID.init) ?? item.jobID }
            if changed.contains("localDate") { item.date = day(fields["localDate"]) ?? item.date }
            if changed.contains("minutes") { item.hours = Double(fields["minutes"]?.number ?? 0) / 60 }
            if changed.contains("earnedMinor") { item.earned = money(fields["earnedMinor"]) }
            if changed.contains("takenOffMinor") { item.takenOff = money(fields["takenOffMinor"]) }
            if changed.contains("metres") { item.kilometres = thousandths(fields["metres"]) ?? 0 }
            if changed.contains("notes") { item.note = fields["notes"]?.text ?? "" }
        }

        update(.taxCosts, &ledger.growth.workLog.costs, new: { TaxCost(id: $0, kind: .otherWork) }) { item, fields, changed in
            if changed.contains("kind") { item.kind = fields["kind"]?.text.flatMap(TaxCostKind.init) ?? item.kind }
            if changed.contains("localDate") { item.date = day(fields["localDate"]) ?? item.date }
            if changed.contains("amountMinor") { item.amount = money(fields["amountMinor"]) }
            if changed.contains("workBps") { item.workPercent = percent(fields["workBps"]) }
            if changed.contains("paidBackMinor") { item.paidBack = money(fields["paidBackMinor"]) }
            if changed.contains("isOfficial") { item.isOfficial = fields["isOfficial"] == .bool(true) }
            if changed.contains("notes") { item.note = fields["notes"]?.text ?? "" }
        }

        update(.freeTrials, &ledger.growth.freeTrials, new: { FreeTrial(id: $0, name: "", ends: Date()) }) { item, fields, changed in
            if changed.contains("name") { item.name = fields["name"]?.text ?? item.name }
            if changed.contains("endsOn") { item.ends = day(fields["endsOn"]) ?? item.ends }
            if changed.contains("priceMinor") { item.price = money(fields["priceMinor"]) }
        }

        update(.receipts, &ledger.growth.keptReceipts, new: { KeptReceipt(id: $0, store: "") }) { item, fields, changed in
            if changed.contains("store") { item.store = fields["store"]?.text ?? item.store }
            if changed.contains("item") { item.item = fields["item"]?.text ?? "" }
            if changed.contains("localDate") { item.date = day(fields["localDate"]) ?? item.date }
            if changed.contains("amountMinor") { item.amount = money(fields["amountMinor"]) }
            if changed.contains("returnBy") { item.returnBy = day(fields["returnBy"]) }
            if changed.contains("warrantyUntil") { item.warrantyUntil = day(fields["warrantyUntil"]) }
            if changed.contains("taxKind") { item.taxKind = fields["taxKind"]?.text.flatMap(TaxCostKind.init) }
        }

        update(.fillUps, &ledger.growth.carLog.fills, new: { FillUp(id: $0) }) { item, fields, changed in
            if changed.contains("localDate") { item.date = day(fields["localDate"]) ?? item.date }
            if changed.contains("millilitres") { item.litres = thousandths(fields["millilitres"]) ?? item.litres }
            if changed.contains("totalMinor") { item.total = money(fields["totalMinor"]) }
            if changed.contains("odometerMetres") { item.odometer = thousandths(fields["odometerMetres"]) ?? item.odometer }
            if changed.contains("isFull") { item.isFull = fields["isFull"] == .bool(true) }
            if changed.contains("missedOne") { item.missedOne = fields["missedOne"] == .bool(true) }
        }

        update(.carServices, &ledger.growth.carLog.services, new: { CarService(id: $0, name: "") }) { item, fields, changed in
            if changed.contains("name") { item.name = fields["name"]?.text ?? item.name }
            if changed.contains("lastDate") { item.lastDate = day(fields["lastDate"]) ?? item.lastDate }
            if changed.contains("lastOdometerMetres") { item.lastOdometer = thousandths(fields["lastOdometerMetres"]) }
            if changed.contains("everyMonths") { item.everyMonths = fields["everyMonths"]?.number }
            if changed.contains("everyMetres") { item.everyKilometres = thousandths(fields["everyMetres"]) }
            if changed.contains("costMinor") { item.cost = money(fields["costMinor"]) }
        }

        update(.hangouts, &ledger.growth.plannedHangouts, new: { Hangout(id: $0, title: "", date: Date()) }) { item, fields, changed in
            if changed.contains("title") { item.title = fields["title"]?.text ?? item.title }
            if changed.contains("emoji") { item.emoji = fields["emoji"]?.text ?? item.emoji }
            if changed.contains("localDate") || changed.contains("localTime") {
                item.date = time(fields["localDate"]?.text, fields["localTime"]?.text, context.timeZone) ?? item.date
            }
            if changed.contains("place") { item.place = fields["place"]?.text ?? "" }
            // The cloud only has the rounded spot, so the exact one here is kept until the place changes.
            if changed.contains("latE2") || changed.contains("lonE2") {
                item.latitude = fields["latE2"]?.number.map { Double($0) / 100 }
                item.longitude = fields["lonE2"]?.number.map { Double($0) / 100 }
            }
            if changed.contains("budgetMinor") { item.budget = money(fields["budgetMinor"]) }
            if changed.contains("notes") { item.notes = fields["notes"]?.text ?? "" }
        }
    }

    static func time(_ day: String?, _ clock: String?, _ timeZone: TimeZone) -> Date? {
        guard let day = day.flatMap(CloudBudget.Day.init), let parts = clock?.split(separator: ":").compactMap({ Int($0) }), parts.count == 2 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: parts[0], minute: parts[1]))
    }

    /// Matches no category, so the app shows the transaction without one.
    static let uncategorized = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    /// `localDate` decides the day. The time of day is only used if it falls on that day.
    static func date(_ fields: [String: CloudValue], _ timeZone: TimeZone) -> Date? {
        guard let day = fields["localDate"]?.text.flatMap(CloudBudget.Day.init) else { return fields["occurredAt"]?.date }
        if let time = fields["occurredAt"]?.date, CloudBudget.Day(time, in: timeZone) == day { return time }
        return day.noon(in: timeZone)
    }

    static func paymentMethod(_ name: String?) -> PaymentMethod {
        switch name {
        case "applePay": .applePay
        case "debit": .debit
        case "cash": .cash
        case "eTransfer": .eTransfer
        default: .card
        }
    }

    static func source(_ name: String?) -> TransactionSourceChannel {
        switch name {
        case "applePay": .applePay
        case "import": .statementImport
        default: .manual
        }
    }

    static func network(_ name: String?, isCredit: Bool) -> CardNetwork {
        switch name {
        case "visa": .visa
        case "mastercard": .mastercard
        case "amex": .amex
        case "interac": .interacDebit
        case "cash": .cash
        default: isCredit ? .visa : .interacDebit
        }
    }
}

nonisolated extension CloudValue {
    var text: String? { if case .string(let value) = self { value } else { nil } }
    var number: Int? { if case .int(let value) = self { value } else { nil } }
    var date: Date? { if case .timestamp(let value) = self { value } else { nil } }

    /// The server keeps less detail than `Date`, so times are rounded to a millisecond before they're compared.
    static func time(_ date: Date) -> CloudValue {
        .timestamp(Date(timeIntervalSince1970: (date.timeIntervalSince1970 * 1000).rounded() / 1000))
    }
}

nonisolated extension CloudBudget.Day {
    func noon(in timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }
}
