import SwiftUI
import Charts
import Combine

// MARK: - 1. Unified Net Worth & Coast-FI Math

nonisolated struct NetWorthBreakdown: Equatable, Sendable {
    var bankCash: Double
    var cardCash: Double
    var savingsGoalsTotal: Double
    var investmentsTotal: Double
    var goldValue: Double
    var vehicleEquity: Double
    var otherAssets: Double
    var owedToYou: Double

    var formalDebts: Double
    var cardCreditDebt: Double
    var youOweFriends: Double

    var totalAssets: Double {
        bankCash + cardCash + savingsGoalsTotal + investmentsTotal + goldValue + vehicleEquity + otherAssets + owedToYou
    }

    var totalLiabilities: Double {
        formalDebts + cardCreditDebt + youOweFriends
    }

    var netWorth: Double {
        totalAssets - totalLiabilities
    }
}

nonisolated struct CoastFIEstimate: Equatable, Sendable {
    var fiTargetNumber: Double
    var coastFINumberToday: Double
    var projectedAtRetirement: Double
    var yearsToRetirement: Int
    var progressRatio: Double
    var isCoastFIReached: Bool
}

nonisolated enum NetWorthMath {
    static func coastFI(
        currentInvested: Double,
        annualExpenses: Double,
        expectedNominalReturnPercent: Double = 7.0,
        inflationPercent: Double = 2.5,
        safeWithdrawalRatePercent: Double = 4.0,
        yearsToRetirement: Int = 25
    ) -> CoastFIEstimate {
        let yrs = max(1, yearsToRetirement)
        let swr = max(0.01, safeWithdrawalRatePercent / 100.0)
        let nominal = expectedNominalReturnPercent / 100.0
        let inflation = inflationPercent / 100.0
        let realReturn = max(0.001, ((1.0 + nominal) / max(0.5, 1.0 + inflation)) - 1.0)
        let fiTarget = max(0, annualExpenses) / swr
        let compoundFactor = pow(1.0 + realReturn, Double(yrs))
        let coastToday = fiTarget / max(1.0, compoundFactor)
        let projected = max(0, currentInvested) * compoundFactor
        let ratio = coastToday > 0 ? min(max(currentInvested / coastToday, 0), 2.0) : (currentInvested > 0 ? 1.0 : 0.0)
        return CoastFIEstimate(
            fiTargetNumber: fiTarget,
            coastFINumberToday: coastToday,
            projectedAtRetirement: projected,
            yearsToRetirement: yrs,
            progressRatio: ratio,
            isCoastFIReached: currentInvested >= coastToday && coastToday > 0
        )
    }
}

// MARK: - Unified Net Worth Studio View

