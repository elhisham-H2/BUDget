import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct WalletCardsView: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @StateObject private var walletPassService = WalletPassService.shared
    @State private var statementPreview: AppDataStore.StatementImportPreview?
    @State private var bankDetail: BankConnection?
    @State private var bankToEdit: BankConnection?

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
    @State private var showingMailSync = false
    @State private var connectionFeedback: String? = nil
    @State private var selectedPerkCategory: SpendPerkCategory = .groceries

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
                    MoreSection(title: "Connect Apple Pay or a bank") {
                        VStack(spacing: 14) {
                            applePayConnectorCard
                            directBankConnectorCard
                        }
                    }
                    MoreSection(title: "Cashback & card details") { cardAnalyticsSection }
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
        .sheet(item: $bankToEdit) { bank in
            EditBankConnectionSheet(bank: bank)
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
        .sheet(isPresented: $showingMailSync) {
            MailAndAlertSyncView()
                .environmentObject(store)
        }
        .fileImporter(
            isPresented: $showingStatementImporter,
            allowedContentTypes: [.pdf, .commaSeparatedText, .plainText, .data],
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
        BuddyHero(
            label: store.l("Your own money"),
            amount: store.money(store.totalCardCashBalances),
            place: .wallet,
            mood: store.totalCardCashBalances < 0 ? .worried : nil
        ) {
            HStack(spacing: 12) {
                HeroAmount(label: store.l("Card debt"), amount: store.money(store.totalCardCreditDebt), tint: store.totalCardCreditDebt > 0 ? H2Theme.overBudget : .white)
                HeroAmount(label: store.l("Cashback"), amount: store.money(store.estimatedCashbackEarnedThisMonth))
            }
        }
    }

    private var cardCarouselSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(store.l("Your cards"))
                    .h2Heading()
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
                CardStack(cards: store.cards) { cardToEdit = $0 } menu: { card in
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
                    Text("Apple Pay")
                        .h2Heading()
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
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }

            // What Apple Pay Provides
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Label("Amount", systemImage: "dollarsign.circle.fill")
                    Label("Card ••••", systemImage: "creditcard.fill")
                    Label("Live GPS Location", systemImage: "location.fill")
                }
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(store.activeAccent.inkHighlight)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(store.activeAccent.primary.opacity(0.14))
                .clipShape(Capsule())
            }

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
                    Text("Your bank")
                        .h2Heading()
                    Text("\(store.bankConnections.count) connected institution\(store.bankConnections.count == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundStyle(.cyan)
                }

                Spacer()

                Button {
                    showingConnectBank = true
                } label: {
                    Label("Connect Bank", systemImage: "plus")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan.opacity(0.85))
            }

            // What Direct Bank Sync Provides
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Label("Descriptors", systemImage: "text.alignleft")
                    Label("MCC & Status", systemImage: "tag.fill")
                    Label("Running Balance", systemImage: "chart.line.uptrend.xyaxis")
                }
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.cyan)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.cyan.opacity(0.12))
                .clipShape(Capsule())
            }

            Text("Connect KOHO, Scotiabank, RBC, TD, BMO, CIBC, Tangerine, Wealthsimple, Chase, Bank of America, Wells Fargo, Bank Muscat, or custom Open Banking endpoints — import CSV/OFX/QFX/PDF statements or sync directly from bank & e-Transfer email alerts.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button {
                showingMailSync = true
            } label: {
                Label("Sync Gmail / Apple Mail & Bank Alerts", systemImage: "envelope.badge.shield.half.filled")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)
            .tint(.cyan)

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
                            .font(.system(size: 14, weight: .bold, design: .rounded))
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
                            .font(.system(size: 14, weight: .bold, design: .rounded))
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
                                        .font(.system(size: 13))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(bank.currentBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: SupportedCurrency(rawValue: bank.currencyCode).localeIdentifier))
                                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                        .monospacedDigit()
                                        .foregroundStyle(bank.accountType.isCreditLiability || bank.currentBalance < 0 ? H2Theme.overBudget : .green)
                                    if let syncedAt = bank.lastSyncedAt {
                                        Text("Synced \(syncedAt.formatted(.relative(presentation: .named)))")
                                            .font(.system(size: 12))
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
                                            .font(.system(size: 13, weight: .bold, design: .rounded))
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
                                        .font(.system(size: 13, weight: .bold, design: .rounded))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .tint(store.activeAccent.inkHighlight)

                                Button {
                                    bankToEdit = bank
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 13, weight: .bold))
                                }
                                .buttonStyle(.bordered)
                                .tint(store.activeAccent.inkHighlight)
                                .accessibilityLabel(store.l("Edit"))

                                Button {
                                    bankDetail = bank
                                } label: {
                                    Image(systemName: "info.circle")
                                        .font(.system(size: 13, weight: .bold))
                                }
                                .buttonStyle(.bordered)
                                .tint(.cyan)

                                Button(role: .destructive) {
                                    store.deleteBankConnection(id: bank.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 13, weight: .bold))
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
            if !store.cards.isEmpty {
                bestCardToSwipeCard
            }

            Text("Card utilization & rewards")
                .h2Heading()

            ForEach(store.cards) { card in
                VStack(alignment: .leading, spacing: 8) {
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

                    if !card.isCredit, let limit = card.overdraftLimit, limit > 0 {
                        let used = card.coverUsed
                        let remaining = card.coverRemaining
                        VStack(alignment: .leading, spacing: 4) {
                            ProgressView(value: min(used / limit, 1.0))
                                .tint(used > limit * 0.85 ? .orange : .cyan)
                            HStack {
                                Text("Cover: \(remaining.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) / \(limit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) left")
                                Spacer()
                                Text("Spendable: \(card.available.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                    .foregroundStyle(.green)
                            }
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        }
                    } else if card.isCredit && card.creditLimit > 0 {
                        VStack(alignment: .leading, spacing: 4) {
                            ProgressView(value: card.utilization)
                                .tint(card.utilization > 0.85 ? .red : store.activeAccent.inkHighlight)
                            HStack {
                                Text("Used \(Int((card.utilization * 100).rounded()))%")
                                Spacer()
                                Text("Available: \(card.available.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                    .foregroundStyle(.green)
                            }
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        }
                    }

                    if card.rewardsPoints > 0 || card.cashbackAvailable > 0 {
                        HStack(spacing: 10) {
                            if card.rewardsPoints > 0 {
                                Label("\(card.rewardsPoints) pts", systemImage: "star.fill")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.yellow)
                            }
                            if card.cashbackAvailable > 0 {
                                Label("Cashback \(card.cashbackAvailable.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))", systemImage: "sparkles")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                }
                .padding(12)
                .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent, glow: 0.1)
            }
        }
    }

    private var bestCardToSwipeCard: some View {
        let ranked = CardRewardsOptimizer.rankCards(for: selectedPerkCategory, in: store.cards)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.l("Best Card to Swipe"), systemImage: "sparkles")
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(.white)
                Spacer()
                if let top = ranked.first {
                    Text(String(format: "%.1f%%", top.effectiveRate))
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.2), in: Capsule())
                        .foregroundStyle(.green)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(SpendPerkCategory.allCases) { cat in
                        let selected = selectedPerkCategory == cat
                        Button {
                            H2Haptic.tap()
                            selectedPerkCategory = cat
                        } label: {
                            Label(store.l(cat.shortTitle), systemImage: cat.icon)
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(selected ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let top = ranked.first {
                let startColor = Color(hexString: top.card.colorStartHex) ?? store.activeAccent.primary
                let endColor = Color(hexString: top.card.colorEndHex) ?? store.activeAccent.inkHighlight
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LinearGradient(colors: [startColor, endColor], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 52, height: 34)
                        Text("••\(top.card.last4)")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(top.card.nickname.isEmpty ? top.card.issuer : top.card.nickname)
                            .font(.system(.subheadline, design: .rounded, weight: .heavy))
                            .foregroundStyle(.white)
                        Text(top.reason)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    if top.card.rewardsPoints > 0 {
                        Label("\(top.card.rewardsPoints)", systemImage: "star.fill")
                            .font(.caption2.bold())
                            .foregroundStyle(.yellow)
                    }
                }
                .padding(10)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                if ranked.count > 1 {
                    HStack(spacing: 8) {
                        ForEach(ranked.dropFirst().prefix(2)) { alt in
                            HStack(spacing: 4) {
                                Text(alt.card.nickname.isEmpty ? alt.card.issuer : alt.card.nickname)
                                    .lineLimit(1)
                                Text(String(format: "%.1f%%", alt.effectiveRate))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(H2Theme.obsidianElevated, in: Capsule())
                            .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent, glow: 0.18)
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
    @State private var cashbackAvailable = "0"
    @State private var rewardsPoints = "0"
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
                        AmountRow("Overdraft / KOHO Cover limit", text: $overdraft)
                    }
                    AmountRow("Cashback (%)", text: $cashback)
                    AmountRow("Cashback vault balance", text: $cashbackAvailable)
                    AmountRow("Rewards points (e.g. Scene+)", text: $rewardsPoints)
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
                    cashbackAvailable = card.cashbackAvailable > 0 ? String(format: "%.2f", card.cashbackAvailable) : "0"
                    rewardsPoints = card.rewardsPoints > 0 ? String(card.rewardsPoints) : "0"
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
        let updated = WalletCard(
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
            dueDayOfMonth: dueDay,
            overdraftLimit: isCredit ? nil : HalalMath.amount(overdraft),
            rewardsPoints: Int(rewardsPoints.filter(\.isNumber)) ?? 0,
            cashbackAvailable: HalalMath.amount(cashbackAvailable) ?? 0
        )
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

                Section {
                    Button {
                        addStarterKohoAndScotia()
                    } label: {
                        Label("Add KOHO + Scotiabank Starter Accounts", systemImage: "bolt.badge.plus")
                            .fontWeight(.semibold)
                    }
                    .tint(store.activeAccent.inkHighlight)
                } header: {
                    Text("Quick Starter Setup (Optional)")
                } footer: {
                    Text("Creates editable $0 KOHO Spendable+Cover and Scotiabank Checking/Credit connections with blank balances so you can fill in your own numbers or sync via Mail Alerts.")
                }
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

    private func addStarterKohoAndScotia() {
        let currency = store.activeProfile?.currency.rawValue ?? "CAD"
        let koho = BankConnection(
            institutionName: "KOHO",
            accountNickname: "KOHO Spendable + Cover",
            accountType: .checking,
            accountMask: "0000",
            provider: .openBanking,
            currencyCode: currency,
            currentBalance: 0,
            routingHint: "KOHO",
            lastSyncedAt: nil,
            isAutoSyncEnabled: true,
            accentHex: "2B2BFF"
        )
        let scotiaCheck = BankConnection(
            institutionName: "Scotiabank",
            accountNickname: "Scotiabank Chequing",
            accountType: .checking,
            accountMask: "0000",
            provider: .flinksCanada,
            currencyCode: currency,
            currentBalance: 0,
            routingHint: "NOSCCATT",
            lastSyncedAt: nil,
            isAutoSyncEnabled: true,
            accentHex: "E11D48"
        )
        let scotiaCard = BankConnection(
            institutionName: "Scotiabank",
            accountNickname: "Scotiabank Scene+ Visa",
            accountType: .credit,
            accountMask: "0000",
            provider: .flinksCanada,
            currencyCode: currency,
            currentBalance: 0,
            routingHint: "NOSCCATT",
            lastSyncedAt: nil,
            isAutoSyncEnabled: true,
            accentHex: "B91C1C"
        )
        store.addBankConnection(koho, alsoCreateWalletCard: true)
        store.addBankConnection(scotiaCheck, alsoCreateWalletCard: true)
        store.addBankConnection(scotiaCard, alsoCreateWalletCard: true)
        onConnected(koho, false)
        dismiss()
    }
}
struct EditBankConnectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    let bank: BankConnection

    @State private var institutionName: String
    @State private var accountNickname: String
    @State private var accountType: BankAccountType
    @State private var accountMask: String
    @State private var provider: BankConnectionProvider
    @State private var currentBalance: String
    @State private var endpointURLString: String
    @State private var isAutoSyncEnabled: Bool

    init(bank: BankConnection) {
        self.bank = bank
        _institutionName = State(initialValue: bank.institutionName)
        _accountNickname = State(initialValue: bank.accountNickname)
        _accountType = State(initialValue: bank.accountType)
        _accountMask = State(initialValue: bank.accountMask)
        _provider = State(initialValue: bank.provider)
        _currentBalance = State(initialValue: String(format: "%.2f", bank.currentBalance))
        _endpointURLString = State(initialValue: bank.endpointURLString ?? "")
        _isAutoSyncEnabled = State(initialValue: bank.isAutoSyncEnabled)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Account Details") {
                    TextField("Bank / Institution Name", text: $institutionName)
                    TextField("Account Nickname", text: $accountNickname)
                    Picker("Account Type", selection: $accountType) {
                        ForEach(BankAccountType.allCases) { type in
                            Text(H2L10n.t(type.rawValue)).tag(type)
                        }
                    }
                    Picker("Connection Rail", selection: $provider) {
                        ForEach(BankConnectionProvider.allCases) { item in
                            Label(H2L10n.t(item.rawValue), systemImage: item.iconName).tag(item)
                        }
                    }
                    TextField("Last 4 Digits", text: $accountMask)
                        .h2DecimalKeyboard()
                    TextField("Current Balance (\(bank.currencyCode))", text: $currentBalance)
                        .h2DecimalKeyboard()
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section("Live Open Banking Webhook (Optional)") {
                    TextField("https://your-bank-bridge.example/transactions.json", text: $endpointURLString)
                        .autocorrectionDisabled()
                        .h2URLKeyboard()
                    Toggle("Auto-sync", isOn: $isAutoSyncEnabled)
                        .tint(.cyan)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    Button("Delete", role: .destructive) {
                        store.deleteBankConnection(id: bank.id)
                        dismiss()
                    }
                    .frame(maxWidth: .infinity)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .h2InteractiveKeyboardDismiss()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Edit Bank Account")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var updated = store.bankConnections.first(where: { $0.id == bank.id }) ?? bank
                        let trimmedInstitution = institutionName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let trimmedNickname = accountNickname.trimmingCharacters(in: .whitespacesAndNewlines)
                        let maskDigits = String(accountMask.filter(\.isNumber).suffix(4))
                        let trimmedURL = endpointURLString.trimmingCharacters(in: .whitespacesAndNewlines)
                        let trimmedBalance = currentBalance.trimmingCharacters(in: .whitespacesAndNewlines)
                        let sign: Double = trimmedBalance.hasPrefix("-") ? -1 : 1
                        let unsignedVal = AppDataStore.parseIncomingAmount(trimmedBalance.replacingOccurrences(of: "-", with: ""))
                            ?? HalalMath.amount(trimmedBalance.replacingOccurrences(of: "-", with: ""))
                            ?? abs(updated.currentBalance)

                        updated.institutionName = trimmedInstitution.isEmpty ? updated.institutionName : trimmedInstitution
                        updated.accountNickname = trimmedNickname.isEmpty ? updated.institutionName : trimmedNickname
                        updated.accountType = accountType
                        updated.provider = provider
                        updated.accountMask = maskDigits.isEmpty ? updated.accountMask : maskDigits
                        updated.currentBalance = unsignedVal * sign
                        updated.endpointURLString = trimmedURL.isEmpty ? nil : trimmedURL
                        updated.isAutoSyncEnabled = isAutoSyncEnabled
                        store.updateBankConnection(updated)
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(institutionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }
}

