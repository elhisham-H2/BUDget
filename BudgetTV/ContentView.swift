import SwiftUI
import Charts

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

struct ContentView: View {
    @EnvironmentObject private var store: TVFinanceStore
    @State private var isAmbientStandBy = false

    private var accent: H2ThemeAccent { store.activeAccent }
    /// The boxes follow the theme picked on the iPhone.
    private var surface: Color { accent.primary.opacity(0.18) }

    var body: some View {
        ZStack {
            H2Theme.obsidianBlack.ignoresSafeArea()

            if isAmbientStandBy && store.activeProfile != nil {
                ambientStandByView
                    .transition(.opacity)
            } else {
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
                            if !store.categoryProgressRows.isEmpty {
                                categoriesBreakdownSection
                            }
                            walletCardsDeck
                            if !store.openPasses.isEmpty {
                                openPassesDeck
                            }
                            if !(store.activeProfile?.role.isKidMode ?? false) {
                                familyAndGoalsRow
                            }
                        }
                        .padding(.horizontal, 60)
                        .padding(.vertical, 48)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(accent.primary)
        .onAppear { store.pullRemoteSync() }
    }

    private var emptyTVState: some View {
        VStack(spacing: 28) {
            LivingBuddy(picture: Image(accent.buddy)).frame(height: 220)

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
                .fill(surface)
        )
    }

    // MARK: - Header Bar

    private var topHeaderBar: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                Text("BUDget")
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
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
                                    : surface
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
                    withAnimation(.easeInOut(duration: 0.35)) {
                        isAmbientStandBy = true
                    }
                } label: {
                    Label("StandBy", systemImage: "moon.stars.fill")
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

    private var ambientStandByView: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(spacing: 36) {
                HStack {
                    Text(context.date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.35)) {
                            isAmbientStandBy = false
                        }
                    } label: {
                        Label("Dashboard", systemImage: "rectangle.grid.2x2.fill")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .padding(.horizontal, 22)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.card)
                }

