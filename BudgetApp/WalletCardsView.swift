import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct WalletCardsView: View {
    @EnvironmentObject var store: AppDataStore
    @StateObject private var walletPassService = WalletPassService.shared
    @State private var statementPreview: AppDataStore.StatementImportPreview?
    @State private var bankDetail: BankConnection?

    @State private var showingAddCard = false
    @State private var cardToEdit: WalletCard?
    @State private var showingApplePayQuickCharge = false
    @State private var selectedCardForTap: WalletCard?
    @State private var tapAmountString = "8.50"
    @State private var tapMerchant = "Corner Cafe"

    // Bank Connections & Statement Importer State
    @State private var showingConnectBank = false
    @State private var syncingBankId: UUID? = nil
    @State private var bankToImportFor: UUID? = nil
    @State private var showingStatementImporter = false
    @State private var connectionFeedback: String? = nil

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                H2Columns(spacing: 18) {
                    // Wallet Summary Strip
                    walletSummaryHeader

                    // Interactive Royal Purple Card Stack
                    cardCarouselSection
                } trailing: {
                    // Dual Connection Options: Option 1 (Apple Pay) & Option 2 (Direct Bank)
                    applePayConnectorCard
                    directBankConnectorCard

                    // Cashback & Utilization Breakdown
                    cardAnalyticsSection
                }

                Color.clear.frame(height: 80)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .background(Color.clear)
        .sheet(isPresented: $showingAddCard) {
            AddEditWalletCardSheet()
                .environmentObject(store)
        }
        .sheet(item: $cardToEdit) { card in
            AddEditWalletCardSheet(cardToEdit: card)
                .environmentObject(store)
        }
        .sheet(item: $statementPreview) { preview in
            StatementImportPreviewView(preview: preview) { message in
                connectionFeedback = message
            }
            .environmentObject(store)
        }
        .sheet(item: $bankDetail) { bank in
            BankAccountDetailView(bankId: bank.id) { bankId in
                bankToImportFor = bankId
                showingStatementImporter = true
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showingApplePayQuickCharge) {
            applePayQuickChargeSheet
        }
        .sheet(isPresented: $showingConnectBank) {
            ConnectBankSheet { newConnection, shouldSyncNow in
                connectionFeedback = "Connected \(newConnection.institutionName) (••\(newConnection.accountMask))."
                if shouldSyncNow {
                    Task {
                        syncingBankId = newConnection.id
                        let result = await store.syncBankConnectionNow(newConnection)
                        connectionFeedback = result.message
                        syncingBankId = nil
                    }
                }
            }
            .environmentObject(store)
        }
        .fileImporter(
            isPresented: $showingStatementImporter,
            allowedContentTypes: [.commaSeparatedText, .plainText, .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                // Preview first: duplicates and rule clean-ups are reviewed before anything is added.
                switch store.previewBankStatement(url: url, connectionId: bankToImportFor) {
                case .success(let preview):
                    statementPreview = preview
                case .failure(let error):
                    connectionFeedback = error.localizedDescription
                }
            case .failure(let error):
                connectionFeedback = "Import failed: \(error.localizedDescription)"
            }
        }
    }

    private var walletSummaryHeader: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("LIQUID WALLET")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Text(store.totalCardCashBalances.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(H2Theme.primaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

            VStack(alignment: .leading, spacing: 4) {
                Text("CARD DEBT")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(H2Theme.overBudget)
                Text(store.totalCardCreditDebt.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(H2Theme.primaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

            VStack(alignment: .leading, spacing: 4) {
                Text("CASHBACK")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(.green)
                Text(store.estimatedCashbackEarnedThisMonth.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.green)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
        }
    }

    private var cardCarouselSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("MY CARDS & ACCOUNTS")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(.secondary)
                    .kerning(1.2)
                Spacer()
                Button {
                    showingAddCard = true
                } label: {
                    Label("Add Card", systemImage: "plus.circle.fill")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)
            }

            if store.cards.isEmpty {
                Button {
                    showingAddCard = true
                } label: {
                    VStack(spacing: 10) {
                        Image(systemName: "creditcard.and.123")
                            .font(.largeTitle)
                            .foregroundStyle(store.activeAccent.inkHighlight)
                        Text("Add Your Visa, Debit or Apple Cash Card")
                            .font(.headline)
                            .foregroundStyle(H2Theme.primaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(28)
                    .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent)
                }
                .buttonStyle(.plain)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(store.cards) { card in
                            walletCardGraphic(card)
                                .onTapGesture {
                                    cardToEdit = card
                                }
                                .contextMenu {
                                    Button {
                                        selectedCardForTap = card
                                        showingApplePayQuickCharge = true
                                    } label: {
                                        Label("Quick Charge with Apple Pay", systemImage: "wave.3.right")
                                    }
                                    Button {
                                        cardToEdit = card
                                    } label: {
                                        Label("Edit Card", systemImage: "pencil")
                                    }
                                    Button(role: .destructive) {
                                        store.deleteCard(id: card.id)
                                    } label: {
                                        Label("Remove Card", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func walletCardGraphic(_ card: WalletCard) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.nickname)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                    Text(card.issuer)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
                if card.isApplePayLinked {
                    Label("Pay", systemImage: "applelogo")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.18))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
            }

            Spacer()

            VStack(alignment: .leading, spacing: 6) {
                Text(card.isCredit ? "CURRENT BALANCE" : "AVAILABLE FUNDS")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
                    .kerning(1.2)

                Text((card.isCredit ? card.currentBalance : card.available).formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)

                if card.isCredit && card.creditLimit > 0 {
                    ProgressView(value: card.utilization)
                        .tint(card.utilization > 0.75 ? H2Theme.overBudget : .white)
                    HStack {
                        Text("Limit: \(card.creditLimit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                        Spacer()
                        Text(String(format: store.l("%.0f%% used"), card.utilization * 100))
                    }
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
                }
            }

            HStack {
                Label("•••• \(card.last4)", systemImage: card.network.iconName)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text(String(format: store.l("%.1f%% Back"), card.cashbackPercent))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.black.opacity(0.35))
                    .clipShape(Capsule())
            }
        }
        .padding(18)
        .frame(width: 280, height: 186)
        .background(card.gradient)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(H2Theme.borderGradient(accent: store.activeAccent), lineWidth: 1.2)
        )
        .shadow(color: store.activeAccent.primary.opacity(0.35), radius: 14, x: 0, y: 8)
    }

    private var applePayConnectorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "applelogo")
                    .font(.title2)
                    .foregroundStyle(H2Theme.primaryText)
                    .frame(width: 40, height: 40)
                    .background(store.activeAccent.primary.opacity(0.28))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Option 1 • Apple Pay Tap Sync")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    Text(H2L10n.t(walletPassService.lastStatusMessage))
                        .font(.caption)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                Spacer()

                Button {
                    selectedCardForTap = store.cards.first(where: { $0.isApplePayLinked }) ?? store.cards.first
                    showingApplePayQuickCharge = true
                } label: {
                    Text("Quick Log")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }

            // What Apple Pay Provides
            HStack(spacing: 8) {
                Label("Amount", systemImage: "dollarsign.circle.fill")
                Label("Card ••••", systemImage: "creditcard.fill")
                Label("Live GPS Location", systemImage: "location.fill")
            }
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(store.activeAccent.inkHighlight)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(store.activeAccent.primary.opacity(0.14))
            .clipShape(Capsule())

            ApplePayShortcutRecipeView(showsSteps: false)
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var directBankConnectorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "building.columns.fill")
                    .font(.title3)
                    .foregroundStyle(.cyan)
                    .frame(width: 40, height: 40)
                    .background(Color.cyan.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Option 2 • Direct Bank Connection")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    Text("\(store.bankConnections.count) connected institution\(store.bankConnections.count == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundStyle(.cyan)
                }

                Spacer()

                Button {
                    showingConnectBank = true
                } label: {
                    Label("Connect Bank", systemImage: "plus")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan.opacity(0.85))
            }

            // What Direct Bank Sync Provides
            HStack(spacing: 8) {
                Label("Descriptors", systemImage: "text.alignleft")
                Label("MCC & Status", systemImage: "tag.fill")
                Label("Running Balance", systemImage: "chart.line.uptrend.xyaxis")
            }
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(.cyan)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.cyan.opacity(0.12))
            .clipShape(Capsule())

            Text("Connect KOHO, Scotiabank, RBC, TD, BMO, CIBC, Tangerine, Wealthsimple, Bank Muscat, NBO, Chase, or custom Open Banking endpoints — or import real CSV / OFX / QFX bank statements for full posted/pending & balance metadata.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let connectionFeedback {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(.cyan)
                    Text(connectionFeedback)
                        .font(.caption)
                        .foregroundStyle(H2Theme.primaryText)
                    Spacer()
                }
                .padding(10)
                .background(Color.cyan.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if store.bankConnections.isEmpty {
                HStack(spacing: 10) {
                    Button {
                        showingConnectBank = true
                    } label: {
                        Label("Link a Bank Feed", systemImage: "link.badge.plus")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                    .tint(.cyan)

                    Button {
                        bankToImportFor = nil
                        showingStatementImporter = true
                    } label: {
                        Label("Import CSV / OFX", systemImage: "doc.badge.plus")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                    .tint(store.activeAccent.inkHighlight)
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(store.bankConnections) { bank in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Image(systemName: bank.provider.iconName)
                                    .font(.title3)
                                    .foregroundStyle(bank.color)
                                    .frame(width: 36, height: 36)
                                    .background(bank.color.opacity(0.16))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(bank.institutionName) ••\(bank.accountMask)")
                                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                                        .foregroundStyle(H2Theme.primaryText)
                                    Text("\(bank.accountType.rawValue) • \(bank.provider.rawValue)")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(bank.currentBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: SupportedCurrency(rawValue: bank.currencyCode).localeIdentifier))
                                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                        .foregroundStyle(bank.accountType.isCreditLiability || bank.currentBalance < 0 ? H2Theme.overBudget : .green)
                                    if let syncedAt = bank.lastSyncedAt {
                                        Text("Synced \(syncedAt.formatted(.relative(presentation: .named)))")
                                            .font(.system(size: 9))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }

                            HStack(spacing: 8) {
                                Button {
                                    Task {
                                        syncingBankId = bank.id
                                        let result = await store.syncBankConnectionNow(bank)
                                        connectionFeedback = result.message
                                        syncingBankId = nil
                                    }
                                } label: {
                                    if syncingBankId == bank.id {
                                        ProgressView()
                                            .scaleEffect(0.7)
                                            .frame(maxWidth: .infinity)
                                    } else {
                                        Label(BankFeedService.isValidFeedURL(bank.endpointURLString) ? "Sync Feed" : "Sync (needs URL)", systemImage: "arrow.triangle.2.circlepath")
                                            .font(.system(size: 11, weight: .bold, design: .rounded))
                                            .frame(maxWidth: .infinity)
                                    }
                                }
                                .buttonStyle(.bordered)
                                .tint(.cyan)
                                .disabled(syncingBankId == bank.id)

                                Button {
                                    bankToImportFor = bank.id
                                    showingStatementImporter = true
                                } label: {
                                    Label("Import CSV/OFX", systemImage: "doc.text.fill")
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .tint(store.activeAccent.inkHighlight)

                                Button {
                                    bankDetail = bank
                                } label: {
                                    Image(systemName: "info.circle")
                                        .font(.system(size: 11, weight: .bold))
                                }
                                .buttonStyle(.bordered)
                                .tint(.cyan)

                                Button(role: .destructive) {
                                    store.deleteBankConnection(id: bank.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11, weight: .bold))
                                }
                                .buttonStyle(.bordered)
                                .tint(.red.opacity(0.8))
                            }
                        }
                        .padding(12)
                        .background(H2Theme.obsidianElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.cyan.opacity(0.24), lineWidth: 1)
                        )
                    }
                }
            }
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var cardAnalyticsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CARD UTILIZATION & REWARDS")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(.secondary)
                .kerning(1.2)

            ForEach(store.cards) { card in
                HStack(spacing: 12) {
                    Image(systemName: card.network.iconName)
                        .font(.title3)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                        .frame(width: 38, height: 38)
                        .background(store.activeAccent.primary.opacity(0.18))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(card.nickname) (••\(card.last4))")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(H2Theme.primaryText)
                        Text(card.isCredit ? "APR \(String(format: "%.2f", card.apr))% • Due Day \(card.dueDayOfMonth)" : "\(card.network.rawValue) • \(String(format: "%.1f", card.cashbackPercent))% rewards")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button("Apple Pay") {
                        selectedCardForTap = card
                        showingApplePayQuickCharge = true
                    }
                    .font(.caption.bold())
                    .buttonStyle(.bordered)
                    .tint(store.activeAccent.inkHighlight)
                }
                .padding(12)
                .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent, glow: 0.1)
            }
        }
    }

    private var applePayQuickChargeSheet: some View {
        NavigationStack {
            Form {
                Section("Apple Pay Transaction") {
                    TextField("Merchant Name", text: $tapMerchant)
                    TextField("Amount", text: $tapAmountString)
                        .h2DecimalKeyboard()
                    if let selected = selectedCardForTap {
                        HStack {
                            Text("Card")
                            Spacer()
                            Text("\(selected.nickname) ••\(selected.last4)")
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                    }
                }
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Quick Apple Pay Tap")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingApplePayQuickCharge = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Authorize") {
                        let amount = Double(tapAmountString) ?? 0
                        guard amount > 0 else { return }
                        Task {
                            let place = store.autoLocationTagEnabled
                                ? await LocationService.shared.captureCurrentPlace()
                                : nil
                            let cat = store.suggestedCategory(forTitle: tapMerchant) ?? store.categories.first
                            let tx = AppTransaction(
                                title: tapMerchant.isEmpty ? "Apple Pay Purchase" : tapMerchant,
                                amount: amount,
                                type: .expense,
                                categoryId: cat?.id ?? UUID(),
                                date: Date(),
                                locationName: place?.name,
                                latitude: place?.latitude,
                                longitude: place?.longitude,
                                notes: "Apple Pay Tap",
                                isRecurring: false,
                                paymentMethod: .applePay,
                                cardId: selectedCardForTap?.id,
                                sourceChannel: .applePay
                            )
                            store.addTransaction(tx)
                            showingApplePayQuickCharge = false
                        }
                    }
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }

    private func copyToClipboard(_ text: String) {
        #if canImport(UIKit) && !os(tvOS)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

struct AddEditWalletCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    var cardToEdit: WalletCard?

    @State private var nickname = ""
    @State private var issuer = ""
    @State private var network: CardNetwork = .visa
    @State private var last4 = ""
    @State private var isCredit = true
    @State private var creditLimit = "3000"
    @State private var currentBalance = "0"
    @State private var overdraft = "0"
    @State private var apr = "20.99"
    @State private var cashback = "2.0"
    @State private var isApplePayLinked = true
    @State private var dueDay = 15

    var body: some View {
        NavigationStack {
            Form {
                Section("Card Details") {
                    TextField("Nickname (e.g. Royal Visa)", text: $nickname)
                    TextField("Bank / Issuer (e.g. RBC, Apple)", text: $issuer)
                    Picker("Network", selection: $network) {
                        ForEach(CardNetwork.allCases) { net in
                            Label(H2L10n.t(net.rawValue), systemImage: net.iconName).tag(net)
                        }
                    }
                    TextField("Last 4 Digits", text: $last4)
                        .h2DecimalKeyboard()
                    Toggle("Credit Card (Uncheck for Debit/Cash)", isOn: $isCredit)
                        .tint(store.activeAccent.primary)
                    Toggle("Linked to Apple Pay", isOn: $isApplePayLinked)
                        .tint(store.activeAccent.primary)
                }

                Section("Balances & Rewards") {
                    AmountRow(isCredit ? "Balance owed" : "Cash balance", text: $currentBalance)
                    if isCredit {
                        AmountRow("Credit limit", text: $creditLimit)
                        AmountRow("Interest rate (APR %)", text: $apr)
                        Stepper(value: $dueDay, in: 1...31) { Pair("Payment due day", "\(dueDay)") }
                    } else {
                        AmountRow("Overdraft limit", text: $overdraft)
                    }
                    AmountRow("Cashback (%)", text: $cashback)
                }
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(cardToEdit == nil ? "Add Wallet Card" : "Edit Wallet Card")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(cardToEdit == nil ? "Add Card" : "Save") {
                        save()
                    }
                    .disabled(nickname.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let card = cardToEdit {
                    nickname = card.nickname
                    issuer = card.issuer
                    network = card.network
                    last4 = card.last4
                    isCredit = card.isCredit
                    creditLimit = String(format: "%.2f", card.creditLimit)
                    currentBalance = String(format: "%.2f", card.currentBalance)
                    overdraft = String(format: "%.2f", card.overdraftLimit ?? 0)
                    apr = String(format: "%.2f", card.apr)
                    cashback = String(format: "%.1f", card.cashbackPercent)
                    isApplePayLinked = card.isApplePayLinked
                    dueDay = card.dueDayOfMonth
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }

    private func save() {
        // An overdrawn account keeps its minus sign.
        let sign: Double = currentBalance.trimmingCharacters(in: .whitespaces).hasPrefix("-") ? -1 : 1
        let balance = HalalMath.amount(currentBalance.replacingOccurrences(of: "-", with: "")) ?? 0
        var updated = WalletCard(
            id: cardToEdit?.id ?? UUID(),
            nickname: nickname.trimmingCharacters(in: .whitespaces),
            issuer: issuer.isEmpty ? network.rawValue : issuer,
            network: network,
            last4: String(last4.filter(\.isNumber).suffix(4)).isEmpty ? "0000" : String(last4.filter(\.isNumber).suffix(4)),
            isCredit: isCredit,
            creditLimit: HalalMath.amount(creditLimit) ?? 0,
            currentBalance: balance * sign,
            apr: HalalMath.amount(apr) ?? 0,
            cashbackPercent: HalalMath.amount(cashback) ?? 0,
            isApplePayLinked: isApplePayLinked,
            colorStartHex: cardToEdit?.colorStartHex ?? "7C3AED",
            colorEndHex: cardToEdit?.colorEndHex ?? "140726",
            dueDayOfMonth: dueDay
        )
        updated.overdraftLimit = isCredit ? nil : HalalMath.amount(overdraft)
        if cardToEdit != nil {
            store.updateCard(updated)
        } else {
            store.addCard(updated)
        }
        dismiss()
    }
}

struct ConnectBankSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    var onConnected: (BankConnection, Bool) -> Void

    /// Starting values for the form. Account details start blank so no sample numbers can be saved,
    /// and the immediate feed pull is off until the user opts in with a real feed URL.
    enum FormDefaults {
        static let accountMask = ""
        static let currentBalance = ""
        static let pullFeedImmediately = false
    }

    /// The immediate pull only runs when it was requested *and* a usable feed URL was entered.
    static func shouldPullFeedImmediately(requested: Bool, endpointURLString: String) -> Bool {
        requested && BankFeedService.isValidFeedURL(endpointURLString)
    }

    @State private var selectedPreset: BankDirectoryPreset = BankDirectoryPreset.presets[0]
    @State private var customBankName = ""
    @State private var accountNickname = "Primary Checking"
    @State private var accountType: BankAccountType = .checking
    @State private var accountMask = FormDefaults.accountMask
    @State private var provider: BankConnectionProvider = BankDirectoryPreset.presets[0].defaultProvider
    @State private var currentBalance = FormDefaults.currentBalance
    @State private var endpointURLString = ""
    @State private var syncInitialBatch = FormDefaults.pullFeedImmediately
    @State private var alsoCreateWalletCard = true

    private var hasValidFeedURL: Bool {
        BankFeedService.isValidFeedURL(endpointURLString)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Select Bank or Institution") {
                    Picker("Bank", selection: $selectedPreset) {
                        ForEach(BankDirectoryPreset.presets) { preset in
                            Text("\(preset.name) (\(preset.region))").tag(preset)
                        }
                    }

                    if selectedPreset.name.contains("Custom") {
                        TextField("Bank / Institution Name", text: $customBankName)
                    }

                    Picker("Connection Rail", selection: $provider) {
                        ForEach(BankConnectionProvider.allCases) { item in
                            Label(H2L10n.t(item.rawValue), systemImage: item.iconName).tag(item)
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section("Account Details") {
                    TextField("Account Nickname", text: $accountNickname)
                    Picker("Account Type", selection: $accountType) {
                        ForEach(BankAccountType.allCases) { type in
                            Text(H2L10n.t(type.rawValue)).tag(type)
                        }
                    }
                    TextField("Last 4 Digits", text: $accountMask)
                        .h2DecimalKeyboard()
                    TextField("Current Balance (\(selectedPreset.defaultCurrency))", text: $currentBalance)
                        .h2DecimalKeyboard()
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    TextField("https://your-bank-bridge.example/transactions.json", text: $endpointURLString)
                        .autocorrectionDisabled()
                        .h2URLKeyboard()
                    Toggle("Pull Enriched Bank Feed Immediately", isOn: $syncInitialBatch)
                        .tint(.cyan)
                        .disabled(!hasValidFeedURL)
                    Toggle("Also Mirror Account in Wallet Cards", isOn: $alsoCreateWalletCard)
                        .tint(store.activeAccent.primary)
                } header: {
                    Text("Live Open Banking Webhook (Optional)")
                } footer: {
                    Text(hasValidFeedURL
                         ? "Transactions are pulled from this URL. Nothing is added if the request fails."
                         : "Enter an http(s) feed URL to enable pulling transactions. Without one, import a CSV, OFX or QFX statement instead.")
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section("What Direct Bank Sync Captures") {
                    Label("Full bank statement descriptors & reference IDs", systemImage: "text.alignleft")
                        .font(.caption)
                    Label("Merchant Category Codes (MCC) & recurring bills", systemImage: "tag.fill")
                        .font(.caption)
                    Label("Posted vs. Pending clearing status & running balance", systemImage: "checkmark.seal.fill")
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .h2InteractiveKeyboardDismiss()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Connect Bank Account")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Connect") {
                        connect()
                    }
                    .fontWeight(.bold)
                }
            }
            .onChange(of: selectedPreset) { _, newValue in
                provider = newValue.defaultProvider
            }
            .onChange(of: endpointURLString) { _, newValue in
                if !BankFeedService.isValidFeedURL(newValue) {
                    syncInitialBatch = false
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }

    private func connect() {
        let resolvedName: String
        if selectedPreset.name.contains("Custom"),
           !customBankName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            resolvedName = customBankName.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            resolvedName = selectedPreset.name
        }

        let maskDigits = String(accountMask.filter(\.isNumber).suffix(4))
        let connection = BankConnection(
            institutionName: resolvedName,
            accountNickname: accountNickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? resolvedName : accountNickname,
            accountType: accountType,
            accountMask: maskDigits.isEmpty ? "0000" : maskDigits,
            provider: provider,
            currencyCode: store.activeProfile?.currency.rawValue ?? selectedPreset.defaultCurrency,
            currentBalance: Double(currentBalance) ?? 0.0,
            routingHint: selectedPreset.swiftOrRoutingHint,
            endpointURLString: endpointURLString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : endpointURLString.trimmingCharacters(in: .whitespacesAndNewlines),
            lastSyncedAt: nil,
            isAutoSyncEnabled: true,
            accentHex: selectedPreset.accentHex
        )

        store.addBankConnection(connection, alsoCreateWalletCard: alsoCreateWalletCard)
        onConnected(connection, Self.shouldPullFeedImmediately(requested: syncInitialBatch, endpointURLString: endpointURLString))
        dismiss()
    }
}
