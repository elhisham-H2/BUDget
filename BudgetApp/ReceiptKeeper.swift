import PhotosUI
import SwiftUI
import UserNotifications
#if canImport(Vision)
import Vision
#endif

nonisolated struct ReceiptLineItem: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var amount: Double
    var categoryId: UUID? = nil
}

/// A receipt to keep for a return, a warranty or taxes. Its photo is a separate file on this device.
struct KeptReceipt: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var store: String
    var item = ""
    var date = Date()
    var amount: Double = 0
    var returnBy: Date?
    var warrantyUntil: Date?
    /// When set, the same receipt counts in Work & Taxes, under the same ID.
    var taxKind: TaxCostKind?
    var hasPhoto = false
    var lineItems: [ReceiptLineItem]? = nil
}

extension GrowthPlan {
    var keptReceipts: [KeptReceipt] {
        get { receipts ?? [] }
        set { receipts = newValue.isEmpty ? nil : newValue }
    }
}

/// Photos are locked by iOS while the phone is locked. They aren't in JSON backups or BUDget Cloud.
enum ReceiptPhotos {
    private static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Receipts", isDirectory: true)
    }

    private static func url(_ id: UUID) -> URL { folder.appendingPathComponent("\(id.uuidString).jpg") }
    static func load(_ id: UUID) -> Data? { try? Data(contentsOf: url(id)) }

    static func save(_ data: Data, for id: UUID) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(iOS) || os(visionOS)
        try data.write(to: url(id), options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url(id), options: .atomic)
        #endif
    }

    static func delete(_ receipts: [KeptReceipt]) {
        for receipt in receipts { try? FileManager.default.removeItem(at: url(receipt.id)) }
    }
}

enum ReceiptAlerts {
    private static let prefix = "h2_receipt_"

    struct Alert: Equatable { var id: String, name: String, text: String, date: Date }

    /// 48 hours & 3 days before a return window closes, & 2 weeks before a warranty ends, at 10 AM.
    static func alerts(for receipts: [KeptReceipt], now: Date, calendar: Calendar = .current) -> [Alert] {
        func at(_ date: Date?, daysBefore: Int) -> Date? {
            date.flatMap { calendar.date(byAdding: .day, value: -daysBefore, to: calendar.startOfDay(for: $0)) }
                .flatMap { calendar.date(bySettingHour: 10, minute: 0, second: 0, of: $0) }
        }
        var alerts: [Alert] = []
        for receipt in receipts {
            let name = receipt.item.isEmpty ? receipt.store : receipt.item
            if let date = at(receipt.returnBy, daysBefore: 3), date > now {
                alerts.append(Alert(id: "return_\(receipt.id.uuidString)", name: name, text: "3 days left to return it", date: date))
            }
            if let date = at(receipt.returnBy, daysBefore: 2), date > now {
                alerts.append(Alert(id: "final_return_\(receipt.id.uuidString)", name: name, text: "Last 48 hours to return it", date: date))
            }
            if let date = at(receipt.warrantyUntil, daysBefore: 14), date > now {
                alerts.append(Alert(id: "warranty_\(receipt.id.uuidString)", name: name, text: "The warranty ends in 2 weeks", date: date))
            }
        }
        return alerts.sorted { $0.date < $1.date }
    }

    nonisolated static func returnUrgencyBadge(for receipt: KeptReceipt, now: Date = Date(), calendar: Calendar = .current) -> (label: String, isUrgent: Bool)? {
        guard let returnBy = receipt.returnBy else { return nil }
        let startToday = calendar.startOfDay(for: now)
        let startReturn = calendar.startOfDay(for: returnBy)
        let daysLeft = calendar.dateComponents([.day], from: startToday, to: startReturn).day ?? 99
        guard daysLeft >= 0 else { return nil }
        if daysLeft == 0 { return ("Return Today", true) }
        if daysLeft <= 2 { return ("48h Return", true) }
        if daysLeft <= 7 { return ("\(daysLeft)d Return", false) }
        return nil
    }

