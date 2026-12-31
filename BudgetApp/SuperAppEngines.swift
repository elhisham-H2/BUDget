import SwiftUI

// MARK: - 1. Card Rewards & Perk Optimizer

enum SpendPerkCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case groceries
    case dining
    case gas
    case travel
    case bills
    case everyday

    var id: String { rawValue }

    var title: String {
        switch self {
        case .groceries: return "Groceries"
        case .dining: return "Dining"
        case .gas: return "Gas & EV"
        case .travel: return "Travel"
        case .bills: return "Recurring Bills"
        case .everyday: return "Everyday"
        }
    }

    var shortTitle: String {
        switch self {
        case .groceries: return "Groceries"
        case .dining: return "Dining"
        case .gas: return "Gas"
        case .travel: return "Travel"
        case .bills: return "Bills"
        case .everyday: return "Everyday"
        }
    }

    var icon: String {
        switch self {
        case .groceries: return "cart.fill"
        case .dining: return "fork.knife"
        case .gas: return "fuelpump.fill"
        case .travel: return "airplane"
        case .bills: return "doc.text.fill"
        case .everyday: return "creditcard.fill"
        }
    }
}

struct CardPerkRecommendation: Identifiable, Hashable, Sendable {
    var id: UUID { card.id }
    let card: WalletCard
    let category: SpendPerkCategory
    let effectiveRate: Double
    let score: Double
    let reason: String
}

enum CardRewardsOptimizer {
    static func rankCards(for category: SpendPerkCategory, in cards: [WalletCard]) -> [CardPerkRecommendation] {
        guard !cards.isEmpty else { return [] }
        return cards.map { card in
            let evaluation = evaluate(card: card, for: category)
            return CardPerkRecommendation(
                card: card,
                category: category,
                effectiveRate: evaluation.rate,
                score: evaluation.score,
                reason: evaluation.reason
            )
        }
        .sorted { lhs, rhs in
            if abs(lhs.score - rhs.score) > 0.05 { return lhs.score > rhs.score }
            if abs(lhs.effectiveRate - rhs.effectiveRate) > 0.05 { return lhs.effectiveRate > rhs.effectiveRate }
            return lhs.card.rewardsPoints > rhs.card.rewardsPoints
        }
    }

    static func bestCard(for category: SpendPerkCategory, in cards: [WalletCard]) -> CardPerkRecommendation? {
        rankCards(for: category, in: cards).first
    }

    static func widgetPerkSummaries(from cards: [WalletCard]) -> [WidgetCardPerkSummary] {
        guard !cards.isEmpty else { return [] }
        let categories: [SpendPerkCategory] = [.groceries, .dining, .gas, .travel, .everyday]
        return categories.compactMap { cat in
            guard let best = bestCard(for: cat, in: cards) else { return nil }
            return WidgetCardPerkSummary(
                category: cat.shortTitle,
                cardName: best.card.nickname.isEmpty ? best.card.issuer : best.card.nickname,
                last4: best.card.last4,
                cashbackPercent: best.effectiveRate,
                rewardsPoints: best.card.rewardsPoints,
                colorHex: best.card.colorStartHex,
                endColorHex: best.card.colorEndHex,
                finishStyleRaw: best.card.finishStyle.rawValue,
                customEmoji: best.card.customEmoji,
                customIcon: best.card.customIcon,
                accentTagText: best.card.accentTagText,
                textColorHex: best.card.textStyleHex,
                reason: best.reason
            )
        }
    }

