import SwiftUI
import Charts

// MARK: - 1. What-If Debt Avalanche vs. Snowball Payoff Simulator

enum PayoffStrategy: String, CaseIterable, Identifiable, Sendable {
    case avalanche = "Avalanche (Lowest Interest Cost)"
    case snowball = "Snowball (Fastest Quick Wins)"

    var id: String { rawValue }
    var shortTitle: String {
        switch self {
        case .avalanche: return "Avalanche"
        case .snowball: return "Snowball"
        }
    }
}

struct DebtPayoffAccount: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    var balance: Double
    var aprPercent: Double
    var minimumPayment: Double
}

struct SimulatorDebtPayoffPoint: Identifiable, Hashable, Sendable {
    var id: String { "\(strategy.shortTitle)_\(monthOffset)" }
    let strategy: PayoffStrategy
    let monthOffset: Int
    let date: Date
    let remainingTotalDebt: Double
}

struct PayoffScheduleResult: Hashable, Sendable {
    let strategy: PayoffStrategy
    let monthsToPayoff: Int
    let payoffDate: Date
    let totalInterestPaid: Double
    let totalPaid: Double
    let points: [SimulatorDebtPayoffPoint]
}

struct PayoffComparisonResult: Hashable, Sendable {
    let avalanche: PayoffScheduleResult
    let snowball: PayoffScheduleResult
    let interestSavedByAvalanche: Double
    let monthsSavedByExtra: Int
    let baselineMonths: Int

    var recommendedStrategy: PayoffStrategy {
        avalanche.totalInterestPaid <= snowball.totalInterestPaid ? .avalanche : .snowball
    }
}

enum PayoffSimulatorEngine {
    static func accounts(from debts: [DebtItem], cards: [WalletCard]) -> [DebtPayoffAccount] {
        var list: [DebtPayoffAccount] = debts
            .filter { $0.totalBalance > 0.01 }
            .map {
                DebtPayoffAccount(
                    id: $0.id,
                    name: $0.name,
                    balance: $0.totalBalance,
                    aprPercent: max(0, $0.interestRateAPR),
                    minimumPayment: max($0.monthlyPayment, max(25, $0.totalBalance * 0.02))
                )
            }

        for card in cards where card.isCredit && card.currentBalance > 0.01 {
            let minPay = max(25, card.currentBalance * 0.03)
            list.append(
                DebtPayoffAccount(
                    id: card.id,
                    name: card.nickname,
                    balance: card.currentBalance,
                    aprPercent: max(0, card.apr),
                    minimumPayment: minPay
                )
            )
        }
        return list
    }

