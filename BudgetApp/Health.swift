import Combine
import CryptoKit
import SwiftUI
import UserNotifications
import Vision
#if canImport(HealthKit) && os(iOS)
import HealthKit
#endif

/// Each part is off until the person turns it on.
enum HealthPart: String, Codable, CaseIterable, Identifiable, Sendable {
    case body, cycle, food, gym, medicine

    var id: String { rawValue }
    var title: String {
        switch self {
        case .food: "Food & Meal Prep"
        case .gym: "Gym"
        case .body: "Activity & Sleep"
        case .medicine: "Pills & Medicine"
        case .cycle: "Cycle"
        }
    }
    var detail: String {
        switch self {
        case .food: "Calories from a photo, & what each meal costs"
        case .gym: "Workouts, & what each visit really costs"
        case .body: "Move, steps, heart & sleep, with your own goals"
        case .medicine: "Reminders & how many are left"
        case .cycle: "Every cycle, symptoms, a calendar & what's next"
        }
    }
    var icon: String {
        switch self {
        case .food: "fork.knife"
        case .gym: "dumbbell.fill"
        case .body: "bed.double.fill"
        case .medicine: "pills.fill"
        case .cycle: "drop.fill"
        }
    }
}

struct FoodEntry: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var date = Date()
    var name = ""
    var calories: Double = 0
    var protein: Double = 0
    var carbs: Double? = nil
    var fat: Double? = nil
    var mealType: String? = nil
}

struct WeightEntry: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var date = Date()
    var weightKg: Double
    var note: String? = nil
}

struct MealPrep: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var date = Date()
    var name = ""
    var portions = 4
    var eaten = 0
    var cost: Double = 0
    /// For one portion.
    var calories: Double = 0
    var protein: Double = 0

    var left: Int { max(0, portions - eaten) }
    var costEach: Double { portions > 0 ? cost / Double(portions) : 0 }
}

struct Workout: Identifiable, Codable, Equatable, Sendable {
    struct Exercise: Identifiable, Codable, Equatable, Sendable {
        var id = UUID()
        var name = ""
        var sets = 3
        var reps = 10
        var weight: Double = 0
    }
    var id = UUID()
    var date = Date()
    var name = ""
    var minutes = 60
    var exercises: [Exercise] = []

    var volume: Double { exercises.reduce(0) { $0 + Double($1.sets * $1.reps) * $1.weight } }
}

struct Medicine: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name = ""
    var dose = ""
    /// Minutes after midnight.
    var times: [Int] = [9 * 60]
    /// How many are left, when the person counts them.
    var left: Int?
    var perDose = 1
    /// "2027-01-01 540" for each one checked off.
    var taken: Set<String> = []

    var daysLeft: Int? { left.flatMap { left in times.isEmpty || perDose <= 0 ? nil : left / (times.count * perDose) } }
}

enum CycleGoalMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case track = "Track Cycle"
    case tryingToConceive = "Trying to Conceive"
    case avoidPregnancy = "Natural Tracking"
    case perimenopause = "Perimenopause"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .track: return "calendar.circle.fill"
        case .tryingToConceive: return "sparkles"
        case .avoidPregnancy: return "shield.lefthalf.filled"
        case .perimenopause: return "thermometer.medium"
        }
    }
}

struct HealthData: Codable, Equatable, Sendable {
    var parts: Set<HealthPart> = []
    var foods: [FoodEntry] = []
    var meals: [MealPrep] = []
    var calorieGoal: Double?
    var hidesCalories = false
    var workouts: [Workout] = []
    var gymMonthlyCost: Double = 0
    var medicines: [Medicine] = []
    var periodStarts: [Date] = []
    /// The last day of each period, by its first day. Optional so older saves still open.
    var periodEnds: [Date: Date]?
    var cycleNotes: [CycleNote]?
    var hidesFertility: Bool?
    var cycleReminderDays: Int?
    var cycleGoal: CycleGoalMode?
    var cycleTargetLength: Int?
    var lutealLength: Int?
    /// By the name of what it's for. Missing ones use a usual goal.
    var bodyGoals: [String: Double]?
    var showsBodyWidget: Bool?
    var waterIntakeByDay: [String: Double]?
    var waterGoalML: Double?
    var weightEntries: [WeightEntry]?
    var weightGoalKg: Double?
    var heightCm: Double?
    var manualSleepHoursByDay: [String: Double]?
    var manualStepsByDay: [String: Int]?
}

