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

    var title: String {
        switch self {
        case .move: "Move"
        case .exercise: "Exercise"
        case .stand: "Stand"
        case .steps: "Steps"
        case .distance: "Distance"
        case .flights: "Stairs"
        case .sleep: "Sleep"
        case .mindful: "Mindful time"
        }
    }

    var unit: String {
        switch self {
        case .move: "kcal"
        case .exercise, .mindful: "min"
        case .stand, .sleep: "h"
        case .steps: ""
        case .distance: "km"
        case .flights: "floors"
        }
    }

    var icon: String {
        switch self {
        case .move: "flame.fill"
        case .exercise: "figure.run"
        case .stand: "figure.stand"
        case .steps: "shoeprints.fill"
        case .distance: "map.fill"
        case .flights: "figure.stairs"
        case .sleep: "bed.double.fill"
        case .mindful: "brain.head.profile"
        }
    }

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

    var usualGoal: Double {
        switch self {
        case .move: 400
        case .exercise: 30
        case .stand: 10
        case .steps: 8_000
        case .distance: 5
        case .flights: 8
        case .sleep: 8
        case .mindful: 10
        }
    }

    /// Goals stay in a range that's fine for most people. More than this is for a coach or doctor.
    var range: ClosedRange<Double> {
        switch self {
        case .move: 100...1_500
        case .exercise: 5...120
        case .stand: 4...16
        case .steps: 1_000...25_000
        case .distance: 1...25
        case .flights: 1...50
        case .sleep: 6...10
        case .mindful: 1...60
        }
    }

    var step: Double {
        switch self {
        case .move: 25
        case .exercise: 5
        case .stand, .flights, .mindful: 1
        case .steps: 500
        case .distance, .sleep: 0.5
        }
    }

    func words(_ value: Double, prefs: MeasurementPrefs = .current) -> String {
        if self == .distance {
            return prefs.formatDistance(value)
        }
        let number = value.formatted(.number.precision(.fractionLength(0...(self == .sleep ? 1 : 0))))
        return unit.isEmpty ? number : "\(number) \(unit)"
    }
}

struct BodyVitalSample: Identifiable, Equatable {
    var date: Date
    var value: Double
    var id: Date { date }
}

/// The latest reading + historical curve for a Heart & Body vital.
struct BodyVital: Identifiable, Equatable {
    enum Kind: String, Equatable {
        case heartRate, restingHeartRate, walkingHeartRate, hrv, bloodOxygen, breathingRate, cardioFitness, headphoneSound
    }

    var kind: Kind
    var title: String
    var icon: String
    var value: String
    var date: Date
    var latestNumeric: Double = 0
    var samples: [BodyVitalSample] = []

    var id: String { title }

    var tint: Color {
        switch kind {
        case .heartRate, .restingHeartRate, .walkingHeartRate: BodyMeasure.flights.tint
        case .hrv: Color(red: 0.72, green: 0.6, blue: 1)
        case .bloodOxygen: .cyan
        case .breathingRate: .mint
        case .cardioFitness: .orange
        case .headphoneSound: .blue
        }
    }

    var normalRange: ClosedRange<Double>? {
        switch kind {
        case .heartRate: 55...100
        case .restingHeartRate: 50...80
        case .walkingHeartRate: 75...120
        case .hrv: 25...95
        case .bloodOxygen: 95...100
        case .breathingRate: 12...20
        case .cardioFitness: 32...55
        case .headphoneSound: 0...80
        }
    }

    var explanation: String {
        switch kind {
        case .heartRate: "Heart rate shifts naturally through the day with movement, stress, sleep, and caffeine."
        case .restingHeartRate: "A lower steady resting heart rate often reflects good aerobic fitness and recovery."
        case .walkingHeartRate: "Measured by Apple Watch during steady walks."
        case .hrv: "Higher heart rate variability (SDNN) generally signals better rest and recovery capacity."
        case .bloodOxygen: "Typical blood oxygen saturation is between 95% and 100%."
        case .breathingRate: "Normal resting breathing in adults is commonly 12 to 20 breaths per minute."
        case .cardioFitness: "Estimated VO₂ max reflects how well your heart and lungs supply oxygen during effort."
        case .headphoneSound: "Keeping average headphone audio below 80 dB helps protect long-term hearing."
        }
    }

