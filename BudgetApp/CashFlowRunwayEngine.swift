import SwiftUI
import Charts

// MARK: - 30 / 60 / 90-Day Cash-Flow Runway Forecasting Engine

nonisolated enum RunwayHorizon: Int, CaseIterable, Identifiable, Sendable {
    case days30 = 30
    case days60 = 60
    case days90 = 90

    var id: Int { rawValue }
    var shortTitle: String { "\(rawValue)d" }
    var title: String { "\(rawValue) Days" }
}

nonisolated struct RunwayDayPoint: Identifiable, Hashable, Sendable {
    var id: Int { dayOffset }
    let dayOffset: Int
    let date: Date
    let projectedBalance: Double
    let billOutflows: Double
    let incomeInflows: Double
    let eventLabels: [String]
}

nonisolated struct CashFlowRunwayForecast: Hashable, Sendable {
    let horizonDays: Int
    let startingCash: Double
    let dailyVariableSpend: Double
    let points: [RunwayDayPoint]
    let lowestBalance: Double
    let lowestDate: Date
    let endingBalance: Double
    let tightDaysCount: Int
    let firstNegativeDate: Date?
    let upcomingBillEventsCount: Int
    let upcomingIncomeEventsCount: Int

    var isHealthy: Bool { lowestBalance >= 0 }
}

