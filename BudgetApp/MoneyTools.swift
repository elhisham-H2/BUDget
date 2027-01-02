import SwiftUI
import UserNotifications

// MARK: - The math

struct FreeTrial: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var ends: Date
    var price: Double = 0
}

extension GrowthPlan {
    var freeTrials: [FreeTrial] {
        get { trials ?? [] }
        set { trials = newValue.isEmpty ? nil : newValue }
    }
}

enum MoneyTools {
    struct Payday: Equatable { var bills: Double, savings: Double, spending: Double, short: Double }

    /// Bills come first, then savings from what's left. The rest is for spending.
    static func splitPay(_ pay: Double, bills: Double, savingsPercent: Double) -> Payday {
        let forBills = min(max(pay, 0), max(bills, 0))
        let left = max(pay, 0) - forBills
        let savings = (left * min(max(savingsPercent, 0), 100)).rounded() / 100
        return Payday(bills: forBills, savings: savings, spending: left - savings, short: max(0, bills - pay))
    }

    /// Unpaid bills due from today up to the day before the next payday.
    static func billsDue(_ bills: [MonthlyBill], from now: Date, until next: Date, calendar: Calendar = .current) -> [MonthlyBill] {
        let start = calendar.startOfDay(for: now), end = calendar.startOfDay(for: next)
        return bills.filter { bill in
            [0, 1].contains { offset in
                guard let month = calendar.date(byAdding: .month, value: offset, to: start),
                      let length = calendar.range(of: .day, in: .month, for: month)?.count else { return false }
                var parts = calendar.dateComponents([.year, .month], from: month)
                parts.day = min(max(bill.dayOfMonth, 1), length)
                guard let due = calendar.date(from: parts) else { return false }
                // This month's may already be paid. Next month's can't be yet.
                return due >= start && due < end && !(offset == 0 && bill.isPaidThisMonth)
            }
        }
    }

    /// What to put aside each week to reach the target by the date.
    static func perWeek(target: Double, saved: Double, by date: Date, now: Date = Date(), calendar: Calendar = .current) -> Double {
        let left = max(0, target - saved)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        return left / max(1, Double(days) / 7)
    }

    struct Recap: Equatable {
        var spent = 0.0, before = 0.0, earned = 0.0
        var topCategory: UUID?
        var topAmount = 0.0
        var biggest: AppTransaction?
    }

    /// The last seven days, today included, next to the seven before them.
    static func recap(_ transactions: [AppTransaction], now: Date = Date(), calendar: Calendar = .current) -> Recap {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -6, to: today), let before = calendar.date(byAdding: .day, value: -13, to: today),
              let end = calendar.date(byAdding: .day, value: 1, to: today) else { return Recap() }
        var recap = Recap()
        var byCategory: [UUID: Double] = [:]
        for item in transactions where item.date < end {
            if item.type == .income {
                if item.date >= start { recap.earned += item.amount }
            } else if item.date >= start {
                recap.spent += item.amount
                byCategory[item.categoryId, default: 0] += item.amount
                if item.amount > recap.biggest?.amount ?? 0 { recap.biggest = item }
            } else if item.date >= before {
                recap.before += item.amount
            }
        }
        if let top = byCategory.max(by: { $0.value < $1.value }) { (recap.topCategory, recap.topAmount) = (top.key, top.value) }
        return recap
    }

    // MARK: Trial alerts

    private static let prefix = "h2_trial_"

    /// Two days before a trial ends, at 10 AM, or the evening before if that has passed.
    static func alertDate(for trial: FreeTrial, now: Date, calendar: Calendar = .current) -> Date? {
        let end = calendar.startOfDay(for: trial.ends)
        let choices = [(-2, 10), (-1, 18)].compactMap { days, hour in
            calendar.date(byAdding: .day, value: days, to: end).flatMap { calendar.date(bySettingHour: hour, minute: 0, second: 0, of: $0) }
        }
        return choices.first { $0 > now }
    }

    /// Only the signed-in account's trials, so switching accounts can't leave old alerts behind.
    static func refreshTrialAlerts(for store: AppDataStore, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard store.isSignedIn else { return }
        for trial in store.growth.freeTrials.sorted(by: { $0.ends < $1.ends }).prefix(5) {
            guard let date = alertDate(for: trial, now: now) else { continue }
            let content = UNMutableNotificationContent()
            content.title = "\(trial.name): \(store.l("your free trial is ending"))"
            content.body = store.l("Cancel now if you don't want to be charged.")
            content.sound = .default
            content.userInfo = ["deepLink": "budgetapp://tool/trials"]
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            try? await center.add(UNNotificationRequest(identifier: prefix + trial.id.uuidString, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}

// MARK: - Screens

struct ToolPage<Content: View>: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.offersBuddy) private var offersBuddy
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView { VStack(spacing: 16) { content }.padding(.vertical) }
            }
            .navigationTitle(store.l(title))
            .h2InlineNavigationTitle()
            .toolbar {
                if offersBuddy, !store.showsKidsView { ToolbarItem(placement: .cancellationAction) { AskBuddyButton() } }
                ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { dismiss() } }
            }
        }
    }
}

