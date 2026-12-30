import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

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
                    if showsFamily || showsBusiness {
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
                switch newMode {
                case .business: topHubMode = 2
                case .family: topHubMode = 1
                case .personal: topHubMode = 0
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
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(isPresented: $showingAddBillSheet) {
                AddEditBillSheet()
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(item: $billToEdit) { bill in
                AddEditBillSheet(billToEdit: bill)
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(isPresented: $showingAddDebtSheet) {
                AddEditDebtSheet()
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(item: $debtToEdit) { debt in
                AddEditDebtSheet(debtToEdit: debt)
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(isPresented: $showingAddIncomeSheet) {
                AddEditIncomeSheet()
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(item: $incomeToEdit) { inc in
                AddEditIncomeSheet(incomeToEdit: inc)
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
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

                PillPicker(selection: $selectedSegment, options: store.isKidRestrictedMode
                    ? [(0, store.l("Bills")), (3, store.l("Paid back"))]
                    : [(0, store.l("Bills")), (1, store.l("Debt")), (2, store.l("Income")), (3, store.l("Paid back"))])


                if selectedSegment == 0 {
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

                        ForEach(store.debts) { debt in
                            DebtRow(debt: debt)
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

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "creditcard.fill")
                .foregroundStyle(BuddyPlace.bill.tint)
                .frame(width: 54, height: 54)
                .background(BuddyPlace.bill.tint.opacity(0.2))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(debt.name)
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .lineLimit(1)
                    .foregroundStyle(H2Theme.primaryText)
                Text("Bal: \(debt.totalBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) • \(String(format: "%.1f", debt.interestRateAPR))% APR")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text(debt.monthlyPayment.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(H2Theme.primaryText)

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
        .padding()
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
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

    @State private var name = ""
    @State private var balanceString = ""
    @State private var paymentString = ""
    @State private var aprString = "19.99"

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    Section("Debt Account") {
                        TextField("Account Name (e.g. Rewards Visa)", text: $name)
                        TextField("Total Balance", text: $balanceString)
                            .h2DecimalKeyboard()
                        TextField("Monthly Payment", text: $paymentString)
                            .h2DecimalKeyboard()
                        TextField("Interest Rate APR (%)", text: $aprString)
                            .h2DecimalKeyboard()
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                .h2HideScrollBackground()
            }
            .navigationTitle(debtToEdit == nil ? "Add Debt" : "Edit Debt")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let bal = Double(balanceString) ?? 0
                        let pay = Double(paymentString) ?? 0
                        let apr = Double(aprString) ?? 0
                        if var existing = debtToEdit {
                            existing.name = name
                            existing.totalBalance = bal
                            existing.monthlyPayment = pay
                            existing.interestRateAPR = apr
                            store.updateDebt(existing)
                        } else {
                            store.addDebt(DebtItem(
                                name: name,
                                monthlyPayment: pay,
                                totalBalance: bal,
                                interestRateAPR: apr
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
                    balanceString = String(format: "%.2f", d.totalBalance)
                    paymentString = String(format: "%.2f", d.monthlyPayment)
                    aprString = String(format: "%.2f", d.interestRateAPR)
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
