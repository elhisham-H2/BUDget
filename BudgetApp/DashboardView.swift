import SwiftUI
import Charts

struct DashboardView: View {
    @EnvironmentObject var store: AppDataStore
    @Binding var selectedTab: Int
    var onRequestAddTransaction: () -> Void = {}

    @State private var showingResetAlert = false
    @State private var showingAddCategorySheet = false
    @State private var showingAICoach = false
    @State private var showingSettings = false
    @State private var showingAccountSwitcher = false
    @State private var transactionToEdit: AppTransaction? = nil

    private var greetingText: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 { return "Good Morning" }
        if hour < 17 { return "Good Afternoon" }
        return "Good Evening"
    }

    private var categorySpendingData: [(name: String, amount: Double, color: Color)] {
        store.categories.compactMap { cat in
            let spent = store.spentForCategory(id: cat.id)
            guard spent > 0 else { return nil }
            return (name: cat.name, amount: spent, color: cat.color)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        // Header Brand, Account Switcher & Liquid Glass Controls
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(greetingText)
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.secondary)

                                HStack(spacing: 8) {
                                    Image("AppLogo")
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 30, height: 30)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                    Text("H²")
                                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                                        .foregroundStyle(.white)

                                    Button {
                                        if store.activeFamilyMemberView != nil {
                                            store.exitFamilyMemberView()
                                        } else {
                                            showingAccountSwitcher = true
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text(store.activeFamilyMemberView?.avatarEmoji ?? store.activeProfile?.avatarEmoji ?? "👑")
                                                .font(.system(size: 11))
                                            Text(store.activeFamilyMemberView?.name ?? store.activeProfile?.displayName ?? "Hisham")
                                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                                .lineLimit(1)
                                            Image(systemName: store.activeFamilyMemberView != nil ? "xmark.circle.fill" : "chevron.down")
                                                .font(.system(size: 9, weight: .bold))
                                        }
                                        .foregroundStyle(store.activeAccent.highlight)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(store.activeAccent.primary.opacity(0.24))
                                        .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Spacer()

                            GlassEffectContainer(spacing: 8) {
                                HStack(spacing: 8) {
                                    Button {
                                        withAnimation(.spring(response: 0.3)) {
                                            store.isPrivacyMode.toggle()
                                        }
                                    } label: {
                                        Image(systemName: store.isPrivacyMode ? "eye.slash.fill" : "eye.fill")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .frame(width: 36, height: 36)
                                    }
                                    .glassEffect(.regular.interactive(), in: .circle)

                                    #if os(iOS)
                                    Button {
                                        if store.isLiveActivityActive {
                                            store.stopLiveActivity()
                                        } else {
                                            store.startLiveActivity()
                                        }
                                    } label: {
                                        Image(systemName: store.isLiveActivityActive ? "waveform.circle.fill" : "island.fill")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(store.isLiveActivityActive ? store.activeAccent.highlight : .white)
                                            .frame(width: 36, height: 36)
                                    }
                                    .glassEffect(.regular.interactive(), in: .circle)
                                    #endif

                                    Button {
                                        showingAICoach = true
                                    } label: {
                                        Image(systemName: "sparkles")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundStyle(store.activeAccent.highlight)
                                            .frame(width: 36, height: 36)
                                    }
                                    .glassEffect(.regular.interactive(), in: .circle)

                                    Button {
                                        showingSettings = true
                                    } label: {
                                        Image(systemName: "slider.horizontal.3")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .frame(width: 36, height: 36)
                                    }
                                    .glassEffect(.regular.interactive(), in: .circle)
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.top, 4)

                        // MARK: - Hero Obsidian & Royal Purple Balance Card
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(store.isKidRestrictedMode ? "ALLOWANCE BALANCE" : "TOTAL NET BALANCE")
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.75))
                                        .kerning(1.2)

                                    Text(store.netBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                        .font(.system(size: 36, weight: .heavy, design: .rounded))
                                        .foregroundStyle(.white)
                                        .minimumScaleFactor(0.75)
                                        .lineLimit(1)
                                }
                                Spacer()

                                VStack(alignment: .trailing, spacing: 6) {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(store.netBalance >= 0 ? Color.green : Color.pink)
                                            .frame(width: 8, height: 8)
                                        Text(store.netBalance >= 0 ? "In the green" : "Deficit")
                                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                                            .foregroundStyle(.white)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.white.opacity(0.14))
                                    .clipShape(Capsule())

                                    Text("Safe today: \(store.safeToSpendToday.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .foregroundStyle(store.activeAccent.highlight)
                                }
                            }

                            // Mini telemetry row: Net Worth & No-Spend Streak
                            HStack(spacing: 8) {
                                if !store.isKidRestrictedMode {
                                    Label("Net Worth: \(store.netWorth.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))", systemImage: "crown.fill")
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.9))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(Color.black.opacity(0.32))
                                        .clipShape(Capsule())
                                }

                                Label("\(store.noSpendDaysThisMonth)d No-Spend", systemImage: "flame.fill")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Color.black.opacity(0.32))
                                    .clipShape(Capsule())

                                Spacer()
                            }

                            // Income & Expense Tiles
                            HStack(spacing: 12) {
                                HStack(spacing: 10) {
                                    Image(systemName: "arrow.down.left.circle.fill")
                                        .font(.system(size: 24))
                                        .foregroundStyle(.green)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Income")
                                            .font(.system(size: 11, weight: .medium, design: .rounded))
                                            .foregroundStyle(.white.opacity(0.72))
                                        Text(store.totalIncome.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                            .font(.system(size: 15, weight: .bold, design: .rounded))
                                            .foregroundStyle(.white)
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .background(Color.black.opacity(0.30))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                                HStack(spacing: 10) {
                                    Image(systemName: "arrow.up.right.circle.fill")
                                        .font(.system(size: 24))
                                        .foregroundStyle(Color(red: 1.0, green: 0.42, blue: 0.56))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Expenses")
                                            .font(.system(size: 11, weight: .medium, design: .rounded))
                                            .foregroundStyle(.white.opacity(0.72))
                                        Text(store.totalExpense.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                            .font(.system(size: 15, weight: .bold, design: .rounded))
                                            .foregroundStyle(.white)
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .background(Color.black.opacity(0.30))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                        .padding(20)
                        .background(
                            ZStack {
                                LinearGradient(
                                    colors: [
                                        store.activeAccent.deepTint,
                                        Color(red: 0.10, green: 0.04, blue: 0.20),
                                        H2Theme.obsidianBlack
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )

                                Circle()
                                    .fill(store.activeAccent.primary.opacity(0.38))
                                    .blur(radius: 55)
                                    .offset(x: -90, y: -70)
                            }
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(H2Theme.borderGradient(accent: store.activeAccent), lineWidth: 1.2)
                        )
                        .shadow(color: store.activeAccent.primary.opacity(0.35), radius: 18, x: 0, y: 10)
                        .padding(.horizontal)

                        // MARK: - Quick Actions (Liquid Glass)
                        HStack(spacing: 10) {
                            Button {
                                onRequestAddTransaction()
                            } label: {
                                Label("Log Entry", systemImage: "plus.circle.fill")
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                            }
                            .buttonStyle(.glassProminent)
                            .tint(store.activeAccent.primary)

                            Button {
                                showingAICoach = true
                            } label: {
                                Label("AI Coach", systemImage: "sparkles")
                                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 6)
                            }
                            .buttonStyle(.glass)
                            .tint(store.activeAccent.highlight)

                            Button {
                                showingAddCategorySheet = true
                            } label: {
                                Image(systemName: "folder.badge.plus")
                                    .font(.headline)
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 6)
                            }
                            .buttonStyle(.glass)
                        }
                        .padding(.horizontal)

                        // MARK: - Wallet Cards Quick Strip
                        if !store.cards.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("Wallet & Apple Pay Cards")
                                        .font(.system(.headline, design: .rounded))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Button("Manage Wallet") {
                                        selectedTab = 3
                                    }
                                    .font(.caption.bold())
                                    .foregroundStyle(store.activeAccent.highlight)
                                }
                                .padding(.horizontal)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 10) {
                                        ForEach(store.cards) { card in
                                            Button {
                                                selectedTab = 3
                                            } label: {
                                                VStack(alignment: .leading, spacing: 6) {
                                                    HStack {
                                                        Image(systemName: card.isApplePayLinked ? "applelogo" : card.network.iconName)
                                                            .font(.caption.bold())
                                                            .foregroundStyle(.white)
                                                        Spacer()
                                                        Text("••\(card.last4)")
                                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                            .foregroundStyle(.white.opacity(0.8))
                                                    }
                                                    Text(card.nickname)
                                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                                        .foregroundStyle(.white)
                                                        .lineLimit(1)
                                                    Text(card.currentBalance.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                                                        .foregroundStyle(card.isCredit ? Color.pink : Color.green)
                                                }
                                                .frame(width: 138, alignment: .leading)
                                                .padding(12)
                                                .background(card.gradient)
                                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                        .stroke(H2Theme.borderGradient(accent: store.activeAccent), lineWidth: 1)
                                                )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal)
                                }
                            }
                        }

                        // MARK: - Family & Bill Splits Alert Tile (if active)
                        if store.totalOwedToYouFromSplits > 0 || !store.familyMembers.isEmpty {
                            Button {
                                selectedTab = 1
                            } label: {
                                HStack(spacing: 14) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(Color.pink.opacity(0.2))
                                            .frame(width: 44, height: 44)
                                        Image(systemName: "person.2.fill")
                                            .font(.system(size: 19))
                                            .foregroundStyle(.pink)
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Family & Shared Bill Splits")
                                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                                            .foregroundStyle(.white)
                                        Text("\(store.familyMembers.count) household members • Owed to you: \(store.totalOwedToYouFromSplits.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                }
                                .padding(14)
                                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal)
                        }

                        // MARK: - Blueprint Quick Tile
                        Button {
                            selectedTab = 1
                        } label: {
                            HStack(spacing: 14) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(Color.green.opacity(0.18))
                                        .frame(width: 46, height: 46)
                                    Image(systemName: "doc.text.fill")
                                        .font(.system(size: 20))
                                        .foregroundStyle(.green)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Monthly Budget Blueprint")
                                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                                        .foregroundStyle(.white)
                                    Text("\(store.planTotalIncome.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) Income • \(store.planProjectedSavings.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) Projected Savings")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(14)
                            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal)

                        // MARK: - Upcoming Unpaid Bills Strip
                        if !store.upcomingUnpaidBills.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("Upcoming Bills (\(store.upcomingUnpaidBills.count))")
                                        .font(.system(.headline, design: .rounded))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Button("Plan") {
                                        selectedTab = 1
                                    }
                                    .font(.caption.bold())
                                    .foregroundStyle(store.activeAccent.highlight)
                                }
                                .padding(.horizontal)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 10) {
                                        ForEach(store.upcomingUnpaidBills.prefix(6)) { bill in
                                            VStack(alignment: .leading, spacing: 8) {
                                                HStack {
                                                    Image(systemName: bill.iconName)
                                                        .foregroundStyle(.white)
                                                        .frame(width: 28, height: 28)
                                                        .background(bill.color)
                                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                                    Spacer()
                                                    let days = bill.daysUntilDue()
                                                    Text(days == 0 ? "Today" : (days > 0 ? "In \(days)d" : "Day \(bill.dayOfMonth)"))
                                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                                        .foregroundStyle(days <= 2 && days >= 0 ? .orange : .secondary)
                                                }

                                                Text(bill.name)
                                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)

                                                Text(bill.netAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                                                    .foregroundStyle(.white)

                                                Button {
                                                    store.toggleBillPaid(bill)
                                                } label: {
                                                    Text("Mark Paid")
                                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                                        .frame(maxWidth: .infinity)
                                                        .padding(.vertical, 5)
                                                        .background(Color.green.opacity(0.2))
                                                        .foregroundStyle(.green)
                                                        .clipShape(Capsule())
                                                }
                                                .buttonStyle(.plain)
                                            }
                                            .frame(width: 132)
                                            .padding(12)
                                            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                                        }
                                    }
                                    .padding(.horizontal)
                                }
                            }
                        }

                        // MARK: - Overall Monthly Budget Health
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Monthly Budget Health")
                                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                                        .foregroundStyle(.white)
                                    Text("\(store.totalExpense.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) of \(store.totalBudgetLimit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()

                                Text(String(format: "%.0f%%", store.overallBudgetProgress * 100))
                                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                    .foregroundStyle(store.overallBudgetProgress >= 1.0 ? Color.red : (store.overallBudgetProgress >= 0.8 ? Color.orange : store.activeAccent.highlight))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(H2Theme.obsidianElevated)
                                    .clipShape(Capsule())
                            }

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.white.opacity(0.1))
                                        .frame(height: 10)

                                    Capsule()
                                        .fill(
                                            LinearGradient(
                                                colors: store.overallBudgetProgress >= 1.0
                                                    ? [.orange, .red]
                                                    : [store.activeAccent.highlight, store.activeAccent.primary],
                                                startPoint: .leading,
                                                endPoint: .trailing
                                            )
                                        )
                                        .frame(width: max(0, min(geo.size.width * CGFloat(store.overallBudgetProgress), geo.size.width)), height: 10)
                                }
                            }
                            .frame(height: 10)

                            HStack {
                                let leftToSpend = max(0, store.totalBudgetLimit - store.totalExpense)
                                Text(store.totalExpense > store.totalBudgetLimit ? "Over total monthly budget" : "\(leftToSpend.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) remaining • \(store.daysRemainingInMonth)d left")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(store.totalExpense > store.totalBudgetLimit ? Color.red : Color.secondary)
                                Spacer()
                                Button("Forecast →") {
                                    selectedTab = 4
                                }
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(store.activeAccent.highlight)
                            }
                        }
                        .padding(18)
                        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
                        .padding(.horizontal)

                        // MARK: - Savings Goals Strip
                        if !store.savingsGoals.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("Savings Goals")
                                        .font(.system(.headline, design: .rounded))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Button("Wealth Lab") {
                                        selectedTab = 4
                                    }
                                    .font(.caption.bold())
                                    .foregroundStyle(store.activeAccent.highlight)
                                }
                                .padding(.horizontal)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 12) {
                                        ForEach(store.savingsGoals) { goal in
                                            VStack(alignment: .leading, spacing: 8) {
                                                HStack {
                                                    Image(systemName: goal.iconName)
                                                        .foregroundStyle(goal.color)
                                                    Spacer()
                                                    Text("\(Int(goal.progress * 100))%")
                                                        .font(.caption.bold())
                                                        .foregroundStyle(goal.color)
                                                }
                                                Text(goal.name)
                                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)
                                                Text(goal.currentAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                                                    .foregroundStyle(.white)
                                                ProgressView(value: goal.progress)
                                                    .tint(goal.color)
                                                Button("+25 Boost") {
                                                    store.contributeToGoal(id: goal.id, amount: 25)
                                                }
                                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 5)
                                                .background(goal.color.opacity(0.2))
                                                .foregroundStyle(goal.color)
                                                .clipShape(Capsule())
                                                .buttonStyle(.plain)
                                            }
                                            .frame(width: 156)
                                            .padding(12)
                                            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                                        }
                                    }
                                    .padding(.horizontal)
                                }
                            }
                        }

                        // MARK: - Category Spending Breakdown (Swift Charts)
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text("Spending Breakdown")
                                    .font(.system(.headline, design: .rounded))
                                    .foregroundStyle(.white)
                                Spacer()
                                if !categorySpendingData.isEmpty {
                                    Text("\(categorySpendingData.count) active")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            if categorySpendingData.isEmpty {
                                HStack(spacing: 16) {
                                    ZStack {
                                        Circle()
                                            .stroke(Color.white.opacity(0.12), lineWidth: 10)
                                            .frame(width: 64, height: 64)
                                        Image(systemName: "chart.pie")
                                            .font(.title3)
                                            .foregroundStyle(store.activeAccent.highlight)
                                    }

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("No spending logged yet")
                                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                            .foregroundStyle(.white)
                                        Text("Log expenses, tap Apple Pay, or use Watch quick-log to see live charts.")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding()
                                .background(H2Theme.obsidianElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            } else {
                                Chart(categorySpendingData, id: \.name) { item in
                                    SectorMark(
                                        angle: .value("Spent", item.amount),
                                        innerRadius: .ratio(0.60),
                                        angularInset: 2.0
                                    )
                                    .cornerRadius(6)
                                    .foregroundStyle(item.color)
                                }
                                .frame(height: 180)
                                .padding(.vertical, 8)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 10) {
                                        ForEach(categorySpendingData, id: \.name) { item in
                                            HStack(spacing: 6) {
                                                Circle()
                                                    .fill(item.color)
                                                    .frame(width: 8, height: 8)
                                                Text(item.name)
                                                    .font(.caption.weight(.medium))
                                                    .foregroundStyle(.white)
                                                Text(item.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                                    .font(.caption.bold())
                                                    .foregroundStyle(.secondary)
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(H2Theme.obsidianElevated)
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        }
                                    }
                                }
                            }
                        }
                        .padding()
                        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
                        .padding(.horizontal)

                        // MARK: - Recent Activity Section
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text("Recent Transactions")
                                    .font(.system(.headline, design: .rounded))
                                    .foregroundStyle(.white)
                                Spacer()
                                if !store.transactions.isEmpty {
                                    Button("See All (\(store.transactions.count))") {
                                        selectedTab = 2
                                    }
                                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                    .foregroundStyle(store.activeAccent.highlight)
                                }
                            }

                            if store.transactions.isEmpty {
                                VStack(spacing: 12) {
                                    ZStack {
                                        Circle()
                                            .fill(store.activeAccent.primary.opacity(0.22))
                                            .frame(width: 72, height: 72)
                                        Image(systemName: "tray.fill")
                                            .font(.system(size: 30))
                                            .foregroundStyle(store.activeAccent.highlight)
                                    }
                                    .padding(.top, 8)

                                    Text("Ready for your expenses!")
                                        .font(.system(.headline, design: .rounded))
                                        .foregroundStyle(.white)

                                    Text("Your ledger is clean. Log an entry, scan a receipt, or tap a card with Apple Pay.")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 16)

                                    Button {
                                        onRequestAddTransaction()
                                    } label: {
                                        Text("Add First Transaction")
                                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                                            .padding(.horizontal, 24)
                                            .padding(.vertical, 12)
                                            .background(store.activeAccent.primary)
                                            .foregroundStyle(.white)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.top, 4)
                                    .padding(.bottom, 8)
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
                            } else {
                                VStack(spacing: 0) {
                                    ForEach(store.transactions.prefix(5)) { tx in
                                        TransactionRowView(transaction: tx)
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                transactionToEdit = tx
                                            }

                                        if tx.id != store.transactions.prefix(5).last?.id {
                                            Divider()
                                                .overlay(Color.white.opacity(0.08))
                                                .padding(.leading, 56)
                                        }
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 90)
                    }
                }
            }
            .navigationTitle("Dashboard")
            .h2InlineNavigationTitle()
            .sheet(isPresented: $showingAddCategorySheet) {
                AddCategorySheet()
            }
            .sheet(isPresented: $showingAICoach) {
                AICoachView()
            }
            .sheet(isPresented: $showingSettings) {
                SettingsAndToolsView()
            }
            .sheet(isPresented: $showingAccountSwitcher) {
                AuthPortalView()
                    .environmentObject(store)
            }
            .sheet(item: $transactionToEdit) { tx in
                AddTransactionView(selectedTab: $selectedTab, transactionToEdit: tx, isPresentedAsSheet: true)
            }
            .alert("Clear All Transactions?", isPresented: $showingResetAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Delete All", role: .destructive) {
                    store.clearAllTransactions()
                }
            } message: {
                Text("This will remove all saved transactions and give you a fresh empty ledger.")
            }
        }
    }
}
