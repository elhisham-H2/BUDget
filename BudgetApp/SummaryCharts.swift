import Charts
import SwiftUI

/// Each chart answers one question. The answer is the big text, & the picture shows why.
struct ChartCard<Content: View>: View {
    @EnvironmentObject private var store: AppDataStore
    let question: String
    let answer: String
    var note: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.l(question))
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(.secondary)
                Text(answer)
                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                    .tracking(-1)
                    .foregroundStyle(H2Theme.primaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                if let note {
                    Text(note)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            content
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .h2ObsidianCard(cornerRadius: 38, accent: store.activeAccent)
    }
}

/// What the month looks like so far. Kept apart from the view so it can be tested.
enum MonthSpending {
    struct Point: Identifiable, Equatable { var day: Int, total: Double; var id: Int { day } }

    /// The running total for every day up to today.
    static func soFar(_ transactions: [AppTransaction], now: Date = Date(), calendar: Calendar = .current) -> [Point] {
        var byDay: [Int: Double] = [:]
        for item in transactions where item.type == .expense && calendar.isDate(item.date, equalTo: now, toGranularity: .month) {
            byDay[calendar.component(.day, from: item.date), default: 0] += item.amount
        }
        var total = 0.0
        return (1...calendar.component(.day, from: now)).map { day in
            total += byDay[day] ?? 0
            return Point(day: day, total: total)
        }
    }
}

/// Is this month on track?
struct MonthChart: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var picked: Int?

    private var days: Int { Calendar.current.range(of: .day, in: .month, for: Date())?.count ?? 30 }
    private var plan: Double { store.totalBudgetLimit }

    var body: some View {
        let points = MonthSpending.soFar(store.transactions)
        let today = points.last ?? MonthSpending.Point(day: 1, total: 0)
        let end: Double = max(store.projectedMonthEndSpend, today.total)
        let shown: MonthSpending.Point? = points.first { $0.day == picked }
        ChartCard(question: shown == nil ? "Am I on track?" : "Spent by then", answer: answer(shown, end: end), note: note(shown, end: end)) {
            chart(points: points, today: today, end: end, spot: shown ?? today)
        }
    }

    private func answer(_ shown: MonthSpending.Point?, end: Double) -> String {
        if let shown { return store.money(shown.total) }
        if plan == 0 { return store.l("No plan yet.") }
        return store.l(end > plan ? "Not this month." : "Yes, you are.")
    }

    private func note(_ shown: MonthSpending.Point?, end: Double) -> String {
        if let shown { return "\(store.l("Day")) \(shown.day)" }
        let heading = "\(store.l("Heading for")) \(store.money(end))."
        return plan > 0 ? "\(heading) \(store.l("Your plan is")) \(store.money(plan))." : heading
    }

    private func chart(points: [MonthSpending.Point], today: MonthSpending.Point, end: Double, spot: MonthSpending.Point) -> some View {
        let colour: Color = plan > 0 && end > plan ? H2Theme.pop(BuddyPlace.money.tint) : BuddyPlace.grow.tint
        let top: Double = max(plan, end, 1) * 1.16
        let last = days
        return Chart {
            spent(points, colour)
            if today.day < last { rest([today, MonthSpending.Point(day: last, total: end)], colour) }
            if plan > 0 { planLine }
            dot(spot, colour)
        }
        .chartXScale(domain: 1...last)
        .chartYScale(domain: 0...top)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: [1, 10, 20, last]) { value in
                let anchor: UnitPoint = value.index == 0 ? .topLeading : value.index == 3 ? .topTrailing : .top
                AxisValueLabel(anchor: anchor) {
                    Text("\(value.as(Int.self) ?? 0)").font(.system(.footnote, design: .rounded, weight: .bold))
                }
            }
        }
        .chartXSelection(value: $picked)
        .sensoryFeedback(.selection, trigger: picked)
        .animation(reducesMotion ? nil : .snappy(duration: 0.25), value: picked)
        .frame(height: 220)
    }

    @ChartContentBuilder private func spent(_ points: [MonthSpending.Point], _ colour: Color) -> some ChartContent {
        let fade = LinearGradient(colors: [colour.opacity(0.42), colour.opacity(0.02)], startPoint: .top, endPoint: .bottom)
        ForEach(points) { point in
            AreaMark(x: .value("Day", point.day), y: .value("Spent", point.total))
                .foregroundStyle(fade)
                .interpolationMethod(.monotone)
        }
        ForEach(points) { point in
            LineMark(x: .value("Day", point.day), y: .value("Spent", point.total), series: .value("Line", "spent"))
                .foregroundStyle(colour)
                .lineStyle(StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.monotone)
        }
    }

    @ChartContentBuilder private func rest(_ points: [MonthSpending.Point], _ colour: Color) -> some ChartContent {
        ForEach(points) { point in
            LineMark(x: .value("Day", point.day), y: .value("Spent", point.total), series: .value("Line", "rest"))
                .foregroundStyle(colour.opacity(0.55))
                .lineStyle(StrokeStyle(lineWidth: 5, lineCap: .round, dash: [0.1, 11]))
        }
    }

    @ChartContentBuilder private var planLine: some ChartContent {
        RuleMark(y: .value("Plan", plan))
            .foregroundStyle(H2Theme.primaryText.opacity(0.4))
            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [7, 7]))
            .annotation(position: .top, alignment: .leading, spacing: 4) {
                Text(store.l("Your plan"))
                    .font(.system(.caption, design: .rounded, weight: .heavy))
                    .foregroundStyle(.secondary)
            }
    }

    @ChartContentBuilder private func dot(_ point: MonthSpending.Point, _ colour: Color) -> some ChartContent {
        PointMark(x: .value("Day", point.day), y: .value("Spent", point.total))
            .symbol {
                Circle().fill(H2Theme.primaryText).frame(width: 20, height: 20)
                    .overlay { Circle().stroke(colour, lineWidth: 6) }
            }
    }
}