    static func simulate(
        accounts: [DebtPayoffAccount],
        extraMonthlyPayment: Double,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> PayoffComparisonResult {
        let baseAv = runSchedule(accounts: accounts, strategy: .avalanche, extraMonthly: 0, referenceDate: referenceDate, calendar: calendar)
        let extraAv = runSchedule(accounts: accounts, strategy: .avalanche, extraMonthly: max(0, extraMonthlyPayment), referenceDate: referenceDate, calendar: calendar)
        let extraSnow = runSchedule(accounts: accounts, strategy: .snowball, extraMonthly: max(0, extraMonthlyPayment), referenceDate: referenceDate, calendar: calendar)

        let interestSaved = max(0, extraSnow.totalInterestPaid - extraAv.totalInterestPaid)
        let monthsSaved = max(0, baseAv.monthsToPayoff - extraAv.monthsToPayoff)

        return PayoffComparisonResult(
            avalanche: extraAv,
            snowball: extraSnow,
            interestSavedByAvalanche: interestSaved,
            monthsSavedByExtra: monthsSaved,
            baselineMonths: baseAv.monthsToPayoff
        )
    }

    private static func runSchedule(
        accounts: [DebtPayoffAccount],
        strategy: PayoffStrategy,
        extraMonthly: Double,
        referenceDate: Date,
        calendar: Calendar
    ) -> PayoffScheduleResult {
        var balances = accounts.filter { $0.balance > 0.01 }
        let startTotal = balances.reduce(0.0) { $0 + $1.balance }
        var points: [SimulatorDebtPayoffPoint] = [
            SimulatorDebtPayoffPoint(strategy: strategy, monthOffset: 0, date: referenceDate, remainingTotalDebt: startTotal)
        ]

        guard startTotal > 0.01 else {
            return PayoffScheduleResult(
                strategy: strategy,
                monthsToPayoff: 0,
                payoffDate: referenceDate,
                totalInterestPaid: 0,
                totalPaid: 0,
                points: points
            )
        }

        var month = 0
        var totalInterest = 0.0
        var totalPaid = 0.0
        let maxMonths = 240

        while balances.contains(where: { $0.balance > 0.01 }) && month < maxMonths {
            month += 1
            // 1. Accrue monthly interest
            for idx in balances.indices where balances[idx].balance > 0.01 {
                let monthlyRate = balances[idx].aprPercent / 100.0 / 12.0
                let interest = balances[idx].balance * monthlyRate
                balances[idx].balance += interest
                totalInterest += interest
            }

            // 2. Pay minimums first
            var rolloverBudget = max(0, extraMonthly)
            for idx in balances.indices where balances[idx].balance > 0.01 {
                let payment = min(balances[idx].balance, balances[idx].minimumPayment)
                balances[idx].balance -= payment
                totalPaid += payment
                if balances[idx].balance <= 0.01 {
                    rolloverBudget += max(0, balances[idx].minimumPayment - payment)
                    balances[idx].balance = 0
                }
            }

            // 3. Apply snowball/avalanche extra budget to priority target
            var remainingExtra = rolloverBudget
            while remainingExtra > 0.01 {
                let activeIndices = balances.indices.filter { balances[$0].balance > 0.01 }
                guard !activeIndices.isEmpty else { break }

                let targetIdx: Int
                switch strategy {
                case .avalanche:
                    targetIdx = activeIndices.max { lhs, rhs in
                        if abs(balances[lhs].aprPercent - balances[rhs].aprPercent) > 0.001 {
                            return balances[lhs].aprPercent < balances[rhs].aprPercent
                        }
                        return balances[lhs].balance > balances[rhs].balance
                    }!
                case .snowball:
                    targetIdx = activeIndices.min { lhs, rhs in
                        if abs(balances[lhs].balance - balances[rhs].balance) > 0.01 {
                            return balances[lhs].balance < balances[rhs].balance
                        }
                        return balances[lhs].aprPercent > balances[rhs].aprPercent
                    }!
                }

                let pay = min(balances[targetIdx].balance, remainingExtra)
                balances[targetIdx].balance -= pay
                totalPaid += pay
                remainingExtra -= pay
                if balances[targetIdx].balance <= 0.01 {
                    balances[targetIdx].balance = 0
                }
            }

            let monthDate = calendar.date(byAdding: .month, value: month, to: referenceDate) ?? referenceDate
            let remainingTotal = balances.reduce(0.0) { $0 + $1.balance }
            points.append(
                SimulatorDebtPayoffPoint(
                    strategy: strategy,
                    monthOffset: month,
                    date: monthDate,
                    remainingTotalDebt: remainingTotal
                )
            )
        }

        let finalDate = calendar.date(byAdding: .month, value: month, to: referenceDate) ?? referenceDate
        return PayoffScheduleResult(
            strategy: strategy,
            monthsToPayoff: month,
            payoffDate: finalDate,
            totalInterestPaid: totalInterest,
            totalPaid: totalPaid,
            points: points
        )
    }
}

struct PayoffSimulatorCard: View {
    @EnvironmentObject var store: AppDataStore
    @State private var showingSimulator = false

    private var accounts: [DebtPayoffAccount] {
        PayoffSimulatorEngine.accounts(from: store.debts, cards: store.cards)
    }

    var body: some View {
        if !accounts.isEmpty {
            let total = accounts.reduce(0.0) { $0 + $1.balance }
            let preview = PayoffSimulatorEngine.simulate(accounts: accounts, extraMonthlyPayment: 100)
            Button {
                H2Haptic.cardPop()
                showingSimulator = true
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "bolt.shield.fill")
                            .foregroundStyle(.orange)
                        Text(store.l("Debt Payoff Simulator"))
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(H2Theme.primaryText)
                        Spacer()
                        Text(store.money(total))
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(.orange)
                        Image(systemName: "chevron.right")
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                    }

                    Text(
                        String(
                            format: store.l("+$100/mo extra clears debt in %ld mos (%ld mos faster) & saves %@ vs Snowball"),
                            preview.avalanche.monthsToPayoff,
                            preview.monthsSavedByExtra,
                            store.money(preview.interestSavedByAvalanche)
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                }
                .padding(14)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
            }
            .buttonStyle(.h2Press)
            .sheet(isPresented: $showingSimulator) {
                PayoffSimulatorSheet()
                    .h2Sheet(store)
            }
        }
    }
}

