import SwiftUI

struct FamilyAndSplitView: View {
    private enum SplitFilter: String, CaseIterable, Identifiable {
        case all = "All", unsettled = "Unsettled", settled = "Settled"
        var id: String { rawValue }
    }

    @EnvironmentObject var store: AppDataStore

    @State private var splitFilter: SplitFilter = .all
    @State private var showingAddMember = false
    @State private var memberToEdit: FamilyMember?
    @State private var showingCreateSplit = false
    @State private var pinPromptMember: FamilyMember?
    @State private var pinInput = ""
    @State private var pinError = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                // Active Family Mode Banner (if inside Kid / Spouse view)
                if let activeMember = store.activeFamilyMemberView {
                    HStack(spacing: 12) {
                        Text(activeMember.avatarEmoji)
                            .font(.title)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(activeMember.name) • \(activeMember.role.rawValue)")
                                .h2Heading()
                            Text("Remaining Allowance: \(activeMember.remainingAllowance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                .font(.caption)
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        Spacer()
                        Button("Exit View") {
                            store.exitFamilyMemberView()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)
                    }
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent, glow: 0.28)
                }

                // Household Financial Overview Hero
                householdOverviewHero

                // Household Members & Kid/Spouse Accounts
                householdSection

                // Bill Splitting & Settlement Board
                billSplittingSection

                // Share App / Household Invite Card
                shareAppSection

