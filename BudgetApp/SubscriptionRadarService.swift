import Foundation

/// A recurring charge spotted in the ledger.
struct DetectedSubscription: Identifiable, Hashable, Sendable {
    enum Cadence: String, Sendable {
        case weekly = "Weekly"
        case monthly = "Monthly"
        case yearly = "Yearly"
        case unknown = "Recurring"

        /// Multiplier that converts one charge into a monthly-equivalent cost.
        var monthlyFactor: Double {
            switch self {
            case .weekly: return 52.0 / 12.0
            case .monthly, .unknown: return 1
            case .yearly: return 1.0 / 12.0
            }
        }
    }

    var id: String { merchantKey }
    let merchantKey: String
    let displayName: String
    let serviceFamily: String?
    let latestAmount: Double
    let previousAmount: Double?
    let occurrences: Int
    let lastChargeDate: Date
    let nextExpectedDate: Date?
    let cadence: Cadence
    let isKnownService: Bool
    /// Same merchant charged more than once inside one cycle (≤ 5 days apart).
    let hasDuplicateCharge: Bool
    let isTrackedAsBill: Bool
    let iconName: String

    var dayOfMonth: Int { Calendar.current.component(.day, from: lastChargeDate) }

    var priceChange: Double {
        guard let previousAmount else { return 0 }
        return latestAmount - previousAmount
    }

    /// Price went up by more than 2% and at least 50¢ versus the previous charge.
    var isPriceHike: Bool {
        guard let previousAmount, previousAmount > 0 else { return false }
        return priceChange >= 0.5 && priceChange / previousAmount > 0.02
    }

    var monthlyEquivalent: Double { latestAmount * cadence.monthlyFactor }
    var annualCost: Double { monthlyEquivalent * 12 }
}

enum SubscriptionRadarService {
    private struct KnownService {
        let keywords: [String]
        let name: String
        let family: String
        let icon: String
    }

    private static let knownServices: [KnownService] = [
        KnownService(keywords: ["netflix"], name: "Netflix", family: "Video Streaming", icon: "play.tv.fill"),
        KnownService(keywords: ["disney"], name: "Disney+", family: "Video Streaming", icon: "play.tv.fill"),
        KnownService(keywords: ["crave"], name: "Crave", family: "Video Streaming", icon: "play.tv.fill"),
        KnownService(keywords: ["prime video", "amazon prime", "amzn prime"], name: "Amazon Prime", family: "Video Streaming", icon: "shippingbox.fill"),
        KnownService(keywords: ["hulu"], name: "Hulu", family: "Video Streaming", icon: "play.tv.fill"),
        KnownService(keywords: ["paramount"], name: "Paramount+", family: "Video Streaming", icon: "play.tv.fill"),
        KnownService(keywords: ["crunchyroll"], name: "Crunchyroll", family: "Video Streaming", icon: "play.tv.fill"),
        KnownService(keywords: ["youtube premium", "youtube"], name: "YouTube Premium", family: "Video Streaming", icon: "play.rectangle.fill"),
        KnownService(keywords: ["apple tv"], name: "Apple TV+", family: "Video Streaming", icon: "appletv.fill"),
        KnownService(keywords: ["spotify"], name: "Spotify", family: "Music Streaming", icon: "music.note"),
        KnownService(keywords: ["apple music"], name: "Apple Music", family: "Music Streaming", icon: "music.note"),
        KnownService(keywords: ["tidal"], name: "Tidal", family: "Music Streaming", icon: "music.note"),
        KnownService(keywords: ["icloud", "apple com bill", "apple one"], name: "Apple iCloud+/One", family: "Cloud Storage", icon: "icloud.fill"),
        KnownService(keywords: ["google storage", "google one"], name: "Google One", family: "Cloud Storage", icon: "externaldrive.fill.badge.icloud"),
        KnownService(keywords: ["dropbox"], name: "Dropbox", family: "Cloud Storage", icon: "externaldrive.fill"),
        KnownService(keywords: ["chatgpt", "openai"], name: "ChatGPT", family: "AI Assistants", icon: "sparkles"),
        KnownService(keywords: ["claude", "anthropic"], name: "Claude", family: "AI Assistants", icon: "sparkles"),
        KnownService(keywords: ["adobe"], name: "Adobe", family: "Creative Software", icon: "paintbrush.fill"),
        KnownService(keywords: ["microsoft", "xbox"], name: "Microsoft / Xbox", family: "Software & Gaming", icon: "gamecontroller.fill"),
        KnownService(keywords: ["playstation", "psn"], name: "PlayStation Plus", family: "Software & Gaming", icon: "gamecontroller.fill"),
        KnownService(keywords: ["goodlife", "planet fitness", "fit4less", "anytime fitness", "gym", "ymca"], name: "Gym Membership", family: "Fitness", icon: "dumbbell.fill"),
        KnownService(keywords: ["rogers", "bell", "telus", "fido", "koodo", "virgin plus", "freedom mobile", "public mobile", "chatr", "lucky mobile", "videotron", "omantel", "ooredoo"], name: "Mobile / Internet", family: "Telecom", icon: "antenna.radiowaves.left.and.right"),
        KnownService(keywords: ["uber one", "doordash dashpass", "skip plus"], name: "Delivery Membership", family: "Delivery", icon: "bag.fill"),
        KnownService(keywords: ["costco membership", "costco annual"], name: "Costco Membership", family: "Memberships", icon: "cart.fill")
    ]