struct PayoffSimulatorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var extraMonthly: Double = 100
    @State private var strategy: PayoffStrategy = .avalanche
    @State private var appliedBanner: String? = nil

    private var accounts: [DebtPayoffAccount] {
        PayoffSimulatorEngine.accounts(from: store.debts, cards: store.cards)
    }

    private var comparison: PayoffComparisonResult {
        PayoffSimulatorEngine.simulate(accounts: accounts, extraMonthlyPayment: extraMonthly)
    }

    var body: some View {
        let comp = comparison
        let activeResult = strategy == .avalanche ? comp.avalanche : comp.snowball
        let chartPoints = comp.avalanche.points + comp.snowball.points

        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        Picker(store.l("Strategy"), selection: $strategy) {
                            Text(store.l("Avalanche")).tag(PayoffStrategy.avalanche)
                            Text(store.l("Snowball")).tag(PayoffStrategy.snowball)
                        }
                        .pickerStyle(.segmented)

                        HStack(spacing: 12) {
                            kpiTile(
                                title: store.l("Debt-Free Date"),
                                value: activeResult.payoffDate.formatted(.dateTime.month(.abbreviated).year()),
                                tint: .green
                            )
                            kpiTile(
                                title: store.l("Months Left"),
                                value: "\(activeResult.monthsToPayoff) mo",
                                tint: store.activeAccent.inkHighlight
                            )
                            kpiTile(
                                title: store.l("Interest Paid"),
                                value: store.money(activeResult.totalInterestPaid),
                                tint: .orange
                            )
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            Text(store.l("Avalanche vs. Snowball Curve"))
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)

                            Chart(chartPoints) { pt in
                                LineMark(
                                    x: .value("Month", pt.date),
                                    y: .value("Remaining", pt.remainingTotalDebt)
                                )
                                .foregroundStyle(by: .value("Strategy", pt.strategy.shortTitle))
                                .lineStyle(StrokeStyle(lineWidth: pt.strategy == strategy ? 3 : 1.5, dash: pt.strategy == strategy ? [] : [5, 4]))
                            }
                            .chartForegroundStyleScale([
                                "Avalanche": Color.cyan,
                                "Snowball": Color.orange
                            ])
                            .chartYAxis {
                                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { val in
                                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.4, dash: [3]))
                                    AxisValueLabel {
                                        if let num = val.as(Double.self) {
                                            Text(store.money(num))
                                                .font(.caption2)
                                        }
                                    }
                                }
                            }
                            .frame(height: 220)
                        }
                        .padding(14)
                        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label(store.l("Extra Monthly Payment"), systemImage: "slider.horizontal.3")
                                    .font(.subheadline.bold())
                                Spacer()
                                Text("+\(store.money(extraMonthly))/mo")
                                    .font(.subheadline.bold().monospacedDigit())
                                    .foregroundStyle(.green)
                            }
                            Slider(value: $extraMonthly, in: 0...1500, step: 25)
                                .tint(store.activeAccent.primary)

                            Text(
                                String(
                                    format: store.l("Shaves %ld months off your payoff timeline & saves %@ in interest."),
                                    comp.monthsSavedByExtra,
                                    store.money(comp.interestSavedByAvalanche)
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .padding(14)
                        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                        if extraMonthly > 0, let topDebt = prioritizedTargetName {
                            Button {
                                applyExtraPayment(toName: topDebt)
                            } label: {
                                Label("\(store.l("Record")) +\(store.money(extraMonthly)) \(store.l("Toward")) \(topDebt)", systemImage: "checkmark.seal.fill")
                                    .font(.headline.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.activeAccent.primary)
                        }

                        if let appliedBanner {
                            Label(appliedBanner, systemImage: "checkmark.circle.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Debt Payoff Simulator"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
    }

    private var prioritizedTargetName: String? {
        switch strategy {
        case .avalanche:
            return accounts.max { $0.aprPercent < $1.aprPercent }?.name
        case .snowball:
            return accounts.min { $0.balance < $1.balance }?.name
        }
    }

    private func applyExtraPayment(toName name: String) {
        H2Haptic.success()
        if let debt = store.debts.first(where: { $0.name == name && $0.totalBalance > 0 }) {
            store.recordDebtPayment(debtId: debt.id, amount: min(extraMonthly, debt.totalBalance), note: "\(strategy.shortTitle) extra payment", logTransaction: true)
            appliedBanner = "\(store.l("Applied extra payment to")) \(debt.name)"
        } else if let cat = store.categories.first {
            store.addTransaction(
                AppTransaction(
                    title: "\(name) Extra Debt Paydown",
                    amount: extraMonthly,
                    type: .expense,
                    categoryId: cat.id,
                    notes: "\(strategy.shortTitle) payoff accelerator",
                    paymentMethod: .eTransfer
                )
            )
            appliedBanner = "\(store.l("Logged payoff transfer for")) \(name)"
        }
    }

    private func kpiTile(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)
    }
}

// MARK: - 2. Smart Bill Hike & Utility Anomaly Detector

struct BillAnomalyAlert: Identifiable, Hashable, Sendable {
    var id: String { merchantKey }
    let merchantKey: String
    let displayName: String
    let previousAmount: Double
    let currentAmount: Double
    let percentIncrease: Double
    let annualizedExtraCost: Double
    let negotiationScript: String
}

enum BillAnomalyDetector {
    static func detect(
        transactions: [AppTransaction],
        bills: [MonthlyBill],
        thresholdPercent: Double = 10.0
    ) -> [BillAnomalyAlert] {
        let expenses = transactions.filter { $0.type == .expense && $0.amount > 0 }
        let grouped = Dictionary(grouping: expenses) { tx in
            tx.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }

        var alerts: [BillAnomalyAlert] = []
        for (key, list) in grouped where !key.isEmpty && list.count >= 2 {
            let sorted = list.sorted { $0.date > $1.date }
            let latest = sorted[0]
            let prev = sorted[1]
            guard prev.amount > 5 else { continue }
            let pct = ((latest.amount - prev.amount) / prev.amount) * 100.0
            if pct >= thresholdPercent {
                let extraPerYear = (latest.amount - prev.amount) * 12.0
                let script = """
                Hi \(latest.title) support — I've been a loyal customer, and I noticed my bill increased from $\(String(format: "%.2f", prev.amount)) to $\(String(format: "%.2f", latest.amount)) (+\(Int(pct.rounded()))%). Are there promotional loyalty credits or a lower-rate plan available so I can stay with you instead of switching providers?
                """
                alerts.append(
                    BillAnomalyAlert(
                        merchantKey: key,
                        displayName: latest.title,
                        previousAmount: prev.amount,
                        currentAmount: latest.amount,
                        percentIncrease: pct,
                        annualizedExtraCost: extraPerYear,
                        negotiationScript: script
                    )
                )
            }
        }

        // Also check recurring MonthlyBills flagged for hike patterns vs average recent transactions
        for bill in bills where bill.netAmount > 0 {
            let key = bill.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if alerts.contains(where: { $0.merchantKey == key }) { continue }
            let matches = expenses.filter { $0.title.localizedCaseInsensitiveContains(bill.name) }.sorted { $0.date > $1.date }
            if let prior = matches.dropFirst().first, prior.amount > 5 {
                let pct = ((bill.netAmount - prior.amount) / prior.amount) * 100.0
                if pct >= thresholdPercent {
                    let script = """
                    Hi \(bill.name) billing team — my scheduled monthly charge went from $\(String(format: "%.2f", prior.amount)) to $\(String(format: "%.2f", bill.netAmount)). Please review my account for retention discounts or fee waivers.
                    """
                    alerts.append(
                        BillAnomalyAlert(
                            merchantKey: key,
                            displayName: bill.name,
                            previousAmount: prior.amount,
                            currentAmount: bill.netAmount,
                            percentIncrease: pct,
                            annualizedExtraCost: (bill.netAmount - prior.amount) * 12.0,
                            negotiationScript: script
                        )
                    )
                }
            }
        }

        return alerts.sorted { $0.annualizedExtraCost > $1.annualizedExtraCost }
    }
}

struct BillAnomalyCard: View {
    @EnvironmentObject var store: AppDataStore
    @State private var selectedAlert: BillAnomalyAlert? = nil

    private var alerts: [BillAnomalyAlert] {
        BillAnomalyDetector.detect(transactions: store.transactions, bills: store.monthlyBills)
    }

    var body: some View {
        if !alerts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(store.l("Price Hike & Spike Radar"), systemImage: "exclamationmark.arrow.trianglehead.2.clockwise.rotate.90")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(.orange)
                    Spacer()
                    Text("\(alerts.count)")
                        .font(.caption2.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.2), in: Capsule())
                        .foregroundStyle(.orange)
                }

                ForEach(alerts.prefix(4)) { alert in
                    Button {
                        H2Haptic.cardPop()
                        selectedAlert = alert
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(alert.displayName)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(H2Theme.primaryText)
                                Text("\(store.money(alert.previousAmount)) → \(store.money(alert.currentAmount)) (+\(Int(alert.percentIncrease.rounded()))%)")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                            Spacer()
                            Text(store.l("Script"))
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.orange.opacity(0.18), in: Capsule())
                                .foregroundStyle(.orange)
                        }
                        .padding(10)
                        .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.h2Press)
                }
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
            .sheet(item: $selectedAlert) { alert in
                BillNegotiationScriptSheet(alert: alert)
                    .h2Sheet(store)
            }
        }
    }
}

