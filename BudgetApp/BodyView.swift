import Charts
import Combine
import SwiftUI
#if canImport(HealthKit) && os(iOS)
import HealthKit
#endif

/// Everything with a goal. The first three grow around Buddy.
enum BodyMeasure: String, Codable, CaseIterable, Identifiable, Sendable {
    case move, exercise, stand, steps, distance, flights, sleep, mindful

    var id: String { rawValue }
    static let vines: [BodyMeasure] = [.move, .exercise, .stand]

    var title: String { switch self { case .move: "Move"; case .exercise: "Exercise"; case .stand: "Stand"; case .steps: "Steps"; case .distance: "Distance"; case .flights: "Stairs"; case .sleep: "Sleep"; case .mindful: "Mindful time" } }
    var unit: String { switch self { case .move: "kcal"; case .exercise, .mindful: "min"; case .stand, .sleep: "h"; case .steps: ""; case .distance: "km"; case .flights: "floors" } }
    var icon: String { switch self { case .move: "flame.fill"; case .exercise: "figure.run"; case .stand: "figure.stand"; case .steps: "shoeprints.fill"; case .distance: "map.fill"; case .flights: "figure.stairs"; case .sleep: "bed.double.fill"; case .mindful: "brain.head.profile" } }
    var tint: Color {
        switch self {
        case .move: H2Theme.pop(Color(red: 1, green: 0.62, blue: 0.25))
        case .exercise: Color(red: 0.55, green: 0.94, blue: 0.69)
        case .stand: Color(red: 0.66, green: 0.86, blue: 1)
        case .steps: H2Theme.pop(Color(red: 1, green: 0.79, blue: 0.24))
        case .distance: Color(red: 0.4, green: 0.85, blue: 0.8)
        case .flights: Color(red: 1, green: 0.56, blue: 0.7)
        case .sleep: Color(red: 0.47, green: 0.47, blue: 1)
        case .mindful: Color(red: 0.72, green: 0.6, blue: 1)
        }
    }
    var usualGoal: Double { switch self { case .move: 400; case .exercise: 30; case .stand: 10; case .steps: 8_000; case .distance: 5; case .flights: 8; case .sleep: 8; case .mindful: 10 } }
    /// Goals stay in a range that's fine for most people. More than this is for a coach or doctor.
    var range: ClosedRange<Double> { switch self { case .move: 100...1_500; case .exercise: 5...120; case .stand: 4...16; case .steps: 1_000...25_000; case .distance: 1...25; case .flights: 1...50; case .sleep: 6...10; case .mindful: 1...60 } }
    var step: Double { switch self { case .move: 25; case .exercise: 5; case .stand, .flights, .mindful: 1; case .steps: 500; case .distance, .sleep: 0.5 } }

    func words(_ value: Double) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0...(self == .distance || self == .sleep ? 1 : 0))))
        return unit.isEmpty ? number : "\(number) \(unit)"
    }
}

/// The latest reading of something that doesn't have a goal.
struct BodyVital: Identifiable, Equatable {
    var title: String, icon: String, value: String, date: Date
    var id: String { title }
}

enum BodyMath {
    static func goal(_ measure: BodyMeasure, _ goals: [String: Double]?) -> Double { min(max(goals?[measure.rawValue] ?? measure.usualGoal, measure.range.lowerBound), measure.range.upperBound) }

    /// Days in a row that reached the goal. Today only counts once it's done, so it never breaks a streak early.
    static func streak(_ days: [Date: Double], goal: Double, now: Date = Date(), calendar: Calendar = .current) -> Int {
        var day = calendar.startOfDay(for: now), count = 0
        if (days[day] ?? 0) >= goal { count += 1 }
        while let before = calendar.date(byAdding: .day, value: -1, to: day), (days[before] ?? 0) >= goal { count += 1; day = before }
        return count
    }

    /// Always kind. Nobody gets told off for a slow day.
    static func cheer(_ done: Int, hour: Int) -> String {
        switch done {
        case 3: "All three. Buddy's in full bloom!"
        case 2: "Two down. One little push left."
        case 1: "One done. Nice going."
        default: hour < 11 ? "A fresh start. Even a short walk counts." : hour < 20 ? "Every bit of moving counts." : "Rest is good too. Tomorrow's new."
        }
    }
}

/// Reads what the Health app knows. Nothing is written or saved.
@MainActor
final class BodyBook: ObservableObject {
    static let shared = BodyBook()
    @Published private(set) var days: [BodyMeasure: [Date: Double]] = [:]
    @Published private(set) var vitals: [BodyVital] = []
    @Published private(set) var hasLooked = false
    /// Minutes after midnight, from the last two weeks.
    @Published private(set) var usualBedtime: Int?
    @Published private(set) var isAvailable = true