    static func bestCardForPlace(_ placeName: String, in cards: [WalletCard]) -> CardPerkRecommendation? {
        let lower = placeName.lowercased()
        let category: SpendPerkCategory
        if lower.contains("sobeys") || lower.contains("safeway") || lower.contains("freshco") || lower.contains("loblaws") || lower.contains("no frills") || lower.contains("superstore") || lower.contains("zehrs") || lower.contains("fortinos") || lower.contains("metro") || lower.contains("costco") || lower.contains("shoppers") || lower.contains("walmart") {
            category = .groceries
        } else if lower.contains("esso") || lower.contains("petro") || lower.contains("shell") || lower.contains("gas") || lower.contains("fuel") || lower.contains("canadian tire") {
            category = .gas
        } else if lower.contains("air canada") || lower.contains("airport") || lower.contains("hotel") || lower.contains("uber") {
            category = .travel
        } else if lower.contains("cineplex") || lower.contains("rec room") || lower.contains("playdium") || lower.contains("tim") || lower.contains("starbucks") || lower.contains("cafe") || lower.contains("restaurant") {
            category = .dining
        } else {
            category = .everyday
        }
        return bestCard(for: category, in: cards)
    }

    private static func evaluate(card: WalletCard, for category: SpendPerkCategory) -> (rate: Double, score: Double, reason: String) {
        let base = max(0, card.cashbackPercent)
        let haystack = "\(card.nickname) \(card.issuer) \(card.notes ?? "") \(card.network.rawValue)".lowercased()

        var bonus = 0.0
        var reason = base > 0 ? String(format: "%.1f%% base cashback", base) : "Clean everyday balance"

        switch category {
        case .groceries:
            if haystack.contains("cobalt") || haystack.contains("grocer") || haystack.contains("scene") || haystack.contains("scotiabank gold") {
                bonus += 2.5
                reason = "Grocery multiplier bonus"
            } else if haystack.contains("koho") || haystack.contains("tangerine") || haystack.contains("mastercard") {
                bonus += 1.0
                reason = "Strong grocery & market earn rate"
            }
        case .dining:
            if haystack.contains("cobalt") || haystack.contains("amex") || haystack.contains("dining") || haystack.contains("restaurant") || haystack.contains("scene") {
                bonus += 2.5
                reason = "Dining & café accelerator"
            } else if haystack.contains("koho") {
                bonus += 0.75
                reason = "Instant café & restaurant cashback"
            }
        case .gas:
            if haystack.contains("gas") || haystack.contains("fuel") || haystack.contains("triangle") || haystack.contains("costco") || haystack.contains("cibc") {
                bonus += 2.0
                reason = "Fuel & pump station bonus"
            } else if card.network == .visa || card.network == .mastercard {
                bonus += 0.5
                reason = "Broad station acceptance"
            }
        case .travel:
            if haystack.contains("passport") || haystack.contains("aeroplan") || haystack.contains("avion") || haystack.contains("travel") || haystack.contains("wealthsimple") || haystack.contains("koho") {
                bonus += 2.2
                reason = "Low FX / travel points boost"
            } else if card.network == .visa || card.network == .mastercard {
                bonus += 0.5
                reason = "Worldwide merchant coverage"
            }
        case .bills:
            if haystack.contains("rogers") || haystack.contains("tangerine") || haystack.contains("td") || haystack.contains("bill") || haystack.contains("preauth") {
                bonus += 1.5
                reason = "Recurring bill rewards tier"
            } else if !card.isCredit {
                bonus += 0.5
                reason = "Direct debit protection"
            }
        case .everyday:
            if haystack.contains("rogers") || haystack.contains("koho") || haystack.contains("wealthsimple") {
                bonus += 0.75
                reason = "Top flat-rate everyday pick"
            }
        }

        let effective = max(base, base + bonus)
        var score = effective * 10.0

        if card.isApplePayLinked {
            score += 2.5
        }
        if card.rewardsPoints > 0 {
            score += min(4.0, Double(card.rewardsPoints) / 5000.0)
        }
        if card.isCredit && card.creditLimit > 0 {
            if card.utilization >= 0.85 {
                score -= 18.0
                reason = "High utilization (\(Int((card.utilization * 100).rounded()))%) — watch limit"
            } else if card.utilization <= 0.30 {
                score += 2.0
            }
        } else if !card.isCredit && card.available <= 0 {
            score -= 12.0
        }

        return (effective, score, reason)
    }
}

