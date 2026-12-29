import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct BudgetPlanView: View {
    @EnvironmentObject var store: AppDataStore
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
                        Picker(store.l("Workspace"), selection: $topHubMode) {
                            Text(store.l("Blueprint")).tag(0)
                            if showsFamily {
                                Text(store.familyMembers.isEmpty ? store.l("Family") : "\(store.l("Family")) (\(store.familyMembers.count))").tag(1)
                            }
                            if showsBusiness {
                                Text(store.pendingExpenseClaimsCount == 0 ? store.l("Business") : "\(store.l("Business")) (\(store.pendingExpenseClaimsCount))").tag(2)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal)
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
                #else
                ToolbarItem(placement: .navigation) {
                    H2LogoSettingsButton(size: 28)
                }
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
                PowerToolsStrip()

                // Master Totals Card
                VStack(spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("MONTHLY BLUEPRINT")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(store.activeAccent.highlight)
                                .kerning(1.2)

                            Text("Projected Net Savings")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        Spacer()

                        Text(store.planProjectedSavings.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(store.planProjectedSavings < 0 ? H2Theme.overBudget : .green)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background((store.planProjectedSavings < 0 ? H2Theme.overBudget : .green).opacity(0.2))
                            .clipShape(Capsule())
                    }

                    Divider().overlay(Color.white.opacity(0.18))

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                        PlanMetricCell(title: "Income", amount: store.planTotalIncome.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), color: .green, icon: "arrow.down.left.circle.fill")
                        PlanMetricCell(title: "Reimbursements", amount: store.planTotalReimbursements.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), color: .teal, icon: "arrow.triangle.2.circlepath.circle.fill")
                        PlanMetricCell(title: "Fixed & Bills", amount: store.planFixedBills.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), color: .orange, icon: "house.fill")
                        if !store.isKidRestrictedMode {
                            PlanMetricCell(title: "Debt Payments", amount: store.planTotalDebt.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), color: .red, icon: "creditcard.fill")
                        }
                        PlanMetricCell(title: "Miscellaneous", amount: store.planMiscBudget.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), color: store.activeAccent.highlight, icon: "cart.fill")
                        PlanMetricCell(title: "Splits Owed", amount: store.totalOwedToYouFromSplits.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), color: .pink, icon: "person.2.fill")
                    }
                }
                .padding(20)
                .background(
                    LinearGradient(
                        colors: store.activeAccent.cardColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(H2Theme.borderGradient(accent: store.activeAccent), lineWidth: 1.2)
                )
                .shadow(color: store.activeAccent.primary.opacity(0.32), radius: 14, x: 0, y: 7)
                .padding(.horizontal)

                // Apple Pay Integration Banner
                Button {
                    showingApplePayGuide = true
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(store.activeAccent.primary.opacity(0.24))
                                .frame(width: 44, height: 44)
                            Image(systemName: "applelogo")
                                .font(.system(size: 20))
                                .foregroundStyle(H2Theme.primaryText)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Apple Pay Auto-Log")
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .foregroundStyle(H2Theme.primaryText)
                            Text("Set up automatic card & GPS logging when tapping Apple Pay")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                }
                .buttonStyle(.plain)
                .padding(.horizontal)

                Picker("Section", selection: $selectedSegment) {
                    Text("Bills (\(store.monthlyBills.count))").tag(0)
                    if !store.isKidRestrictedMode {
                        Text("Debt (\(store.debts.count))").tag(1)
                        Text("Income (\(store.incomeSources.count))").tag(2)
                    }
                    Text("Reimburse").tag(3)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if selectedSegment == 0 {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Monthly Bills & Subscriptions")
                                .font(.system(.headline, design: .rounded))
                                .foregroundStyle(H2Theme.primaryText)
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
                                .font(.system(.headline, design: .rounded))
                                .foregroundStyle(H2Theme.primaryText)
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
                            .foregroundStyle(.red)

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
                                .font(.system(.headline, design: .rounded))
                                .foregroundStyle(H2Theme.primaryText)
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
                                        .font(.caption2)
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
                                .font(.system(.headline, design: .rounded))
                                .foregroundStyle(H2Theme.primaryText)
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
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("+\(bill.reimbursement.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                        .font(.system(.callout, design: .rounded, weight: .bold))
                                        .foregroundStyle(.teal)
                                    Text("Bill: \(bill.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding()
                            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.top)
            .padding(.bottom, 90)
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
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
                Text(amount)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            Spacer()
        }
        .padding(10)
        .background(Color.black.opacity(0.30))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct MonthlyBillRow: View {
    @EnvironmentObject var store: AppDataStore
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
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                Text(suffix)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .textCase(.uppercase)
            }
            .foregroundStyle(.white)
            .frame(width: 42, height: 42)
            .background(bill.color)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(bill.name)
                        .font(.system(.body, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)

                    if bill.group == "Shelter" {
                        Text("Shelter")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(store.activeAccent.primary.opacity(0.24))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .clipShape(Capsule())
                    }
                }

                if bill.reimbursement > 0 {
                    Text("Reimb: \(bill.reimbursement.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) (Net: \(bill.netAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)))")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.teal)
                } else {
                    Text(H2L10n.t(bill.group))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text(bill.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.system(.callout, design: .rounded, weight: .bold))
                    .foregroundStyle(H2Theme.primaryText)

                Button {
                    store.toggleBillPaid(bill)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: bill.isPaidThisMonth ? "checkmark.circle.fill" : "circle")
                        Text(bill.isPaidThisMonth ? store.l("Paid") : store.l("Mark Paid"))
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(bill.isPaidThisMonth ? .green : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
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
    let debt: DebtItem

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "creditcard.fill")
                .foregroundStyle(.red)
                .frame(width: 40, height: 40)
                .background(Color.red.opacity(0.16))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(debt.name)
                    .font(.system(.body, design: .rounded, weight: .bold))
                    .foregroundStyle(H2Theme.primaryText)
                Text("Bal: \(debt.totalBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) • \(String(format: "%.1f", debt.interestRateAPR))% APR")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text(debt.monthlyPayment.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.system(.callout, design: .rounded, weight: .bold))
                    .foregroundStyle(.red)

                Button {
                    store.toggleDebtPaid(debt)
                } label: {
                    Text(debt.isPaidThisMonth ? "\(store.l("Paid")) ✓" : store.l("Mark Paid"))
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background((debt.isPaidThisMonth ? Color.green : H2Theme.overBudget).opacity(0.16))
                        .foregroundStyle(debt.isPaidThisMonth ? .green : H2Theme.overBudget)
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
                                .font(.system(size: 12, weight: .bold, design: .rounded))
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
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