enum HealthMath {
    /// BUDget doesn't set goals below this. That's for a doctor or dietitian.
    static let lowestGoal = 1_500.0

    static func total(_ foods: [FoodEntry], on day: Date, calendar: Calendar = .current) -> (calories: Double, protein: Double) {
        foods.filter { calendar.isDate($0.date, inSameDayAs: day) }.reduce((0, 0)) { ($0.0 + $1.calories, $0.1 + $1.protein) }
    }

    static func macroTotals(_ foods: [FoodEntry], on day: Date, calendar: Calendar = .current) -> (calories: Double, protein: Double, carbs: Double, fat: Double) {
        foods.filter { calendar.isDate($0.date, inSameDayAs: day) }
            .reduce((0, 0, 0, 0)) { acc, item in
                (acc.0 + item.calories, acc.1 + item.protein, acc.2 + (item.carbs ?? 0), acc.3 + (item.fat ?? 0))
            }
    }

    static func recentUniqueFoods(_ foods: [FoodEntry], limit: Int = 8) -> [FoodEntry] {
        var seen: Set<String> = []
        var result: [FoodEntry] = []
        for item in foods.sorted(by: { $0.date > $1.date }) {
            let key = item.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            result.append(item)
            if result.count >= limit { break }
        }
        return result
    }

    static func latestWeight(_ data: HealthData) -> WeightEntry? {
        data.weightEntries?.max(by: { $0.date < $1.date })
    }

    static func bmi(weightKg: Double, heightCm: Double) -> Double? {
        guard weightKg > 0, heightCm >= 80, heightCm <= 260 else { return nil }
        let meters = heightCm / 100.0
        return weightKg / (meters * meters)
    }

    static func manualSleepHours(_ data: HealthData, on day: Date, calendar: Calendar = .current) -> Double? {
        data.manualSleepHoursByDay?[waterKey(day, calendar: calendar)]
    }

    static func setManualSleep(_ data: inout HealthData, hours: Double?, on day: Date = Date(), calendar: Calendar = .current) {
        let key = waterKey(day, calendar: calendar)
        var map = data.manualSleepHoursByDay ?? [:]
        if let hours, hours > 0 {
            map[key] = min(20, max(0.5, hours))
        } else {
            map.removeValue(forKey: key)
        }
        data.manualSleepHoursByDay = map
    }

    static func manualSteps(_ data: HealthData, on day: Date, calendar: Calendar = .current) -> Int? {
        data.manualStepsByDay?[waterKey(day, calendar: calendar)]
    }

    static func setManualSteps(_ data: inout HealthData, steps: Int?, on day: Date = Date(), calendar: Calendar = .current) {
        let key = waterKey(day, calendar: calendar)
        var map = data.manualStepsByDay ?? [:]
        if let steps, steps > 0 {
            map[key] = min(150_000, steps)
        } else {
            map.removeValue(forKey: key)
        }
        data.manualStepsByDay = map
    }

    /// What each gym visit cost over the last 30 days.
    static func costPerVisit(_ data: HealthData, now: Date = Date()) -> (visits: Int, each: Double)? {
        let visits = data.workouts.filter { $0.date <= now && $0.date > now.addingTimeInterval(-30 * 86_400) }.count
        return data.gymMonthlyCost > 0 && visits > 0 ? (visits, data.gymMonthlyCost / Double(visits)) : nil
    }