private struct MoneyLine: View {
    @EnvironmentObject private var store: AppDataStore
    let title: String
    let amount: Double

    var body: some View {
        HStack { Text(store.l(title)); Spacer(); Text(store.money(amount)).bold() }
            .font(.subheadline)
            .accessibilityElement(children: .combine)
    }
}

struct PaydayView: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var pay = ""
    @State private var next = PaydaySchedule.saved() ?? Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
    @AppStorage("h2_payday_savings_v1") private var savings = 20.0
    @State private var goalID: UUID?
    @State private var addsPay = true
    @State private var isDone = false

    private var amount: Double { max(0, HalalMath.amount(pay) ?? 0) }
    private var bills: [MonthlyBill] { MoneyTools.billsDue(store.monthlyBills, from: Date(), until: next) }
    private var split: MoneyTools.Payday { MoneyTools.splitPay(amount, bills: bills.reduce(0) { $0 + $1.netAmount }, savingsPercent: savings) }

    var body: some View {
        ToolPage(title: "Payday Mode") {
            HalalCard {
                Label(store.l("What came in?"), systemImage: "banknote.fill").font(.system(.title3, design: .rounded, weight: .heavy))
                AmountRow("Your pay", text: $pay)
                DatePicker(store.l("Next payday"), selection: $next, in: Date()..., displayedComponents: .date).font(.subheadline)
                Stepper(value: $savings, in: 0...100, step: 5) { Pair("Save", "\(Int(savings))% \(store.l("of what's left"))").font(.subheadline) }
            }
            if amount == 0 { PayEstimateCard(pay: $pay) }
            if amount > 0 {
                HalalCard {
                    Label(store.l("Where it goes"), systemImage: "chart.pie.fill").font(.system(.title3, design: .rounded, weight: .heavy))
                    MoneyLine(title: "Bills before next payday", amount: split.bills)
                    ForEach(bills) { bill in
                        HStack { Text(bill.name); Spacer(); Text(store.money(bill.netAmount)) }.font(.caption).foregroundStyle(.secondary)
                    }
                    MoneyLine(title: "Savings", amount: split.savings)
                    Divider()
                    MoneyLine(title: "Yours to spend", amount: split.spending)
                    if split.short > 0 {
                        Text("\(store.l("Your bills are more than this pay by")) \(store.money(split.short)).").font(.caption).foregroundStyle(H2Theme.notice)
                    }
                }
                HalalCard {
                    Toggle(store.l("Add this pay as income"), isOn: $addsPay).font(.subheadline)
                    if !store.savingsGoals.isEmpty, split.savings > 0 {
                        Picker(store.l("Put savings in"), selection: $goalID) {
                            Text(store.l("No goal")).tag(UUID?.none)
                            ForEach(store.savingsGoals) { Text($0.name).tag(UUID?.some($0.id)) }
                        }
                        .font(.subheadline)
                    }
                    Button { apply() } label: { Text(store.l(isDone ? "Done" : "Do it")).font(.headline).frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)
                        .disabled(isDone || (!addsPay && goalID == nil))
                    Text(store.l("BUDget only updates your budget. Move the real money in your bank app.")).font(.caption).foregroundStyle(.secondary)
                }

                PaycheckAllocatorCard(paycheckAmount: amount, upcomingBillsTotal: split.bills)
            }
        }
        .onChange(of: pay) { isDone = false }
    }

    private func apply() {
        if addsPay { store.logFromWork(title: store.l("Paycheque"), amount: amount, type: .income, date: Date()) }
        if let goalID { store.contributeToGoal(id: goalID, amount: split.savings) }
        isDone = true
    }
}

struct WeeklyRecapView: View {
    @EnvironmentObject private var store: AppDataStore

    var body: some View {
        let recap = MoneyTools.recap(store.transactions)
        ToolPage(title: "Weekly Recap") {
            HalalCard {
                Text(store.l("Spent in the last 7 days")).font(.caption.bold()).foregroundStyle(store.activeAccent.inkHighlight)
                Text(store.money(recap.spent)).font(.system(size: 34, weight: .heavy, design: .rounded))
                Text(comparison(recap)).font(.subheadline).foregroundStyle(recap.spent <= recap.before ? .green : .orange)
            }
            HalalCard {
                MoneyLine(title: "Came in", amount: recap.earned)
                if let id = recap.topCategory, let category = store.category(for: id) {
                    HStack { Text(store.l("Most went to")); Spacer(); Text("\(category.name) • \(store.money(recap.topAmount))").bold() }.font(.subheadline)
                }
                if let biggest = recap.biggest {
                    HStack { Text(store.l("Biggest purchase")); Spacer(); Text("\(biggest.title) • \(store.money(biggest.amount))").bold() }.font(.subheadline)
                }
            }
            HalalCard {
                Label(store.l("One thing to try"), systemImage: "lightbulb.fill").font(.system(.title3, design: .rounded, weight: .heavy))
                Text(tip(recap)).font(.subheadline)
            }
        }
    }

    private func comparison(_ recap: MoneyTools.Recap) -> String {
        if recap.spent == 0 && recap.before == 0 { return store.l("Nothing logged yet. Come back after a few purchases.") }
        if recap.before == 0 { return store.l("There's no week before this one to compare with.") }
        let change = recap.spent - recap.before
        return "\(store.money(abs(change))) \(store.l(change <= 0 ? "less than the week before" : "more than the week before"))"
    }

    private func tip(_ recap: MoneyTools.Recap) -> String {
        guard recap.spent > 0 else { return store.l("Log purchases as they happen. It takes ten seconds each.") }
        if let id = recap.topCategory, let category = store.category(for: id), category.budgetLimit > 0, store.spentForCategory(id: id) > category.budgetLimit {
            return "\(category.name): \(store.l("you're over this month's limit. Try pausing it for a few days."))"
        }
        if recap.before > 0, recap.spent > recap.before * 1.25 { return store.l("This week ran higher. Pick one no-spend day in the next seven.") }
        return store.l("You're steady. Put a little of what you didn't spend into a goal.")
    }
}

struct AffordView: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var price = ""
    @State private var categoryID: UUID?

    var body: some View {
        ToolPage(title: "Can I Afford It?") {
            HalalCard {
                AmountRow("Price", text: $price)
                Picker(store.l("Category"), selection: $categoryID) {
                    Text(store.l("Any")).tag(UUID?.none)
                    ForEach(store.categories) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                .font(.subheadline)
            }
            if store.totalBudgetLimit <= 0 {
                HalalCard { Text(store.l("Set your category limits in Plan first, so there's something to compare with.")).font(.subheadline) }
            } else if let amount = HalalMath.amount(price), amount > 0 {
                let result = store.affordabilityCheck(amount: amount, categoryId: categoryID)
                let isEasy = result.canAffordSafely && amount <= result.currentSafeToSpendToday * 2.5
                HalalCard {
                    HStack(spacing: 14) {
                        Image(systemName: isEasy ? "checkmark.circle.fill" : result.canAffordSafely ? "clock.fill" : "xmark.octagon.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(isEasy ? .green : result.canAffordSafely ? .orange : .red)
                        Text(store.l(isEasy ? "Yes" : result.canAffordSafely ? "Yes, but it's tight" : "Not this month"))
                            .font(.system(.title, design: .rounded, weight: .heavy))
                    }
                    Text(result.verdictDetail).font(.subheadline)
                    MoneyLine(title: "Safe today, if you buy it", amount: result.newSafeToSpendToday)
                }
            }
            ImpulseCooldownSection(prefillPrice: HalalMath.amount(price))
        }
    }
}

/// Tuition, a student loan payment, a trip: anything with a date.
struct SaveForDateView: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var isAdding = false
    @State private var name = ""

    private var goals: [SavingsGoal] {
        store.savingsGoals.filter { $0.deadline != nil }.sorted { $0.deadline ?? .distantFuture < $1.deadline ?? .distantFuture }
    }

    var body: some View {
        ToolPage(title: "Save for a Date") {
            HalalCard {
                CardHeader("Coming up", systemImage: "calendar") { name = ""; isAdding = true }
                if goals.isEmpty {
                    Text(store.l("Add what's coming and BUDget tells you how much to put aside each week.")).font(.subheadline).foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(["Tuition", "OSAP payment", "Textbooks", "Trip"], id: \.self) { idea in
                                Button(store.l(idea)) { name = store.l(idea); isAdding = true }.buttonStyle(.bordered).font(.subheadline)
                            }
                        }
                    }
                }
                ForEach(goals) { goal in
                    let date = goal.deadline ?? Date()
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(goal.name).font(.subheadline.bold())
                            Spacer()
                            Text(date.formatted(.dateTime.day().month(.abbreviated).year().locale(store.activeAppLocale))).font(.caption).foregroundStyle(.secondary)
                        }
                        ProgressView(value: min(1, goal.currentAmount / max(goal.targetAmount, 0.01))).tint(store.activeAccent.primary)
                        HStack {
                            Text("\(store.money(goal.currentAmount)) / \(store.money(goal.targetAmount))")
                            Spacer()
                            if goal.currentAmount >= goal.targetAmount {
                                Text(store.l("Ready")).foregroundStyle(.green).bold()
                            } else if date < Date() {
                                Text(store.l("The date has passed")).foregroundStyle(.red).bold()
                            } else {
                                Text("\(store.money(MoneyTools.perWeek(target: goal.targetAmount, saved: goal.currentAmount, by: date))) \(store.l("a week"))").bold()
                            }
                        }
                        .font(.caption)
                    }
                }
            }
            Text(store.l("These are savings goals. Add money or change them in Invest, under Saving.")).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 24)
        }
        .sheet(isPresented: $isAdding) { DateGoalEditor(name: name).h2Sheet(store) }
    }
}