    func today(_ measure: BodyMeasure) -> Double { days[measure]?[Calendar.current.startOfDay(for: Date())] ?? 0 }
    func clear() { (days, vitals, hasLooked) = ([:], [], false) }

    func load(now: Date = Date()) async {
        #if canImport(HealthKit) && os(iOS)
        guard HKHealthStore.isHealthDataAvailable() else { (isAvailable, hasLooked) = (false, true); return }
        let health = HKHealthStore(), calendar = Calendar.current, today = calendar.startOfDay(for: now)
        let sums: [(BodyMeasure, HKQuantityType, HKUnit)] = [
            (.move, HKQuantityType(.activeEnergyBurned), .kilocalorie()), (.exercise, HKQuantityType(.appleExerciseTime), .minute()), (.steps, HKQuantityType(.stepCount), .count()),
            (.distance, HKQuantityType(.distanceWalkingRunning), .meterUnit(with: .kilo)), (.flights, HKQuantityType(.flightsClimbed), .count())
        ]
        let beats = HKUnit.count().unitDivided(by: .minute())
        let latest: [(String, String, HKQuantityType, HKUnit, (Double) -> String)] = [
            ("Heart rate", "heart.fill", HKQuantityType(.heartRate), beats, { "\(Int($0.rounded())) bpm" }),
            ("Resting heart rate", "heart.text.square.fill", HKQuantityType(.restingHeartRate), beats, { "\(Int($0.rounded())) bpm" }),
            ("Walking heart rate", "figure.walk", HKQuantityType(.walkingHeartRateAverage), beats, { "\(Int($0.rounded())) bpm" }),
            ("Heart variability", "waveform.path.ecg", HKQuantityType(.heartRateVariabilitySDNN), .secondUnit(with: .milli), { "\(Int($0.rounded())) ms" }),
            ("Blood oxygen", "lungs.fill", HKQuantityType(.oxygenSaturation), .percent(), { "\(Int(($0 * 100).rounded()))%" }),
            ("Breathing rate", "wind", HKQuantityType(.respiratoryRate), beats, { "\($0.formatted(.number.precision(.fractionLength(0...1)))) /min" }),
            ("Cardio fitness", "bolt.heart.fill", HKQuantityType(.vo2Max), HKUnit(from: "ml/kg*min"), { "\($0.formatted(.number.precision(.fractionLength(0...1)))) VO₂ max" }),
            ("Headphone sound", "headphones", HKQuantityType(.headphoneAudioExposure), .decibelAWeightedSoundPressureLevel(), { "\(Int($0.rounded())) dB" })
        ]
        let sleep = HKCategoryType(.sleepAnalysis), stand = HKCategoryType(.appleStandHour), mindful = HKCategoryType(.mindfulSession)
        let types = Set(sums.map { $0.1 as HKObjectType } + latest.map { $0.2 as HKObjectType } + [sleep, stand, mindful])
        do { try await health.requestAuthorization(toShare: [], read: types) } catch { (isAvailable, hasLooked) = (false, true); return }

        let from = calendar.date(byAdding: .day, value: -29, to: today) ?? today, range = HKQuery.predicateForSamples(withStart: from, end: now)
        var found: [BodyMeasure: [Date: Double]] = [:]
        for (measure, type, unit) in sums {
            let query = HKStatisticsCollectionQueryDescriptor(predicate: .quantitySample(type: type, predicate: range), options: .cumulativeSum, anchorDate: today, intervalComponents: DateComponents(day: 1))
            guard let result = try? await query.result(for: health) else { continue }
            for day in result.statistics() { if let sum = day.sumQuantity() { found[measure, default: [:]][calendar.startOfDay(for: day.startDate)] = sum.doubleValue(for: unit) } }
        }
        func samples(_ type: HKCategoryType, _ start: Date) async -> [HKCategorySample] {
            (try? await HKSampleQueryDescriptor(predicates: [.categorySample(type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: now))], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: health)) ?? []
        }
        for hour in await samples(stand, from) where hour.value == HKCategoryValueAppleStandHour.stood.rawValue { found[.stand, default: [:]][calendar.startOfDay(for: hour.startDate), default: 0] += 1 }
        for session in await samples(mindful, from) { found[.mindful, default: [:]][calendar.startOfDay(for: session.startDate), default: 0] += session.endDate.timeIntervalSince(session.startDate) / 60 }
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let slept = await samples(sleep, from.addingTimeInterval(-21_600)).filter { asleep.contains($0.value) }
        usualBedtime = Bedtime.usual(slept.map(\.startDate).filter { $0 > now.addingTimeInterval(-14 * 86_400) })
        found[.sleep] = BodyReader.sleepByNight(slept.map { DateInterval(start: $0.startDate, end: $0.endDate) }).mapValues { $0 / 3_600 }