                HStack(spacing: 48) {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(context.date.formatted(.dateTime.hour().minute()))
                            .font(.system(size: 132, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)

                        Text("Safe to spend today: \(max(0, store.safeToSpendToday).tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode))")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundStyle(accent.highlight)

                        HStack(spacing: 24) {
                            BuddySceneView(
                                place: place,
                                picture: Image(accent.buddy),
                                globe: isPlain ? place.tint : accent.highlight.mix(with: .white, by: 0.45),
                                ground: isPlain ? Color(white: 0.09) : accent.primary.opacity(0.5),
                                growth: BuddyGrowth.stage(left: store.netBalance, monthly: store.totalBudgetLimit)
                            )
                            .frame(width: 240, height: 240)
                            tvBudCoinBadge(size: 64)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 26) {
                        if let goal = store.activeBundle?.savingsGoals.first {
                            VStack(alignment: .leading, spacing: 12) {
                                Label("NEXT GOAL MILESTONE", systemImage: "target")
                                    .font(.system(size: 18, weight: .black, design: .rounded))
                                    .foregroundStyle(accent.highlight)
                                Text(goal.name)
                                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                                ProgressView(value: goal.progress)
                                    .tint(.green)
                                Text("\(goal.currentAmount.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode)) of \(goal.targetAmount.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode)) (\(Int((goal.progress * 100).rounded()))%)")
                                    .font(.system(size: 22, weight: .bold, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(30)
                            .background(RoundedRectangle(cornerRadius: 28).fill(surface))
                        }

                        if !(store.activeBundle?.familyMembers ?? []).isEmpty {
                            VStack(alignment: .leading, spacing: 14) {
                                Label("FAMILY ALLOWANCE PULSE", systemImage: "person.3.fill")
                                    .font(.system(size: 18, weight: .black, design: .rounded))
                                    .foregroundStyle(accent.highlight)
                                ForEach((store.activeBundle?.familyMembers ?? []).sorted { $0.remainingAllowance > $1.remainingAllowance }.prefix(4)) { member in
                                    HStack {
                                        Text("\(member.avatarEmoji) \(member.name)")
                                            .font(.system(size: 24, weight: .bold))
                                        Spacer()
                                        Text("\(member.remainingAllowance.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode)) left")
                                            .font(.system(size: 22, weight: .bold, design: .rounded))
                                            .foregroundStyle(.green)
                                    }
                                }
                            }
                            .padding(30)
                            .background(RoundedRectangle(cornerRadius: 28).fill(surface))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer(minLength: 0)
            }
            .padding(64)
            .background(
                RadialGradient(
                    colors: [accent.deepTint.opacity(0.65), H2Theme.obsidianBlack],
                    center: .topLeading,
                    startRadius: 40,
                    endRadius: 960
                )
                .ignoresSafeArea()
            )
        }
    }

    // MARK: - Hero KPIs

    private var heroKpiGrid: some View {
        let spendable = max(0, store.safeToSpendToday)
        return HStack(alignment: .center, spacing: 40) {
            VStack(alignment: .leading, spacing: 8) {
                Text(spendable > 0 ? "You can spend today" : "Net this month")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
                Text((spendable > 0 ? spendable : store.netBalance).tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode))
                    .font(.system(size: 110, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                HStack(spacing: 56) {
                    if spendable > 0 { heroAmount("Net this month", store.netBalance) }
                    if !(store.activeProfile?.role.isKidMode ?? false) { heroAmount("Net worth", store.netWorth) }
                }
                .padding(.top, 10)
            }
            Spacer(minLength: 0)
            ZStack(alignment: .bottomLeading) {
                BuddySceneView(
                    place: place,
                    picture: Image(accent.buddy),
                    globe: isPlain ? place.tint : accent.highlight.mix(with: .white, by: 0.45),
                    ground: isPlain ? Color(white: 0.09) : accent.primary.opacity(0.5),
                    growth: BuddyGrowth.stage(left: store.netBalance, monthly: store.totalBudgetLimit)
                )
                .frame(width: 420)

                tvBudCoinBadge(size: 74)
                    .offset(x: 12, y: -14)
            }
        }
        .padding(48)
        .background(isPlain ? Color(white: 0.05) : accent.deepTint, in: .rect(cornerRadius: 48, style: .continuous))
        .clipShape(.rect(cornerRadius: 48, style: .continuous))
    }

    private var isPlain: Bool { accent == .plainBlack || accent == .plainWhite }
    private var place: BuddyPlace {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour >= 22 || hour < 4 ? .night : .money
    }

    private func heroAmount(_ title: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 22, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.75))
            Text(value.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(value < 0 ? Color(red: 0.96, green: 0.68, blue: 0.38) : .white)
        }
    }

    // MARK: - 7-Day Velocity + Upcoming Bills

    private var velocityAndBillsRow: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Last 7 days")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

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
            .background(RoundedRectangle(cornerRadius: 26).fill(surface))

            VStack(alignment: .leading, spacing: 16) {
                Text("Next up")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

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
            .background(RoundedRectangle(cornerRadius: 26).fill(surface))
        }
    }

    // MARK: - Budget Categories

    private var categoriesBreakdownSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Budget categories")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 22), count: 3), spacing: 22) {
                ForEach(store.categoryProgressRows.prefix(6)) { cat in
                    let catColor = Color(hex: cat.colorHex) ?? accent.primary
                    let isHigh = cat.progress >= 0.9
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            Image(systemName: cat.iconName)
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 42, height: 42)
                                .background(catColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            Text(cat.name)
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Spacer(minLength: 6)
                            Text("\(cat.percentage)%")
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                                .foregroundStyle(isHigh ? .red : catColor)
                        }

                        ProgressView(value: cat.progress)
                            .tint(isHigh ? .red : catColor)

                        HStack {
                            Text("\(cat.spent.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode)) spent")
                            Spacer()
                            Text("of \(cat.limit.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode))")
                        }
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                    .padding(22)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(surface))
                }
            }
        }
    }

    // MARK: - Wallet Cards & Passes Decks

    private var walletCardsDeck: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Cards")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 24) {
                    ForEach(store.activeBundle?.cards ?? []) { card in
                        let startCol = Color(hex: card.colorStartHex) ?? accent.primary
                        let endCol = Color(hex: card.colorEndHex) ?? surface
                        let ink = Color(hex: card.textStyleHex ?? "") ?? .white

                        ZStack(alignment: .bottomTrailing) {
                            tvCardFinishBackground(start: startCol, end: endCol, finish: card.finishStyle)

                            if let emoji = card.customEmoji, !emoji.isEmpty {
                                Text(emoji)
                                    .font(.system(size: 64))
                                    .opacity(0.18)
                                    .padding(14)
                            } else if let icon = card.customIcon, !icon.isEmpty {
                                Image(systemName: icon)
                                    .font(.system(size: 56, weight: .bold))
                                    .foregroundStyle(ink.opacity(0.14))
                                    .padding(18)
                            }

                            VStack(alignment: .leading, spacing: 12) {
                                HStack(spacing: 8) {
                                    if let emoji = card.customEmoji, !emoji.isEmpty {
                                        Text(emoji).font(.title3)
                                    } else if let icon = card.customIcon, !icon.isEmpty {
                                        Image(systemName: icon).font(.headline)
                                    }
                                    Text(card.issuer.uppercased())
                                        .font(.system(size: 14, weight: .bold))
                                        .opacity(0.80)
                                    Spacer()
                                    if let tag = card.accentTagText, !tag.isEmpty {
                                        Text(tag)
                                            .font(.system(size: 13, weight: .black, design: .rounded))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 4)
                                            .background(.black.opacity(0.32), in: Capsule())
                                    }
                                    if card.isApplePayLinked {
                                        Image(systemName: "applelogo")
                                    }
                                }
                                Text(card.nickname)
                                    .font(.system(size: 25, weight: .heavy, design: .rounded))
                                Text(card.currentBalance.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode))
                                    .font(.system(size: 32, weight: .black, design: .rounded))
                                HStack {
                                    Text("\(card.network.rawValue) ••\(card.last4)")
                                    Spacer()
                                    if card.annualCreditsTotal > 0 || card.annualFee > 0 {
                                        let net = card.netAnnualValue
                                        Text("Net \(net >= 0 ? "+" : "")\(net.tvCurrency(localeIdentifier: store.localeIdentifier, hidden: store.isPrivacyMode))/yr")
                                            .font(.system(size: 14, weight: .bold, design: .rounded))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(.black.opacity(0.28), in: Capsule())
                                    } else if card.cashbackPercent > 0 {
                                        Text("\(String(format: "%.1f", card.cashbackPercent))% Cashback")
                                    }
                                }
                                .font(.system(size: 16, weight: .semibold))
                                .opacity(0.86)
                            }
                            .foregroundStyle(ink)
                            .padding(24)
                        }
                        .frame(width: 410)
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .strokeBorder(.white.opacity(0.18), lineWidth: 1.2)
                        )
                    }
                }
            }
        }
    }

    private var openPassesDeck: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Passes, Gift Cards & Points")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    ForEach(store.openPasses) { pass in
                        let startCol = Color(hex: pass.colorHex) ?? accent.primary
                        let endCol = Color(hex: pass.secondaryColorHex ?? "") ?? accent.deepTint
                        let ink = Color(hex: pass.textColorHex ?? "") ?? .white

                        ZStack(alignment: .bottomTrailing) {
                            tvCardFinishBackground(start: startCol, end: endCol, finish: pass.finishStyleRaw)

                            if let emoji = pass.customEmoji, !emoji.isEmpty {
                                Text(emoji)
                                    .font(.system(size: 56))
                                    .opacity(0.18)
                                    .padding(14)
                            }

                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    if let emoji = pass.customEmoji, !emoji.isEmpty {
                                        Text(emoji).font(.title3)
                                    } else if let icon = pass.customIcon, !icon.isEmpty {
                                        Image(systemName: icon).font(.headline)
                                    }
                                    Text(pass.label)
                                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                                        .lineLimit(1)
                                    Spacer()
                                    if let tier = pass.tierBadge, !tier.isEmpty {
                                        Text(tier)
                                            .font(.system(size: 13, weight: .black, design: .rounded))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 4)
                                            .background(.black.opacity(0.32), in: Capsule())
                                    }
                                }
                                if let sec = pass.secondaryValue, !sec.isEmpty {
                                    Text(store.isPrivacyMode ? "••••" : sec)
                                        .font(.system(size: 28, weight: .black, design: .rounded))
                                } else if !pass.issuer.isEmpty {
                                    Text(pass.issuer)
                                        .font(.system(size: 18, weight: .semibold))
                                        .opacity(0.85)
                                }
                                if let frac = pass.pointsProgressFraction, let goal = pass.pointsGoal {
                                    ProgressView(value: frac)
                                        .tint(ink)
                                    Text("\(Int((frac * 100).rounded()))% of \(goal.formatted()) pts goal")
                                        .font(.system(size: 15, weight: .bold, design: .rounded))
                                        .opacity(0.85)
                                }
                            }
                            .foregroundStyle(ink)
                            .padding(22)
                        }
                        .frame(width: 380)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .strokeBorder(.white.opacity(0.18), lineWidth: 1.2)
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func tvCardFinishBackground(start: Color, end: Color, finish: String?) -> some View {
        ZStack {
            LinearGradient(colors: [start, end], startPoint: .topLeading, endPoint: .bottomTrailing)
            switch finish {
            case "Holographic":
                LinearGradient(colors: [.cyan.opacity(0.32), .pink.opacity(0.24), .yellow.opacity(0.18), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
            case "Aurora Mesh":
                RadialGradient(colors: [.white.opacity(0.24), start.opacity(0.16), .clear], center: .topTrailing, startRadius: 10, endRadius: 280)
            case "Brushed Metal":
                LinearGradient(colors: [.white.opacity(0.16), .clear, .white.opacity(0.12), .clear], startPoint: .leading, endPoint: .trailing)
            case "Carbon":
                Color.black.opacity(0.22)
            case "Matte":
                Color.black.opacity(0.08)
            default:
                LinearGradient(colors: [.white.opacity(0.22), .clear], startPoint: .topLeading, endPoint: .center)
            }
        }
    }

    private func tvBudCoinBadge(size: CGFloat) -> some View {
        let palette = tvBudPalette(style: store.budCoinStyleRaw, outfit: store.buddyOutfitRaw)
        return ZStack {
            Circle()
                .fill(RadialGradient(colors: [palette.top, palette.mid, palette.deep], center: UnitPoint(x: 0.32, y: 0.28), startRadius: 2, endRadius: size * 0.65))
            Circle()
                .strokeBorder(LinearGradient(colors: [palette.top.opacity(0.95), palette.deep], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
            Text("¢")
                .font(.system(size: size * 0.62, weight: .black, design: .rounded))
                .foregroundStyle(palette.darkInk ? Color(red: 0.09, green: 0.06, blue: 0.05) : .white)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
    }

    private func tvBudPalette(style: String, outfit: String) -> (top: Color, mid: Color, deep: Color, darkInk: Bool) {
        switch style {
        case "Classic Gold":
            return (Color(hex: "FFEA8C")!, Color(hex: "F5B52E")!, Color(hex: "995C0A")!, true)
        case "Match Buddy":
            switch outfit.lowercased() {
            case "black", "midnight", "slate":
                return (Color(hex: "616161")!, Color(hex: "2E2E2E")!, Color(hex: "101010")!, false)
            case "white", "cream":
                return (.white, Color(hex: "E0E0E0")!, Color(hex: "ADADAD")!, true)
            case "emerald", "forest", "mint", "lime", "olive":
                return (Color(hex: "99F5C2")!, Color(hex: "38B875")!, Color(hex: "146138")!, true)
            case "ocean", "teal", "sky", "cyan", "turquoise", "sapphire", "navy":
                return (Color(hex: "A3E5FF")!, Color(hex: "3899EB")!, Color(hex: "144794")!, true)
            case "rose", "bubblegum", "magenta", "orchid", "cottoncandy":
                return (Color(hex: "FFC7E0")!, Color(hex: "F073AD")!, Color(hex: "942961")!, true)
            default:
                return (Color(hex: "DBBDFF")!, Color(hex: "945CF0")!, Color(hex: "4D24A3")!, true)
            }
        default:
            return (Color(hex: "F5C79E")!, Color(hex: "C7854F")!, Color(hex: "6B3614")!, true)
        }
    }

    // MARK: - Family, Splits & Goals

    private var familyAndGoalsRow: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Savings goals")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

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
            .background(RoundedRectangle(cornerRadius: 26).fill(surface))

            VStack(alignment: .leading, spacing: 14) {
                Text("Family & splits")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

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
            .background(RoundedRectangle(cornerRadius: 26).fill(surface))
        }
    }
}