    static func refresh(for store: AppDataStore, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard store.isSignedIn else { return }
        for alert in alerts(for: store.growth.keptReceipts, now: now).prefix(5) {
            let content = UNMutableNotificationContent()
            content.title = alert.name
            content.body = store.l(alert.text)
            content.sound = .default
            content.userInfo = ["deepLink": "budgetapp://tool/receipts"]
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: alert.date)
            try? await center.add(UNNotificationRequest(identifier: prefix + alert.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}

// MARK: - Vision OCR & Receipt Line-Item Parser

nonisolated enum ReceiptLineParser {
    struct ParsedReceipt: Equatable, Sendable {
        var storeGuess: String?
        var totalGuess: Double?
        var returnByGuess: Date?
        var items: [ReceiptLineItem]
    }

    static func parseLines(from rawText: String, referenceDate: Date = Date(), calendar: Calendar = .current) -> ParsedReceipt {
        let lines = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var storeGuess: String? = nil
        var totalGuess: Double? = nil
        var returnByGuess: Date? = nil
        var items: [ReceiptLineItem] = []

        let lineRegex = try? NSRegularExpression(pattern: #"^(.+?)\s+\$?\s*([0-9][0-9,]*\.[0-9]{2})\s*[A-Z]?$"#)
        let skipKeywords = ["SUBTOTAL", "SUB TOTAL", "TAX", "HST", "GST", "PST", "TOTAL", "CHANGE", "VISA", "MASTERCARD", "DEBIT", "AUTH", "BALANCE"]

        for (index, line) in lines.enumerated() {
            if storeGuess == nil && index < 3 && !line.contains("$") && line.count >= 3 {
                storeGuess = line.capitalized
            }
            let upper = line.uppercased()
            if upper.contains("RETURN BY") || upper.contains("EXCHANGE UNTIL") || upper.contains("30 DAY") || upper.contains("30-DAY") {
                if returnByGuess == nil {
                    returnByGuess = calendar.date(byAdding: .day, value: 30, to: referenceDate)
                }
            } else if upper.contains("14 DAY") || upper.contains("14-DAY") {
                if returnByGuess == nil {
                    returnByGuess = calendar.date(byAdding: .day, value: 14, to: referenceDate)
                }
            }

            let nsRange = NSRange(line.startIndex..., in: line)
            guard let match = lineRegex?.firstMatch(in: line, range: nsRange),
                  let nameRange = Range(match.range(at: 1), in: line),
                  let priceRange = Range(match.range(at: 2), in: line) else {
                continue
            }

            let itemName = String(line[nameRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let numStr = String(line[priceRange]).replacingOccurrences(of: ",", with: "")
            guard let value = Double(numStr), value > 0 else { continue }

            let nameUpper = itemName.uppercased()
            if nameUpper.contains("TOTAL") && !nameUpper.contains("SUB") {
                totalGuess = value
                continue
            }
            if skipKeywords.contains(where: { nameUpper == $0 || nameUpper.hasPrefix($0 + " ") }) {
                continue
            }
            items.append(ReceiptLineItem(name: itemName.capitalized, amount: value))
        }

        if totalGuess == nil && !items.isEmpty {
            totalGuess = items.reduce(0) { $0 + $1.amount }
        }

        return ParsedReceipt(storeGuess: storeGuess, totalGuess: totalGuess, returnByGuess: returnByGuess, items: items)
    }

    static func recognizeText(from imageData: Data) async -> String? {
        #if canImport(Vision)
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                let handler = VNImageRequestHandler(data: imageData, options: [:])
                do {
                    try handler.perform([request])
                    let observations = request.results ?? []
                    let text = observations
                        .compactMap { $0.topCandidates(1).first?.string }
                        .joined(separator: "\n")
                    continuation.resume(returning: text.isEmpty ? nil : text)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
        #else
        return nil
        #endif
    }
}

struct ReceiptKeeperView: View {
    private enum Filter: String, CaseIterable { case all = "All", returns = "Returns", warranty = "Warranty", taxes = "Taxes" }

    @EnvironmentObject private var store: AppDataStore
    @State private var filter = Filter.all
    @State private var search = ""
    @State private var editing: KeptReceipt?

    private var shown: [KeptReceipt] {
        let today = Calendar.current.startOfDay(for: Date())
        return store.growth.keptReceipts.filter { receipt in
            let matches = search.isEmpty || receipt.store.localizedCaseInsensitiveContains(search) || receipt.item.localizedCaseInsensitiveContains(search)
            guard matches else { return false }
            switch filter {
            case .all: return true
            case .returns: return receipt.returnBy.map { $0 >= today } ?? false
            case .warranty: return receipt.warrantyUntil.map { $0 >= today } ?? false
            case .taxes: return receipt.taxKind != nil
            }
        }
        .sorted { $0.date > $1.date }
    }

    var body: some View {
        ToolPage(title: "Receipts") {
            Picker(store.l("Show"), selection: $filter) { ForEach(Filter.allCases, id: \.self) { Text(store.l($0.rawValue)).tag($0) } }
                .pickerStyle(.segmented)
                .padding(.horizontal)
            HalalCard {
                CardHeader("Receipts", systemImage: "doc.text.image.fill") { editing = KeptReceipt(store: "") }
                if store.growth.keptReceipts.count > 5 { TextField(store.l("Search"), text: $search).textFieldStyle(.roundedBorder) }
                if store.growth.keptReceipts.isEmpty {
                    Text(store.l("Keep receipts for things you might return, warranties and taxes. BUDget reminds you before time runs out.")).font(.subheadline).foregroundStyle(.secondary)
                } else if shown.isEmpty {
                    Text(store.l("Nothing here.")).font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(shown) { receipt in
                    Button { editing = receipt } label: { row(receipt) }.buttonStyle(.plain)
                }
            }
            Text(store.l("Photos stay on this iPhone and aren't in BUDget's backup file, so keep the originals of important ones.")).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 24)
        }
        .sheet(item: $editing) { ReceiptEditor(receipt: $0).h2Sheet(store) }
    }

    private func row(_ receipt: KeptReceipt) -> some View {
        HStack(spacing: 12) {
            Image(systemName: receipt.hasPhoto ? "photo.fill" : "doc.text.fill").frame(width: 26).foregroundStyle(store.activeAccent.inkHighlight)
            VStack(alignment: .leading, spacing: 2) {
                Text(receipt.item.isEmpty ? receipt.store : "\(receipt.item) • \(receipt.store)").font(.subheadline.bold()).lineLimit(1)
                Text(status(receipt)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let badge = ReceiptAlerts.returnUrgencyBadge(for: receipt) {
                Text(store.l(badge.label))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background((badge.isUrgent ? Color.red : Color.orange).opacity(0.2))
                    .foregroundStyle(badge.isUrgent ? .red : .orange)
                    .clipShape(Capsule())
            }
            Text(store.money(receipt.amount)).font(.subheadline.bold())
        }
        .contentShape(Rectangle())
    }

    private func status(_ receipt: KeptReceipt) -> String {
        func day(_ date: Date) -> String { date.formatted(.dateTime.day().month(.abbreviated).year().locale(store.activeAppLocale)) }
        let today = Calendar.current.startOfDay(for: Date())
        if let date = receipt.returnBy, date >= today { return "\(store.l("Return by")) \(day(date))" }
        if let date = receipt.warrantyUntil, date >= today { return "\(store.l("Warranty until")) \(day(date))" }
        return day(receipt.date)
    }
}

struct ReceiptEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var receipt: KeptReceipt
    @State private var amount = ""
    @State private var photo: Data?
    @State private var pick: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var isPhotoChanged = false
    @State private var addsToBudget = false
    @State private var error: String?
    @State private var isScanningOCR = false
    @State private var newItemName = ""
    @State private var newItemAmount = ""
    @State private var selectedFriendIds: Set<UUID> = []
    @State private var splitFeedback: String? = nil

    private var exists: Bool { store.growth.keptReceipts.contains { $0.id == receipt.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    let choose = store.l("Choose a photo")
                    if let image = Image(vaultData: photo) {
                        image.resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 260).clipShape(RoundedRectangle(cornerRadius: 10))
                            .accessibilityLabel(store.l("Receipt photo"))
                    }
                    #if os(iOS)
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { showingCamera = true } label: { Label(store.l("Take a photo"), systemImage: "camera.fill") }
                    }
                    #endif
                    PhotosPicker(selection: $pick, matching: .images) { Label(choose, systemImage: "photo.on.rectangle") }
                    if photo != nil { Button(store.l("Remove photo"), role: .destructive) { photo = nil; isPhotoChanged = true } }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                Section {
                    TextField(store.l("Store or charity"), text: $receipt.store)
                    TextField(store.l("What it was (optional)"), text: $receipt.item)
                    AmountRow("Amount", text: $amount)
                    DatePicker(store.l("Date"), selection: $receipt.date, in: ...Date(), displayedComponents: .date)
                }
                .listRowBackground(H2Theme.obsidianSurface)
                Section {
                    dateRow("I might return it", "Return by", $receipt.returnBy, days: 30)
                    dateRow("It has a warranty", "Warranty until", $receipt.warrantyUntil, days: 365)
                    Picker(store.l("For taxes"), selection: $receipt.taxKind) {
                        Text(store.l("No")).tag(TaxCostKind?.none)
                        ForEach(TaxCostKind.allCases) { Text(store.l($0.title)).tag(TaxCostKind?.some($0)) }
                    }
                } footer: {
                    if let kind = receipt.taxKind { Text(store.l(kind.tip)) }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(header: Text(store.l("Line-Item Splitter"))) {
                    if let photo {
                        Button {
                            Task {
                                isScanningOCR = true
                                if let text = await ReceiptLineParser.recognizeText(from: photo) {
                                    let parsed = ReceiptLineParser.parseLines(from: text, referenceDate: receipt.date)
                                    if receipt.store.isEmpty, let guess = parsed.storeGuess { receipt.store = guess }
                                    if amount.isEmpty, let tot = parsed.totalGuess { amount = tot.plainNumber }
                                    if receipt.returnBy == nil, let ret = parsed.returnByGuess { receipt.returnBy = ret }
                                    if !parsed.items.isEmpty { receipt.lineItems = parsed.items }
                                }
                                isScanningOCR = false
                            }
                        } label: {
                            HStack {
                                Label(store.l("Scan Line Items from Photo"), systemImage: "text.viewfinder")
                                if isScanningOCR { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(isScanningOCR)
                    }

                    let lines = receipt.lineItems ?? []
                    ForEach(lines) { line in
                        HStack(spacing: 8) {
                            Text(line.name)
                                .font(.subheadline)
                            Spacer()
                            Picker("", selection: Binding(
                                get: { line.categoryId },
                                set: { newCat in
                                    var updated = receipt.lineItems ?? []
                                    if let idx = updated.firstIndex(where: { $0.id == line.id }) {
                                        updated[idx].categoryId = newCat
                                        receipt.lineItems = updated
                                    }
                                }
                            )) {
                                Text(store.l("Auto")).tag(UUID?.none)
                                ForEach(store.categories) { cat in
                                    Text(cat.name).tag(UUID?.some(cat.id))
                                }
                            }
                            .labelsHidden()
                            Text(store.money(line.amount))
                                .font(.subheadline.bold())
                                .monospacedDigit()
                        }
                    }
                    .onDelete { offsets in
                        var updated = receipt.lineItems ?? []
                        updated.remove(atOffsets: offsets)
                        receipt.lineItems = updated.isEmpty ? nil : updated
                    }

                    HStack(spacing: 8) {
                        TextField(store.l("Add item"), text: $newItemName)
                        TextField("0.00", text: $newItemAmount)
                            .h2DecimalKeyboard()
                            .frame(width: 72)
                        Button {
                            let clean = newItemName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty, let val = HalalMath.amount(newItemAmount), val > 0 else { return }
                            var updated = receipt.lineItems ?? []
                            updated.append(ReceiptLineItem(name: clean, amount: val, categoryId: store.suggestedCategory(forTitle: clean)?.id))
                            receipt.lineItems = updated
                            if amount.isEmpty {
                                amount = updated.reduce(0) { $0 + $1.amount }.plainNumber
                            }
                            newItemName = ""
                            newItemAmount = ""
                        } label: {
                            Image(systemName: "plus.circle.fill")
                        }
                        .buttonStyle(.borderless)
                    }

                    if !(receipt.lineItems ?? []).isEmpty {
                        Button {
                            let items = receipt.lineItems ?? []
                            let grouped = Dictionary(grouping: items, by: { $0.categoryId ?? store.suggestedCategory(forTitle: $0.name)?.id ?? store.categories.first?.id ?? UUID() })
                            for (catId, groupItems) in grouped {
                                let sum = groupItems.reduce(0) { $0 + $1.amount }
                                guard sum > 0 else { continue }
                                let txTitle = "\(receipt.store.isEmpty ? "Receipt" : receipt.store): \(groupItems.map(\.name).joined(separator: ", "))"
                                let tx = AppTransaction(
                                    title: String(txTitle.prefix(80)),
                                    amount: sum,
                                    type: .expense,
                                    categoryId: catId,
                                    date: receipt.date,
                                    notes: "Split from receipt line items",
                                    paymentMethod: .card
                                )
                                store.addTransaction(tx)
                            }
                            splitFeedback = store.l("Logged category split to your ledger.")
                            H2Haptic.success()
                        } label: {
                            Label(store.l("Log Split by Category"), systemImage: "rectangle.split.2x1.fill")
                        }
                    }

                    if !store.friends.isEmpty {
                        ForEach(store.friends) { friend in
                            Toggle(friend.name, isOn: Binding(
                                get: { selectedFriendIds.contains(friend.id) },
                                set: { on in
                                    if on { selectedFriendIds.insert(friend.id) } else { selectedFriendIds.remove(friend.id) }
                                }
                            ))
                        }
                        if !selectedFriendIds.isEmpty {
                            Button {
                                let total = max(0, HalalMath.amount(amount) ?? (receipt.lineItems ?? []).reduce(0) { $0 + $1.amount })
                                guard total > 0 else { return }
                                _ = store.createFriendSplit(
                                    title: receipt.store.isEmpty ? "Receipt Split" : receipt.store,
                                    subtotal: total,
                                    taxPercent: 0,
                                    tipPercent: 0,
                                    friendIds: Array(selectedFriendIds),
                                    categoryId: store.suggestedCategory(forTitle: receipt.store)?.id
                                )
                                splitFeedback = store.l("Friend split created and logged.")
                                H2Haptic.success()
                            } label: {
                                Label(store.l("Split Receipt with Selected Friends"), systemImage: "person.2.fill")
                            }
                        }
                    }

                    if let splitFeedback {
                        Text(splitFeedback)
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if exists {
                    Button(store.l("Delete"), role: .destructive) { delete() }.listRowBackground(H2Theme.obsidianSurface)
                } else {
                    Toggle(store.l("Also add it to my budget"), isOn: $addsToBudget).listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Receipt", canSave: !receipt.store.trimmingCharacters(in: .whitespaces).isEmpty) { save() }
        }
        .onAppear {
            guard exists else { return }
            if receipt.amount > 0 { amount = receipt.amount.plainNumber }
            if receipt.hasPhoto { photo = ReceiptPhotos.load(receipt.id) }
        }
        .onChange(of: pick) { _, item in
            Task { if let data = try? await item?.loadTransferable(type: Data.self) { use(data) } }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showingCamera) { CameraCaptureView(onCapture: use).ignoresSafeArea() }
        #endif
        .alert(store.l("The photo couldn't be saved"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button(store.l("OK"), role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    @ViewBuilder private func dateRow(_ title: String, _ label: String, _ date: Binding<Date?>, days: Int) -> some View {
        Toggle(store.l(title), isOn: Binding(
            get: { date.wrappedValue != nil },
            set: { date.wrappedValue = $0 ? Calendar.current.date(byAdding: .day, value: days, to: receipt.date) : nil }
        ))
        if let value = date.wrappedValue {
            DatePicker(store.l(label), selection: Binding(get: { value }, set: { date.wrappedValue = $0 }), displayedComponents: .date)
        }
    }

    private func use(_ data: Data) {
        photo = VaultBarcodeService.compressedPhoto(data) ?? data
        isPhotoChanged = true
    }

    private func save() {
        let isNew = !exists
        receipt.store = receipt.store.trimmingCharacters(in: .whitespaces)
        receipt.item = receipt.item.trimmingCharacters(in: .whitespaces)
        receipt.amount = max(0, HalalMath.amount(amount) ?? 0)
        if isPhotoChanged {
            if let photo {
                do { try ReceiptPhotos.save(photo, for: receipt.id) } catch { self.error = error.localizedDescription; return }
            } else {
                ReceiptPhotos.delete([receipt])
            }
            receipt.hasPhoto = photo != nil
        }
        var plan = store.growth
        plan.keep(receipt)
        store.growth = plan
        if isNew, addsToBudget { store.logFromWork(title: receipt.store, amount: receipt.amount, type: .expense, date: receipt.date) }
        alertAgain()
        dismiss()
    }

    private func delete() {
        ReceiptPhotos.delete([receipt])
        var plan = store.growth
        plan.keptReceipts.removeAll { $0.id == receipt.id }
        plan.workLog.costs.removeAll { $0.id == receipt.id }
        store.growth = plan
        alertAgain()
        dismiss()
    }

    private func alertAgain() {
        Task {
            if receipt.returnBy != nil || receipt.warrantyUntil != nil { _ = await NotificationAndSecurityService.requestNotificationPermission() }
            await ReceiptAlerts.refresh(for: store)
        }
    }
}

extension GrowthPlan {
    /// Saves a receipt & keeps its line in Work & Taxes matching.
    mutating func keep(_ receipt: KeptReceipt) {
        var kept = keptReceipts
        if let index = kept.firstIndex(where: { $0.id == receipt.id }) { kept[index] = receipt } else { kept.append(receipt) }
        keptReceipts = kept
        var log = workLog
        let old = log.costs.first { $0.id == receipt.id }
        log.costs.removeAll { $0.id == receipt.id }
        if let kind = receipt.taxKind, receipt.amount > 0 {
            var cost = old ?? TaxCost(kind: kind, workPercent: kind == .phone ? 50 : 100)
            (cost.id, cost.kind, cost.date, cost.amount) = (receipt.id, kind, receipt.date, receipt.amount)
            cost.note = [receipt.store, receipt.item].filter { !$0.isEmpty }.joined(separator: ", ")
            if kind == .donation, old == nil { cost.isOfficial = true }
            log.costs.append(cost)
        }
        workLog = log
    }
}

// MARK: - Giving

/// Donations & zakat paid, next to the zakat estimate.
struct GivingCard: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var editing: TaxCost?

    var body: some View {
        let year = Calendar.current.component(.year, from: Date())
        let gifts = store.growth.workLog.costs.filter { $0.kind == .donation && Calendar.current.component(.year, from: $0.date) == year }.sorted { $0.date > $1.date }
        HalalCard {
            CardHeader("Donations & zakat paid", systemImage: "hands.sparkles.fill") { editing = TaxCost(kind: .donation) }
            HStack {
                LabeledAmount("Given this year", gifts.reduce(0) { $0 + $1.amount })
                LabeledAmount("Of that, zakat", gifts.filter { $0.isZakat == true }.reduce(0) { $0 + $1.amount })
            }
            LabeledContent(store.l("With an official tax receipt"), value: store.money(gifts.filter { $0.isOfficial == true }.reduce(0) { $0 + $1.amount })).font(.subheadline)
            ForEach(gifts.prefix(10)) { gift in
                Button { editing = gift } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(gift.note.isEmpty ? store.l(gift.isZakat == true ? "Zakat" : "Donation") : gift.note).font(.subheadline.bold())
                            Text(gift.date.formatted(.dateTime.day().month(.abbreviated).locale(store.activeAppLocale))).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(store.money(gift.amount)).font(.subheadline.bold())
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Text(store.l("Zakat can count at tax time too, if a registered charity gave you an official receipt. To keep a photo of it, use Receipts in Tools."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .sheet(item: $editing) { CostEditor(cost: $0).h2Sheet(store) }
    }
}
