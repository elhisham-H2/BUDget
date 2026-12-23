import SwiftUI
import Charts

struct ContentView: View {
    @EnvironmentObject private var store: TVFinanceStore

    private var accent: H2ThemeAccent { store.activeAccent }

    var body: some View {
        ZStack {
            H2Theme.obsidianBlack.ignoresSafeArea()

            RadialGradient(
                colors: [accent.primary.opacity(0.28), accent.deepTint.opacity(0.10), .clear],
                center: .topTrailing,
                startRadius: 40,
                endRadius: 850
            )
            .ignoresSafeArea()

            ScrollView {
                if store.activeProfile == nil {
                    emptyTVState
                        .padding(.horizontal, 60)
                        .padding(.vertical, 48)
                } else {
                    VStack(alignment: .leading, spacing: 36) {
                        topHeaderBar
                        heroKpiGrid
                        velocityAndBillsRow
                        walletCardsDeck
                        if !(store.activeProfile?.role.isKidMode ?? false) {
                            familyAndGoalsRow
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.vertical, 48)
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(accent.primary)
        .onAppear { store.pullRemoteSync() }
    }

    private var emptyTVState: some View {
        VStack(spacing: 28) {
            Image(systemName: "iphone.gen3")
                .font(.system(size: 72, weight: .semibold))
                .foregroundStyle(accent.highlight)

            Text("BUDget • LIVING ROOM BOARD (BUDDY H²)")
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundStyle(accent.highlight)
                .kerning(1.8)

            Text("Set up BUDget on your iPhone")
                .font(.system(size: 46, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)

            Text("Create an account on your iPhone, iPad, or Mac and enable iCloud to view your live dashboard, bills, and goals here.")
                .font(.system(size: 24, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 780)

            Button {
                store.pullRemoteSync()
            } label: {
                Label("Check iCloud Sync", systemImage: "arrow.triangle.2.circlepath")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.card)
        }
        .frame(maxWidth: .infinity)
        .padding(56)
        .background(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(H2Theme.obsidianSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .stroke(accent.highlight.opacity(0.35), lineWidth: 1.5)
                )
        )
    }

    // MARK: - Header Bar

    private var topHeaderBar: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                Text("BUDget • LIVING ROOM BOARD (BUDDY H²)")
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .foregroundStyle(accent.highlight)
                    .kerning(1.8)
                Text(store.syncStatus)
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 14) {
                ForEach(store.profiles) { profile in
                    Button {
                        store.switchAccount(to: profile.id)
                    } label: {
                        HStack(spacing: 8) {
                            Text(profile.avatarEmoji)
                            Text(profile.displayName)
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(
                            Capsule().fill(
                                profile.id == store.activeProfile?.id
                                    ? accent.primary
                                    : H2Theme.obsidianSurface
                            )
                        )
                    }
                    .buttonStyle(.card)
                }

                Button {
                    store.isPrivacyMode.toggle()
                } label: {
                    Label(store.isPrivacyMode ? "Hidden" : "Privacy", systemImage: store.isPrivacyMode ? "eye.slash.fill" : "eye.fill")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.card)

                Button {
                    store.pullRemoteSync()
                } label: {
                    Label("Sync", systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.card)
            }
        }
    }

    // MARK: - Hero KPIs

    private var heroKpiGrid: some View {
        HStack(spacing: 24) {
            kpiCard(
                title: "NET BALANCE",
                value: store.netBalance.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode),
                subtitle: "Monthly Income vs Actual Outflow",
                highlight: .green
            )

            kpiCard(
                title: "SAFE TO SPEND TODAY",
                value: store.safeToSpendToday.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode),
                subtitle: "Daily Pace Allowance Remaining",
                highlight: accent.highlight
            )

            if !(store.activeProfile?.role.isKidMode ?? false) {
                kpiCard(
                    title: "TOTAL NET WORTH",
                    value: store.netWorth.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode),
                    subtitle: "Savings & Assets minus Debts",
                    highlight: store.netWorth >= 0 ? .green : .orange
                )
            }
        }
    }

    private func kpiCard(title: String, value: String, subtitle: String, highlight: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(accent.highlight)
                .kerning(1.2)
            Text(value)
                .font(.system(size: 46, weight: .heavy, design: .rounded))
                .foregroundStyle(highlight)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(subtitle)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(28)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(H2Theme.obsidianSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .stroke(accent.highlight.opacity(0.35), lineWidth: 1.5)
                )
        )
    }

    // MARK: - 7-Day Velocity + Upcoming Bills

    private var velocityAndBillsRow: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 16) {
                Text("7-DAY SPENDING VELOCITY")
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .foregroundStyle(accent.highlight)

                Chart(store.last7DaysSpendPoints) { point in
                    BarMark(
                        x: .value("Day", point.label),
                        y: .value("Spend", point.amount)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [accent.highlight, accent.primary],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .cornerRadius(8)
                }
                .frame(height: 260)
            }
            .padding(28)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 26).fill(H2Theme.obsidianSurface))

            VStack(alignment: .leading, spacing: 16) {
                Text("UPCOMING BILLS & SUBSCRIPTIONS")
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .foregroundStyle(accent.highlight)

                VStack(spacing: 12) {
                    ForEach((store.activeBundle?.monthlyBills ?? []).prefix(5)) { bill in
                        Button {
                            store.toggleBillPaid(bill.id)
                        } label: {
                            HStack {
                                Image(systemName: bill.isPaidThisMonth ? "checkmark.circle.fill" : "clock.fill")
                                    .foregroundStyle(bill.isPaidThisMonth ? .green : accent.highlight)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(bill.name)
                                        .font(.system(size: 20, weight: .bold, design: .rounded))
                                    Text("Day \(bill.dayOfMonth) • \(bill.group)")
                                        .font(.system(size: 15))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(bill.netAmount.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode))
                                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.card)
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 26).fill(H2Theme.obsidianSurface))
        }
    }

    // MARK: - Wallet Cards Deck

    private var walletCardsDeck: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("APPLE PAY & WALLET CARDS")
                .font(.system(size: 18, weight: .black, design: .rounded))
                .foregroundStyle(accent.highlight)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    ForEach(store.activeBundle?.cards ?? []) { card in
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text(card.issuer.uppercased())
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.75))
                                Spacer()
                                if card.isApplePayLinked {
                                    Image(systemName: "applelogo")
                                        .foregroundStyle(.white)
                                }
                            }
                            Text(card.nickname)
                                .font(.system(size: 24, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                            Text(card.currentBalance.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode))
                                .font(.system(size: 32, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                            HStack {
                                Text("\(card.network.rawValue) ••\(card.last4)")
                                Spacer()
                                if card.cashbackPercent > 0 {
                                    Text("\(String(format: "%.1f", card.cashbackPercent))% Cashback")
                                        .foregroundStyle(.green)
                                }
                            }
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.8))
                        }
                        .padding(24)
                        .frame(width: 390, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color(hex: card.colorStartHex) ?? accent.primary,
                                            Color(hex: card.colorEndHex) ?? H2Theme.obsidianSurface
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        )
                    }
                }
            }
        }
    }

    // MARK: - Family, Splits & Goals

    private var familyAndGoalsRow: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 14) {
                Text("SAVINGS GOALS & DEBT")
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .foregroundStyle(accent.highlight)

                ForEach(store.activeBundle?.savingsGoals ?? []) { goal in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(goal.name)
                                .font(.system(size: 20, weight: .bold))
                            Spacer()
                            Text("\(goal.currentAmount.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode)) / \(goal.targetAmount.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode))")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(accent.highlight)
                        }
                        ProgressView(value: goal.progress)
                            .tint(accent.primary)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 16).fill(H2Theme.obsidianBlack.opacity(0.6)))
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 26).fill(H2Theme.obsidianSurface))

            VStack(alignment: .leading, spacing: 14) {
                Text("FAMILY SHARING & SPLITS")
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .foregroundStyle(accent.highlight)

                HStack {
                    Text("Owed to You")
                        .font(.system(size: 20, weight: .bold))
                    Spacer()
                    Text(store.owedToYouTotal.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode))
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundStyle(.green)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16).fill(H2Theme.obsidianBlack.opacity(0.6)))

                ForEach(store.activeBundle?.familyMembers ?? []) { member in
                    HStack {
                        Text("\(member.avatarEmoji) \(member.name)")
                            .font(.system(size: 20, weight: .bold))
                        Spacer()
                        Text("\(member.spentThisMonth.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode)) / \(member.monthlyAllowance.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode))")
                            .font(.system(size: 18))
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(H2Theme.obsidianBlack.opacity(0.6)))
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 26).fill(H2Theme.obsidianSurface))
        }
    }
}