// MARK: - 2. Universal Unit & Live FX Converter Engine

enum UnitFXCategory: String, CaseIterable, Identifiable, Sendable {
    case currency = "Currency"
    case length = "Length"
    case weight = "Weight"
    case temperature = "Temp"
    case volume = "Volume"
    case speed = "Speed"
    case data = "Data"
    case fuel = "Fuel"

    var id: String { rawValue }
}

struct UnitDefinition: Identifiable, Hashable, Sendable {
    var id: String { name }
    let name: String
    let factorToBase: Double
}

enum UnitFXConverterEngine {
    static let supportedCurrencyCodes: [String] = [
        "CAD", "USD", "EUR", "GBP", "OMR", "SAR", "AED", "JPY", "AUD", "CHF", "KWD", "QAR", "BHD", "INR"
    ]

    static func units(for category: UnitFXCategory) -> [UnitDefinition] {
        switch category {
        case .currency:
            return supportedCurrencyCodes.map { UnitDefinition(name: $0, factorToBase: 1.0) }
        case .length:
            return [
                UnitDefinition(name: "km", factorToBase: 1000.0),
                UnitDefinition(name: "mi", factorToBase: 1609.344),
                UnitDefinition(name: "m", factorToBase: 1.0),
                UnitDefinition(name: "cm", factorToBase: 0.01),
                UnitDefinition(name: "mm", factorToBase: 0.001),
                UnitDefinition(name: "ft", factorToBase: 0.3048),
                UnitDefinition(name: "in", factorToBase: 0.0254),
                UnitDefinition(name: "yd", factorToBase: 0.9144)
            ]
        case .weight:
            return [
                UnitDefinition(name: "kg", factorToBase: 1.0),
                UnitDefinition(name: "lb", factorToBase: 0.45359237),
                UnitDefinition(name: "g", factorToBase: 0.001),
                UnitDefinition(name: "oz", factorToBase: 0.0283495231),
                UnitDefinition(name: "mg", factorToBase: 0.000001)
            ]
        case .temperature:
            return [
                UnitDefinition(name: "°C", factorToBase: 1.0),
                UnitDefinition(name: "°F", factorToBase: 1.0),
                UnitDefinition(name: "K", factorToBase: 1.0)
            ]
        case .volume:
            return [
                UnitDefinition(name: "L", factorToBase: 1.0),
                UnitDefinition(name: "mL", factorToBase: 0.001),
                UnitDefinition(name: "gal (US)", factorToBase: 3.785411784),
                UnitDefinition(name: "fl oz", factorToBase: 0.0295735296),
                UnitDefinition(name: "cup", factorToBase: 0.2365882365)
            ]
        case .speed:
            return [
                UnitDefinition(name: "km/h", factorToBase: 1.0 / 3.6),
                UnitDefinition(name: "mph", factorToBase: 0.44704),
                UnitDefinition(name: "m/s", factorToBase: 1.0),
                UnitDefinition(name: "knots", factorToBase: 0.514444)
            ]
        case .data:
            return [
                UnitDefinition(name: "GB", factorToBase: 1_000_000_000.0),
                UnitDefinition(name: "MB", factorToBase: 1_000_000.0),
                UnitDefinition(name: "TB", factorToBase: 1_000_000_000_000.0),
                UnitDefinition(name: "KB", factorToBase: 1_000.0),
                UnitDefinition(name: "B", factorToBase: 1.0)
            ]
        case .fuel:
            return [
                UnitDefinition(name: "L/100km", factorToBase: 1.0),
                UnitDefinition(name: "MPG (US)", factorToBase: 1.0),
                UnitDefinition(name: "km/L", factorToBase: 1.0)
            ]
        }
    }