    static func key(_ day: Date, _ minutes: Int, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d %d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, minutes)
    }

    /// Checks a dose on or off & keeps the count of what's left in step.
    static func toggle(_ medicine: inout Medicine, _ minutes: Int, on day: Date, calendar: Calendar = .current) {
        let key = key(day, minutes, calendar: calendar)
        if medicine.taken.remove(key) != nil {
            medicine.left = medicine.left.map { $0 + medicine.perDose }
        } else {
            medicine.taken.insert(key)
            medicine.left = medicine.left.map { max(0, $0 - medicine.perDose) }
        }
    }

    struct Cycle: Equatable { var length: Int, spread: Int, next: Date }
    /// A simple average of up to six past cycles. It needs two start dates.
    static func cycle(_ starts: [Date], calendar: Calendar = .current) -> Cycle? {
        let days = Array(Set(starts.map { calendar.startOfDay(for: $0) })).sorted()
        let gaps = zip(days, days.dropFirst()).compactMap { calendar.dateComponents([.day], from: $0, to: $1).day }.filter { (15...60).contains($0) }.suffix(6)
        guard let last = days.last, !gaps.isEmpty, let shortest = gaps.min(), let longest = gaps.max() else { return nil }
        let length = Int((Double(gaps.reduce(0, +)) / Double(gaps.count)).rounded())
        guard let next = calendar.date(byAdding: .day, value: length, to: last) else { return nil }
        return Cycle(length: length, spread: longest - shortest, next: next)
    }

    static let defaultWaterGoalML = 2_500.0

    static func waterKey(_ day: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func waterML(_ data: HealthData, on day: Date, calendar: Calendar = .current) -> Double {
        max(0, data.waterIntakeByDay?[waterKey(day, calendar: calendar)] ?? 0)
    }

    static func addWater(_ data: inout HealthData, ml: Double, on day: Date = Date(), calendar: Calendar = .current) {
        let key = waterKey(day, calendar: calendar)
        var map = data.waterIntakeByDay ?? [:]
        map[key] = max(0, (map[key] ?? 0) + ml)
        data.waterIntakeByDay = map
    }

    static func sevenDayNutrition(_ foods: [FoodEntry], now: Date = Date(), calendar: Calendar = .current) -> [(day: Date, calories: Double, protein: Double)] {
        let today = calendar.startOfDay(for: now)
        return (0..<7).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let totals = total(foods, on: day, calendar: calendar)
            return (day, totals.calories, totals.protein)
        }
    }

    struct MuscleGroupStat: Identifiable, Equatable {
        var group: String
        var sets: Int
        var volume: Double
        var id: String { group }
    }

    static func muscleGroup(for exerciseName: String) -> String {
        let lower = exerciseName.lowercased()
        if ["bench", "chest", "fly", "pushup", "push-up", "dip", "pec"].contains(where: lower.contains) { return "Chest" }
        if ["row", "pullup", "pull-up", "chin", "lat", "deadlift", "back"].contains(where: lower.contains) { return "Back" }
        if ["squat", "leg", "lunge", "calf", "hamstring", "quad", "glute", "press"].contains(where: lower.contains) && !lower.contains("shoulder") && !lower.contains("overhead") && !lower.contains("bench") { return "Legs" }
        if ["shoulder", "overhead", "ohp", "lateral", "delt", "arnold", "face pull"].contains(where: lower.contains) { return "Shoulders" }
        if ["curl", "bicep", "tricep", "extension", "skull", "hammer", "arm"].contains(where: lower.contains) { return "Arms" }
        if ["plank", "crunch", "ab", "core", "twist", "leg raise"].contains(where: lower.contains) { return "Core" }
        return "Full body"
    }

    static func muscleGroupSummary(_ workouts: [Workout]) -> [MuscleGroupStat] {
        var grouped: [String: (sets: Int, volume: Double)] = [:]
        for workout in workouts {
            for ex in workout.exercises {
                let group = muscleGroup(for: ex.name)
                grouped[group, default: (0, 0)].sets += ex.sets
                grouped[group, default: (0, 0)].volume += Double(ex.sets * ex.reps) * ex.weight
            }
        }
        return grouped.map { MuscleGroupStat(group: $0.key, sets: $0.value.sets, volume: $0.value.volume) }
            .sorted { ($0.volume, $0.sets) > ($1.volume, $1.sets) }
    }

    struct ExercisePR: Identifiable, Equatable {
        var exercise: String
        var maxWeight: Double
        var estimated1RM: Double
        var bestSetReps: Int
        var id: String { exercise }
    }

    static func exercisePRs(_ workouts: [Workout]) -> [ExercisePR] {
        var best: [String: ExercisePR] = [:]
        for workout in workouts {
            for ex in workout.exercises {
                let clean = ex.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !clean.isEmpty, ex.weight > 0 else { continue }
                let e1rm = ex.reps > 1 ? ex.weight * (1.0 + Double(ex.reps) / 30.0) : ex.weight
                let key = clean.lowercased()
                if let current = best[key] {
                    if e1rm > current.estimated1RM || (e1rm == current.estimated1RM && ex.weight > current.maxWeight) {
                        best[key] = ExercisePR(exercise: clean, maxWeight: max(current.maxWeight, ex.weight), estimated1RM: e1rm, bestSetReps: ex.reps)
                    }
                } else {
                    best[key] = ExercisePR(exercise: clean, maxWeight: ex.weight, estimated1RM: e1rm, bestSetReps: ex.reps)
                }
            }
        }
        return best.values.sorted { $0.estimated1RM > $1.estimated1RM }
    }

    struct ReadinessEstimate: Equatable {
        var score: Int
        var label: String
        var tip: String
    }

    static func recoveryScore(sleepHours: Double?, usualSleepHours: Double?, rhr: Double?, hrv: Double?) -> ReadinessEstimate? {
        guard sleepHours != nil || rhr != nil || hrv != nil else { return nil }
        var points = 72.0
        var weights = 0

        if let sleep = sleepHours {
            let target = max(6.5, usualSleepHours ?? 8.0)
            let ratio = min(1.15, sleep / target)
            points = ratio * 82.0
            weights += 1
        }
        if let hrv {
            if hrv >= 55 { points += 10 }
            else if hrv < 28 { points -= 12 }
            weights += 1
        }
        if let rhr {
            if rhr <= 58 { points += 8 }
            else if rhr >= 78 { points -= 10 }
            weights += 1
        }
        guard weights > 0 else { return nil }
        let clamped = max(15, min(100, Int(points.rounded())))
        if clamped >= 80 {
            return ReadinessEstimate(score: clamped, label: "Ready to push", tip: "Sleep and recovery look strong today.")
        } else if clamped >= 55 {
            return ReadinessEstimate(score: clamped, label: "Steady day", tip: "A moderate pace fits your recovery.")
        } else {
            return ReadinessEstimate(score: clamped, label: "Take it gentle", tip: "Prioritize rest, water, and lighter movement.")
        }
    }
}