struct BillNegotiationScriptSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    let alert: BillAnomalyAlert
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(alert.displayName)
                            .font(.title2.bold())
                        Text("\(store.l("Extra annual impact")): +\(store.money(alert.annualizedExtraCost))/yr")
                            .font(.subheadline.bold())
                            .foregroundStyle(.orange)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

                    Text(store.l("Negotiation Script (Ready to Copy)"))
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)

                    Text(alert.negotiationScript)
                        .font(.body)
                        .padding(14)
                        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

                    Button {
                        H2Haptic.success()
                        #if canImport(UIKit)
                        UIPasteboard.general.string = alert.negotiationScript
                        #elseif canImport(AppKit)
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(alert.negotiationScript, forType: .string)
                        #endif
                        copied = true
                    } label: {
                        Label(copied ? store.l("Copied to Clipboard") : store.l("Copy Script"), systemImage: copied ? "checkmark.circle.fill" : "doc.on.doc")
                            .font(.headline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(copied ? .green : store.activeAccent.primary)

                    Spacer()
                }
                .padding()
            }
            .navigationTitle(store.l("Lower This Bill"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
    }
}

// MARK: - 3. Zero-Based Paycheck Allocator

enum PaycheckAllocationTemplate: String, CaseIterable, Identifiable, Sendable {
    case fiftyThirtyTwenty = "50 / 30 / 20 Balanced"
    case halalZakatEmergency = "Halal Zakat (2.5%) + Emergency"
    case debtCrusher = "Debt Crusher (40% Paydown)"
    case essentialsFirst = "Essentials & Sinking Funds"