    func formatValue(_ val: Double) -> String {
        switch kind {
        case .heartRate, .restingHeartRate, .walkingHeartRate:
            return "\(Int(val.rounded())) bpm"
        case .hrv:
            return "\(Int(val.rounded())) ms"
        case .bloodOxygen:
            return "\(Int(val.rounded()))%"
        case .breathingRate:
            return "\(val.formatted(.number.precision(.fractionLength(0...1)))) /min"
        case .cardioFitness:
            return "\(val.formatted(.number.precision(.fractionLength(0...1)))) VO₂ max"
        case .headphoneSound:
            return "\(Int(val.rounded())) dB"
        }
    }
}

enum BodyMath {
    static func goal(_ measure: BodyMeasure, _ goals: [String: Double]?) -> Double {
        min(max(goals?[measure.rawValue] ?? measure.usualGoal, measure.range.lowerBound), measure.range.upperBound)
    }

    /// Days in a row that reached the goal. Today only counts once it's done, so it never breaks a streak early.
    static func streak(_ days: [Date: Double], goal: Double, now: Date = Date(), calendar: Calendar = .current) -> Int {
        var day = calendar.startOfDay(for: now)
        var count = 0
        if (days[day] ?? 0) >= goal { count += 1 }
        while let before = calendar.date(byAdding: .day, value: -1, to: day), (days[before] ?? 0) >= goal {
            count += 1
            day = before
        }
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
    @Published private(set) var readiness: HealthMath.ReadinessEstimate?

    func today(_ measure: BodyMeasure) -> Double {
        days[measure]?[Calendar.current.startOfDay(for: Date())] ?? 0
    }

    func clear() {
        (days, vitals, hasLooked, readiness) = ([:], [], false, nil)
    }

    func load(now: Date = Date()) async {
        #if canImport(HealthKit) && os(iOS)
        guard HKHealthStore.isHealthDataAvailable() else { (isAvailable, hasLooked) = (false, true); return }
        let health = HKHealthStore()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)

        let sums: [(BodyMeasure, HKQuantityType, HKUnit)] = [
            (.move, HKQuantityType(.activeEnergyBurned), .kilocalorie()),
            (.exercise, HKQuantityType(.appleExerciseTime), .minute()),
            (.steps, HKQuantityType(.stepCount), .count()),
            (.distance, HKQuantityType(.distanceWalkingRunning), .meterUnit(with: .kilo)),
            (.flights, HKQuantityType(.flightsClimbed), .count())
        ]

        let beats = HKUnit.count().unitDivided(by: .minute())
        let latestDefs: [(BodyVital.Kind, String, String, HKQuantityType, HKUnit, Double)] = [
            (.heartRate, "Heart rate", "heart.fill", HKQuantityType(.heartRate), beats, 1),
            (.restingHeartRate, "Resting heart rate", "heart.text.square.fill", HKQuantityType(.restingHeartRate), beats, 1),
            (.walkingHeartRate, "Walking heart rate", "figure.walk", HKQuantityType(.walkingHeartRateAverage), beats, 1),
            (.hrv, "Heart variability", "waveform.path.ecg", HKQuantityType(.heartRateVariabilitySDNN), .secondUnit(with: .milli), 1),
            (.bloodOxygen, "Blood oxygen", "lungs.fill", HKQuantityType(.oxygenSaturation), .percent(), 100),
            (.breathingRate, "Breathing rate", "wind", HKQuantityType(.respiratoryRate), beats, 1),
            (.cardioFitness, "Cardio fitness", "bolt.heart.fill", HKQuantityType(.vo2Max), HKUnit(from: "ml/kg*min"), 1),
            (.headphoneSound, "Headphone sound", "headphones", HKQuantityType(.headphoneAudioExposure), .decibelAWeightedSoundPressureLevel(), 1)
        ]

        let sleep = HKCategoryType(.sleepAnalysis)
        let stand = HKCategoryType(.appleStandHour)
        let mindful = HKCategoryType(.mindfulSession)
        let types = Set(sums.map { $0.1 as HKObjectType } + latestDefs.map { $0.3 as HKObjectType } + [sleep, stand, mindful])

        do {
            try await health.requestAuthorization(toShare: [], read: types)
        } catch {
            (isAvailable, hasLooked) = (false, true)
            return
        }

        let from = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        let range = HKQuery.predicateForSamples(withStart: from, end: now)
        var found: [BodyMeasure: [Date: Double]] = [:]

        for (measure, type, unit) in sums {
            let query = HKStatisticsCollectionQueryDescriptor(
                predicate: .quantitySample(type: type, predicate: range),
                options: .cumulativeSum,
                anchorDate: today,
                intervalComponents: DateComponents(day: 1)
            )
            guard let result = try? await query.result(for: health) else { continue }
            for day in result.statistics() {
                if let sum = day.sumQuantity() {
                    found[measure, default: [:]][calendar.startOfDay(for: day.startDate)] = sum.doubleValue(for: unit)
                }
            }
        }

        func samples(_ type: HKCategoryType, _ start: Date) async -> [HKCategorySample] {
            (try? await HKSampleQueryDescriptor(
                predicates: [.categorySample(type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: now))],
                sortDescriptors: [SortDescriptor(\.startDate)]
            ).result(for: health)) ?? []
        }