/// Typical servings of common foods, rounded. They're a starting point, never exact.
struct TypicalFood: Identifiable, Equatable, Sendable {
    let name: String, calories: Double, protein: Double, words: [String]
    var id: String { name }

    static let all: [TypicalFood] = [
        .init(name: "Pizza (2 slices)", calories: 570, protein: 24, words: ["pizza"]), .init(name: "Burger", calories: 540, protein: 28, words: ["hamburger", "burger", "cheeseburger"]),
        .init(name: "Fries (medium)", calories: 340, protein: 4, words: ["fries", "french_fries"]), .init(name: "Hot dog", calories: 300, protein: 11, words: ["hotdog", "hot_dog"]),
        .init(name: "Sandwich", calories: 400, protein: 20, words: ["sandwich", "sub", "panini"]), .init(name: "Shawarma wrap", calories: 620, protein: 35, words: ["shawarma", "wrap", "gyro", "kebab"]),
        .init(name: "Burrito", calories: 700, protein: 30, words: ["burrito"]), .init(name: "Tacos (3)", calories: 510, protein: 27, words: ["taco"]),
        .init(name: "Garden salad", calories: 150, protein: 4, words: ["salad"]), .init(name: "Chicken salad", calories: 380, protein: 32, words: []),
        .init(name: "Grilled chicken breast", calories: 280, protein: 52, words: ["chicken", "poultry"]), .init(name: "Fried chicken (2 pieces)", calories: 480, protein: 34, words: ["fried_chicken"]),
        .init(name: "Steak", calories: 480, protein: 50, words: ["steak", "beef", "meat"]), .init(name: "Salmon", calories: 370, protein: 40, words: ["salmon", "fish", "seafood"]),
        .init(name: "Sushi (8 pieces)", calories: 350, protein: 14, words: ["sushi"]), .init(name: "Pasta with sauce", calories: 520, protein: 17, words: ["pasta", "spaghetti", "lasagna"]),
        .init(name: "Mac & cheese", calories: 500, protein: 19, words: ["macaroni"]), .init(name: "Noodle soup", calories: 450, protein: 20, words: ["ramen", "noodle", "noodles", "pho"]),
        .init(name: "Soup", calories: 180, protein: 8, words: ["soup", "stew"]), .init(name: "Rice (1 cup)", calories: 205, protein: 4, words: ["rice"]),
        .init(name: "Biryani", calories: 600, protein: 28, words: ["biryani", "pilaf"]), .init(name: "Curry with rice", calories: 650, protein: 28, words: ["curry"]),
        .init(name: "Falafel plate", calories: 580, protein: 18, words: ["falafel"]), .init(name: "Hummus & pita", calories: 360, protein: 12, words: ["hummus", "pita"]),
        .init(name: "Eggs (2)", calories: 155, protein: 13, words: ["egg", "eggs", "omelet", "fried_egg"]), .init(name: "Pancakes (3)", calories: 520, protein: 12, words: ["pancake", "waffle", "crepe"]),
        .init(name: "Cereal with milk", calories: 270, protein: 9, words: ["cereal", "granola"]), .init(name: "Oatmeal", calories: 220, protein: 8, words: ["oatmeal", "porridge"]),
        .init(name: "Toast with butter", calories: 180, protein: 5, words: ["bread", "toast", "baked_goods"]), .init(name: "Bagel with cream cheese", calories: 370, protein: 12, words: ["bagel"]),
        .init(name: "Croissant", calories: 270, protein: 6, words: ["croissant", "pastry"]), .init(name: "Muffin", calories: 420, protein: 6, words: ["muffin", "cupcake"]),
        .init(name: "Donut", calories: 270, protein: 4, words: ["donut", "doughnut"]), .init(name: "Cookie (large)", calories: 220, protein: 2, words: ["cookie", "biscuit"]),
        .init(name: "Cake (slice)", calories: 380, protein: 4, words: ["cake", "dessert", "pie"]), .init(name: "Ice cream (1 cup)", calories: 290, protein: 5, words: ["ice_cream", "gelato"]),
        .init(name: "Chocolate bar", calories: 230, protein: 3, words: ["chocolate", "candy"]), .init(name: "Chips (small bag)", calories: 160, protein: 2, words: ["chips", "crisps", "popcorn"]),
        .init(name: "Fruit bowl", calories: 130, protein: 2, words: ["fruit", "berry", "melon"]), .init(name: "Banana", calories: 105, protein: 1, words: ["banana"]),
        .init(name: "Apple", calories: 95, protein: 0, words: ["apple"]), .init(name: "Yogurt", calories: 150, protein: 12, words: ["yogurt"]),
        .init(name: "Protein shake", calories: 160, protein: 27, words: ["protein"]), .init(name: "Smoothie", calories: 260, protein: 5, words: ["smoothie", "milkshake"]),
        .init(name: "Vegetables (1 cup)", calories: 60, protein: 3, words: ["vegetable", "broccoli"]), .init(name: "Beans (1 cup)", calories: 230, protein: 15, words: ["bean", "beans", "lentil"]),
        .init(name: "Nuts (handful)", calories: 170, protein: 6, words: ["nut", "nuts", "almond"]), .init(name: "Latte", calories: 190, protein: 12, words: ["coffee", "latte", "cappuccino"]),
        .init(name: "Juice (1 cup)", calories: 110, protein: 1, words: ["juice"]), .init(name: "Pop (can)", calories: 140, protein: 0, words: ["soda", "cola"]),
    ]