enum CashFlowRunwayEngine {
    static func simulate(
        startingCash: Double,
        monthlyBills: [MonthlyBill],
        debts: [DebtItem],
        incomeSources: [IncomeSource],
        transactions: [AppTransaction],
        horizonDays: Int = 30,
        dailySpendAdjustment: Double = 0,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> CashFlowRunwayForecast {
        let clampedHorizon = max(1, min(horizonDays, 180))
        let startDay = calendar.startOfDay(for: referenceDate)

        // Compute baseline trailing-30-day variable daily spend rate excluding high-ticket rent/mortgage duplicates if sparse.
        let lookbackStart = calendar.date(byAdding: .day, value: -30, to: startDay) ?? startDay
        let recentExpenses = transactions.filter {
            $0.type == .expense && $0.amount > 0 && $0.date >= lookbackStart && $0.date <= referenceDate
        }
        let billKeys = Set(monthlyBills.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        let variableTotal = recentExpenses.filter { tx in
            let title = tx.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return !billKeys.contains(where: { !($0.isEmpty) && title.contains($0) })
        }.reduce(0) { $0 + $1.amount }
        let baseDailySpend = max(0, (variableTotal / 30.0) + dailySpendAdjustment)

        let totalMonthlyIncome = incomeSources.reduce(0.0) { $0 + max(0, $1.amount) }
        // Model income landing twice per month (day 1 & day 15) when positive so forecasts stay realistic even without custom payday rules.
        let halfPaycheck = totalMonthlyIncome / 2.0

        var runningBalance = startingCash
        var points: [RunwayDayPoint] = []
        var lowestBalance = startingCash
        var lowestDate = startDay
        var tightDaysCount = startingCash < 100 ? 1 : 0
        var firstNegativeDate: Date? = startingCash < 0 ? startDay : nil
        var billEventCount = 0
        var incomeEventCount = 0

        let refMonth = calendar.component(.month, from: startDay)
        let refYear = calendar.component(.year, from: startDay)

        for offset in 0...clampedHorizon {
            let dayDate = calendar.date(byAdding: .day, value: offset, to: startDay) ?? startDay
            let dayOfMonth = calendar.component(.day, from: dayDate)
            let daysInMonth = calendar.range(of: .day, in: .month, for: dayDate)?.count ?? 30
            let month = calendar.component(.month, from: dayDate)
            let year = calendar.component(.year, from: dayDate)
            let isSameCalendarMonthAsToday = (month == refMonth && year == refYear)

            var dayInflow = 0.0
            var dayOutflow = 0.0
            var events: [String] = []

            if offset > 0 {
                // Daily variable spending occurs on days 1...N.
                dayOutflow += baseDailySpend

                // Semi-monthly salary deposits on 1st and 15th.
                if totalMonthlyIncome > 0 && (dayOfMonth == 1 || dayOfMonth == 15) {
                    dayInflow += halfPaycheck
                    incomeEventCount += 1
                    events.append("Payday")
                }

                // Scheduled Monthly Bills (respect isPaidThisMonth only during the starting calendar month).
                for bill in monthlyBills where bill.netAmount > 0 {
                    let clampedDueDay = min(max(1, bill.dayOfMonth), daysInMonth)
                    guard dayOfMonth == clampedDueDay else { continue }
                    if isSameCalendarMonthAsToday && bill.isPaidThisMonth { continue }
                    dayOutflow += bill.netAmount
                    billEventCount += 1
                    events.append(bill.name)
                }

                // Debt minimum monthly payments.
                for debt in debts where debt.monthlyPayment > 0 {
                    let dueDay = min(max(1, debt.dueDayOfMonth ?? 25), daysInMonth)
                    guard dayOfMonth == dueDay else { continue }
                    if isSameCalendarMonthAsToday && debt.isPaidThisMonth { continue }
                    dayOutflow += debt.monthlyPayment
                    billEventCount += 1
                    events.append(debt.name)
                }

                runningBalance += (dayInflow - dayOutflow)
            }

            if runningBalance < lowestBalance {
                lowestBalance = runningBalance
                lowestDate = dayDate
            }
            if runningBalance < 100 {
                tightDaysCount += 1
            }
            if firstNegativeDate == nil && runningBalance < 0 {
                firstNegativeDate = dayDate
            }

            points.append(
                RunwayDayPoint(
                    dayOffset: offset,
                    date: dayDate,
                    projectedBalance: runningBalance,
                    billOutflows: dayOutflow,
                    incomeInflows: dayInflow,
                    eventLabels: events
                )
            )
        }

        return CashFlowRunwayForecast(
            horizonDays: clampedHorizon,
            startingCash: startingCash,
            dailyVariableSpend: baseDailySpend,
            points: points,
            lowestBalance: lowestBalance,
            lowestDate: lowestDate,
            endingBalance: runningBalance,
            tightDaysCount: tightDaysCount,
            firstNegativeDate: firstNegativeDate,
            upcomingBillEventsCount: billEventCount,
            upcomingIncomeEventsCount: incomeEventCount
        )
    }

    static func defaultStartingCash(cards: [WalletCard], netBalance: Double) -> Double {
        let debitCash = cards.filter { !$0.isCredit }.reduce(0.0) { $0 + $1.currentBalance }
        if !cards.filter({ !$0.isCredit }).isEmpty {
            return debitCash
        }
        return max(0, netBalance)
    }
}

// MARK: - Loyalty Points & Gift Card Valuation Engine

nonisolated struct VaultPointsSummary: Equatable, Sendable {
    let totalPoints: Int
    let estimatedPointsCashValue: Double
    let giftCardBalanceValue: Double

    var combinedEstimatedValue: Double {
        estimatedPointsCashValue + giftCardBalanceValue
    }
}

enum VaultPointsValuation {
    /// Returns estimated redemption value in cents per point (e.g. 1.0¢ = $0.01/pt).
    static func estimatedCentsPerPoint(for titleOrIssuer: String) -> Double {
        let lower = titleOrIssuer.lowercased()
        if lower.contains("air miles") || lower.contains("airmiles") { return 10.5 }
        if lower.contains("aeroplan") || lower.contains("amex") || lower.contains("cobalt") || lower.contains("avion") { return 1.8 }
        if lower.contains("scene") || lower.contains("pc optimum") || lower.contains("optimum") || lower.contains("triangle") || lower.contains("canadian tire") { return 0.1 * 10.0 }
        if lower.contains("moi") || lower.contains("plum") || lower.contains("be well") { return 0.4 }
        if lower.contains("petro") || lower.contains("starbucks") || lower.contains("tim") || lower.contains("espress") { return 0.7 }
        return 0.5
    }

    static func estimatedCashValue(for item: VaultItem) -> Double {
        switch item.kind {
        case .giftCard:
            return SecureVaultStore.parseCurrencyBalance(from: item.secondaryValue) ?? 0
        case .membership:
            guard let pts = item.pointsNumericBalance, pts > 0 else { return 0 }
            let cents = estimatedCentsPerPoint(for: "\(item.title) \(item.issuer)")
            return (Double(pts) * cents) / 100.0
        default:
            return 0
        }
    }

    static func summarize(_ items: [VaultItem]) -> VaultPointsSummary {
        var pointsTotal = 0
        var pointsCash = 0.0
        var giftCash = 0.0
        for item in items {
            if item.kind == .membership {
                let pts = item.pointsNumericBalance ?? 0
                pointsTotal += pts
                pointsCash += estimatedCashValue(for: item)
            } else if item.kind == .giftCard {
                giftCash += SecureVaultStore.parseCurrencyBalance(from: item.secondaryValue) ?? 0
            }
        }
        return VaultPointsSummary(
            totalPoints: pointsTotal,
            estimatedPointsCashValue: pointsCash,
            giftCardBalanceValue: giftCash
        )
    }

    static func estimatedCashValueFromWatchPayload(kindRaw: String?, label: String, issuer: String, secondaryValue: String?) -> Double {
        guard let secondaryValue, !secondaryValue.isEmpty else { return 0 }
        if kindRaw == VaultItemKind.giftCard.rawValue {
            return SecureVaultStore.parseCurrencyBalance(from: secondaryValue) ?? 0
        }
        if kindRaw == VaultItemKind.membership.rawValue || kindRaw == nil {
            let digits = secondaryValue.filter(\.isNumber)
            guard let pts = Int(digits), pts > 0 else { return 0 }
            let cents = estimatedCentsPerPoint(for: "\(label) \(issuer)")
            return (Double(pts) * cents) / 100.0
        }
        return 0
    }
}

// MARK: - Cash-Flow Runway Plan Card & Interactive Forecast Sheet

struct CashFlowRunwayCard: View {
    @EnvironmentObject var store: AppDataStore
    @State private var showingSheet = false

    private var forecast: CashFlowRunwayForecast {
        let cash = CashFlowRunwayEngine.defaultStartingCash(cards: store.cards, netBalance: store.netBalance)
        return CashFlowRunwayEngine.simulate(
            startingCash: cash,
            monthlyBills: store.monthlyBills,
            debts: store.debts,
            incomeSources: store.incomeSources,
            transactions: store.transactions,
            horizonDays: 30
        )
    }

    var body: some View {
        let f = forecast
        Button {
            H2Haptic.cardPop()
            showingSheet = true
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.subheadline.bold())
                        .foregroundStyle(f.isHealthy ? Color.cyan : Color.orange)
                    Text(store.l("30-Day Cash-Flow Runway"))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    Spacer()
                    Text(f.isHealthy ? store.l("On Track") : store.l("Low-Cash Alert"))
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background((f.isHealthy ? Color.green : Color.orange).opacity(0.2), in: Capsule())
                        .foregroundStyle(f.isHealthy ? Color.green : Color.orange)
                }

                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Projected Low"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(store.money(f.lowestBalance))
                            .font(.system(.headline, design: .rounded, weight: .heavy))
                            .foregroundStyle(f.lowestBalance >= 0 ? H2Theme.primaryText : H2Theme.overBudget)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Day 30 Balance"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(store.money(f.endingBalance))
                            .font(.system(.headline, design: .rounded, weight: .heavy))
                            .foregroundStyle(f.endingBalance >= 0 ? .green : H2Theme.overBudget)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }

                Chart(f.points) { pt in
                    AreaMark(
                        x: .value("Day", pt.dayOffset),
                        y: .value("Cash", pt.projectedBalance)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [(f.isHealthy ? Color.cyan : Color.orange).opacity(0.32), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Day", pt.dayOffset),
                        y: .value("Cash", pt.projectedBalance)
                    )
                    .foregroundStyle(f.isHealthy ? Color.cyan : Color.orange)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 54)
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
        }
        .buttonStyle(.h2Press)
        .sheet(isPresented: $showingSheet) {
            CashFlowRunwaySheet()
                .h2Sheet(store)
        }
    }
}

