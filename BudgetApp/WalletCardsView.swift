import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
#if canImport(PassKit)
import PassKit
#endif

struct WalletCardsView: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @StateObject private var walletPassService = WalletPassService.shared
    @ObservedObject private var vault = SecureVaultStore.shared
    var onOpenPasses: (() -> Void)? = nil

    @State private var statementPreview: AppDataStore.StatementImportPreview?
    @State private var bankDetail: BankConnection?
    @State private var bankToEdit: BankConnection?

    @State private var searchText = ""
    @State private var showingReorganizeSheet = false
    @State private var showingReorderPasses = false
    @AppStorage("h2_vault_sort_mode_v1") private var passSortMode: VaultSortMode = .mostUsed
    @State private var viewingCard: WalletCard?
    @State private var showingAddCard = false
    @State private var cardToEdit: WalletCard?
    @State private var editingPass: VaultItem?
    @State private var viewingPass: VaultItem?
    @State private var importingPasses = false
    @State private var showingStocardPicker = false
    @State private var showingApplePayQuickCharge = false
    @State private var selectedCardForTap: WalletCard?
    @State private var tapAmountString = "8.50"
    @State private var tapMerchant = "Corner Cafe"
    @StateObject private var walletPresenter = AppleWalletPassPresenter()

    // Bank Connections & Statement Importer State
    @State private var showingConnectBank = false
    @State private var syncingBankId: UUID? = nil
    @State private var bankToImportFor: UUID? = nil
    @State private var showingStatementImporter = false
    @State private var showingMailSync = false
    @State private var connectionFeedback: String? = nil
    @State private var selectedPerkCategory: SpendPerkCategory = .groceries

    private var filteredCards: [WalletCard] {
        store.displayedCards(matching: searchText)
    }

    private var filteredBanks: [BankConnection] {
        store.displayedBankConnections(matching: searchText)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                walletSearchAndReorderBar

                H2Columns(spacing: 18) {
                    // Wallet Summary Strip
                    walletSummaryHeader

                    // Interactive Royal Purple Card Stack
                    cardCarouselSection

                    // Quick Passes & Loyalty Points Shelf
                    passesAndPointsShelf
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
        .sheet(isPresented: $showingReorganizeSheet) {
            ReorganizeWalletsAndCardsSheet()
                .environmentObject(store)
        }
        .sheet(item: $viewingCard) { card in
            WalletCardDetailSheet(cardId: card.id) { toEdit in
                viewingCard = nil
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    cardToEdit = toEdit
                }
            } onQuickCharge: { targetCard in
                viewingCard = nil
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    selectedCardForTap = targetCard
                    showingApplePayQuickCharge = true
                }
            }
            .environmentObject(store)
        }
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
        .sheet(item: $editingPass) { item in
            VaultItemEditor(item: item)
                .h2Sheet(store)
        }
        .sheet(item: $viewingPass) { item in
            VaultItemDetailView(itemId: item.id) { toEdit in
                viewingPass = nil
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    editingPass = toEdit
                }
            }
            .h2Sheet(store)
        }
        .sheet(isPresented: $showingReorderPasses) {
            VaultReorderSheet(sortMode: $passSortMode, passesOnly: true)
                .h2Sheet(store)
        }
        .sheet(isPresented: $showingStocardPicker) {
            StocardQuickAddSheet { saved in
                viewingPass = saved
            }
            .h2Sheet(store)
        }
        .modifier(PassImporter(isPresented: $importingPasses))
        .appleWalletPresenter(walletPresenter)
        .onAppear { vault.loadOpenItems() }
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

    private var walletSearchAndReorderBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(store.l("Search cards, wallets, banks, or last 4..."), text: $searchText)
                    .h2Autocap(.never)
                    .autocorrectionDisabled()
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)

            HStack(spacing: 8) {
                Menu {
                    ForEach(WalletSortMode.allCases) { mode in
                        Button {
                            H2Haptic.tap()
                            withAnimation(.snappy) { store.walletCardSortMode = mode }
                        } label: {
                            Label(store.l(mode.rawValue), systemImage: store.walletCardSortMode == mode ? "checkmark" : mode.icon)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: store.walletCardSortMode.icon)
                        Text(store.l(store.walletCardSortMode.rawValue))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(store.activeAccent.primary.opacity(0.22), in: Capsule())
                    .foregroundStyle(store.activeAccent.inkHighlight)
                }

                Button {
                    H2Haptic.tap()
                    showingReorganizeSheet = true
                } label: {
                    Label(store.l("Reorganize"), systemImage: "arrow.up.arrow.down.circle.fill")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(H2Theme.obsidianElevated, in: Capsule())
                        .overlay(Capsule().stroke(H2Theme.subtleStroke, lineWidth: 1))
                        .foregroundStyle(H2Theme.primaryText)
                }
                .buttonStyle(.plain)

                Spacer()

                if !store.cards.isEmpty {
                    Text("\(filteredCards.count)/\(store.cards.count)")
                        .font(.caption2.monospacedDigit().bold())
                        .foregroundStyle(.secondary)
                }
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
                if !store.cards.isEmpty {
                    Button {
                        showingReorganizeSheet = true
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.caption.bold())
                            .padding(8)
                            .background(H2Theme.obsidianElevated, in: Circle())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(store.l("Reorganize cards"))
                }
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
            } else if filteredCards.isEmpty {
                ContentUnavailableView(store.l("No matching cards"), systemImage: "magnifyingglass", description: Text(store.l("Try a different card name, issuer, or last 4 digits.")))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
            } else {
                CardStack(cards: filteredCards) { viewingCard = $0 } menu: { card in
                    Button {
                        viewingCard = card
                    } label: {
                        Label(store.l("View Card Info (Face ID)"), systemImage: NotificationAndSecurityService.biometrySystemImage())
                    }
                    Button {
                        cardToEdit = card
                    } label: {
                        Label(store.l("Customize Look & Edit"), systemImage: "paintpalette.fill")
                    }
                    Button {
                        store.togglePinCard(id: card.id)
                    } label: {
                        Label(card.isPinned ? store.l("Unpin Card") : store.l("Pin to Top"), systemImage: card.isPinned ? "pin.slash" : "pin.fill")
                    }
                    Button {
                        selectedCardForTap = card
                        showingApplePayQuickCharge = true
                    } label: {
                        Label("Quick Charge with Apple Pay", systemImage: "wave.3.right")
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

    private var filteredQuickPasses: [VaultItem] {
        let base = vault.visibleItems.filter { $0.kind == .membership || $0.kind == .giftCard || $0.kind == .ticket }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = query.isEmpty ? base : base.filter {
            $0.title.localizedCaseInsensitiveContains(query)
            || $0.issuer.localizedCaseInsensitiveContains(query)
            || $0.secondaryValue.localizedCaseInsensitiveContains(query)
        }
        return VaultSortMode.sort(matching, mode: passSortMode, customOrderIDs: SecureVaultStore.customOrderIDs())
    }

    private var passesAndPointsShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(store.l("Passes & Points"))
                    .h2Heading()
                Spacer()
                Menu {
                    Picker(store.l("Sort Order"), selection: $passSortMode) {
                        ForEach(VaultSortMode.allCases) { mode in
                            Label(store.l(mode.rawValue), systemImage: mode.icon).tag(mode)
                        }
                    }
                    Divider()
                    Button {
                        H2Haptic.tap()
                        showingReorderPasses = true
                    } label: {
                        Label(store.l("Reorganize Passes"), systemImage: "arrow.up.arrow.down")
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .accessibilityLabel(store.l("Sort or Reorganize Passes"))
                Menu {
                    ForEach(VaultPassPreset.all) { preset in
                        Button {
                            H2Haptic.tap()
                            editingPass = preset.makeVaultItem()
                        } label: {
                            Label("\(preset.emoji) \(preset.title)", systemImage: preset.symbol)
                        }
                    }
                    Divider()
                    Button {
                        H2Haptic.tap()
                        showingStocardPicker = true
                    } label: {
                        Label(store.l("Browse 35+ Brands (Stocard Style)"), systemImage: "square.grid.2x2.fill")
                    }
                    Button {
                        H2Haptic.tap()
                        editingPass = VaultItem(kind: .membership, title: "")
                    } label: {
                        Label(store.l("Custom / Scan Barcode"), systemImage: "barcode.viewfinder")
                    }
                    Button {
                        Task {
                            if !vault.isUnlocked { _ = await vault.unlock() }
                            if vault.isUnlocked { importingPasses = true }
                        }
                    } label: {
                        Label(store.l("Import .pkpass / JSON"), systemImage: "square.and.arrow.down")
                    }
                } label: {
                    Label(store.l("Add Pass"), systemImage: "plus.circle.fill")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }

                if let onOpenPasses {
                    Button {
                        H2Haptic.tap()
                        onOpenPasses()
                    } label: {
                        Text(store.l("See All"))
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(H2Theme.obsidianElevated, in: Capsule())
                            .foregroundStyle(H2Theme.primaryText)
                    }
                    .buttonStyle(.plain)
                }
            }

            if filteredQuickPasses.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.l("Tap a brand to add in 1 second"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(VaultPassPreset.all.prefix(6)) { preset in
                                Button {
                                    H2Haptic.tap()
                                    editingPass = preset.makeVaultItem()
                                } label: {
                                    HStack(spacing: 8) {
                                        Text(preset.emoji).font(.title3)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(preset.title)
                                                .font(.caption.bold())
                                                .lineLimit(1)
                                            Text(preset.badge)
                                                .font(.system(size: 9, weight: .black, design: .rounded))
                                                .opacity(0.85)
                                        }
                                    }
                                    .foregroundStyle(Color(hex: preset.textHex) ?? .white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(
                                        LinearGradient(
                                            colors: [Color(hex: preset.startHex) ?? .purple, Color(hex: preset.endHex) ?? .black],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    )
                                }
                                .buttonStyle(.h2Press)
                            }
                        }
                    }
                }
                .padding(14)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(filteredQuickPasses) { item in
                            let startColor = Color(hex: item.colorHex) ?? store.activeAccent.primary
                            let endColor = Color(hex: item.secondaryColorHex ?? item.colorHex) ?? startColor.opacity(0.75)
                            ZStack(alignment: .bottomTrailing) {
                                Button {
                                    H2Haptic.cardPop()
                                    viewingPass = item
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack(spacing: 6) {
                                            if let emoji = item.customEmoji, !emoji.isEmpty {
                                                Text(emoji).font(.title3)
                                            } else {
                                                Image(systemName: item.customIcon ?? item.kind.icon)
                                                    .font(.subheadline.bold())
                                            }
                                            Spacer()
                                            if let badge = item.tierBadge, !badge.isEmpty {
                                                Text(badge.uppercased())
                                                    .font(.system(size: 9, weight: .black, design: .rounded))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(.white.opacity(0.22), in: Capsule())
                                            }
                                            if item.isFavorite {
                                                Image(systemName: "star.fill")
                                                    .font(.caption2.bold())
                                            }
                                        }
                                        Spacer(minLength: 2)
                                        Text(item.title.isEmpty ? store.l(item.kind.rawValue) : item.title)
                                            .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                            .lineLimit(1)
                                        Text(item.secondaryValue.isEmpty ? (item.maskedNumber.isEmpty ? store.l(item.kind.rawValue) : item.maskedNumber) : item.secondaryValue)
                                            .font(.caption2.bold())
                                            .opacity(0.9)
                                            .lineLimit(1)
                                            .padding(.trailing, 30)
                                    }
                                    .foregroundStyle(item.effectiveTextColor)
                                    .padding(12)
                                    .frame(width: 164, height: 106, alignment: .leading)
                                    .background(
                                        LinearGradient(colors: [startColor, endColor], startPoint: .topLeading, endPoint: .bottomTrailing),
                                        in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                                            .stroke(.white.opacity(0.22), lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.h2Press)
                                .contextMenu {
                                    Button {
                                        H2Haptic.cardPop()
                                        viewingPass = item
                                    } label: {
                                        Label(store.l("Show Barcode"), systemImage: "barcode.viewfinder")
                                    }
                                    Button {
                                        walletPresenter.presentAddToAppleWallet(for: item)
                                    } label: {
                                        Label(store.l("Add to Apple Wallet"), systemImage: "wallet.pass.fill")
                                    }
                                    if !(item.barcodeValue.isEmpty && item.number.isEmpty) {
                                        Button {
                                            #if canImport(UIKit) && !os(tvOS)
                                            UIPasteboard.general.string = item.barcodeValue.isEmpty ? item.number : item.barcodeValue
                                            #endif
                                            H2Haptic.doubleTap()
                                        } label: {
                                            Label(store.l("Copy Number"), systemImage: "doc.on.doc")
                                        }
                                    }
                                }

                                Button {
                                    walletPresenter.presentAddToAppleWallet(for: item)
                                } label: {
                                    Image(systemName: "wallet.pass.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 28, height: 28)
                                        .background(.black.opacity(0.86), in: Circle())
                                        .overlay(Circle().stroke(.white.opacity(0.32), lineWidth: 1))
                                }
                                .buttonStyle(.h2Press)
                                .padding(8)
                                .accessibilityLabel(store.l("Add to Apple Wallet"))
                            }
                        }
                    }
                    .padding(.vertical, 2)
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
            } else if filteredBanks.isEmpty {
                Text(store.l("No connected banks match your search."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            } else {
                HStack {
                    Text(store.l("Wallets & Accounts"))
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Menu {
                        ForEach(WalletSortMode.allCases) { mode in
                            Button {
                                store.bankSortMode = mode
                            } label: {
                                Label(store.l(mode.rawValue), systemImage: store.bankSortMode == mode ? "checkmark" : mode.icon)
                            }
                        }
                    } label: {
                        Label(store.l(store.bankSortMode.rawValue), systemImage: store.bankSortMode.icon)
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.cyan.opacity(0.14), in: Capsule())
                            .foregroundStyle(.cyan)
                    }
                    Button {
                        showingReorganizeSheet = true
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.caption2.bold())
                            .padding(5)
                            .background(Color.cyan.opacity(0.14), in: Circle())
                            .foregroundStyle(.cyan)
                    }
                    .buttonStyle(.plain)
                }

                VStack(spacing: 10) {
                    ForEach(filteredBanks) { bank in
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

            HStack {
                Text("Card utilization & rewards")
                    .h2Heading()
                Spacer()
                if !filteredCards.isEmpty {
                    Text(store.l("Tap card for info"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            ForEach(filteredCards) { card in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        Group {
                            if let emoji = card.customEmoji, !emoji.isEmpty {
                                Text(emoji)
                                    .font(.title3)
                            } else {
                                Image(systemName: card.resolvedSymbolName)
                                    .font(.title3)
                                    .foregroundStyle(card.effectiveTextColor)
                            }
                        }
                        .frame(width: 38, height: 38)
                        .background(card.gradient)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                if card.isPinned {
                                    Image(systemName: "pin.fill")
                                        .font(.caption2)
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                }
                                Text("\(card.nickname) (••\(card.last4))")
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(H2Theme.primaryText)
                                if let tag = card.accentTagText, !tag.isEmpty {
                                    Text(tag)
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(store.activeAccent.primary.opacity(0.18), in: Capsule())
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                }
                            }
                            Text(card.isCredit ? "APR \(String(format: "%.2f", card.apr))% • Due Day \(card.dueDayOfMonth)" : "\(card.network.rawValue) • \(String(format: "%.1f", card.cashbackPercent))% rewards")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            viewingCard = card
                        } label: {
                            Image(systemName: NotificationAndSecurityService.biometrySystemImage())
                                .font(.caption.bold())
                        }
                        .buttonStyle(.bordered)
                        .tint(store.activeAccent.inkHighlight)
                        .accessibilityLabel(store.l("View Card Info"))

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
    @State private var isPinned = false
    @State private var dueDay = 15

    // Annual Fee & Perks Value Tracker
    @State private var annualFeeText = "0"
    @State private var annualCreditsUsedText = "0"
    @State private var annualCreditsTotalText = "0"
    @State private var perksNotes = ""

    // Card Visual Customization
    @State private var colorStartHex = "7C3AED"
    @State private var colorEndHex = "1E0B38"
    @State private var finishStyle: CardVisualFinish = .gloss
    @State private var customIcon: String = ""
    @State private var customEmoji: String = ""
    @State private var accentTagText: String = ""
    @State private var textStyleHex: String = "FFFFFF"
    @State private var fontStyle: CardFontStyle = .rounded
    @State private var chipStyle: CardChipStyle = .goldEMV

    // Full Card Details (sensitive numbers encrypted locally in Keychain via CardSecretVault)
    @State private var cardholderName = ""
    @State private var fullCardNumber = ""
    @State private var expiryMonthText = ""
    @State private var expiryYearText = ""
    @State private var cvvText = ""
    @State private var pinText = ""
    @State private var billingPostalCode = ""
    @State private var supportPhone = ""
    @State private var notes = ""

    private var livePreviewCard: WalletCard {
        let bal = HalalMath.amount(currentBalance.replacingOccurrences(of: "-", with: "")) ?? 0
        let sign: Double = currentBalance.trimmingCharacters(in: .whitespaces).hasPrefix("-") ? -1 : 1
        return WalletCard(
            id: cardToEdit?.id ?? UUID(),
            nickname: nickname.trimmingCharacters(in: .whitespaces).isEmpty ? store.l("My Card") : nickname.trimmingCharacters(in: .whitespaces),
            issuer: issuer.trimmingCharacters(in: .whitespaces).isEmpty ? network.rawValue : issuer.trimmingCharacters(in: .whitespaces),
            network: network,
            last4: last4.isEmpty ? "8888" : String(last4.filter(\.isNumber).suffix(4)),
            isCredit: isCredit,
            creditLimit: HalalMath.amount(creditLimit) ?? 0,
            currentBalance: bal * sign,
            apr: HalalMath.amount(apr) ?? 0,
            cashbackPercent: HalalMath.amount(cashback) ?? 0,
            isApplePayLinked: isApplePayLinked,
            colorStartHex: colorStartHex,
            colorEndHex: colorEndHex,
            dueDayOfMonth: dueDay,
            overdraftLimit: isCredit ? nil : HalalMath.amount(overdraft),
            rewardsPoints: Int(rewardsPoints.filter(\.isNumber)) ?? 0,
            cashbackAvailable: HalalMath.amount(cashbackAvailable) ?? 0,
            cardholderName: cardholderName.isEmpty ? nil : cardholderName,
            expiryMonth: Int(expiryMonthText),
            expiryYear: Int(expiryYearText),
            isPinned: isPinned,
            finishStyle: finishStyle,
            customIcon: customIcon.isEmpty ? nil : customIcon,
            customEmoji: customEmoji.isEmpty ? nil : customEmoji,
            accentTagText: accentTagText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : accentTagText.trimmingCharacters(in: .whitespacesAndNewlines),
            textStyleHex: textStyleHex,
            fontStyle: fontStyle,
            chipStyle: chipStyle,
            annualFee: HalalMath.amount(annualFeeText) ?? 0,
            annualCreditsUsed: HalalMath.amount(annualCreditsUsedText) ?? 0,
            annualCreditsTotal: HalalMath.amount(annualCreditsTotalText) ?? 0,
            perksNotes: perksNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : perksNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                previewSection
                customizeCardLookSection
                cardDetailsSection
                secureCardInfoSection
                balancesAndRewardsSection
                perksAndAnnualFeeSection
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
            .onAppear { populateInitialValuesIfEditing() }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }

    @ViewBuilder
    private var previewSection: some View {
        Section {
            WalletCardSurfaceView(
                card: livePreviewCard,
                compact: false,
                formattedBalance: store.money(livePreviewCard.isCredit ? livePreviewCard.currentBalance : livePreviewCard.available)
            )
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private var customizeCardLookSection: some View {
        Section {
            presetPickerRow

            HStack(spacing: 14) {
                ColorPicker(store.l("Primary Color"), selection: Binding(
                    get: { Color(hex: colorStartHex) ?? .purple },
                    set: { colorStartHex = $0.toHex() ?? colorStartHex }
                ), supportsOpacity: false)
                ColorPicker(store.l("End Color"), selection: Binding(
                    get: { Color(hex: colorEndHex) ?? .black },
                    set: { colorEndHex = $0.toHex() ?? colorEndHex }
                ), supportsOpacity: false)
            }

            Picker(store.l("Card Finish"), selection: $finishStyle) {
                ForEach(CardVisualFinish.allCases) { finish in
                    Label(store.l(finish.rawValue), systemImage: finish.icon).tag(finish)
                }
            }

            Picker(store.l("Card Font"), selection: $fontStyle) {
                ForEach(CardFontStyle.allCases) { style in
                    Label(store.l(style.rawValue), systemImage: style.icon).tag(style)
                }
            }

            Picker(store.l("EMV Chip"), selection: $chipStyle) {
                ForEach(CardChipStyle.allCases) { chip in
                    Label(store.l(chip.rawValue), systemImage: chip.icon).tag(chip)
                }
            }

            foilInkPicker

            TextField(store.l("Card Tag Badge (e.g. PRIMARY, TRAVEL, VIP)"), text: $accentTagText)
                .h2Autocap(.characters)

            emojiAndSymbolPicker
        } header: {
            Text(store.l("Customize Card Look"))
        }
    }

    @ViewBuilder
    private var presetPickerRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(CardDesignPreset.presets) { preset in
                    presetTile(preset)
                }
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private func presetTile(_ preset: CardDesignPreset) -> some View {
        let isSelected = colorStartHex.uppercased() == preset.startHex && colorEndHex.uppercased() == preset.endHex && finishStyle == preset.finish
        Button {
            H2Haptic.tap()
            withAnimation(.snappy) {
                colorStartHex = preset.startHex
                colorEndHex = preset.endHex
                finishStyle = preset.finish
                textStyleHex = preset.textHex
            }
        } label: {
            VStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color(hex: preset.startHex) ?? .purple, Color(hex: preset.endHex) ?? .black],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 62, height: 40)
                    .overlay {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isSelected ? .white : .white.opacity(0.2), lineWidth: isSelected ? 2 : 1)
                    )
                Text(store.l(preset.name))
                    .font(.caption2.bold())
                    .foregroundStyle(isSelected ? store.activeAccent.inkHighlight : .secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }

    private static let foilInkSwatches: [(name: String, hex: String)] = [
        ("White", "FFFFFF"),
        ("Gold Foil", "FDE68A"),
        ("Platinum", "E2E8F0"),
        ("Rose Foil", "FBCFE8"),
        ("Mint Foil", "A7F3D0"),
        ("Sky Ice", "BAE6FD"),
        ("Copper", "FDBA74"),
        ("Obsidian", "0F172A")
    ]

    @ViewBuilder
    private var foilInkPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(store.l("Foil Text Ink"))
                .font(.subheadline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Self.foilInkSwatches, id: \.hex) { swatch in
                        let selected = textStyleHex.uppercased() == swatch.hex
                        Button {
                            H2Haptic.tap()
                            textStyleHex = swatch.hex
                        } label: {
                            Circle()
                                .fill(Color(hex: swatch.hex) ?? .white)
                                .frame(width: 26, height: 26)
                                .overlay(Circle().stroke(selected ? store.activeAccent.inkHighlight : .gray.opacity(0.5), lineWidth: selected ? 2.5 : 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(store.l(swatch.name))
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    @ViewBuilder
    private var emojiAndSymbolPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(store.l("Custom Icon / Emoji"))
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Spacer()
                if !customIcon.isEmpty || !customEmoji.isEmpty {
                    Button(store.l("Reset")) {
                        customIcon = ""
                        customEmoji = ""
                    }
                    .font(.caption.bold())
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CardDesignPreset.emojiChoices, id: \.self) { emoji in
                        let selected = customEmoji == emoji
                        Button {
                            customEmoji = selected ? "" : emoji
                            if !customEmoji.isEmpty { customIcon = "" }
                        } label: {
                            Text(emoji)
                                .font(.title3)
                                .frame(width: 38, height: 38)
                                .background(selected ? store.activeAccent.primary.opacity(0.35) : H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(selected ? store.activeAccent.inkHighlight : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CardDesignPreset.symbolChoices, id: \.self) { symbol in
                        let selected = customIcon == symbol && customEmoji.isEmpty
                        Button {
                            customIcon = selected ? "" : symbol
                            customEmoji = ""
                        } label: {
                            Image(systemName: symbol)
                                .font(.subheadline.bold())
                                .foregroundStyle(selected ? .white : .secondary)
                                .frame(width: 38, height: 38)
                                .background(selected ? store.activeAccent.primary : H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var cardDetailsSection: some View {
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
            Toggle(store.l("Pin to Top of Wallet"), isOn: $isPinned)
                .tint(store.activeAccent.primary)
        }
    }

    @ViewBuilder
    private var secureCardInfoSection: some View {
        Section {
            TextField(store.l("Cardholder Name"), text: $cardholderName)
                .textContentType(.name)
            TextField(store.l("Full Card Number (16 digits)"), text: $fullCardNumber)
                .h2DecimalKeyboard()
                .autocorrectionDisabled()
                .onChange(of: fullCardNumber) { _, newVal in
                    let digits = newVal.filter(\.isNumber)
                    if digits.count >= 4 {
                        last4 = String(digits.suffix(4))
                    }
                }
            HStack(spacing: 12) {
                TextField(store.l("Exp MM"), text: $expiryMonthText)
                    .h2DecimalKeyboard()
                Text("/")
                    .foregroundStyle(.secondary)
                TextField(store.l("YY (or YYYY)"), text: $expiryYearText)
                    .h2DecimalKeyboard()
            }
            HStack(spacing: 12) {
                SecureField(store.l("CVV / Security Code"), text: $cvvText)
                    .h2DecimalKeyboard()
                SecureField(store.l("Card PIN"), text: $pinText)
                    .h2DecimalKeyboard()
            }
            TextField(store.l("Billing Postal / ZIP"), text: $billingPostalCode)
                .h2Autocap(.characters)
            TextField(store.l("Bank Support Phone"), text: $supportPhone)
                .h2DecimalKeyboard()
            TextField(store.l("Card Notes (optional)"), text: $notes, axis: .vertical)
        } header: {
            Text(store.l("Secure Card Info (Face ID Protected)"))
        } footer: {
            Text(store.l("Full card number, CVV & PIN stay on-device in Apple Keychain and require Face ID every time you reveal them."))
        }
    }

    @ViewBuilder
    private var balancesAndRewardsSection: some View {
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

    @ViewBuilder
    private var perksAndAnnualFeeSection: some View {
        Section {
            AmountRow(store.l("Annual Fee"), text: $annualFeeText)
            AmountRow(store.l("Annual Credits Total"), text: $annualCreditsTotalText)
            AmountRow(store.l("Credits Used So Far"), text: $annualCreditsUsedText)
            TextField(store.l("Perks Notes (lounge, insurance, credits)"), text: $perksNotes, axis: .vertical)
        } header: {
            Text(store.l("Perks & Annual Fee"))
        }
    }

    private func populateInitialValuesIfEditing() {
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
            isPinned = card.isPinned
            dueDay = card.dueDayOfMonth
            colorStartHex = card.colorStartHex
            colorEndHex = card.colorEndHex
            finishStyle = card.finishStyle
            customIcon = card.customIcon ?? ""
            customEmoji = card.customEmoji ?? ""
            accentTagText = card.accentTagText ?? ""
            textStyleHex = card.textStyleHex ?? "FFFFFF"
            fontStyle = card.fontStyle
            chipStyle = card.chipStyle
            cardholderName = card.cardholderName ?? ""
            if let m = card.expiryMonth { expiryMonthText = String(format: "%02d", m) }
            if let y = card.expiryYear { expiryYearText = String(y) }
            billingPostalCode = card.billingPostalCode ?? ""
            supportPhone = card.supportPhone ?? ""
            notes = card.notes ?? ""
            annualFeeText = card.annualFee > 0 ? String(format: "%.2f", card.annualFee) : "0"
            annualCreditsUsedText = card.annualCreditsUsed > 0 ? String(format: "%.2f", card.annualCreditsUsed) : "0"
            annualCreditsTotalText = card.annualCreditsTotal > 0 ? String(format: "%.2f", card.annualCreditsTotal) : "0"
            perksNotes = card.perksNotes ?? ""
            if let secret = CardSecretVault.load(for: card.id) {
                if !secret.fullNumber.isEmpty { fullCardNumber = secret.fullNumber }
                if !secret.cvv.isEmpty { cvvText = secret.cvv }
                if !secret.pin.isEmpty { pinText = secret.pin }
                if cardholderName.isEmpty { cardholderName = secret.cardholderName }
                if billingPostalCode.isEmpty { billingPostalCode = secret.billingPostalCode }
                if supportPhone.isEmpty { supportPhone = secret.supportPhone }
            }
        }
    }

    private func save() {
        let sign: Double = currentBalance.trimmingCharacters(in: .whitespaces).hasPrefix("-") ? -1 : 1
        let balance = HalalMath.amount(currentBalance.replacingOccurrences(of: "-", with: "")) ?? 0
        let cleanFullDigits = fullCardNumber.filter(\.isNumber)
        let resolvedLast4 = {
            let l4 = String(last4.filter(\.isNumber).suffix(4))
            if !l4.isEmpty { return l4 }
            if cleanFullDigits.count >= 4 { return String(cleanFullDigits.suffix(4)) }
            return "0000"
        }()
        let expMonth = Int(expiryMonthText.filter(\.isNumber)).flatMap { (1...12).contains($0) ? $0 : nil }
        let expYear = Int(expiryYearText.filter(\.isNumber))
        let cardID = cardToEdit?.id ?? UUID()

        let updated = WalletCard(
            id: cardID,
            nickname: nickname.trimmingCharacters(in: .whitespaces),
            issuer: issuer.isEmpty ? network.rawValue : issuer,
            network: network,
            last4: resolvedLast4,
            isCredit: isCredit,
            creditLimit: HalalMath.amount(creditLimit) ?? 0,
            currentBalance: balance * sign,
            apr: HalalMath.amount(apr) ?? 0,
            cashbackPercent: HalalMath.amount(cashback) ?? 0,
            isApplePayLinked: isApplePayLinked,
            colorStartHex: colorStartHex,
            colorEndHex: colorEndHex,
            dueDayOfMonth: dueDay,
            overdraftLimit: isCredit ? nil : HalalMath.amount(overdraft),
            rewardsPoints: Int(rewardsPoints.filter(\.isNumber)) ?? 0,
            cashbackAvailable: HalalMath.amount(cashbackAvailable) ?? 0,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes.trimmingCharacters(in: .whitespacesAndNewlines),
            cardholderName: cardholderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : cardholderName.trimmingCharacters(in: .whitespacesAndNewlines),
            expiryMonth: expMonth,
            expiryYear: expYear,
            billingPostalCode: billingPostalCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : billingPostalCode.trimmingCharacters(in: .whitespacesAndNewlines),
            supportPhone: supportPhone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : supportPhone.trimmingCharacters(in: .whitespacesAndNewlines),
            isPinned: isPinned,
            useCount: cardToEdit?.useCount ?? 0,
            lastUsedAt: cardToEdit?.lastUsedAt,
            finishStyle: finishStyle,
            customIcon: customIcon.isEmpty ? nil : customIcon,
            customEmoji: customEmoji.isEmpty ? nil : customEmoji,
            accentTagText: accentTagText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : accentTagText.trimmingCharacters(in: .whitespacesAndNewlines),
            textStyleHex: textStyleHex,
            fontStyle: fontStyle,
            chipStyle: chipStyle,
            annualFee: HalalMath.amount(annualFeeText) ?? 0,
            annualCreditsUsed: HalalMath.amount(annualCreditsUsedText) ?? 0,
            annualCreditsTotal: HalalMath.amount(annualCreditsTotalText) ?? 0,
            perksNotes: perksNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : perksNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        )

        var secrets = CardSensitiveDetails(
            cardholderName: cardholderName.trimmingCharacters(in: .whitespacesAndNewlines),
            fullNumber: cleanFullDigits,
            expiryMonth: expMonth,
            expiryYear: expYear,
            cvv: cvvText.filter(\.isNumber),
            pin: pinText.filter(\.isNumber),
            billingPostalCode: billingPostalCode.trimmingCharacters(in: .whitespacesAndNewlines),
            supportPhone: supportPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        secrets.secretNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        CardSecretVault.save(secrets, for: cardID)

        if cardToEdit != nil {
            store.updateCard(updated)
        } else {
            store.addCard(updated)
        }
        dismiss()
    }
}

// MARK: - Face ID Card Detail Sheet

struct WalletCardDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject var store: AppDataStore

    let cardId: UUID
    var onEdit: (WalletCard) -> Void
    var onQuickCharge: (WalletCard) -> Void

    @State private var revealedSecrets: CardSensitiveDetails?
    @State private var isUnlockedSecrets = false
    @State private var isAuthenticating = false
    @State private var authError: String?
    @State private var copiedLabel: String?

    private var card: WalletCard? {
        store.cards.first(where: { $0.id == cardId })
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                if let card {
                    ScrollView {
                        VStack(spacing: 16) {
                            cardPreviewHeader(card)
                            faceIDSecretsSection(card)
                            quickStatsGrid(card)
                            if card.annualFee > 0 || card.annualCreditsTotal > 0 || !(card.perksNotes ?? "").isEmpty {
                                perksValueCard(card)
                            }
                            actionButtons(card)
                        }
                        .padding()
                    }
                } else {
                    ContentUnavailableView(store.l("Card removed"), systemImage: "creditcard")
                }
            }
            .navigationTitle(card?.nickname ?? store.l("Card Info"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Close")) {
                        lockSecrets()
                        dismiss()
                    }
                }
                if let card {
                    ToolbarItem(placement: .primaryAction) {
                        Button(store.l("Edit")) {
                            lockSecrets()
                            onEdit(card)
                        }
                        .fontWeight(.bold)
                    }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    lockSecrets()
                }
            }
            .onDisappear { lockSecrets() }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }

    private func cardPreviewHeader(_ card: WalletCard) -> some View {
        let start = Color(hex: card.colorStartHex) ?? H2Theme.royalPurple
        let end = Color(hex: card.colorEndHex) ?? H2Theme.obsidianSurface
        let ink = card.effectiveTextColor
        let fontDesign = card.fontStyle.design

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                HStack(spacing: 10) {
                    if let emoji = card.customEmoji, !emoji.isEmpty {
                        Text(emoji)
                            .font(.title2)
                    } else {
                        Image(systemName: card.resolvedSymbolName)
                            .font(.headline.bold())
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(card.nickname)
                                .font(.system(.title3, design: fontDesign, weight: .heavy))
                            if let tag = card.accentTagText, !tag.isEmpty {
                                Text(tag.uppercased())
                                    .font(.system(size: 9.5, weight: .black, design: .rounded))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.white.opacity(0.22), in: Capsule())
                            }
                        }
                        Text(card.issuer.isEmpty ? card.network.rawValue : card.issuer)
                            .font(.system(.caption, design: fontDesign, weight: .bold))
                            .opacity(0.84)
                    }
                }
                Spacer()
                Button {
                    H2Haptic.tap()
                    lockSecrets()
                    onEdit(card)
                } label: {
                    Image(systemName: "paintpalette.fill")
                        .font(.caption.bold())
                        .padding(8)
                        .background(.white.opacity(0.18), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.l("Customize Look"))

                Button {
                    H2Haptic.tap()
                    store.togglePinCard(id: card.id)
                } label: {
                    Label(card.isPinned ? store.l("Pinned") : store.l("Pin"), systemImage: card.isPinned ? "pin.fill" : "pin")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.18), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .center) {
                CardEMVChipView(style: card.chipStyle, compact: false)
                Spacer()
                HStack(spacing: 8) {
                    if card.isApplePayLinked {
                        Image(systemName: "wave.3.right")
                            .font(.headline.bold())
                            .opacity(0.85)
                    }
                    CardNetworkWordmark(network: card.network, ink: ink, compact: false)
                }
            }

            Text(isUnlockedSecrets && !(revealedSecrets?.formattedCardNumber.isEmpty ?? true)
                 ? (revealedSecrets?.formattedCardNumber ?? "")
                 : "••••  ••••  ••••  \(card.last4)")
                .font(.system(.title3, design: card.fontStyle == .rounded ? .monospaced : fontDesign, weight: .bold))
                .tracking(1.5)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("CARDHOLDER"))
                        .font(.system(size: 8.5, weight: .bold, design: fontDesign))
                        .tracking(0.8)
                        .opacity(0.68)
                    Text((isUnlockedSecrets && !(revealedSecrets?.cardholderName.isEmpty ?? true) ? revealedSecrets?.cardholderName : (card.cardholderName ?? card.issuer))?.uppercased() ?? "CARDHOLDER")
                        .font(.system(.caption, design: fontDesign, weight: .bold))
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.isCredit ? store.l("Balance owed") : store.l("Available"))
                        .font(.system(size: 9, weight: .bold, design: fontDesign))
                        .opacity(0.78)
                    Text(store.money(card.isCredit ? card.currentBalance : card.available))
                        .font(.system(.headline, design: fontDesign, weight: .heavy))
                        .monospacedDigit()
                }
                if let exp = isUnlockedSecrets ? (revealedSecrets?.formattedExpiry.isEmpty == false ? revealedSecrets?.formattedExpiry : card.formattedExpiry) : (card.formattedExpiry != nil ? "••/••" : nil) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(store.l("VALID THRU"))
                            .font(.system(size: 8.5, weight: .bold, design: fontDesign))
                            .tracking(0.8)
                            .opacity(0.68)
                        Text(exp)
                            .font(.system(.subheadline, design: .monospaced, weight: .bold))
                    }
                }
            }
        }
        .foregroundStyle(ink)
        .fontDesign(fontDesign)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            CardSurfaceArt(
                colors: [start, end],
                finish: card.finishStyle,
                watermarkSymbol: card.resolvedSymbolName,
                watermarkEmoji: card.customEmoji
            )
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(.white.opacity(0.22), lineWidth: 1))
        .shadow(color: .black.opacity(0.28), radius: 10, y: 5)
    }

    private func faceIDSecretsSection(_ card: WalletCard) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.l("Protected Card Info"), systemImage: isUnlockedSecrets ? "lock.open.fill" : NotificationAndSecurityService.biometrySystemImage())
                    .font(.headline.bold())
                    .foregroundStyle(isUnlockedSecrets ? .green : store.activeAccent.inkHighlight)
                Spacer()
                if isUnlockedSecrets {
                    Button(store.l("Hide")) { lockSecrets() }
                        .font(.caption.bold())
                        .buttonStyle(.bordered)
                }
            }

            if isUnlockedSecrets {
                let nameVal = revealedSecrets?.cardholderName.isEmpty == false ? (revealedSecrets?.cardholderName ?? "") : (card.cardholderName ?? "")
                let numVal = revealedSecrets?.formattedCardNumber ?? ""
                let expVal = (revealedSecrets?.formattedExpiry.isEmpty == false ? revealedSecrets?.formattedExpiry : card.formattedExpiry) ?? ""
                let cvvVal = revealedSecrets?.cvv ?? ""
                let pinVal = revealedSecrets?.pin ?? ""
                let postalVal = (revealedSecrets?.billingPostalCode.isEmpty == false ? revealedSecrets?.billingPostalCode : card.billingPostalCode) ?? ""
                let phoneVal = (revealedSecrets?.supportPhone.isEmpty == false ? revealedSecrets?.supportPhone : card.supportPhone) ?? ""

                if !nameVal.isEmpty { secretRow(store.l("Cardholder Name"), value: nameVal, copyable: nameVal) }
                if !numVal.isEmpty { secretRow(store.l("Card Number"), value: numVal, copyable: revealedSecrets?.fullNumber ?? numVal) }
                else { secretRow(store.l("Last 4 Digits"), value: "•••• \(card.last4)", copyable: card.last4) }
                if !expVal.isEmpty { secretRow(store.l("Expiration"), value: expVal, copyable: expVal) }
                if !cvvVal.isEmpty { secretRow(store.l("CVV / Security Code"), value: cvvVal, copyable: cvvVal) }
                if !pinVal.isEmpty { secretRow(store.l("Card PIN"), value: pinVal, copyable: pinVal) }
                if !postalVal.isEmpty { secretRow(store.l("Billing Postal / ZIP"), value: postalVal, copyable: postalVal) }
                if !phoneVal.isEmpty { secretRow(store.l("Bank Support Phone"), value: phoneVal, copyable: phoneVal) }
                if let note = card.notes, !note.isEmpty { secretRow(store.l("Notes"), value: note, copyable: note) }

                if numVal.isEmpty && cvvVal.isEmpty && pinVal.isEmpty {
                    Button {
                        lockSecrets()
                        onEdit(card)
                    } label: {
                        Label(store.l("Add Full Card Number, Expiry & CVV"), systemImage: "plus.circle")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.bordered)
                    .tint(store.activeAccent.inkHighlight)
                }

                Text(store.l("Copied values clear from clipboard automatically after 60 seconds."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text(store.l("Full card number, expiration, CVV, PIN & billing details stay encrypted in Keychain until verified."))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    Task { await authenticateAndReveal() }
                } label: {
                    Label(
                        isAuthenticating ? store.l("Verifying...") : String(format: store.l("View Card Info with %@"), NotificationAndSecurityService.biometryDisplayName()),
                        systemImage: NotificationAndSecurityService.biometrySystemImage()
                    )
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
                .disabled(isAuthenticating)

                if let authError {
                    Text(authError).font(.caption).foregroundStyle(.red)
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private func secretRow(_ title: String, value: String, copyable: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(.body, design: .monospaced, weight: .semibold))
                    .foregroundStyle(H2Theme.primaryText)
                    .textSelection(.enabled)
            }
            Spacer()
            Button {
                H2Clipboard.copy(copyable, expiresAfter: 60)
                copiedLabel = title
                H2Haptic.success()
            } label: {
                Image(systemName: copiedLabel == title ? "checkmark.circle.fill" : "doc.on.doc")
                    .foregroundStyle(copiedLabel == title ? .green : store.activeAccent.inkHighlight)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }

    private func quickStatsGrid(_ card: WalletCard) -> some View {
        let uses = store.usageScore(for: card)
        return VStack(alignment: .leading, spacing: 10) {
            Text(store.l("Card Overview")).h2Heading()
            HStack(spacing: 10) {
                statBox(store.l("Uses"), "\(uses)×")
                statBox(store.l("Cashback"), "\(String(format: "%.1f", card.cashbackPercent))%")
                statBox(card.isCredit ? store.l("Due Day") : store.l("Apple Pay"), card.isCredit ? "\(card.dueDayOfMonth)" : (card.isApplePayLinked ? store.l("Linked") : store.l("No")))
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private func statBox(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.headline.bold()).foregroundStyle(H2Theme.primaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 12))
    }

    private func perksValueCard(_ card: WalletCard) -> some View {
        let netValue = card.netAnnualValue
        let hasCredits = card.annualCreditsTotal > 0
        let creditsProgress = hasCredits ? min(max(card.annualCreditsUsed / card.annualCreditsTotal, 0), 1) : 0
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(store.l("Perks & Annual Fee"), systemImage: "sparkles")
                    .font(.subheadline.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Spacer()
                Text("\(netValue >= 0 ? "+" : "")\(store.money(netValue))")
                    .font(.caption.bold().monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background((netValue >= 0 ? Color.green : Color.orange).opacity(0.18), in: Capsule())
                    .foregroundStyle(netValue >= 0 ? .green : .orange)
            }

            HStack(spacing: 10) {
                statBox(store.l("Annual Fee"), store.money(card.annualFee))
                statBox(store.l("Annual Credits Total"), store.money(card.annualCreditsTotal))
                statBox(store.l("Net Annual Value"), store.money(netValue))
            }

            if hasCredits {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: creditsProgress)
                        .tint(creditsProgress >= 1 ? .green : store.activeAccent.primary)
                    Text("\(store.l("Credits Used So Far")): \(store.money(card.annualCreditsUsed)) / \(store.money(card.annualCreditsTotal))")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                }
            }

            if let perksNotes = card.perksNotes, !perksNotes.isEmpty {
                Text(perksNotes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private func actionButtons(_ card: WalletCard) -> some View {
        VStack(spacing: 10) {
            #if os(iOS) && canImport(PassKit)
            if PKAddPassesViewController.canAddPasses() {
                AppleWalletAddButton(style: .blackOutline) {
                    H2Haptic.tap()
                    DigitalWalletExportService.openAppleWalletApp()
                }
                .frame(maxWidth: .infinity)
                .frame(height: 48)
            }
            #endif

            HStack(spacing: 10) {
                Button {
                    onQuickCharge(card)
                } label: {
                    Label(store.l("Quick Apple Pay Tap"), systemImage: "wave.3.right")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)

                Button {
                    lockSecrets()
                    onEdit(card)
                } label: {
                    Label(store.l("Edit Card"), systemImage: "pencil")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(store.activeAccent.inkHighlight)
            }
        }
    }

    private func authenticateAndReveal() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        authError = nil
        defer { isAuthenticating = false }
        let outcome = await NotificationAndSecurityService.authenticateDetailed(
            reason: store.l("Verify with Face ID to view your full card number, expiry & CVV")
        )
        if outcome.succeeded {
            revealedSecrets = CardSecretVault.load(for: cardId) ?? CardSensitiveDetails()
            withAnimation(.snappy) { isUnlockedSecrets = true }
            store.recordCardUsed(id: cardId)
            H2Haptic.success()
        } else {
            authError = store.l("Face ID verification cancelled or failed.")
        }
    }

    private func lockSecrets() {
        isUnlockedSecrets = false
        revealedSecrets = nil
    }
}

// MARK: - Drag-and-Drop Reorganize Cards & Wallets Sheet

struct ReorganizeWalletsAndCardsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var searchText = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker(store.l("Card Order"), selection: $store.walletCardSortMode) {
                        ForEach(WalletSortMode.allCases) { mode in
                            Label(store.l(mode.rawValue), systemImage: mode.icon).tag(mode)
                        }
                    }
                    Button {
                        H2Haptic.success()
                        withAnimation(.snappy) { store.applyMostUsedOrderToCards() }
                    } label: {
                        Label(store.l("Sort Cards by Most Used Now"), systemImage: "flame.fill")
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                } header: {
                    Text(store.l("Payment Cards Order"))
                } footer: {
                    Text(store.l("Dragging any card switches to Custom Order. You can switch back to Most Used First anytime."))
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l("Cards (Drag to Reorder)")) {
                    let cards = store.cards.filter {
                        searchText.isEmpty || $0.nickname.localizedCaseInsensitiveContains(searchText) || $0.issuer.localizedCaseInsensitiveContains(searchText) || $0.last4.localizedCaseInsensitiveContains(searchText)
                    }
                    if cards.isEmpty {
                        Text(store.l("No cards yet.")).font(.caption).foregroundStyle(.secondary)
                    } else {
                        ForEach(cards) { card in
                            HStack(spacing: 12) {
                                Image(systemName: card.network.iconName)
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(card.nickname) (••\(card.last4))")
                                        .font(.subheadline.bold())
                                    Text("\(card.issuer) • \(store.l("Used")) \(store.usageScore(for: card))×")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    H2Haptic.tap()
                                    store.togglePinCard(id: card.id)
                                } label: {
                                    Image(systemName: card.isPinned ? "pin.fill" : "pin")
                                        .foregroundStyle(card.isPinned ? store.activeAccent.inkHighlight : .secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .onMove { source, destination in
                            if searchText.isEmpty {
                                store.moveCards(fromOffsets: source, toOffset: destination)
                            }
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    Picker(store.l("Wallets & Banks Order"), selection: $store.bankSortMode) {
                        ForEach(WalletSortMode.allCases) { mode in
                            Label(store.l(mode.rawValue), systemImage: mode.icon).tag(mode)
                        }
                    }
                    Button {
                        H2Haptic.success()
                        withAnimation(.snappy) { store.applyMostUsedOrderToBanks() }
                    } label: {
                        Label(store.l("Sort Wallets by Most Used Now"), systemImage: "flame.fill")
                            .foregroundStyle(.cyan)
                    }
                } header: {
                    Text(store.l("Wallets & Bank Accounts Order"))
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l("Wallets & Banks (Drag to Reorder)")) {
                    let banks = store.bankConnections.filter {
                        searchText.isEmpty || $0.institutionName.localizedCaseInsensitiveContains(searchText) || $0.accountNickname.localizedCaseInsensitiveContains(searchText) || $0.accountMask.localizedCaseInsensitiveContains(searchText)
                    }
                    if banks.isEmpty {
                        Text(store.l("No connected wallets or banks yet.")).font(.caption).foregroundStyle(.secondary)
                    } else {
                        ForEach(banks) { bank in
                            HStack(spacing: 12) {
                                Image(systemName: bank.provider.iconName)
                                    .foregroundStyle(bank.color)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(bank.institutionName) ••\(bank.accountMask)")
                                        .font(.subheadline.bold())
                                    Text("\(bank.accountNickname) • \(store.l("Used")) \(store.usageScore(for: bank))×")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    H2Haptic.tap()
                                    store.togglePinBankConnection(id: bank.id)
                                } label: {
                                    Image(systemName: bank.isPinned ? "pin.fill" : "pin")
                                        .foregroundStyle(bank.isPinned ? .cyan : .secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .onMove { source, destination in
                            if searchText.isEmpty {
                                store.moveBankConnections(fromOffsets: source, toOffset: destination)
                            }
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            #if os(iOS)
            .environment(\.editMode, .constant(.active))
            #endif
            .searchable(text: $searchText, prompt: store.l("Filter cards & wallets"))
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Reorganize Cards & Wallets"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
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
    @State private var isPinned: Bool
    @State private var fullAccountNumber = ""
    @State private var transitOrRouting = ""
    @State private var supportPhone = ""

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
        _isPinned = State(initialValue: bank.isPinned)
        let savedSecret = CardSecretVault.load(for: bank.id)
        _fullAccountNumber = State(initialValue: savedSecret?.accountNumber ?? "")
        _transitOrRouting = State(initialValue: savedSecret?.transitOrRoutingNumber ?? (bank.routingHint ?? ""))
        _supportPhone = State(initialValue: bank.institutionPhone ?? savedSecret?.supportPhone ?? "")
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
                    Toggle(store.l("Pin Wallet to Top"), isOn: $isPinned)
                        .tint(.cyan)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    TextField(store.l("Full Account Number"), text: $fullAccountNumber)
                        .h2DecimalKeyboard()
                    TextField(store.l("Transit / Routing / Institution #"), text: $transitOrRouting)
                        .autocorrectionDisabled()
                    TextField(store.l("Bank Support Phone"), text: $supportPhone)
                        .h2DecimalKeyboard()
                } header: {
                    Text(store.l("Protected Wallet Info (Face ID Required to View)"))
                } footer: {
                    Text(store.l("Account & transit numbers stay on-device in Apple Keychain."))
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
                        updated.isPinned = isPinned
                        let cleanPhone = supportPhone.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.institutionPhone = cleanPhone.isEmpty ? nil : cleanPhone

                        var sec = CardSecretVault.load(for: bank.id) ?? CardSensitiveDetails()
                        sec.accountNumber = fullAccountNumber.trimmingCharacters(in: .whitespacesAndNewlines)
                        sec.transitOrRoutingNumber = transitOrRouting.trimmingCharacters(in: .whitespacesAndNewlines)
                        sec.supportPhone = cleanPhone
                        CardSecretVault.save(sec, for: bank.id)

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