        for hour in await samples(stand, from) where hour.value == HKCategoryValueAppleStandHour.stood.rawValue {
            found[.stand, default: [:]][calendar.startOfDay(for: hour.startDate), default: 0] += 1
        }
        for session in await samples(mindful, from) {
            found[.mindful, default: [:]][calendar.startOfDay(for: session.startDate), default: 0] += session.endDate.timeIntervalSince(session.startDate) / 60
        }

        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let slept = await samples(sleep, from.addingTimeInterval(-21_600)).filter { asleep.contains($0.value) }
        usualBedtime = Bedtime.usual(slept.map(\.startDate).filter { $0 > now.addingTimeInterval(-14 * 86_400) })
        let sleepMap = BodyReader.sleepByNight(slept.map { DateInterval(start: $0.startDate, end: $0.endDate) }).mapValues { $0 / 3_600 }
        found[.sleep] = sleepMap

        let historyFrom = calendar.date(byAdding: .day, value: -89, to: today) ?? from
        let vitalPredicate = HKQuery.predicateForSamples(withStart: historyFrom, end: now)

        var newest: [BodyVital] = []
        var latestRHR: Double?
        var latestHRV: Double?

        for (kind, title, icon, type, unit, scale) in latestDefs {
            let query = HKSampleQueryDescriptor(
                predicates: [.quantitySample(type: type, predicate: vitalPredicate)],
                sortDescriptors: [SortDescriptor(\.startDate, order: .forward)],
                limit: 360
            )
            let rawSamples = (try? await query.result(for: health)) ?? []
            if let last = rawSamples.last {
                let convertedPoints = rawSamples.map { sample in
                    BodyVitalSample(date: sample.endDate, value: sample.quantity.doubleValue(for: unit) * scale)
                }
                let latestVal = last.quantity.doubleValue(for: unit) * scale
                if kind == .restingHeartRate { latestRHR = latestVal }
                if kind == .hrv { latestHRV = latestVal }
                var vital = BodyVital(
                    kind: kind,
                    title: title,
                    icon: icon,
                    value: "",
                    date: last.endDate,
                    latestNumeric: latestVal,
                    samples: convertedPoints
                )
                vital.value = vital.formatValue(latestVal)
                newest.append(vital)
            }
        }

        let todaySleep = sleepMap[today]
        let nonZeroSleep = sleepMap.values.filter { $0 > 0 }
        let usualSleep = nonZeroSleep.isEmpty ? nil : (nonZeroSleep.reduce(0, +) / Double(nonZeroSleep.count))
        let readinessEstimate = HealthMath.recoveryScore(sleepHours: todaySleep, usualSleepHours: usualSleep, rhr: latestRHR, hrv: latestHRV)

