import SwiftUI

/// Guesses the next pay from the hours someone worked.
enum PayEstimate {
    struct Result: Equatable { var before: Double, takeHome: Double; /** False when there was no past pay to learn the deductions from. */ var knowsDeductions: Bool }

    private static func median(_ list: [Double]) -> Double? {
        guard !list.isEmpty else { return nil }
        let sorted = list.sorted(), middle = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    }

    /// The saved rate, or what an hour usually paid. The middle value is used, so one bonus or holiday pay doesn't raise later guesses.
    static func rate(_ job: WorkJob, _ pay: [PayEntry]) -> Double? {
        job.hourlyRate > 0 ? job.hourlyRate : median(pay.filter { $0.jobID == job.id && $0.hours > 0 && $0.earned > 0 }.sorted { $0.date > $1.date }.prefix(8).map { $0.earned / $0.hours })
    }

    /// `extra` is a bonus or holiday pay. It counts once, in this pay only.
    static func guess(_ job: WorkJob, hours: Double, extra: Double = 0, pay: [PayEntry]) -> Result? {
        guard hours > 0, hours <= 400, let rate = rate(job, pay) else { return nil }
        let before = hours * rate + max(0, extra)
        let kept = median(pay.filter { $0.jobID == job.id && $0.earned > 0 && $0.takenOff > 0 && $0.takenOff < $0.earned }.sorted { $0.date > $1.date }.prefix(8).map { 1 - $0.takenOff / $0.earned })
        return Result(before: before, takeHome: before * (kept ?? 1), knowsDeductions: kept != nil || job.isSelfEmployed)
    }
}

struct PayEstimateCard: View {
    @EnvironmentObject private var store: AppDataStore
    @Binding var pay: String
    @State private var jobID: UUID?
    @State private var hours = ""
    @State private var extra = ""

    var body: some View {
        let jobs = store.growth.workLog.jobs.filter { PayEstimate.rate($0, store.growth.workLog.pay) != nil }
        if !jobs.isEmpty {
            HalalCard {
                Text(store.l("Not paid yet?")).h2Heading()
                Text(store.l("Enter your hours, and Buddy guesses your pay.")).font(.subheadline).foregroundStyle(.secondary)
                if jobs.count > 1 { PillPicker(selection: Binding(get: { job(jobs).id }, set: { jobID = $0 }), options: jobs.map { ($0.id, $0.name) }) }
                AmountRow("Hours", text: $hours)
                AmountRow("Bonus or holiday pay", text: $extra)
                if let result = PayEstimate.guess(job(jobs), hours: HalalMath.amount(hours) ?? 0, extra: HalalMath.amount(extra) ?? 0, pay: store.growth.workLog.pay) {
                    HStack { HealthNumber("Before tax", store.money(result.before)); HealthNumber("You'd get about", store.money(result.takeHome)) }
                    Text(store.l(result.knowsDeductions ? "A guess from your past pay. A bonus counts once and doesn't change later guesses." : "Tax isn't taken off yet. Log a pay stub in Work & Taxes, and the next guess will include it.")).font(.caption).foregroundStyle(.secondary)
                    Button { pay = String(format: "%.2f", result.takeHome); H2Haptic.success() } label: { Text(store.l("Use this")).font(.headline).frame(maxWidth: .infinity, minHeight: 44) }
                        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).tint(store.activeAccent.primary)
                }
            }
        }
    }

    private func job(_ jobs: [WorkJob]) -> WorkJob { jobs.first { $0.id == jobID } ?? jobs[0] }
}

/// Notices a store you keep going to when its rewards card isn't in your vault.
enum RewardsHint {
    struct Hint: Equatable, Identifiable { var program: String, store: String, visits: Int, spent: Double; var id: String { program } }

    /// Programs that are free to join, & the stores that use them.
    static let programs: [(name: String, words: [String], stores: [String])] = [
        ("PC Optimum", ["optimum"], ["shoppers", "loblaws", "no frills", "superstore", "zehrs", "fortinos", "esso"]),
        ("Scene+", ["scene"], ["cineplex", "sobeys", "freshco", "foodland", "safeway", "rec room", "home hardware"]),
        ("Triangle Rewards", ["triangle", "canadian tire"], ["canadian tire", "sport chek", "mark's", "party city"]),
        ("Moi", ["moi"], ["metro", "food basics", "jean coutu"]),
        ("Tims Rewards", ["tim"], ["tim hortons"]),
        ("Starbucks Rewards", ["starbucks"], ["starbucks"]),
        ("MyMcDonald's Rewards", ["mcdonald"], ["mcdonald"]),
        ("Petro-Points", ["petro"], ["petro-canada", "petro canada"])
    ]

    /// Four visits in 60 days is a habit. One big shop isn't.
    static func find(_ transactions: [AppTransaction], cards: [String], dismissed: Set<String> = [], now: Date = Date()) -> [Hint] {
        let recent = transactions.filter { $0.type == .expense && $0.date <= now && $0.date > now.addingTimeInterval(-60 * 86_400) }
        let owned = cards.map { $0.lowercased() }
        return programs.compactMap { program -> Hint? in
            guard !dismissed.contains(program.name), !owned.contains(where: { card in program.words.contains { card.contains($0) } }) else { return nil }
            let visits = recent.filter { item in program.stores.contains { item.title.lowercased().contains($0) } }
            guard visits.count >= 4, let top = Dictionary(grouping: visits, by: \.title).max(by: { ($0.value.count, $1.key) < ($1.value.count, $0.key) })?.key else { return nil }
            return Hint(program: program.name, store: top, visits: visits.count, spent: visits.reduce(0) { $0 + $1.amount })
        }
        .sorted { ($0.visits, $1.program) > ($1.visits, $0.program) }
    }
}

struct RewardsHintCard: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage("h2_rewards_dismissed_v1") private var dismissed = ""
    let cards: [String]
    var add: (String) -> Void

    var body: some View {
        if let hint = RewardsHint.find(store.transactions, cards: cards, dismissed: Set(dismissed.split(separator: "|").map(String.init))).first {
            HalalCard {
                Text(store.l("You're missing points")).h2Heading()
                Text("\(hint.store): \(hint.visits) \(store.l("times in 60 days")), \(store.money(hint.spent)). \(hint.program) \(store.l("is free to join and could give you points there."))").font(.subheadline)
                HStack {
                    Button(store.l("I have it")) { add(hint.program) }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).tint(store.activeAccent.primary)
                    Button(store.l("Not for me")) { dismissed = (dismissed.split(separator: "|").map(String.init) + [hint.program]).joined(separator: "|"); H2Haptic.tap() }.buttonStyle(.bordered).buttonBorderShape(.capsule)
                }
                .font(.headline)
                Text(store.l("Worked out on your device from what you logged. BUDget isn't paid to suggest it.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