private struct DateGoalEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var name: String
    @State private var target = ""
    @State private var saved = ""
    @State private var date = Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()

    private var amount: Double { HalalMath.amount(target) ?? 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("Name"), text: $name)
                    AmountRow("Amount needed", text: $target)
                    AmountRow("Already saved", text: $saved)
                    DatePicker(store.l("Date"), selection: $date, in: Date()..., displayedComponents: .date)
                } footer: {
                    if amount > 0 { Pair("Put aside each week:", store.money(MoneyTools.perWeek(target: amount, saved: HalalMath.amount(saved) ?? 0, by: date))) }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2Editor(store, title: "Save for a Date", canSave: amount > 0 && !name.trimmingCharacters(in: .whitespaces).isEmpty) {
                store.addSavingsGoal(SavingsGoal(
                    name: name.trimmingCharacters(in: .whitespaces), targetAmount: amount, currentAmount: max(0, HalalMath.amount(saved) ?? 0),
                    iconName: "calendar", colorHex: "7C3AED", deadline: date
                ))
                dismiss()
            }
        }
    }
}

struct FreeTrialsView: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var editing: FreeTrial?
    @State private var isBlocked = false

    var body: some View {
        ToolPage(title: "Free Trials") {
            HalalCard {
                CardHeader("Trials", systemImage: "bell.badge.fill") {
                    editing = FreeTrial(name: "", ends: Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date())
                }
                if store.growth.freeTrials.isEmpty {
                    Text(store.l("Add a trial when you start it. BUDget warns you two days before it charges you.")).font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(store.growth.freeTrials.sorted { $0.ends < $1.ends }) { trial in
                    Button { editing = trial } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(trial.name).font(.subheadline.bold())
                                Text("\(store.l(trial.ends < Calendar.current.startOfDay(for: Date()) ? "Ended" : "Ends")) \(trial.ends.formatted(.dateTime.day().month(.abbreviated).locale(store.activeAppLocale)))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if trial.price > 0 { Text(store.money(trial.price)).font(.subheadline.bold()) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if isBlocked { Text(store.l("Notifications are off for BUDget in iPhone Settings.")).font(.caption).foregroundStyle(H2Theme.notice) }
            }
        }
        .sheet(item: $editing) { TrialEditor(trial: $0) { askToNotify() }.h2Sheet(store) }
    }

    private func askToNotify() {
        Task {
            isBlocked = !(await NotificationAndSecurityService.requestNotificationPermission())
            await MoneyTools.refreshTrialAlerts(for: store)
        }
    }
}

private struct TrialEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var trial: FreeTrial
    var onChange: () -> Void
    @State private var price = ""

    private var exists: Bool { store.growth.freeTrials.contains { $0.id == trial.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("Name, such as a streaming app"), text: $trial.name)
                    DatePicker(store.l("Trial ends"), selection: $trial.ends, displayedComponents: .date)
                    AmountRow("Price after (optional)", text: $price)
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if exists {
                    Button(store.l("Delete"), role: .destructive) {
                        store.growth.freeTrials.removeAll { $0.id == trial.id }
                        onChange()
                        dismiss()
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Free Trial", canSave: !trial.name.trimmingCharacters(in: .whitespaces).isEmpty) {
                trial.name = trial.name.trimmingCharacters(in: .whitespaces)
                trial.price = max(0, HalalMath.amount(price) ?? 0)
                var trials = store.growth.freeTrials
                if let index = trials.firstIndex(where: { $0.id == trial.id }) { trials[index] = trial } else { trials.append(trial) }
                store.growth.freeTrials = trials
                onChange()
                dismiss()
            }
        }
        .onAppear { if trial.price > 0 { price = trial.price.plainNumber } }
    }
}