/// How was this week? Seven big bars, & a tap tells you about a day.
struct WeekChart: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var picked = 0
    @State private var hasGrown = false

    private func name(_ offset: Int) -> String {
        if offset == 0 { return store.l("Today") }
        if offset == -1 { return store.l("Yesterday") }
        let date = Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date()
        return date.formatted(.dateTime.weekday(.wide).locale(store.activeAppLocale))
    }

    private func height(_ amount: Double, of most: Double) -> CGFloat {
        guard amount > 0, hasGrown || reducesMotion else { return 12 }
        return max(38, 170 * amount / most)
    }

    var body: some View {
        let days = store.last7DaysSpendSeries
        let most: Double = max(days.map(\.amount).max() ?? 0, 1)
        let total: Double = days.reduce(0) { $0 + $1.amount }
        let day = days.first { $0.dayOffset == picked } ?? days.last
        ChartCard(question: "This week", answer: store.money(day?.amount ?? 0), note: "\(name(picked)). \(store.l("Seven days")): \(store.money(total))") {
            HStack(alignment: .bottom, spacing: 9) {
                ForEach(days) { item in
                    let isPicked = item.dayOffset == picked
                    Button { withAnimation(reducesMotion ? nil : .spring(response: 0.3, dampingFraction: 0.75)) { picked = item.dayOffset } } label: {
                        VStack(spacing: 10) {
                            ZStack(alignment: .bottom) {
                                Capsule().fill(H2Theme.primaryText.opacity(0.07))
                                Capsule()
                                    .fill(isPicked ? H2Theme.pop(BuddyPlace.travel.tint) : H2Theme.primaryText.opacity(0.3))
                                    .frame(height: height(item.amount, of: most))
                            }
                            .frame(height: 170)
                            Text(item.dayLabel)
                                .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                .foregroundStyle(isPicked ? H2Theme.primaryText : Color.secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(name(item.dayOffset))
                    .accessibilityValue(store.money(item.amount))
                    .accessibilityAddTraits(isPicked ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: picked)
            .onAppear {
                if reducesMotion {
                    hasGrown = true
                } else {
                    withAnimation(.spring(response: 0.7, dampingFraction: 0.72).delay(0.1)) { hasGrown = true }
                }
            }
        }
    }
}

/// Where did it go? A thick ring with Buddy in the middle. Tap a colour or a name.
struct WhereItWentChart: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    @State private var angle: Double?
    @State private var picked: String?

    private struct Slice: Identifiable { var id: String, amount: Double, colour: Color }

    /// The five biggest, & the rest together, so it stays readable.
    private var slices: [Slice] {
        let all = store.categories
            .map { Slice(id: $0.name, amount: store.spentForCategory(id: $0.id), colour: $0.color) }
            .filter { $0.amount > 0 }
            .sorted { $0.amount > $1.amount }
        guard all.count > 6 else { return all }
        return all.prefix(5) + [Slice(id: store.l("Everything else"), amount: all.dropFirst(5).reduce(0) { $0 + $1.amount }, colour: .gray)]
    }

    var body: some View {
        let slices = slices, total = slices.reduce(0) { $0 + $1.amount }
        let chosen = slices.first { $0.id == picked } ?? slices.first
        if let chosen, total > 0 {
            ChartCard(question: picked == nil ? "Most of it went to" : "You spent", answer: picked == nil ? chosen.id : store.money(chosen.amount), note: picked == nil ? store.money(chosen.amount) : chosen.id) {
                Chart(slices) { slice in
                    SectorMark(angle: .value(store.l("Spent"), slice.amount), innerRadius: .ratio(0.62), outerRadius: .ratio(slice.id == chosen.id ? 1 : 0.92), angularInset: 3)
                        .cornerRadius(12)
                        .foregroundStyle(slice.colour)
                        .opacity(picked == nil || slice.id == chosen.id ? 1 : 0.35)
                        .accessibilityLabel(slice.id)
                        .accessibilityValue(store.money(slice.amount))
                }
                .chartLegend(.hidden)
                .chartAngleSelection(value: $angle)
                .chartBackground { _ in
                    LivingBuddy(picture: Image(SeasonLook.outfit(icon).buddy), mood: .smile, hasLightFace: SeasonLook.outfit(icon) == .white).frame(height: 128)
                }
                .frame(height: 250)
                .onChange(of: angle) { _, value in
                    guard let value else { return }
                    var sum = 0.0
                    for slice in slices {
                        sum += slice.amount
                        if value <= sum { withAnimation(reducesMotion ? nil : .snappy) { picked = slice.id }; break }
                    }
                }
                .sensoryFeedback(.selection, trigger: picked)

                VStack(spacing: 0) {
                    ForEach(slices) { slice in
                        Button { withAnimation(reducesMotion ? nil : .snappy) { picked = picked == slice.id ? nil : slice.id } } label: {
                            HStack(spacing: 14) {
                                Circle().fill(slice.colour).frame(width: 18, height: 18)
                                Text(slice.id).lineLimit(1)
                                Spacer(minLength: 8)
                                Text((slice.amount / total).formatted(.percent.precision(.fractionLength(0))))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                Text(store.money(slice.amount))
                                    .fontWeight(.heavy)
                                    .monospacedDigit()
                            }
                            .font(.system(.body, design: .rounded, weight: .bold))
                            .foregroundStyle(H2Theme.primaryText)
                            .frame(minHeight: 48)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        } else {
            ChartCard(question: "Where did it go?", answer: store.l("Nowhere yet."), note: store.l("Your spending shows up here.")) { EmptyView() }
        }
    }
}

/// Which budgets are nearly gone? The fullest first.
struct BudgetBars: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var showsAll = false
    @State private var hasGrown = false

    private struct Row {
        let category: BudgetCategory, spent: Double
        var share: Double { spent / max(category.budgetLimit, 1) }
    }

    private var rows: [Row] {
        var list: [Row] = []
        for category in store.categories {
            let row = Row(category: category, spent: store.spentForCategory(id: category.id))
            if category.budgetLimit > 0 || row.spent > 0 { list.append(row) }
        }
        return list.sorted { $0.share > $1.share }
    }

    private func width(_ spent: Double, of limit: Double, in full: CGFloat) -> CGFloat {
        guard spent > 0 else { return 0 }
        guard hasGrown || reducesMotion else { return 14 }
        guard limit > 0 else { return full }
        return max(22, full * min(1, spent / limit))
    }

    var body: some View {
        let rows = rows
        let over = rows.filter { $0.spent > $0.category.budgetLimit }.count
        if !rows.isEmpty {
            ChartCard(question: "Your budgets", answer: over == 0 ? store.l("All good.") : "\(over) \(store.l("went over."))") {
                VStack(spacing: 16) {
                    ForEach(showsAll ? rows : Array(rows.prefix(5)), id: \.category.id) { row in
                        let left = row.category.budgetLimit - row.spent
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(row.category.name).lineLimit(1)
                                Spacer(minLength: 8)
                                Text("\(store.money(abs(left))) \(store.l(left < 0 ? "over" : "left"))")
                                    .foregroundStyle(left < 0 ? H2Theme.pop(BuddyPlace.money.tint) : Color.secondary)
                                    .monospacedDigit()
                            }
                            .font(.system(.body, design: .rounded, weight: .bold))
                            .foregroundStyle(H2Theme.primaryText)
                            GeometryReader { geometry in
                                Capsule().fill(H2Theme.primaryText.opacity(0.08))
                                Capsule()
                                    .fill(left < 0 ? H2Theme.pop(BuddyPlace.money.tint) : row.category.color)
                                    .frame(width: width(row.spent, of: row.category.budgetLimit, in: geometry.size.width))
                            }
                            .frame(height: 22)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if rows.count > 5 {
                        Button { withAnimation(reducesMotion ? nil : .snappy) { showsAll.toggle() } } label: {
                            Text(store.l(showsAll ? "Show less" : "Show all"))
                                .font(.system(.headline, design: .rounded, weight: .heavy))
                                .foregroundStyle(H2Theme.primaryText)
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .background(H2Theme.primaryText.opacity(0.09), in: .capsule)
                                .contentShape(.capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .onAppear {
                    if reducesMotion {
                        hasGrown = true
                    } else {
                        withAnimation(.spring(response: 0.7, dampingFraction: 0.76).delay(0.08)) { hasGrown = true }
                    }
                }
            }
        }
    }
}

/// Everything you own next to everything you owe.
struct NetWorthChart: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var hasGrown = false

    var body: some View {
        let own = store.totalAssets, owe = store.totalLiabilities, most = max(own, owe, 1)
        let history = store.netWorthHistory.sorted { $0.date < $1.date }.suffix(24)
        ChartCard(question: "Net worth", answer: store.money(store.netWorth)) {
            if history.count > 2 {
                Chart(Array(history)) { point in
                    LineMark(x: .value(store.l("Date"), point.date), y: .value(store.l("Net worth"), point.totalAssets - point.totalLiabilities))
                        .foregroundStyle(BuddyPlace.snow.tint)
                        .lineStyle(StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }
                .chartYAxis(.hidden)
                .chartXAxis(.hidden)
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 120)
            }
            VStack(spacing: 14) {
                bar("You own", own, own / most, BuddyPlace.grow.tint)
                bar("You owe", owe, owe / most, BuddyPlace.bill.tint)
            }
            .onAppear {
                if reducesMotion {
                    hasGrown = true
                } else {
                    withAnimation(.spring(response: 0.72, dampingFraction: 0.78).delay(0.08)) { hasGrown = true }
                }
            }
        }
    }

    private func bar(_ title: String, _ amount: Double, _ share: Double, _ colour: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(store.l(title))
                Spacer(minLength: 8)
                Text(store.money(amount)).fontWeight(.heavy).monospacedDigit()
            }
            .font(.system(.body, design: .rounded, weight: .bold))
            .foregroundStyle(H2Theme.primaryText)
            GeometryReader { geometry in
                let targetWidth = max(30, geometry.size.width * min(1, max(0, share)))
                Capsule().fill(colour).frame(width: hasGrown || reducesMotion ? targetWidth : 30)
            }
            .frame(height: 30)
        }
        .accessibilityElement(children: .combine)
    }
}
