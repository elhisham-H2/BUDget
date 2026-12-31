import SwiftUI

// MARK: - Statement Import Preview

/// Review a parsed CSV / OFX / QFX statement before anything touches the ledger:
/// duplicates are pre-unchecked, merchant-rule clean-ups are shown, and only selected rows import.
struct StatementImportPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State var preview: AppDataStore.StatementImportPreview
    var onFinished: (String) -> Void

    private var selectedCount: Int { preview.rows.filter(\.isSelected).count }
    private var duplicateCount: Int { preview.rows.filter(\.isDuplicate).count }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(preview.connection.institutionName) • ••\(preview.connection.accountMask)")
                            .font(.system(.headline, design: .rounded, weight: .bold))
                        Text("\(preview.rows.count) entries • \(duplicateCount) already in BUDget • \(preview.rows.filter { $0.ruleName != nil }.count) cleaned by rules")
                            .font(.caption).foregroundStyle(.secondary)
                        if let balance = preview.reportedBalance {
                            Text("Statement balance: \(balance.formattedCurrency)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    HStack {
                        Button("Select new only") {
                            for i in preview.rows.indices { preview.rows[i].isSelected = !preview.rows[i].isDuplicate }
                        }
                        Spacer()
                        Button("Select all") {
                            for i in preview.rows.indices { preview.rows[i].isSelected = true }
                        }
                    }
                    .font(.caption.weight(.bold))
                    .buttonStyle(.borderless)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section("Transactions") {
                    ForEach($preview.rows) { $row in
                        HStack(alignment: .top, spacing: 10) {
                            Button { row.isSelected.toggle() } label: {
                                Image(systemName: row.isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(row.isSelected ? store.activeAccent.inkHighlight : .secondary)
                            }
                            .buttonStyle(.plain)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.transaction.title).font(.system(.subheadline, design: .rounded, weight: .semibold))
                                if row.originalTitle != row.transaction.title {
                                    Text("was \"\(row.originalTitle)\"").font(.caption).foregroundStyle(.secondary)
                                }
                                HStack(spacing: 6) {
                                    Text(row.transaction.date.formatted(date: .abbreviated, time: .omitted))
                                    Text(store.category(for: row.transaction.categoryId)?.name ?? "Uncategorized")
                                }
                                .font(.caption).foregroundStyle(.secondary)
                                HStack(spacing: 6) {
                                    if row.isDuplicate {
                                        tag("Duplicate", color: .orange)
                                    }
                                    if let rule = row.ruleName {
                                        tag("Rule: \(rule)", color: store.activeAccent.inkHighlight)
                                    }
                                }
                            }
                            Spacer()
                            Text((row.transaction.type == .income ? "+" : "-") + row.transaction.amount.formattedCurrency)
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .foregroundStyle(row.transaction.type == .income ? .green : H2Theme.primaryText)
                        }
                        .opacity(row.isSelected ? 1 : 0.55)
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Review Import")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onFinished("Import cancelled — nothing was added.")
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import \(selectedCount)") {
                        let added = store.commitStatementImport(preview)
                        onFinished("Imported \(added) transaction\(added == 1 ? "" : "s") from \(preview.connection.institutionName). Skipped \(preview.rows.count - added).")
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(selectedCount == 0)
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func tag(_ text: String, color: Color) -> some View {
        Text(H2L10n.t(text))
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.18))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }
}

// MARK: - Bank Account Detail

