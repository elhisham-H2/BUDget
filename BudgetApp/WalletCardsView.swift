import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct WalletCardsView: View {
    @EnvironmentObject var store: AppDataStore
    @StateObject private var walletPassService = WalletPassService.shared

    @State private var showingAddCard = false
    @State private var cardToEdit: WalletCard?
    @State private var showingApplePayTestCharge = false
    @State private var selectedCardForTap: WalletCard?
    @State private var tapAmountString = "8.50"
    @State private var tapMerchant = "Tim Hortons"
    @State private var copiedAutomation = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                // Wallet Summary Strip
                walletSummaryHeader

                // Interactive Royal Purple Card Stack
                cardCarouselSection

                // Apple Pay & PassKit Connector Card
                applePayConnectorCard

                // Cashback & Utilization Breakdown
                cardAnalyticsSection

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
        .sheet(isPresented: $showingApplePayTestCharge) {
            applePayQuickChargeSheet
        }
    }

    private var walletSummaryHeader: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("LIQUID WALLET")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(store.activeAccent.highlight)
                Text(store.totalCardCashBalances.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

            VStack(alignment: .leading, spacing: 4) {
                Text("CARD DEBT")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(.pink)
                Text(store.totalCardCreditDebt.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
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
                        .foregroundStyle(store.activeAccent.highlight)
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
                            .foregroundStyle(store.activeAccent.highlight)
                        Text("Add Your Visa, Debit or Apple Cash Card")
                            .font(.headline)
                            .foregroundStyle(.white)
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
                                        showingApplePayTestCharge = true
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

                Text(card.currentBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)

                if card.isCredit && card.creditLimit > 0 {
                    ProgressView(value: card.utilization)
                        .tint(card.utilization > 0.75 ? .red : .white)
                    HStack {
                        Text("Limit: \(card.creditLimit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                        Spacer()
                        Text(String(format: "%.0f%% used", card.utilization * 100))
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
                Text(String(format: "%.1f%% Back", card.cashbackPercent))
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
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(store.activeAccent.primary.opacity(0.28))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Apple Pay & Wallet Connector")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                    Text(walletPassService.lastStatusMessage)
                        .font(.caption)
                        .foregroundStyle(store.activeAccent.highlight)
                }
                Spacer()

                Button {
                    selectedCardForTap = store.cards.first(where: { $0.isApplePayLinked }) ?? store.cards.first
                    showingApplePayTestCharge = true
                } label: {
                    Text("Tap Charge")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }

            Text("Connect iOS Shortcuts → Personal Automation → Transaction (When I tap my card with Apple Pay) → Open URL below. H² auto-matches your card, merchant, and live GPS location.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Text(walletPassService.shortcutsWebhookTemplate(for: store.cards.first(where: { $0.isApplePayLinked })))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(store.activeAccent.highlight)
                    .lineLimit(2)

                Spacer()

                Button {
                    let urlStr = walletPassService.shortcutsWebhookTemplate(for: store.cards.first(where: { $0.isApplePayLinked }))
                    copyToClipboard(urlStr)
                    copiedAutomation = true
                } label: {
                    Label(copiedAutomation ? "Copied" : "Copy URL", systemImage: copiedAutomation ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                }
                .buttonStyle(.bordered)
                .tint(store.activeAccent.highlight)
            }
            .padding(10)
            .background(H2Theme.obsidianBlack.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                        .foregroundStyle(store.activeAccent.highlight)
                        .frame(width: 38, height: 38)
                        .background(store.activeAccent.primary.opacity(0.18))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(card.nickname) (••\(card.last4))")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                        Text(card.isCredit ? "APR \(String(format: "%.2f", card.apr))% • Due Day \(card.dueDayOfMonth)" : "\(card.network.rawValue) • \(String(format: "%.1f", card.cashbackPercent))% rewards")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button("Apple Pay") {
                        selectedCardForTap = card
                        showingApplePayTestCharge = true
                    }
                    .font(.caption.bold())
                    .buttonStyle(.bordered)
                    .tint(store.activeAccent.highlight)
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
                                .foregroundStyle(store.activeAccent.highlight)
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
                    Button("Cancel") { showingApplePayTestCharge = false }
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
                                cardId: selectedCardForTap?.id
                            )
                            store.addTransaction(tx)
                            showingApplePayTestCharge = false
                        }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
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
                            Label(net.rawValue, systemImage: net.iconName).tag(net)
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
                    TextField(isCredit ? "Current Balance Owed" : "Available Cash Balance", text: $currentBalance)
                        .h2DecimalKeyboard()
                    if isCredit {
                        TextField("Credit Limit", text: $creditLimit)
                            .h2DecimalKeyboard()
                        TextField("APR %", text: $apr)
                            .h2DecimalKeyboard()
                        Stepper("Statement Due Day: \(dueDay)", value: $dueDay, in: 1...28)
                    }
                    TextField("Cashback / Rewards %", text: $cashback)
                        .h2DecimalKeyboard()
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
                    apr = String(format: "%.2f", card.apr)
                    cashback = String(format: "%.1f", card.cashbackPercent)
                    isApplePayLinked = card.isApplePayLinked
                    dueDay = card.dueDayOfMonth
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func save() {
        let updated = WalletCard(
            id: cardToEdit?.id ?? UUID(),
            nickname: nickname.trimmingCharacters(in: .whitespaces),
            issuer: issuer.isEmpty ? network.rawValue : issuer,
            network: network,
            last4: String(last4.filter(\.isNumber).suffix(4)).isEmpty ? "0000" : String(last4.filter(\.isNumber).suffix(4)),
            isCredit: isCredit,
            creditLimit: Double(creditLimit) ?? 0,
            currentBalance: Double(currentBalance) ?? 0,
            apr: Double(apr) ?? 0,
            cashbackPercent: Double(cashback) ?? 0,
            isApplePayLinked: isApplePayLinked,
            colorStartHex: cardToEdit?.colorStartHex ?? "7C3AED",
            colorEndHex: cardToEdit?.colorEndHex ?? "140726",
            dueDayOfMonth: dueDay
        )
        if cardToEdit != nil {
            store.updateCard(updated)
        } else {
            store.addCard(updated)
        }
        dismiss()
    }
}