                Color.clear.frame(height: 80)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .sheet(isPresented: $showingAddMember) {
            AddEditFamilyMemberSheet()
                .h2Sheet(store)
        }
        .sheet(item: $memberToEdit) { member in
            AddEditFamilyMemberSheet(memberToEdit: member)
                .h2Sheet(store)
        }
        .sheet(isPresented: $showingCreateSplit) {
            CreateBillSplitSheet()
                .h2Sheet(store)
        }
        .alert("Enter \(pinPromptMember?.name ?? "")'s PIN", isPresented: Binding(
            get: { pinPromptMember != nil },
            set: { if !$0 { pinPromptMember = nil; pinInput = ""; pinError = false } }
        )) {
            SecureField("PIN", text: $pinInput)
            Button("Enter View") {
                if let member = pinPromptMember,
                   (member.pinCode.isEmpty || member.pinCode == pinInput) {
                    store.enterFamilyMemberView(member)
                    pinPromptMember = nil
                    pinInput = ""
                } else {
                    pinError = true
                }
            }
            Button("Cancel", role: .cancel) {
                pinPromptMember = nil
                pinInput = ""
            }
        } message: {
            Text(pinError ? "Incorrect PIN. Try again." : "Switches into this family member's budget & allowance mode.")
        }
    }

    private var householdOverviewHero: some View {
        let totalBudget = store.totalFamilyAllowanceBudget
        let totalSpent = store.totalFamilySpentThisMonth
        let remaining = max(0, totalBudget - totalSpent)
        let progress = totalBudget > 0 ? min(max(totalSpent / totalBudget, 0), 1.0) : 0

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.l("FAMILY WORKSPACE").uppercased())
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                        .kerning(1.1)
                    Text(totalBudget > 0 ? "\(store.money(remaining)) \(store.l("allowance left"))" : store.l("Household & Bill Hub"))
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                        .foregroundStyle(H2Theme.primaryText)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(store.money(store.totalOwedToYouFromSplits))
                        .font(.system(.callout, design: .rounded, weight: .heavy))
                        .foregroundStyle(store.totalOwedToYouFromSplits > 0 ? .green : .secondary)
                    Text(store.l("Owed to You"))
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                }
            }

            if totalBudget > 0 {
                ProgressView(value: progress)
                    .tint(progress >= 0.9 ? .red : store.activeAccent.inkHighlight)
                HStack {
                    Text("\(store.l("Spent")): \(store.money(totalSpent))")
                    Spacer()
                    Text("\(store.l("Budget")): \(store.money(totalBudget))")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Button {
                    showingAddMember = true
                } label: {
                    Label(store.l("Add Member"), systemImage: "person.badge.plus")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)

                Button {
                    showingCreateSplit = true
                } label: {
                    Label(store.l("Split Bill"), systemImage: "arrow.triangle.branch")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .tint(store.activeAccent.inkHighlight)

                if !store.familyMembers.isEmpty && totalSpent > 0 {
                    Button {
                        withAnimation { store.resetFamilyMonthlySpend() }
                        H2Haptic.tap()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .tint(.secondary)
                    .accessibilityLabel(store.l("Reset Month"))
                }
            }
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent, glow: 0.18)
    }

    private var householdSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Family & sub-accounts")
                        .h2Heading()
                    Text("Wife / Spouse, Kids Allowance & Roommates")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    showingAddMember = true
                } label: {
                    Label("Add Member", systemImage: "person.badge.plus")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)
            }

            if store.familyMembers.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "person.3.fill")
                        .font(.largeTitle)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    Text("Invite Family or Add Kids Allowance")
                        .h2Heading()
                    Text("Give your spouse shared access or create a kid-safe allowance profile with spending caps and bill splitting.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Add Family Member") {
                        showingAddMember = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)
                }
                .frame(maxWidth: .infinity)
                .padding(20)
                .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
            } else {
                ForEach(store.familyMembers) { member in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Text(member.avatarEmoji)
                                .font(.title2)
                                .frame(width: 44, height: 44)
                                .background(member.color.opacity(0.24))
                                .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(member.name)
                                        .h2Heading()
                                    Text(member.role.rawValue.uppercased())
                                        .font(.system(size: 12, weight: .black, design: .rounded))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(member.color.opacity(0.25))
                                        .foregroundStyle(member.color)
                                        .clipShape(Capsule())
                                }

                                Text("Allowance: \(member.monthlyAllowance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) • Spent: \(member.spentThisMonth.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Button("Open") {
                                pinPromptMember = member
                            }
                            .font(.caption.bold())
                            .buttonStyle(.bordered)
                            .tint(store.activeAccent.inkHighlight)
                        }

                        ProgressView(value: member.allowanceProgress)
                            .tint(member.allowanceProgress >= 1.0 ? .red : store.activeAccent.inkHighlight)

                        HStack(spacing: 8) {
                            Button {
                                var updated = member
                                updated.spentThisMonth += 10
                                store.updateFamilyMember(updated)
                                H2Haptic.tap()
                            } label: {
                                Text("- \(store.money(10))")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                            }
                            .buttonStyle(.bordered)
                            .tint(.orange)

                            Button {
                                var updated = member
                                updated.monthlyAllowance += 10
                                store.updateFamilyMember(updated)
                                H2Haptic.success()
                            } label: {
                                Text("+ \(store.money(10))")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                            }
                            .buttonStyle(.bordered)
                            .tint(.green)

                            Spacer()

                            Text("\(Int(member.allowanceProgress * 100))% used")
                                .font(.caption2.bold())
                                .foregroundStyle(member.allowanceProgress >= 0.9 ? .red : .secondary)
                        }
                    }
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent, glow: 0.14)
                    .contextMenu {
                        Button {
                            memberToEdit = member
                        } label: {
                            Label("Edit Member", systemImage: "pencil")
                        }
                        Button {
                            var updated = member
                            updated.spentThisMonth += 10
                            store.updateFamilyMember(updated)
                        } label: {
                            Label("Log \(store.money(10)) Spend", systemImage: "minus.circle")
                        }
                        Button {
                            var updated = member
                            updated.monthlyAllowance += 25
                            store.updateFamilyMember(updated)
                        } label: {
                            Label("Add \(store.money(25)) Reward", systemImage: "plus.circle")
                        }
                        Button(role: .destructive) {
                            store.deleteFamilyMember(id: member.id)
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }

    private var billSplittingSection: some View {
        let filteredSplits: [SharedBillSplit] = {
            switch splitFilter {
            case .all: return store.billSplits
            case .unsettled: return store.billSplits.filter { $0.shares.contains { !$0.isPaid } }
            case .settled: return store.billSplits.filter { $0.shares.allSatisfy(\.isPaid) }
            }
        }()

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bill splits & reimbursements")
                        .h2Heading()
                    Text("Owed to You: \(store.totalOwedToYouFromSplits.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(store.totalOwedToYouFromSplits > 0 ? .green : .secondary)
                }
                Spacer()
                Button {
                    showingCreateSplit = true
                } label: {
                    Label("Split Bill", systemImage: "arrow.triangle.branch")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)
            }

            if !store.billSplits.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(SplitFilter.allCases) { filter in
                            let selected = splitFilter == filter
                            Button {
                                splitFilter = filter
                            } label: {
                                Text(store.l(filter.rawValue))
                                    .font(.caption.bold())
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 5)
                                    .background(selected ? store.activeAccent.primary : H2Theme.obsidianSurface, in: Capsule())
                                    .foregroundStyle(selected ? .white : .secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if filteredSplits.isEmpty {
                HStack {
                    Image(systemName: "person.2.wave.2.fill")
                        .font(.title2)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.billSplits.isEmpty ? "No Active Bill Splits" : "No Matching Splits")
                            .font(.subheadline.bold())
                            .foregroundStyle(H2Theme.primaryText)
                        Text(store.billSplits.isEmpty ? "Split Rent, Dinner, Streaming, or Internet Bills evenly or by custom shares." : "Try another filter above.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(16)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
            } else {
                ForEach(filteredSplits) { split in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(split.title)
                                    .h2Heading()
                                Text("Total: \(split.totalAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) • Paid by \(split.paidByName)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if split.shares.filter({ !$0.isPaid }).count > 1 {
                                Button("Settle All") {
                                    withAnimation { store.settleAllShares(splitId: split.id) }
                                    H2Haptic.success()
                                }
                                .font(.caption2.bold())
                                .buttonStyle(.borderedProminent)
                                .tint(.green)
                            }
                            ShareLink(item: splitShareText(split)) {
                                Image(systemName: "square.and.arrow.up")
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                        }

                        ForEach(split.shares) { share in
                            HStack {
                                Text(share.memberName)
                                    .font(.subheadline)
                                    .foregroundStyle(H2Theme.primaryText)
                                Spacer()
                                Text(share.shareAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                    .font(.subheadline.bold())
                                    .foregroundStyle(share.isPaid ? .green : .orange)

                                Button {
                                    store.toggleSplitSharePaid(splitId: split.id, shareId: share.id)
                                } label: {
                                    Text(share.isPaid ? "Paid" : "Mark Paid")
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(share.isPaid ? .green : store.activeAccent.primary)
                            }
                            .padding(.top, 2)
                        }
                    }
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                    .contextMenu {
                        Button(role: .destructive) {
                            store.deleteBillSplit(id: split.id)
                        } label: {
                            Label("Delete Split", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }

    private var shareAppSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "square.and.arrow.up.circle.fill")
                    .font(.title2)
                    .foregroundStyle(store.activeAccent.inkHighlight)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Share BUDget With Family")
                        .h2Heading()
                    Text("Invite family, roommates, or friends to track and split shared bills.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            let shareSummary = "Join me on BUDget! Track budgets and split shared bills easily. Deep link: budgetapp://tab/family"
            ShareLink(item: shareSummary) {
                Label("Share Household Invite", systemImage: "paperplane.fill")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(store.activeAccent.primary)
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private func splitShareText(_ split: SharedBillSplit) -> String {
        let lines = split.shares.map {
            "- \($0.memberName): \($0.shareAmount.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier)) (\($0.isPaid ? "Settled" : "Pending"))"
        }.joined(separator: "\n")
        return "BUDget Split — \(split.title)\nTotal: \(split.totalAmount.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier))\n\(lines)"
    }
}

struct AddEditFamilyMemberSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    var memberToEdit: FamilyMember?

    @State private var name = ""
    @State private var role: AccountRole = .spouse
    @State private var avatarEmoji = "💜"
    @State private var allowanceString = "300"
    @State private var pinCode = "1234"
    @State private var alsoCreateLoginProfile = true
    @State private var isUnder13 = true

    private let emojis = ["💜", "👑", "👩", "👨", "🧒", "👧", "🎓", "🕹️", "💎"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Family Member") {
                    TextField("Member Name", text: $name)
                    Picker("Role", selection: $role) {
                        Text("Spouse / Partner").tag(AccountRole.spouse)
                        Text("Kid / Teen").tag(AccountRole.kid)
                        Text(store.l("Parent")).tag(AccountRole.parent)
                        Text("Roommate").tag(AccountRole.roommate)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(emojis, id: \.self) { em in
                                Text(em)
                                    .font(.title2)
                                    .frame(width: 40, height: 40)
                                    .background(avatarEmoji == em ? store.activeAccent.primary.opacity(0.35) : Color.white.opacity(0.06))
                                    .clipShape(Circle())
                                    .onTapGesture { avatarEmoji = em }
                            }
                        }
                    }
                }

                if role == .kid {
                    Section {
                        Toggle(store.l("Under 13"), isOn: $isUnder13).tint(store.activeAccent.primary)
                    } footer: {
                        Text(store.l("They get Kids View: their allowance, what they bought and a savings jar. No AI, maps, links, purchases or location. Only a grown-up can leave it."))
                    }
                }

                Section("Allowance & Security") {
                    TextField("Monthly Allowance", text: $allowanceString)
                        .h2DecimalKeyboard()
                    TextField("Quick-Switch PIN (4–8 digits)", text: Binding(
                        get: { pinCode },
                        set: { pinCode = String($0.filter(\.isNumber).prefix(8)) }
                    ))
                    .h2DecimalKeyboard()
                    if memberToEdit == nil {
                        Toggle("Also Create Separate Sign-In Account", isOn: $alsoCreateLoginProfile)
                            .tint(store.activeAccent.primary)
                    }
                }
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(memberToEdit == nil ? "Add Family Member" : "Edit Member")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let cleanName = name.trimmingCharacters(in: .whitespaces)
                        guard !cleanName.isEmpty else { return }
                        let allowance = Double(allowanceString) ?? 250

                        var linkedId = memberToEdit?.linkedAccountId
                        if memberToEdit == nil && alsoCreateLoginProfile {
                            let parent = store.activeProfile
                            let newAcc = store.createFreshAccount(
                                displayName: cleanName,
                                username: cleanName.lowercased().replacingOccurrences(of: " ", with: ""),
                                email: "",
                                password: pinCode,
                                role: role,
                                avatarEmoji: avatarEmoji,
                                currency: store.activeProfile?.currency ?? .cad,
                                themeAccent: store.activeAccent,
                                includeStarterCategories: true,
                                monthlyAllowanceCap: role == .kid ? allowance : nil
                            )
                            linkedId = newAcc.id
                            // Return immediately back to owner profile after provisioning kid/spouse vault
                            if let parent {
                                store.quickSignIn(profile: parent)
                            }
                        }

                        let member = FamilyMember(
                            id: memberToEdit?.id ?? UUID(),
                            name: cleanName,
                            role: role,
                            avatarEmoji: avatarEmoji,
                            monthlyAllowance: allowance,
                            spentThisMonth: memberToEdit?.spentThisMonth ?? 0,
                            pinCode: pinCode,
                            linkedAccountId: linkedId,
                            colorHex: role.badgeColorHex
                        )
                        if role == .kid { KidsHomeView.setUnder13(isUnder13, for: [member.id, linkedId].compactMap { $0 }) }
                        if memberToEdit != nil {
                            store.updateFamilyMember(member)
                        } else {
                            store.addFamilyMember(member)
                        }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let m = memberToEdit {
                    name = m.name
                    role = m.role
                    avatarEmoji = m.avatarEmoji
                    allowanceString = String(format: "%.0f", m.monthlyAllowance)
                    pinCode = m.pinCode
                    isUnder13 = KidsHomeView.isUnder13(m.id)
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }
}

struct CreateBillSplitSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var title = ""
    @State private var totalAmountString = ""
    @State private var participantNamesText = ""
    @State private var includeSelfInSplit = true
    @State private var logToLedger = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Bill / Expense to Split") {
                    TextField("Title (e.g. Dinner, Home Internet)", text: $title)
                    TextField("Total Amount", text: $totalAmountString)
                        .h2DecimalKeyboard()
                    TextField("Names (comma separated)", text: $participantNamesText)
                    Toggle("Include Yourself in Split", isOn: $includeSelfInSplit)
                        .tint(store.activeAccent.primary)
                    Toggle("Also Log Expense in Ledger", isOn: $logToLedger)
                        .tint(store.activeAccent.primary)
                }

                if !store.familyMembers.isEmpty {
                    Section("Tap Family Members to Add") {
                        ForEach(store.familyMembers) { member in
                            Button {
                                if participantNamesText.isEmpty {
                                    participantNamesText = member.name
                                } else if !participantNamesText.localizedCaseInsensitiveContains(member.name) {
                                    participantNamesText += ", \(member.name)"
                                }
                            } label: {
                                Label("\(member.avatarEmoji) \(member.name)", systemImage: "plus.circle")
                            }
                        }
                    }
                }
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Split a Bill")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create Split") {
                        let total = Double(totalAmountString) ?? 0
                        let names = participantNamesText
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        guard total > 0, !names.isEmpty else { return }

                        let divisor = Double(names.count + (includeSelfInSplit ? 1 : 0))
                        let perPerson = (total / max(1, divisor) * 100).rounded() / 100
                        let shares = names.map { name in
                            BillSplitShare(memberName: name, shareAmount: perPerson, isPaid: false)
                        }
                        let split = SharedBillSplit(
                            title: title.isEmpty ? "Shared Expense" : title,
                            totalAmount: total,
                            paidByName: store.activeProfile?.displayName ?? "You",
                            categoryName: "Subscriptions",
                            shares: shares
                        )
                        store.createBillSplit(split, logExpenseTransaction: logToLedger)
                        dismiss()
                    }
                    .disabled((Double(totalAmountString) ?? 0) <= 0 || participantNamesText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }
}
