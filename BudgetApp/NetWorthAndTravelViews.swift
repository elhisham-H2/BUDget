import SwiftUI
import Charts
import Combine
#if os(iOS) && canImport(PassKit)
import PassKit
import UniformTypeIdentifiers
#endif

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

// MARK: - 3. Smart Travel & FX Mode (Pro Flight AI, Tracker, Goals & Apple Wallet Boarding Pass)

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

nonisolated enum TravelCabinClass: String, CaseIterable, Codable, Identifiable, Sendable {
    case economy = "Economy"
    case premiumEconomy = "Premium Economy"
    case business = "Business"
    case first = "First"

    var id: String { rawValue }
}

nonisolated struct TravelFlightSearchQuery: Codable, Equatable, Sendable {
    var originIATA: String = "YYZ"
    var destinationIATA: String = "MCT"
    var departDate: Date = Calendar.current.date(byAdding: .day, value: 30, to: Date()) ?? Date()
    var returnDate: Date = Calendar.current.date(byAdding: .day, value: 44, to: Date()) ?? Date()
    var isRoundTrip: Bool = true
    var passengers: Int = 1
    var cabin: TravelCabinClass = .economy
    var cashPrice: Double = 1150
    var pointsRequired: Int = 65000
    var taxesAndFees: Double = 140
}

nonisolated struct TravelFlightInsight: Equatable, Sendable {
    var centsPerPoint: Double
    var usePointsRecommended: Bool
    var headlineVerdict: String
    var bestBookingWindow: String
    var tips: [String]
}

