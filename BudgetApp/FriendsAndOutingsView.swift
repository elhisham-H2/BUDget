import SwiftUI

/// Split bills with friends (tax + tip), run a live going-out budget, and request / send money via Interac e-Transfer.
struct FriendsAndOutingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject var store: AppDataStore

    @AppStorage("h2_etransfer_bank_v1") private var preferredBankRaw = ETransferBank.koho.rawValue
    @AppStorage("h2_etransfer_my_handle_v1") private var myHandle = ""

    @State private var showingNewSplit = false
    @State private var showingNewOuting = false
    @State private var editingFriend: FriendContact?
    @State private var loanSheetFriend: FriendContact?
    @State private var showingMailSyncSheet = false
    @State private var showingReceiptItemizer = false
    @State private var copiedMessage: String?
    @State private var transferMessage: String?

    @State private var composerMode = 0 // 0 = Request Money, 1 = Send Money
    @State private var selectedComposerFriendId: UUID?
    @State private var composerRecipientName = ""
    @State private var composerRecipientHandle = ""
    @State private var composerAmountString = ""
    @State private var composerReason = ""
    @State private var composerLogToLedger = true

    private var preferredBank: ETransferBank { ETransferBank(rawValue: preferredBankRaw) ?? .koho }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(spacing: 16) {
                        outingCard
                        HangoutSection()
                        actionsRow
                        friendsSection
                        splitsSection
                        eTransferSettings
                    }
                    .padding()
                }
            }
            .navigationTitle("Friends & Going Out")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { AskBuddyButton() }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $showingNewSplit) {
                FriendSplitComposer().environmentObject(store)
            }
            .sheet(isPresented: $showingNewOuting) {
                NewOutingSheet().environmentObject(store)
            }
            .sheet(item: $editingFriend) { friend in
                FriendEditor(friend: friend).environmentObject(store)
            }
            .sheet(item: $loanSheetFriend) { friend in
                FriendLoanSheet(friendId: friend.id, myHandle: myHandle, preferredBank: preferredBank)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingMailSyncSheet) {
                MailAndAlertSyncView().environmentObject(store)
            }
            .sheet(isPresented: $showingReceiptItemizer) {
                ReceiptItemizedSplitSheet()
                    .h2Sheet(store)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    // MARK: Outing

    @ViewBuilder
    private var outingCard: some View {
        if let outing = store.liveOuting {
            let spent = store.outingSpent(outing)
            let remaining = outing.budget - spent
            let progress = outing.budget > 0 ? min(spent / outing.budget, 1) : 0
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("\(outing.emoji) \(outing.title)")
                        .h2Heading()
                    Spacer()
                    Label("LIVE", systemImage: "dot.radiowaves.left.and.right")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundStyle(.green)
                }
                Text(remaining >= 0 ? "\(remaining.formattedCurrency(privacyHidden: store.isPrivacyMode)) left" : "\((-remaining).formattedCurrency(privacyHidden: store.isPrivacyMode)) over")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(remaining >= 0 ? .green : .red)
                ProgressView(value: progress).tint(progress >= 0.9 ? .red : store.activeAccent.inkHighlight)
                Text("Spent \(spent.formattedCurrency(privacyHidden: store.isPrivacyMode)) of \(outing.budget.formattedCurrency(privacyHidden: store.isPrivacyMode)) since \(outing.startedAt.formatted(date: .omitted, time: .shortened)). Every expense you log counts until you end it.")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(store.outingTransactions(outing).prefix(6)) { tx in
                    HStack {
                        Text(tx.title).font(.caption.weight(.semibold))
                        Spacer()
                        Text(tx.amount.formattedCurrency(privacyHidden: store.isPrivacyMode)).font(.caption.monospacedDigit())
                    }
                }
                HStack {
                    Button {
                        store.endOuting(id: outing.id)
                    } label: {
                        Label("End Outing", systemImage: "flag.checkered")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)
                    Button {
                        showingNewSplit = true
                    } label: {
                        Label("Split a Bill", systemImage: "person.2.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .font(.system(.subheadline, design: .rounded, weight: .bold))
            }
            .padding(16)
            .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent, glow: 0.25)
        } else {
            Button { showingNewOuting = true } label: {
                HStack(spacing: 14) {
                    Text("🎉").font(.largeTitle)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Going out?")
                            .h2Heading()
                        Text("Set a budget for tonight and watch it live as you spend. Safe today: \(store.safeToSpendToday.formattedCurrency(privacyHidden: store.isPrivacyMode)).")
                            .font(.caption).foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
                .padding(16)
                .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
            }
            .buttonStyle(.plain)
        }
    }

    private var actionsRow: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button { showingNewSplit = true } label: {
                    Label("Split with Friends", systemImage: "divide.circle.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(store.activeAccent.primary)
                .disabled(store.friends.isEmpty)
                Button { editingFriend = FriendContact(name: "") } label: {
                    Label("Add Friend", systemImage: "person.badge.plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
            Button {
                H2Haptic.tap()
                showingReceiptItemizer = true
            } label: {
                Label(store.l("Itemize Receipt & Assign by Item"), systemImage: "square.split.2x2.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        }
        .font(.system(.subheadline, design: .rounded, weight: .bold))
    }

    // MARK: Friends

    private var friendsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("FRIENDS")
                .font(.system(size: 13, weight: .black, design: .rounded))
                .foregroundStyle(store.activeAccent.inkHighlight)
            if store.friends.isEmpty {
                Text("Add friends with their e-Transfer email or phone so you can split bills and request money in one tap.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(store.friends) { friend in
                let splitOwed = store.amountOwed(byFriend: friend.id)
                let netBalance = store.friendNetBalance(for: friend.id)
                let openLoans = friend.loanEntries.filter { !$0.isSettled }.count
                HStack(spacing: 12) {
                    Text(friend.emoji)
                        .font(.title2)
                        .frame(width: 42, height: 42)
                        .background((Color(hex: friend.colorHex) ?? .blue).opacity(0.25))
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(friend.name).font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(H2Theme.primaryText)
                            if openLoans > 0 {
                                Text("\(openLoans) IOU\(openLoans == 1 ? "" : "s")")
                                    .font(.system(size: 10, weight: .black, design: .rounded))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(store.activeAccent.primary.opacity(0.22))
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                    .clipShape(Capsule())
                            }
                        }
                        Text(friend.eTransferHandle.isEmpty ? "Tap to track loans & paybacks" : friend.eTransferHandle)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if netBalance > 0.005 {
                        Menu {
                            Button { loanSheetFriend = friend } label: { Label("Loans & Paybacks", systemImage: "banknote.fill") }
                            requestMenu(friend: friend, amount: netBalance, reason: splitOwed > 0 ? "splits & loans" : "our loan balance")
                        } label: {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text("owes you").font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary)
                                Text(netBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                    .foregroundStyle(.green)
                            }
                        }
                    } else if netBalance < -0.005 {
                        Button { loanSheetFriend = friend } label: {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text("you owe").font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary)
                                Text(abs(netBalance).formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                    .foregroundStyle(.orange)
                            }
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button { loanSheetFriend = friend } label: {
                            Text("settled").font(.caption).foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        editingFriend = friend
                    } label: {
                        Image(systemName: "pencil")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                            .padding(6)
                            .background(H2Theme.primaryText.opacity(0.08))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit Friend")
                }
                .padding(12)
                .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)
                .contentShape(Rectangle())
                .onTapGesture {
                    loanSheetFriend = friend
                }
                .contextMenu {
                    Button { loanSheetFriend = friend } label: { Label("Loans & Paybacks", systemImage: "banknote.fill") }
                    Button { editingFriend = friend } label: { Label("Edit", systemImage: "pencil") }
                    Button(role: .destructive) { store.deleteFriend(id: friend.id) } label: { Label("Delete", systemImage: "trash") }
                }
            }
        }
    }

    // MARK: Splits

    private var splitsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !store.friendSplits.isEmpty {
                Text("SPLITS")
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(store.activeAccent.inkHighlight)
            }
            ForEach(store.friendSplits) { split in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(split.title).font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(H2Theme.primaryText)
                        Spacer()
                        Text(split.totalAmount.formattedCurrency(privacyHidden: store.isPrivacyMode)).font(.subheadline.monospacedDigit())
                    }
                    if let notes = split.notes { Text(notes).font(.caption).foregroundStyle(.secondary) }
                    ForEach(split.shares) { share in
                        HStack {
                            Button {
                                store.toggleSplitSharePaid(splitId: split.id, shareId: share.id)
                            } label: {
                                Image(systemName: share.isPaid ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(share.isPaid ? .green : .secondary)
                            }
                            .buttonStyle(.plain)
                            Text(share.memberName).font(.caption.weight(.semibold))
                            Spacer()
                            Text(share.shareAmount.formattedCurrency(privacyHidden: store.isPrivacyMode)).font(.caption.monospacedDigit())
                            if !share.isPaid, let friend = store.friends.first(where: { $0.id == share.memberId }) {
                                Menu {
                                    requestMenu(friend: friend, amount: share.shareAmount, reason: split.title)
                                } label: {
                                    Image(systemName: "paperplane.circle.fill").foregroundStyle(store.activeAccent.inkHighlight)
                                }
                            }
                        }
                    }
                    if let copiedMessage {
                        Text(copiedMessage).font(.caption).foregroundStyle(.green)
                    }
                }
                .padding(12)
                .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)
            }
        }
    }

    // MARK: e-Transfer

    @ViewBuilder
    private func requestMenu(friend: FriendContact, amount: Double, reason: String) -> some View {
        let message = ETransferComposer.requestMessage(
            friendName: friend.name,
            amount: amount,
            reason: reason,
            payeeHandle: myHandle,
            localeIdentifier: store.activeLocaleIdentifier
        )
        if let sms = ETransferComposer.smsURL(handle: friend.eTransferHandle, body: message) {
            Button { openURL(sms) } label: { Label("Text \(friend.name)", systemImage: "message.fill") }
        }
        if let mail = ETransferComposer.mailURL(handle: friend.eTransferHandle, subject: "e-Transfer request: \(reason)", body: message) {
            Button { openURL(mail) } label: { Label("Email \(friend.name)", systemImage: "envelope.fill") }
        }
        ShareLink(item: message) { Label("Share request…", systemImage: "square.and.arrow.up") }
        Button {
            copyText(message)
            copiedMessage = "Request copied — paste it anywhere."
        } label: { Label("Copy request", systemImage: "doc.on.doc") }
        Button {
            copyText(ETransferComposer.sendMemo(amount: amount, reason: reason, localeIdentifier: store.activeLocaleIdentifier))
            openURL(preferredBank.entryURL)
        } label: { Label("Request in \(preferredBank.rawValue)", systemImage: "building.columns.fill") }
    }

    private var eTransferSettings: some View {
        let selectedFriend = store.friends.first { $0.id == selectedComposerFriendId }
        let targetName = (selectedFriend?.name ?? composerRecipientName).trimmingCharacters(in: .whitespacesAndNewlines)
        let targetHandle = (selectedFriend?.eTransferHandle.isEmpty == false ? selectedFriend?.eTransferHandle : nil) ?? composerRecipientHandle.trimmingCharacters(in: .whitespacesAndNewlines)
        let amountValue = AppDataStore.parseIncomingAmount(composerAmountString) ?? 0
        let reasonText = composerReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "our transfer" : composerReason.trimmingCharacters(in: .whitespacesAndNewlines)
        let composedText = composerMode == 0
            ? ETransferComposer.requestMessage(
                friendName: targetName.isEmpty ? "friend" : targetName,
                amount: amountValue,
                reason: reasonText,
                payeeHandle: myHandle,
                localeIdentifier: store.activeLocaleIdentifier
            )
            : ETransferComposer.sendMemo(amount: amountValue, reason: reasonText, localeIdentifier: store.activeLocaleIdentifier)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("INTERAC e-TRANSFER", systemImage: "arrow.left.arrow.right.circle.fill")
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Spacer()
                Picker("Your bank", selection: $preferredBankRaw) {
                    ForEach(ETransferBank.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }
                .pickerStyle(.menu)
            }

            TextField("Your e-Transfer email or phone (shown in requests)", text: $myHandle)
                .textContentType(.emailAddress)
                .autocorrectionDisabled()
                .h2URLKeyboard()
                .padding(10)
                .background(H2Theme.obsidianElevated)
                .clipShape(RoundedRectangle(cornerRadius: 10))

            Picker("Transfer Mode", selection: $composerMode) {
                Text("Request Money").tag(0)
                Text("Send Money").tag(1)
            }
            .pickerStyle(.segmented)

            if !store.friends.isEmpty {
                Picker("Friend", selection: $selectedComposerFriendId) {
                    Text("Custom Recipient").tag(UUID?.none)
                    ForEach(store.friends) { f in
                        Text("\(f.emoji) \(f.name)").tag(UUID?.some(f.id))
                    }
                }
                .pickerStyle(.menu)
            }

            if selectedFriend == nil {
                TextField("Recipient Name", text: $composerRecipientName)
                    .padding(10)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                TextField("Recipient Email or Mobile", text: $composerRecipientHandle)
                    .autocorrectionDisabled()
                    .h2URLKeyboard()
                    .padding(10)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            HStack(spacing: 10) {
                TextField("Amount ($)", text: $composerAmountString)
                    .h2DecimalKeyboard()
                    .padding(10)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                TextField("Reason / Memo", text: $composerReason)
                    .padding(10)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            Toggle("Also log transfer in Transactions & History", isOn: $composerLogToLedger)
                .font(.caption.weight(.semibold))
                .tint(store.activeAccent.primary)

            if amountValue > 0 {
                Text(composedText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(H2Theme.obsidianElevated.opacity(0.65))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            HStack(spacing: 8) {
                if composerMode == 0 {
                    if let sms = ETransferComposer.smsURL(handle: targetHandle, body: composedText) {
                        Button {
                            recordComposerTransfer(direction: .requested, person: targetName, handle: targetHandle, amount: amountValue, reason: reasonText, logTransaction: false)
                            openURL(sms)
                        } label: {
                            Label("Text", systemImage: "message.fill")
                        }
                        .buttonStyle(.bordered)
                        .disabled(amountValue <= 0)
                    }
                    if let mail = ETransferComposer.mailURL(handle: targetHandle, subject: "e-Transfer request: \(reasonText)", body: composedText) {
                        Button {
                            recordComposerTransfer(direction: .requested, person: targetName, handle: targetHandle, amount: amountValue, reason: reasonText, logTransaction: false)
                            openURL(mail)
                        } label: {
                            Label("Email", systemImage: "envelope.fill")
                        }
                        .buttonStyle(.bordered)
                        .disabled(amountValue <= 0)
                    }
                }
                Button {
                    copyText(composedText)
                    if composerMode == 0 && amountValue > 0 {
                        recordComposerTransfer(direction: .requested, person: targetName, handle: targetHandle, amount: amountValue, reason: reasonText, logTransaction: false)
                    }
                    transferMessage = composerMode == 0 ? "Request copied & saved to history." : "Memo copied — paste in \(preferredBank.rawValue)."
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .disabled(amountValue <= 0)

                Button {
                    if amountValue > 0 {
                        copyText(composedText)
                        recordComposerTransfer(
                            direction: composerMode == 0 ? .requested : .sent,
                            person: targetName,
                            handle: targetHandle,
                            amount: amountValue,
                            reason: reasonText,
                            logTransaction: composerMode == 1 && composerLogToLedger
                        )
                    }
                    openURL(preferredBank.entryURL)
                } label: {
                    Label("Open \(preferredBank.rawValue)", systemImage: "arrow.up.forward.app.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }
            .font(.caption.bold())

            if !store.eTransferHistory.isEmpty {
                Divider()
                Text("RECENT e-TRANSFERS")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(.secondary)
                ForEach(store.eTransferHistory.prefix(4)) { rec in
                    HStack {
                        Text(rec.direction.rawValue.uppercased())
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background((rec.direction == .received ? Color.green : (rec.direction == .sent ? Color.orange : Color.cyan)).opacity(0.2))
                            .foregroundStyle(rec.direction == .received ? .green : (rec.direction == .sent ? .orange : .cyan))
                            .clipShape(Capsule())
                        Text(rec.personName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(H2Theme.primaryText)
                            .lineLimit(1)
                        Spacer()
                        Text(rec.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                            .font(.caption.monospacedDigit().bold())
                    }
                }
            }

            Divider()
            HStack {
                Text("Log e-Transfers & Alerts Automatically")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(H2Theme.primaryText)
                Spacer()
                Button {
                    showingMailSyncSheet = true
                } label: {
                    Label("Mail & Alert Sync", systemImage: "envelope.badge.shield.half.filled")
                        .font(.caption.bold())
                }
                .buttonStyle(.bordered)
                .tint(.cyan)
            }
            #if !os(tvOS)
            HStack {
                PasteButton(payloadType: String.self) { pasted in
                    logPastedTransfer(pasted.first ?? "")
                }
                .tint(store.activeAccent.primary)
                Text("or copy an e-Transfer message and paste it here.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            #endif
            if let transferMessage {
                Text(transferMessage).font(.caption.weight(.semibold)).foregroundStyle(store.activeAccent.inkHighlight)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private func recordComposerTransfer(
        direction: ETransferDirection,
        person: String,
        handle: String,
        amount: Double,
        reason: String,
        logTransaction: Bool
    ) {
        guard amount > 0 else { return }
        let name = person.isEmpty ? "Friend" : person
        store.logETransferRecord(ETransferRecord(
            direction: direction,
            personName: name,
            handle: handle,
            amount: amount,
            reason: reason,
            bank: preferredBank
        ))
        if logTransaction {
            let catId = store.suggestedCategory(forTitle: reason)?.id ?? store.categories.first?.id ?? UUID()
            store.addTransaction(AppTransaction(
                title: direction == .received ? "e-Transfer from \(name)" : "e-Transfer to \(name)",
                amount: amount,
                type: direction == .received ? .income : .expense,
                categoryId: catId,
                notes: reason,
                paymentMethod: .eTransfer
            ))
        }
        composerAmountString = ""
        composerReason = ""
    }

    private func logPastedTransfer(_ text: String) {
        guard let transfer = ETransferMessage.parse(text) else {
            transferMessage = "That isn't a completed e-Transfer, so nothing was logged."
            return
        }
        if let reference = transfer.reference, store.transactions.contains(where: { $0.bankReferenceId == reference }) {
            transferMessage = "That e-Transfer is already logged."
            return
        }
        BudgetSharedBridge.enqueueAction(transfer.pendingAction)
        store.syncPendingWidgetActions()
        let amount = transfer.amount.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier)
        transferMessage = transfer.isIncoming ? "Logged \(amount) from \(transfer.person)." : "Logged \(amount) to \(transfer.person)."
    }

    private func copyText(_ text: String) {
        #if canImport(UIKit) && !os(tvOS)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

// MARK: - Split composer

struct FriendSplitComposer: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var title = ""
    @State private var subtotalText = ""
    @State private var taxPercent = 13.0
    @State private var tipPercent = 18.0
    @State private var selectedFriends: Set<UUID> = []
    @State private var categoryId: UUID?

    private var subtotal: Double { AppDataStore.parseIncomingAmount(subtotalText) ?? 0 }
    private var result: BillSplitCalculator.Result {
        BillSplitCalculator.split(subtotal: subtotal, taxPercent: taxPercent, tipPercent: tipPercent, people: selectedFriends.count + 1)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Bill") {
                    TextField("What was it? (e.g. Rec Room, Sushi)", text: $title)
                    TextField("Subtotal before tax & tip", text: $subtotalText)
                        .h2DecimalKeyboard()
                    Picker("Category", selection: $categoryId) {
                        Text("Auto").tag(UUID?.none)
                        ForEach(store.categories) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section("Tax & Tip") {
                    Stepper("Tax \(Int(taxPercent))%", value: $taxPercent, in: 0...25, step: 1)
                    Picker("Tip", selection: $tipPercent) {
                        ForEach([0.0, 10, 15, 18, 20, 25], id: \.self) { Text("\(Int($0))%").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section("Split with") {
                    ForEach(store.friends) { friend in
                        Button {
                            if selectedFriends.contains(friend.id) { selectedFriends.remove(friend.id) } else { selectedFriends.insert(friend.id) }
                        } label: {
                            HStack {
                                Text("\(friend.emoji) \(friend.name)").foregroundStyle(H2Theme.primaryText)
                                Spacer()
                                Image(systemName: selectedFriends.contains(friend.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                if subtotal > 0 && !selectedFriends.isEmpty {
                    Section("Breakdown") {
                        row("Tax", result.tax)
                        row("Tip", result.tip)
                        row("Total you paid", result.total)
                        row("Each friend owes", result.perPerson, bold: true)
                        row("Your share", result.payerShare)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Split a Bill")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Split") {
                        store.createFriendSplit(
                            title: title.trimmingCharacters(in: .whitespaces).isEmpty ? "Night Out" : title,
                            subtotal: subtotal,
                            taxPercent: taxPercent,
                            tipPercent: tipPercent,
                            friendIds: Array(selectedFriends),
                            categoryId: categoryId
                        )
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(subtotal <= 0 || selectedFriends.isEmpty)
                }
            }
            .onAppear {
                if let outing = store.liveOuting {
                    selectedFriends = Set(outing.friendIds)
                    if title.isEmpty { title = outing.title }
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func row(_ label: String, _ value: Double, bold: Bool = false) -> some View {
        HStack {
            Text(H2L10n.t(label))
            Spacer()
            Text(value.formattedCurrency).monospacedDigit().fontWeight(bold ? .bold : .regular)
        }
    }
}

// MARK: - New outing

struct NewOutingSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var title = "Night Out"
    @State private var emoji = "🎉"
    @State private var budgetText = ""
    @State private var selectedFriends: Set<UUID> = []

    private let emojis = ["🎉", "🍣", "🎬", "🎳", "🍻", "🎤", "🏒", "✈️", "🛍️", "☕️"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Outing") {
                    TextField("Name", text: $title)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(emojis, id: \.self) { e in
                                Button(e) { emoji = e }
                                    .font(.title2)
                                    .padding(6)
                                    .background(emoji == e ? store.activeAccent.primary.opacity(0.35) : .clear)
                                    .clipShape(Circle())
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    TextField("Budget", text: $budgetText)
                        .h2DecimalKeyboard()
                    let budget = AppDataStore.parseIncomingAmount(budgetText) ?? 0
                    if budget > 0 {
                        let check = store.affordabilityCheck(amount: budget)
                        Label(check.verdictHeadline, systemImage: check.canAffordSafely ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(check.canAffordSafely ? .green : .orange)
                    }
                    HStack {
                        ForEach([40.0, 80, 120, 200], id: \.self) { preset in
                            Button(preset.formattedCurrency) { budgetText = String(format: "%.0f", preset) }
                                .font(.caption.weight(.bold))
                                .buttonStyle(.bordered)
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                if !store.friends.isEmpty {
                    Section("Who's coming") {
                        ForEach(store.friends) { friend in
                            Toggle("\(friend.emoji) \(friend.name)", isOn: Binding(
                                get: { selectedFriends.contains(friend.id) },
                                set: { on in if on { selectedFriends.insert(friend.id) } else { selectedFriends.remove(friend.id) } }
                            ))
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Start Outing")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        store.startOuting(title: title, budget: AppDataStore.parseIncomingAmount(budgetText) ?? 0, emoji: emoji, friendIds: Array(selectedFriends))
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled((AppDataStore.parseIncomingAmount(budgetText) ?? 0) <= 0)
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

// MARK: - Friend Loans & Paybacks Sheet

struct FriendLoanSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject var store: AppDataStore

    let friendId: UUID
    let myHandle: String
    let preferredBank: ETransferBank

    @State private var showingNewLoan = false
    @State private var newLoanTitle = ""
    @State private var newLoanAmount = ""
    @State private var newLoanYouLent = true
    @State private var newLoanNote = ""
    @State private var newLoanLogTx = false

    @State private var paybackEntryId: UUID? = nil
    @State private var paybackAmountText = ""
    @State private var paybackViaETransfer = true
    @State private var paybackLogTx = true
    @State private var entryToEdit: FriendLoanEntry? = nil
    @State private var bannerMessage: String? = nil

    private var friend: FriendContact? {
        store.friends.first { $0.id == friendId }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                if let friend {
                    let net = store.friendNetBalance(for: friend.id)
                    Form {
                        Section {
                            HStack(spacing: 12) {
                                Text(friend.emoji).font(.largeTitle)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(friend.name)
                                        .font(.system(.title3, design: .rounded, weight: .heavy))
                                    Text(net > 0.005 ? "Owes you \(net.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))"
                                         : (net < -0.005 ? "You owe \(abs(net).formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))"
                                            : "All settled up"))
                                    .font(.subheadline.bold())
                                    .foregroundStyle(net > 0.005 ? .green : (net < -0.005 ? .orange : .secondary))
                                }
                            }
                            Button {
                                withAnimation { showingNewLoan.toggle() }
                            } label: {
                                Label(showingNewLoan ? "Hide New IOU Form" : "Add Loan / IOU Entry", systemImage: showingNewLoan ? "minus.circle" : "plus.circle.fill")
                            }
                        }
                        .listRowBackground(H2Theme.obsidianSurface)

                        if showingNewLoan {
                            Section {
                                Picker("Direction", selection: $newLoanYouLent) {
                                    Text("I Lent to \(friend.name)").tag(true)
                                    Text("I Borrowed from \(friend.name)").tag(false)
                                }
                                .pickerStyle(.segmented)
                                TextField("What was it for? (e.g. Tickets, Rent)", text: $newLoanTitle)
                                TextField("Amount ($)", text: $newLoanAmount)
                                    .h2DecimalKeyboard()
                                TextField("Notes (optional)", text: $newLoanNote)
                                Toggle("Log money movement in Transactions", isOn: $newLoanLogTx)
                                    .tint(store.activeAccent.primary)
                                Button("Save IOU") {
                                    let amt = AppDataStore.parseIncomingAmount(newLoanAmount) ?? 0
                                    guard amt > 0 else { return }
                                    store.addFriendLoan(
                                        friendId: friend.id,
                                        title: newLoanTitle,
                                        amount: amt,
                                        youLent: newLoanYouLent,
                                        notes: newLoanNote.isEmpty ? nil : newLoanNote,
                                        logTransaction: newLoanLogTx
                                    )
                                    newLoanTitle = ""
                                    newLoanAmount = ""
                                    newLoanNote = ""
                                    showingNewLoan = false
                                    bannerMessage = "Saved IOU entry."
                                    H2Haptic.success()
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(store.activeAccent.primary)
                                .disabled((AppDataStore.parseIncomingAmount(newLoanAmount) ?? 0) <= 0)
                            } header: {
                                Text("New IOU")
                            }
                            .listRowBackground(H2Theme.obsidianSurface)
                        }

                        if let bannerMessage {
                            Section {
                                Text(bannerMessage)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.green)
                            }
                            .listRowBackground(H2Theme.obsidianSurface)
                        }

                        Section {
                            if friend.loanEntries.isEmpty {
                                Text("No direct loans or IOUs yet. Add one above to track money lent or borrowed, including partial paybacks.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(friend.loanEntries) { (entry: FriendLoanEntry) in
                                    loanRow(entry, friend: friend)
                                }
                            }
                        } header: {
                            Text("Loans & Paybacks")
                        }
                        .listRowBackground(H2Theme.obsidianSurface)
                    }
                    .h2HideScrollBackground()
                }
            }
            .navigationTitle("Friend IOUs & Paybacks")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $entryToEdit) { entry in
                EditFriendLoanSheet(
                    friendId: friendId,
                    friendName: friend?.name ?? "",
                    entry: entry,
                    onSaved: { message in
                        bannerMessage = message
                    }
                )
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }

    @ViewBuilder
    private func loanRow(_ entry: FriendLoanEntry, friend: FriendContact) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                    Text(entry.youLent ? "They owe you" : "You owe them")
                        .font(.caption2.bold())
                        .foregroundStyle(entry.youLent ? .green : .orange)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(entry.remainingAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .foregroundStyle(entry.isSettled ? Color.secondary : (entry.youLent ? Color.green : Color.orange))
                    Text("of \(entry.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Button {
                    entryToEdit = entry
                } label: {
                    Image(systemName: "pencil")
                        .font(.caption.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                        .padding(7)
                        .background(store.activeAccent.primary.opacity(0.16))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit IOU")
            }
            .contentShape(Rectangle())
            .onTapGesture {
                entryToEdit = entry
            }

            if let notes = entry.notes, !notes.isEmpty {
                Text(notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if entry.amount > 0 {
                ProgressView(value: min(entry.paidAmount / entry.amount, 1.0))
                    .tint(entry.isSettled ? .green : store.activeAccent.inkHighlight)
            }

            if !entry.isSettled {
                if paybackEntryId == entry.id {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            TextField("Payback amount", text: $paybackAmountText)
                                .h2DecimalKeyboard()
                            Button("Half") {
                                paybackAmountText = String(format: "%.2f", entry.remainingAmount / 2.0)
                            }
                            .font(.caption.bold())
                            Button("Full") {
                                paybackAmountText = String(format: "%.2f", entry.remainingAmount)
                            }
                            .font(.caption.bold())
                        }
                        Toggle("Via Interac e-Transfer", isOn: $paybackViaETransfer)
                            .font(.caption)
                        Toggle("Log in Transactions", isOn: $paybackLogTx)
                            .font(.caption)
                        HStack {
                            Button("Apply Payback") {
                                let amt = AppDataStore.parseIncomingAmount(paybackAmountText) ?? entry.remainingAmount
                                store.recordFriendLoanPayback(
                                    friendId: friend.id,
                                    entryId: entry.id,
                                    amount: amt,
                                    viaETransfer: paybackViaETransfer,
                                    logTransaction: paybackLogTx
                                )
                                paybackEntryId = nil
                                paybackAmountText = ""
                                bannerMessage = "Recorded payback."
                                H2Haptic.success()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)

                            Button("Cancel") { paybackEntryId = nil }
                                .buttonStyle(.bordered)
                        }
                    }
                    .padding(.top, 4)
                } else {
                    HStack {
                        Button("Record Payback") {
                            paybackEntryId = entry.id
                            paybackAmountText = String(format: "%.2f", entry.remainingAmount)
                        }
                        .buttonStyle(.bordered)
                        .tint(.green)

                        Button("Bank e-Transfer") {
                            openURL(preferredBank.entryURL)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            entryToEdit = entry
                        } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        .buttonStyle(.bordered)
                        .tint(store.activeAccent.inkHighlight)
                    }
                    .font(.caption.bold())
                }
            } else {
                HStack {
                    Label("Settled", systemImage: "checkmark.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                    Spacer()
                    Button {
                        entryToEdit = entry
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    .font(.caption.bold())
                    .buttonStyle(.bordered)
                    .tint(store.activeAccent.inkHighlight)
                }
            }

            if !entry.payments.isEmpty {
                ForEach(Array(entry.payments.prefix(3))) { p in
                    HStack {
                        Text("Paid \(p.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))\(p.viaETransfer ? " via e-Transfer" : "")")
                        Spacer()
                        Text(p.date, style: .date)
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .contextMenu {
            Button {
                entryToEdit = entry
            } label: {
                Label("Edit IOU", systemImage: "pencil")
            }
            if !entry.isSettled {
                Button {
                    paybackEntryId = entry.id
                    paybackAmountText = String(format: "%.2f", entry.remainingAmount)
                } label: {
                    Label("Record Payback", systemImage: "arrow.down.circle")
                }
            }
            Button(role: .destructive) {
                store.deleteFriendLoan(friendId: friend.id, entryId: entry.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", role: .destructive) {
                store.deleteFriendLoan(friendId: friend.id, entryId: entry.id)
            }
            Button("Edit") {
                entryToEdit = entry
            }
            .tint(store.activeAccent.primary)
        }
    }
}

struct EditFriendLoanSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    let friendId: UUID
    let friendName: String
    let entry: FriendLoanEntry
    var onSaved: (String) -> Void = { _ in }

    @State private var youLent: Bool
    @State private var title: String
    @State private var amountText: String
    @State private var paidAmountText: String
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var notes: String

    init(friendId: UUID, friendName: String, entry: FriendLoanEntry, onSaved: @escaping (String) -> Void = { _ in }) {
        self.friendId = friendId
        self.friendName = friendName
        self.entry = entry
        self.onSaved = onSaved
        _youLent = State(initialValue: entry.youLent)
        _title = State(initialValue: entry.title)
        _amountText = State(initialValue: String(format: "%.2f", entry.amount))
        _paidAmountText = State(initialValue: String(format: "%.2f", entry.paidAmount))
        _hasDueDate = State(initialValue: entry.dueDate != nil)
        _dueDate = State(initialValue: entry.dueDate ?? Date())
        _notes = State(initialValue: entry.notes ?? "")
    }

    private var currentEntry: FriendLoanEntry? {
        store.friends.first(where: { $0.id == friendId })?.loanEntries.first(where: { $0.id == entry.id }) ?? entry
    }

    private var parsedAmount: Double {
        AppDataStore.parseIncomingAmount(amountText) ?? HalalMath.amount(amountText) ?? 0
    }

    private var parsedPaidAmount: Double {
        AppDataStore.parseIncomingAmount(paidAmountText) ?? HalalMath.amount(paidAmountText) ?? 0
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    Section("Friend IOU Details") {
                        Picker("Direction", selection: $youLent) {
                            Text("I Lent to \(friendName)").tag(true)
                            Text("I Borrowed from \(friendName)").tag(false)
                        }
                        .pickerStyle(.segmented)

                        TextField("What was it for? (e.g. Tickets, Rent)", text: $title)
                        TextField("Amount ($)", text: $amountText)
                            .h2DecimalKeyboard()
                        TextField("Already Paid ($)", text: $paidAmountText)
                            .h2DecimalKeyboard()

                        HStack(spacing: 10) {
                            Button("Mark Settled") {
                                if parsedAmount > 0 {
                                    paidAmountText = String(format: "%.2f", parsedAmount)
                                }
                            }
                            .buttonStyle(.bordered)
                            .tint(.green)
                            .disabled(parsedAmount <= 0)

                            Button("Reset Paid") {
                                paidAmountText = "0.00"
                            }
                            .buttonStyle(.bordered)
                            .tint(.orange)
                        }
                        .font(.caption.bold())
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section("Schedule & Notes") {
                        Toggle("Track Due Date", isOn: $hasDueDate)
                            .tint(store.activeAccent.primary)
                        if hasDueDate {
                            DatePicker("Due Date", selection: $dueDate, displayedComponents: .date)
                        }
                        TextField("Notes (optional)", text: $notes, axis: .vertical)
                            .lineLimit(2...4)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    if let liveEntry = currentEntry, !liveEntry.payments.isEmpty {
                        Section("Payments") {
                            ForEach(liveEntry.payments) { p in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(p.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                            .font(.subheadline.bold())
                                        Text(p.date.formatted(date: .abbreviated, time: .omitted) + (p.viaETransfer ? " • e-Transfer" : ""))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button(role: .destructive) {
                                        store.deleteFriendLoanPayment(friendId: friendId, entryId: liveEntry.id, paymentId: p.id)
                                        if let updated = currentEntry {
                                            paidAmountText = String(format: "%.2f", updated.paidAmount)
                                        }
                                    } label: {
                                        Image(systemName: "trash")
                                            .foregroundStyle(.red)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .listRowBackground(H2Theme.obsidianSurface)
                    }

                    Section {
                        Button("Delete", role: .destructive) {
                            store.deleteFriendLoan(friendId: friendId, entryId: entry.id)
                            onSaved("Deleted IOU entry.")
                            dismiss()
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                .h2HideScrollBackground()
            }
            .navigationTitle("Edit IOU")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard parsedAmount > 0 else { return }
                        store.updateFriendLoan(
                            friendId: friendId,
                            entryId: entry.id,
                            title: title,
                            amount: parsedAmount,
                            youLent: youLent,
                            paidAmount: parsedPaidAmount,
                            dueDate: hasDueDate ? dueDate : nil,
                            notes: notes
                        )
                        onSaved("Updated IOU entry.")
                        H2Haptic.success()
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(parsedAmount <= 0)
                }
            }
        }
    }
}

// MARK: - Friend editor

struct FriendEditor: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State var friend: FriendContact

    private let emojis = ["🙂", "😎", "🤠", "🧑‍🎤", "🦊", "🐼", "🐯", "🌟", "🔥", "💜"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Friend") {
                    TextField("Name", text: $friend.name)
                    TextField("e-Transfer email or mobile", text: $friend.eTransferHandle)
                        .autocorrectionDisabled()
                        .h2URLKeyboard()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(emojis, id: \.self) { e in
                                Button(e) { friend.emoji = e }
                                    .font(.title2)
                                    .padding(6)
                                    .background(friend.emoji == e ? store.activeAccent.primary.opacity(0.35) : .clear)
                                    .clipShape(Circle())
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.friends.contains(where: { $0.id == friend.id }) ? "Edit Friend" : "Add Friend")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        friend.name = friend.name.trimmingCharacters(in: .whitespaces)
                        if store.friends.contains(where: { $0.id == friend.id }) {
                            store.updateFriend(friend)
                        } else {
                            store.addFriend(friend)
                        }
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(friend.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}