        (days, vitals, hasLooked, readiness) = (found, newest, true, readinessEstimate)
        #else
        (isAvailable, hasLooked) = (false, true)
        #endif
    }

    /// Only the three vines, steps, sleep & water, & only when the person asked for the widget.
    func share(_ data: HealthData, now: Date = Date()) {
        guard data.showsBodyWidget == true, hasLooked || !isAvailable else { return }
        var saved: [String: Any] = ["day": Calendar.current.startOfDay(for: now).timeIntervalSince1970]
        for measure in BodyMeasure.vines {
            saved[measure.rawValue] = [today(measure), BodyMath.goal(measure, data.bodyGoals)]
        }
        let stepValue = max(today(.steps), Double(HealthMath.manualSteps(data, on: now) ?? 0))
        saved[BodyMeasure.steps.rawValue] = [stepValue, BodyMath.goal(.steps, data.bodyGoals)]
        let sleepValue = today(.sleep) > 0 ? today(.sleep) : (HealthMath.manualSleepHours(data, on: now) ?? 0)
        saved[BodyMeasure.sleep.rawValue] = [sleepValue, BodyMath.goal(.sleep, data.bodyGoals)]
        saved["water"] = [HealthMath.waterML(data, on: now), max(500, data.waterGoalML ?? HealthMath.defaultWaterGoalML)]
        SharedBuddy.save(body: saved)
        NotificationCenter.default.post(name: .h2SharedTelemetryChanged, object: nil)
    }
}

// MARK: - The page