nonisolated enum TravelFlightAIService {
    static func sanitizedIATA(_ raw: String, fallback: String) -> String {
        let letters = raw.uppercased().filter { $0.isLetter }
        if letters.count >= 3 { return String(letters.prefix(3)) }
        return letters.isEmpty ? fallback : letters
    }

    static func centsPerPoint(cashPrice: Double, taxesAndFees: Double, pointsRequired: Int) -> Double {
        guard cashPrice > 0, pointsRequired > 0 else { return 0 }
        let netCash = max(0, cashPrice - max(0, taxesAndFees))
        return (netCash / Double(pointsRequired)) * 100.0
    }

    static func dailySavingsPace(remaining: Double, until date: Date?, now: Date = Date()) -> Double {
        guard remaining > 0 else { return 0 }
        guard let date else { return remaining / 30.0 }
        let days = max(1.0, ceil(date.timeIntervalSince(now) / 86_400.0))
        return remaining / days
    }

    static func analyze(_ query: TravelFlightSearchQuery, now: Date = Date()) -> TravelFlightInsight {
        let origin = sanitizedIATA(query.originIATA, fallback: "YYZ")
        let dest = sanitizedIATA(query.destinationIATA, fallback: "DXB")
        let cpp = centsPerPoint(cashPrice: query.cashPrice, taxesAndFees: query.taxesAndFees, pointsRequired: query.pointsRequired)
        let threshold: Double = (query.cabin == .business || query.cabin == .first) ? 2.0 : 1.5
        let usePoints = query.pointsRequired > 0 && cpp >= threshold

        let verdict: String
        if query.pointsRequired <= 0 {
            verdict = String(format: "Cash fare track: $%.0f for %@ → %@", query.cashPrice, origin, dest)
        } else if cpp >= 2.2 {
            verdict = String(format: "High Points Value (%.2f¢/pt) — Book with points!", cpp)
        } else if cpp >= threshold {
            verdict = String(format: "Solid Points Value (%.2f¢/pt) — Points edge out cash", cpp)
        } else {
            verdict = String(format: "Pay Cash (only %.2f¢/pt) — Save your points for 1.8¢+", cpp)
        }

        let daysUntil = max(0, Int(ceil(query.departDate.timeIntervalSince(now) / 86_400.0)))
        let windowNote: String
        if daysUntil < 21 {
            windowNote = "Departure is inside 3 weeks — set fare alerts & compare alternate airports."
        } else if daysUntil <= 90 {
            windowNote = "Sweet-spot booking window (\(daysUntil) days out): check Tue/Wed departures for lowest fares."
        } else {
            windowNote = "Early planning (\(daysUntil) days out): target 45–75 days before international departure."
        }

        var tips: [String] = [
            "Compare open-jaw or nearby hubs near \(origin) & \(dest) — positioning often cuts cabin fares 15–30%.",
            usePoints
                ? "Verify transfer bonuses (+15–30% Aeroplan/Avios/Amex MR) before locking your redemption."
                : "Pay with your highest travel-multiplier card to earn 2x–5x points plus complimentary trip interruption insurance."
        ]
        if query.cabin == .business || query.cabin == .first {
            tips.append("Check partner award sweet spots 14 days out or 330 days out for saver business inventory.")
        } else {
            tips.append("Clear fare comparison: check airline direct vs OTA after luggage & seat fees.")
        }

        return TravelFlightInsight(
            centsPerPoint: cpp,
            usePointsRecommended: usePoints,
            headlineVerdict: verdict,
            bestBookingWindow: windowNote,
            tips: tips
        )
    }

    static func isoDateString(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }

    static func compactDateString(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyMMdd"
        return fmt.string(from: date)
    }

    static func googleFlightsURL(for query: TravelFlightSearchQuery) -> URL? {
        let origin = sanitizedIATA(query.originIATA, fallback: "YYZ")
        let dest = sanitizedIATA(query.destinationIATA, fallback: "MCT")
        let dep = isoDateString(query.departDate)
        let q: String
        if query.isRoundTrip {
            let ret = isoDateString(query.returnDate)
            q = "Flights from \(origin) to \(dest) on \(dep) through \(ret) \(query.cabin.rawValue)"
        } else {
            q = "One way flight from \(origin) to \(dest) on \(dep) \(query.cabin.rawValue)"
        }
        var comps = URLComponents(string: "https://www.google.com/travel/flights")
        comps?.queryItems = [URLQueryItem(name: "q", value: q)]
        return comps?.url
    }

    static func skyscannerURL(for query: TravelFlightSearchQuery) -> URL? {
        let origin = sanitizedIATA(query.originIATA, fallback: "YYZ").lowercased()
        let dest = sanitizedIATA(query.destinationIATA, fallback: "MCT").lowercased()
        let dep = compactDateString(query.departDate)
        if query.isRoundTrip {
            let ret = compactDateString(query.returnDate)
            return URL(string: "https://www.skyscanner.ca/transport/flights/\(origin)/\(dest)/\(dep)/\(ret)/")
        }
        return URL(string: "https://www.skyscanner.ca/transport/flights/\(origin)/\(dest)/\(dep)/")
    }

    static func kayakURL(for query: TravelFlightSearchQuery) -> URL? {
        let origin = sanitizedIATA(query.originIATA, fallback: "YYZ")
        let dest = sanitizedIATA(query.destinationIATA, fallback: "MCT")
        let dep = isoDateString(query.departDate)
        if query.isRoundTrip {
            let ret = isoDateString(query.returnDate)
            return URL(string: "https://www.ca.kayak.com/flights/\(origin)-\(dest)/\(dep)/\(ret)?sort=price_a")
        }
        return URL(string: "https://www.ca.kayak.com/flights/\(origin)-\(dest)/\(dep)?sort=price_a")
    }

    static var hopperURL: URL {
        URL(string: "https://www.hopper.com/flights")!
    }

    static func flightAwareURL(airlineCode: String, flightNumber: String) -> URL? {
        let code = airlineCode.uppercased().filter { $0.isLetter }
        let num = flightNumber.filter(\.isNumber)
        guard !code.isEmpty, !num.isEmpty else { return nil }
        return URL(string: "https://www.flightaware.com/live/flight/\(code)\(num)")
    }

    static func googleFlightStatusURL(airlineCode: String, flightNumber: String) -> URL? {
        let code = airlineCode.uppercased().filter { $0.isLetter || $0.isNumber }
        let num = flightNumber.filter(\.isNumber)
        let combined = "\(code) \(num)".trimmingCharacters(in: .whitespaces)
        guard !combined.isEmpty else { return nil }
        var comps = URLComponents(string: "https://www.google.com/search")
        comps?.queryItems = [URLQueryItem(name: "q", value: "\(combined) flight status")]
        return comps?.url
    }
}