    static func convert(
        _ value: Double,
        category: UnitFXCategory,
        fromIndex: Int,
        toIndex: Int,
        ratesVsCAD: [String: Double]? = nil
    ) -> Double {
        let list = units(for: category)
        guard !list.isEmpty else { return value }
        let fIdx = min(max(0, fromIndex), list.count - 1)
        let tIdx = min(max(0, toIndex), list.count - 1)
        if fIdx == tIdx { return value }

        let fromName = list[fIdx].name
        let toName = list[tIdx].name

        switch category {
        case .currency:
            if let ratesVsCAD {
                return BudgetSharedBridge.convertFX(value, from: fromName, to: toName, ratesVsCAD: ratesVsCAD)
            }
            let src = SupportedCurrency(rawValue: fromName)
            let dst = SupportedCurrency(rawValue: toName)
            return value * SupportedCurrency.exchangeRate(from: src, to: dst)

        case .temperature:
            let celsius: Double = switch fromName {
            case "°F": (value - 32.0) * 5.0 / 9.0
            case "K": value - 273.15
            default: value
            }
            return switch toName {
            case "°F": celsius * 9.0 / 5.0 + 32.0
            case "K": celsius + 273.15
            default: celsius
            }

        case .fuel:
            guard value > 0 else { return 0 }
            let lPer100Km: Double = switch fromName {
            case "MPG (US)": 235.214583 / value
            case "km/L": 100.0 / value
            default: value
            }
            return switch toName {
            case "MPG (US)": 235.214583 / lPer100Km
            case "km/L": 100.0 / lPer100Km
            default: lPer100Km
            }

        default:
            return value * list[fIdx].factorToBase / list[tIdx].factorToBase
        }
    }
}

// MARK: - 3. Budget Streaks, No-Spend Days & Achievement Badges

struct AchievementBadge: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let colorHex: String
    let unlocked: Bool
    let progress: Double
    let statusText: String

    var color: Color { Color(hexString: colorHex) ?? .purple }
}

