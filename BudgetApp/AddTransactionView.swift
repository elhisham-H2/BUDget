import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct AddTransactionView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @Binding var selectedTab: Int

    var transactionToEdit: AppTransaction? = nil
    var isPresentedAsSheet: Bool = false
    /// What a new entry starts as. Ignored when editing.
    var initialType: TransactionType = .expense
    /// Pre-selected spot when logging directly from the interactive Map / Places screen.
    var initialPlace: PlaceSelection? = nil

    @State private var smartPromptText = ""
    @State private var isParsingSmartInput = false
    @State private var selectedReceiptItem: PhotosPickerItem? = nil
    @State private var isPickingReceiptPhoto = false
    @State private var isPickingReceiptFile = false
    @State private var isScanningReceipt = false
    @State private var scannerMessage: String? = nil

    @State private var title = ""
    @State private var amountString = ""
    @State private var selectedType: TransactionType = .expense
    @State private var selectedCategoryId: UUID? = nil
    @State private var selectedPaymentMethod: PaymentMethod = .applePay
    @State private var selectedCardId: UUID? = nil
    @State private var date = Date()
    @State private var place = PlaceSelection()
    @State private var splitWithHousehold = false
    @State private var splitWayCount = 2
    @State private var notes = ""
    @State private var isRecurring = false
    @State private var showingAlert = false
    @State private var isLeaving = false
    @State private var isScanningPaper = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var alertMessage = ""
    @State private var showingAddCategorySheet = false

    /// Names used before, latest first. General ones only until there's some history.
    private var titleSuggestions: [String] {
        var seen = Set<String>()
        let used = store.transactions
            .filter { $0.type == selectedType }
            .sorted { $0.date > $1.date }
            .map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
            .prefix(7)
        guard used.isEmpty else { return Array(used) }
        return selectedType == .expense ? ["Groceries", "Gas", "Takeout", "Transit"] : ["Paycheck", "Freelance", "Bonus", "Gift"]
    }

    private let amountPresets = [5, 10, 25, 50, 100]

    /// Something typed that isn't saved yet.
    private var hasUnsaved: Bool {
        guard let old = transactionToEdit else { return !title.trimmingCharacters(in: .whitespaces).isEmpty || !amountString.isEmpty || !smartPromptText.isEmpty }
        return title != old.title || amountString != String(format: "%.2f", old.amount) || selectedType != old.type || notes != (old.notes ?? "") || selectedCategoryId != old.categoryId || selectedCardId != old.cardId || date != old.date
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        // MARK: - AI Smart Entry & Receipt Scan Bar
                        if transactionToEdit == nil {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 6) {
                                    Image(systemName: "sparkles")
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                    Text(store.l("Quick type or scan a receipt"))
                                        .h2Heading()
                                    Spacer()
                                    VoiceMicButton(destination: .transaction) { spoken in
                                        smartPromptText = spoken
                                        Task { await runSmartParse() }
                                    }
                                    Menu {
                                        #if os(iOS)
                                        if PaperScanner.isAvailable {
                                            Button {
                                                isScanningPaper = true
                                            } label: {
                                                Label(store.l("Take Photo (Camera)"), systemImage: "camera.fill")
                                            }
                                        }
                                        #endif
                                        Button {
                                            isPickingReceiptPhoto = true
                                        } label: {
                                            Label(store.l("Choose from Photos"), systemImage: "photo.on.rectangle")
                                        }
                                        Button {
                                            isPickingReceiptFile = true
                                        } label: {
                                            Label(store.l("Choose File (Image or PDF)"), systemImage: "doc.fill")
                                        }
                                    } label: {
                                        Label(store.l(isScanningReceipt ? "Scanning…" : "Scan Receipt"), systemImage: "doc.viewfinder")
                                            .font(.system(size: 13, weight: .bold, design: .rounded))
                                    }
                                    .buttonStyle(.glassProminent)
                                    .tint(store.activeAccent.primary)
                                    .disabled(isScanningReceipt)
                                }

                                HStack(spacing: 8) {
                                    TextField("e.g. \"Groceries 42.50 at Walmart\"", text: $smartPromptText)
                                        .font(.system(.subheadline, design: .rounded))
                                        .foregroundStyle(H2Theme.primaryText)
                                        .padding(10)
                                        .background(H2Theme.obsidianElevated)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                                    Button {
                                        Task { await runSmartParse() }
                                    } label: {
                                        if isParsingSmartInput {
                                            ProgressView()
                                        } else {
                                            Text("Auto-Fill")
                                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                        }
                                    }
                                    .buttonStyle(.glassProminent)
                                    .tint(store.activeAccent.primary)
                                    .disabled(smartPromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isParsingSmartInput)
                                }

                                if let scannerMessage {
                                    Text(scannerMessage)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(14)
                            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                            .padding(.horizontal)
                        }

                        // MARK: - Type Selector Toggle
                        HStack(spacing: 0) {
                            ForEach(TransactionType.allCases) { type in
                                Button {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                        selectedType = type
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: type == .expense ? "arrow.up.right.circle.fill" : "arrow.down.left.circle.fill")
                                        Text(H2L10n.t(type.rawValue))
                                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .foregroundStyle(selectedType == type ? .white : .secondary)
                                    .background(
                                        selectedType == type
                                            ? (type == .expense ? store.activeAccent.primary : Color.green)
                                            : Color.clear
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(4)
                        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                        .padding(.horizontal)

                        // MARK: - Hero Amount Display & Quick Presets
                        VStack(spacing: 12) {
                            Text("ENTER AMOUNT")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .kerning(1.2)

                            HStack(alignment: .center, spacing: 4) {
                                Text(store.activeProfile?.currency.symbolPrefix ?? "$")
                                    .font(.system(size: 30, weight: .bold, design: .rounded))
                                    .foregroundStyle(store.activeAccent.inkHighlight)

                                TextField("0.00", text: $amountString)
                                    .h2DecimalKeyboard()
                                    .font(.system(size: 46, weight: .heavy, design: .rounded))
                                    .foregroundStyle(H2Theme.primaryText)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .frame(maxWidth: .infinity, alignment: .center)

                            HStack(spacing: 8) {
                                ForEach(amountPresets, id: \.self) { preset in
                                    Button {
                                        H2Haptic.light(0.6)
                                        let currentVal = Double(amountString) ?? 0
                                        let newVal = currentVal + Double(preset)
                                        amountString = String(format: "%.2f", newVal)
                                    } label: {
                                        Text("+\(preset)")
                                            .font(.system(size: 13, weight: .bold, design: .rounded))
                                            .foregroundStyle(selectedType == .expense ? store.activeAccent.inkHighlight : .green)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(H2Theme.obsidianElevated)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.h2Press)
                                }

                                if !amountString.isEmpty {
                                    Button {
                                        H2Haptic.soft(0.65)
                                        amountString = ""
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 16))
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            if let currentVal = Double(amountString), currentVal > 0 {
                                HStack(spacing: 8) {
                                    Text("Quick Divide:")
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                    ForEach([2, 3, 4], id: \.self) { divisor in
                                        Button("÷\(divisor)") {
                                            H2Haptic.rigid(0.7)
                                            amountString = String(format: "%.2f", currentVal / Double(divisor))
                                            if notes.isEmpty {
                                                notes = "Split \(divisor) ways"
                                            }
                                        }
                                        .font(.caption.bold())
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Color.orange.opacity(0.18))
                                        .foregroundStyle(H2Theme.notice)
                                        .clipShape(Capsule())
                                        .buttonStyle(.h2Press)
                                    }
                                }
                            }
                        }
                        .padding(20)
                        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
                        .padding(.horizontal)

                        // MARK: - Merchant / Title & Suggestions
                        VStack(alignment: .leading, spacing: 10) {
                            Text(selectedType == .expense ? "Merchant or Description" : "Income Source")
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                .foregroundStyle(H2Theme.primaryText)
                                .padding(.horizontal)

                            HStack {
                                Image(systemName: "pencil.line")
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                TextField(selectedType == .expense ? "e.g. Trader Joe's, Rideshare, Streaming" : "e.g. Salary, Client Payout", text: $title)
                                    .font(.system(.body, design: .rounded))
                                    .foregroundStyle(H2Theme.primaryText)
                            }
                            .padding()
                            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                            .padding(.horizontal)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(titleSuggestions, id: \.self) { item in
                                        Button {
                                            title = item
                                            if let suggested = store.suggestedCategory(forTitle: item) {
                                                selectedCategoryId = suggested.id
                                            }
                                        } label: {
                                            Text(item)
                                                .font(.system(size: 14, weight: .medium, design: .rounded))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 6)
                                                .background(title == item ? store.activeAccent.primary.opacity(0.3) : H2Theme.obsidianElevated)
                                                .foregroundStyle(title == item ? store.activeAccent.inkHighlight : H2Theme.primaryText)
                                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }

                        // MARK: - Category Grid Selector
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Category")
                                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                    .foregroundStyle(H2Theme.primaryText)
                                Spacer()
                                Button {
                                    showingAddCategorySheet = true
                                } label: {
                                    Label("New", systemImage: "plus")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 12) {
                                    ForEach(store.categories) { cat in
                                        let isSelected = selectedCategoryId == cat.id
                                        Button {
                                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                                selectedCategoryId = cat.id
                                            }
                                        } label: {
                                            VStack(spacing: 8) {
                                                ZStack {
                                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                        .fill(isSelected ? cat.color : cat.color.opacity(0.18))
                                                        .frame(width: 48, height: 48)

                                                    Image(systemName: cat.iconName)
                                                        .font(.system(size: 20))
                                                        .foregroundStyle(isSelected ? .white : cat.color)
                                                }

                                                Text(cat.name)
                                                    .font(.system(size: 13, weight: isSelected ? .bold : .medium, design: .rounded))
                                                    .foregroundStyle(isSelected ? H2Theme.primaryText : .secondary)
                                                    .lineLimit(1)
                                                    .frame(maxWidth: 80)
                                            }
                                            .padding(.vertical, 8)
                                            .padding(.horizontal, 8)
                                            .background(isSelected ? H2Theme.obsidianSurface : Color.clear)
                                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                    .stroke(isSelected ? cat.color : Color.clear, lineWidth: 2)
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }

                        // MARK: - Payment Method & Wallet Card Selector
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Payment Method & Wallet Card")
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                .foregroundStyle(H2Theme.primaryText)
                                .padding(.horizontal)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(PaymentMethod.allCases) { method in
                                        let selected = selectedPaymentMethod == method
                                        Button {
                                            selectedPaymentMethod = method
                                        } label: {
                                            Label(H2L10n.t(method.rawValue), systemImage: method.iconName)
                                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
                                                .background(selected ? store.activeAccent.primary : H2Theme.obsidianSurface)
                                                .foregroundStyle(selected ? .white : H2Theme.primaryText)
                                                .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal)
                            }

                            if !store.cards.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        Button {
                                            selectedCardId = nil
                                        } label: {
                                            Text("No Card Linked")
                                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(selectedCardId == nil ? store.activeAccent.inkHighlight.opacity(0.28) : H2Theme.obsidianElevated)
                                                .foregroundStyle(selectedCardId == nil ? store.activeAccent.inkHighlight : .secondary)
                                                .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)

                                        ForEach(store.cards) { card in
                                            let isSelected = selectedCardId == card.id
                                            Button {
                                                selectedCardId = card.id
                                                if card.isApplePayLinked {
                                                    selectedPaymentMethod = .applePay
                                                } else if card.isCredit {
                                                    selectedPaymentMethod = .card
                                                } else {
                                                    selectedPaymentMethod = .debit
                                                }
                                            } label: {
                                                Label("\(card.nickname) ••\(card.last4)", systemImage: card.network.iconName)
                                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 6)
                                                    .background(isSelected ? store.activeAccent.primary : H2Theme.obsidianElevated)
                                                    .foregroundStyle(isSelected ? .white : H2Theme.primaryText)
                                                    .clipShape(Capsule())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal)
                                }
                            }
                        }

                        // MARK: - Date, GPS Location, Recurring, Family Split & Notes
                        VStack(spacing: 14) {
                            DatePicker(selection: $date, displayedComponents: [.date]) {
                                Label("Date", systemImage: "calendar")
                                    .font(.system(.body, design: .rounded))
                                    .foregroundStyle(H2Theme.primaryText)
                            }
                            .padding(.horizontal)

                            Divider().overlay(H2Theme.subtleStroke).padding(.horizontal)

                            Toggle(isOn: $isRecurring) {
                                Label("Monthly Recurring / Bill", systemImage: "repeat")
                                    .font(.system(.body, design: .rounded))
                                    .foregroundStyle(H2Theme.primaryText)
                            }
                            .tint(store.activeAccent.primary)
                            .padding(.horizontal)

                            if transactionToEdit == nil && selectedType == .expense {
                                Divider().overlay(H2Theme.subtleStroke).padding(.horizontal)

                                Toggle(isOn: $splitWithHousehold) {
                                    Label("Track as Shared / Split Bill", systemImage: "person.2.fill")
                                        .font(.system(.body, design: .rounded))
                                        .foregroundStyle(H2Theme.primaryText)
                                }
                                .tint(.pink)
                                .padding(.horizontal)

                                if splitWithHousehold {
                                    Stepper("Split Between \(splitWayCount) People", value: $splitWayCount, in: 2...8)
                                        .font(.caption.bold())
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                        .padding(.horizontal)
                                }
                            }

                            Divider().overlay(H2Theme.subtleStroke).padding(.horizontal)

                            PlacePickerField(place: $place)
                                .padding(.horizontal)

                            Divider().overlay(H2Theme.subtleStroke).padding(.horizontal)

                            HStack {
                                Image(systemName: "note.text")
                                    .foregroundStyle(.secondary)
                                TextField("Notes (optional)", text: $notes)
                                    .font(.system(.body, design: .rounded))
                                    .foregroundStyle(H2Theme.primaryText)
                            }
                            .padding(.horizontal)
                        }
                        .padding(.vertical, 14)
                        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
                        .padding(.horizontal)

                        // MARK: - Save Action Button
                        Button(action: saveTransaction) {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.title3)
                                Text(transactionToEdit == nil ? "Save Transaction" : "Update Transaction")
                                    .font(.system(.headline, design: .rounded, weight: .bold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(
                                selectedType == .expense
                                    ? H2Theme.accentGradient(accent: store.activeAccent)
                                    : LinearGradient(colors: [Color.green, Color(red: 0.05, green: 0.45, blue: 0.25)], startPoint: .leading, endPoint: .trailing)
                            )
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .shadow(color: (selectedType == .expense ? store.activeAccent.primary : Color.green).opacity(0.4), radius: 12, x: 0, y: 6)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal)
                        .padding(.bottom, 24)
                    }
                    .padding(.top, 8)
                }
                .h2InteractiveKeyboardDismiss()
            }
            .navigationTitle(transactionToEdit == nil ? "Add Transaction" : "Edit Transaction")
            .h2InlineNavigationTitle()
            .toolbar {
                if isPresentedAsSheet || transactionToEdit != nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { if hasUnsaved { isLeaving = true } else { dismiss() } }
                    }
                }
            }
            .sheet(isPresented: $showingAddCategorySheet) {
                AddCategorySheet()
                    .h2Sheet(store)
            }
            .interactiveDismissDisabled(hasUnsaved)
            #if os(iOS)
            .fullScreenCover(isPresented: $isScanningPaper) {
                PaperScanner { pages in isScanningPaper = false; if !pages.isEmpty { Task { await readReceipt(pages) } } }.ignoresSafeArea()
            }
            #endif
            .confirmationDialog(store.l("Save this before you go?"), isPresented: $isLeaving, titleVisibility: .visible) {
                Button(store.l("Save"), action: saveTransaction)
                Button(store.l("Don't save"), role: .destructive) { UnsavedReminder.clear(); dismiss() }
                Button(store.l("Keep editing"), role: .cancel) {}
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background: if hasUnsaved { UnsavedReminder.set(title: title, amount: amountString) }
                case .active: UnsavedReminder.clear()
                default: break
                }
            }
            .onChange(of: showingAlert) { _, shows in if shows { H2Haptic.failure() } }
            .alert("Missing Information", isPresented: $showingAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(alertMessage)
            }
            .onChange(of: QuickActionCenter.shared.pending) { _, shortcut in
                // Make way for a Home Screen shortcut, but only if nothing has been filled in.
                if shortcut != nil, transactionToEdit == nil, title.isEmpty, amountString.isEmpty,
                   smartPromptText.isEmpty, notes.isEmpty, place.isEmpty, !isScanningReceipt {
                    dismiss()
                }
            }
            .onChange(of: selectedReceiptItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    await handleReceiptSelection(newItem)
                    selectedReceiptItem = nil
                }
            }
            .photosPicker(isPresented: $isPickingReceiptPhoto, selection: $selectedReceiptItem, matching: .images)
            .fileImporter(isPresented: $isPickingReceiptFile, allowedContentTypes: [.image, .pdf]) { result in
                guard case .success(let url) = result else { return }
                Task { await handleReceiptFile(url) }
            }
            .onAppear {
                if let tx = transactionToEdit {
                    title = tx.title
                    amountString = String(format: "%.2f", tx.amount)
                    selectedType = tx.type
                    selectedCategoryId = tx.categoryId
                    selectedPaymentMethod = tx.paymentMethod
                    selectedCardId = tx.cardId
                    date = tx.date
                    place = PlaceSelection(name: tx.locationName ?? "", latitude: tx.latitude, longitude: tx.longitude)
                    notes = tx.notes ?? ""
                    isRecurring = tx.isRecurring
                } else {
                    if initialType != .expense, title.isEmpty, amountString.isEmpty {
                        selectedType = initialType
                    }
                    if selectedCategoryId == nil {
                        selectedCategoryId = store.categories.first?.id
                    }
                    if selectedCardId == nil {
                        selectedCardId = store.cards.first(where: { $0.isApplePayLinked })?.id ?? store.cards.first?.id
                    }
                    if let initialPlace, !initialPlace.isEmpty, place.isEmpty {
                        place = initialPlace
                        if title.isEmpty, !initialPlace.trimmedName.isEmpty {
                            title = initialPlace.trimmedName
                            if let suggested = store.suggestedCategory(forTitle: title) {
                                selectedCategoryId = suggested.id
                            }
                        }
                    } else if store.autoLocationTagEnabled && LocationService.shared.isAuthorized && place.isEmpty {
                        Task { await autoTagCurrentPlace() }
                    }
                }
            }
        }
    }

    /// Fills in the current place only if you haven't chosen or typed one while it was locating.
    private func autoTagCurrentPlace() async {
        guard let current = await LocationService.shared.captureCurrentPlace(), place.isEmpty else { return }
        place = PlaceSelection(name: current.name, latitude: current.latitude, longitude: current.longitude)
    }

    private func runSmartParse() async {
        isParsingSmartInput = true
        let draft = await FinanceIntelligenceService.parseNaturalLanguageTransaction(
            smartPromptText,
            categories: store.categories
        )
        applyDraft(draft)
        scannerMessage = "Auto-filled from smart entry."
        isParsingSmartInput = false
    }

    private func handleReceiptSelection(_ item: PhotosPickerItem) async {
        isScanningReceipt = true
        scannerMessage = nil
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                isScanningReceipt = false
                return
            }
            await readReceipt([data])
        } catch {
            scannerMessage = error.localizedDescription
            H2Haptic.failure()
            isScanningReceipt = false
        }
    }

    private func handleReceiptFile(_ url: URL) async {
        isScanningReceipt = true
        scannerMessage = nil
        let allowed = url.startAccessingSecurityScopedResource()
        defer { if allowed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            await readReceipt([data])
        } catch {
            scannerMessage = error.localizedDescription
            H2Haptic.failure()
            isScanningReceipt = false
        }
    }

    /// A long receipt can take a few pages.
    private func readReceipt(_ pages: [Data]) async {
        isScanningReceipt = true
        scannerMessage = nil
        do {
            var parts: [String] = []
            for page in pages { parts.append(try await ReceiptScannerService.recognizeText(from: page)) }
            let text = parts.joined(separator: "\n")
            let draft = await FinanceIntelligenceService.parseReceiptText(text, categories: store.categories)
            applyDraft(draft)
            H2Haptic.success()
            scannerMessage = "Scanned receipt: \(draft.title) (\(draft.amount.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier)))."
        } catch {
            scannerMessage = error.localizedDescription
        }
        isScanningReceipt = false
    }

    private func applyDraft(_ draft: ParsedTransactionDraft) {
        if !draft.title.isEmpty { title = draft.title }
        if draft.amount > 0 { amountString = String(format: "%.2f", draft.amount) }
        selectedType = draft.isIncome ? .income : .expense
        isRecurring = draft.isRecurring
        // A scanned/typed place name replaces the whole place, so old coordinates never stick to it.
        if let loc = draft.locationName, !loc.isEmpty { place = .named(loc) }
        if let n = draft.notes, !n.isEmpty { notes = n }
        if let match = store.categories.first(where: { $0.name.localizedCaseInsensitiveContains(draft.categoryHint) }) {
            selectedCategoryId = match.id
        }
    }

    func saveTransaction() {
        guard let amount = Double(amountString), amount > 0 else {
            alertMessage = "Please enter a valid amount greater than $0."
            showingAlert = true
            return
        }
        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else {
            alertMessage = "Please provide a merchant or income source description."
            showingAlert = true
            return
        }
        guard let catId = selectedCategoryId else {
            alertMessage = "Please select or create a category."
            showingAlert = true
            return
        }

        let trimmedTitle = title.trimmingCharacters(in: .whitespaces)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespaces)

        if var existing = transactionToEdit {
            existing.title = trimmedTitle
            existing.amount = amount
            existing.type = selectedType
            existing.categoryId = catId
            existing.date = date
            existing.locationName = place.storedName
            existing.latitude = place.latitude
            existing.longitude = place.longitude
            existing.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
            existing.isRecurring = isRecurring
            existing.paymentMethod = selectedPaymentMethod
            existing.cardId = selectedCardId
            store.updateTransaction(existing)
            H2Haptic.success()
            dismiss()
            return
        }

        var splitId: UUID? = nil
        if splitWithHousehold && selectedType == .expense {
            let perPerson = amount / Double(max(2, splitWayCount))
            let otherNames: [String] = {
                let familyNames = store.familyMembers.map(\.name)
                if !familyNames.isEmpty {
                    return Array(familyNames.prefix(max(1, splitWayCount - 1)))
                }
                return (1..<splitWayCount).map { "Friend \($0)" }
            }()
            let shares = otherNames.map {
                BillSplitShare(memberName: $0, shareAmount: perPerson, isPaid: false)
            }
            let newSplit = SharedBillSplit(
                title: trimmedTitle,
                totalAmount: amount,
                paidByName: store.activeProfile?.displayName ?? "You",
                date: date,
                categoryName: store.category(for: catId)?.name ?? "Shared Bill",
                shares: shares
            )
            splitId = newSplit.id
            store.createBillSplit(newSplit, logExpenseTransaction: false)
        }

        let tx = AppTransaction(
            id: UUID(),
            title: trimmedTitle,
            amount: amount,
            type: selectedType,
            categoryId: catId,
            date: date,
            locationName: place.storedName,
            latitude: place.latitude,
            longitude: place.longitude,
            notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
            isRecurring: isRecurring,
            paymentMethod: selectedPaymentMethod,
            cardId: selectedCardId,
            splitId: splitId,
            sourceChannel: selectedPaymentMethod == .applePay ? .applePay : .manual
        )

        store.addTransaction(tx)

        H2Haptic.success()
        UnsavedReminder.clear()

        title = ""
        amountString = ""
        place = PlaceSelection()
        notes = ""
        smartPromptText = ""
        isRecurring = false
        splitWithHousehold = false
        date = Date()

        if isPresentedAsSheet {
            dismiss()
        } else {
            selectedTab = 0
        }
    }
}