/// Everything BUDget knows about one connected bank account, plus how to get its statements in.
struct BankAccountDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject var store: AppDataStore
    let bankId: UUID
    var onImport: (UUID) -> Void
    @State private var showingEditSheet = false
    @State private var isSecretsUnlocked = false
    @State private var bankSecrets: CardSensitiveDetails?
    @State private var authError: String?

    private var bank: BankConnection? { store.bankConnections.first(where: { $0.id == bankId }) }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                if let bank {
                    let txs = store.transactions.filter { $0.bankConnectionId == bank.id }
                    let calendar = Calendar.current
                    let thisMonth = txs.filter { calendar.isDate($0.date, equalTo: Date(), toGranularity: .month) }
                    let moneyIn = thisMonth.filter { $0.type == .income }.reduce(0) { $0 + $1.amount }
                    let moneyOut = thisMonth.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }
                    let locale = SupportedCurrency(rawValue: bank.currencyCode).localeIdentifier
                    List {
                        Section {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(bank.accountNickname).font(.system(.title3, design: .rounded, weight: .bold))
                                Text(bank.currentBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: locale))
                                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                                    .foregroundStyle(bank.accountType.isCreditLiability ? .pink : .green)
                                Text(bank.accountType.isCreditLiability ? "Amount owed" : "Current balance")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .listRowBackground(H2Theme.obsidianSurface)

                        Section("This month") {
                            row("Money in", moneyIn.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: locale))
                            row("Money out", moneyOut.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: locale))
                            row("Net", (moneyIn - moneyOut).formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: locale))
                        }
                        .listRowBackground(H2Theme.obsidianSurface)

                        Section("Account") {
                            row("Institution", bank.institutionName)
                            row("Type", bank.accountType.rawValue)
                            row("Account", "••\(bank.accountMask)")
                            row("Currency", bank.currencyCode)
                            row("Connection", bank.provider.rawValue)
                            if let routing = bank.routingHint, !routing.isEmpty { row("SWIFT / routing", routing) }
                            if let phone = bank.institutionPhone, !phone.isEmpty { row("Support phone", phone) }
                            row("Feed URL", bank.endpointURLString ?? "None — import statements instead")
                            row("Last updated", bank.lastSyncedAt.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Never")
                            row("Transactions in BUDget", "\(txs.count)")
                        }
                        .listRowBackground(H2Theme.obsidianSurface)

                        Section(store.l("Protected Wallet Numbers (Face ID)")) {
                            if isSecretsUnlocked {
                                if let acct = bankSecrets?.accountNumber, !acct.isEmpty {
                                    row(store.l("Full Account #"), acct)
                                }
                                if let tr = bankSecrets?.transitOrRoutingNumber, !tr.isEmpty {
                                    row(store.l("Transit / Routing #"), tr)
                                }
                                if (bankSecrets?.accountNumber.isEmpty ?? true) && (bankSecrets?.transitOrRoutingNumber.isEmpty ?? true) {
                                    Button(store.l("Add Full Account & Transit Numbers")) {
                                        showingEditSheet = true
                                    }
                                    .font(.caption.bold())
                                }
                                Button(store.l("Hide Sensitive Info")) {
                                    isSecretsUnlocked = false
                                    bankSecrets = nil
                                }
                                .font(.caption.bold())
                                .foregroundStyle(.orange)
                            } else {
                                Button {
                                    Task {
                                        let res = await NotificationAndSecurityService.authenticateDetailed(
                                            reason: store.l("Verify with Face ID to view full bank account & transit numbers")
                                        )
                                        if res.succeeded {
                                            bankSecrets = CardSecretVault.load(for: bank.id) ?? CardSensitiveDetails()
                                            isSecretsUnlocked = true
                                            store.recordBankUsed(id: bank.id)
                                            authError = nil
                                        } else {
                                            authError = store.l("Verification cancelled or failed.")
                                        }
                                    }
                                } label: {
                                    Label(
                                        String(format: store.l("Reveal Account Info with %@"), NotificationAndSecurityService.biometryDisplayName()),
                                        systemImage: NotificationAndSecurityService.biometrySystemImage()
                                    )
                                    .font(.subheadline.bold())
                                }
                                if let authError {
                                    Text(authError).font(.caption).foregroundStyle(.red)
                                }
                            }
                        }
                        .listRowBackground(H2Theme.obsidianSurface)

                        Section {
                            Button {
                                dismiss()
                                onImport(bank.id)
                            } label: {
                                Label("Import a CSV / OFX / QFX statement", systemImage: "doc.badge.plus")
                            }
                            Text(Self.exportHelp(for: bank.institutionName))
                                .font(.caption).foregroundStyle(.secondary)
                        } header: {
                            Text("Get your latest transactions")
                        }
                        .listRowBackground(H2Theme.obsidianSurface)

                        if !txs.isEmpty {
                            Section("Recent activity") {
                                ForEach(txs.sorted { $0.date > $1.date }.prefix(25)) { tx in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(tx.title).font(.subheadline.weight(.semibold))
                                            Text(tx.date.formatted(date: .abbreviated, time: .omitted) + (tx.clearingStatus.map { " • \($0)" } ?? ""))
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text((tx.type == .income ? "+" : "-") + tx.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: locale))
                                            .font(.subheadline.monospacedDigit())
                                            .foregroundStyle(tx.type == .income ? .green : H2Theme.primaryText)
                                    }
                                }
                            }
                            .listRowBackground(H2Theme.obsidianSurface)
                        }
                    }
                    .h2HideScrollBackground()
                } else {
                    ContentUnavailableView("Account removed", systemImage: "building.columns")
                }
            }
            .navigationTitle(bank?.institutionName ?? "Bank")
            .h2InlineNavigationTitle()
            .toolbar {
                if bank != nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Edit") { showingEditSheet = true }
                            .tint(store.activeAccent.inkHighlight)
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $showingEditSheet) {
                if let bank {
                    EditBankConnectionSheet(bank: bank)
                        .environmentObject(store)
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                isSecretsUnlocked = false
                bankSecrets = nil
            }
        }
        .onDisappear {
            isSecretsUnlocked = false
            bankSecrets = nil
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(H2L10n.t(label)).foregroundStyle(.secondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing).textSelection(.enabled)
        }
        .font(.subheadline)
    }

    /// Where each bank lets you download a statement file BUDget can read.
    static func exportHelp(for institution: String) -> String {
        let name = institution.lowercased()
        if name.contains("koho") {
            return "KOHO: in the KOHO app or web.koho.ca go to Settings → Statements, or tap Spending → Download to export transactions as CSV, then import it here."
        }
        if name.contains("scotia") {
            return "Scotiabank: sign in at scotiaonline.scotiabank.com, open the account, choose Download Transactions and pick CSV or Quicken (QFX). Then import it here."
        }
        if name.contains("rbc") || name.contains("royal") {
            return "RBC: Online Banking → Account Services → Download Transactions → choose Comma Separated Values (CSV) or Quicken (QFX)."
        }
        if name.contains("td") {
            return "TD: EasyWeb → select the account → Download → choose Spreadsheet (CSV) or Quicken (QFX)."
        }
        if name.contains("bmo") {
            return "BMO: Online Banking → Accounts → select the account → Download Transactions (CSV or QFX)."
        }
        if name.contains("cibc") || name.contains("simplii") {
            return "CIBC / Simplii: Online Banking → View eStatements / Download Transactions → CSV or Quicken."
        }
        if name.contains("tangerine") {
            return "Tangerine: Web banking → account → Download Transactions → OFX/QFX or CSV."
        }
        if name.contains("wealthsimple") {
            return "Wealthsimple: web app → Activity → Export (CSV)."
        }
        return "Most banks offer Download Transactions in online banking. Choose CSV, OFX or QFX and import the file here."
    }
}