    var id: String { rawValue }
}

struct PaycheckAllocationBreakdown: Hashable, Sendable {
    let billsReserved: Double
    let charityOrZakat: Double
    let savingsGoalContribution: Double
    let debtExtraPaydown: Double
    let guiltFreeSpending: Double
}

enum PaycheckAllocatorEngine {
    static func allocate(
        paycheckAmount: Double,
        upcomingBillsTotal: Double,
        template: PaycheckAllocationTemplate
    ) -> PaycheckAllocationBreakdown {
        let pay = max(0, paycheckAmount)
        let bills = min(pay, max(0, upcomingBillsTotal))
        let remainder = max(0, pay - bills)

        switch template {
        case .fiftyThirtyTwenty:
            let save = (remainder * 0.25).roundedToCents
            return PaycheckAllocationBreakdown(
                billsReserved: bills,
                charityOrZakat: 0,
                savingsGoalContribution: save,
                debtExtraPaydown: 0,
                guiltFreeSpending: max(0, remainder - save)
            )
        case .halalZakatEmergency:
            let zakat = (pay * 0.025).roundedToCents
            let clampedZakat = min(remainder, zakat)
            let afterZakat = max(0, remainder - clampedZakat)
            let save = (afterZakat * 0.30).roundedToCents
            return PaycheckAllocationBreakdown(
                billsReserved: bills,
                charityOrZakat: clampedZakat,
                savingsGoalContribution: save,
                debtExtraPaydown: 0,
                guiltFreeSpending: max(0, afterZakat - save)
            )
        case .debtCrusher:
            let debt = (remainder * 0.45).roundedToCents
            let save = (remainder * 0.15).roundedToCents
            return PaycheckAllocationBreakdown(
                billsReserved: bills,
                charityOrZakat: 0,
                savingsGoalContribution: save,
                debtExtraPaydown: debt,
                guiltFreeSpending: max(0, remainder - debt - save)
            )
        case .essentialsFirst:
            let save = (remainder * 0.35).roundedToCents
            return PaycheckAllocationBreakdown(
                billsReserved: bills,
                charityOrZakat: 0,
                savingsGoalContribution: save,
                debtExtraPaydown: 0,
                guiltFreeSpending: max(0, remainder - save)
            )
        }
    }
}

struct PaycheckAllocatorCard: View {
    @EnvironmentObject var store: AppDataStore
    let paycheckAmount: Double
    let upcomingBillsTotal: Double
    @State private var template: PaycheckAllocationTemplate = .fiftyThirtyTwenty
    @State private var selectedGoalId: UUID? = nil
    @State private var executed = false

    private var breakdown: PaycheckAllocationBreakdown {
        PaycheckAllocatorEngine.allocate(
            paycheckAmount: paycheckAmount,
            upcomingBillsTotal: upcomingBillsTotal,
            template: template
        )
    }

