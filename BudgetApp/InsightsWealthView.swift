import SwiftUI
import Charts

enum WealthSection: String, CaseIterable, Identifiable {
    case invest, save, interestFree, insights

    static let storageKey = "h2_wealth_section"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .invest: "Invest"
        case .save: "Saving"
        case .interestFree: "Interest-free"
        case .insights: "Insights"
        }
    }
}

struct InsightsWealthView: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @ObservedObject private var plans = PlanStore.shared
    @State private var showingPlans = false
    @AppStorage(Faith.islamic.key) private var islamic = false
    @AppStorage(WealthSection.storageKey) private var section = WealthSection.invest
    @State private var extraDebtPayment: Double = 100
    @State private var debtStrategy: DebtPayoffStrategy = .avalanche
    @State private var affordabilityInput = ""
    @State private var affordabilityCategoryId: UUID? = nil
    @State private var showingAddGoalSheet = false
    @State private var suggestedGoal: SavingsGoal? = nil
    @State private var goalToEdit: SavingsGoal? = nil
    @State private var manualAssetsText = ""

    private var planCard: some View {
        HalalCard {
            Label(H2L10n.t(Plan.gold.title), systemImage: Plan.gold.icon).font(.system(.title3, design: .rounded, weight: .heavy))
            Text(store.l("Investing is part of this plan. Everything you've already saved stays yours.")).font(.subheadline)
            Button(store.l("See Plans")) { showingPlans = true }.buttonStyle(.borderedProminent).tint(store.activeAccent.primary)
        }
        .sheet(isPresented: $showingPlans) { PlansView(needed: .gold).h2Sheet(store) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        PillPicker(selection: $section, options: WealthSection.allCases.map { ($0, store.l($0.title)) })

                        switch section {
                        case .invest: if plans.allows(.invest) { InvestView().id(store.activeProfileId) } else { planCard }
                        case .save:
                            goalsAndAffordabilitySection
                            if islamic { HalalIncomeCard() }
                        case .interestFree:
                            InterestCoachView()
                            if store.totalDebtBalance > 0 { debtPayoffSection }
                        case .insights: analyticsSection
                        }

                        Color.clear.frame(height: 80)
                    }
                    .animation(reducesMotion ? nil : .snappy(duration: 0.25), value: section)
                    .h2ReadableWidth()
                    .padding(.vertical)
                }
                .h2InteractiveKeyboardDismiss()
            }
            .navigationTitle(store.l("Invest & save"))
            .h2InlineNavigationTitle()
            .toolbar {
                #if os(iOS)
                // The number keyboard has no key that closes it.
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(store.l("Done")) {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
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
            }
            .sheet(isPresented: $showingAddGoalSheet) {
                AddEditGoalSheet()
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
            .sheet(item: $suggestedGoal) { AddEditGoalSheet(suggestion: $0).h2Sheet(store) }
            .sheet(item: $goalToEdit) { goal in
                AddEditGoalSheet(goalToEdit: goal)
                    .h2Sheet(store)
            }
            .onAppear {
                manualAssetsText = store.manualAssetsBalance > 0 ? String(format: "%.0f", store.manualAssetsBalance) : ""
            }
        }
    }

    // MARK: - Section 0: Analytics, Net Worth & Forecasts

    private var analyticsSection: some View {
        VStack(spacing: 16) {
            if !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode {
                BuddyBudCompactBanner()
                    .padding(.horizontal)
                BudgetWrappedCard()
                    .padding(.horizontal)
            }
            H2Columns(spacing: 16) {
                MonthChart()
                WhereItWentChart()
                MoreSection(title: "See the numbers") {
                    VStack(spacing: 14) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(store.l("SUBSCRIPTIONS"), systemImage: "repeat.circle.fill")
                                    .font(.system(size: 12, weight: .black, design: .rounded))
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                Text(store.annualizedSubscriptionCost.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(H2Theme.primaryText)
                                Text(String(format: store.l("%@/mo annualized"), store.monthlySubscriptionTotal.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)))
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                            VStack(alignment: .leading, spacing: 6) {
                                Label(store.l("SAVINGS RATE"), systemImage: "leaf.fill")
                                    .font(.system(size: 12, weight: .black, design: .rounded))
                                    .foregroundStyle(.green)
                                Text(String(format: "%.1f%%", store.savingsRate))
                                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(H2Theme.primaryText)
                                Text(store.l("Live income retained"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                TextField(store.l("Other assets not listed under Invest"), text: $manualAssetsText)
                                    .h2DecimalKeyboard()
                                    .font(.caption)
                                    .foregroundStyle(H2Theme.primaryText)
                                    .padding(10)
                                    .background(H2Theme.obsidianElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                Button(store.l("Update Assets")) {
                                    store.manualAssetsBalance = max(0, HalalMath.amount(manualAssetsText) ?? 0)
                                    store.recordNetWorthSnapshot()
                                    H2Haptic.success()
                                }
                                .font(.caption.bold())
                                .buttonStyle(.bordered)
                                .tint(store.activeAccent.inkHighlight)
                            }
                        }
                        .padding(18)
                        .h2ObsidianCard(accent: store.activeAccent)
                    }
                }
            } trailing: {
                WeekChart()
                BudgetBars()
                NetWorthChart()
            }
            .padding(.horizontal)

            if !store.topMerchants().isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.l("Top Merchants"))
                        .h2Heading()

                    ForEach(store.topMerchants(), id: \.name) { merchant in
                        HStack {
                            Text(merchant.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(H2Theme.primaryText)
                            Spacer()
                            Text(String(format: store.l("%ld×"), merchant.count))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Text(merchant.total.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                .font(.subheadline.bold())
                                .monospacedDigit()
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .padding()
                .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
                .padding(.horizontal)
            }
        }
    }

    // MARK: - Section 1: Debt Payoff Simulator

    private var debtPayoffSection: some View {
        let sim = store.simulateDebtPayoff(extraMonthlyPayment: extraDebtPayment, strategy: debtStrategy)
        let avalancheSim = store.simulateDebtPayoff(extraMonthlyPayment: extraDebtPayment, strategy: .avalanche)
        let snowballSim = store.simulateDebtPayoff(extraMonthlyPayment: extraDebtPayment, strategy: .snowball)
        let interestDelta = snowballSim.totalInterestPaid - avalancheSim.totalInterestPaid
        let monthDelta = snowballSim.monthsToPayoff - avalancheSim.monthsToPayoff

        return VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("TOTAL DEBT BALANCE"))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                        Text(store.totalDebtBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.red)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(store.l("PAYOFF ETA"))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                        Text(sim.monthsToPayoff == 0 ? store.l("Debt Free!") : String(format: store.l("%ld months"), sim.monthsToPayoff))
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.green)
                    }
                }

                Picker(store.l("Payoff Strategy"), selection: $debtStrategy) {
                    ForEach(DebtPayoffStrategy.allCases) { strat in
                        Text(store.l(strat.rawValue)).tag(strat)
                    }
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(store.l("Extra Monthly Payment:"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(H2Theme.primaryText)
                        Spacer()
                        Text("+\(extraDebtPayment.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier))")
                            .font(.headline.bold())
                            .monospacedDigit()
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    Slider(value: $extraDebtPayment, in: 0...1000, step: 25)
                        .tint(store.activeAccent.primary)
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("MONTHS SAVED"))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.secondary)
                        Text(String(format: store.l("%ld mo"), sim.monthsSaved))
                            .font(.headline.bold())
                            .monospacedDigit()
                            .foregroundStyle(.green)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("INTEREST SAVED"))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.secondary)
                        Text(sim.interestSaved.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                            .font(.headline.bold())
                            .monospacedDigit()
                            .foregroundStyle(.green)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                // Side-by-side Avalanche vs. Snowball comparison
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(store.l("Avalanche vs. Snowball"))
                            .font(.caption.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                        Spacer()
                        if abs(interestDelta) >= 1 {
                            Text(interestDelta > 0
                                 ? "\(store.l("Avalanche saves")) \(interestDelta.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))"
                                 : "\(store.l("Snowball saves")) \(abs(interestDelta).formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                .font(.caption2.bold())
                                .foregroundStyle(.green)
                        }
                    }

                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.l("Highest APR First"))
                                .font(.caption2.bold())
                                .foregroundStyle(.secondary)
                            Text("\(avalancheSim.monthsToPayoff) mo")
                                .font(.subheadline.bold())
                                .monospacedDigit()
                            Text("\(avalancheSim.totalInterestPaid.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) \(store.l("interest"))")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(H2Theme.obsidianElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.l("Smallest Balance First"))
                                .font(.caption2.bold())
                                .foregroundStyle(.secondary)
                            Text("\(snowballSim.monthsToPayoff) mo\(monthDelta != 0 ? " (\(monthDelta > 0 ? "+\(monthDelta)" : "\(monthDelta)"))" : "")")
                                .font(.subheadline.bold())
                                .monospacedDigit()
                            Text("\(snowballSim.totalInterestPaid.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) \(store.l("interest"))")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(H2Theme.obsidianElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            .padding()
            .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
            .padding(.horizontal)

            VStack(alignment: .leading, spacing: 10) {
                Text(store.l("Payoff Trajectory"))
                    .h2Heading()

                Chart(sim.trajectory) { point in
                    AreaMark(
                        x: .value(store.l("Month"), point.month),
                        y: .value(store.l("Remaining Debt"), point.remainingDebt)
                    )
                    .foregroundStyle(
                        LinearGradient(colors: [store.activeAccent.primary.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom)
                    )

                    LineMark(
                        x: .value(store.l("Month"), point.month),
                        y: .value(store.l("Remaining Debt"), point.remainingDebt)
                    )
                    .foregroundStyle(store.activeAccent.inkHighlight)
                    .lineStyle(StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                }
                .chartXAxisLabel(store.l("Months from today"))
                .frame(height: 190)
            }
            .padding()
            .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
            .padding(.horizontal)
        }
    }

    // MARK: - Section 2: Savings Goals & Affordability Check

    private var goalsAndAffordabilitySection: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Label(store.l("Can I Afford This?"), systemImage: "wand.and.stars")
                    .h2Heading()

                HStack(spacing: 10) {
                    TextField(store.l("Enter amount (e.g. 125)"), text: $affordabilityInput)
                        .h2DecimalKeyboard()
                        .foregroundStyle(H2Theme.primaryText)
                        .padding(12)
                        .background(H2Theme.obsidianElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Picker(store.l("Category"), selection: $affordabilityCategoryId) {
                        Text(store.l("Overall")).tag(UUID?.none)
                        ForEach(store.categories) { cat in
                            Text(cat.name).tag(UUID?.some(cat.id))
                        }
                    }
                    .pickerStyle(.menu)
                }

                if let amount = HalalMath.amount(affordabilityInput), amount > 0 {
                    let result = store.affordabilityCheck(amount: amount, categoryId: affordabilityCategoryId)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: result.canAffordSafely ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(result.canAffordSafely ? .green : .red)
                            Text(result.verdictHeadline)
                                .font(.subheadline.bold())
                                .foregroundStyle(result.canAffordSafely ? .green : .red)
                        }
                        Text(result.verdictDetail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background((result.canAffordSafely ? Color.green : Color.red).opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding()
            .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
            .padding(.horizontal)

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(store.l("Savings Goals"))
                        .h2Heading()
                    Spacer()
                    Button {
                        showingAddGoalSheet = true
                    } label: {
                        Label(store.l("New Goal"), systemImage: "plus.circle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(goalIdeas) { idea in
                            Button { suggestedGoal = idea } label: { Label(idea.name, systemImage: idea.iconName).font(.caption.bold()) }
                                .buttonStyle(.bordered)
                                .tint(store.activeAccent.inkHighlight)
                        }
                    }
                    .padding(.horizontal)
                }

                ForEach(store.savingsGoals) { goal in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: goal.iconName)
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                                .background(goal.color)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(goal.name)
                                    .font(.system(.body, design: .rounded, weight: .bold))
                                    .foregroundStyle(H2Theme.primaryText)
                                Text(String(format: store.l("%@ of %@"), goal.currentAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier), goal.targetAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)))
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()

                            Text("\(Int(goal.progress * 100))%")
                                .font(.headline.bold())
                                .monospacedDigit()
                                .foregroundStyle(goal.color)
                        }

                        ProgressView(value: goal.progress)
                            .tint(goal.color)
                            .animation(reducesMotion ? nil : .snappy(duration: 0.25), value: goal.progress)

                        HStack(spacing: 8) {
                            Button("+25") {
                                withAnimation(reducesMotion ? nil : .snappy(duration: 0.25)) {
                                    store.contributeToGoal(id: goal.id, amount: 25)
                                }
                                H2Haptic.success()
                            }
                            .buttonStyle(.glass)
                            .tint(goal.color)

                            Button("+100") {
                                withAnimation(reducesMotion ? nil : .snappy(duration: 0.25)) {
                                    store.contributeToGoal(id: goal.id, amount: 100)
                                }
                                H2Haptic.success()
                            }
                            .buttonStyle(.glass)
                            .tint(goal.color)

                            Spacer()

                            Button {
                                goalToEdit = goal
                            } label: {
                                Image(systemName: "pencil")
                            }
                            .buttonStyle(.glass)

                            Button(role: .destructive) {
                                store.deleteSavingsGoal(id: goal.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.glass)
                        }
                        .font(.caption.bold())
                    }
                    .padding()
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                    .padding(.horizontal)
                }
            }
        }
    }

    /// Ideas that aren't goals yet.
    private var goalIdeas: [SavingsGoal] {
        [
            SavingsGoal(name: store.l("Emergency fund"), targetAmount: 1000, iconName: "shield.fill", colorHex: "10B981"),
            SavingsGoal(name: store.l("Hajj or Umrah"), targetAmount: 5000, iconName: "airplane", colorHex: "06B6D4"),
            SavingsGoal(name: store.l("Home deposit"), targetAmount: 20000, iconName: "house.fill", colorHex: "7C3AED"),
            SavingsGoal(name: store.l("Zakat and charity"), targetAmount: 500, iconName: "heart.fill", colorHex: "EC4899"),
            SavingsGoal(name: store.l("Buy gold"), targetAmount: 1000, iconName: "star.fill", colorHex: "F59E0B"),
        ].filter { idea in !store.savingsGoals.contains { $0.name == idea.name } }
    }

}