    /// Words from the photo, best guess first.
    static func matching(_ labels: [String]) -> [TypicalFood] {
        var found: [TypicalFood] = []
        for label in labels.map({ $0.lowercased() }) {
            let parts = Set(label.split(separator: "_").map(String.init) + [label])
            for food in all where !found.contains(food) && food.words.contains(where: parts.contains) { found.append(food) }
        }
        return Array(found.prefix(6))
    }
    static func searching(_ text: String) -> [TypicalFood] {
        let words = text.lowercased().trimmingCharacters(in: .whitespaces)
        return words.count < 2 ? [] : Array(all.filter { food in food.name.lowercased().contains(words) || food.words.contains { $0.hasPrefix(words) } }.prefix(5))
    }

    /// Looks at the photo on the device. It isn't saved or sent anywhere.
    static func recognize(_ image: Data) async -> [TypicalFood] {
        let labels = await Task.detached(priority: .userInitiated) { () -> [String] in
            let request = VNClassifyImageRequest()
            try? VNImageRequestHandler(data: image).perform([request])
            return (request.results ?? []).filter { $0.confidence > 0.08 }.sorted { $0.confidence > $1.confidence }.prefix(40).map(\.identifier)
        }.value
        return matching(labels)
    }
}

/// Health details for one account: encrypted, only on this device & never part of a sync or backup.
@MainActor
final class HealthVault: ObservableObject {
    static let shared = HealthVault()
    @Published private(set) var data = HealthData()
    @Published private(set) var isOpen = false
    @Published var problem: String?
    private var account: UUID?
    private init() {}

