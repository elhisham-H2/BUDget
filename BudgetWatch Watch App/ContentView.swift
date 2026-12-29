import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var store: WatchFinanceStore
    @State private var customAmount: Double = 20.0
    @State private var selectedCardIndex: Int = 0
    @State private var justLoggedLabel: String? = nil

    private var accent: H2ThemeAccent { store.activeAccent }
    /// The boxes take their colour from the theme picked on the iPhone.
    private var surface: Color { accent.primary.opacity(0.18) }

    var body: some View {
        ZStack {
            RadialGradient(
                colors: [accent.primary.opacity(0.32), H2Theme.obsidianBlack],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 190
            )
            .ignoresSafeArea()

            if store.activeProfile == nil {
                emptyWatchState
            } else {
                TabView {
                    pulsePage
                    quickLogPage
                    cardsPage
                    billsAndActivityPage
                }
                .tabViewStyle(.verticalPage)
            }
        }
        .tint(accent.primary)
        .onAppear { store.syncNow() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.appOpened() }
        }
    }

    private var emptyWatchState: some View {
        ScrollView {
            VStack(spacing: 10) {
                Image(systemName: "iphone.and.arrow.forward")
                    .font(.title2)
                    .foregroundStyle(accent.highlight)

                Text("BUDget")
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .foregroundStyle(.white)

                Text("Open BUDget on your iPhone")
                    .font(.system(.caption, design: .rounded, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Button {
                    store.syncNow()
                } label: {
                    Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption2.bold())
                }
                .buttonStyle(.borderedProminent)
                .tint(accent.primary)
            }
            .padding()
        }
    }

    // MARK: - Page 1: Obsidian Pulse & Gauge

    private var pulsePage: some View {
        ScrollView {
            VStack(spacing: 10) {
                if let profile = store.activeProfile {
                    Button {
                        if let currentIdx = store.profiles.firstIndex(where: { $0.id == profile.id }),
                           store.profiles.count > 1 {
                            let nextIdx = (currentIdx + 1) % store.profiles.count
                            store.switchAccount(to: store.profiles[nextIdx].id)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(profile.avatarEmoji)
                            Text(profile.displayName)
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .lineLimit(1)
                            if store.profiles.count > 1 {
                                Image(systemName: "arrow.2.circlepath")
                                    .font(.system(size: 8))
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(accent.primary.opacity(0.28)))
                    }
                    .buttonStyle(.plain)
                }

                VStack(spacing: 1) {
                    Text("MONEY LEFT")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(accent.highlight)
                    Text(store.moneyLeft.watchCurrency(localeIdentifier: store.localeIdentifier))
                        .font(.system(.title2, design: .rounded, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if store.activeBundle?.cards.isEmpty == false {
                        Text("After debt: \(store.moneyAfterDebt.watchCurrency(localeIdentifier: store.localeIdentifier))")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(store.moneyAfterDebt < 0 ? .orange : .white)
                    }
                }

                Gauge(value: store.budgetProgress) {
                    Text("USED")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                } currentValueLabel: {
                    Text("\(Int(store.budgetProgress * 100))%")
                        .font(.system(.caption, design: .rounded, weight: .heavy))
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(store.budgetProgress >= 0.9 ? .orange : accent.highlight)

                VStack(spacing: 2) {
                    Text("SAFE TODAY")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(accent.highlight)
                    Text(store.safeToSpendToday.watchCurrency(localeIdentifier: store.localeIdentifier))
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                        .foregroundStyle(.white)
                }

                if let latest = store.latestTransaction {
                    HStack {
                        Text(latest.title).lineLimit(1)
                        Spacer(minLength: 4)
                        Text((latest.type == .income ? "+" : "−") + latest.amount.watchCurrency(localeIdentifier: store.localeIdentifier, compact: true))
                            .foregroundStyle(latest.type == .income ? .green : .white)
                    }
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                }

                HStack(spacing: 6) {
                    metricPill(title: "IN", value: store.thisMonthIncome.watchCurrency(localeIdentifier: store.localeIdentifier, compact: true), color: .green)
                    metricPill(title: "OUT", value: store.thisMonthExpenses.watchCurrency(localeIdentifier: store.localeIdentifier, compact: true), color: accent.highlight)
                }
            }
            .padding(.horizontal, 6)
        }
    }

    private func metricPill(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 8, weight: .bold, design: .rounded))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(accent.primary.opacity(0.35), lineWidth: 1)
                )
        )
    }

    // MARK: - Page 2: 1-Tap Quick Log & Crown Amount

    private var quickLogPage: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("QUICK APPLE PAY")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(accent.highlight)

                let cards = store.activeBundle?.cards ?? []
                if !cards.isEmpty {
                    let safeIdx = min(selectedCardIndex, cards.count - 1)
                    let card = cards[safeIdx]
                    Button {
                        selectedCardIndex = (selectedCardIndex + 1) % cards.count
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "creditcard.fill")
                            Text("\(card.nickname) ••\(card.last4)")
                                .lineLimit(1)
                        }
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(surface))
                    }
                    .buttonStyle(.plain)
                }

                if store.quickEntries.isEmpty {
                    Text("Your buttons come from what you buy most, or set them in BUDget on iPhone.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        ForEach(store.quickEntries.prefix(4), id: \.self) { quickTile($0) }
                    }
                }

                VStack(spacing: 4) {
                    Text(customAmount.watchCurrency(localeIdentifier: store.localeIdentifier, compact: true))
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                        .foregroundStyle(accent.highlight)
                        .focusable()
                        .digitalCrownRotation($customAmount, from: 5, through: 500, by: 5, sensitivity: .medium)

                    HStack(spacing: 6) {
                        Button("-Log") {
                            log(title: "Watch Spend", amount: customAmount, type: .expense)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accent.primary)

                        Button("+In") {
                            log(title: "Watch Deposit", amount: customAmount, type: .income)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                    }
                    .font(.caption2.bold())
                }
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 12).fill(surface))

                if let justLoggedLabel {
                    Text(justLoggedLabel)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.green)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func quickTile(_ entry: WatchQuickEntry) -> some View {
        Button {
            log(title: entry.title, amount: entry.amount, type: .expense, categoryName: entry.categoryName)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: entry.icon)
                    .font(.caption)
                    .foregroundStyle(accent.highlight)
                Text(entry.title)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .lineLimit(1)
                Text(entry.amount.watchCurrency(localeIdentifier: store.localeIdentifier, compact: true))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(surface)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent.primary.opacity(0.35), lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    private func log(title: String, amount: Double, type: TransactionType, categoryName: String? = nil) {
        let cards = store.activeBundle?.cards ?? []
        let cardId = cards.isEmpty ? nil : cards[min(selectedCardIndex, cards.count - 1)].id
        store.logQuickTransaction(title: title, amount: amount, type: type, cardId: cardId, categoryName: categoryName)
        justLoggedLabel = "Logged \(title)!"
    }

    // MARK: - Page 3: Wallet Cards

    private var cardsPage: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("WALLET & APPLE PAY")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(accent.highlight)

                ForEach(store.activeBundle?.cards ?? []) { card in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(card.nickname)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .lineLimit(1)
                            Spacer()
                            if card.isApplePayLinked {
                                Image(systemName: "applelogo")
                                    .font(.caption2)
                            }
                        }
                        Text(card.currentBalance.watchCurrency(localeIdentifier: store.localeIdentifier))
                            .font(.system(.callout, design: .rounded, weight: .heavy))
                            .foregroundStyle(.white)
                        Text("\(card.network.rawValue) ••\(card.last4)")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(hex: card.colorStartHex) ?? accent.primary,
                                        Color(hex: card.colorEndHex) ?? surface
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                }
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: - Page 4: Bills & Sync

    private var billsAndActivityPage: some View {
        ScrollView {
            VStack(spacing: 8) {
                HStack {
                    Text("BILLS & SYNC")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(accent.highlight)
                    Spacer()
                    Button {
                        store.syncNow()
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.caption2)
                            // A bigger spot to tap, clear of the page dots.
                            .frame(width: 32, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Sync now")
                    .padding(.trailing, 14)
                }

                Text(store.syncStatus)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)

                ForEach(store.nextBills.prefix(5)) { bill in
                    Button {
                        store.toggleBillPaid(bill.id)
                    } label: {
                        HStack {
                            Image(systemName: bill.isPaidThisMonth ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(bill.isPaidThisMonth ? .green : accent.highlight)
                            VStack(alignment: .leading) {
                                Text(bill.name)
                                    .font(.system(size: 11, weight: .bold))
                                    .lineLimit(1)
                                Text("Day \(bill.dayOfMonth)")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(bill.netAmount.watchCurrency(localeIdentifier: store.localeIdentifier, compact: true))
                                .font(.system(size: 11, weight: .heavy))
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 10).fill(surface))
                    }
                    .buttonStyle(.plain)
                }

                let txs = store.recentTransactions
                if !txs.isEmpty {
                    Text("RECENT")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                    ForEach(txs) { tx in
                        HStack {
                            Text(tx.title)
                                .font(.system(size: 10, weight: .semibold))
                                .lineLimit(1)
                            Spacer()
                            Text("\(tx.type == .income ? "+" : "-")\(tx.amount.watchCurrency(localeIdentifier: store.localeIdentifier, compact: true))")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(tx.type == .income ? .green : .white)
                        }
                        .padding(.horizontal, 6)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
    }
}