    private static func knownService(for normalized: String) -> KnownService? {
        knownServices.first { service in
            service.keywords.contains { normalized.contains($0) }
        }
    }

    /// Words in a category's name that mean everyday spending. People go back to the same café, gas station or
    /// store all the time, and that isn't a subscription.
    static let everydayCategoryWords = [
        "Food", "Grocer", "Eating", "Dining", "Restaurant", "Gas", "Fuel", "Transit", "Transport", "Rides",
        "Shopping", "Charity", "Zakat", "Money Sent", "Debt", "Fines"
    ]

    /// Finds recurring charges: a known service seen at least once, or any other merchant that charges a steady
    /// amount at a regular (weekly / monthly / yearly) interval. `everyday` holds the categories to leave out.
    static func detect(
        transactions: [AppTransaction],
        bills: [MonthlyBill],
        everyday: Set<UUID> = [],
        now: Date = Date()
    ) -> [DetectedSubscription] {
        let calendar = Calendar.current
        let expenses = transactions.filter { $0.type == .expense && $0.amount > 0 && $0.splitId == nil }
        let grouped = Dictionary(grouping: expenses) { MerchantNormalizer.merchantKey($0.title) }
        let billKeys = Set(bills.map { MerchantNormalizer.merchantKey($0.name) })
        let billNames = bills.map { MerchantNormalizer.normalize($0.name) }

        var results: [DetectedSubscription] = []
        for (key, txs) in grouped where !key.isEmpty {
            let sorted = txs.sorted { $0.date < $1.date }
            guard let latest = sorted.last else { continue }
            let normalized = MerchantNormalizer.normalize(latest.title)
            let known = knownService(for: normalized)

            // Intervals between consecutive charges, in days.
            let intervals = zip(sorted, sorted.dropFirst()).map { pair in
                pair.1.date.timeIntervalSince(pair.0.date) / 86_400
            }
            let regularIntervals = intervals.filter { $0 > 5 }
            let medianInterval = regularIntervals.sorted().dropFirst(regularIntervals.count / 2).first

            let cadence: DetectedSubscription.Cadence = {
                guard let medianInterval else { return known != nil || latest.isRecurring ? .monthly : .unknown }
                switch medianInterval {
                case 5...9: return .weekly
                case 25...35: return .monthly
                case 350...380: return .yearly
                default: return .unknown
                }
            }()

            // A subscription charges about the same amount each time, and most of its charges are evenly spaced.
            let steady = sorted.filter { abs($0.amount - latest.amount) <= max(latest.amount * 0.05, 0.5) }
            let spacing: ClosedRange<Double> = switch cadence {
            case .weekly: 5...9
            case .yearly: 350...380
            default: 25...35
            }
            let onTime = intervals.filter { spacing.contains($0) }
            let isRegularRepeat = cadence != .unknown && steady.count >= 2
                && Double(steady.count) >= Double(sorted.count) * 0.6
                && Double(onTime.count) >= Double(intervals.count) * 0.6
                && !everyday.contains(latest.categoryId)
                && !normalized.contains("overlimit")
            guard known != nil || isRegularRepeat else { continue }

            let previous = sorted.dropLast().last(where: { !(calendar.isDate($0.date, inSameDayAs: latest.date)) })
            let hasDuplicate = intervals.contains { $0 <= 5 } && cadence != .weekly

            let nextExpected: Date? = {
                switch cadence {
                case .weekly: return calendar.date(byAdding: .day, value: 7, to: latest.date)
                case .monthly: return calendar.date(byAdding: .month, value: 1, to: latest.date)
                case .yearly: return calendar.date(byAdding: .year, value: 1, to: latest.date)
                case .unknown: return nil
                }
            }()

            let tracked = billKeys.contains(key)
                || billNames.contains { !$0.isEmpty && (normalized.contains($0) || $0.contains(key)) }

            results.append(
                DetectedSubscription(
                    merchantKey: key,
                    displayName: known?.name ?? latest.title,
                    serviceFamily: known?.family,
                    latestAmount: latest.amount,
                    previousAmount: previous?.amount,
                    occurrences: sorted.count,
                    lastChargeDate: latest.date,
                    nextExpectedDate: nextExpected,
                    cadence: cadence,
                    isKnownService: known != nil,
                    hasDuplicateCharge: hasDuplicate,
                    isTrackedAsBill: tracked,
                    iconName: known?.icon ?? "repeat.circle.fill"
                )
            )
        }
        return results.sorted { lhs, rhs in
            if lhs.isTrackedAsBill != rhs.isTrackedAsBill { return !lhs.isTrackedAsBill }
            return lhs.monthlyEquivalent > rhs.monthlyEquivalent
        }
    }

