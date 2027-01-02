import SwiftUI
import WatchKit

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
    @State private var watchPasses: [WatchPassCardPayload] = []
    @State private var selectedWatchPass: WatchPassCardPayload?
    @State private var presetCrownIndex: Double = 0
    @State private var tasbihCount: Int = 0
    @State private var clockSnap: WidgetClockSnapshot?
    @State private var featureRoute: WatchFeatureRoute? = nil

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
                    timerTasbihPage.tag(4)
                }
                .tabViewStyle(.verticalPage)
                .onChange(of: page) { _, _ in
                    WKInterfaceDevice.current().play(.click)
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .tint(accent.primary)
        .sensoryFeedback(.success, trigger: logCount)
        .onAppear {
            store.syncNow()
            refreshBridgeState()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.appOpened()
                refreshBridgeState()
            }
        }
        .onOpenURL { url in
            guard url.scheme == "budgetapp" else { return }
            let target = url.lastPathComponent.lowercased()
            switch target {
            case "log": page = 1
            case "bills": page = 2
            case "cards", "accounts": page = 3
            case "timer", "tasbih": page = 4
            case "prayer": featureRoute = .prayer
            case "weather": featureRoute = .weather
            case "clock": featureRoute = .clock
            case "planner": featureRoute = .planner
            case "goals": featureRoute = .goals
            case "pulse": featureRoute = .pulse
            case "fx": featureRoute = .fx
            case "streak": featureRoute = .streak
            case "health": featureRoute = .health
            case "life": featureRoute = .life
            case "categories": featureRoute = .categories
            case "sleepwater": featureRoute = .sleepwater
            case "work": featureRoute = .work
            case "car": featureRoute = .car
            case "security": featureRoute = .security
            case "study": featureRoute = .study
            case "passes":
                refreshBridgeState()
                featureRoute = .passes
            default: page = 0
            }
        }
        .sheet(item: $selectedWatchPass) { pass in
            WatchBarcodeSheet(pass: pass)
        }
        .sheet(item: $featureRoute) { route in
            WatchFeatureSheet(
                route: route,
                accent: accent,
                surface: surface,
                good: good,
                owed: owed,
                money: { money($0, compact: false) },
                onRefreshBridge: { refreshBridgeState() },
                onSelectPass: { pass in
                    featureRoute = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                        selectedWatchPass = pass
                    }
                },
                onOpenTimer: {
                    featureRoute = nil
                    page = 4
                }
            )
        }
    }

    private func refreshBridgeState() {
        watchPasses = WatchPassBridge.load()
        clockSnap = ClockSharedBridge.load()
        tasbihCount = BudgetSharedBridge.loadSnapshot().tasbihCount ?? 0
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
        let budHexes = BudgetSharedBridge.budPaletteHexes(styleRaw: store.budCoinStyleRaw, outfitRaw: store.buddyOutfitRaw)
        return Button { withAnimation { page = 1 } } label: {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Spacer(minLength: 0)
                    Text(now.title)
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    watchBudCoin(hexes: budHexes, size: 22)
                    Spacer(minLength: 0)
                }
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

    private func watchBudCoin(hexes: (top: String, mid: String, deep: String, darkInk: Bool), size: CGFloat) -> some View {
        let topCol = Color(hex: hexes.top) ?? Color(red: 0.96, green: 0.78, blue: 0.62)
        let midCol = Color(hex: hexes.mid) ?? Color(red: 0.78, green: 0.52, blue: 0.31)
        let deepCol = Color(hex: hexes.deep) ?? Color(red: 0.42, green: 0.21, blue: 0.08)
        let ink = hexes.darkInk ? Color(red: 0.08, green: 0.05, blue: 0.04) : .white
        return ZStack {
            Circle()
                .fill(RadialGradient(colors: [topCol, midCol, deepCol], center: UnitPoint(x: 0.32, y: 0.28), startRadius: 1, endRadius: size * 0.65))
            Circle()
                .strokeBorder(LinearGradient(colors: [topCol.opacity(0.95), deepCol], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
            Text("¢")
                .font(.system(size: size * 0.62, weight: .black, design: .rounded))
                .foregroundStyle(ink)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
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
                WKInterfaceDevice.current().play(.click)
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
                    Button {
                        WKInterfaceDevice.current().play(.click)
                        selectedCardIndex = (selectedCardIndex + 1) % cards.count
                    } label: {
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

                let presets = crownPresets
                let activeIdx = min(max(Int(presetCrownIndex.rounded()), 0), max(0, presets.count - 1))
                if !presets.isEmpty {
                    let chosen = presets[activeIdx]
                    VStack(spacing: 6) {
                        HStack {
                            Text("Crown Preset")
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(activeIdx + 1)/\(presets.count)")
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .foregroundStyle(accent.highlight)
                        }
                        HStack(spacing: 6) {
                            Button {
                                WKInterfaceDevice.current().play(.click)
                                presetCrownIndex = Double(max(0, activeIdx - 1))
                            } label: {
                                Image(systemName: "chevron.left.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)

                            Button {
                                log(title: chosen.title, amount: chosen.amount, type: .expense, categoryName: chosen.categoryName)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: chosen.icon)
                                        .foregroundStyle(accent.highlight)
                                    Text("\(chosen.title) \(inputAmount(chosen.amount))")
                                        .lineLimit(1)
                                }
                                .font(.system(.footnote, design: .rounded, weight: .heavy))
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)

                            Button {
                                WKInterfaceDevice.current().play(.click)
                                presetCrownIndex = Double(min(presets.count - 1, activeIdx + 1))
                            } label: {
                                Image(systemName: "chevron.right.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                    .background(surface, in: .rect(cornerRadius: 14))
                    .focusable(true)
                    .digitalCrownRotation(
                        $presetCrownIndex,
                        from: 0,
                        through: Double(max(0, presets.count - 1)),
                        by: 1,
                        sensitivity: .medium,
                        isContinuous: false,
                        isHapticFeedbackEnabled: true
                    )
                }
            }
            .font(.system(.headline, design: .rounded, weight: .bold))
            .padding(.horizontal, 4)
        }
    }

    private var crownPresets: [WidgetQuickEntry] {
        if !store.quickEntries.isEmpty {
            return store.quickEntries.map {
                WidgetQuickEntry(title: $0.title, amount: $0.amount, categoryName: $0.categoryName, icon: $0.icon)
            }
        }
        return [
            WidgetQuickEntry(title: "Coffee", amount: 5, categoryName: "Food & Groceries", icon: "cup.and.saucer.fill"),
            WidgetQuickEntry(title: "Lunch", amount: 15, categoryName: "Food & Groceries", icon: "fork.knife"),
            WidgetQuickEntry(title: "Transit", amount: 4, categoryName: "Transportation", icon: "tram.fill"),
            WidgetQuickEntry(title: "Groceries", amount: 45, categoryName: "Food & Groceries", icon: "cart.fill"),
            WidgetQuickEntry(title: "Gas", amount: 55, categoryName: "Transportation", icon: "fuelpump.fill")
        ]
    }

    private func step(_ change: Double, _ icon: String) -> some View {
        Button {
            WKInterfaceDevice.current().play(change > 0 ? .directionUp : .directionDown)
            withAnimation { amount = min(max(amount + change, 5), 1000) }
        } label: {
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
                    Button {
                        WKInterfaceDevice.current().play(bill.isPaidThisMonth ? .click : .success)
                        store.toggleBillPaid(bill.id)
                    } label: {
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

                if !watchPasses.isEmpty {
                    Text("Quick Passes").font(.system(.headline, design: .rounded, weight: .heavy)).padding(.top, 4)
                    ForEach(watchPasses) { pass in
                        Button {
                            WKInterfaceDevice.current().play(.click)
                            selectedWatchPass = pass
                        } label: {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(Color(hex: pass.colorHex) ?? accent.primary)
                                    .frame(width: 12, height: 12)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(pass.label)
                                        .font(.system(.footnote, design: .rounded, weight: .bold))
                                        .lineLimit(1)
                                    if !pass.issuer.isEmpty {
                                        Text(pass.issuer)
                                            .font(.system(.caption2, design: .rounded))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "barcode.viewfinder")
                                    .foregroundStyle(accent.highlight)
                            }
                            .padding(10)
                            .background(surface, in: .rect(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                }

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
                Button {
                    WKInterfaceDevice.current().play(.click)
                    store.togglePrivacyMode()
                } label: {
                    Label(store.isPrivacyMode ? "Show Amounts" : "Hide Amounts", systemImage: store.isPrivacyMode ? "eye.fill" : "eye.slash.fill")
                        .frame(maxWidth: .infinity)
                }
                .font(.system(.footnote, design: .rounded, weight: .bold))
                Text(store.syncStatus).font(.system(.caption2, design: .rounded)).foregroundStyle(.secondary).padding(.top, 4)
                Button {
                    WKInterfaceDevice.current().play(.click)
                    store.syncNow()
                    refreshBridgeState()
                } label: { Label("Sync Now", systemImage: "arrow.triangle.2.circlepath").frame(maxWidth: .infinity) }
                    .font(.system(.footnote, design: .rounded, weight: .bold))
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: - Timer & Tasbih

    private var timerTasbihPage: some View {
        ScrollView {
            VStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Timer")
                        .font(.system(.headline, design: .rounded, weight: .heavy))

                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        if let t = clockSnap?.activeTimer, t.isRunning, let end = t.endDate, end > ctx.date {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.label)
                                    .font(.system(.caption2, design: .rounded, weight: .bold))
                                    .foregroundStyle(accent.highlight)
                                Text(timerInterval: ctx.date...end, countsDown: true)
                                    .font(.system(.title2, design: .rounded, weight: .heavy))
                                    .monospacedDigit()
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(surface, in: .rect(cornerRadius: 14))
                        } else {
                            Text("Quick Start Timer")
                                .font(.system(.caption, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack(spacing: 6) {
                        watchTimerPresetButton("5m", seconds: 300)
                        watchTimerPresetButton("15m", seconds: 900)
                        watchTimerPresetButton("25m", seconds: 1500)
                    }
                }

                Divider().padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Tasbih")
                            .font(.system(.headline, design: .rounded, weight: .heavy))
                        Spacer()
                        Text("\(tasbihCount)")
                            .font(.system(.title3, design: .rounded, weight: .heavy))
                            .monospacedDigit()
                            .foregroundStyle(accent.highlight)
                    }

                    Button {
                        BudgetSharedBridge.incrementWidgetTasbih()
                        tasbihCount = BudgetSharedBridge.loadSnapshot().tasbihCount ?? (tasbihCount + 1)
                        logCount += 1
                    } label: {
                        Label("Count Dhikr (+1)", systemImage: "hands.and.sparkles.fill")
                            .font(.system(.footnote, design: .rounded, weight: .heavy))
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(10)
                .background(surface, in: .rect(cornerRadius: 16))
            }
            .padding(.horizontal, 4)
        }
    }

    private func watchTimerPresetButton(_ title: String, seconds: TimeInterval) -> some View {
        Button {
            ClockSharedBridge.startTimerFromWidget(label: "Watch \(title)", seconds: seconds)
            BudgetSharedBridge.enqueueAction(WidgetPendingAction(kind: .startQuickTimer, title: "Watch \(title)", amount: seconds))
            clockSnap = ClockSharedBridge.load()
            logCount += 1
        } label: {
            Text(title)
                .font(.system(.footnote, design: .rounded, weight: .heavy))
                .frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(.bordered)
    }
}

private struct WatchBarcodeSheet: View {
    @Environment(\.dismiss) private var dismiss
    let pass: WatchPassCardPayload

    private var estimatedPointsCash: Double? {
        guard let sec = pass.secondaryValue, !sec.isEmpty else { return nil }
        let digits = sec.filter(\.isNumber)
        guard let pts = Int(digits), pts > 0, (pass.kindRaw == nil || pass.kindRaw == "Membership & Rewards") else {
            return nil
        }
        let lower = "\(pass.label) \(pass.issuer)".lowercased()
        let cpp: Double
        if lower.contains("air miles") || lower.contains("airmiles") { cpp = 10.5 }
        else if lower.contains("aeroplan") || lower.contains("amex") || lower.contains("cobalt") || lower.contains("avion") { cpp = 1.8 }
        else if lower.contains("scene") || lower.contains("pc optimum") || lower.contains("optimum") || lower.contains("triangle") || lower.contains("canadian tire") { cpp = 1.0 }
        else if lower.contains("moi") || lower.contains("plum") || lower.contains("be well") { cpp = 0.4 }
        else if lower.contains("petro") || lower.contains("starbucks") || lower.contains("tim") { cpp = 0.7 }
        else { cpp = 0.5 }
        return (Double(pts) * cpp) / 100.0
    }

    var body: some View {
        let modules = WatchBarcodeGenerator.modules(for: pass.number, formatRaw: pass.formatRaw)
        ScrollView {
            VStack(spacing: 10) {
                Text(pass.label)
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)

                if let sec = pass.secondaryValue, !sec.isEmpty {
                    HStack(spacing: 6) {
                        Text(sec)
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                        if let cash = estimatedPointsCash, cash >= 0.5 {
                            Text("≈ \(BudgetSharedBridge.formatCurrency(cash))")
                                .font(.system(.caption2, design: .rounded, weight: .heavy))
                                .foregroundStyle(.green)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.white.opacity(0.12), in: Capsule())
                }

                if let modules, !modules.isEmpty {
                    VStack(spacing: 4) {
                        Canvas { context, size in
                            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
                            let quiet = 4
                            let totalModules = modules.count + quiet * 2
                            let barWidth = size.width / CGFloat(max(1, totalModules))
                            let barHeight = max(24, size.height - 12)
                            for (idx, isBar) in modules.enumerated() where isBar {
                                let x = CGFloat(idx + quiet) * barWidth
                                context.fill(
                                    Path(CGRect(x: x, y: 6, width: max(1, barWidth), height: barHeight)),
                                    with: .color(.black)
                                )
                            }
                        }
                        .frame(height: 74)
                        .clipShape(.rect(cornerRadius: 8))

                        Text("MAX CONTRAST SCANNER")
                            .font(.system(size: 8, weight: .black, design: .rounded))
                            .foregroundStyle(.black.opacity(0.65))
                    }
                    .padding(6)
                    .background(.white, in: .rect(cornerRadius: 12))
                }

                Text(pass.number)
                    .font(.system(.footnote, design: .monospaced, weight: .bold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)

                if let exp = pass.expiresAt {
                    Text("Exp \(exp.formatted(date: .abbreviated, time: .omitted))")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
            .padding()
        }
    }
}
private enum WatchFeatureRoute: String, Identifiable {
    case prayer, weather, clock, planner, goals, pulse, fx, streak, health, passes
    case life, categories, sleepwater, work, car, security, study
    var id: String { rawValue }

    var title: String {
        switch self {
        case .prayer: return "Prayer Times"
        case .weather: return "Weather"
        case .clock: return "World Clock"
        case .planner: return "Reminders"
        case .goals: return "Savings Goals"
        case .pulse: return "7-Day Pulse"
        case .fx: return "FX Rates"
        case .streak: return "Streak & Badges"
        case .health: return "Activity & Steps"
        case .passes: return "Passes & Points"
        case .life: return "BUDget Life Rings"
        case .categories: return "Category Budgets"
        case .sleepwater: return "Water, Sleep & Stand"
        case .work: return "Work & Mileage"
        case .car: return "My Car & Fuel"
        case .security: return "Shield & Vault"
        case .study: return "School, Lists & Notes"
        }
    }
}

private struct WatchFeatureSheet: View {
    @Environment(\.dismiss) private var dismiss
    let route: WatchFeatureRoute
    let accent: H2ThemeAccent
    let surface: Color
    let good: Color
    let owed: Color
    let money: (Double) -> String
    let onRefreshBridge: () -> Void
    let onSelectPass: (WatchPassCardPayload) -> Void
    let onOpenTimer: () -> Void

    @State private var snap: WidgetBudgetSnapshot = BudgetSharedBridge.loadSnapshot()
    @State private var planner: WidgetPlannerSnapshot? = PlannerSharedBridge.load()
    @State private var clock: WidgetClockSnapshot? = ClockSharedBridge.load()
    @State private var passes: [WatchPassCardPayload] = WatchPassBridge.load()
    @State private var baseFX: String = "CAD"
    @State private var weatherTempC: Double? = nil
    @State private var weatherFeelsC: Double? = nil
    @State private var weatherSymbol: String = "cloud.sun.fill"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(route.title)
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                    Spacer()
                }

                switch route {
                case .prayer:
                    prayerView
                case .weather:
                    weatherView
                case .clock:
                    clockView
                case .planner:
                    plannerView
                case .goals:
                    goalsView
                case .pulse:
                    pulseView
                case .fx:
                    fxView
                case .streak:
                    streakView
                case .health:
                    healthView
                case .passes:
                    passesView
                case .life:
                    lifeView
                case .categories:
                    categoriesView
                case .sleepwater:
                    sleepWaterView
                case .work:
                    workView
                case .car:
                    carView
                case .security:
                    securityView
                case .study:
                    studyView
                }

                Button("Done") { dismiss() }
                    .buttonStyle(.bordered)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 4)
        }
        .task(id: route) {
            snap = BudgetSharedBridge.loadSnapshot()
            planner = PlannerSharedBridge.load()
            clock = ClockSharedBridge.load()
            passes = WatchPassBridge.load()
            if route == .weather {
                await loadWatchWeather()
            }
        }
    }

    @ViewBuilder
    private var prayerView: some View {
        let items = loadPrayerItems()
        if let next = items.first {
            VStack(alignment: .leading, spacing: 2) {
                Text("Next: \(next.name)")
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
                    .foregroundStyle(.orange)
                Text(next.date.formatted(date: .omitted, time: .shortened))
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                Text("in \(next.date, style: .relative)")
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(surface, in: .rect(cornerRadius: 14))

            ForEach(items.prefix(5), id: \.date) { item in
                HStack {
                    Text(item.name)
                        .font(.system(.footnote, design: .rounded, weight: .bold))
                    Spacer()
                    Text(item.date.formatted(date: .omitted, time: .shortened))
                        .font(.system(.footnote, design: .rounded, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
        } else {
            Text("Enable Faith & Prayer on iPhone to sync daily prayer times.")
                .font(.system(.footnote, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }

    private func loadPrayerItems() -> [(name: String, date: Date)] {
        let defaults = UserDefaults(suiteName: BudgetSharedConstants.appGroupID)
        let now = Date()
        return (defaults?.array(forKey: BudgetSharedConstants.prayerTimesKey) as? [[String: Any]] ?? [])
            .compactMap { item in
                guard let name = item["name"] as? String,
                      let t = item["time"] as? Double else { return nil }
                return (name: name, date: Date(timeIntervalSince1970: t))
            }
            .filter { $0.date > now }
            .sorted { $0.date < $1.date }
    }

    @ViewBuilder
    private var weatherView: some View {
        let place = BudgetSharedBridge.currentWidgetWeatherPlace()
            ?? BudgetSharedBridge.savedWeatherPlaces().first
        let cached = WidgetCachedWeatherPayload.load()
        let cachedNow = cached?.hours.min(by: { abs($0.time.timeIntervalSinceNow) < abs($1.time.timeIntervalSinceNow) })
        let displayTemp = weatherTempC ?? cachedNow?.temperature
        let displayFeels = weatherFeelsC ?? cachedNow?.feels
        VStack(alignment: .leading, spacing: 4) {
            Text(place?.displayName ?? cached?.placeName ?? "Weather")
                .font(.system(.footnote, design: .rounded, weight: .heavy))
                .foregroundStyle(.cyan)
            if let temp = displayTemp {
                Text(BudgetSharedBridge.formatTemperature(temp))
                    .font(.system(.title2, design: .rounded, weight: .heavy))
                if let feels = displayFeels {
                    Text("Feels like \(BudgetSharedBridge.formatTemperature(feels))")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Checking forecast…")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(surface, in: .rect(cornerRadius: 14))
    }

    private func loadWatchWeather() async {
        guard let place = BudgetSharedBridge.currentWidgetWeatherPlace()
                ?? BudgetSharedBridge.savedWeatherPlaces().first,
              let url = URL(string: "https://api.met.no/weatherapi/locationforecast/2.0/complete?" + String(format: "lat=%.2f&lon=%.2f", locale: Locale(identifier: "en_US_POSIX"), place.latitude, place.longitude)) else { return }
        struct Reply: Decodable {
            struct Properties: Decodable { var timeseries: [Step] }
            struct Step: Decodable { var data: Values }
            struct Values: Decodable { var instant: Instant }
            struct Instant: Decodable { var details: Details }
            struct Details: Decodable { var air_temperature, wind_speed, dew_point_temperature: Double? }
            var properties: Properties
        }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("BUDget/1.0 https://github.com/elhisham-H2/BUDget", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let reply = try? JSONDecoder().decode(Reply.self, from: data),
              let first = reply.properties.timeseries.first,
              let temp = first.data.instant.details.air_temperature else { return }
        let windKmH = (first.data.instant.details.wind_speed ?? 0) * 3.6
        let dew = first.data.instant.details.dew_point_temperature
        let feels: Double = {
            if temp <= 10, windKmH >= 5 {
                let p = pow(windKmH, 0.16)
                return min(temp, 13.12 + 0.6215 * temp - 11.37 * p + 0.3965 * temp * p)
            }
            if temp >= 20, let dew {
                return max(temp, temp + 0.5555 * (6.11 * exp(5_417.753 * (1 / 273.16 - 1 / (273.15 + dew))) - 10))
            }
            return temp
        }()
        weatherTempC = temp
        weatherFeelsC = feels
    }

    @ViewBuilder
    private var clockView: some View {
        let cities = clock?.cities ?? BudgetSharedBridge.curatedClockCities()
        if let timer = clock?.activeTimer, timer.isRunning, let end = timer.endDate, end > Date() {
            VStack(alignment: .leading, spacing: 2) {
                Text(timer.label)
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(good)
                Text(timerInterval: Date()...end, countsDown: true)
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(surface, in: .rect(cornerRadius: 14))
        }
        ForEach(cities.prefix(5)) { city in
            let tz = TimeZone(identifier: city.identifier) ?? .current
            let timeStr = Date().formatted(Date.FormatStyle.dateTime.hour().minute().timeZone(tz))
            HStack {
                Text(city.name)
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                Spacer()
                Text(timeStr)
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(accent.highlight)
            }
            .padding(.vertical, 3)
        }
        Button("Open Timer & Tasbih") {
            WKInterfaceDevice.current().play(.click)
            onOpenTimer()
        }
        .buttonStyle(.borderedProminent)
    }

    @ViewBuilder
    private var plannerView: some View {
        let tasks = planner?.tasks ?? []
        if tasks.isEmpty {
            Label("All Caught Up!", systemImage: "checkmark.circle.fill")
                .font(.system(.footnote, design: .rounded, weight: .bold))
                .foregroundStyle(good)
        } else {
            ForEach(tasks.prefix(6)) { task in
                Button {
                    WKInterfaceDevice.current().play(.success)
                    PlannerSharedBridge.markCompletedFromWidget(taskId: task.id)
                    BudgetSharedBridge.enqueueAction(WidgetPendingAction(kind: .completePlannerTask, targetEntityId: task.id))
                    planner = PlannerSharedBridge.load()
                    onRefreshBridge()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "circle")
                            .foregroundStyle(accent.highlight)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(task.title)
                                .font(.system(.footnote, design: .rounded, weight: .bold))
                                .lineLimit(2)
                            if let due = task.dueDate {
                                Text(due.formatted(date: .omitted, time: .shortened))
                                    .font(.system(.caption2, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(8)
                    .background(surface, in: .rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var goalsView: some View {
        if snap.savingsGoals.isEmpty {
            Text("Add a Savings Goal in BUDget on iPhone.")
                .font(.system(.footnote, design: .rounded))
                .foregroundStyle(.secondary)
        } else {
            ForEach(snap.savingsGoals) { goal in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: goal.iconName)
                            .foregroundStyle(.mint)
                        Text(goal.name)
                            .font(.system(.footnote, design: .rounded, weight: .bold))
                            .lineLimit(1)
                        Spacer()
                        Text("\(Int(goal.progress * 100))%")
                            .font(.system(.caption2, design: .rounded, weight: .heavy))
                    }
                    ProgressView(value: goal.progress)
                        .tint(.mint)
                    HStack {
                        Text("\(money(goal.currentAmount)) / \(money(goal.targetAmount))")
                            .font(.system(.caption2, design: .rounded))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("+25") {
                            WKInterfaceDevice.current().play(.success)
                            BudgetSharedBridge.enqueueAction(WidgetPendingAction(kind: .boostSavingsGoal, amount: 25, targetEntityId: goal.id))
                            snap = BudgetSharedBridge.loadSnapshot()
                            onRefreshBridge()
                        }
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .buttonStyle(.bordered)
                    }
                }
                .padding(8)
                .background(surface, in: .rect(cornerRadius: 12))
            }
        }
    }

    @ViewBuilder
    private var pulseView: some View {
        let points = Array(snap.dailySpendSeries.suffix(7))
        let maxAmt = max(1, points.map(\.amount).max() ?? 1, snap.safeToSpendToday)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Today")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(.secondary)
                    Text(money(snap.todaySpend))
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text("Safe / Day")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(.secondary)
                    Text(money(snap.safeToSpendToday))
                        .font(.system(.footnote, design: .rounded, weight: .heavy))
                        .foregroundStyle(good)
                }
            }
            if !points.isEmpty {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(points) { pt in
                        VStack(spacing: 2) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(pt.amount > snap.safeToSpendToday ? owed : good)
                                .frame(maxWidth: .infinity)
                                .frame(height: max(6, 44 * min(1, pt.amount / maxAmt)))
                            Text(String(pt.dayLabel.prefix(1)))
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(10)
        .background(surface, in: .rect(cornerRadius: 14))
    }

    @ViewBuilder
    private var fxView: some View {
        let rates = BudgetSharedBridge.resolvedFXRatesVsCAD(from: snap)
        let targets = ["USD", "CAD", "EUR", "GBP", "OMR", "JPY"].filter { $0 != baseFX }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(["CAD", "USD", "EUR", "GBP", "OMR"], id: \.self) { code in
                    Button(code) {
                        WKInterfaceDevice.current().play(.click)
                        baseFX = code
                    }
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .buttonStyle(.bordered)
                        .tint(baseFX == code ? accent.highlight : .secondary)
                }
            }
        }
        ForEach(targets, id: \.self) { code in
            let rate = BudgetSharedBridge.convertFX(1.0, from: baseFX, to: code, ratesVsCAD: rates)
            HStack {
                Text("1 \(baseFX) → \(code)")
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                Spacer()
                Text(rate >= 10 ? String(format: "%.2f", rate) : String(format: "%.3f", rate))
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
                    .foregroundStyle(good)
            }
            .padding(8)
            .background(surface, in: .rect(cornerRadius: 12))
        }
    }

    @ViewBuilder
    private var streakView: some View {
        let streak = snap.activeStreakDays ?? 0
        let quiet = snap.noSpendDaysThisMonth ?? 0
        let earned = snap.earnedBadgesCount ?? 0
        let total = max(1, snap.totalBadgesCount ?? 8)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "flame.fill")
                    .foregroundStyle(.orange)
                Text("\(streak)-Day Streak")
                    .font(.system(.headline, design: .rounded, weight: .heavy))
            }
            Text("\(quiet) quiet no-spend days this month")
                .font(.system(.footnote, design: .rounded))
                .foregroundStyle(.secondary)
            Text("\(earned) / \(total) Badges Unlocked")
                .font(.system(.footnote, design: .rounded, weight: .bold))
                .foregroundStyle(accent.highlight)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(surface, in: .rect(cornerRadius: 14))
    }

    @ViewBuilder
    private var healthView: some View {
        let defaults = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        let saved = defaults.dictionary(forKey: "h2_widget_body_v1") ?? [:]
        let stepsPair = saved["steps"] as? [Double] ?? [0, 8000]
        let movePair = saved["move"] as? [Double] ?? [0, 400]
        let exPair = saved["exercise"] as? [Double] ?? [0, 30]
        let standPair = saved["stand"] as? [Double] ?? [0, 10]
        let steps = stepsPair.first ?? 0
        let stepsGoal = max(1, stepsPair.last ?? 8000)
        let move = movePair.first ?? 0
        let moveGoal = max(1, movePair.last ?? 400)
        let ex = exPair.first ?? 0
        let exGoal = max(1, exPair.last ?? 30)
        let stand = standPair.first ?? 0
        let standGoal = max(1, standPair.last ?? 10)
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Label("Steps", systemImage: "shoeprints.fill")
                        .font(.system(.footnote, design: .rounded, weight: .bold))
                        .foregroundStyle(good)
                    Spacer()
                    Text("\(Int(steps)) / \(Int(stepsGoal))")
                        .font(.system(.caption2, design: .rounded, weight: .heavy))
                }
                ProgressView(value: min(1, steps / stepsGoal)).tint(good)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Label("Move", systemImage: "flame.fill")
                        .font(.system(.footnote, design: .rounded, weight: .bold))
                        .foregroundStyle(.orange)
                    Spacer()
                    Text("\(Int(move)) / \(Int(moveGoal)) kcal")
                        .font(.system(.caption2, design: .rounded, weight: .heavy))
                }
                ProgressView(value: min(1, move / moveGoal)).tint(.orange)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Label("Exercise", systemImage: "figure.run")
                        .font(.system(.footnote, design: .rounded, weight: .bold))
                        .foregroundStyle(.mint)
                    Spacer()
                    Text("\(Int(ex)) / \(Int(exGoal)) min")
                        .font(.system(.caption2, design: .rounded, weight: .heavy))
                }
                ProgressView(value: min(1, ex / exGoal)).tint(.mint)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Label("Stand", systemImage: "figure.stand")
                        .font(.system(.footnote, design: .rounded, weight: .bold))
                        .foregroundStyle(.cyan)
                    Spacer()
                    Text("\(Int(stand)) / \(Int(standGoal)) h")
                        .font(.system(.caption2, design: .rounded, weight: .heavy))
                }
                ProgressView(value: min(1, stand / standGoal)).tint(.cyan)
            }
        }
        .padding(10)
        .background(surface, in: .rect(cornerRadius: 14))
    }

    @ViewBuilder
    private var passesView: some View {
        if passes.isEmpty {
            Text("Pin passes with ★ in BUDget on iPhone to view them offline on Apple Watch.")
                .font(.system(.footnote, design: .rounded))
                .foregroundStyle(.secondary)
        } else {
            ForEach(passes) { pass in
                Button {
                    WKInterfaceDevice.current().play(.click)
                    onSelectPass(pass)
                } label: {
                    HStack(spacing: 8) {
                        Text(pass.customEmoji?.isEmpty == false ? (pass.customEmoji ?? "🎟️") : "🎟️")
                        VStack(alignment: .leading, spacing: 1) {
                            Text(pass.label)
                                .font(.system(.footnote, design: .rounded, weight: .bold))
                                .lineLimit(1)
                            if let sec = pass.secondaryValue, !sec.isEmpty {
                                Text(sec)
                                    .font(.system(.caption2, design: .rounded))
                                    .foregroundStyle(accent.highlight)
                            }
                        }
                        Spacer()
                        Image(systemName: "barcode.viewfinder")
                            .foregroundStyle(.secondary)
                    }
                    .padding(8)
                    .background(surface, in: .rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var lifeView: some View {
        let budgetFrac = snap.totalBudgetLimit > 0 ? max(0, min(1, snap.remainingBudget / snap.totalBudgetLimit)) : 0
        let defaults = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        let bodyDict = defaults.dictionary(forKey: "h2_widget_body_v1") ?? [:]
        let stepsPair = bodyDict["steps"] as? [Double] ?? [0, 8000]
        let stepsFrac = min(1, max(0, (stepsPair.first ?? 0) / max(1, stepsPair.last ?? 8000)))
        let plannerOpen = planner?.openCount ?? 0

        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("Budget Left")
                        .font(.system(.footnote, design: .rounded, weight: .bold))
                    Spacer()
                    Text("\(Int(budgetFrac * 100))%")
                        .font(.system(.caption2, design: .rounded, weight: .heavy))
                        .foregroundStyle(accent.highlight)
                }
                ProgressView(value: budgetFrac).tint(accent.primary)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("Steps Goal")
                        .font(.system(.footnote, design: .rounded, weight: .bold))
                    Spacer()
                    Text("\(Int(stepsFrac * 100))%")
                        .font(.system(.caption2, design: .rounded, weight: .heavy))
                        .foregroundStyle(.cyan)
                }
                ProgressView(value: stepsFrac).tint(.cyan)
            }
            HStack {
                Text("Open Tasks")
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                Spacer()
                Text("\(plannerOpen)")
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
                    .foregroundStyle(.orange)
            }
        }
        .padding(10)
        .background(surface, in: .rect(cornerRadius: 14))
    }

    @ViewBuilder
    private var categoriesView: some View {
        if snap.categories.isEmpty {
            Text("Add category budgets on iPhone.")
                .font(.system(.footnote, design: .rounded))
                .foregroundStyle(.secondary)
        } else {
            ForEach(snap.categories.sorted { $0.budgetLimit > $1.budgetLimit }.prefix(6)) { cat in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Image(systemName: cat.iconName)
                            .foregroundStyle(cat.color)
                        Text(cat.name)
                            .font(.system(.footnote, design: .rounded, weight: .bold))
                            .lineLimit(1)
                        Spacer()
                        Text("\(Int(cat.progress * 100))%")
                            .font(.system(.caption2, design: .rounded, weight: .heavy))
                    }
                    ProgressView(value: cat.progress).tint(cat.color)
                    Text("\(money(max(0, cat.remaining))) left")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .padding(8)
                .background(surface, in: .rect(cornerRadius: 12))
            }
        }
    }

    @ViewBuilder
    private var sleepWaterView: some View {
        let defaults = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        let saved = defaults.dictionary(forKey: "h2_widget_body_v1") ?? [:]
        let waterPair = saved["water"] as? [Double] ?? [0, 2500]
        let sleepPair = saved["sleep"] as? [Double] ?? [0, 8.0]
        let standPair = saved["stand"] as? [Double] ?? [0, 12]
        let waterVal = waterPair.first ?? 0
        let waterGoal = max(1, waterPair.last ?? 2500)
        let sleepVal = sleepPair.first ?? 0
        let sleepGoal = max(1, sleepPair.last ?? 8.0)
        let standVal = standPair.first ?? 0
        let standGoal = max(1, standPair.last ?? 12)

        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Label("Water", systemImage: "drop.fill").foregroundStyle(.cyan)
                    Spacer()
                    Text(BudgetSharedBridge.formatWater(waterVal, compact: true))
                }
                .font(.system(.footnote, design: .rounded, weight: .bold))
                ProgressView(value: min(1, waterVal / waterGoal)).tint(.cyan)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Label("Sleep", systemImage: "bed.double.fill").foregroundStyle(.indigo)
                    Spacer()
                    Text(String(format: "%.1f / %.0fh", sleepVal, sleepGoal))
                }
                .font(.system(.footnote, design: .rounded, weight: .bold))
                ProgressView(value: min(1, sleepVal / sleepGoal)).tint(.indigo)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Label("Stand", systemImage: "figure.stand").foregroundStyle(.mint)
                    Spacer()
                    Text("\(Int(standVal)) / \(Int(standGoal))h")
                }
                .font(.system(.footnote, design: .rounded, weight: .bold))
                ProgressView(value: min(1, standVal / standGoal)).tint(.mint)
            }
        }
        .padding(10)
        .background(surface, in: .rect(cornerRadius: 14))
    }

    @ViewBuilder
    private var workView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("YTD Earnings")
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                Spacer()
                Text(money(snap.workYTDEarnings ?? 0))
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
                    .foregroundStyle(good)
            }
            HStack {
                Text("Tax Reserve")
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                Spacer()
                Text(money(snap.workTaxReserve ?? 0))
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
                    .foregroundStyle(.orange)
            }
            HStack {
                Text("Mileage")
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                Spacer()
                Text("\(Int((snap.workKmDriven ?? 0).rounded())) km")
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
                    .foregroundStyle(.cyan)
            }
        }
        .padding(10)
        .background(surface, in: .rect(cornerRadius: 14))
    }

    @ViewBuilder
    private var carView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Last Fuel", systemImage: "fuelpump.fill")
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                    .foregroundStyle(.orange)
                Spacer()
                Text(money(snap.carLastFuelSpend ?? 0))
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
            }
            Text(snap.carNextServiceText ?? "No upcoming service alert")
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(surface, in: .rect(cornerRadius: 14))
    }

    @ViewBuilder
    private var securityView: some View {
        let on = snap.vpnShieldActive ?? false
        let score = snap.passwordHealthScore ?? 0
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(on ? "Shield Active" : "Shield Paused", systemImage: on ? "checkmark.shield.fill" : "shield")
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
                    .foregroundStyle(on ? good : .orange)
                Spacer()
            }
            HStack {
                Text("Password Score")
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                Spacer()
                Text("\(score)%")
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
                    .foregroundStyle(accent.highlight)
            }
            HStack {
                Text("Vault Items")
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                Spacer()
                Text("\(snap.vaultItemCount ?? 0)")
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
            }
        }
        .padding(10)
        .background(surface, in: .rect(cornerRadius: 14))
    }

    @ViewBuilder
    private var studyView: some View {
        let defaults = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        let lists = defaults.array(forKey: "h2_widget_lists_v1") as? [[String: Any]] ?? []
        let classesDict = defaults.dictionary(forKey: "h2_widget_classes_v1") ?? [:]
        let weekClasses = classesDict["week"] as? [[String: Any]] ?? []
        let notes = NotesSharedBridge.load()

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Classes", systemImage: "graduationcap.fill").foregroundStyle(.cyan)
                Spacer()
                Text("\(weekClasses.count)")
            }
            .font(.system(.footnote, design: .rounded, weight: .bold))
            HStack {
                Label("List Items", systemImage: "checklist").foregroundStyle(.orange)
                Spacer()
                Text("\(lists.count)")
            }
            .font(.system(.footnote, design: .rounded, weight: .bold))
            HStack {
                Label("Notes", systemImage: "note.text").foregroundStyle(accent.highlight)
                Spacer()
                Text("\(notes?.totalCount ?? 0)")
            }
            .font(.system(.footnote, design: .rounded, weight: .bold))
            if let pinned = notes?.pinnedTitle, !pinned.isEmpty {
                Text("Pinned: \(pinned)")
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(10)
        .background(surface, in: .rect(cornerRadius: 14))
    }
}

private extension Date.FormatStyle.DateStyle {
    static var unusedWatchPlaceholder: Void { () }
}

private extension Date.FormatStyle {
    func timeZone(_ tz: TimeZone) -> Date.FormatStyle {
        var copy = self
        copy.timeZone = tz
        return copy
    }
}