    private static func url(_ account: UUID) -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("H2Health", isDirectory: true).appendingPathComponent("\(account.uuidString).sealed")
    }
    private static func keyName(_ account: UUID) -> String { "health-\(account.uuidString)" }

    func open(for account: UUID) async {
        if NotificationAndSecurityService.hasDevicePasscode {
            guard await NotificationAndSecurityService.authenticateDetailed(reason: "Open your health details").succeeded else { return }
        }
        problem = nil
        do {
            data = try Self.read(account) ?? HealthData()
            self.account = account
            isOpen = true
        } catch { problem = "Your health details couldn't be opened on this device." }
    }

    func close() {
        data = HealthData()
        account = nil
        isOpen = false
    }

    /// Saves right away. Nothing changes if it can't be saved.
    func change(_ edit: (inout HealthData) -> Void) {
        guard isOpen, let account else { return }
        var copy = data
        edit(&copy)
        do {
            try Self.write(copy, account)
            data = copy
            problem = nil
        } catch { problem = "That couldn't be saved. Try again." }
    }

    static func read(_ account: UUID) throws -> HealthData? {
        guard FileManager.default.fileExists(atPath: url(account).path) else { return nil }
        guard let key = PrivateKeychain.read(keyName(account)) else { throw CocoaError(.fileReadNoPermission) }
        let box = try AES.GCM.SealedBox(combined: Data(contentsOf: url(account)))
        return try JSONDecoder().decode(HealthData.self, from: AES.GCM.open(box, using: SymmetricKey(data: key)))
    }

    static func write(_ data: HealthData, _ account: UUID) throws {
        var file = url(account)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let key: Data
        if let saved = PrivateKeychain.read(keyName(account)) { key = saved } else {
            key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
            guard PrivateKeychain.write(key, keyName(account)) else { throw CocoaError(.fileWriteNoPermission) }
        }
        guard let sealed = try AES.GCM.seal(JSONEncoder().encode(data), using: SymmetricKey(data: key)).combined else { throw CocoaError(.fileWriteUnknown) }
        #if os(macOS)
        try sealed.write(to: file, options: .atomic)
        #else
        try sealed.write(to: file, options: [.atomic, .completeFileProtection])
        #endif
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try file.setResourceValues(values)
    }

    /// Deletes the file, its key & its reminders, so nothing can be recovered.
    static func erase(_ account: UUID) {
        try? FileManager.default.removeItem(at: url(account))
        PrivateKeychain.delete(keyName(account))
        SharedBuddy.save(body: nil)
        if shared.account == account { shared.close() }
        Task { await MedicineReminders.clear(account); await CycleReminders.clear(account) }
    }
    func eraseOpen() { if let account { Self.erase(account) } }

    /// One reminder a day for each time, however many medicines share it.
    func remind() async -> Bool {
        guard let account else { return true }
        await CycleReminders.refresh(data, account)
        return await MedicineReminders.refresh(data.parts.contains(.medicine) ? data.medicines : [], account)
    }
}

enum MedicineReminders {
    private static func prefix(_ account: UUID) -> String { "h2_med_\(account.uuidString)_" }

    static func clear(_ account: UUID) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix(account)) }
        center.removePendingNotificationRequests(withIdentifiers: old)
    }

    /// The message never names the medicine, because anyone can see a Lock Screen. `false` means notifications are off.
    static func refresh(_ medicines: [Medicine], _ account: UUID) async -> Bool {
        await clear(account)
        let times = Array(Set(medicines.flatMap(\.times))).sorted().prefix(12)
        guard !times.isEmpty else { return true }
        guard await NotificationAndSecurityService.requestNotificationPermission() else { return false }
        for minutes in times {
            let content = UNMutableNotificationContent()
            content.title = "BUDget"
            content.body = H2L10n.t("Time for your reminder. Open Health to check it off.", language: H2L10n.currentLanguage)
            content.sound = .default
            content.userInfo = ["deepLink": "budgetapp://tool/health"]
            let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: minutes / 60, minute: minutes % 60), repeats: true)
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: prefix(account) + String(minutes), content: content, trigger: trigger))
        }
        return true
    }
}