enum BudgetBadgesEngine {
    static func noSpendDaysThisMonth(
        transactions: [AppTransaction],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        guard let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) else {
            return 0
        }
        let todayStart = calendar.startOfDay(for: now)
        let spendDays = Set(
            transactions
                .filter { $0.type == .expense && $0.amount > 0 && $0.date >= monthStart && $0.date <= now }
                .map { calendar.startOfDay(for: $0.date) }
        )
        let elapsedDays = max(1, (calendar.dateComponents([.day], from: monthStart, to: todayStart).day ?? 0) + 1)
        var quiet = 0
        for offset in 0..<elapsedDays {
            if let day = calendar.date(byAdding: .day, value: offset, to: monthStart), !spendDays.contains(day) {
                quiet += 1
            }
        }
        return quiet
    }

    static func noSpendStreak(
        transactions: [AppTransaction],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        let todayStart = calendar.startOfDay(for: now)
        let spendDays = Set(
            transactions
                .filter { $0.type == .expense && $0.amount > 0 && $0.date <= now }
                .map { calendar.startOfDay(for: $0.date) }
        )
        var streak = 0
        for offset in 0..<30 {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: todayStart) else { break }
            if spendDays.contains(day) { break }
            streak += 1
        }
        return streak
    }

    static func evaluateBadges(
        transactions: [AppTransaction],
        savingsGoals: [SavingsGoal],
        totalBudgetLimit: Double,
        totalExpense: Double,
        totalDebtBalance: Double,
        vaultHealthScore: Int,
        vpnActive: Bool,
        receiptCount: Int,
        workEntriesCount: Int,
        now: Date = Date()
    ) -> [AchievementBadge] {
        let quietDays = noSpendDaysThisMonth(transactions: transactions, now: now)
        let streak = noSpendStreak(transactions: transactions, now: now)
        let goalMaxProgress = savingsGoals.map(\.progress).max() ?? 0
        let totalSaved = savingsGoals.reduce(0.0) { $0 + max(0, $1.currentAmount) }
        let underPace = totalBudgetLimit > 0 && totalExpense <= totalBudgetLimit

        return [
            AchievementBadge(
                id: "quiet-5",
                title: "Quiet Spender",
                subtitle: "Hit 5+ No-Spend days this month",
                icon: "moon.stars.fill",
                colorHex: "10B981",
                unlocked: quietDays >= 5,
                progress: min(1.0, Double(quietDays) / 5.0),
                statusText: "\(quietDays)/5 days"
            ),
            AchievementBadge(
                id: "streak-3",
                title: "Streak Keeper",
                subtitle: "3 consecutive zero-spend days",
                icon: "flame.fill",
                colorHex: "F97316",
                unlocked: streak >= 3,
                progress: min(1.0, Double(streak) / 3.0),
                statusText: "\(streak)/3 days"
            ),
            AchievementBadge(
                id: "pace-master",
                title: "Green Pacer",
                subtitle: "Keep monthly spending inside limits",
                icon: "checkmark.seal.fill",
                colorHex: "22C55E",
                unlocked: underPace,
                progress: totalBudgetLimit > 0 ? (underPace ? 1.0 : max(0.2, 1.0 - (totalExpense - totalBudgetLimit) / max(1, totalBudgetLimit))) : 0,
                statusText: underPace ? "On track" : (totalBudgetLimit > 0 ? "Over cap" : "Set budget")
            ),
            AchievementBadge(
                id: "goal-builder",
                title: "Goal Builder",
                subtitle: "Reach 50% on a goal or save CA$500",
                icon: "target",
                colorHex: "3B82F6",
                unlocked: goalMaxProgress >= 0.5 || totalSaved >= 500,
                progress: min(1.0, max(goalMaxProgress / 0.5, totalSaved / 500.0)),
                statusText: "\(Int((min(1.0, max(goalMaxProgress, totalSaved / 500.0)) * 100).rounded()))%"
            ),
            AchievementBadge(
                id: "vault-guardian",
                title: "Vault Guardian",
                subtitle: "Password health 85%+ or VPN Shield active",
                icon: "lock.shield.fill",
                colorHex: "06B6D4",
                unlocked: vpnActive || vaultHealthScore >= 85,
                progress: vpnActive ? 1.0 : min(1.0, Double(vaultHealthScore) / 85.0),
                statusText: vpnActive ? "Shield On" : "\(vaultHealthScore)%"
            ),
            AchievementBadge(
                id: "debt-fighter",
                title: "Debt Terminator",
                subtitle: "Keep debt clear or log steady payments",
                icon: "bolt.shield.fill",
                colorHex: "A855F7",
                unlocked: totalDebtBalance <= 0 && !transactions.isEmpty,
                progress: totalDebtBalance <= 0 ? (transactions.isEmpty ? 0.2 : 1.0) : 0.45,
                statusText: totalDebtBalance <= 0 ? "Debt Free" : "In progress"
            ),
            AchievementBadge(
                id: "receipt-pro",
                title: "Receipt Archivist",
                subtitle: "Save 3+ warranties or tax receipts",
                icon: "doc.text.image.fill",
                colorHex: "F59E0B",
                unlocked: (receiptCount + workEntriesCount) >= 3,
                progress: min(1.0, Double(receiptCount + workEntriesCount) / 3.0),
                statusText: "\(receiptCount + workEntriesCount)/3 saved"
            ),
            AchievementBadge(
                id: "super-logger",
                title: "Ledger Master",
                subtitle: "Log 10+ tracked transactions",
                icon: "star.circle.fill",
                colorHex: "EC4899",
                unlocked: transactions.count >= 10,
                progress: min(1.0, Double(transactions.count) / 10.0),
                statusText: "\(min(10, transactions.count))/10"
            )
        ]
    }
}

// MARK: - 4. Focus, Streaks & Badges View (Power Tool)