struct NetWorthStudioView: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.dismiss) private var dismiss

    @AppStorage("h2_nw_vehicle_equity") private var vehicleEquity: Double = 0
    @AppStorage("h2_nw_years_to_retire") private var yearsToRetire: Int = 25
    @AppStorage("h2_nw_return_rate") private var nominalReturn: Double = 7.0
    @AppStorage("h2_nw_swr_rate") private var withdrawalRate: Double = 4.0

    @State private var extraDebtPayment: Double = 100
    @State private var manualAssetsDraft = ""
    @State private var vehicleDraft = ""

    private var breakdown: NetWorthBreakdown {
        let totalFriendCredits = store.friends.reduce(0.0) { $0 + max(0, store.friendNetBalance(for: $1.id)) }
        let totalFriendDebts = store.friends.reduce(0.0) { $0 + max(0, -store.friendNetBalance(for: $1.id)) }
        return NetWorthBreakdown(
            bankCash: store.totalBankCashBalances,
            cardCash: store.totalCardCashBalances,
            savingsGoalsTotal: store.totalSavingsAccumulated,
            investmentsTotal: store.growth.accountsTotal,
            goldValue: store.growth.goldValue,
            vehicleEquity: max(0, vehicleEquity),
            otherAssets: store.manualAssetsBalance,
            owedToYou: max(totalFriendCredits, store.totalOwedToYouFromSplits),
            formalDebts: store.totalDebtBalance,
            cardCreditDebt: store.totalCardCreditDebt,
            youOweFriends: totalFriendDebts
        )
    }

    private var coastEstimate: CoastFIEstimate {
        let annualSpend = max(12_000, store.planFixedBills * 12 + store.planMiscBudget * 12)
        let investedBase = max(0, breakdown.investmentsTotal + breakdown.goldValue + breakdown.savingsGoalsTotal)
        return NetWorthMath.coastFI(
            currentInvested: investedBase,
            annualExpenses: annualSpend,
            expectedNominalReturnPercent: nominalReturn,
            safeWithdrawalRatePercent: withdrawalRate,
            yearsToRetirement: yearsToRetire
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        heroCard
                        assetsBreakdownCard
                        liabilitiesBreakdownCard
                        coastFICard
                        debtETACard
                        historyCard
                    }
                    .h2ReadableWidth()
                    .padding()
                }
            }
            .navigationTitle(store.l("Net Worth & Coast-FI"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        store.recordNetWorthSnapshot()
                        H2Haptic.success()
                    } label: {
                        Label(store.l("Snapshot"), systemImage: "camera.metering.spot")
                    }
                }
            }
            .onAppear {
                manualAssetsDraft = store.manualAssetsBalance > 0 ? String(format: "%.0f", store.manualAssetsBalance) : ""
                vehicleDraft = vehicleEquity > 0 ? String(format: "%.0f", vehicleEquity) : ""
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.l("UNIFIED NET WORTH"))
                .font(.system(size: 12, weight: .black, design: .rounded))
                .foregroundStyle(store.activeAccent.inkHighlight)

            Text(store.money(breakdown.netWorth))
                .font(.system(size: 36, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(breakdown.netWorth >= 0 ? H2Theme.primaryText : .red)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("TOTAL ASSETS"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(store.money(breakdown.totalAssets))
                        .font(.headline.bold())
                        .monospacedDigit()
                        .foregroundStyle(.green)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("TOTAL LIABILITIES"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(store.money(breakdown.totalLiabilities))
                        .font(.headline.bold())
                        .monospacedDigit()
                        .foregroundStyle(.red)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var assetsBreakdownCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.l("Assets Breakdown"))
                .h2Heading()

            assetRow("Bank Accounts", value: breakdown.bankCash, icon: "building.columns.fill", color: .cyan)
            assetRow("Debit & Cash Cards", value: breakdown.cardCash, icon: "creditcard.fill", color: .mint)
            assetRow("Savings Goals", value: breakdown.savingsGoalsTotal, icon: "target", color: .blue)
            assetRow("Investments", value: breakdown.investmentsTotal, icon: "chart.line.uptrend.xyaxis", color: .green)
            assetRow("Gold Holdings", value: breakdown.goldValue, icon: "scalemass.fill", color: .yellow)
            assetRow("Friend Splits & IOUs Owed", value: breakdown.owedToYou, icon: "person.2.fill", color: .pink)

            HStack(spacing: 8) {
                TextField(store.l("Vehicle equity"), text: $vehicleDraft)
                    .h2DecimalKeyboard()
                    .padding(8)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                Button(store.l("Save")) {
                    vehicleEquity = max(0, HalalMath.amount(vehicleDraft) ?? 0)
                    H2Haptic.success()
                }
                .buttonStyle(.bordered)
                .tint(store.activeAccent.inkHighlight)
            }

            HStack(spacing: 8) {
                TextField(store.l("Other manual assets"), text: $manualAssetsDraft)
                    .h2DecimalKeyboard()
                    .padding(8)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                Button(store.l("Update")) {
                    store.manualAssetsBalance = max(0, HalalMath.amount(manualAssetsDraft) ?? 0)
                    store.recordNetWorthSnapshot()
                    H2Haptic.success()
                }
                .buttonStyle(.bordered)
                .tint(store.activeAccent.inkHighlight)
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var liabilitiesBreakdownCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.l("Liabilities & Balances Owed"))
                .h2Heading()
            assetRow("Loans & Lines of Credit", value: breakdown.formalDebts, icon: "doc.text.fill", color: .red)
            assetRow("Credit Card Balances", value: breakdown.cardCreditDebt, icon: "creditcard.trianglebadge.exclamationmark", color: .orange)
            assetRow("Owed to Friends", value: breakdown.youOweFriends, icon: "person.crop.circle.badge.minus", color: .yellow)
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var coastFICard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.l("Coast-FI Estimator"), systemImage: "flame.fill")
                    .h2Heading()
                Spacer()
                Text(coastEstimate.isCoastFIReached ? store.l("Reached!") : "\(Int((coastEstimate.progressRatio * 100).rounded()))%")
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background((coastEstimate.isCoastFIReached ? Color.green : store.activeAccent.primary).opacity(0.2))
                    .foregroundStyle(coastEstimate.isCoastFIReached ? .green : store.activeAccent.inkHighlight)
                    .clipShape(Capsule())
            }

            ProgressView(value: min(1.0, coastEstimate.progressRatio))
                .tint(coastEstimate.isCoastFIReached ? .green : store.activeAccent.primary)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("COAST-FI TODAY"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(store.money(coastEstimate.coastFINumberToday))
                        .font(.subheadline.bold())
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("FULL FI TARGET"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(store.money(coastEstimate.fiTargetNumber))
                        .font(.subheadline.bold())
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("PROJECTED"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(store.money(coastEstimate.projectedAtRetirement))
                        .font(.subheadline.bold())
                        .monospacedDigit()
                        .foregroundStyle(.green)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Stepper(value: $yearsToRetire, in: 5...45) {
                Text("\(store.l("Years to retirement")): \(yearsToRetire)")
                    .font(.caption.bold())
            }
            HStack {
                Text("\(store.l("Annual return")): \(String(format: "%.1f%%", nominalReturn))")
                    .font(.caption)
                Slider(value: $nominalReturn, in: 4.0...11.0, step: 0.5)
                    .tint(store.activeAccent.inkHighlight)
            }
            HStack {
                Text("\(store.l("Withdrawal rate")): \(String(format: "%.1f%%", withdrawalRate))")
                    .font(.caption)
                Slider(value: $withdrawalRate, in: 3.0...5.0, step: 0.25)
                    .tint(store.activeAccent.inkHighlight)
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var debtETACard: some View {
        let avalanche = store.simulateDebtPayoff(extraMonthlyPayment: extraDebtPayment, strategy: .avalanche)
        let snowball = store.simulateDebtPayoff(extraMonthlyPayment: extraDebtPayment, strategy: .snowball)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(store.l("Debt-Free ETA"), systemImage: "calendar.badge.checkmark")
                    .h2Heading()
                Spacer()
                Text(avalanche.monthsToPayoff == 0 ? store.l("Debt Free!") : "\(avalanche.monthsToPayoff) \(store.l("months"))")
                    .font(.subheadline.bold())
                    .foregroundStyle(avalanche.monthsToPayoff == 0 ? .green : store.activeAccent.inkHighlight)
            }

            if store.totalDebtBalance > 0 {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Avalanche"))
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        Text("\(avalanche.monthsToPayoff) mo • \(store.money(avalanche.totalInterestPaid)) int")
                            .font(.caption.monospacedDigit())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Snowball"))
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        Text("\(snowball.monthsToPayoff) mo • \(store.money(snowball.totalInterestPaid)) int")
                            .font(.caption.monospacedDigit())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                HStack {
                    Text("\(store.l("Extra/mo")): \(store.money(extraDebtPayment))")
                        .font(.caption)
                    Slider(value: $extraDebtPayment, in: 0...1000, step: 25)
                        .tint(store.activeAccent.primary)
                }
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.l("Net Worth Timeline"))
                .h2Heading()

            if store.netWorthHistory.isEmpty {
                Text(store.l("Tap Snapshot above to log today's net worth point."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Chart(store.netWorthHistory) { point in
                    AreaMark(
                        x: .value("Date", point.date),
                        y: .value("Net Worth", point.netWorth)
                    )
                    .foregroundStyle(LinearGradient(colors: [store.activeAccent.primary.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom))

                    LineMark(
                        x: .value("Date", point.date),
                        y: .value("Net Worth", point.netWorth)
                    )
                    .foregroundStyle(store.activeAccent.inkHighlight)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                }
                .frame(height: 170)
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private func assetRow(_ title: String, value: Double, icon: String, color: Color) -> some View {
        HStack {
            Image(systemName: icon)
                .foregroundStyle(color)
                .frame(width: 24)
            Text(store.l(title))
                .font(.subheadline)
            Spacer()
            Text(store.money(value))
                .font(.subheadline.bold())
                .monospacedDigit()
        }
    }
}

// MARK: - 2. Payday Sinking Funds

nonisolated enum PayFrequency: String, CaseIterable, Codable, Identifiable, Sendable {
    case weekly = "Weekly"
    case biweekly = "Biweekly"
    case semimonthly = "Semi-monthly"
    case monthly = "Monthly"

    var id: String { rawValue }

    var paychecksPerYear: Double {
        switch self {
        case .weekly: return 52
        case .biweekly: return 26
        case .semimonthly: return 24
        case .monthly: return 12
        }
    }

    var daysPerPaycheck: Double {
        365.0 / paychecksPerYear
    }
}

nonisolated struct SinkingFund: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var iconName: String = "shield.checkered"
    var colorHex: String = "7C3AED"
    var targetAmount: Double
    var savedAmount: Double = 0
    var dueDate: Date
    var payFrequency: PayFrequency = .biweekly
    var autoReserveOnPayday: Bool = true

    var remainingAmount: Double {
        max(0, targetAmount - savedAmount)
    }

    var progress: Double {
        guard targetAmount > 0 else { return 1.0 }
        return min(max(savedAmount / targetAmount, 0), 1.0)
    }

    func paychecksRemaining(from now: Date = Date()) -> Int {
        let days = max(1.0, dueDate.timeIntervalSince(now) / 86_400.0)
        return max(1, Int(ceil(days / payFrequency.daysPerPaycheck)))
    }

    func perPaycheckReserve(from now: Date = Date()) -> Double {
        guard remainingAmount > 0 else { return 0 }
        return remainingAmount / Double(paychecksRemaining(from: now))
    }
}

@MainActor
final class SinkingFundsStore: ObservableObject {
    static let shared = SinkingFundsStore()

    @Published var funds: [SinkingFund] = [] {
        didSet { save() }
    }

    private var activeProfileKey = "default"

    private init() {
        open(profileId: nil)
    }

    func open(profileId: UUID?) {
        activeProfileKey = "h2_sinking_funds_\(profileId?.uuidString ?? "shared")_v1"
        if let data = UserDefaults.standard.data(forKey: activeProfileKey),
           let decoded = try? JSONDecoder().decode([SinkingFund].self, from: data) {
            funds = decoded
        } else {
            funds = [
                SinkingFund(
                    name: "Auto Insurance Renewal",
                    iconName: "car.fill",
                    colorHex: "3B82F6",
                    targetAmount: 1_200,
                    savedAmount: 300,
                    dueDate: Calendar.current.date(byAdding: .month, value: 6, to: Date()) ?? Date(),
                    payFrequency: .biweekly
                ),
                SinkingFund(
                    name: "Holiday Gifts",
                    iconName: "gift.fill",
                    colorHex: "EC4899",
                    targetAmount: 600,
                    savedAmount: 120,
                    dueDate: Calendar.current.date(byAdding: .month, value: 5, to: Date()) ?? Date(),
                    payFrequency: .biweekly
                )
            ]
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(funds) {
            UserDefaults.standard.set(data, forKey: activeProfileKey)
        }
    }

    func add(_ fund: SinkingFund) {
        funds.append(fund)
    }

    func update(_ fund: SinkingFund) {
        if let idx = funds.firstIndex(where: { $0.id == fund.id }) {
            funds[idx] = fund
        }
    }

    func delete(id: UUID) {
        funds.removeAll { $0.id == id }
    }

    func contribute(id: UUID, amount: Double) {
        guard amount > 0, let idx = funds.firstIndex(where: { $0.id == id }) else { return }
        funds[idx].savedAmount = min(funds[idx].targetAmount, funds[idx].savedAmount + amount)
    }

    @discardableResult
    func reserveOnePaycheckAll(now: Date = Date()) -> Double {
        var totalReserved = 0.0
        for idx in funds.indices where funds[idx].autoReserveOnPayday && funds[idx].remainingAmount > 0 {
            let chunk = min(funds[idx].remainingAmount, funds[idx].perPaycheckReserve(from: now))
            funds[idx].savedAmount += chunk
            totalReserved += chunk
        }
        return totalReserved
    }

    func totalPerPaycheckReserve(now: Date = Date()) -> Double {
        funds.filter(\.autoReserveOnPayday).reduce(0) { $0 + $1.perPaycheckReserve(from: now) }
    }
}

struct SinkingFundsPlanCard: View {
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var manager = SinkingFundsStore.shared
    @State private var showingFullStudio = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(store.l("Payday Sinking Funds"), systemImage: "banknote.fill")
                    .h2Heading()
                Spacer()
                Button(store.l("Manage")) {
                    showingFullStudio = true
                }
                .font(.caption.bold())
                .foregroundStyle(store.activeAccent.inkHighlight)
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Per Paycheck Reserve"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(store.money(manager.totalPerPaycheckReserve()))
                        .font(.title3.bold())
                        .monospacedDigit()
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                Spacer()
                Button {
                    _ = manager.reserveOnePaycheckAll()
                    H2Haptic.success()
                } label: {
                    Label(store.l("Reserve Payday"), systemImage: "checkmark.circle.fill")
                        .font(.caption.bold())
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }

            ForEach(manager.funds.prefix(3)) { fund in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(fund.name)
                            .font(.caption.bold())
                        Spacer()
                        Text("\(store.money(fund.perPaycheckReserve()))/pay")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: fund.progress)
                        .tint(Color(hexString: fund.colorHex) ?? store.activeAccent.inkHighlight)
                }
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
        .sheet(isPresented: $showingFullStudio) {
            SinkingFundsView().environmentObject(store)
        }
        .onAppear { manager.open(profileId: store.activeProfileId) }
        .onChange(of: store.activeProfileId) { _, newId in manager.open(profileId: newId) }
    }
}

struct SinkingFundsView: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var manager = SinkingFundsStore.shared
    @State private var showingEditor = false
    @State private var editingFund: SinkingFund? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView {
                    VStack(spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.l("TOTAL PER PAYCHECK"))
                                    .font(.system(size: 11, weight: .black))
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                Text(store.money(manager.totalPerPaycheckReserve()))
                                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                            }
                            Spacer()
                            Button {
                                _ = manager.reserveOnePaycheckAll()
                                H2Haptic.success()
                            } label: {
                                Text(store.l("Reserve Payday"))
                                    .font(.subheadline.bold())
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.activeAccent.primary)
                        }
                        .padding()
                        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)

                        ForEach(manager.funds) { fund in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Image(systemName: fund.iconName)
                                        .foregroundStyle(Color(hexString: fund.colorHex) ?? store.activeAccent.inkHighlight)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(fund.name)
                                            .font(.headline.bold())
                                        Text("\(fund.paychecksRemaining()) \(store.l("paychecks left")) • \(store.l(fund.payFrequency.rawValue))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text("\(store.money(fund.perPaycheckReserve()))/pay")
                                            .font(.subheadline.bold())
                                            .monospacedDigit()
                                            .foregroundStyle(store.activeAccent.inkHighlight)
                                        Text("\(store.money(fund.savedAmount)) / \(store.money(fund.targetAmount))")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                ProgressView(value: fund.progress)
                                    .tint(Color(hexString: fund.colorHex) ?? store.activeAccent.inkHighlight)

                                HStack {
                                    Button("+ \(store.money(fund.perPaycheckReserve()))") {
                                        manager.contribute(id: fund.id, amount: fund.perPaycheckReserve())
                                        H2Haptic.success()
                                    }
                                    .font(.caption.bold())
                                    .buttonStyle(.bordered)
                                    Spacer()
                                    Button(store.l("Edit")) { editingFund = fund }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Button(role: .destructive) {
                                        manager.delete(id: fund.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption)
                                    }
                                }
                            }
                            .padding()
                            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                        }
                    }
                    .h2ReadableWidth()
                    .padding()
                }
            }
            .navigationTitle(store.l("Sinking Funds"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.l("Done")) { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { showingEditor = true } label: { Image(systemName: "plus.circle.fill") }
                }
            }
            .sheet(isPresented: $showingEditor) {
                SinkingFundEditorSheet(fund: nil).environmentObject(store)
            }
            .sheet(item: $editingFund) { existing in
                SinkingFundEditorSheet(fund: existing).environmentObject(store)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

private struct SinkingFundEditorSheet: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    let fund: SinkingFund?

    @State private var name = ""
    @State private var targetText = "1000"
    @State private var savedText = "0"
    @State private var dueDate = Calendar.current.date(byAdding: .month, value: 6, to: Date()) ?? Date()
    @State private var frequency: PayFrequency = .biweekly
    @State private var autoReserve = true

    var body: some View {
        NavigationStack {
            Form {
                Section(store.l("Sinking Fund Details")) {
                    TextField(store.l("Goal name (e.g. Tuition, Car Insurance)"), text: $name)
                    AmountRow("Target Amount", text: $targetText)
                    AmountRow("Already Saved", text: $savedText)
                    DatePicker(store.l("Due Date"), selection: $dueDate, in: Date()..., displayedComponents: .date)
                    Picker(store.l("Pay Frequency"), selection: $frequency) {
                        ForEach(PayFrequency.allCases) { Text(store.l($0.rawValue)).tag($0) }
                    }
                    Toggle(store.l("Include in Payday Auto-Reserve"), isOn: $autoReserve)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(fund == nil ? store.l("New Sinking Fund") : store.l("Edit Sinking Fund"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Save")) {
                        let target = max(1, HalalMath.amount(targetText) ?? 1000)
                        let saved = min(target, max(0, HalalMath.amount(savedText) ?? 0))
                        let entry = SinkingFund(
                            id: fund?.id ?? UUID(),
                            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                            targetAmount: target,
                            savedAmount: saved,
                            dueDate: dueDate,
                            payFrequency: frequency,
                            autoReserveOnPayday: autoReserve
                        )
                        if fund != nil {
                            SinkingFundsStore.shared.update(entry)
                        } else {
                            SinkingFundsStore.shared.add(entry)
                        }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let fund {
                    name = fund.name
                    targetText = fund.targetAmount.plainNumber
                    savedText = fund.savedAmount.plainNumber
                    dueDate = fund.dueDate
                    frequency = fund.payFrequency
                    autoReserve = fund.autoReserveOnPayday
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

// MARK: - 3. Smart Travel & FX Mode

struct TravelTripConfig: Codable, Equatable, Sendable {
    var tripName: String = "Muscat & Dubai Trip"
    var isActive: Bool = false
    var destinationCurrency: SupportedCurrency = .omr
    var destinationTimeZoneID: String = "Asia/Muscat"
    var tripBudgetHomeCurrency: Double = 1500
    var localTaxPercent: Double = 5.0
    var localTipPercent: Double = 10.0
    var startDate: Date = Date()
    var endDate: Date = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
}

enum TravelFXMath {
    static func convertToHome(foreignAmount: Double, foreign: SupportedCurrency, home: SupportedCurrency) -> Double {
        foreign.convert(foreignAmount, to: home)
    }

    nonisolated static func splitTipAndTaxTotal(subtotal: Double, taxPercent: Double, tipPercent: Double) -> (tax: Double, tip: Double, total: Double) {
        let safeSub = max(0, subtotal)
        let tax = safeSub * max(0, taxPercent) / 100.0
        let tip = safeSub * max(0, tipPercent) / 100.0
        return (tax, tip, safeSub + tax + tip)
    }
}

struct TravelModeView: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("h2_travel_mode_config_v1") private var configData: Data = Data()

    @State private var trip = TravelTripConfig()
    @State private var foreignInput = "25.00"
    @State private var merchantTitle = "Travel Expense"
    @State private var isRefreshingFX = false
    @State private var loggedBanner: String? = nil

    private var homeCurrency: SupportedCurrency {
        store.activeProfile?.currency ?? .cad
    }

    private var convertedHome: Double {
        let val = max(0, HalalMath.amount(foreignInput) ?? 0)
        return TravelFXMath.convertToHome(foreignAmount: val, foreign: trip.destinationCurrency, home: homeCurrency)
    }

    private var tipBreakdown: (tax: Double, tip: Double, total: Double) {
        let val = max(0, HalalMath.amount(foreignInput) ?? 0)
        return TravelFXMath.splitTipAndTaxTotal(subtotal: val, taxPercent: trip.localTaxPercent, tipPercent: trip.localTipPercent)
    }

    private var tripSpent: Double {
        let cal = Calendar.current
        let start = cal.startOfDay(for: trip.startDate)
        let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: trip.endDate)) ?? trip.endDate
        return store.transactions
            .filter { $0.type == .expense && $0.date >= start && $0.date <= end }
            .reduce(0) { $0 + $1.amount }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        tripHeaderCard
                        clocksCard
                        fxConverterCard
                        tipTaxCard
                    }
                    .h2ReadableWidth()
                    .padding()
                }
            }
            .navigationTitle(store.l("Travel & FX Mode"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.l("Done")) { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task {
                            isRefreshingFX = true
                            _ = await SupportedCurrency.refreshLiveRates()
                            isRefreshingFX = false
                        }
                    } label: {
                        if isRefreshingFX {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
            }
            .onAppear {
                if let decoded = try? JSONDecoder().decode(TravelTripConfig.self, from: configData) {
                    trip = decoded
                }
            }
            .onChange(of: trip) { _, newVal in
                if let data = try? JSONEncoder().encode(newVal) {
                    configData = data
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private var tripHeaderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField(store.l("Trip name"), text: $trip.tripName)
                    .font(.title3.bold())
                Toggle(store.l("Active"), isOn: $trip.isActive)
                    .labelsHidden()
                    .tint(store.activeAccent.primary)
            }

            let progress = trip.tripBudgetHomeCurrency > 0 ? min(1.0, tripSpent / trip.tripBudgetHomeCurrency) : 0
            ProgressView(value: progress)
                .tint(progress > 0.9 ? .red : store.activeAccent.primary)

            HStack {
                Text("\(store.l("Trip Spend")): \(store.money(tripSpent)) / \(store.money(trip.tripBudgetHomeCurrency))")
                    .font(.caption.bold())
                    .monospacedDigit()
                Spacer()
                Text(SupportedCurrency.lastFXSyncDescription)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Picker(store.l("Local Currency"), selection: $trip.destinationCurrency) {
                ForEach(SupportedCurrency.allCases) { curr in
                    Text("\(curr.flagEmoji) \(curr.code) — \(curr.displayName)").tag(curr)
                }
            }

            Stepper(value: $trip.tripBudgetHomeCurrency, in: 100...25_000, step: 100) {
                Text("\(store.l("Trip Budget")): \(store.money(trip.tripBudgetHomeCurrency))")
                    .font(.caption.bold())
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var clocksCard: some View {
        let destZone = TimeZone(identifier: trip.destinationTimeZoneID) ?? .current
        let homeTime = Date().formatted(date: .omitted, time: .shortened)
        let destFormatter = DateFormatter()
        destFormatter.timeZone = destZone
        destFormatter.timeStyle = .short

        return VStack(alignment: .leading, spacing: 8) {
            Label(store.l("Home vs. Destination Clock"), systemImage: "clock.badge.checkmark.fill")
                .h2Heading()

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("HOME TIME"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(homeTime)
                        .font(.title2.bold())
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(H2Theme.obsidianElevated)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 2) {
                    Text(destZone.abbreviation() ?? "LOCAL")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    Text(destFormatter.string(from: Date()))
                        .font(.title2.bold())
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(H2Theme.obsidianElevated)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            Picker(store.l("Destination Time Zone"), selection: $trip.destinationTimeZoneID) {
                ForEach(WorldClockCity.catalog) { city in
                    Text("\(city.cityName) (\(city.countryLabel))").tag(city.timeZoneIdentifier)
                }
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var fxConverterCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(store.l("Live FX Converter"), systemImage: "coloncurrencysign.arrow.trianglehead.counterclockwise.rotate.90")
                    .h2Heading()
                Spacer()
                Text("1 \(trip.destinationCurrency.code) = \(SupportedCurrency.formattedExchangeRate(from: trip.destinationCurrency, to: homeCurrency))")
                    .font(.caption.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
            }

            HStack {
                TextField("Amount", text: $foreignInput)
                    .h2DecimalKeyboard()
                    .font(.title2.bold())
                    .padding(10)
                    .background(H2Theme.obsidianElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Text(trip.destinationCurrency.code)
                    .font(.headline.bold())
                Image(systemName: "arrow.right")
                    .foregroundStyle(.secondary)
                Text(store.money(convertedHome))
                    .font(.title3.bold())
                    .monospacedDigit()
                    .foregroundStyle(.green)
            }

            TextField(store.l("Merchant / Description"), text: $merchantTitle)
                .padding(10)
                .background(H2Theme.obsidianElevated)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            Button {
                guard convertedHome > 0 else { return }
                let category = store.suggestedCategory(forTitle: merchantTitle) ?? store.categories.first
                let tx = AppTransaction(
                    title: merchantTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? trip.tripName : merchantTitle,
                    amount: convertedHome,
                    type: .expense,
                    categoryId: category?.id ?? UUID(),
                    date: Date(),
                    notes: "\(trip.tripName) (\(foreignInput) \(trip.destinationCurrency.code))",
                    paymentMethod: .card
                )
                store.addTransaction(tx)
                loggedBanner = "\(store.l("Logged")) \(store.money(convertedHome)) (\(foreignInput) \(trip.destinationCurrency.code))"
                H2Haptic.success()
            } label: {
                Label(store.l("Log Converted Expense in Home Currency"), systemImage: "plus.circle.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(store.activeAccent.primary)

            if let loggedBanner {
                Text(loggedBanner)
                    .font(.caption.bold())
                    .foregroundStyle(.green)
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var tipTaxCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(store.l("Tip & Tax Quick Split"), systemImage: "percent")
                .h2Heading()

            HStack {
                Text("\(store.l("Tax")): \(Int(trip.localTaxPercent))%")
                    .font(.caption.bold())
                Slider(value: $trip.localTaxPercent, in: 0...25, step: 1)
                Text("\(store.l("Tip")): \(Int(trip.localTipPercent))%")
                    .font(.caption.bold())
                Slider(value: $trip.localTipPercent, in: 0...25, step: 1)
            }
            .tint(store.activeAccent.inkHighlight)

            let homeTotal = TravelFXMath.convertToHome(foreignAmount: tipBreakdown.total, foreign: trip.destinationCurrency, home: homeCurrency)
            HStack {
                VStack(alignment: .leading) {
                    Text(store.l("Local Total"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(String(format: "%.2f", tipBreakdown.total)) \(trip.destinationCurrency.code)")
                        .font(.headline.bold())
                        .monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(store.l("Home Equivalent"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(store.money(homeTotal))
                        .font(.headline.bold())
                        .monospacedDigit()
                        .foregroundStyle(.green)
                }
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }
}