    var body: some View {
        let b = breakdown
        VStack(alignment: .leading, spacing: 12) {
            Label(store.l("Zero-Based Paycheck Allocator"), systemImage: "chart.bar.doc.horizontal.fill")
                .font(.system(.headline, design: .rounded, weight: .bold))

            Picker(store.l("Allocation Preset"), selection: $template) {
                ForEach(PaycheckAllocationTemplate.allCases) { item in
                    Text(store.l(item.rawValue)).tag(item)
                }
            }
            .pickerStyle(.menu)

            VStack(spacing: 6) {
                row(store.l("Reserved for Bills"), amount: b.billsReserved, tint: .cyan)
                if b.charityOrZakat > 0 {
                    row(store.l("Zakat / Charity (2.5%)"), amount: b.charityOrZakat, tint: .purple)
                }
                if b.debtExtraPaydown > 0 {
                    row(store.l("Extra Debt Paydown"), amount: b.debtExtraPaydown, tint: .orange)
                }
                row(store.l("Goal Savings Transfer"), amount: b.savingsGoalContribution, tint: .green)
                Divider()
                row(store.l("Guilt-Free Spending"), amount: b.guiltFreeSpending, tint: store.activeAccent.inkHighlight)
            }

            if !store.savingsGoals.isEmpty {
                Picker(store.l("Target Goal"), selection: $selectedGoalId) {
                    Text(store.l("First Goal")).tag(UUID?.none)
                    ForEach(store.savingsGoals) { goal in
                        Text(goal.name).tag(UUID?.some(goal.id))
                    }
                }
                .font(.caption)
            }

            Button {
                execute(b)
            } label: {
                Label(executed ? store.l("Paycheck Allocated!") : store.l("Execute Zero-Based Split"), systemImage: executed ? "checkmark.circle.fill" : "wand.and.stars")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(executed ? .green : store.activeAccent.primary)
            .disabled(paycheckAmount <= 0 || executed)
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private func row(_ title: String, amount: Double, tint: Color) -> some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(store.money(amount))
                .font(.caption.bold().monospacedDigit())
                .foregroundStyle(tint)
        }
    }

    private func execute(_ b: PaycheckAllocationBreakdown) {
        H2Haptic.success()
        if let goalId = selectedGoalId ?? store.savingsGoals.first?.id, b.savingsGoalContribution > 0 {
            store.contributeToGoal(id: goalId, amount: b.savingsGoalContribution)
        }
        if b.charityOrZakat > 0, let cat = store.categories.first {
            store.addTransaction(
                AppTransaction(
                    title: "Paycheck Zakat / Sadaqah",
                    amount: b.charityOrZakat,
                    type: .expense,
                    categoryId: cat.id,
                    notes: "Zero-Based Paycheck Allocator",
                    paymentMethod: .eTransfer
                )
            )
        }
        if b.debtExtraPaydown > 0, let debt = store.debts.first(where: { $0.totalBalance > 0 }) {
            store.recordDebtPayment(debtId: debt.id, amount: min(b.debtExtraPaydown, debt.totalBalance), note: "Debt Crusher paycheck split", logTransaction: true)
        }
        executed = true
    }
}

// MARK: - 4. Receipt Itemizer & Split-By-Item

struct ParsedReceiptLineItem: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var price: Double
    var assignedFriendId: UUID? = nil
    var assignedCategoryId: UUID? = nil
}