struct FocusAndBadgesView: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var clock = ClockStudioStore.shared
    @State private var timerStartedBanner: String?

    private var quietDays: Int {
        BudgetBadgesEngine.noSpendDaysThisMonth(transactions: store.transactions)
    }

    private var streakDays: Int {
        BudgetBadgesEngine.noSpendStreak(transactions: store.transactions)
    }

    private var badges: [AchievementBadge] {
        let vault = BudgetSharedBridge.vaultMetrics()
        return BudgetBadgesEngine.evaluateBadges(
            transactions: store.transactions,
            savingsGoals: store.savingsGoals,
            totalBudgetLimit: store.totalBudgetLimit,
            totalExpense: store.totalExpense,
            totalDebtBalance: store.totalDebtBalance,
            vaultHealthScore: vault.healthScore,
            vpnActive: BudgetSharedBridge.isVPNShieldActive(),
            receiptCount: store.growth.keptReceipts.count,
            workEntriesCount: store.growth.workLog.pay.count + store.growth.workLog.costs.count
        )
    }

    private var unlockedCount: Int { badges.filter(\.unlocked).count }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView {
                    VStack(spacing: 16) {
                        heroCard
                        pomodoroFocusCard
                        badgesGridCard
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle(store.l("Focus, Streaks & Badges"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    AskBuddyButton()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                BuddySceneView(
                    place: unlockedCount >= 4 ? .grow : .money,
                    picture: Image(SeasonLook.outfit(.current).buddy),
                    globe: H2Theme.globe(.money),
                    ground: .clear,
                    hasLightFace: SeasonLook.outfit(.current) == .white
                )
                .frame(width: 72, height: 72)

                VStack(alignment: .leading, spacing: 4) {
                    Text("\(unlockedCount) / \(badges.count) \(store.l("Badges Unlocked"))")
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("\(quietDays) \(store.l("No-Spend Days")) · \(streakDays)d \(store.l("active streak"))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                }
                Spacer()
            }

            ProgressView(value: Double(unlockedCount) / Double(max(1, badges.count)))
                .tint(store.activeAccent.inkHighlight)
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent)
    }

    private var pomodoroFocusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.l("Pomodoro Focus Studio"), systemImage: "timer")
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(.white)
                Spacer()
                if let active = clock.timers.first(where: { $0.isRunning }) {
                    Text(active.label)
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.18), in: Capsule())
                }
            }

            Text(store.l("Start a live focus session synced with Clock Studio, Dynamic Island & Watch."))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                focusButton(label: "Deep Focus", minutes: 25, color: .purple)
                focusButton(label: "Sprint", minutes: 15, color: .cyan)
                focusButton(label: "Study Block", minutes: 45, color: .orange)
                focusButton(label: "Break", minutes: 5, color: .green)
            }

            if let timerStartedBanner {
                Label(timerStartedBanner, systemImage: "checkmark.circle.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.green)
            }
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private func focusButton(label: String, minutes: Int, color: Color) -> some View {
        Button {
            H2Haptic.success()
            clock.startNewTimer(label: label, seconds: TimeInterval(minutes * 60))
            timerStartedBanner = "\(label) (\(minutes)m) started in Clock & Live Activity"
        } label: {
            VStack(spacing: 4) {
                Text("\(minutes)m")
                    .font(.system(.headline, design: .rounded, weight: .black))
                Text(store.l(label))
                    .font(.caption2.bold())
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(color.opacity(0.22), in: .rect(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(color.opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(.h2Press)
    }

    private var badgesGridCard: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(badges) { badge in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: badge.icon)
                            .font(.title3.bold())
                            .foregroundStyle(badge.unlocked ? badge.color : .secondary)
                            .frame(width: 36, height: 36)
                            .background((badge.unlocked ? badge.color : Color.gray).opacity(0.18), in: .circle)
                        Spacer()
                        Text(badge.statusText)
                            .font(.caption2.bold())
                            .foregroundStyle(badge.unlocked ? .green : .secondary)
                    }

                    Text(store.l(badge.title))
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(store.l(badge.subtitle))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)

                    ProgressView(value: badge.progress)
                        .tint(badge.unlocked ? badge.color : .gray)
                }
                .padding(12)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent, glow: badge.unlocked ? 0.28 : 0.06)
                .opacity(badge.unlocked ? 1.0 : 0.78)
            }
        }
    }
}