nonisolated struct TrackedFlight: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var airlineCode: String = "QR"
    var flightNumber: String = "764"
    var departureIATA: String = "YUL"
    var arrivalIATA: String = "DOH"
    var departureTime: Date = Calendar.current.date(byAdding: .day, value: 12, to: Date()) ?? Date()
    var arrivalTime: Date = Calendar.current.date(byAdding: .day, value: 13, to: Date()) ?? Date()
    var terminal: String = ""
    var gate: String = ""
    var seat: String = ""
    var confirmationCode: String = ""
    var passengerName: String = ""
    var savedVaultItemId: UUID? = nil

    var displayCode: String {
        let c = airlineCode.uppercased().trimmingCharacters(in: .whitespaces)
        let n = flightNumber.trimmingCharacters(in: .whitespaces)
        return "\(c) \(n)".trimmingCharacters(in: .whitespaces)
    }

    var routeText: String {
        "\(departureIATA.uppercased()) → \(arrivalIATA.uppercased())"
    }

    func countdownText(from now: Date = Date()) -> String {
        let diff = departureTime.timeIntervalSince(now)
        if diff <= -6 * 3_600 { return "Completed" }
        if diff <= 0 {
            return arrivalTime > now ? "In Flight" : "Arrived"
        }
        let hours = Int(diff / 3_600)
        if hours < 1 {
            let mins = max(1, Int(diff / 60))
            return "Departs in \(mins)m"
        }
        if hours < 48 {
            return "In \(hours)h"
        }
        let days = hours / 24
        let remH = hours % 24
        return "In \(days)d \(remH)h"
    }
}

#if os(iOS) && canImport(PassKit)
private struct PKPassAddControllerSheet: UIViewControllerRepresentable {
    let pass: PKPass