/// Reads sleep & movement from Apple Health. BUDget never writes to it or saves what it reads.
@MainActor
final class BodyReader: ObservableObject {
    struct Reading: Equatable { var sleep: TimeInterval?, usualSleep: TimeInterval?, steps: Double?, energy: Double? }
    @Published private(set) var reading: Reading?
    @Published private(set) var isAvailable = true

    func load(now: Date = Date()) async {
        #if canImport(HealthKit) && os(iOS)
        guard HKHealthStore.isHealthDataAvailable() else { isAvailable = false; return }
        let health = HKHealthStore()
        let sleep = HKCategoryType(.sleepAnalysis), steps = HKQuantityType(.stepCount), energy = HKQuantityType(.activeEnergyBurned)
        do { try await health.requestAuthorization(toShare: [], read: [sleep, steps, energy]) } catch { isAvailable = false; return }
        let today = Calendar.current.startOfDay(for: now)
        func sum(_ type: HKQuantityType, _ unit: HKUnit) async -> Double? {
            let query = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: today, end: now)), options: .cumulativeSum)
            return try? await query.result(for: health)?.sumQuantity()?.doubleValue(for: unit)
        }
        let nights = HKSampleQueryDescriptor(predicates: [.categorySample(type: sleep, predicate: HKQuery.predicateForSamples(withStart: today.addingTimeInterval(-7 * 86_400 - 21_600), end: now))], sortDescriptors: [SortDescriptor(\.startDate)])
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let samples = ((try? await nights.result(for: health)) ?? []).filter { asleep.contains($0.value) }.map { DateInterval(start: $0.startDate, end: $0.endDate) }
        let hours = Self.sleepByNight(samples)
        reading = Reading(sleep: hours[today], usualSleep: hours.isEmpty ? nil : hours.values.reduce(0, +) / Double(hours.count), steps: await sum(steps, .count()), energy: await sum(energy, .kilocalorie()))
        #else
        isAvailable = false
        #endif
    }

    /// Time asleep for the night that ends on each day. A phone & a watch can both log the same hour, so overlaps count once.
    static func sleepByNight(_ samples: [DateInterval], calendar: Calendar = .current) -> [Date: TimeInterval] {
        var merged: [DateInterval] = []
        for sample in samples.sorted(by: { $0.start < $1.start }) {
            if let last = merged.last, sample.start <= last.end { merged[merged.count - 1].end = max(last.end, sample.end) } else { merged.append(sample) }
        }
        // A night runs from 6 PM to 6 PM.
        return merged.reduce(into: [:]) { $0[calendar.startOfDay(for: $1.end.addingTimeInterval(21_600)), default: 0] += $1.duration }
    }
}

/// Pure circadian & 90-minute sleep-cycle math for biological clock guidance and sleep improvement.
enum CircadianMath {
    static let cycleMinutes = 90
    static let sleepOnsetLatencyMinutes = 14

    struct SleepWindow: Identifiable, Equatable, Sendable {
        var cycles: Int
        var minuteOfDay: Int
        var sleepHours: Double
        var qualityLabel: String

        var id: Int { cycles }
    }

    struct CircadianAnchor: Identifiable, Equatable, Sendable {
        var id: String
        var title: String
        var detail: String
        var icon: String
        var minuteOfDay: Int
    }

    static func wrapMinute(_ raw: Int) -> Int {
        ((raw % 1_440) + 1_440) % 1_440
    }

