import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

private struct EditableFriendLoanTarget: Identifiable {
    var id: UUID { entry.id }
    let friendId: UUID
    let friendName: String
    let entry: FriendLoanEntry
}

struct BudgetPlanView: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var topHubMode = 0 // 0 = Monthly Blueprint, 1 = Family & Bill Splits, 2 = Business Ops
    @State private var selectedSegment = 0
    @State private var showingApplePayGuide = false
    @State private var showingPlanImport = false

    @State private var showingAddBillSheet = false
    @State private var billToEdit: MonthlyBill? = nil

    @State private var showingAddDebtSheet = false
    @State private var debtToEdit: DebtItem? = nil
    @State private var friendLoanToEdit: EditableFriendLoanTarget? = nil

    @State private var showingAddIncomeSheet = false
    @State private var incomeToEdit: IncomeSource? = nil

    /// Family & Business belong to those account types, but anything already entered stays reachable.
    private var showsFamily: Bool {
        store.workspaceMode == .family || !store.familyMembers.isEmpty
    }

    private var showsBusiness: Bool {
        store.workspaceMode == .business || !store.businessMembers.isEmpty || !store.businessInvoices.isEmpty || !store.expenseClaims.isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                VStack(spacing: 0) {
                    if !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode {
                        PillPicker(selection: $topHubMode, options: [
                            (0, store.l("My plan")),
                            (1, store.l("Family")),
                            (2, store.l("Business"))
                        ])
                        .padding(.vertical, 8)
                    } else if showsFamily || showsBusiness {
                        PillPicker(selection: $topHubMode, options: [(0, store.l("My plan"))]
                            + (showsFamily ? [(1, store.l("Family"))] : [])
                            + (showsBusiness ? [(2, store.l("Business"))] : []))
                            .padding(.vertical, 8)
                    }

                    if topHubMode == 2 {
                        BusinessWorkspaceView()
                    } else if topHubMode == 1 {
                        FamilyAndSplitView()
                    } else {
                        blueprintContent.h2ReadableWidth()
                    }
                }
                .animation(reducesMotion ? nil : .snappy(duration: 0.25), value: topHubMode)
            }
            .navigationTitle(topHubMode == 2 ? store.l("Business Ops") : (topHubMode == 1 ? store.l("Family & Splits") : store.l("Budget Plan")))
            .onChange(of: store.workspaceMode) { _, newMode in
                let target: Int
                switch newMode {
                case .business: target = 2
                case .family: target = 1
                case .personal: target = 0
                }
                if topHubMode != target { topHubMode = target }
            }
            .onChange(of: topHubMode) { _, newHub in
                guard !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode else { return }
                let targetMode: WorkspaceMode
                switch newHub {
                case 2: targetMode = .business
                case 1: targetMode = .family
                default: targetMode = .personal
                }
                if store.workspaceMode != targetMode {
                    store.setWorkspaceMode(targetMode)
                }
            }
            .h2InlineNavigationTitle()
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) {
                    H2LogoSettingsButton(size: 30)
                }
                ToolbarItem(placement: .topBarLeading) { AskBuddyButton() }
                #else
                ToolbarItem(placement: .navigation) {
                    H2LogoSettingsButton(size: 28)
                }
                ToolbarItem(placement: .navigation) { AskBuddyButton() }
                #endif

                ToolbarItem(placement: .automatic) {
                    Menu {
                        Button {
                            showingAddBillSheet = true
                        } label: {
                            Label("Add Monthly Bill", systemImage: "plus.rectangle.on.folder")
                        }

                        if !store.isKidRestrictedMode {
                            Button {
                                showingAddDebtSheet = true
                            } label: {
                                Label("Add Debt Account", systemImage: "creditcard")
                            }

                            Button {
                                showingAddIncomeSheet = true
                            } label: {
                                Label("Add Income Source", systemImage: "dollarsign.circle")
                            }
                        }

                        Button {
                            showingPlanImport = true
                        } label: {
                            Label(store.l("Import Plan"), systemImage: "square.and.arrow.down")
                        }

                        Divider()

                        Button {
                            store.resetAllBillsPaidStatus()
                        } label: {
                            Label("Start New Month (Reset Paid)", systemImage: "calendar.badge.plus")
                        }

                        Button {
                            store.resetToFresh()
                        } label: {
                            Label("Reset to Starter Template", systemImage: "arrow.counterclockwise")
                        }

                        Button {
                            showingApplePayGuide = true
                        } label: {
                            Label("Apple Pay Setup", systemImage: "creditcard.and.123")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title3)
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                }
            }
            .modifier(PlanImporter(isPresented: $showingPlanImport))
            .sheet(isPresented: $showingApplePayGuide) {
                ApplePayShortcutsGuideView()
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingAddBillSheet) {
                AddEditBillSheet()
                    .h2Sheet(store)
            }
            .sheet(item: $billToEdit) { bill in
                AddEditBillSheet(billToEdit: bill)
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingAddDebtSheet) {
                AddEditDebtSheet()
                    .h2Sheet(store)
            }
            .sheet(item: $debtToEdit) { debt in
                AddEditDebtSheet(debtToEdit: debt)
                    .h2Sheet(store)
            }
            .sheet(item: $friendLoanToEdit) { target in
                EditFriendLoanSheet(
                    friendId: target.friendId,
                    friendName: target.friendName,
                    entry: target.entry
                )
                .h2Sheet(store)
            }
            .sheet(isPresented: $showingAddIncomeSheet) {
                AddEditIncomeSheet()
                    .h2Sheet(store)
            }
            .sheet(item: $incomeToEdit) { inc in
                AddEditIncomeSheet(incomeToEdit: inc)
                    .h2Sheet(store)
            }
            .onAppear {
                if store.isBusinessWorkspace || store.isEmployeeRestrictedMode {
                    topHubMode = 2
                } else if store.workspaceMode == .family || store.isKidRestrictedMode {
                    topHubMode = 1
                } else {
                    topHubMode = 0
                }
            }
        }
    }

    private var blueprintContent: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                let left = store.totalBudgetLimit - store.totalExpense
                BuddyHero(
                    label: store.l(left >= 0 ? "Left in your plan" : "Over your budget by"),
                    amount: store.money(abs(left)),
                    note: "\(store.money(store.totalExpense)) / \(store.money(store.totalBudgetLimit))",
                    place: left >= 0 ? .plan : .slow
                ) {
                    BuddyProgress(
                        progress: store.overallBudgetProgress,
                        leading: "\(store.l("Projected Net Savings")): \(store.money(store.planProjectedSavings))",
                        trailing: "\(store.daysRemainingInMonth) \(store.l("days to go"))"
                    )
                }
                .padding(.horizontal)

                if !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode {
                    BuddyBudCompactBanner()
                        .padding(.horizontal)
                }

                PillPicker(selection: $selectedSegment, options: store.isKidRestrictedMode
                    ? [(0, store.l("Bills")), (3, store.l("Paid back"))]
                    : [(0, store.l("Bills")), (1, store.l("Debt")), (2, store.l("Income")), (3, store.l("Paid back"))])


                if selectedSegment == 0 {
                    CashFlowRunwayCard()
                        .padding(.horizontal)

                    BillAnomalyCard()
                        .padding(.horizontal)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Monthly Bills & Subscriptions")
                                .h2Heading()
                            Spacer()
                            Button {
                                showingAddBillSheet = true
                            } label: {
                                Label("Add Bill", systemImage: "plus.circle.fill")
                                    .font(.caption.bold())
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            .buttonStyle(.plain)
                        }

                        Text("Total: \(store.planFixedBills.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) • Annual Subs: \(store.annualizedSubscriptionCost.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        ForEach(store.monthlyBills.sorted(by: { $0.dayOfMonth < $1.dayOfMonth })) { bill in
                            MonthlyBillRow(bill: bill)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    billToEdit = bill
                                }
                                .contextMenu {
                                    Button {
                                        billToEdit = bill
                                    } label: {
                                        Label("Edit Bill", systemImage: "pencil")
                                    }
                                    Button(role: .destructive) {
                                        store.deleteBill(id: bill.id)
                                    } label: {
                                        Label("Delete Bill", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .padding(.horizontal)
                } else if selectedSegment == 1 && !store.isKidRestrictedMode {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Debt Monthly Payments")
                                .h2Heading()
                            Spacer()
                            Button {
                                showingAddDebtSheet = true
                            } label: {
                                Label("Add Debt", systemImage: "plus.circle.fill")
                                    .font(.caption.bold())
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            .buttonStyle(.plain)
                        }

                        Text("Monthly: \(store.planTotalDebt.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) • Total Balance: \(store.totalDebtBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if store.debts.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("No lines of credit or loan accounts added yet.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Button {
                                    showingAddDebtSheet = true
                                } label: {
                                    Label("Add Loan or Line of Credit", systemImage: "plus.circle.fill")
                                        .font(.subheadline.bold())
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(store.activeAccent.primary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                        } else {
                            ForEach(store.debts) { debt in
                                DebtRow(debt: debt) {
                                    debtToEdit = debt
                                }
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    debtToEdit = debt
                                }
                                .contextMenu {
                                    Button {
                                        debtToEdit = debt
                                    } label: {
                                        Label("Edit Debt", systemImage: "pencil")
                                    }
                                    Button(role: .destructive) {
                                        store.deleteDebt(id: debt.id)
                                    } label: {
                                        Label("Delete Debt", systemImage: "trash")
                                    }
                                }
                            }
                        }

                        if !store.debts.isEmpty || store.cards.contains(where: { $0.isCredit && $0.currentBalance > 0 }) {
                            PayoffSimulatorCard()
                        }

                        let friendLoanItems: [(friend: FriendContact, entry: FriendLoanEntry)] = store.friends.flatMap { friend in
                            friend.loanEntries.map { (friend: friend, entry: $0) }
                        }
                        if !friendLoanItems.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(store.l("Loans with Friends"))
                                    .h2Heading()
                                    .padding(.top, 6)

                                ForEach(friendLoanItems, id: \.entry.id) { item in
                                    Button {
                                        friendLoanToEdit = EditableFriendLoanTarget(
                                            friendId: item.friend.id,
                                            friendName: item.friend.name,
                                            entry: item.entry
                                        )
                                    } label: {
                                        HStack(spacing: 12) {
                                            Text(item.friend.emoji)
                                                .font(.title3)
                                                .frame(width: 42, height: 42)
                                                .background((Color(hex: item.friend.colorHex) ?? .pink).opacity(0.22))
                                                .clipShape(Circle())

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(item.entry.title)
                                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                                    .foregroundStyle(H2Theme.primaryText)
                                                Text("\(item.friend.name) • \(store.l(item.entry.youLent ? "They owe you" : "You owe them"))")
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundStyle(item.entry.youLent ? .green : .orange)
                                            }
                                            Spacer()
                                            VStack(alignment: .trailing, spacing: 2) {
                                                Text(item.entry.remainingAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                                    .monospacedDigit()
                                                    .foregroundStyle(item.entry.isSettled ? Color.secondary : (item.entry.youLent ? Color.green : Color.orange))
                                                Label(store.l("Edit"), systemImage: "pencil")
                                                    .font(.caption2.bold())
                                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                            }
                                        }
                                        .padding()
                                        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                } else if selectedSegment == 2 && !store.isKidRestrictedMode {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Monthly Income Sources")
                                .h2Heading()
                            Spacer()
                            Button {
                                showingAddIncomeSheet = true
                            } label: {
                                Label("Add Income", systemImage: "plus.circle.fill")
                                    .font(.caption.bold())
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            .buttonStyle(.plain)
                        }

                        Text("Total: \(store.planTotalIncome.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                            .font(.caption.bold())
                            .foregroundStyle(.green)

                        ForEach(store.incomeSources) { inc in
                            HStack {
                                Image(systemName: "briefcase.fill")
                                    .foregroundStyle(.green)
                                    .frame(width: 36, height: 36)
                                    .background(Color.green.opacity(0.18))
                                    .clipShape(Circle())

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(inc.name)
                                        .font(.system(.body, design: .rounded, weight: .semibold))
                                        .foregroundStyle(H2Theme.primaryText)
                                    Text(inc.notes ?? "Monthly Guaranteed")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(inc.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                    .font(.system(.callout, design: .rounded, weight: .bold))
                                    .foregroundStyle(.green)
                            }
                            .padding()
                            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                incomeToEdit = inc
                            }
                            .contextMenu {
                                Button {
                                    incomeToEdit = inc
                                } label: {
                                    Label("Edit Income", systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    store.deleteIncomeSource(id: inc.id)
                                } label: {
                                    Label("Delete Income", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Monthly Reimbursements")
                                .h2Heading()
                            Spacer()
                            Text("Total: \(store.planTotalReimbursements.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                .font(.system(.caption, design: .rounded, weight: .bold))
                                .foregroundStyle(.teal)
                        }

                        ForEach(store.monthlyBills.filter { $0.reimbursement > 0 }) { bill in
                            HStack {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .foregroundStyle(.teal)
                                    .frame(width: 36, height: 36)
                                    .background(Color.teal.opacity(0.18))
                                    .clipShape(Circle())

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(bill.name)
                                        .font(.system(.body, design: .rounded, weight: .semibold))
                                        .foregroundStyle(H2Theme.primaryText)
                                    Text("Due \(bill.dayOfMonth)\(daySuffix(for: bill.dayOfMonth)) of month")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("+\(bill.reimbursement.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                        .font(.system(.callout, design: .rounded, weight: .bold))
                                        .foregroundStyle(.teal)
                                    Text("Bill: \(bill.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding()
                            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                        }
                    }
                    .padding(.horizontal)
                }

                MoreSection(title: "See the numbers") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 14) {
                        PlanMetricCell(title: "Income", amount: store.planTotalIncome.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), color: .green, icon: "arrow.down.left.circle.fill")
                        PlanMetricCell(title: "Reimbursements", amount: store.planTotalReimbursements.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), color: .teal, icon: "arrow.triangle.2.circlepath.circle.fill")
                        PlanMetricCell(title: "Fixed & Bills", amount: store.planFixedBills.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), color: .orange, icon: "house.fill")
                        if !store.isKidRestrictedMode {
                            PlanMetricCell(title: "Debt Payments", amount: store.planTotalDebt.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), color: .red, icon: "creditcard.fill")
                        }
                        PlanMetricCell(title: "Miscellaneous", amount: store.planMiscBudget.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), color: store.activeAccent.highlight, icon: "cart.fill")
                        PlanMetricCell(title: "Splits Owed", amount: store.totalOwedToYouFromSplits.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), color: .pink, icon: "person.2.fill")
                    }
                    .padding(18)
                    .h2ObsidianCard(accent: store.activeAccent)
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 90)
            .animation(reducesMotion ? nil : .snappy(duration: 0.25), value: selectedSegment)
        }
    }

    private func daySuffix(for day: Int) -> String {
        switch day {
        case 1, 21, 31: return "st"
        case 2, 22: return "nd"
        case 3, 23: return "rd"
        default: return "th"
        }
    }
}

struct PlanMetricCell: View {
    let title: String
    let amount: String
    let color: Color
    let icon: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(color)

            VStack(alignment: .leading, spacing: 2) {
                Text(H2L10n.t(title))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                Text(amount)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(H2Theme.primaryText)
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }
}

struct MonthlyBillRow: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let bill: MonthlyBill

    private var suffix: String {
        switch bill.dayOfMonth {
        case 1, 21, 31: return "st"
        case 2, 22: return "nd"
        case 3, 23: return "rd"
        default: return "th"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 1) {
                Text("\(bill.dayOfMonth)")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                Text(suffix)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .textCase(.uppercase)
            }
            .foregroundStyle(.white)
            .frame(width: 54, height: 54)
            .background(bill.color)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(bill.name)
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                        .lineLimit(1)
                        .foregroundStyle(H2Theme.primaryText)
                }

                if bill.reimbursement > 0 {
                    Text("Reimb: \(bill.reimbursement.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) (Net: \(bill.netAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)))")
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.teal)
                } else {
                    Text(H2L10n.t(bill.group))
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text(bill.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(H2Theme.primaryText)

                Button {
                    let willBePaid = !bill.isPaidThisMonth
                    withAnimation(reducesMotion ? nil : .snappy(duration: 0.25)) {
                        store.toggleBillPaid(bill)
                    }
                    if willBePaid { H2Haptic.success() } else { H2Haptic.tap() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: bill.isPaidThisMonth ? "checkmark.circle.fill" : "circle")
                        Text(bill.isPaidThisMonth ? store.l("Paid") : store.l("Mark Paid"))
                            .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    }
                    .foregroundStyle(bill.isPaidThisMonth ? Color.green : H2Theme.primaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(bill.isPaidThisMonth ? Color.green.opacity(0.16) : H2Theme.obsidianElevated)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }
}

struct DebtRow: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let debt: DebtItem
    var onEdit: (() -> Void)? = nil

    private var kindTint: Color {
        Color(hex: debt.kind.tintHex) ?? BuddyPlace.bill.tint
    }

    private var linkedFriendName: String? {
        guard debt.kind == .friendLoan, let friendId = debt.linkedFriendId else { return nil }
        return store.friends.first(where: { $0.id == friendId })?.name
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: debt.kind.iconName)
                    .foregroundStyle(kindTint)
                    .frame(width: 50, height: 50)
                    .background(kindTint.opacity(0.2))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(debt.name)
                            .font(.system(.title3, design: .rounded, weight: .heavy))
                            .lineLimit(1)
                            .foregroundStyle(H2Theme.primaryText)
                    }
                    Text("\(store.l(debt.kind.rawValue))\(linkedFriendName.map { " (\($0))" } ?? "") • \(String(format: "%.1f", debt.interestRateAPR))% APR\(debt.dueDayOfMonth.map { " • Due \($0)\(daySuffix(for: $0))" } ?? "")")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Text("Bal: \(debt.totalBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))\(debt.creditLimit > 0 ? " / \(debt.creditLimit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))" : "")")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(debt.totalBalance <= 0 ? .green : H2Theme.primaryText.opacity(0.85))
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(debt.monthlyPayment.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                            .font(.system(.title3, design: .rounded, weight: .heavy))
                            .monospacedDigit()
                            .foregroundStyle(H2Theme.primaryText)

                        if let onEdit {
                            Button {
                                onEdit()
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.caption.bold())
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                    .padding(7)
                                    .background(store.activeAccent.primary.opacity(0.18))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(store.l("Edit"))
                        }
                    }

                    Button {
                        let willBePaid = !debt.isPaidThisMonth
                        withAnimation(reducesMotion ? nil : .snappy(duration: 0.25)) {
                            store.toggleDebtPaid(debt)
                        }
                        if willBePaid { H2Haptic.success() } else { H2Haptic.tap() }
                    } label: {
                        Text(debt.isPaidThisMonth ? "\(store.l("Paid")) ✓" : store.l("Mark Paid"))
                            .font(.system(.subheadline, design: .rounded, weight: .heavy))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(debt.isPaidThisMonth ? Color.green.opacity(0.16) : H2Theme.primaryText.opacity(0.09))
                            .foregroundStyle(debt.isPaidThisMonth ? Color.green : H2Theme.primaryText)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            if let notes = debt.notes, !notes.isEmpty {
                Text(notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            if debt.creditLimit > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: debt.creditUtilization)
                        .tint(debt.creditUtilization > 0.85 ? .red : (debt.creditUtilization > 0.5 ? .orange : kindTint))
                    HStack {
                        Text("Used \(Int((debt.creditUtilization * 100).rounded()))%")
                        Spacer()
                        Text("Available: \(debt.availableCredit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                            .foregroundStyle(.green)
                    }
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }
            } else if debt.originalBalance > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: debt.paidOffProgress)
                        .tint(.green)
                    HStack {
                        Text("Paid off \(Int((debt.paidOffProgress * 100).rounded()))%")
                        Spacer()
                        Text("Started: \(debt.originalBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                    }
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private func daySuffix(for day: Int) -> String {
        switch day {
        case 1, 21, 31: return "st"
        case 2, 22: return "nd"
        case 3, 23: return "rd"
        default: return "th"
        }
    }
}

struct AddEditBillSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    var billToEdit: MonthlyBill? = nil

    @State private var name = ""
    @State private var amountString = ""
    @State private var reimbursementString = "0"
    @State private var dayOfMonth = 1
    @State private var group = "Subscription"
    @State private var iconName = "creditcard.fill"
    @State private var colorHex = "7C3AED"

    private let groups = ["Shelter", "Subscription", "Utility"]

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    Section("Bill Details") {
                        TextField("Bill Name (e.g. Internet)", text: $name)
                        TextField("Monthly Amount", text: $amountString)
                            .h2DecimalKeyboard()
                        TextField("Reimbursement", text: $reimbursementString)
                            .h2DecimalKeyboard()
                        Stepper("Due Day: \(dayOfMonth)", value: $dayOfMonth, in: 1...31)
                        Picker("Group", selection: $group) {
                            ForEach(groups, id: \.self) { g in
                                Text(H2L10n.t(g)).tag(g)
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    if let billToEdit {
                        Section {
                            Button(store.l("Delete Bill"), role: .destructive) {
                                store.deleteBill(id: billToEdit.id)
                                dismiss()
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .listRowBackground(H2Theme.obsidianSurface)
                    }
                }
                .h2HideScrollBackground()
            }
            .navigationTitle(billToEdit == nil ? "Add Monthly Bill" : "Edit Bill")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let amount = Double(amountString) ?? 0
                        let reimb = Double(reimbursementString) ?? 0
                        if var existing = billToEdit {
                            existing.name = name
                            existing.amount = amount
                            existing.reimbursement = reimb
                            existing.dayOfMonth = dayOfMonth
                            existing.group = group
                            store.updateBill(existing)
                        } else {
                            store.addBill(MonthlyBill(
                                name: name,
                                amount: amount,
                                dayOfMonth: dayOfMonth,
                                reimbursement: reimb,
                                group: group,
                                iconName: iconName,
                                colorHex: colorHex
                            ))
                        }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let b = billToEdit {
                    name = b.name
                    amountString = String(format: "%.2f", b.amount)
                    reimbursementString = String(format: "%.2f", b.reimbursement)
                    dayOfMonth = b.dayOfMonth
                    group = b.group
                    iconName = b.iconName
                    colorHex = b.colorHex
                }
            }
        }
    }
}

struct AddEditDebtSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    var debtToEdit: DebtItem? = nil

    @State private var name: String
    @State private var kind: DebtKind
    @State private var balanceString: String
    @State private var creditLimitString: String
    @State private var originalBalanceString: String
    @State private var paymentString: String
    @State private var aprString: String
    @State private var hasDueDay: Bool
    @State private var dueDayOfMonth: Int
    @State private var linkedFriendId: UUID?
    @State private var notes: String

    @State private var quickAdjustmentString = ""
    @State private var quickAdjustmentNote = ""
    @State private var logQuickPaymentTx = true
    @State private var feedbackMessage: String? = nil

    init(debtToEdit: DebtItem? = nil) {
        self.debtToEdit = debtToEdit
        _name = State(initialValue: debtToEdit?.name ?? "")
        _kind = State(initialValue: debtToEdit?.kind ?? .creditCard)
        _balanceString = State(initialValue: debtToEdit.map { String(format: "%.2f", $0.totalBalance) } ?? "")
        _creditLimitString = State(initialValue: (debtToEdit?.creditLimit ?? 0) > 0 ? String(format: "%.2f", debtToEdit?.creditLimit ?? 0) : "")
        _originalBalanceString = State(initialValue: (debtToEdit?.originalBalance ?? 0) > 0 ? String(format: "%.2f", debtToEdit?.originalBalance ?? 0) : "")
        _paymentString = State(initialValue: debtToEdit.map { String(format: "%.2f", $0.monthlyPayment) } ?? "")
        _aprString = State(initialValue: debtToEdit.map { String(format: "%.2f", $0.interestRateAPR) } ?? "19.99")
        _hasDueDay = State(initialValue: debtToEdit?.dueDayOfMonth != nil)
        _dueDayOfMonth = State(initialValue: debtToEdit?.dueDayOfMonth ?? 15)
        _linkedFriendId = State(initialValue: debtToEdit?.linkedFriendId)
        _notes = State(initialValue: debtToEdit?.notes ?? "")
    }

    private var currentEditingDebt: DebtItem? {
        guard let debtToEdit else { return nil }
        return store.debts.first(where: { $0.id == debtToEdit.id }) ?? debtToEdit
    }

    private func parseFlexibleAmount(_ raw: String) -> Double {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return 0 }
        if let parsed = AppDataStore.parseIncomingAmount(trimmed) { return parsed }
        return HalalMath.amount(trimmed) ?? 0
    }

    private var parsedBalance: Double { parseFlexibleAmount(balanceString) }
    private var parsedLimit: Double { parseFlexibleAmount(creditLimitString) }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    Section {
                        TextField("Account Name (e.g. Scotia LOC, Rewards Visa)", text: $name)
                        Picker("Account Type", selection: $kind) {
                            ForEach(DebtKind.allCases) { item in
                                Label(item.rawValue, systemImage: item.iconName).tag(item)
                            }
                        }
                        if kind == .friendLoan && !store.friends.isEmpty {
                            Picker("Linked Friend", selection: $linkedFriendId) {
                                Text("None").tag(UUID?.none)
                                ForEach(store.friends) { friend in
                                    Text("\(friend.emoji) \(friend.name)").tag(UUID?.some(friend.id))
                                }
                            }
                        }
                    } header: {
                        Text("Loan or Credit Account")
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section {
                        TextField("Current Balance Owed (e.g. 950.00)", text: $balanceString)
                            .h2DecimalKeyboard()
                        if kind.supportsCreditLimit {
                            TextField("Credit Limit (optional)", text: $creditLimitString)
                                .h2DecimalKeyboard()
                            if parsedLimit > 0 {
                                let avail = max(0, parsedLimit - parsedBalance)
                                HStack {
                                    Text("Available Credit")
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text(avail.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier))
                                        .fontWeight(.bold)
                                        .foregroundStyle(avail > 0 ? .green : .red)
                                }
                            }
                        } else {
                            TextField("Original Loan Amount (optional)", text: $originalBalanceString)
                                .h2DecimalKeyboard()
                        }
                        TextField("Monthly Payment", text: $paymentString)
                            .h2DecimalKeyboard()
                        TextField("Interest Rate APR (%)", text: $aprString)
                            .h2DecimalKeyboard()
                    } header: {
                        Text("Balances, Limits & Terms")
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section {
                        Toggle("Track Monthly Due Day", isOn: $hasDueDay)
                            .tint(store.activeAccent.primary)
                        if hasDueDay {
                            Stepper("Due Day: \(dueDayOfMonth)", value: $dueDayOfMonth, in: 1...31)
                        }
                        TextField("Notes / Lender / Terms (optional)", text: $notes, axis: .vertical)
                            .lineLimit(2...4)
                    } header: {
                        Text("Schedule & Notes")
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    if let editing = currentEditingDebt {
                        Section {
                            TextField("Amount (e.g. 100.00)", text: $quickAdjustmentString)
                                .h2DecimalKeyboard()
                            TextField("Adjustment Note (optional)", text: $quickAdjustmentNote)
                            Toggle("Log payment in Transactions", isOn: $logQuickPaymentTx)
                                .tint(store.activeAccent.primary)
                            HStack(spacing: 10) {
                                Button {
                                    let amt = parseFlexibleAmount(quickAdjustmentString)
                                    guard amt > 0 else { return }
                                    store.recordDebtPayment(
                                        debtId: editing.id,
                                        amount: amt,
                                        note: quickAdjustmentNote,
                                        logTransaction: logQuickPaymentTx
                                    )
                                    if let updated = store.debts.first(where: { $0.id == editing.id }) {
                                        balanceString = String(format: "%.2f", updated.totalBalance)
                                    }
                                    quickAdjustmentString = ""
                                    quickAdjustmentNote = ""
                                    feedbackMessage = "Payment recorded."
                                    H2Haptic.success()
                                } label: {
                                    Label("Record Payment", systemImage: "arrow.down.circle.fill")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.green)
                                .disabled(parseFlexibleAmount(quickAdjustmentString) <= 0)

                                Button {
                                    let amt = parseFlexibleAmount(quickAdjustmentString)
                                    guard amt > 0 else { return }
                                    store.recordDebtDraw(
                                        debtId: editing.id,
                                        amount: amt,
                                        note: quickAdjustmentNote
                                    )
                                    if let updated = store.debts.first(where: { $0.id == editing.id }) {
                                        balanceString = String(format: "%.2f", updated.totalBalance)
                                    }
                                    quickAdjustmentString = ""
                                    quickAdjustmentNote = ""
                                    feedbackMessage = "Balance increased."
                                    H2Haptic.tap()
                                } label: {
                                    Label("Borrow More", systemImage: "plus.circle.fill")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .tint(.orange)
                                .disabled(parseFlexibleAmount(quickAdjustmentString) <= 0)
                            }
                            if let feedbackMessage {
                                Text(feedbackMessage)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.green)
                            }
                        } header: {
                            Text("Quick Pay or Draw")
                        }
                        .listRowBackground(H2Theme.obsidianSurface)

                        Section {
                            Button("Delete Loan / Debt", role: .destructive) {
                                store.deleteDebt(id: editing.id)
                                dismiss()
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .listRowBackground(H2Theme.obsidianSurface)
                    }
                }
                .h2HideScrollBackground()
            }
            .navigationTitle(debtToEdit == nil ? "Add Loan or Debt" : "Edit Loan / Debt")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let bal = parsedBalance
                        let lim = kind.supportsCreditLimit ? parsedLimit : 0
                        let orig = kind.supportsCreditLimit ? 0 : parseFlexibleAmount(originalBalanceString)
                        let pay = parseFlexibleAmount(paymentString)
                        let apr = parseFlexibleAmount(aprString)
                        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

                        if var existing = currentEditingDebt {
                            existing.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                            existing.kind = kind
                            existing.totalBalance = bal
                            existing.creditLimit = lim
                            existing.originalBalance = orig
                            existing.monthlyPayment = pay
                            existing.interestRateAPR = apr
                            existing.dueDayOfMonth = hasDueDay ? dueDayOfMonth : nil
                            existing.linkedFriendId = kind == .friendLoan ? linkedFriendId : nil
                            existing.notes = cleanNotes.isEmpty ? nil : cleanNotes
                            store.updateDebt(existing)
                        } else {
                            store.addDebt(DebtItem(
                                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                monthlyPayment: pay,
                                totalBalance: bal,
                                interestRateAPR: apr,
                                kind: kind,
                                creditLimit: lim,
                                originalBalance: orig > 0 ? orig : (kind.supportsCreditLimit ? 0 : bal),
                                dueDayOfMonth: hasDueDay ? dueDayOfMonth : nil,
                                linkedFriendId: kind == .friendLoan ? linkedFriendId : nil,
                                notes: cleanNotes.isEmpty ? nil : cleanNotes
                            ))
                        }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let d = debtToEdit {
                    name = d.name
                    kind = d.kind
                    balanceString = String(format: "%.2f", d.totalBalance)
                    creditLimitString = d.creditLimit > 0 ? String(format: "%.2f", d.creditLimit) : ""
                    originalBalanceString = d.originalBalance > 0 ? String(format: "%.2f", d.originalBalance) : ""
                    paymentString = String(format: "%.2f", d.monthlyPayment)
                    aprString = String(format: "%.2f", d.interestRateAPR)
                    hasDueDay = d.dueDayOfMonth != nil
                    dueDayOfMonth = d.dueDayOfMonth ?? 15
                    linkedFriendId = d.linkedFriendId
                    notes = d.notes ?? ""
                }
            }
        }
    }
}