    func makeUIViewController(context: Context) -> UIViewController {
        PKAddPassesViewController(pass: pass) ?? UIViewController()
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
#endif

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
    @AppStorage("h2_travel_flight_query_v1") private var queryData: Data = Data()
    @AppStorage("h2_travel_tracked_flights_v1") private var trackedFlightsData: Data = Data()

    @State private var trip = TravelTripConfig()
    @State private var flightQuery = TravelFlightSearchQuery()
    @State private var trackedFlights: [TrackedFlight] = []
    @State private var foreignInput = "25.00"
    @State private var merchantTitle = "Travel Expense"
    @State private var isRefreshingFX = false
    @State private var loggedBanner: String? = nil
    @State private var vaultStatusBanner: String? = nil

    // Sheets
    @State private var showingNewGoalSheet = false
    @State private var newGoalName = "Muscat & Dubai Trip"
    @State private var newGoalTarget = "2500"
    @State private var newGoalDeadline = Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()
    @State private var showingAddFlight = false
    @State private var showingAICoach = false
    @State private var showingPKPassImporter = false
    @State private var pkPassError: String? = nil
    #if os(iOS) && canImport(PassKit)
    @State private var loadedPKPass: PKPass? = nil
    @State private var showingPKPassSheet = false
    #endif

    // Add flight draft state
    @State private var draftAirline = "QR"
    @State private var draftFlightNum = "764"
    @State private var draftFrom = "YYZ"
    @State private var draftTo = "MCT"
    @State private var draftDep = Calendar.current.date(byAdding: .day, value: 21, to: Date()) ?? Date()
    @State private var draftArr = Calendar.current.date(byAdding: .day, value: 22, to: Date()) ?? Date()
    @State private var draftTerminal = ""
    @State private var draftGate = ""
    @State private var draftSeat = ""
    @State private var draftPNR = ""
    @State private var draftPassenger = ""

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

    private var travelGoals: [SavingsGoal] {
        let keywords = ["travel", "trip", "flight", "vacation", "holiday", "umrah", "hajj", "muscat", "dubai", "hotel", "ticket"]
        let matched = store.savingsGoals.filter { goal in
            goal.iconName.contains("airplane") ||
            keywords.contains { goal.name.localizedCaseInsensitiveContains($0) || (goal.notes ?? "").localizedCaseInsensitiveContains($0) }
        }
        return matched.isEmpty ? store.savingsGoals : matched
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        tripHeaderCard
                        travelSavingsGoalsCard
                        aiFlightFinderCard
                        flightTrackerCard
                        clocksCard
                        fxConverterCard
                        tipTaxCard
                    }
                    .h2ReadableWidth()
                    .padding()
                }
            }
            .navigationTitle(store.l("Travel Mode Pro"))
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
                if let decodedQuery = try? JSONDecoder().decode(TravelFlightSearchQuery.self, from: queryData) {
                    flightQuery = decodedQuery
                }
                if let decodedFlights = try? JSONDecoder().decode([TrackedFlight].self, from: trackedFlightsData) {
                    trackedFlights = decodedFlights
                }
            }
            .onChange(of: trip) { _, newVal in
                if let data = try? JSONEncoder().encode(newVal) { configData = data }
            }
            .onChange(of: flightQuery) { _, newVal in
                if let data = try? JSONEncoder().encode(newVal) { queryData = data }
            }
            .onChange(of: trackedFlights) { _, newVal in
                if let data = try? JSONEncoder().encode(newVal) { trackedFlightsData = data }
            }
            .sheet(isPresented: $showingNewGoalSheet) { newTravelGoalSheet }
            .sheet(isPresented: $showingAddFlight) { addFlightSheet }
            .sheet(isPresented: $showingAICoach) { AICoachView().environmentObject(store) }
            #if os(iOS) && canImport(PassKit)
            .fileImporter(
                isPresented: $showingPKPassImporter,
                allowedContentTypes: [UTType(filenameExtension: "pkpass") ?? .data],
                allowsMultipleSelection: false
            ) { result in
                handlePKPassImport(result)
            }
            .sheet(isPresented: $showingPKPassSheet) {
                if let loadedPKPass {
                    PKPassAddControllerSheet(pass: loadedPKPass)
                }
            }
            #endif
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    // MARK: Travel Savings Goals Card

    private var travelSavingsGoalsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.l("Travel Savings Goals"), systemImage: "airplane.circle.fill")
                    .h2Heading()
                Spacer()
                Button {
                    H2Haptic.tap()
                    newGoalName = trip.tripName.isEmpty ? store.l("Next Trip") : trip.tripName
                    newGoalTarget = String(Int(max(200, trip.tripBudgetHomeCurrency)))
                    newGoalDeadline = trip.startDate > Date() ? trip.startDate : (Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date())
                    showingNewGoalSheet = true
                } label: {
                    Label(store.l("New Goal"), systemImage: "plus.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)
            }

            if travelGoals.isEmpty {
                Text(store.l("Save toward flights, hotels, or spending money and track your daily savings pace."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(travelGoals) { goal in
                    let remaining = max(0, goal.targetAmount - goal.currentAmount)
                    let progress = goal.targetAmount > 0 ? min(1.0, max(0, goal.currentAmount / goal.targetAmount)) : 0
                    let dailyPace = TravelFlightAIService.dailySavingsPace(remaining: remaining, until: goal.deadline)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: goal.iconName)
                                .foregroundStyle(Color(hex: goal.colorHex) ?? store.activeAccent.inkHighlight)
                            Text(goal.name)
                                .font(.subheadline.bold())
                            Spacer()
                            Text("\(store.money(goal.currentAmount)) / \(store.money(goal.targetAmount))")
                                .font(.caption.bold().monospacedDigit())
                        }
                        ProgressView(value: progress)
                            .tint(Color(hex: goal.colorHex) ?? store.activeAccent.primary)
                        HStack {
                            if remaining > 0 {
                                Text("\(store.l("Pace")): \(store.money(dailyPace))/day")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            } else {
                                Label(store.l("Funded!"), systemImage: "checkmark.seal.fill")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.green)
                            }
                            Spacer()
                            Button("+ \(store.money(50))") {
                                H2Haptic.success()
                                store.contributeToGoal(id: goal.id, amount: 50)
                            }
                            .font(.caption2.bold())
                            .buttonStyle(.bordered)
                            .tint(store.activeAccent.primary)
                        }
                    }
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    // MARK: AI Cheapest Ticket & Points Finder

    private var aiFlightFinderCard: some View {
        let insight = TravelFlightAIService.analyze(flightQuery)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.l("AI Ticket Finder"), systemImage: "sparkles")
                    .h2Heading()
                Spacer()
                Picker(store.l("Cabin"), selection: $flightQuery.cabin) {
                    ForEach(TravelCabinClass.allCases) { cabin in
                        Text(store.l(cabin.rawValue)).tag(cabin)
                    }
                }
                .labelsHidden()
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.l("FROM")).font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                    TextField("YYZ", text: $flightQuery.originIATA)
                        .textInputAutocapitalization(.characters)
                        .font(.headline.monospaced().bold())
                        .padding(8)
                        .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 10))
                }
                Image(systemName: flightQuery.isRoundTrip ? "arrow.left.arrow.right" : "arrow.right")
                    .foregroundStyle(store.activeAccent.inkHighlight)
                    .padding(.top, 14)
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.l("TO")).font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                    TextField("MCT", text: $flightQuery.destinationIATA)
                        .textInputAutocapitalization(.characters)
                        .font(.headline.monospaced().bold())
                        .padding(8)
                        .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 10))
                }
                Toggle(store.l("RT"), isOn: $flightQuery.isRoundTrip)
                    .toggleStyle(.button)
                    .font(.caption.bold())
                    .padding(.top, 14)
            }

            HStack(spacing: 10) {
                DatePicker(store.l("Depart"), selection: $flightQuery.departDate, displayedComponents: .date)
                    .labelsHidden()
                if flightQuery.isRoundTrip {
                    Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
                    DatePicker(store.l("Return"), selection: $flightQuery.returnDate, in: flightQuery.departDate..., displayedComponents: .date)
                        .labelsHidden()
                }
                Spacer()
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.l("Cash Fare")).font(.caption2).foregroundStyle(.secondary)
                    TextField("1150", value: $flightQuery.cashPrice, format: .number)
                        .h2DecimalKeyboard()
                        .font(.subheadline.bold().monospacedDigit())
                        .padding(8)
                        .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 10))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.l("Points Quote")).font(.caption2).foregroundStyle(.secondary)
                    TextField("65000", value: $flightQuery.pointsRequired, format: .number)
                        .h2DecimalKeyboard()
                        .font(.subheadline.bold().monospacedDigit())
                        .padding(8)
                        .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 10))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.l("Taxes/Fees")).font(.caption2).foregroundStyle(.secondary)
                    TextField("140", value: $flightQuery.taxesAndFees, format: .number)
                        .h2DecimalKeyboard()
                        .font(.subheadline.bold().monospacedDigit())
                        .padding(8)
                        .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 10))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Label(insight.headlineVerdict, systemImage: insight.usePointsRecommended ? "star.circle.fill" : "banknote.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(insight.usePointsRecommended ? .yellow : .green)
                Text(insight.bestBookingWindow)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(insight.tips, id: \.self) { tip in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "lightbulb.fill")
                            .font(.caption2)
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .padding(.top, 2)
                        Text(tip).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let url = TravelFlightAIService.googleFlightsURL(for: flightQuery) {
                        Link(destination: url) {
                            Label("Google Flights", systemImage: "magnifyingglass")
                                .font(.caption.bold())
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)
                    }
                    if let url = TravelFlightAIService.skyscannerURL(for: flightQuery) {
                        Link(destination: url) {
                            Label("Skyscanner", systemImage: "airplane")
                                .font(.caption.bold())
                        }
                        .buttonStyle(.bordered)
                    }
                    if let url = TravelFlightAIService.kayakURL(for: flightQuery) {
                        Link(destination: url) {
                            Label("Kayak", systemImage: "arrow.up.right")
                                .font(.caption.bold())
                        }
                        .buttonStyle(.bordered)
                    }
                    Link(destination: TravelFlightAIService.hopperURL) {
                        Label("Hopper", systemImage: "bell.badge")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.bordered)
                    Button {
                        H2Haptic.tap()
                        let prompt = "Help me find the cheapest \(flightQuery.cabin.rawValue) flight from \(flightQuery.originIATA.uppercased()) to \(flightQuery.destinationIATA.uppercased()) around \(TravelFlightAIService.isoDateString(flightQuery.departDate)). Cash quote $\(Int(flightQuery.cashPrice)), points quote \(flightQuery.pointsRequired) pts + $\(Int(flightQuery.taxesAndFees)). What strategy gets me the lowest net cost?"
                        #if os(iOS)
                        UIPasteboard.general.string = prompt
                        #endif
                        showingAICoach = true
                    } label: {
                        Label(store.l("Ask AI Coach"), systemImage: "bubble.left.and.sparkles.fill")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    // MARK: Live Flight Tracker & 1-Tap Boarding Pass Save

    private var flightTrackerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.l("Flight Tracker & Boarding"), systemImage: "ticket.fill")
                    .h2Heading()
                Spacer()
                #if os(iOS) && canImport(PassKit)
                if PKAddPassesViewController.canAddPasses() {
                    Button {
                        H2Haptic.tap()
                        showingPKPassImporter = true
                    } label: {
                        Label(store.l(".pkpass"), systemImage: "wallet.pass.fill")
                            .font(.caption.bold())
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(H2Theme.obsidianElevated, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                #endif
                Button {
                    H2Haptic.tap()
                    showingAddFlight = true
                } label: {
                    Label(store.l("Add Flight"), systemImage: "plus.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)
            }

            if let vaultStatusBanner {
                Text(vaultStatusBanner)
                    .font(.caption.bold())
                    .foregroundStyle(.green)
            }
            if let pkPassError {
                Text(pkPassError)
                    .font(.caption.bold())
                    .foregroundStyle(.orange)
            }

            if trackedFlights.isEmpty {
                Text(store.l("Track your flight countdown, terminal, gate, seat, PNR, live FlightAware status & save boarding passes to your Wallet in 1 tap."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(trackedFlights) { flight in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(flight.displayCode)
                                .font(.headline.monospaced().bold())
                            Text(flight.routeText)
                                .font(.subheadline.bold())
                                .foregroundStyle(store.activeAccent.inkHighlight)
                            Spacer()
                            Text(flight.countdownText())
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(store.activeAccent.primary.opacity(0.24), in: Capsule())
                        }

                        Text(flight.departureTime.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        let details = [
                            flight.terminal.isEmpty ? nil : "T\(flight.terminal)",
                            flight.gate.isEmpty ? nil : "Gate \(flight.gate)",
                            flight.seat.isEmpty ? nil : "Seat \(flight.seat)",
                            flight.confirmationCode.isEmpty ? nil : "PNR \(flight.confirmationCode)"
                        ].compactMap { $0 }.joined(separator: " • ")
                        if !details.isEmpty {
                            Text(details)
                                .font(.caption.bold())
                        }

                        HStack(spacing: 8) {
                            Button {
                                Task { await saveBoardingPassToVault(flight) }
                            } label: {
                                Label(
                                    flight.savedVaultItemId == nil ? store.l("Save Boarding Pass") : store.l("Saved in Wallet"),
                                    systemImage: flight.savedVaultItemId == nil ? "arrow.down.doc.fill" : "checkmark.circle.fill"
                                )
                                .font(.caption.bold())
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(flight.savedVaultItemId == nil ? store.activeAccent.primary : .green)

                            if let statusURL = TravelFlightAIService.flightAwareURL(airlineCode: flight.airlineCode, flightNumber: flight.flightNumber) {
                                Link(destination: statusURL) {
                                    Label(store.l("Live Status"), systemImage: "dot.radiowaves.left.and.right")
                                        .font(.caption.bold())
                                }
                                .buttonStyle(.bordered)
                            }

                            Spacer()

                            Button(role: .destructive) {
                                trackedFlights.removeAll { $0.id == flight.id }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                            }
                        }
                    }
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding()
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var newTravelGoalSheet: some View {
        NavigationStack {
            Form {
                Section(store.l("New Travel Goal")) {
                    TextField(store.l("Trip or Goal Name"), text: $newGoalName)
                    AmountRow(store.l("Target Budget"), text: $newGoalTarget)
                    DatePicker(store.l("Departure Date"), selection: $newGoalDeadline, in: Date()..., displayedComponents: .date)
                }
            }
            .navigationTitle(store.l("Travel Savings Goal"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { showingNewGoalSheet = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Save")) {
                        let target = max(50, HalalMath.amount(newGoalTarget) ?? 1500)
                        let clean = newGoalName.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.addSavingsGoal(SavingsGoal(
                            name: clean.isEmpty ? store.l("Travel Goal") : clean,
                            targetAmount: target,
                            currentAmount: 0,
                            iconName: "airplane.departure",
                            colorHex: "0EA5E9",
                            deadline: newGoalDeadline,
                            notes: "Travel Mode Pro goal"
                        ))
                        H2Haptic.success()
                        showingNewGoalSheet = false
                    }
                }
            }
        }
    }

    private var addFlightSheet: some View {
        NavigationStack {
            Form {
                Section(store.l("Flight Details")) {
                    HStack {
                        TextField("Airline (QR, AC)", text: $draftAirline)
                            .textInputAutocapitalization(.characters)
                        TextField("Flight # (764)", text: $draftFlightNum)
                            .h2DecimalKeyboard()
                    }
                    HStack {
                        TextField("From IATA", text: $draftFrom)
                            .textInputAutocapitalization(.characters)
                        TextField("To IATA", text: $draftTo)
                            .textInputAutocapitalization(.characters)
                    }
                    DatePicker(store.l("Departure"), selection: $draftDep)
                    DatePicker(store.l("Arrival"), selection: $draftArr, in: draftDep...)
                }
                Section(store.l("Boarding Pass Info (Optional)")) {
                    TextField(store.l("Passenger Name"), text: $draftPassenger)
                    TextField(store.l("Confirmation / PNR"), text: $draftPNR)
                        .textInputAutocapitalization(.characters)
                    HStack {
                        TextField(store.l("Terminal"), text: $draftTerminal)
                        TextField(store.l("Gate"), text: $draftGate)
                        TextField(store.l("Seat"), text: $draftSeat)
                    }
                }
            }
            .navigationTitle(store.l("Add Tracked Flight"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { showingAddFlight = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Add")) {
                        let flight = TrackedFlight(
                            airlineCode: draftAirline.uppercased().trimmingCharacters(in: .whitespaces),
                            flightNumber: draftFlightNum.trimmingCharacters(in: .whitespaces),
                            departureIATA: TravelFlightAIService.sanitizedIATA(draftFrom, fallback: "YYZ"),
                            arrivalIATA: TravelFlightAIService.sanitizedIATA(draftTo, fallback: "MCT"),
                            departureTime: draftDep,
                            arrivalTime: draftArr,
                            terminal: draftTerminal.trimmingCharacters(in: .whitespaces),
                            gate: draftGate.trimmingCharacters(in: .whitespaces),
                            seat: draftSeat.trimmingCharacters(in: .whitespaces),
                            confirmationCode: draftPNR.uppercased().trimmingCharacters(in: .whitespaces),
                            passengerName: draftPassenger.trimmingCharacters(in: .whitespaces)
                        )
                        trackedFlights.append(flight)
                        H2Haptic.success()
                        showingAddFlight = false
                    }
                    .disabled(draftAirline.trimmingCharacters(in: .whitespaces).isEmpty || draftFlightNum.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func saveBoardingPassToVault(_ flight: TrackedFlight) async {
        let vault = SecureVaultStore.shared
        if !vault.isUnlocked {
            _ = await vault.unlock()
        }
        guard vault.isUnlocked else {
            vaultStatusBanner = store.l("Unlock Passes Vault to save boarding pass.")
            return
        }
        var pass = VaultItem(kind: .ticket, title: "\(flight.displayCode) Boarding Pass (\(flight.routeText))")
        if let existingID = flight.savedVaultItemId,
           let existing = vault.items.first(where: { $0.id == existingID }) {
            pass = existing
        }
        pass.kind = .ticket
        pass.title = "\(flight.displayCode) (\(flight.routeText))"
        pass.issuer = flight.airlineCode.uppercased()
        pass.holderName = flight.passengerName
        pass.number = flight.confirmationCode.isEmpty ? flight.displayCode : flight.confirmationCode
        pass.secondaryValue = [
            flight.gate.isEmpty ? nil : "Gate \(flight.gate)",
            flight.seat.isEmpty ? nil : "Seat \(flight.seat)"
        ].compactMap { $0 }.joined(separator: " • ")
        pass.issueDate = flight.departureTime
        pass.expiryDate = flight.arrivalTime
        pass.customEmoji = "✈️"
        pass.colorHex = "0EA5E9"
        pass.secondaryColorHex = "1E3A8A"
        pass.tierBadge = flight.seat.isEmpty ? "BOARDING" : "SEAT \(flight.seat.uppercased())"
        pass.notes = "Departs \(flight.departureTime.formatted(date: .abbreviated, time: .shortened)) | Terminal \(flight.terminal.isEmpty ? "TBD" : flight.terminal)"
        pass.barcodeValue = "\(flight.confirmationCode.isEmpty ? flight.displayCode : flight.confirmationCode)-\(flight.departureIATA)\(flight.arrivalIATA)"
        pass.barcodeFormat = .qr

        do {
            try vault.upsert(pass)
            if let idx = trackedFlights.firstIndex(where: { $0.id == flight.id }) {
                trackedFlights[idx].savedVaultItemId = pass.id
            }
            H2Haptic.success()
            vaultStatusBanner = store.l("Saved \(flight.displayCode) boarding pass to Wallet -> Passes.")
        } catch {
            vaultStatusBanner = error.localizedDescription
        }
    }

    #if os(iOS) && canImport(PassKit)
    private func handlePKPassImport(_ result: Result<[URL], Error>) {
        pkPassError = nil
        guard case .success(let urls) = result, let url = urls.first else { return }
        let secured = url.startAccessingSecurityScopedResource()
        defer { if secured { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let pass = try PKPass(data: data)
            loadedPKPass = pass
            showingPKPassSheet = true
        } catch {
            pkPassError = store.l("Could not open .pkpass: ") + error.localizedDescription
        }
    }
    #endif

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