struct BodySection: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @ObservedObject private var book = BodyBook.shared
    @ObservedObject private var measurements = MeasurementStore.shared
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    @State private var open: BodyMeasure?
    @State private var selectedVital: BodyVital?
    @State private var showingWeightSheet = false

    private func todayValue(for measure: BodyMeasure) -> Double {
        let hk = book.today(measure)
        switch measure {
        case .steps:
            return max(hk, Double(HealthMath.manualSteps(vault.data, on: Date()) ?? 0))
        case .sleep:
            if hk > 0 { return hk }
            return HealthMath.manualSleepHours(vault.data, on: Date()) ?? 0
        default:
            return hk
        }
    }

    private func part(_ measure: BodyMeasure) -> Double {
        todayValue(for: measure) / BodyMath.goal(measure, vault.data.bodyGoals)
    }

    var body: some View {
        VStack(spacing: 16) {
            WeightGoalCard(showingSheet: $showingWeightSheet)

            if !book.isAvailable {
                HalalCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(store.l("Manual activity & sleep"), systemImage: "figure.walk")
                            .font(.subheadline.bold())
                        Text(store.l("Apple Health isn't available here. Log your steps and sleep below."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    tile(.steps)
                    tile(.sleep)
                }
                .padding(.horizontal)
                BedtimeCard()
            } else if !book.hasLooked {
                HalalCard { ProgressView().frame(maxWidth: .infinity) }
            } else {
                today
                if let readiness = book.readiness ?? fallbackReadiness {
                    readinessCard(readiness)
                }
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
                    Text(store.l("Only move, exercise, stand, steps & water leave the locked page, and only on this iPhone. Read from Apple Health when you open this. BUDget doesn't save the rest.")).font(.caption).foregroundStyle(.secondary)
                    if book.days.isEmpty { Text(store.l("Nothing yet. Check that BUDget is allowed in the Health app, under Sharing.")).font(.caption).foregroundStyle(H2Theme.notice) }
                }
            }
        }
        .task { await book.load(); book.share(vault.data) }
        .onDisappear { book.clear() }
        .sheet(item: $open) { BodyMeasureView(measure: $0).h2Sheet(store) }
        .sheet(item: $selectedVital) { BodyVitalDetailView(vital: $0).h2Sheet(store) }
        .sheet(isPresented: $showingWeightSheet) { WeightManagerSheet().h2Sheet(store) }
    }

    private var fallbackReadiness: HealthMath.ReadinessEstimate? {
        guard let manualSleep = HealthMath.manualSleepHours(vault.data, on: Date()) else { return nil }
        return HealthMath.recoveryScore(sleepHours: manualSleep, usualSleepHours: BodyMath.goal(.sleep, vault.data.bodyGoals), rhr: nil, hrv: nil)
    }

    private func readinessCard(_ estimate: HealthMath.ReadinessEstimate) -> some View {
        let tone: Color = estimate.score >= 80 ? .green : estimate.score >= 55 ? .orange : .cyan
        return HalalCard {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .stroke(tone.opacity(0.2), lineWidth: 7)
                    Circle()
                        .trim(from: 0, to: CGFloat(estimate.score) / 100)
                        .stroke(tone, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(estimate.score)")
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                }
                .frame(width: 58, height: 58)

                VStack(alignment: .leading, spacing: 3) {
                    Text(store.l("Daily readiness"))
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text(store.l(estimate.label))
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                        .foregroundStyle(tone)
                    Text(store.l(estimate.tip))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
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
                            RollingText(measure.words(todayValue(for: measure), prefs: measurements.prefs)).font(.system(size: 21, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                            Text("\(store.l("of")) \(measure.words(BodyMath.goal(measure, vault.data.bodyGoals), prefs: measurements.prefs))").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 64).contentShape(.rect).accessibilityElement(children: .combine)
                    }
                    .buttonStyle(.h2Press)
                }
            }
        }
    }

    private func tile(_ measure: BodyMeasure) -> some View {
        let current = todayValue(for: measure)
        return Button { open = measure } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label(store.l(measure.title), systemImage: measure.icon).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(measure.tint)
                RollingText(measure.words(current, prefs: measurements.prefs)).font(.system(size: 28, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                GeometryReader { box in
                    Capsule().fill(measure.tint.opacity(0.2))
                    Capsule().fill(measure.tint).frame(width: max(8, box.size.width * min(1, part(measure))))
                }
                .frame(height: 8)
                Text("\(store.l("Goal")) \(measure.words(BodyMath.goal(measure, vault.data.bodyGoals), prefs: measurements.prefs))").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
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
                    Button {
                        H2Haptic.tap()
                        selectedVital = vital
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: vital.icon)
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(vital.tint)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(store.l(vital.title))
                                    .font(.headline)
                                    .foregroundStyle(H2Theme.primaryText)
                                Text(vital.date.formatted(.relative(presentation: .named).locale(store.activeAppLocale)))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(vital.value)
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                                .foregroundStyle(H2Theme.primaryText)
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary.opacity(0.6))
                        }
                        .frame(minHeight: 48)
                        .contentShape(.rect)
                        .accessibilityElement(children: .combine)
                    }
                    .buttonStyle(.h2Press)
                }
                Text(store.l("These are readings, not a diagnosis. If something worries you, talk to a doctor.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Interactive detail view for any Heart & Body vital opened from the rows in BodySection.
struct BodyVitalDetailView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let vital: BodyVital

    @State private var spanDays = 30
    @State private var touchedDate: Date?
    @State private var pulseActive = false

    private var filteredSamples: [BodyVitalSample] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -spanDays, to: Date()) ?? Date()
        let subset = vital.samples.filter { $0.date >= cutoff }
        return subset.isEmpty ? vital.samples : subset
    }

    var body: some View {
        let points = filteredSamples
        let values = points.map(\.value)
        let minVal = values.min() ?? vital.latestNumeric
        let maxVal = values.max() ?? vital.latestNumeric
        let avgVal = values.isEmpty ? vital.latestNumeric : (values.reduce(0, +) / Double(values.count))
        let near = touchedDate.flatMap { at in points.min { abs($0.date.timeIntervalSince(at)) < abs($1.date.timeIntervalSince(at)) } }
        let band = vital.normalRange
        let yMin = min(minVal, band?.lowerBound ?? minVal) * 0.92
        let yMax = max(maxVal, band?.upperBound ?? maxVal) * 1.08

        ToolPage(title: vital.title) {
            HalalCard {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(vital.tint.opacity(0.18))
                            .frame(width: 60, height: 60)
                            .scaleEffect(pulseActive && !reducesMotion ? 1.1 : 0.95)
                            .animation(reducesMotion ? nil : .easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: pulseActive)
                        Image(systemName: vital.icon)
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(vital.tint)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        RollingText(vital.value)
                            .font(.system(size: 38, weight: .heavy, design: .rounded))
                            .foregroundStyle(vital.tint)
                        Text(vital.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute().locale(store.activeAppLocale)))
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }

            HalalCard {
                PillPicker(selection: $spanDays, options: [
                    (7, store.l("7D")),
                    (30, store.l("30D")),
                    (90, store.l("90D"))
                ])

                if let near {
                    Text("\(vital.formatValue(near.value)) · \(near.date.formatted(.dateTime.month(.abbreviated).day().hour().minute().locale(store.activeAppLocale)))")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(vital.tint)
                } else {
                    Text(store.l("Slide your finger across to inspect any reading."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if points.count > 1 {
                    Chart {
                        if let band {
                            RectangleMark(
                                yStart: .value("Low", band.lowerBound),
                                yEnd: .value("High", band.upperBound)
                            )
                            .foregroundStyle(.green.opacity(0.09))
                        }

                        ForEach(points) { pt in
                            AreaMark(
                                x: .value("Date", pt.date),
                                yStart: .value("Base", yMin),
                                yEnd: .value("Value", pt.value)
                            )
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(LinearGradient(colors: [vital.tint.opacity(0.4), vital.tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))

                            LineMark(
                                x: .value("Date", pt.date),
                                y: .value("Value", pt.value)
                            )
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(vital.tint)
                            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                        }

                        if let near {
                            RuleMark(x: .value("Selected", near.date))
                                .foregroundStyle(.white.opacity(0.55))
                            PointMark(x: .value("Selected", near.date), y: .value("Value", near.value))
                                .foregroundStyle(.white)
                                .symbolSize(110)
                        }
                    }
                    .chartYScale(domain: yMin...max(yMin + 1, yMax))
                    .chartXSelection(value: $touchedDate)
                    .frame(height: 210)
                    .animation(.snappy, value: spanDays)
                } else {
                    Text(store.l("Not enough historical readings yet for a curve."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack {
                    HealthNumber("Low", vital.formatValue(minVal))
                    HealthNumber("Average", vital.formatValue(avgVal))
                    HealthNumber("High", vital.formatValue(maxVal))
                }
            }

            HalalCard {
                Text(store.l("About this reading")).h2Heading()
                Text(store.l(vital.explanation))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let band {
                    Text("\(store.l("Typical range")): \(vital.formatValue(band.lowerBound)) – \(vital.formatValue(band.upperBound))")
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                }
                Text(store.l("These are readings, not a diagnosis. If something worries you, talk to a doctor."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear { pulseActive = true }
    }
}

/// One thing up close: today, the last week or month, your streak & your goal.
struct BodyMeasureView: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @ObservedObject private var book = BodyBook.shared
    @ObservedObject private var measurements = MeasurementStore.shared
    let measure: BodyMeasure
    @State private var span = 7
    @State private var manualStepsText = ""
    @State private var manualSleepHours = 7.5

    private func mergedValue(on day: Date) -> Double {
        let hk = book.days[measure]?[day] ?? 0
        switch measure {
        case .steps:
            return max(hk, Double(HealthMath.manualSteps(vault.data, on: day) ?? 0))
        case .sleep:
            if hk > 0 { return hk }
            return HealthMath.manualSleepHours(vault.data, on: day) ?? 0
        default:
            return hk
        }
    }

    var body: some View {
        let goal = BodyMath.goal(measure, vault.data.bodyGoals)
        let today = Calendar.current.startOfDay(for: Date())
        let days = (0..<span).reversed().compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: today) }.map { (day: $0, value: mergedValue(on: $0)) }
        let all = Dictionary(uniqueKeysWithValues: (0..<30).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: today) }.map { ($0, mergedValue(on: $0)) })
        let todayVal = mergedValue(on: today)
        let counted = days.map(\.value).filter { $0 > 0 }
        let prefs = measurements.prefs

        ToolPage(title: measure.title) {
            HalalCard {
                RollingText(measure.words(todayVal, prefs: prefs))
                    .font(.system(size: 52, weight: .heavy, design: .rounded))
                    .foregroundStyle(measure.tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(todayVal >= goal ? store.l("Goal reached. Nice!") : "\(measure.words(goal - todayVal, prefs: prefs)) \(store.l("to go"))")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }

            if measure == .steps || measure == .sleep {
                HalalCard {
                    Text(store.l("Manual check-in")).h2Heading()
                    if measure == .steps {
                        HStack(spacing: 10) {
                            TextField(store.l("Steps today"), text: $manualStepsText)
                                #if os(iOS)
                                .keyboardType(.numberPad)
                                #endif
                                .padding(10)
                                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                            Button(store.l("Save")) {
                                let cleaned = Int(manualStepsText.filter(\.isNumber))
                                vault.change { HealthMath.setManualSteps(&$0, steps: cleaned, on: today) }
                                book.share(vault.data)
                                H2Haptic.success()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(measure.tint)
                            .foregroundStyle(.black)
                        }
                    } else {
                        Stepper("\(store.l("Last night")): \(manualSleepHours.formatted(.number.precision(.fractionLength(1)))) \(store.l("hrs"))", value: $manualSleepHours, in: 1...16, step: 0.5)
                        Button(store.l("Save sleep")) {
                            vault.change { HealthMath.setManualSleep(&$0, hours: manualSleepHours, on: today) }
                            book.share(vault.data)
                            H2Haptic.success()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(measure.tint)
                        .foregroundStyle(.black)
                    }
                    Text(store.l("Helpful when your Apple Watch wasn't worn or Health sync isn't active."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .onAppear {
                    if let s = HealthMath.manualSteps(vault.data, on: today) { manualStepsText = String(s) }
                    if let h = HealthMath.manualSleepHours(vault.data, on: today) { manualSleepHours = h }
                }
            }

            HalalCard {
                PillPicker(selection: $span, options: [(7, store.l("Week")), (30, store.l("Month"))])
                Chart(days, id: \.day) { item in
                    BarMark(x: .value("Day", item.day, unit: .day), y: .value(measure.title, item.value), width: .ratio(0.7))
                        .foregroundStyle(item.value >= goal ? measure.tint : measure.tint.opacity(0.4))
                        .cornerRadius(6)
                    RuleMark(y: .value("Goal", goal))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [5]))
                        .foregroundStyle(.secondary)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: span == 7 ? 1 : 7)) { _ in
                        AxisValueLabel(format: span == 7 ? .dateTime.weekday(.narrow) : .dateTime.month(.abbreviated).day())
                    }
                }
                .frame(height: 190)

                HStack {
                    HealthNumber("Average", counted.isEmpty ? "—" : measure.words(counted.reduce(0, +) / Double(counted.count), prefs: prefs))
                    HealthNumber("Best", counted.max().map { measure.words($0, prefs: prefs) } ?? "—")
                    HealthNumber("Streak", "\(BodyMath.streak(all, goal: goal))")
                }
            }

            if measure == .sleep { BedtimeCard() }

            HalalCard {
                Text(store.l("My goal")).h2Heading()
                HStack(spacing: 16) {
                    button("minus", goal - measure.step)
                    Text(measure.words(goal, prefs: prefs))
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity)
                    button("plus", goal + measure.step)
                }
                Text(store.l("Pick something that fits your day. A rest day is fine too."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func button(_ icon: String, _ value: Double) -> some View {
        Button {
            withAnimation {
                vault.change { data in
                    data.bodyGoals = (data.bodyGoals ?? [:]).merging([measure.rawValue: min(max(value, measure.range.lowerBound), measure.range.upperBound)]) { $1 }
                }
            }
            H2Haptic.tap()
            book.share(vault.data)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .heavy))
                .foregroundStyle(.black)
                .frame(width: 60, height: 60)
                .background(measure.tint, in: .circle)
        }
        .buttonStyle(.h2Press)
        .disabled(!measure.range.contains(value))
        .accessibilityLabel(store.l(icon == "plus" ? "More" : "Less"))
    }
}

// MARK: - Weight & Body Metrics

private struct WeightGoalCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @ObservedObject private var measurements = MeasurementStore.shared
    @Binding var showingSheet: Bool

    var body: some View {
        let entries = (vault.data.weightEntries ?? []).sorted { $0.date < $1.date }
        let latest = entries.last
        let prev = entries.dropLast().last
        let prefs = measurements.prefs
        let bmi = latest.flatMap { e in vault.data.heightCm.flatMap { HealthMath.bmi(weightKg: e.weightKg, heightCm: $0) } }

        HalalCard {
            CardHeader("Weight & Body", systemImage: "scalemass.fill") {
                showingSheet = true
            }
            if let latest {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(prefs.formatWeight(latest.weightKg))
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    if let prev {
                        let diffKg = latest.weightKg - prev.weightKg
                        let sign = diffKg >= 0 ? "+" : "−"
                        Text("\(sign)\(prefs.formatWeight(abs(diffKg)))")
                            .font(.caption.bold())
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(H2Theme.obsidianElevated, in: .capsule)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let bmi {
                        Text("BMI \(bmi.formatted(.number.precision(.fractionLength(1))))")
                            .font(.caption.bold())
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(store.activeAccent.primary.opacity(0.18), in: .capsule)
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                }
                if let goalKg = vault.data.weightGoalKg, goalKg > 0 {
                    let remaining = abs(latest.weightKg - goalKg)
                    Text("\(store.l("Goal")): \(prefs.formatWeight(goalKg)) · \(prefs.formatWeight(remaining)) \(store.l("away"))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if entries.count >= 2 {
                    Chart(entries.suffix(20)) { item in
                        LineMark(
                            x: .value("Date", item.date),
                            y: .value("Weight", prefs.weight.convert(kg: item.weightKg))
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(store.activeAccent.primary)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))

                        PointMark(
                            x: .value("Date", item.date),
                            y: .value("Weight", prefs.weight.convert(kg: item.weightKg))
                        )
                        .foregroundStyle(store.activeAccent.inkHighlight)

                        if let goalKg = vault.data.weightGoalKg, goalKg > 0 {
                            RuleMark(y: .value("Goal", prefs.weight.convert(kg: goalKg)))
                                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4]))
                                .foregroundStyle(.green.opacity(0.75))
                        }
                    }
                    .chartXAxis(.hidden)
                    .frame(height: 110)
                }
            } else {
                Button {
                    showingSheet = true
                    H2Haptic.tap()
                } label: {
                    Text(store.l("Log your weight or height to follow trends over time."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct WeightManagerSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var vault = HealthVault.shared
    @ObservedObject private var measurements = MeasurementStore.shared

    @State private var weightText = ""
    @State private var date = Date()
    @State private var note = ""
    @State private var goalText = ""
    @State private var heightText = ""

    var body: some View {
        let prefs = measurements.prefs
        let entries = (vault.data.weightEntries ?? []).sorted { $0.date > $1.date }

        NavigationStack {
            Form {
                Section(store.l("Log weigh-in")) {
                    AmountRow("\(store.l("Weight")) (\(prefs.weight.symbol))", text: $weightText)
                    DatePicker(store.l("When"), selection: $date, in: ...Date())
                    TextField(store.l("Note (optional)"), text: $note)
                    Button(store.l("Add entry")) {
                        guard let raw = HalalMath.amount(weightText), raw > 0 else { return }
                        let kg = prefs.weight.toKilograms(raw)
                        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
                        let entry = WeightEntry(date: date, weightKg: kg, note: cleanNote.isEmpty ? nil : cleanNote)
                        vault.change { data in
                            var list = data.weightEntries ?? []
                            list.append(entry)
                            data.weightEntries = list
                        }
                        weightText = ""
                        note = ""
                        H2Haptic.success()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)
                    .disabled((HalalMath.amount(weightText) ?? 0) <= 0)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l("Body profile & goal")) {
                    AmountRow("\(store.l("Goal weight")) (\(prefs.weight.symbol))", text: $goalText)
                    AmountRow("\(store.l("Height")) (cm)", text: $heightText)
                    Button(store.l("Save goals")) {
                        let gKg = HalalMath.amount(goalText).flatMap { $0 > 0 ? prefs.weight.toKilograms($0) : nil }
                        let hCm = HalalMath.amount(heightText).flatMap { $0 >= 80 && $0 <= 260 ? $0 : nil }
                        vault.change { data in
                            data.weightGoalKg = gKg
                            data.heightCm = hCm
                        }
                        H2Haptic.success()
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                if !entries.isEmpty {
                    Section(store.l("History")) {
                        ForEach(entries.prefix(20)) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(prefs.formatWeight(entry.weightKg)).font(.subheadline.bold())
                                    Text(entry.date.formatted(.dateTime.month(.abbreviated).day().year().locale(store.activeAppLocale)))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if let n = entry.note, !n.isEmpty {
                                        Text(n).font(.caption2).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    vault.change { data in
                                        data.weightEntries?.removeAll { $0.id == entry.id }
                                    }
                                } label: {
                                    Image(systemName: "trash").foregroundStyle(.red)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Weight & Body"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
            .onAppear {
                if let g = vault.data.weightGoalKg, g > 0 {
                    goalText = prefs.weight.convert(kg: g).formatted(.number.precision(.fractionLength(0...1)))
                }
                if let h = vault.data.heightCm, h > 0 {
                    heightText = h.plainNumber
                }
            }
        }
    }
}