// MARK: - Merchant Rules

struct MerchantRulesView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State private var editingRule: MerchantRule?

    /// Frequent untidy merchant titles in the ledger that don't have a rule yet.
    private var suggestions: [String] {
        let titles = store.transactions.filter { $0.type == .expense }.map(\.title)
        let counts = Dictionary(grouping: titles, by: { MerchantNormalizer.merchantKey($0) })
            .filter { !$0.key.isEmpty && $0.value.count >= 2 && store.matchingRule(for: $0.value[0]) == nil }
        return counts.sorted { $0.value.count > $1.value.count }.prefix(6).map(\.key)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Rules clean up merchant names and auto-pick a category (and optional family / friend split) for Apple Pay links, Siri, Dynamic Island, bank feeds and statement imports. First matching rule wins.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                if !suggestions.isEmpty {
                    Section("Suggested") {
                        ForEach(suggestions, id: \.self) { key in
                            Button {
                                editingRule = MerchantRule(matchText: key, cleanName: key.capitalized, categoryId: store.suggestedCategory(forTitle: key)?.id)
                            } label: {
                                Label("Create rule for \"\(key)\"", systemImage: "wand.and.stars")
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }

                Section("Your rules") {
                    if store.merchantRules.isEmpty {
                        Text("No rules yet. Try: Uber → Transport, Costco → Groceries + split with family.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(store.merchantRules) { rule in
                        Button { editingRule = rule } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\"\(rule.matchText)\" → \(rule.cleanName?.isEmpty == false ? rule.cleanName! : "keep name")")
                                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                        .foregroundStyle(H2Theme.primaryText)
                                    HStack(spacing: 6) {
                                        Text(rule.categoryId.flatMap { store.category(for: $0)?.name } ?? "Auto category")
                                        if rule.splitWithFamily { Text("• split w/ family") }
                                        if !rule.splitFriendIds.isEmpty { Text("• split w/ \(rule.splitFriendIds.count) friend\(rule.splitFriendIds.count == 1 ? "" : "s")") }
                                    }
                                    .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if !rule.isEnabled { Text("Off").font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets { store.deleteMerchantRule(id: store.merchantRules[idx].id) }
                    }
                    .onMove { from, to in store.merchantRules.move(fromOffsets: from, toOffset: to) }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Merchant Rules")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { AskBuddyButton() }
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { editingRule = MerchantRule(matchText: "") } label: { Image(systemName: "plus.circle.fill") }
                }
            }
            .sheet(item: $editingRule) { rule in
                MerchantRuleEditor(rule: rule).environmentObject(store)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

struct MerchantRuleEditor: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State var rule: MerchantRule
    @State private var testTitle = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("When the merchant contains") {
                    TextField("e.g. uber, costco, tim hortons", text: $rule.matchText)
                        .autocorrectionDisabled()
                    Toggle("Rule enabled", isOn: $rule.isEnabled)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section("Then") {
                    TextField("Rename to (optional)", text: Binding(get: { rule.cleanName ?? "" }, set: { rule.cleanName = $0.isEmpty ? nil : $0 }))
                    Picker("Category", selection: $rule.categoryId) {
                        Text("Keep auto category").tag(UUID?.none)
                        ForEach(store.categories) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                    Toggle("Split equally with family", isOn: $rule.splitWithFamily)
                        .disabled(store.familyMembers.isEmpty)
                    if !store.friends.isEmpty {
                        ForEach(store.friends) { friend in
                            Toggle("Split with \(friend.name)", isOn: Binding(
                                get: { rule.splitFriendIds.contains(friend.id) },
                                set: { on in
                                    if on { rule.splitFriendIds.append(friend.id) } else { rule.splitFriendIds.removeAll { $0 == friend.id } }
                                }
                            ))
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section("Test") {
                    TextField("Paste a statement line, e.g. UBER* TRIP 1234", text: $testTitle)
                    if !testTitle.isEmpty {
                        Label(rule.matches(testTitle) ? "Matches" : "No match", systemImage: rule.matches(testTitle) ? "checkmark.circle.fill" : "xmark.circle")
                            .foregroundStyle(rule.matches(testTitle) ? .green : .secondary)
                    }
                    let hits = store.transactions.filter { rule.matches($0.title) }.count
                    Text("Matches \(hits) existing transaction\(hits == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.merchantRules.contains(where: { $0.id == rule.id }) ? "Edit Rule" : "New Rule")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        rule.matchText = rule.matchText.trimmingCharacters(in: .whitespaces)
                        if store.merchantRules.contains(where: { $0.id == rule.id }) {
                            store.updateMerchantRule(rule)
                        } else {
                            store.addMerchantRule(rule)
                        }
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(MerchantNormalizer.normalize(rule.matchText).isEmpty)
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}
