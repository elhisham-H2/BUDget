import SwiftUI
import UniformTypeIdentifiers

enum LedgerTimeFilter: String, CaseIterable, Identifiable {
    case all = "All Time"
    case thisMonth = "This Month"
    case thisWeek = "This Week"

    var id: String { rawValue }
}

enum LedgerSortOption: String, CaseIterable, Identifiable {
    case newest = "Newest First"
    case oldest = "Oldest First"
    case highestAmount = "Highest Amount"
    case lowestAmount = "Lowest Amount"

    var id: String { rawValue }
}

struct TransactionsLedgerView: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var activeSurface = 0 // 0 = Ledger, 1 = Map, 2 = Calendar

    @State private var searchText = ""
    @State private var selectedFilterCategory: UUID? = nil
    @State private var selectedTypeFilter: String = "All"
    @State private var selectedTimeFilter: LedgerTimeFilter = .all
    @State private var selectedSort: LedgerSortOption = .newest
    @State private var showingAddSheet = false
    @State private var transactionToEdit: AppTransaction? = nil
    @State private var csvShareURL: URL? = nil
    #if os(macOS)
    @State private var usesTableLayout = true
    #endif
    @State private var isDropTargeted = false
    @State private var dropImportPreview: AppDataStore.StatementImportPreview? = nil
    @State private var dropStatusMessage: String? = nil

    private let typeFilters = ["All", "Expense", "Income"]

    var filteredTransactions: [AppTransaction] {
        let base = store.transactions.filter { tx in
            let matchesCategory = (selectedFilterCategory == nil || tx.categoryId == selectedFilterCategory)

            let matchesType: Bool
            if selectedTypeFilter == "Expense" {
                matchesType = (tx.type == .expense)
            } else if selectedTypeFilter == "Income" {
                matchesType = (tx.type == .income)
            } else {
                matchesType = true
            }

            let matchesTime: Bool
            let calendar = Calendar.current
            switch selectedTimeFilter {
            case .all:
                matchesTime = true
            case .thisMonth:
                matchesTime = calendar.isDate(tx.date, equalTo: Date(), toGranularity: .month)
            case .thisWeek:
                matchesTime = calendar.isDate(tx.date, equalTo: Date(), toGranularity: .weekOfYear)
            }

            let matchesSearch = searchText.isEmpty ||
                tx.title.localizedCaseInsensitiveContains(searchText) ||
                tx.paymentMethod.rawValue.localizedCaseInsensitiveContains(searchText) ||
                tx.sourceChannel.rawValue.localizedCaseInsensitiveContains(searchText) ||
                (tx.institutionName?.localizedCaseInsensitiveContains(searchText) ?? false) ||
                (tx.statementDescriptor?.localizedCaseInsensitiveContains(searchText) ?? false) ||
                (tx.merchantCategoryCode?.localizedCaseInsensitiveContains(searchText) ?? false) ||
                (tx.locationName?.localizedCaseInsensitiveContains(searchText) ?? false) ||
                (tx.notes?.localizedCaseInsensitiveContains(searchText) ?? false)

            return matchesCategory && matchesType && matchesTime && matchesSearch
        }

        switch selectedSort {
        case .newest:
            return base.sorted { $0.date > $1.date }
        case .oldest:
            return base.sorted { $0.date < $1.date }
        case .highestAmount:
            return base.sorted { $0.amount > $1.amount }
        case .lowestAmount:
            return base.sorted { $0.amount < $1.amount }
        }
    }

    var groupedTransactions: [(key: String, date: Date, items: [AppTransaction])] {
        if selectedSort == .highestAmount || selectedSort == .lowestAmount {
            return filteredTransactions.isEmpty
                ? []
                : [(key: selectedSort.rawValue, date: Date(), items: filteredTransactions)]
        }

        let calendar = Calendar.current
        let groups = Dictionary(grouping: filteredTransactions) { tx -> String in
            if calendar.isDateInToday(tx.date) {
                return "Today"
            } else if calendar.isDateInYesterday(tx.date) {
                return "Yesterday"
            } else {
                let formatter = DateFormatter()
                formatter.dateStyle = .medium
                return formatter.string(from: tx.date)
            }
        }

        return groups.map { key, items in
            let date = items.first?.date ?? Date()
            return (key: key, date: date, items: items)
        }.sorted { selectedSort == .oldest ? $0.date < $1.date : $0.date > $1.date }
    }

    var filteredTotal: Double {
        filteredTransactions.reduce(0) { total, tx in
            tx.type == .income ? total + tx.amount : total - tx.amount
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                VStack(spacing: 0) {
                    // Surface Switcher: Ledger | Spending Map | Financial Calendar
                    PillPicker(selection: $activeSurface, options: [(0, store.l("Activity")), (1, store.l("Map")), (2, store.l("Calendar"))])
                    .padding(.vertical, 8)

                    if activeSurface == 1 {
                        SpendingMapView()
                    } else if activeSurface == 2 {
                        FinancialCalendarView()
                    } else {
                        ledgerContent
                            .h2ReadableWidth()
                            .h2InteractiveKeyboardDismiss()
                    }
                }
                .animation(reducesMotion ? nil : .snappy(duration: 0.25), value: activeSurface)
            }
            .navigationTitle(store.l("Activity"))
            .h2InlineNavigationTitle()
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) {
                    H2LogoSettingsButton(size: 30)
                }
                ToolbarItem(placement: .topBarLeading) { AskBuddyButton() }
                #else
                ToolbarItem(placement: .navigation) {
                    H2LogoSettingsButton(size: 28)
                }
                ToolbarItem(placement: .navigation) { AskBuddyButton() }
                #endif

                ToolbarItemGroup(placement: .automatic) {
                    #if os(macOS)
                    Button {
                        H2Haptic.selection()
                        usesTableLayout.toggle()
                    } label: {
                        Image(systemName: usesTableLayout ? "list.bullet" : "tablecells")
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .help(store.l(usesTableLayout ? "Switch to Card List" : "Switch to Ledger Table"))
                    #endif

                    if let csvShareURL, !store.transactions.isEmpty {
                        ShareLink(item: csvShareURL) {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                    }

                    Button {
                        H2Haptic.cardPop()
                        showingAddSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                }
            }
            .sheet(isPresented: $showingAddSheet) {
                AddTransactionView(selectedTab: .constant(2), isPresentedAsSheet: true)
                    .h2Sheet(store)
            }
            .sheet(item: $transactionToEdit) { tx in
                AddTransactionView(selectedTab: .constant(2), transactionToEdit: tx, isPresentedAsSheet: true)
                    .h2Sheet(store)
            }
            .sheet(item: $dropImportPreview) { preview in
                StatementImportPreviewView(preview: preview) { summary in
                    dropStatusMessage = summary
                }
                .h2Sheet(store)
            }
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                handleDroppedStatementProviders(providers)
            }
            .overlay {
                if isDropTargeted {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(store.activeAccent.primary, style: StrokeStyle(lineWidth: 3, dash: [8, 6]))
                        .background(store.activeAccent.primary.opacity(0.12).clipShape(RoundedRectangle(cornerRadius: 20)))
                        .overlay {
                            Label(store.l("Drop CSV, OFX, or QFX Statement to Import"), systemImage: "arrow.down.doc.fill")
                                .font(.headline.bold())
                                .padding(14)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                        .padding(16)
                }
            }
            .onAppear(perform: buildCSV)
            .onChange(of: store.transactions) { _, _ in buildCSV() }
            .onChange(of: selectedTimeFilter) { _, _ in H2Haptic.selection() }
            .onChange(of: selectedSort) { _, _ in H2Haptic.selection() }
            .onChange(of: selectedFilterCategory) { _, _ in H2Haptic.selection() }
        }
    }

    private var isFiltered: Bool { selectedFilterCategory != nil || selectedTimeFilter != .all }

    private var filterMenu: some View {
        Menu {
            Picker("Timeframe", selection: $selectedTimeFilter) {
                ForEach(LedgerTimeFilter.allCases) { Text(H2L10n.t($0.rawValue)).tag($0) }
            }
            Picker("Sort By", selection: $selectedSort) {
                ForEach(LedgerSortOption.allCases) { Text(H2L10n.t($0.rawValue)).tag($0) }
            }
            Picker(store.l("Category"), selection: $selectedFilterCategory) {
                Text(store.l("All Categories")).tag(UUID?.none)
                ForEach(store.categories) { Label($0.name, systemImage: $0.iconName).tag(UUID?.some($0.id)) }
            }
            .pickerStyle(.menu)
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 18, weight: .heavy))
                .foregroundStyle(isFiltered ? H2Theme.obsidianBlack : H2Theme.primaryText)
                .frame(width: 46, height: 46)
                .background(isFiltered ? H2Theme.primaryText : H2Theme.obsidianElevated, in: .circle)
        }
        .accessibilityLabel(store.l("Filter"))
    }

    private var ledgerHeader: some View {
        VStack(spacing: 14) {
            BuddyHero(
                label: store.l("Spent this month"),
                amount: store.money(store.totalExpense),
                note: "\(store.money(store.totalIncome)) \(store.l("came in"))",
                place: .receipt,
                isShort: true
            )
            .padding(.horizontal)
            if !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode {
                BuddyBudCompactBanner()
                    .padding(.horizontal)
            }
            HStack(spacing: 0) {
                PillPicker(selection: $selectedTypeFilter, options: typeFilters.map { ($0, H2L10n.t($0)) })
                filterMenu.padding(.trailing, 16)
            }
            if isFiltered || !searchText.isEmpty {
                Text("\(filteredTransactions.count) · \(store.money(filteredTotal))")
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var ledgerContent: some View {
        VStack(spacing: 0) {
            if store.transactions.isEmpty {
                ledgerHeader
                VStack(spacing: 16) {
                    Spacer()
                    ZStack {
                        Circle()
                            .fill(store.activeAccent.primary.opacity(0.22))
                            .frame(width: 80, height: 80)
                        Image(systemName: "creditcard.and.123")
                            .font(.system(size: 34))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }

                    Text("No Transactions Yet")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)

                    Text("Your ledger is clean and ready. Add spending, tap Apple Pay, or tag locations on the map.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)

                    Button {
                        showingAddSheet = true
                    } label: {
                        Label("Add Transaction", systemImage: "plus")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .background(store.activeAccent.primary)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 8)

                    Spacer()
                }
            } else if filteredTransactions.isEmpty {
                ledgerHeader
                VStack(spacing: 14) {
                    Spacer()
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)

                    Text("No Matching Transactions")
                        .h2Heading()

                    Text("Try changing your search term or resetting your active filters.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button("Reset Filters") {
                        withAnimation(reducesMotion ? nil : .snappy(duration: 0.25)) {
                            searchText = ""
                            selectedFilterCategory = nil
                            selectedTypeFilter = "All"
                            selectedTimeFilter = .all
                        }
                        H2Haptic.tap()
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(store.activeAccent.inkHighlight)
                    .padding(.top, 4)

                    Spacer()
                }
            } else {
                #if os(macOS)
                if usesTableLayout {
                    macTableLedger
                } else {
                    groupedListLedger
                }
                #else
                groupedListLedger
                #endif
            }
        }
    }

    #if os(macOS)
    private var macTableLedger: some View {
        VStack(spacing: 8) {
            ledgerHeader
            if let dropStatusMessage {
                Text(dropStatusMessage)
                    .font(.caption.bold())
                    .foregroundStyle(.green)
                    .padding(.horizontal)
            }
            Table(filteredTransactions) {
                TableColumn(store.l("Date")) { tx in
                    Text(tx.date.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .width(min: 90, ideal: 110)

                TableColumn(store.l("Merchant / Title")) { tx in
                    Button {
                        transactionToEdit = tx
                    } label: {
                        Text(tx.title)
                            .font(.subheadline.bold())
                            .foregroundStyle(H2Theme.primaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }

                TableColumn(store.l("Category")) { tx in
                    Text(store.category(for: tx.categoryId)?.name ?? "General")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                TableColumn(store.l("Method")) { tx in
                    Text(H2L10n.t(tx.paymentMethod.rawValue))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                TableColumn(store.l("Amount")) { tx in
                    Text((tx.type == .income ? "+" : "-") + store.money(tx.amount))
                        .font(.subheadline.bold().monospacedDigit())
                        .foregroundStyle(tx.type == .income ? Color.green : H2Theme.primaryText)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .width(min: 90, ideal: 120)
            }
            .searchable(text: $searchText, prompt: store.l("Search"))
        }
    }
    #endif

    private var groupedListLedger: some View {
        List {
            if let dropStatusMessage {
                Section {
                    Label(dropStatusMessage, systemImage: "checkmark.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            Section { ledgerHeader }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            ForEach(groupedTransactions, id: \.key) { group in
                Section(header: Text(group.key).h2Heading().textCase(nil)) {
                    ForEach(group.items) { tx in
                        TransactionRowView(transaction: tx)
                            .listRowBackground(H2Theme.obsidianSurface)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                H2Haptic.tap()
                                transactionToEdit = tx
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    H2Haptic.warning()
                                    store.deleteTransaction(id: tx.id)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                Button {
                                    H2Haptic.tap()
                                    transactionToEdit = tx
                                } label: {
                                    Label("Edit", systemImage: "pencil")
                                }
                                .tint(store.activeAccent.primary)
                            }
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .contentMargins(.top, 0, for: .scrollContent)
        #endif
        .h2HideScrollBackground()
        .searchable(text: $searchText, prompt: store.l("Search"))
    }

    private func handleDroppedStatementProviders(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
            guard let data,
                  let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
            let ext = url.pathExtension.lowercased()
            guard ["csv", "ofx", "qfx", "qbo", "txt"].contains(ext) else {
                Task { @MainActor in
                    dropStatusMessage = "Unsupported file type .\(ext). Drop a CSV, OFX, or QFX file."
                }
                return
            }
            let tempCopy = FileManager.default.temporaryDirectory.appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.removeItem(at: tempCopy)
            if (try? FileManager.default.copyItem(at: url, to: tempCopy)) != nil {
                Task { @MainActor in
                    switch store.previewBankStatement(url: tempCopy) {
                    case .success(let preview):
                        dropImportPreview = preview
                    case .failure(let error):
                        dropStatusMessage = error.localizedDescription
                    }
                }
            } else {
                Task { @MainActor in
                    switch store.previewBankStatement(url: url) {
                    case .success(let preview):
                        dropImportPreview = preview
                    case .failure(let error):
                        dropStatusMessage = error.localizedDescription
                    }
                }
            }
        }
        return true
    }

    private func buildCSV() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("H2Finance_Ledger.csv")
        try? store.exportTransactionsCSV().write(to: url, atomically: true, encoding: .utf8)
        csvShareURL = url
    }
}