enum ReceiptItemizer {
    static func parseLineItems(from ocrText: String) -> [ParsedReceiptLineItem] {
        let lines = ocrText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let ignoredKeywords = ["subtotal", "sub total", "tax", "hst", "gst", "pst", "total", "balance", "change", "visa", "mastercard", "debit", "amex", "cash", "auth", "tender"]

        var results: [ParsedReceiptLineItem] = []
        let regex = try? NSRegularExpression(pattern: #"^(.*?)\s+\$?\s*(\d{1,5}(?:[.,]\d{2}))\s*[A-Za-z]?$"#)

        for line in lines {
            let lower = line.lowercased()
            if ignoredKeywords.contains(where: { lower.hasPrefix($0) || lower == $0 }) {
                continue
            }
            guard let regex else { continue }
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            guard let match = regex.firstMatch(in: line, range: range),
                  let nameRange = Range(match.range(at: 1), in: line),
                  let priceRange = Range(match.range(at: 2), in: line) else {
                continue
            }
            let itemName = String(line[nameRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let priceRaw = String(line[priceRange]).replacingOccurrences(of: ",", with: ".")
            if let price = Double(priceRaw), price > 0, price < 5000, itemName.count >= 2 {
                results.append(ParsedReceiptLineItem(name: itemName, price: price))
            }
        }
        return results
    }
}

struct ReceiptItemizedSplitSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var rawOCRText = "Organic Apples 6.49\nOat Milk 4.99\nCoffee Beans 14.50\nPaper Towels 9.99"
    @State private var items: [ParsedReceiptLineItem] = []
    @State private var taxPercent: Double = 13.0
    @State private var didApply = false

    private var totalWithTax: Double {
        let sub = items.reduce(0.0) { $0 + $1.price }
        return sub * (1 + taxPercent / 100.0)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(store.l("Receipt Text / OCR Input"))
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            TextEditor(text: $rawOCRText)
                                .frame(height: 110)
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12))

                            Button {
                                H2Haptic.tap()
                                items = ReceiptItemizer.parseLineItems(from: rawOCRText)
                            } label: {
                                Label(store.l("Extract Line Items"), systemImage: "text.viewfinder")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.activeAccent.primary)
                        }
                        .padding(14)
                        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                        if !items.isEmpty {
                            HStack {
                                Text("\(store.l("Tax %")):")
                                    .font(.subheadline.bold())
                                Stepper("\(Int(taxPercent))%", value: $taxPercent, in: 0...25, step: 1)
                            }
                            .padding(12)
                            .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)

                            ForEach($items) { $item in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(item.name)
                                            .font(.subheadline.bold())
                                        Spacer()
                                        Text(store.money(item.price))
                                            .font(.subheadline.bold().monospacedDigit())
                                    }
                                    HStack(spacing: 10) {
                                        if !store.friends.isEmpty {
                                            Picker(store.l("Friend"), selection: $item.assignedFriendId) {
                                                Text(store.l("Mine")).tag(UUID?.none)
                                                ForEach(store.friends) { f in
                                                    Text("\(f.emoji) \(f.name)").tag(UUID?.some(f.id))
                                                }
                                            }
                                            .font(.caption)
                                        }
                                        Picker(store.l("Category"), selection: $item.assignedCategoryId) {
                                            Text(store.l("Auto")).tag(UUID?.none)
                                            ForEach(store.categories) { cat in
                                                Text(cat.name).tag(UUID?.some(cat.id))
                                            }
                                        }
                                        .font(.caption)
                                    }
                                }
                                .padding(12)
                                .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)
                            }

                            Button {
                                applySplit()
                            } label: {
                                Label(
                                    didApply ? store.l("Saved Splits & Entries!") : "\(store.l("Apply Split")) (\(store.money(totalWithTax)))",
                                    systemImage: didApply ? "checkmark.circle.fill" : "square.split.2x2.fill"
                                )
                                .font(.headline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(didApply ? .green : store.activeAccent.primary)
                            .disabled(didApply)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Itemized Receipt Split"))
            .h2InlineNavigationTitle()
            .onAppear {
                items = ReceiptItemizer.parseLineItems(from: rawOCRText)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
    }

    private func applySplit() {
        H2Haptic.success()
        let mult = 1.0 + taxPercent / 100.0
        // 1. Log friend IOUs
        let byFriend = Dictionary(grouping: items.filter { $0.assignedFriendId != nil }) { $0.assignedFriendId! }
        for (friendId, list) in byFriend {
            let amt = list.reduce(0.0) { $0 + $1.price } * mult
            let summary = list.map(\.name).joined(separator: ", ")
            store.addFriendLoan(friendId: friendId, title: "Receipt Share: \(summary)", amount: amt, youLent: true, notes: "Split by item")
        }
        // 2. Log my items grouped by category
        let defaultCatId = store.categories.first?.id ?? UUID()
        let myByCat = Dictionary(grouping: items.filter { $0.assignedFriendId == nil }) { $0.assignedCategoryId ?? defaultCatId }
        for (catId, list) in myByCat {
            let amt = (list.reduce(0.0) { $0 + $1.price } * mult).roundedToCents
            let summary = list.map(\.name).joined(separator: ", ")
            store.addTransaction(
                AppTransaction(
                    title: summary,
                    amount: amt,
                    type: .expense,
                    categoryId: catId,
                    notes: "Itemized receipt split"
                )
            )
        }
        didApply = true
    }
}

// MARK: - 5. Envelope Rollover & Carry-Forward Rules

enum EnvelopeRolloverMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case reset = "Reset Monthly"
    case rollover = "Carry Forward Unspent"
    case sweepToGoal = "Sweep Surplus to Goal"

    var id: String { rawValue }
}

struct CategoryRolloverPreview: Identifiable, Hashable, Sendable {
    let id: UUID
    let categoryName: String
    let budgetLimit: Double
    let spent: Double
    let surplus: Double
    let mode: EnvelopeRolloverMode
    let targetGoalName: String?
}

