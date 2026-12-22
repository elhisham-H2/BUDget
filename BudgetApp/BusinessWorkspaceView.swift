import SwiftUI

struct BusinessWorkspaceView: View {
    @EnvironmentObject var store: AppDataStore

    @State private var activeSection = 0 // 0 = Claims & Approvals, 1 = Team & Access, 2 = Invoices & VAT
    @State private var showingSubmitClaim = false
    @State private var showingAddMember = false
    @State private var memberToEdit: BusinessTeamMember? = nil
    @State private var showingAddInvoice = false
    @State private var pinPromptMember: BusinessTeamMember? = nil
    @State private var pinInput = ""
    @State private var pinError = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                // Active Role / Preview Banner
                roleStatusBanner

                // Executive Overview or Employee Spend Cap Card
                if store.isEmployeeRestrictedMode {
                    employeeCapOverviewCard
                } else {
                    executiveOverviewCard
                }

                // Quick Starter Prompt if empty
                if store.businessMembers.isEmpty && store.expenseClaims.isEmpty && store.businessInvoices.isEmpty && !store.isEmployeeRestrictedMode {
                    emptyStarterCard
                }

                // Sub-navigation Picker
                Picker("Business Section", selection: $activeSection) {
                    Text("\(store.l("Expense Claims")) (\(store.pendingExpenseClaimsCount))").tag(0)
                    Text("\(store.l("Team Members")) (\(store.businessMembers.count))").tag(1)
                    if !store.isEmployeeRestrictedMode {
                        Text("\(store.l("Client Invoices")) (\(store.businessInvoices.count))").tag(2)
                    }
                }
                .pickerStyle(.segmented)

                if activeSection == 0 {
                    claimsAndApprovalSection
                } else if activeSection == 1 {
                    teamAndRolesSection
                } else if !store.isEmployeeRestrictedMode {
                    invoicesAndTaxSection
                }