    /// Service families with more than one active subscription (e.g. Netflix + Crave + Disney+).
    static func overlappingFamilies(in subscriptions: [DetectedSubscription]) -> [String: [DetectedSubscription]] {
        let byFamily = Dictionary(grouping: subscriptions.filter { $0.serviceFamily != nil }) { $0.serviceFamily ?? "" }
        return byFamily.filter { $0.value.count > 1 && $0.key != "Telecom" }
    }

    /// The tracked bills that belong to a subscription.
    static func bills(for subscription: DetectedSubscription, in bills: [MonthlyBill]) -> [MonthlyBill] {
        bills.filter { bill in
            MerchantNormalizer.merchantKey(bill.name) == subscription.merchantKey
                || bill.name.caseInsensitiveCompare(subscription.displayName) == .orderedSame
        }
    }

    static func makeBill(from subscription: DetectedSubscription) -> MonthlyBill {
        MonthlyBill(
            name: subscription.displayName,
            amount: subscription.monthlyEquivalent.roundedToCents,
            dayOfMonth: min(max(subscription.dayOfMonth, 1), 28),
            group: subscription.serviceFamily == "Telecom" ? "Utility" : "Subscription",
            iconName: subscription.iconName,
            colorHex: "A855F7"
        )
    }
}

struct SubscriptionRadarSummary: Equatable, Sendable {
    let activeCount: Int
    let monthlyTotal: Double
    let annualTotal: Double
    let priceHikeCount: Int
    let duplicateCount: Int
    let alertSummary: String?
    let endingSoonTrialSummary: String?
}

extension SubscriptionRadarService {
    static func summary(
        transactions: [AppTransaction],
        bills: [MonthlyBill],
        freeTrials: [FreeTrial] = [],
        categories: [BudgetCategory] = [],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> SubscriptionRadarSummary {
        let everydayIds = Set(
            categories
                .filter { cat in everydayCategoryWords.contains { cat.name.localizedCaseInsensitiveContains($0) } }
                .map(\.id)
        )
        let detected = detect(transactions: transactions, bills: bills, everyday: everydayIds, now: now)
        let monthlyFromDetected = detected.reduce(0.0) { $0 + $1.monthlyEquivalent }
        let trackedSubBills = bills.filter {
            $0.group.localizedCaseInsensitiveContains("sub")
        }
        let detectedKeys = Set(detected.map(\.merchantKey))
        let extraBillsMonthly = trackedSubBills
            .filter { !detectedKeys.contains(MerchantNormalizer.merchantKey($0.name)) }
            .reduce(0.0) { $0 + max(0, $1.netAmount) }

        let totalMonthly = monthlyFromDetected + extraBillsMonthly
        let totalCount = detected.count + trackedSubBills.filter { !detectedKeys.contains(MerchantNormalizer.merchantKey($0.name)) }.count
        let hikes = detected.filter(\.isPriceHike)
        let dupes = detected.filter(\.hasDuplicateCharge)

        let alertText: String? = {
            if let hike = hikes.first {
                return "\(hike.displayName) +\(BudgetSharedBridge.formatCurrency(hike.priceChange, compact: true))"
            }
            if let dupe = dupes.first {
                return "Possible double charge: \(dupe.displayName)"
            }
            return nil
        }()

        let today = calendar.startOfDay(for: now)
        let endingTrial = freeTrials
            .filter { $0.ends >= today }
            .sorted { $0.ends < $1.ends }
            .compactMap { trial -> String? in
                let days = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: trial.ends)).day ?? 99
                guard days <= 3 else { return nil }
                if days == 0 { return "\(trial.name) ends today" }
                if days == 1 { return "\(trial.name) ends tomorrow" }
                return "\(trial.name) ends in \(days)d"
            }
            .first

        return SubscriptionRadarSummary(
            activeCount: totalCount,
            monthlyTotal: totalMonthly,
            annualTotal: totalMonthly * 12.0,
            priceHikeCount: hikes.count,
            duplicateCount: dupes.count,
            alertSummary: alertText,
            endingSoonTrialSummary: endingTrial
        )
    }
}