enum EnvelopeRolloverEngine {
    static let storagePrefix = "h2_envelope_rollover_mode_v1_"

    static func mode(for categoryId: UUID, defaults: UserDefaults = .standard) -> EnvelopeRolloverMode {
        let raw = defaults.string(forKey: storagePrefix + categoryId.uuidString) ?? ""
        return EnvelopeRolloverMode(rawValue: raw) ?? .reset
    }

    static func setMode(_ mode: EnvelopeRolloverMode, for categoryId: UUID, defaults: UserDefaults = .standard) {
        defaults.set(mode.rawValue, forKey: storagePrefix + categoryId.uuidString)
    }

    static func preview(
        categories: [BudgetCategory],
        spentProvider: (UUID) -> Double,
        targetGoalName: String?,
        defaults: UserDefaults = .standard
    ) -> [CategoryRolloverPreview] {
        categories.filter { $0.budgetLimit > 0 }.map { cat in
            let spent = spentProvider(cat.id)
            let surplus = max(0, cat.budgetLimit - spent)
            return CategoryRolloverPreview(
                id: cat.id,
                categoryName: cat.name,
                budgetLimit: cat.budgetLimit,
                spent: spent,
                surplus: surplus,
                mode: mode(for: cat.id, defaults: defaults),
                targetGoalName: targetGoalName
            )
        }
    }
}

struct EnvelopeRolloverSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State private var selectedGoalId: UUID? = nil
    @State private var revision = 0
    @State private var resultMessage: String? = nil

    private var targetGoal: SavingsGoal? {
        store.savingsGoals.first(where: { $0.id == selectedGoalId }) ?? store.savingsGoals.first
    }

    private var previews: [CategoryRolloverPreview] {
        _ = revision
        return EnvelopeRolloverEngine.preview(
            categories: store.categories,
            spentProvider: { store.spentForCategory(id: $0) },
            targetGoalName: targetGoal?.name
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        if !store.savingsGoals.isEmpty {
                            Picker(store.l("Sweep Destination Goal"), selection: $selectedGoalId) {
                                Text(store.savingsGoals.first?.name ?? "Goal").tag(UUID?.none)
                                ForEach(store.savingsGoals) { goal in
                                    Text(goal.name).tag(UUID?.some(goal.id))
                                }
                            }
                            .pickerStyle(.menu)
                            .padding(12)
                            .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)
                        }

                        ForEach(previews) { item in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(item.categoryName)
                                        .font(.subheadline.bold())
                                    Spacer()
                                    Text("\(store.l("Leftover")): \(store.money(item.surplus))")
                                        .font(.caption.bold().monospacedDigit())
                                        .foregroundStyle(item.surplus > 0 ? .green : .secondary)
                                }

                                Picker(store.l("Rule"), selection: Binding(
                                    get: { EnvelopeRolloverEngine.mode(for: item.id) },
                                    set: { newMode in
                                        H2Haptic.selection()
                                        EnvelopeRolloverEngine.setMode(newMode, for: item.id)
                                        revision += 1
                                    }
                                )) {
                                    ForEach(EnvelopeRolloverMode.allCases) { m in
                                        Text(store.l(m.rawValue)).tag(m)
                                    }
                                }
                                .pickerStyle(.segmented)
                            }
                            .padding(12)
                            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                        }

                        Button {
                            runMonthEndRollover()
                        } label: {
                            Label(store.l("Execute Month-End Rollover & Sweep"), systemImage: "arrow.trianglehead.2.counterclockwise.rotate.90")
                                .font(.headline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)

                        if let resultMessage {
                            Label(resultMessage, systemImage: "checkmark.circle.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Envelope Rollover Rules"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
    }

    private func runMonthEndRollover() {
        H2Haptic.success()
        var sweptTotal = 0.0
        var carriedCount = 0
        for item in previews where item.surplus > 0 {
            switch item.mode {
            case .reset:
                break
            case .rollover:
                if var cat = store.categories.first(where: { $0.id == item.id }) {
                    cat.budgetLimit += item.surplus
                    store.updateCategory(cat)
                    carriedCount += 1
                }
            case .sweepToGoal:
                sweptTotal += item.surplus
            }
        }
        if sweptTotal > 0, let goal = targetGoal {
            store.contributeToGoal(id: goal.id, amount: sweptTotal)
        }
        resultMessage = "\(store.l("Swept")) \(store.money(sweptTotal)) · \(carriedCount) \(store.l("rolled forward"))"
    }
}