        var newest: [BodyVital] = []
        for (title, icon, type, unit, words) in latest {
            let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: type)], sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)], limit: 1)
            if let sample = try? await query.result(for: health).first { newest.append(BodyVital(title: title, icon: icon, value: words(sample.quantity.doubleValue(for: unit)), date: sample.endDate)) }
        }
        (days, vitals, hasLooked) = (found, newest, true)
        #else
        (isAvailable, hasLooked) = (false, true)
        #endif
    }

    /// Only the three vines & steps, & only when the person asked for the widget.
    func share(_ data: HealthData, now: Date = Date()) {
        guard data.showsBodyWidget == true, hasLooked else { return }
        var saved: [String: Any] = ["day": Calendar.current.startOfDay(for: now).timeIntervalSince1970]
        for measure in BodyMeasure.vines + [.steps] { saved[measure.rawValue] = [today(measure), BodyMath.goal(measure, data.bodyGoals)] }
        SharedBuddy.save(body: saved)
    }
}

// MARK: - The page

struct BodySection: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @ObservedObject private var book = BodyBook.shared
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    @State private var open: BodyMeasure?

    private func part(_ measure: BodyMeasure) -> Double { book.today(measure) / BodyMath.goal(measure, vault.data.bodyGoals) }

    var body: some View {
        VStack(spacing: 16) {
            if !book.isAvailable {
                HalalCard { Text(store.l("Apple Health isn't available here.")).font(.subheadline).foregroundStyle(.secondary) }
            } else if !book.hasLooked {
                HalalCard { ProgressView().frame(maxWidth: .infinity) }
            } else {
                today
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(BodyMeasure.allCases.filter { !BodyMeasure.vines.contains($0) }) { tile($0) }
                }
                .padding(.horizontal)
                heart
                BedtimeCard()
                HalalCard {
                    Toggle(store.l("Show today on my widgets"), isOn: Binding(get: { vault.data.showsBodyWidget == true }, set: { isOn in
                        vault.change { $0.showsBodyWidget = isOn }
                        if isOn { book.share(vault.data) } else { SharedBuddy.save(body: nil) }
                    })).font(.headline).tint(store.activeAccent.primary)
                    Text(store.l("Only move, exercise, stand & steps leave the locked page, and only on this iPhone. Read from Apple Health when you open this. BUDget doesn't save the rest.")).font(.caption).foregroundStyle(.secondary)
                    if book.days.isEmpty { Text(store.l("Nothing yet. Check that BUDget is allowed in the Health app, under Sharing.")).font(.caption).foregroundStyle(H2Theme.notice) }
                }
            }
        }
        .task { await book.load(); book.share(vault.data) }
        .onDisappear { book.clear() }
        .sheet(item: $open) { BodyMeasureView(measure: $0).h2Sheet(store) }
    }

    private var today: some View {
        HalalCard {
            Text(store.l(BodyMath.cheer(BodyMeasure.vines.filter { part($0) >= 1 }.count, hour: Calendar.current.component(.hour, from: Date())))).h2Heading()
            BuddyVines(parts: BodyMeasure.vines.map { ($0.tint, part($0)) }, picture: Image(SeasonLook.outfit(icon).buddy), hasLightFace: SeasonLook.outfit(icon) == .white)
                .frame(maxWidth: 340).frame(maxWidth: .infinity).accessibilityHidden(true)
            HStack(alignment: .top) {
                ForEach(BodyMeasure.vines) { measure in
                    Button { open = measure } label: {
                        VStack(spacing: 3) {
                            Label(store.l(measure.title), systemImage: measure.icon).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(measure.tint)
                            RollingText(measure.words(book.today(measure))).font(.system(size: 21, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                            Text("\(store.l("of")) \(measure.words(BodyMath.goal(measure, vault.data.bodyGoals)))").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 64).contentShape(.rect).accessibilityElement(children: .combine)
                    }
                    .buttonStyle(.h2Press)
                }
            }
        }
    }

    private func tile(_ measure: BodyMeasure) -> some View {
        Button { open = measure } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label(store.l(measure.title), systemImage: measure.icon).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(measure.tint)
                RollingText(measure.words(book.today(measure))).font(.system(size: 28, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                GeometryReader { box in
                    Capsule().fill(measure.tint.opacity(0.2))
                    Capsule().fill(measure.tint).frame(width: max(8, box.size.width * min(1, part(measure))))
                }
                .frame(height: 8)
                Text("\(store.l("Goal")) \(measure.words(BodyMath.goal(measure, vault.data.bodyGoals)))").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
            }
            .padding(18).frame(maxWidth: .infinity, minHeight: 138, alignment: .topLeading)
            .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 30, style: .continuous))
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.h2Press)
    }

    @ViewBuilder private var heart: some View {
        if !book.vitals.isEmpty {
            HalalCard {
                Text(store.l("Heart & body")).h2Heading()
                ForEach(book.vitals) { vital in
                    HStack(spacing: 12) {
                        Image(systemName: vital.icon).font(.system(size: 17, weight: .bold)).foregroundStyle(BodyMeasure.flights.tint).frame(width: 28)
                        VStack(alignment: .leading, spacing: 1) { Text(store.l(vital.title)).font(.headline); Text(vital.date.formatted(.relative(presentation: .named).locale(store.activeAppLocale))).font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        Text(vital.value).font(.system(size: 18, weight: .heavy, design: .rounded))
                    }
                    .frame(minHeight: 48).accessibilityElement(children: .combine)
                }
                Text(store.l("These are readings, not a diagnosis. If something worries you, talk to a doctor.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// One thing up close: today, the last week or month, your streak & your goal.
struct BodyMeasureView: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @ObservedObject private var book = BodyBook.shared
    let measure: BodyMeasure
    @State private var span = 7

    var body: some View {
        let goal = BodyMath.goal(measure, vault.data.bodyGoals), all = book.days[measure] ?? [:], today = Calendar.current.startOfDay(for: Date())
        let days = (0..<span).reversed().compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: today) }.map { (day: $0, value: all[$0] ?? 0) }
        let counted = days.map(\.value).filter { $0 > 0 }
        ToolPage(title: measure.title) {
            HalalCard {
                RollingText(measure.words(book.today(measure))).font(.system(size: 52, weight: .heavy, design: .rounded)).foregroundStyle(measure.tint).lineLimit(1).minimumScaleFactor(0.5)
                Text(book.today(measure) >= goal ? store.l("Goal reached. Nice!") : "\(measure.words(goal - book.today(measure))) \(store.l("to go"))").font(.headline).foregroundStyle(.secondary)
            }
            HalalCard {
                PillPicker(selection: $span, options: [(7, store.l("Week")), (30, store.l("Month"))])
                Chart(days, id: \.day) { item in
                    BarMark(x: .value("Day", item.day, unit: .day), y: .value(measure.title, item.value), width: .ratio(0.7)).foregroundStyle(item.value >= goal ? measure.tint : measure.tint.opacity(0.4)).cornerRadius(6)
                    RuleMark(y: .value("Goal", goal)).lineStyle(StrokeStyle(lineWidth: 2, dash: [5])).foregroundStyle(.secondary)
                }
                .chartXAxis { AxisMarks(values: .stride(by: .day, count: span == 7 ? 1 : 7)) { _ in AxisValueLabel(format: span == 7 ? .dateTime.weekday(.narrow) : .dateTime.month(.abbreviated).day()) } }
                .frame(height: 190)
                HStack {
                    HealthNumber("Average", counted.isEmpty ? "—" : measure.words(counted.reduce(0, +) / Double(counted.count)))
                    HealthNumber("Best", counted.max().map(measure.words) ?? "—")
                    HealthNumber("Streak", "\(BodyMath.streak(all, goal: goal))")
                }
            }
            if measure == .sleep { BedtimeCard() }
            HalalCard {
                Text(store.l("My goal")).h2Heading()
                HStack(spacing: 16) {
                    button("minus", goal - measure.step)
                    Text(measure.words(goal)).font(.system(size: 34, weight: .heavy, design: .rounded)).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity)
                    button("plus", goal + measure.step)
                }
                Text(store.l("Pick something that fits your day. A rest day is fine too.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func button(_ icon: String, _ value: Double) -> some View {
        Button {
            withAnimation { vault.change { data in data.bodyGoals = (data.bodyGoals ?? [:]).merging([measure.rawValue: min(max(value, measure.range.lowerBound), measure.range.upperBound)]) { $1 } } }
            H2Haptic.tap()
            book.share(vault.data)
        } label: { Image(systemName: icon).font(.system(size: 24, weight: .heavy)).foregroundStyle(.black).frame(width: 60, height: 60).background(measure.tint, in: .circle) }
            .buttonStyle(.h2Press).disabled(!measure.range.contains(value)).accessibilityLabel(store.l(icon == "plus" ? "More" : "Less"))
    }
}
