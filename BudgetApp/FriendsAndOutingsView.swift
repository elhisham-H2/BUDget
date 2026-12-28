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
    @State private var copiedMessage: String?
    @State private var transferMessage: String?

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
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    Spacer()
                    Label("LIVE", systemImage: "dot.radiowaves.left.and.right")
                        .font(.system(size: 10, weight: .black, design: .rounded))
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
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(H2Theme.primaryText)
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
        .font(.system(.subheadline, design: .rounded, weight: .bold))
    }

    // MARK: Friends

    private var friendsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("FRIENDS")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(store.activeAccent.inkHighlight)
            if store.friends.isEmpty {
                Text("Add friends with their e-Transfer email or phone so you can split bills and request money in one tap.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(store.friends) { friend in
                let owed = store.amountOwed(byFriend: friend.id)
                HStack(spacing: 12) {
                    Text(friend.emoji)
                        .font(.title2)
                        .frame(width: 42, height: 42)
                        .background((Color(hex: friend.colorHex) ?? .blue).opacity(0.25))
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(friend.name).font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(H2Theme.primaryText)
                        Text(friend.eTransferHandle.isEmpty ? "No e-Transfer contact" : friend.eTransferHandle)
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if owed > 0 {
                        Menu {
                            requestMenu(friend: friend, amount: owed, reason: "our recent splits")
                        } label: {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text("owes you").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                                Text(owed.formattedCurrency(privacyHidden: store.isPrivacyMode))
                                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                    .foregroundStyle(.green)
                            }
                        }
                    } else {
                        Text("settled").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)
                .contextMenu {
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
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(store.activeAccent.inkHighlight)
            }
            ForEach(store.friendSplits) { split in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(split.title).font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(H2Theme.primaryText)
                        Spacer()
                        Text(split.totalAmount.formattedCurrency(privacyHidden: store.isPrivacyMode)).font(.subheadline.monospacedDigit())
                    }
                    if let notes = split.notes { Text(notes).font(.caption2).foregroundStyle(.secondary) }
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
                        Text(copiedMessage).font(.caption2).foregroundStyle(.green)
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
        VStack(alignment: .leading, spacing: 10) {
            Label("INTERAC e-TRANSFER", systemImage: "arrow.left.arrow.right.circle.fill")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(store.activeAccent.inkHighlight)
            TextField("Your e-Transfer email or phone (shown in requests)", text: $myHandle)
                .textContentType(.emailAddress)
                .autocorrectionDisabled()
                .h2URLKeyboard()
                .padding(10)
                .background(H2Theme.obsidianElevated)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Picker("Your bank", selection: $preferredBankRaw) {
                ForEach(ETransferBank.allCases) { Text($0.rawValue).tag($0.rawValue) }
            }
            .pickerStyle(.menu)
            Button {
                openURL(preferredBank.entryURL)
            } label: {
                Label("Open \(preferredBank.rawValue) to send or request", systemImage: "arrow.up.forward.app.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(store.activeAccent.primary)
            Text("Interac doesn't offer a public payment link, so BUDget prepares the request message (amount, reason and your e-Transfer contact) and opens your bank. Money only moves inside your bank's app.")
                .font(.caption2).foregroundStyle(.secondary)

            Divider()
            Text("Log e-Transfers by themselves")
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(H2Theme.primaryText)
            Text("1. In Shortcuts, tap Automation → + and choose Email (Apple Mail) or Message.\n2. Set \"Subject Contains\" or \"Message Contains\" to e-Transfer, and pick Run Immediately.\n3. Add BUDget's \"Log e-Transfer\" action and set Message to Shortcut Input.\n\nBUDget reads the amount and name. If it matches what a friend owes you, their share is marked paid.")
                .font(.caption).foregroundStyle(.secondary)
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