struct AddEditGoalSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    var goalToEdit: SavingsGoal? = nil
    var suggestion: SavingsGoal? = nil

    @State private var name = ""
    @State private var targetString = "2000"
    @State private var currentString = "0"
    @State private var selectedIcon = "shield.fill"
    @State private var selectedColorHex = "A855F7"

    private let icons = ["shield.fill", "star.fill", "airplane", "car.fill", "house.fill", "laptopcomputer", "heart.fill", "banknote.fill"]
    private let colors = ["7C3AED", "A855F7", "10B981", "F59E0B", "06B6D4", "EC4899"]

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    Section(store.l("Goal Details")) {
                        TextField(store.l("Goal Name (e.g. Emergency Fund)"), text: $name)
                        TextField(store.l("Target Amount"), text: $targetString)
                            .h2DecimalKeyboard()
                        TextField(store.l("Current Saved"), text: $currentString)
                            .h2DecimalKeyboard()
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section(store.l("Icon")) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                            ForEach(icons, id: \.self) { icon in
                                Image(systemName: icon)
                                    .font(.title3)
                                    .foregroundStyle(selectedIcon == icon ? .white : H2Theme.primaryText)
                                    .frame(width: 44, height: 44)
                                    .background(selectedIcon == icon ? store.activeAccent.primary : H2Theme.obsidianElevated)
                                    .clipShape(Circle())
                                    .onTapGesture { selectedIcon = icon }
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section(store.l("Color")) {
                        HStack(spacing: 14) {
                            ForEach(colors, id: \.self) { hex in
                                Circle()
                                    .fill(Color(hex: hex) ?? store.activeAccent.primary)
                                    .frame(width: 34, height: 34)
                                    .overlay(
                                        Circle().stroke(H2Theme.primaryText, lineWidth: selectedColorHex == hex ? 3 : 0)
                                    )
                                    .onTapGesture { selectedColorHex = hex }
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                .h2HideScrollBackground()
            }
            .navigationTitle(store.l(goalToEdit == nil ? "New Savings Goal" : "Edit Goal"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Save")) {
                        let target = HalalMath.amount(targetString) ?? 1000
                        let current = HalalMath.amount(currentString) ?? 0
                        if var existing = goalToEdit {
                            existing.name = name
                            existing.targetAmount = max(1, target)
                            existing.currentAmount = max(0, current)
                            existing.iconName = selectedIcon
                            existing.colorHex = selectedColorHex
                            store.updateSavingsGoal(existing)
                        } else {
                            store.addSavingsGoal(
                                SavingsGoal(
                                    name: name,
                                    targetAmount: max(1, target),
                                    currentAmount: max(0, current),
                                    iconName: selectedIcon,
                                    colorHex: selectedColorHex
                                )
                            )
                        }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let g = goalToEdit ?? suggestion {
                    name = g.name
                    targetString = g.targetAmount.plainNumber
                    currentString = g.currentAmount.plainNumber
                    selectedIcon = g.iconName
                    selectedColorHex = g.colorHex
                }
            }
        }
    }
}
