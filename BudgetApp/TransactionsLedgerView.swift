import SwiftUI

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
    @State private var activeSurface = 0 // 0 = Ledger, 1 = Map, 2 = Calendar

    @State private var searchText = ""
    @State private var selectedFilterCategory: UUID? = nil
    @State private var selectedTypeFilter: String = "All"
    @State private var selectedTimeFilter: LedgerTimeFilter = .all
    @State private var selectedSort: LedgerSortOption = .newest
    @State private var showingAddSheet = false
    @State private var transactionToEdit: AppTransaction? = nil
    @State private var csvShareURL: URL? = nil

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
                    Picker("View Mode", selection: $activeSurface) {
                        Text("Ledger").tag(0)
                        Text("Spending Map").tag(1)
                        Text("Calendar").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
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
            }
            .navigationTitle("Ledger & Map")
            .h2InlineNavigationTitle()
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) {
                    H2LogoSettingsButton(size: 30)
                }
                #else
                ToolbarItem(placement: .navigation) {
                    H2LogoSettingsButton(size: 28)
                }
                #endif

                ToolbarItemGroup(placement: .automatic) {
                    if let csvShareURL, !store.transactions.isEmpty {
                        ShareLink(item: csvShareURL) {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                    }

                    Button {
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
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(item: $transactionToEdit) { tx in
                AddTransactionView(selectedTab: .constant(2), transactionToEdit: tx, isPresentedAsSheet: true)
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .onAppear(perform: buildCSV)
            .onChange(of: store.transactions) { _, _ in buildCSV() }
        }
    }

    @ViewBuilder
    private var ledgerContent: some View {
        VStack(spacing: 0) {
            BuddyHero(
                label: store.l("Spent this month"),
                amount: store.money(store.totalExpense),
                note: "\(store.money(store.totalIncome)) \(store.l("came in"))",
                buddyHeight: 76
            )
            .padding(.horizontal)
            .padding(.bottom, 10)

            // Filters Toolbar
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Picker("Type", selection: $selectedTypeFilter) {
                        ForEach(typeFilters, id: \.self) { type in
                            Text(H2L10n.t(type)).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)

                    Menu {
                        Section("Timeframe") {
                            ForEach(LedgerTimeFilter.allCases) { time in
                                Button {
                                    selectedTimeFilter = time
                                } label: {
                                    if selectedTimeFilter == time {
                                        Label(H2L10n.t(time.rawValue), systemImage: "checkmark")
                                    } else {
                                        Text(H2L10n.t(time.rawValue))
                                    }
                                }
                            }
                        }
                        Section("Sort By") {
                            ForEach(LedgerSortOption.allCases) { sort in
                                Button {
                                    selectedSort = sort
                                } label: {
                                    if selectedSort == sort {
                                        Label(H2L10n.t(sort.rawValue), systemImage: "checkmark")
                                    } else {
                                        Text(H2L10n.t(sort.rawValue))
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                            Text(H2L10n.t(selectedTimeFilter.rawValue))
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(store.activeAccent.inkHighlight)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(H2Theme.obsidianSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                .padding(.horizontal)

                // Category Filter Pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button {
                            selectedFilterCategory = nil
                        } label: {
                            Text("All Categories")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(selectedFilterCategory == nil ? store.activeAccent.primary : H2Theme.obsidianSurface)
                                .foregroundStyle(selectedFilterCategory == nil ? .white : H2Theme.primaryText)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        ForEach(store.categories) { cat in
                            let isSelected = selectedFilterCategory == cat.id
                            Button {
                                selectedFilterCategory = isSelected ? nil : cat.id
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: cat.iconName)
                                        .font(.system(size: 11))
                                    Text(cat.name)
                                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(isSelected ? cat.color : H2Theme.obsidianSurface)
                                .foregroundStyle(isSelected ? .white : H2Theme.primaryText)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }

                // Filtered Summary Banner
                HStack {
                    Text("\(filteredTransactions.count) transactions")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)

                    Spacer()

                    HStack(spacing: 4) {
                        Text("Net:")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                        let formattedNet = filteredTotal.formattedCurrency(
                            privacyHidden: store.isPrivacyMode,
                            localeIdentifier: store.activeLocaleIdentifier
                        )
                        let displayNet = store.isPrivacyMode
                            ? "••••"
                            : (filteredTotal >= 0 ? "+\(formattedNet)" : formattedNet)
                        Text(displayNet)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(filteredTotal >= 0 ? Color.green : H2Theme.primaryText)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 4)
            }
            .padding(.top, 4)

            Divider().overlay(H2Theme.subtleStroke)

            if store.transactions.isEmpty {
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
                VStack(spacing: 14) {
                    Spacer()
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)

                    Text("No Matching Transactions")
                        .font(.system(.headline, design: .rounded))
                        .foregroundStyle(H2Theme.primaryText)

                    Text("Try changing your search term or resetting your active filters.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button("Reset Filters") {
                        searchText = ""
                        selectedFilterCategory = nil
                        selectedTypeFilter = "All"
                        selectedTimeFilter = .all
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(store.activeAccent.inkHighlight)
                    .padding(.top, 4)

                    Spacer()
                }
            } else {
                List {
                    ForEach(groupedTransactions, id: \.key) { group in
                        Section(header: Text(group.key).font(.system(.caption, design: .rounded, weight: .bold)).foregroundStyle(store.activeAccent.inkHighlight)) {
                            ForEach(group.items) { tx in
                                TransactionRowView(transaction: tx)
                                    .listRowBackground(H2Theme.obsidianSurface)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        transactionToEdit = tx
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                        Button(role: .destructive) {
                                            store.deleteTransaction(id: tx.id)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                        Button {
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
                #endif
                .h2HideScrollBackground()
                .searchable(text: $searchText, prompt: "Search merchant, card, location, notes")
            }
        }
    }

    private func buildCSV() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("H2Finance_Ledger.csv")
        try? store.exportTransactionsCSV().write(to: url, atomically: true, encoding: .utf8)
        csvShareURL = url
    }
}