struct AddEditIncomeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    var incomeToEdit: IncomeSource? = nil

    @State private var name = ""
    @State private var amountString = ""
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    Section("Income Source") {
                        TextField("Source Name (e.g. Salary)", text: $name)
                        TextField("Monthly Amount", text: $amountString)
                            .h2DecimalKeyboard()
                        TextField("Notes (optional)", text: $notes)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                .h2HideScrollBackground()
            }
            .navigationTitle(incomeToEdit == nil ? "Add Income Source" : "Edit Income")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let amount = Double(amountString) ?? 0
                        let trimmedNotes = notes.trimmingCharacters(in: .whitespaces)
                        if var existing = incomeToEdit {
                            existing.name = name
                            existing.amount = amount
                            existing.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
                            store.updateIncomeSource(existing)
                        } else {
                            store.addIncomeSource(IncomeSource(
                                name: name,
                                amount: amount,
                                notes: trimmedNotes.isEmpty ? nil : trimmedNotes
                            ))
                        }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let inc = incomeToEdit {
                    name = inc.name
                    amountString = String(format: "%.2f", inc.amount)
                    notes = inc.notes ?? ""
                }
            }
        }
    }
}

struct ApplePayShortcutsGuideView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: AppDataStore

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .center, spacing: 10) {
                            Image(systemName: "applelogo")
                                .font(.system(size: 44))
                                .foregroundStyle(store.activeAccent.inkHighlight)

                            Text("Apple Pay Automation")
                                .font(.system(.title2, design: .rounded, weight: .bold))
                                .foregroundStyle(H2Theme.primaryText)

                            Text("Connect Apple's built-in Shortcuts app to log every Apple Pay tap by itself, matched to the right card.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)

                        VStack(alignment: .leading, spacing: 16) {
                            Text("SETUP")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(store.activeAccent.inkHighlight)

                            ApplePayShortcutRecipeView(showsSteps: true)
                        }
                        .padding()
                        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
                    }
                    .padding()
                }
            }
            .navigationTitle("Apple Pay Setup")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct StepRow: View {
    let number: String
    let title: String
    let description: String
    var accent: H2ThemeAccent = .royalPurple

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(number)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(accent.primary)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(H2L10n.t(title))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(H2Theme.primaryText)
                Text(H2L10n.t(description))
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
