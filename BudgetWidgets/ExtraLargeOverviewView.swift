#if os(iOS)
import WidgetKit
import SwiftUI
import Charts
import AppIntents

/// The full-page Home Screen widget. Shows as many rows as the phone's screen has room for.
struct ExtraLargeOverviewView: View {
    let snap: WidgetBudgetSnapshot
    let hidden: Bool

    private static var glow: Color { WidgetLook.glow }
    private static var purple: Color { WidgetLook.fill }

    private struct Rows {
        let categories: Int
        let bills: Int
        let goals: Int
        let transactions: Int
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            layout(Rows(categories: 5, bills: 3, goals: 2, transactions: 4))
            layout(Rows(categories: 4, bills: 3, goals: 2, transactions: 3))
            layout(Rows(categories: 4, bills: 2, goals: 1, transactions: 2))
            layout(Rows(categories: 3, bills: 2, goals: 0, transactions: 2))
            layout(Rows(categories: 3, bills: 1, goals: 0, transactions: 0))
        }
    }

    private func layout(_ rows: Rows) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            paceCard
            if !snap.categories.isEmpty {
                categoriesCard(rows.categories)
            }
            if !unpaidBills.isEmpty {
                billsCard(rows.bills)
            } else if snap.upcomingBills.isEmpty {
                card("BILLS") { hint("Add your bills in the Plan tab") }
            }
            if rows.goals > 0 {
                if snap.savingsGoals.isEmpty {
                    card("SAVINGS GOALS") { hint("Add a goal to track it here") }
                } else {
                    goalsCard(rows.goals)
                }
            }
            if rows.transactions > 0 {
                if snap.recentTransactions.isEmpty {
                    card("RECENT") { hint("Your latest entries will show here") }
                } else {
                    recentCard(rows.transactions)
                }
            }
            if let bestCard = snap.bestCardPerks?.first {
                checkoutHighlightRow(bestCard)
            }
            Spacer(minLength: 0)
            if let entries = snap.quickEntries, !entries.isEmpty {
                QuickLogRow(entries: entries, hidden: hidden, limit: 2, showsNames: true)
            }
            actionRow
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("H² COMMAND CENTER")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(Self.glow)
                    .kerning(1.1)
                Text(money(snap.netBalance))
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("Safe today: \(money(snap.safeToSpendToday)) • \(snap.daysRemainingInMonth)d left")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text("Budget Used")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.65))
                Text("\(Int(snap.overallProgress * 100))%")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(snap.overallProgress >= 0.9 ? .red : .green)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.10), in: .rect(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: Cards

    private var paceCard: some View {
        card("7-DAY SPENDING", detail: "Today \(money(snap.todaySpend, compact: true))") {
            Chart(snap.dailySpendSeries) { point in
                BarMark(
                    x: .value("Day", point.dayLabel + "\(point.dayOffset)"),
                    y: .value("Spend", point.amount)
                )
                .foregroundStyle(point.dayOffset == 0 ? Self.glow : Self.purple.opacity(0.75))
                .cornerRadius(4)
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let raw = value.as(String.self), let first = raw.first {
                            Text(String(first))
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                }
            }
            .chartYAxis(.hidden)
            .frame(minHeight: 60, idealHeight: 60, maxHeight: 130)
            .overlay {
                if !snap.dailySpendSeries.contains(where: { $0.amount > 0 }) {
                    hint("No spending in the last 7 days")
                }
            }
        }
    }

    private func categoriesCard(_ limit: Int) -> some View {
        card("CATEGORY HEALTH") {
            ForEach(snap.categories.prefix(limit)) { cat in
                VStack(spacing: 3) {
                    row(cat.name, icon: cat.iconName, tint: cat.color) {
                        amount("\(money(cat.spent, compact: true)) / \(money(cat.budgetLimit, compact: true))")
                    }
                    ProgressView(value: cat.progress)
                        .tint(cat.progress >= 0.9 ? .red : cat.color)
                }
            }
        }
    }

    private func billsCard(_ limit: Int) -> some View {
        card("BILLS LEFT THIS MONTH") {
            ForEach(unpaidBills.prefix(limit)) { bill in
                row(bill.name, icon: bill.iconName, tint: bill.color) {
                    Text(dueText(bill))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(bill.daysUntilDue() < 0 ? .red : .orange)
                    amount(money(bill.netAmount))
                    Button(intent: MarkBillPaidWidgetIntent(billId: bill.id, billName: bill.name)) {
                        Text("Paid")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.green.opacity(0.35), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Mark \(bill.name) paid")
                }
            }
        }
    }

    private func goalsCard(_ limit: Int) -> some View {
        card("SAVINGS GOALS") {
            ForEach(snap.savingsGoals.prefix(limit)) { goal in
                VStack(spacing: 3) {
                    row(goal.name, icon: goal.iconName, tint: goal.color) {
                        amount("\(money(goal.currentAmount, compact: true)) / \(money(goal.targetAmount, compact: true))")
                    }
                    ProgressView(value: goal.progress)
                        .tint(goal.color)
                }
            }
        }
    }

    private func recentCard(_ limit: Int) -> some View {
        card("RECENT") {
            ForEach(snap.recentTransactions.prefix(limit)) { tx in
                row(tx.title, icon: tx.categoryIcon, tint: tx.color) {
                    Text(tx.date, format: .dateTime.month(.abbreviated).day())
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.6))
                    amount((tx.isIncome ? "+" : "−") + money(tx.amount), color: tx.isIncome ? .green : .white)
                }
            }
        }
    }

    // MARK: Buttons

    private func checkoutHighlightRow(_ best: WidgetCardPerkSummary) -> some View {
        let onTrack = snap.totalBudgetLimit <= 0 || snap.projectedMonthEndSpend <= snap.totalBudgetLimit
        return HStack(spacing: 10) {
            Image(systemName: "creditcard.and.123")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Self.glow)
            VStack(alignment: .leading, spacing: 1) {
                Text("TOP CARD: \(best.cardName) ••\(best.last4)")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("\(String(format: "%.1f", best.cashbackPercent))% \(best.category) • Runway: \(onTrack ? "On Track" : "Tight Pace")")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(onTrack ? .green : .orange)
                    .lineLimit(1)
            }
            Spacer()
            if let url = URL(string: "budgetapp://checkout") {
                Link(destination: url) {
                    Text("Checkout")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Self.purple, in: .capsule)
                }
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 14, style: .continuous))
    }

    private var actionRow: some View {
        HStack(spacing: 8) {
            link("Add", icon: "plus", to: "budgetapp://tab/add", fill: Self.purple)
            link("Checkout", icon: "creditcard.and.123", to: "budgetapp://checkout", fill: .white.opacity(0.14))
            link("Runway", icon: "chart.xyaxis.line", to: "budgetapp://runway", fill: .white.opacity(0.14))
            link("Ask H²", icon: "sparkles", to: "budgetapp://ai-coach", fill: .white.opacity(0.14))
        }
    }

    @ViewBuilder
    private func link(_ title: String, icon: String, to address: String, fill: Color) -> some View {
        if let url = URL(string: address) {
            Link(destination: url) {
                Label(title, systemImage: icon)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(fill, in: .capsule)
            }
        }
    }

    // MARK: Pieces

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(.white.opacity(0.55))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
    }

    private func card<Content: View>(
        _ title: String,
        detail: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
                if let detail {
                    Text(detail)
                        .foregroundStyle(Self.glow)
                }
            }
            .font(.system(size: 9, weight: .bold, design: .rounded))
            content()
        }
        .padding(10)
        .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 14, style: .continuous))
    }

    private func row<Trailing: View>(
        _ title: String,
        icon: String,
        tint: Color,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 16)
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 4)
            trailing()
        }
    }

    private func amount(_ text: String, color: Color = .white) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(color.opacity(0.9))
            .lineLimit(1)
    }

    // MARK: Values

    private var unpaidBills: [WidgetBillSnapshot] {
        snap.upcomingBills
            .filter { !$0.isPaidThisMonth }
            .sorted { $0.dayOfMonth < $1.dayOfMonth }
    }

    private func dueText(_ bill: WidgetBillSnapshot) -> String {
        let days = bill.daysUntilDue()
        if days < 0 { return "Overdue" }
        return days == 0 ? "Today" : "In \(days)d"
    }

    private func money(_ value: Double, compact: Bool = false) -> String {
        BudgetSharedBridge.formatCurrency(value, privacyHidden: hidden, compact: compact)
    }
}
#endif