    /// Optimal bedtimes working backward from a target wake time, accounting for 14-minute sleep onset latency.
    static func optimalBedtimes(forWakeMinuteOfDay wakeMinute: Int, latencyMinutes: Int = sleepOnsetLatencyMinutes) -> [SleepWindow] {
        [
            SleepWindow(cycles: 6, minuteOfDay: wrapMinute(wakeMinute - 6 * cycleMinutes - latencyMinutes), sleepHours: 9.0, qualityLabel: "Deep Recovery"),
            SleepWindow(cycles: 5, minuteOfDay: wrapMinute(wakeMinute - 5 * cycleMinutes - latencyMinutes), sleepHours: 7.5, qualityLabel: "Ideal Rest"),
            SleepWindow(cycles: 4, minuteOfDay: wrapMinute(wakeMinute - 4 * cycleMinutes - latencyMinutes), sleepHours: 6.0, qualityLabel: "Minimum Core")
        ]
    }

    /// Optimal wake times working forward from falling asleep right now (+ 14-minute sleep onset latency).
    static func optimalWakeTimes(fromBedMinuteOfDay bedMinute: Int, latencyMinutes: Int = sleepOnsetLatencyMinutes) -> [SleepWindow] {
        let onset = bedMinute + latencyMinutes
        return [
            SleepWindow(cycles: 4, minuteOfDay: wrapMinute(onset + 4 * cycleMinutes), sleepHours: 6.0, qualityLabel: "Light Refresh"),
            SleepWindow(cycles: 5, minuteOfDay: wrapMinute(onset + 5 * cycleMinutes), sleepHours: 7.5, qualityLabel: "Ideal Rest"),
            SleepWindow(cycles: 6, minuteOfDay: wrapMinute(onset + 6 * cycleMinutes), sleepHours: 9.0, qualityLabel: "Full Recovery")
        ]
    }

    /// Daily biological clock anchors calibrated around target wake time and sleep cycles.
    static func dailyAnchors(wakeMinuteOfDay: Int, targetCycles: Int = 5) -> [CircadianAnchor] {
        let bedMinute = wrapMinute(wakeMinuteOfDay - targetCycles * cycleMinutes - sleepOnsetLatencyMinutes)
        return [
            CircadianAnchor(
                id: "sunlight",
                title: "Morning Outdoor Sunlight",
                detail: "Get 10–20 min natural light to anchor your SCN clock & trigger daytime alertness.",
                icon: "sun.max.fill",
                minuteOfDay: wrapMinute(wakeMinuteOfDay + 15)
            ),
            CircadianAnchor(
                id: "focus",
                title: "Peak Cognitive Focus",
                detail: "Core body temperature rises steadily — ideal window for deep work or training.",
                icon: "brain.head.profile",
                minuteOfDay: wrapMinute(wakeMinuteOfDay + 150)
            ),
            CircadianAnchor(
                id: "caffeine",
                title: "Last Caffeine Cutoff",
                detail: "Give adenosine receptors 10 hours to clear caffeine before sleep onset.",
                icon: "cup.and.saucer.fill",
                minuteOfDay: wrapMinute(bedMinute - 600)
            ),
            CircadianAnchor(
                id: "meal",
                title: "Dim Lights & Finish Heavy Meals",
                detail: "Allow digestion to settle and bright overhead lighting to dim for natural melatonin.",
                icon: "fork.knife",
                minuteOfDay: wrapMinute(bedMinute - 180)
            ),
            CircadianAnchor(
                id: "winddown",
                title: "Screen Curfew & Cool Room (18–19°C)",
                detail: "Lower bedroom temperature and avoid bright screens 60 minutes before bed.",
                icon: "moon.stars.fill",
                minuteOfDay: wrapMinute(bedMinute - 60)
            )
        ]
    }

    static func socialJetlagStatus(weekdayWakeMinute: Int, weekendWakeMinute: Int) -> (diffMinutes: Int, label: String, guidance: String) {
        let a = wrapMinute(weekdayWakeMinute)
        let b = wrapMinute(weekendWakeMinute)
        let raw = abs(a - b)
        let diff = min(raw, 1_440 - raw)
        if diff <= 30 {
            return (diff, "Aligned Clock", "Your wake anchor stays steady within 30 minutes across weekdays and weekends.")
        } else if diff <= 75 {
            return (diff, "Mild Drift", "Keeping weekend wake times within 45 minutes prevents Monday grogginess.")
        } else {
            return (diff, "Social Jetlag", "Large weekend swings delay melatonin onset. Shift wake-up earlier in 20-minute steps.")
        }
    }
}