                Color.clear.frame(height: 85)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .sheet(isPresented: $showingSubmitClaim) {
            SubmitExpenseClaimSheet()
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
        }
        .sheet(isPresented: $showingAddMember) {
            AddEditBusinessMemberSheet()
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
        }
        .sheet(item: $memberToEdit) { member in
            AddEditBusinessMemberSheet(memberToEdit: member)
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
        }
        .sheet(isPresented: $showingAddInvoice) {
            AddBusinessInvoiceSheet()
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
        }
        .alert("Enter \(pinPromptMember?.name ?? "")'s PIN", isPresented: Binding(
            get: { pinPromptMember != nil },
            set: { if !$0 { pinPromptMember = nil; pinInput = ""; pinError = false } }
        )) {
            SecureField("PIN", text: $pinInput)
            Button(store.l("Role Preview")) {
                if let member = pinPromptMember,
                   (member.pinCode.isEmpty || member.pinCode == pinInput) {
                    store.enterBusinessMemberView(member)
                    pinPromptMember = nil
                    pinInput = ""
                } else {
                    pinError = true
                }
            }
            Button(store.l("Cancel"), role: .cancel) {
                pinPromptMember = nil
                pinInput = ""
            }
        } message: {
            Text(pinError ? "Incorrect PIN. Try again." : "Preview the app with this team member's role & permissions.")
        }
    }

    // MARK: - Banners & Overview Cards

    @ViewBuilder
    private var roleStatusBanner: some View {
        if let activeMember = store.activeBusinessMemberView {
            HStack(spacing: 12) {
                Text(activeMember.avatarEmoji)
                    .font(.title)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(activeMember.name) • \(store.l(activeMember.role.rawValue))")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    Text("\(activeMember.department) • \(store.l("Spending Cap")): \(activeMember.remainingLimit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                        .font(.caption)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                Spacer()
                Button(store.l("Exit View")) {
                    store.exitBusinessMemberView()
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent, glow: 0.24)
        } else if !store.businessMembers.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: store.effectiveRole.iconName)
                    .foregroundStyle(store.activeAccent.inkHighlight)
                    .font(.headline)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(store.l(store.effectiveRole.rawValue))")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    Text(store.canApproveExpenses ? "Full executive ledger, approvals & VAT control" : "Submit expense claims within your cap")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Menu {
                    ForEach(store.businessMembers) { member in
                        Button {
                            store.enterBusinessMemberView(member)
                        } label: {
                            Label("\(member.avatarEmoji) \(member.name) (\(member.role.rawValue))", systemImage: member.role.iconName)
                        }
                    }
                } label: {
                    Label(store.l("Role Preview"), systemImage: "person.badge.key.fill")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(store.activeAccent.primary.opacity(0.18))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                        .clipShape(Capsule())
                }
            }
            .padding(12)
            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent, glow: 0.12)
        }
    }

    private var executiveOverviewCard: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.l("BUSINESS WORKSPACE").uppercased())
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(store.activeAccent.highlight)
                        .kerning(1.2)
                    Text(store.l("Net Profit"))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                }
                Spacer()
                Text(store.netBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(store.netBalance >= 0 ? .green : .pink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background((store.netBalance >= 0 ? Color.green : Color.pink).opacity(0.2))
                    .clipShape(Capsule())
            }

            Divider().overlay(Color.white.opacity(0.16))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                BusinessMetricTile(
                    title: store.l("Revenue"),
                    value: store.totalIncome.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier),
                    color: .green,
                    icon: "arrow.down.left.circle.fill"
                )
                BusinessMetricTile(
                    title: store.l("Outstanding Receivables"),
                    value: store.businessOutstandingReceivables.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier),
                    color: .cyan,
                    icon: "doc.text.fill"
                )
                BusinessMetricTile(
                    title: store.l("Team Spend"),
                    value: store.businessTeamBurnTotal.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier),
                    color: .orange,
                    icon: "person.3.fill"
                )
                BusinessMetricTile(
                    title: "\(store.l("VAT / Tax Reserve")) (\(Int(store.businessTaxRatePercent))%)",
                    value: store.businessTaxCollectedReserve.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier),
                    color: store.activeAccent.highlight,
                    icon: "percent"
                )
            }
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [
                    store.activeAccent.deepTint,
                    Color(red: 0.08, green: 0.04, blue: 0.18),
                    Color(red: 0.03, green: 0.015, blue: 0.07)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(H2Theme.borderGradient(accent: store.activeAccent), lineWidth: 1.2)
        )
        .shadow(color: store.activeAccent.primary.opacity(0.28), radius: 14, x: 0, y: 7)
    }

    private var employeeCapOverviewCard: some View {
        let member = store.activeBusinessMemberView
        let cap = member?.monthlySpendLimit ?? store.activeProfile?.monthlyAllowanceCap ?? store.totalBudgetLimit
        let spent = member?.spentThisMonth ?? store.totalExpense
        let remaining = max(0, cap - spent)
        let progress = cap > 0 ? min(max(spent / cap, 0), 1.0) : 0

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.l("Restricted Employee View"), systemImage: "lock.shield.fill")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(.teal)
                Spacer()
                Text(store.l("Employee"))
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.teal.opacity(0.2))
                    .foregroundStyle(.teal)
                    .clipShape(Capsule())
            }

            Text(store.l("Company profits, bank balances & admin approvals are hidden in Employee mode."))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Spending Cap"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(remaining.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) left")
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                        .foregroundStyle(H2Theme.primaryText)
                }
                Spacer()
                Text("\(spent.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) / \(cap.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                    .font(.caption.bold())
                    .foregroundStyle(progress >= 0.9 ? .red : .teal)
            }

            ProgressView(value: progress)
                .tint(progress >= 0.9 ? .red : .teal)

            Button {
                showingSubmitClaim = true
            } label: {
                Label(store.l("Submit Claim"), systemImage: "plus.circle.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
            }
            .buttonStyle(.borderedProminent)
            .tint(store.activeAccent.primary)
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var emptyStarterCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "building.2.crop.circle.fill")
                .font(.system(size: 40))
                .foregroundStyle(store.activeAccent.inkHighlight)

            Text("Launch Company Financial Controls")
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(H2Theme.primaryText)

            Text("Add Boss, Finance Manager, and Employee roles with spend limits, review expense claims, and track client VAT invoices.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 10) {
                Button("Load Sample Team & Claims") {
                    withAnimation {
                        store.seedSampleBusinessData()
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)

                Button(store.l("Add Team Member")) {
                    showingAddMember = true
                }
                .buttonStyle(.bordered)
                .tint(store.activeAccent.inkHighlight)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    // MARK: - Section 0: Expense Claims & Approval Queue

    private var claimsAndApprovalSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Approval Queue").uppercased())
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(.secondary)
                        .kerning(1.2)
                    Text("\(store.pendingExpenseClaimsCount) \(store.l("Pending Claims"))")
                        .font(.caption.bold())
                        .foregroundStyle(store.pendingExpenseClaimsCount > 0 ? .orange : .green)
                }
                Spacer()
                Button {
                    showingSubmitClaim = true
                } label: {
                    Label(store.l("Submit Claim"), systemImage: "plus.circle.fill")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)
            }

            if store.expenseClaims.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("No Expense Claims Yet")
                            .font(.subheadline.bold())
                            .foregroundStyle(H2Theme.primaryText)
                        Text("Employees can submit receipts for Boss or Finance Manager approval.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(16)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
            } else {
                ForEach(store.expenseClaims) { claim in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(claim.title)
                                        .font(.system(.headline, design: .rounded, weight: .bold))
                                        .foregroundStyle(H2Theme.primaryText)
                                    statusPill(claim.status)
                                }
                                Text("\(claim.submitterName) • \(claim.department)\(claim.merchant.isEmpty ? "" : " • \(claim.merchant)")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(claim.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                    .font(.system(.callout, design: .rounded, weight: .heavy))
                                    .foregroundStyle(H2Theme.primaryText)
                                if claim.taxAmount > 0 {
                                    Text("Tax: \(claim.taxAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }

                        if let notes = claim.notes, !notes.isEmpty {
                            Text(notes)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if claim.status == .pending && store.canApproveExpenses {
                            HStack(spacing: 10) {
                                Button {
                                    withAnimation {
                                        store.approveExpenseClaim(id: claim.id)
                                    }
                                } label: {
                                    Label(store.l("Approve"), systemImage: "checkmark.circle.fill")
                                        .font(.caption.bold())
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.green)

                                Button(role: .destructive) {
                                    withAnimation {
                                        store.rejectExpenseClaim(id: claim.id)
                                    }
                                } label: {
                                    Label(store.l("Reject"), systemImage: "xmark.circle.fill")
                                        .font(.caption.bold())
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                }
                                .buttonStyle(.bordered)
                                .tint(.red)
                            }
                        } else if let reviewer = claim.reviewedByName {
                            Text("Reviewed by \(reviewer)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent, glow: 0.12)
                    .contextMenu {
                        if store.canApproveExpenses {
                            Button(role: .destructive) {
                                store.deleteExpenseClaim(id: claim.id)
                            } label: {
                                Label(store.l("Delete"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }

    private func statusPill(_ status: ExpenseClaimStatus) -> some View {
        let color: Color = {
            switch status {
            case .pending: return .orange
            case .approved: return .green
            case .rejected: return .red
            }
        }()
        return Text(store.l(status.rawValue).uppercased())
            .font(.system(size: 9, weight: .black, design: .rounded))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.2))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }

    // MARK: - Section 1: Team Members & Role Access

    private var teamAndRolesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Team Members").uppercased())
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(.secondary)
                        .kerning(1.2)
                    Text("Boss, Managers & Employee Spend Caps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !store.isEmployeeRestrictedMode {
                    Button {
                        showingAddMember = true
                    } label: {
                        Label(store.l("Add Team Member"), systemImage: "person.badge.plus")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .buttonStyle(.plain)
                }
            }

            if store.businessMembers.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "person.3.fill")
                        .font(.title2)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("No Team Members Added")
                            .font(.subheadline.bold())
                            .foregroundStyle(H2Theme.primaryText)
                        Text("Add executives, finance managers, and employees with department budgets.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(16)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
            } else {
                ForEach(store.businessMembers) { member in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Text(member.avatarEmoji)
                                .font(.title2)
                                .frame(width: 44, height: 44)
                                .background(member.color.opacity(0.22))
                                .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(member.name)
                                        .font(.system(.headline, design: .rounded, weight: .bold))
                                        .foregroundStyle(H2Theme.primaryText)
                                    Text(store.l(member.role.rawValue).uppercased())
                                        .font(.system(size: 9, weight: .black, design: .rounded))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(member.color.opacity(0.22))
                                        .foregroundStyle(member.color)
                                        .clipShape(Capsule())
                                }
                                Text("\(member.department) • Cap: \(member.monthlySpendLimit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) • Spent: \(member.spentThisMonth.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()

                            Button(store.l("Role Preview")) {
                                if member.pinCode.isEmpty {
                                    store.enterBusinessMemberView(member)
                                } else {
                                    pinPromptMember = member
                                }
                            }
                            .font(.caption2.bold())
                            .buttonStyle(.bordered)
                            .tint(store.activeAccent.inkHighlight)
                        }

                        ProgressView(value: member.limitProgress)
                            .tint(member.limitProgress >= 0.9 ? .red : member.color)
                    }
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent, glow: 0.12)
                    .contextMenu {
                        if !store.isEmployeeRestrictedMode {
                            Button {
                                memberToEdit = member
                            } label: {
                                Label(store.l("Edit"), systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                store.deleteBusinessMember(id: member.id)
                            } label: {
                                Label(store.l("Delete"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Section 2: Client Invoices & VAT / Tax Reserve

    private var invoicesAndTaxSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Client Invoices").uppercased())
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(.secondary)
                        .kerning(1.2)
                    Stepper("Default VAT / Tax: \(Int(store.businessTaxRatePercent))%", value: $store.businessTaxRatePercent, in: 0...30, step: 1)
                        .font(.caption.bold())
                        .foregroundStyle(H2Theme.primaryText)
                }
                Spacer()
                Button {
                    showingAddInvoice = true
                } label: {
                    Label(store.l("New Invoice"), systemImage: "doc.badge.plus")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)
            }

            if store.businessInvoices.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "doc.richtext.fill")
                        .font(.title2)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("No Client Invoices Yet")
                            .font(.subheadline.bold())
                            .foregroundStyle(H2Theme.primaryText)
                        Text("Create client invoices with automatic VAT / HST reserve calculation.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(16)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
            } else {
                ForEach(store.businessInvoices) { invoice in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(invoice.invoiceNumber)
                                        .font(.system(.caption, design: .monospaced, weight: .bold))
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                    invoiceStatusBadge(invoice.status)
                                }
                                Text(invoice.clientName)
                                    .font(.system(.headline, design: .rounded, weight: .bold))
                                    .foregroundStyle(H2Theme.primaryText)
                                Text(invoice.projectTitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(invoice.totalWithTax.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                    .font(.system(.callout, design: .rounded, weight: .heavy))
                                    .foregroundStyle(invoice.status == .paid ? .green : H2Theme.primaryText)
                                Text("Tax \(Int(invoice.taxRatePercent))%: \(invoice.taxAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        HStack {
                            Text("Due \(invoice.dueDate, style: .date)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                            if invoice.status != .paid {
                                Button {
                                    withAnimation {
                                        store.markInvoicePaid(id: invoice.id)
                                    }
                                } label: {
                                    Label(store.l("Mark Invoice Paid"), systemImage: "checkmark.circle.fill")
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.green)
                            }
                            ShareLink(item: invoiceSummaryText(invoice)) {
                                Image(systemName: "square.and.arrow.up")
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                        }
                    }
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent, glow: 0.12)
                    .contextMenu {
                        Button(role: .destructive) {
                            store.deleteBusinessInvoice(id: invoice.id)
                        } label: {
                            Label(store.l("Delete"), systemImage: "trash")
                        }
                    }
                }
            }
        }
    }

    private func invoiceStatusBadge(_ status: BusinessInvoiceStatus) -> some View {
        let color: Color = {
            switch status {
            case .draft: return .secondary
            case .sent: return .cyan
            case .paid: return .green
            case .overdue: return .red
            }
        }()
        return Text(status.rawValue.uppercased())
            .font(.system(size: 9, weight: .black, design: .rounded))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.2))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }

    private func invoiceSummaryText(_ inv: BusinessInvoice) -> String {
        """
        Invoice \(inv.invoiceNumber) — \(inv.clientName)
        Project: \(inv.projectTitle)
        Subtotal: \(inv.subtotalAmount.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier))
        Tax (\(Int(inv.taxRatePercent))%): \(inv.taxAmount.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier))
        Total Due: \(inv.totalWithTax.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier))
        Status: \(inv.status.rawValue)
        """
    }
}

private struct BusinessMetricTile: View {
    let title: String
    let value: String
    let color: Color
    let icon: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(10)
        .background(Color.black.opacity(0.30))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Sheets

struct SubmitExpenseClaimSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var title = ""
    @State private var merchant = ""
    @State private var amountText = ""
    @State private var department = "Operations"
    @State private var notes = ""
    @State private var includeTaxEstimate = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Expense Claim Details") {
                    TextField("Expense Title (e.g. Server Hosting, Client Travel)", text: $title)
                    TextField("Merchant / Vendor", text: $merchant)
                    TextField("Amount", text: $amountText)
                        .h2DecimalKeyboard()
                    TextField("Department", text: $department)
                    Toggle("Estimate \(Int(store.businessTaxRatePercent))% VAT / Tax", isOn: $includeTaxEstimate)
                        .tint(store.activeAccent.primary)
                    TextField("Notes / Business Justification", text: $notes)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Submit Claim"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Submit Claim")) {
                        let amount = Double(amountText) ?? 0
                        guard amount > 0 else { return }
                        let submitter = store.activeBusinessMemberView?.name ?? store.activeProfile?.displayName ?? "Team Member"
                        let tax = includeTaxEstimate ? (amount * store.businessTaxRatePercent / 100.0) : 0.0
                        let claim = BusinessExpenseClaim(
                            memberId: store.activeBusinessMemberView?.id,
                            submitterName: submitter,
                            department: store.activeBusinessMemberView?.department ?? department,
                            title: title.isEmpty ? "Business Expense" : title,
                            merchant: merchant,
                            amount: amount,
                            taxAmount: tax,
                            categoryName: department,
                            notes: notes.isEmpty ? nil : notes,
                            status: .pending
                        )
                        store.submitExpenseClaim(claim)
                        dismiss()
                    }
                    .disabled((Double(amountText) ?? 0) <= 0)
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }
}

struct AddEditBusinessMemberSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    var memberToEdit: BusinessTeamMember? = nil

    @State private var name = ""
    @State private var department = "Operations"
    @State private var role: AccountRole = .employee
    @State private var avatarEmoji = "💼"
    @State private var spendLimitText = "1000"
    @State private var pinCode = "1234"

    private let emojis = ["👔", "📊", "💼", "🧑‍💻", "🛠️", "📣", "🚚", "🧾", "💎"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Team Member Profile") {
                    TextField("Full Name", text: $name)
                    TextField("Department (e.g. Engineering, Sales)", text: $department)
                    Picker("Access Role", selection: $role) {
                        Text(store.l(AccountRole.boss.rawValue)).tag(AccountRole.boss)
                        Text(store.l(AccountRole.manager.rawValue)).tag(AccountRole.manager)
                        Text(store.l(AccountRole.employee.rawValue)).tag(AccountRole.employee)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(emojis, id: \.self) { em in
                                Text(em)
                                    .font(.title2)
                                    .frame(width: 40, height: 40)
                                    .background(avatarEmoji == em ? store.activeAccent.primary.opacity(0.32) : H2Theme.obsidianElevated)
                                    .clipShape(Circle())
                                    .onTapGesture { avatarEmoji = em }
                            }
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section("Spending Cap & Role Switch PIN") {
                    TextField("Monthly Spend Limit", text: $spendLimitText)
                        .h2DecimalKeyboard()
                    TextField("Quick-Switch PIN", text: $pinCode)
                        .h2DecimalKeyboard()
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(memberToEdit == nil ? store.l("Add Team Member") : store.l("Edit"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Save")) {
                        let cleanName = name.trimmingCharacters(in: .whitespaces)
                        guard !cleanName.isEmpty else { return }
                        let member = BusinessTeamMember(
                            id: memberToEdit?.id ?? UUID(),
                            name: cleanName,
                            department: department.isEmpty ? "Operations" : department,
                            role: role,
                            avatarEmoji: avatarEmoji,
                            monthlySpendLimit: Double(spendLimitText) ?? 1000,
                            spentThisMonth: memberToEdit?.spentThisMonth ?? 0,
                            pinCode: pinCode,
                            linkedAccountId: memberToEdit?.linkedAccountId,
                            colorHex: role.badgeColorHex
                        )
                        if memberToEdit != nil {
                            store.updateBusinessMember(member)
                        } else {
                            store.addBusinessMember(member)
                        }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let m = memberToEdit {
                    name = m.name
                    department = m.department
                    role = m.role
                    avatarEmoji = m.avatarEmoji
                    spendLimitText = String(format: "%.0f", m.monthlySpendLimit)
                    pinCode = m.pinCode
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }
}

struct AddBusinessInvoiceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var invoiceNumber = "INV-2026-\(Int.random(in: 100...999))"
    @State private var clientName = ""
    @State private var projectTitle = ""
    @State private var subtotalText = ""
    @State private var taxRate: Double = 5.0
    @State private var dueDate = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()

    var body: some View {
        NavigationStack {
            Form {
                Section("Client Invoice") {
                    TextField("Invoice #", text: $invoiceNumber)
                    TextField("Client Company Name", text: $clientName)
                    TextField("Project / Deliverable", text: $projectTitle)
                    TextField("Subtotal Amount", text: $subtotalText)
                        .h2DecimalKeyboard()
                    Stepper("VAT / Tax Rate: \(Int(taxRate))%", value: $taxRate, in: 0...30, step: 1)
                    DatePicker("Due Date", selection: $dueDate, displayedComponents: .date)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("New Invoice"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Save")) {
                        let sub = Double(subtotalText) ?? 0
                        guard sub > 0, !clientName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        let inv = BusinessInvoice(
                            invoiceNumber: invoiceNumber,
                            clientName: clientName.trimmingCharacters(in: .whitespaces),
                            projectTitle: projectTitle.isEmpty ? "Services" : projectTitle,
                            subtotalAmount: sub,
                            taxRatePercent: taxRate,
                            dueDate: dueDate,
                            status: .sent
                        )
                        store.addBusinessInvoice(inv)
                        dismiss()
                    }
                    .disabled((Double(subtotalText) ?? 0) <= 0 || clientName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                taxRate = store.businessTaxRatePercent
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }
}
