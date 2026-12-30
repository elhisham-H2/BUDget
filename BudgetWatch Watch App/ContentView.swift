import SwiftUI

extension H2ThemeAccent {
    /// Buddy in the colour that was picked on the iPhone.
    var buddy: String {
        switch self {
        case .royalPurple: return "BuddyClassic"
        case .amethystNeon: return "BuddyAmethyst"
        case .midnightViolet: return "BuddyMidnight"
        case .emeraldObsidian: return "BuddyEmerald"
        case .teal: return "BuddyTeal"
        case .ocean: return "BuddyOcean"
        case .rose: return "BuddyRose"
        case .ruby: return "BuddyRuby"
        case .sunset: return "BuddySunset"
        case .gold: return "BuddyGold"
        case .plainBlack, .plainWhite: return "BuddyBlack"
        }
    }
}

/// Four short pages: today, log, bills & cards. Turn the crown or swipe to move between them.
struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var store: WatchFinanceStore
    @State private var page = 0
    @State private var amount: Double = 20
    @State private var selectedCardIndex = 0
    @State private var logged: String?
    @State private var logCount = 0

    private var accent: H2ThemeAccent { store.activeAccent }
    /// The boxes take their colour from the theme picked on the iPhone.
    private var surface: Color { accent.primary.opacity(0.22) }
    private let good = Color(red: 0.55, green: 0.94, blue: 0.69)
    private let owed = Color(red: 0.96, green: 0.68, blue: 0.38)

    private func money(_ value: Double, compact: Bool = false) -> String {
        if store.isPrivacyMode { return "••••" }
        return value.watchCurrency(localeIdentifier: store.localeIdentifier, compact: compact)
    }

    private func inputAmount(_ value: Double) -> String {
        value.watchCurrency(localeIdentifier: store.localeIdentifier, compact: true)
    }

    var body: some View {
        Group {
            if store.activeProfile == nil {
                emptyWatchState
            } else {
                TabView(selection: $page) {
                    todayPage.tag(0)
                    logPage.tag(1)
                    billsPage.tag(2)
                    cardsPage.tag(3)
                }
                .tabViewStyle(.verticalPage)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .tint(accent.primary)
        .sensoryFeedback(.success, trigger: logCount)
        .onAppear { store.syncNow() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.appOpened() }
        }
    }

    private var emptyWatchState: some View {
        ScrollView {
            VStack(spacing: 10) {
                LivingBuddy(picture: Image(accent.buddy)).frame(height: 84)
                Text("Open BUDget on your iPhone")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .multilineTextAlignment(.center)
                Button("Try Again") { store.syncNow() }
                    .buttonStyle(.borderedProminent)
            }
            .padding()
        }
    }

    // MARK: - Today

    /// Never more than what's really there.
    private var spendable: Double {
        let hasCards = store.activeBundle?.cards.isEmpty == false
        return hasCards ? max(0, min(store.safeToSpendToday, store.moneyLeft)) : store.safeToSpendToday
    }

    /// One thing at a time, like on the iPhone.
    private var now: (place: BuddyPlace, title: String, note: String) {
        let hour = Calendar.current.component(.hour, from: Date()), day = Calendar.current.component(.day, from: Date())
        if hour >= 22 || hour < 4 { return (.night, "Good night", "\(money(spendable > 0 ? spendable : store.moneyLeft, compact: true)) left") }
        if let bill = store.nextBills.first(where: { !$0.isPaidThisMonth && (0...1).contains($0.dayOfMonth - day) }) {
            return (.bill, bill.name, "\(money(bill.netAmount, compact: true)) \(bill.dayOfMonth == day ? "today" : "tomorrow")")
        }
        if spendable > 0 { return (.money, money(spendable, compact: spendable >= 1000), "to spend today") }
        return (store.budgetProgress >= 1 ? .slow : .money, money(store.moneyLeft, compact: abs(store.moneyLeft) >= 1000), "money left")
    }

    private var isPlain: Bool { accent == .plainBlack || accent == .plainWhite }

    private var todayPage: some View {
        let now = now
        return Button { withAnimation { page = 1 } } label: {
            VStack(spacing: 0) {
                Text(now.title)
                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(now.note)
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                BuddySceneView(
                    place: now.place,
                    picture: Image(accent.buddy),
                    globe: isPlain ? now.place.tint : accent.highlight.mix(with: .white, by: 0.45),
                    ground: isPlain ? Color(white: 0.1) : accent.deepTint,
                    growth: BuddyGrowth.stage(left: store.moneyLeft, monthly: store.totalMonthlyBudgetLimit)
                )
                .frame(maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .ignoresSafeArea(edges: .bottom)
        .accessibilityLabel("\(now.title), \(now.note)")
        .accessibilityHint("Opens the page to log spending")
    }

    /// The numbers behind the first page.
    private var moneyLines: some View {
        VStack(spacing: 0) {
            line("Money left", money(store.moneyLeft))
            if store.activeBundle?.cards.isEmpty == false {
                line("After debt", money(store.moneyAfterDebt), tint: store.moneyAfterDebt < 0 ? owed : .white)
            }
            line("In", money(store.thisMonthIncome), tint: good)
            line("Out", money(store.thisMonthExpenses))
        }
    }

    @ViewBuilder private var accountSwitch: some View {
        if store.profiles.count > 1, let profile = store.activeProfile {
            Button {
                if let i = store.profiles.firstIndex(where: { $0.id == profile.id }) {
                    store.switchAccount(to: store.profiles[(i + 1) % store.profiles.count].id)
                }
            } label: {
                Label("\(profile.avatarEmoji) \(profile.displayName)", systemImage: "arrow.left.arrow.right")
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                    .lineLimit(1)
            }
            .buttonStyle(.bordered)
            .accessibilityHint("Switches to your next account")
        }
    }

    private func line(_ title: LocalizedStringKey, _ value: String, tint: Color = .white) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 6)
            Text(value).fontWeight(.bold).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.7)
        }
        .font(.system(.body, design: .rounded))
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Log

    private var logPage: some View {
        ScrollView {
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    step(-5, "minus")
                    Text(inputAmount(amount))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity)
                        .contentTransition(.numericText())
                    step(5, "plus")
                }

                Button { log(title: "Watch Spend", amount: amount, type: .expense) } label: {
                    Text("I Spent It").frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.borderedProminent)

                Button { log(title: "Watch Deposit", amount: amount, type: .income) } label: {
                    Text("I Got Paid").frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.bordered)

                if let logged {
                    Label(logged, systemImage: "checkmark.circle.fill")
                        .font(.system(.footnote, design: .rounded, weight: .bold))
                        .foregroundStyle(good)
                }

                let cards = store.activeBundle?.cards ?? []
                if !cards.isEmpty {
                    let card = cards[min(selectedCardIndex, cards.count - 1)]
                    Button { selectedCardIndex = (selectedCardIndex + 1) % cards.count } label: {
                        HStack {
                            Image(systemName: "creditcard.fill")
                            Text(card.nickname).lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.secondary)
                        }
                        .font(.system(.footnote, design: .rounded, weight: .bold))
                    }
                    .accessibilityHint("Picks your next card")
                }

                ForEach(store.quickEntries.prefix(4), id: \.self) { entry in
                    Button { log(title: entry.title, amount: entry.amount, type: .expense, categoryName: entry.categoryName) } label: {
                        HStack {
                            Image(systemName: entry.icon).foregroundStyle(accent.highlight).frame(width: 24)
                            Text(entry.title).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(inputAmount(entry.amount)).fontWeight(.heavy)
                        }
                        .font(.system(.body, design: .rounded, weight: .semibold))
                    }
                }
            }
            .font(.system(.headline, design: .rounded, weight: .bold))
            .padding(.horizontal, 4)
        }
    }

    private func step(_ change: Double, _ icon: String) -> some View {
        Button { withAnimation { amount = min(max(amount + change, 5), 1000) } } label: {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .heavy))
                .frame(width: 44, height: 44)
                .background(surface, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(change > 0 ? "5 more" : "5 less")
    }

    private func log(title: String, amount: Double, type: TransactionType, categoryName: String? = nil) {
        let cards = store.activeBundle?.cards ?? []
        let cardId = cards.isEmpty ? nil : cards[min(selectedCardIndex, cards.count - 1)].id
        store.logQuickTransaction(title: title, amount: amount, type: type, cardId: cardId, categoryName: categoryName)
        logged = "Logged \(money(amount, compact: true))"
        logCount += 1
    }

    // MARK: - Bills

    private var billsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Next Bills").font(.system(.headline, design: .rounded, weight: .heavy))
                if store.nextBills.isEmpty {
                    Text("No bills to pay.").font(.system(.body, design: .rounded)).foregroundStyle(.secondary)
                }
                ForEach(store.nextBills.prefix(5)) { bill in
                    Button { store.toggleBillPaid(bill.id) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: bill.isPaidThisMonth ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(bill.isPaidThisMonth ? good : accent.highlight)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(bill.name).font(.system(.body, design: .rounded, weight: .bold)).lineLimit(1)
                                Text("\(money(bill.netAmount, compact: true)), day \(bill.dayOfMonth)")
                                    .font(.system(.footnote, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .accessibilityHint(bill.isPaidThisMonth ? "Marks it as not paid" : "Marks it as paid")
                }

                let recent = store.recentTransactions
                if !recent.isEmpty {
                    Text("Recent").font(.system(.headline, design: .rounded, weight: .heavy)).padding(.top, 6)
                    ForEach(recent) { tx in
                        HStack {
                            Text(tx.title).lineLimit(1)
                            Spacer(minLength: 6)
                            Text("\(tx.type == .income ? "+" : "−")\(money(tx.amount, compact: true))")
                                .fontWeight(.bold)
                                .foregroundStyle(tx.type == .income ? good : .white)
                        }
                        .font(.system(.footnote, design: .rounded, weight: .semibold))
                        .padding(.vertical, 2)
                        .accessibilityElement(children: .combine)
                    }
                }
                let topCategories = store.topCategories.prefix(3)
                if !topCategories.isEmpty {
                    Text("Budget Pace").font(.system(.headline, design: .rounded, weight: .heavy)).padding(.top, 6)
                    ForEach(topCategories) { cat in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: cat.iconName)
                                    .foregroundStyle(Color(hex: cat.colorHex) ?? accent.highlight)
                                Text(cat.name).lineLimit(1)
                                Spacer(minLength: 4)
                                Text("\(Int(cat.progress * 100))%")
                                    .fontWeight(.bold)
                                    .foregroundStyle(cat.progress >= 0.9 ? owed : .secondary)
                            }
                            .font(.system(.caption, design: .rounded, weight: .semibold))
                            ProgressView(value: cat.progress)
                                .tint(cat.progress >= 0.9 ? owed : (Color(hex: cat.colorHex) ?? accent.primary))
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: - Cards

    private var cardsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if store.totalMonthlyBudgetLimit > 0 {
                    HStack(spacing: 10) {
                        Gauge(value: store.budgetProgress) {
                            EmptyView()
                        } currentValueLabel: {
                            Text("\(Int(store.budgetProgress * 100))%")
                                .font(.system(.caption2, design: .rounded, weight: .heavy))
                        }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(store.budgetProgress >= 0.9 ? owed : accent.highlight)

                        VStack(alignment: .leading, spacing: 1) {
                            Text("Monthly Plan")
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .foregroundStyle(.secondary)
                            Text("\(money(store.remainingBudget, compact: true)) left")
                                .font(.system(.footnote, design: .rounded, weight: .heavy))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(surface, in: .rect(cornerRadius: 16))
                }

                Text("Money").font(.system(.headline, design: .rounded, weight: .heavy))
                moneyLines
                Text("Cards").font(.system(.headline, design: .rounded, weight: .heavy)).padding(.top, 4)
                if store.activeBundle?.cards.isEmpty != false {
                    Text("Add your cards in BUDget on your iPhone.").font(.system(.body, design: .rounded)).foregroundStyle(.secondary)
                }
                ForEach(store.activeBundle?.cards ?? []) { card in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.nickname).font(.system(.footnote, design: .rounded, weight: .bold)).lineLimit(1)
                        Text(money(card.available))
                            .font(.system(.title3, design: .rounded, weight: .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text("available ••\(card.last4)").font(.system(.caption2, design: .rounded)).opacity(0.85)
                    }
                    .foregroundStyle(.white)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: card.colorStartHex) ?? accent.primary, in: .rect(cornerRadius: 18))
                    .accessibilityElement(children: .combine)
                }

                accountSwitch
                Button { store.togglePrivacyMode() } label: {
                    Label(store.isPrivacyMode ? "Show Amounts" : "Hide Amounts", systemImage: store.isPrivacyMode ? "eye.fill" : "eye.slash.fill")
                        .frame(maxWidth: .infinity)
                }
                .font(.system(.footnote, design: .rounded, weight: .bold))
                Text(store.syncStatus).font(.system(.caption2, design: .rounded)).foregroundStyle(.secondary).padding(.top, 4)
                Button { store.syncNow() } label: { Label("Sync Now", systemImage: "arrow.triangle.2.circlepath").frame(maxWidth: .infinity) }
                    .font(.system(.footnote, design: .rounded, weight: .bold))
            }
            .padding(.horizontal, 4)
        }
    }
}