struct CashFlowRunwaySheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var horizon: RunwayHorizon = .days60
    @State private var dailyDelta: Double = 0

    private var forecast: CashFlowRunwayForecast {
        let startingCash = CashFlowRunwayEngine.defaultStartingCash(cards: store.cards, netBalance: store.netBalance)
        return CashFlowRunwayEngine.simulate(
            startingCash: startingCash,
            monthlyBills: store.monthlyBills,
            debts: store.debts,
            incomeSources: store.incomeSources,
            transactions: store.transactions,
            horizonDays: horizon.rawValue,
            dailySpendAdjustment: dailyDelta
        )
    }

    var body: some View {
        let f = forecast
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        Picker(store.l("Horizon"), selection: $horizon) {
                            ForEach(RunwayHorizon.allCases) { option in
                                Text(store.l(option.title)).tag(option)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: horizon) { _, _ in H2Haptic.selection() }

                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.l("Projected End Balance"))
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                    Text(store.money(f.endingBalance))
                                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                                        .foregroundStyle(f.endingBalance >= 0 ? .green : H2Theme.overBudget)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(store.l("Lowest Point"))
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                    Text(store.money(f.lowestBalance))
                                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                                        .foregroundStyle(f.lowestBalance >= 0 ? H2Theme.primaryText : .orange)
                                    Text(f.lowestDate.formatted(date: .abbreviated, time: .omitted))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Chart {
                                RuleMark(y: .value("Zero", 0))
                                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                    .foregroundStyle(.red.opacity(0.6))

                                ForEach(f.points) { pt in
                                    AreaMark(
                                        x: .value("Date", pt.date),
                                        y: .value("Cash", pt.projectedBalance)
                                    )
                                    .foregroundStyle(
                                        LinearGradient(
                                            colors: [store.activeAccent.primary.opacity(0.36), .clear],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    LineMark(
                                        x: .value("Date", pt.date),
                                        y: .value("Cash", pt.projectedBalance)
                                    )
                                    .foregroundStyle(f.isHealthy ? Color.cyan : Color.orange)
                                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                                }
                            }
                            .frame(height: 210)
                        }
                        .padding(16)
                        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)

                        // What-If Stress Test Slider
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label(store.l("Daily Spend What-If"), systemImage: "slider.horizontal.3")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                Spacer()
                                Text(dailyDelta == 0 ? store.l("Baseline") : (dailyDelta < 0 ? "-\(store.money(abs(dailyDelta)))/d" : "+\(store.money(dailyDelta))/d"))
                                    .font(.caption.bold())
                                    .foregroundStyle(dailyDelta <= 0 ? .green : .orange)
                            }
                            Slider(value: $dailyDelta, in: -40...60, step: 5)
                                .tint(store.activeAccent.primary)
                            Text(String(format: store.l("Modeled variable spend: %@/day • %ld bill/debt & %ld payday events"), store.money(f.dailyVariableSpend), f.upcomingBillEventsCount, f.upcomingIncomeEventsCount))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(16)
                        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                        // Key Milestone Events
                        let eventPoints = f.points.filter { !$0.eventLabels.isEmpty }.prefix(12)
                        if !eventPoints.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(store.l("Upcoming Cash Events"))
                                    .h2Heading()
                                ForEach(Array(eventPoints)) { pt in
                                    HStack(spacing: 10) {
                                        Text(pt.date.formatted(.dateTime.month(.abbreviated).day()))
                                            .font(.caption.bold().monospacedDigit())
                                            .foregroundStyle(.secondary)
                                            .frame(width: 56, alignment: .leading)
                                        Text(pt.eventLabels.joined(separator: ", "))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(H2Theme.primaryText)
                                            .lineLimit(1)
                                        Spacer()
                                        let netDay = pt.incomeInflows - pt.billOutflows + f.dailyVariableSpend
                                        Text(netDay >= 0 ? "+\(store.money(netDay))" : "-\(store.money(abs(netDay)))")
                                            .font(.caption.bold().monospacedDigit())
                                            .foregroundStyle(netDay >= 0 ? .green : .orange)
                                        Text(store.money(pt.projectedBalance))
                                            .font(.caption.bold().monospacedDigit())
                                            .foregroundStyle(pt.projectedBalance >= 0 ? H2Theme.primaryText : H2Theme.overBudget)
                                            .frame(width: 72, alignment: .trailing)
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                            .padding(16)
                            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Cash-Flow Runway"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
    }
}
