import Combine
import EventKit
import SwiftUI
import UniformTypeIdentifiers
#if canImport(HealthKit) && os(iOS)
import HealthKit
#endif

// MARK: - Reading other apps' files

/// Everything found in a file, before anything is saved.
nonisolated struct FoundData: Equatable, Sendable {
    nonisolated struct Session: Equatable, Sendable { var day: Date, name: String, minutes: Int; var exercises: [Lift] = [] }
    nonisolated struct Lift: Equatable, Sendable { var name: String, sets: Int, reps: Int, weight: Double }
    nonisolated struct Food: Equatable, Sendable { var day: Date, name: String, calories: Double, protein: Double }
    nonisolated struct Task: Equatable, Sendable { var title: String, due: Date? }

    /// 1 is spotting, 4 is heavy, the same as a cycle note.
    var flow: [Date: Int] = [:]
    var starts: Set<Date> = []
    var ends: [Date: Date] = [:]
    var signs: [Date: Set<String>] = [:]
    var bbtCelsius: [Date: Double] = [:]
    var mucus: [Date: CervicalMucusQuality] = [:]
    var opk: [Date: OPKResult] = [:]
    var intimacy: [Date: IntimacyLog] = [:]
    var pain: [Date: Int] = [:]
    var sessions: [Session] = []
    var foods: [Food] = []
    var tasks: [Task] = []

    var hasCycle: Bool {
        !flow.isEmpty || !starts.isEmpty || !bbtCelsius.isEmpty || !mucus.isEmpty || !opk.isEmpty || !intimacy.isEmpty || !signs.isEmpty
    }
    var hasHealth: Bool { hasCycle || !sessions.isEmpty || !foods.isEmpty }
    var isEmpty: Bool { !hasHealth && tasks.isEmpty }

    /// First & last days, from both the dates a file lists & the days that were marked. Spotting alone doesn't start one.
    func periods(calendar: Calendar) -> [(start: Date, end: Date?)] {
        var found = Dictionary(starts.map { ($0, ends[$0]) }, uniquingKeysWith: { first, _ in first })
        var run: [Date] = []
        func close() {
            guard let first = run.first, let last = run.last else { return }
            if !found.keys.contains(where: { abs(calendar.dateComponents([.day], from: $0, to: first).day ?? 99) < 10 }) { found[first] = .some(last) }
            run = []
        }
        for day in flow.filter({ $0.value > 1 }).keys.sorted() {
            // One missed day in the middle is still the same period.
            if let last = run.last, (calendar.dateComponents([.day], from: last, to: day).day ?? 99) > 2 { close() }
            run.append(day)
        }
        close()
        return found.map { ($0.key, $0.value) }.sorted { $0.start < $1.start }
    }
}

/// Reads JSON, spreadsheets & Apple Health's own export. Apps name things differently, so it goes by the words in each name.
nonisolated enum DataReader {
    static let signWords: [(String, [String])] = [
        ("Cramps", ["cramp", "cramps", "abdominal"]), ("Headache", ["headache", "headaches", "migraine"]), ("Bloating", ["bloating", "bloated"]), ("Tender chest", ["breast", "breasts", "tender"]),
        ("Back pain", ["back", "backache"]), ("Ovulation pain", ["ovulationpain", "mittelschmerz"]), ("Pelvic pain", ["pelvic"]), ("Hot flashes", ["hotflash", "hotflashes", "flashes"]),
        ("Joint pain", ["joint", "joints"]), ("High libido", ["libido", "sexdrive"]), ("Breast swelling", ["swelling", "swollenbreasts"]),
        ("Acne", ["acne", "pimples", "blemish"]), ("Tired", ["fatigue", "tired", "exhausted"]), ("Nausea", ["nausea", "nauseous"]), ("Cravings", ["craving", "cravings"]),
        ("Poor sleep", ["insomnia", "sleepless"]), ("Happy", ["happy", "joyful"]), ("Calm", ["calm", "relaxed"]), ("Energetic", ["energetic", "energized"]),
        ("Focused", ["focused", "clear"]), ("Motivated", ["motivated", "productive"]), ("Low", ["sad", "depressed", "down"]), ("Anxious", ["anxious", "anxiety"]),
        ("Irritable", ["irritable", "irritated", "angry"]), ("Sensitive", ["sensitive", "emotional"]), ("Tearful", ["tearful", "crying", "weepy"]), ("Brain fog", ["brainfog", "foggy"])
    ]

    static func read(_ data: Data, now: Date = Date(), calendar: Calendar = .current) -> FoundData {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { return FoundData() }
        var reader = Walker(calendar: calendar, now: now, isDayFirst: isDayFirst(text))
        if let json = try? JSONSerialization.jsonObject(with: data) {
            reader.walk(json, path: [])
        } else {
            for row in rows(text) { reader.walk(row, path: []) }
        }
        reader.finish()
        return reader.found
    }

    /// "periodStart_date" is period, start, date.
    static func words(_ name: String) -> [String] {
        var spaced = ""
        var last: Character = " "
        for character in name {
            if character.isUppercase, last.isLowercase { spaced.append(" ") }
            spaced.append(character)
            last = character
        }
        return spaced.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// 25/12/2026 can only be day first, so one date like that settles it for the whole file.
    static func isDayFirst(_ text: String) -> Bool {
        text.prefix(400_000).matches(of: #/\b(\d{1,2})[\/.\-](\d{1,2})[\/.\-](\d{4})\b/#).contains { (Int($0.output.1) ?? 0) > 12 }
    }

    static func day(_ value: Any?, isDayFirst: Bool, calendar: Calendar) -> Date? {
        func make(_ year: Int?, _ month: Int?, _ day: Int?) -> Date? {
            guard let year, let month, let day, (1950...2100).contains(year), (1...12).contains(month), (1...31).contains(day) else { return nil }
            return calendar.date(from: DateComponents(year: year, month: month, day: day)).map { calendar.startOfDay(for: $0) }
        }
        if let text = value as? String {
            let text = text.trimmingCharacters(in: .whitespaces)
            if let match = text.prefixMatch(of: #/(\d{4})[-\/.](\d{1,2})[-\/.](\d{1,2})/#) { return make(Int(match.output.1), Int(match.output.2), Int(match.output.3)) }
            if let match = text.prefixMatch(of: #/(\d{1,2})[-\/.](\d{1,2})[-\/.](\d{4})/#) {
                let first = Int(match.output.1), second = Int(match.output.2)
                return isDayFirst ? make(Int(match.output.3), second, first) : make(Int(match.output.3), first, second)
            }
            let reader = DateFormatter()
            reader.locale = Locale(identifier: "en_US_POSIX")
            reader.calendar = calendar
            reader.timeZone = calendar.timeZone
            for style in ["d MMM yyyy, HH:mm", "d MMM yyyy", "MMM d, yyyy", "MMMM d, yyyy", "d MMMM yyyy", "MMM d yyyy"] {
                reader.dateFormat = style
                if let date = reader.date(from: text) { return calendar.startOfDay(for: date) }
            }
            return nil
        }
        guard let number = value as? NSNumber, !(value is Bool) || number.doubleValue > 1 else { return nil }
        let seconds = number.doubleValue > 100_000_000_000 ? number.doubleValue / 1_000 : number.doubleValue
        guard seconds > 300_000_000 else { return nil }
        let date = Date(timeIntervalSince1970: seconds)
        // Midnight in UTC means the app saved a plain day, so moving it to local time would be a day off.
        guard seconds.truncatingRemainder(dividingBy: 86_400) == 0, let utc = TimeZone(identifier: "UTC") else { return calendar.startOfDay(for: date) }
        var plain = Calendar(identifier: .gregorian)
        plain.timeZone = utc
        let parts = plain.dateComponents([.year, .month, .day], from: date)
        return make(parts.year, parts.month, parts.day)
    }

    static func flow(_ value: Any?) -> Int? {
        switch value {
        case let list as [Any]: return list.compactMap { flow($0) }.max()
        case let part as [String: Any]: return part.values.compactMap { flow($0) }.max()
        case let text as String:
            let found = words(text)
            if found.isEmpty || !Set(found).isDisjoint(with: ["none", "no", "false", "excluded"]) { return nil }
            if found.contains(where: { $0.hasPrefix("spot") }) { return 1 }
            if found.contains("light") { return 2 }
            if found.contains("heavy") { return 4 }
            if !Set(found).isDisjoint(with: ["medium", "moderate", "normal", "yes", "true", "x", "period", "menstruation"]) { return 3 }
            return Double(text).flatMap { flow(NSNumber(value: $0)) }
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue ? 3 : nil }
            return number.doubleValue > 0 ? min(4, Int(number.doubleValue) + 1) : nil
        default: return nil
        }
    }

    /// A spreadsheet as one dictionary for each row. Quotes, commas, semicolons & tabs all work.
    static func rows(_ text: String) -> [[String: Any]] {
        let text = text.replacingOccurrences(of: "\u{FEFF}", with: "").replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let top = text.prefix { $0 != "\n" }
        let split: Character = [",", ";", "\t"].max { one, two in top.filter { $0 == one }.count < top.filter { $0 == two }.count } ?? ","
        var table: [[String]] = [], row: [String] = [], cell = "", isQuoted = false
        for character in text {
            if character == "\"" { isQuoted.toggle() } else if isQuoted { cell.append(character) } else if character == split { row.append(cell); cell = "" } else if character == "\n" {
                row.append(cell)
                if row.contains(where: { !$0.isEmpty }) { table.append(row) }
                row = []
                cell = ""
            } else { cell.append(character) }
        }
        row.append(cell)
        if row.contains(where: { !$0.isEmpty }) { table.append(row) }
        guard let names = table.first, names.count > 1 else { return [] }
        return table.dropFirst().map { line in Dictionary(zip(names, line).filter { !$0.1.isEmpty }.map { ($0.0, $0.1 as Any) }, uniquingKeysWith: { first, _ in first }) }
    }

    nonisolated struct Walker {
        let calendar: Calendar, now: Date, isDayFirst: Bool
        var found = FoundData()
        private var lifts: [String: (day: Date, name: String, minutes: Int, sets: [(name: String, reps: Int, weight: Double)])] = [:]

        init(calendar: Calendar, now: Date, isDayFirst: Bool) { (self.calendar, self.now, self.isDayFirst) = (calendar, now, isDayFirst) }

        private static let cycleWords: Set<String> = ["period", "periods", "menstrual", "menstruation", "menses", "cycle", "cycles"], flowWords: Set<String> = ["period", "flow", "bleeding", "menstruation", "menses"]
        private static let guesses: Set<String> = ["predicted", "prediction", "predictions", "forecast", "expected", "estimated"]

        mutating func walk(_ value: Any, path: [String]) {
            if let list = value as? [Any] { for item in list { walk(item, path: path) }; return }
            guard let part = value as? [String: Any], Set(path).isDisjoint(with: Self.guesses) else { return }
            let named = part.map { (words: DataReader.words($0.key), value: $0.value) }.filter { Set($0.words).isDisjoint(with: Self.guesses) }.sorted { ($0.words.count, $0.words.joined()) < ($1.words.count, $1.words.joined()) }
            read(named, path)
            for (key, child) in part where child is [Any] || child is [String: Any] { walk(child, path: path + DataReader.words(key)) }
        }

        private func day(_ value: Any?) -> Date? {
            guard let day = DataReader.day(value, isDayFirst: isDayFirst, calendar: calendar), day <= now else { return nil }
            return day
        }
        private func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap { Double($0.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." }) } }

        private mutating func read(_ named: [(words: [String], value: Any)], _ path: [String]) {
            func pick(_ fits: ([String]) -> Bool) -> Any? { named.first { fits($0.words) }?.value }
            func about(_ words: [String]) -> Bool { !Self.cycleWords.isDisjoint(with: words) || !Self.cycleWords.isDisjoint(with: path) }
            let calories = pick { !Set($0).isDisjoint(with: ["calories", "kcal", "calorie"]) }.flatMap { number($0) }

            // Periods listed by their first & last day.
            if let start = day(pick { $0.contains("start") && about($0) }) {
                found.starts.insert(start)
                if let end = day(pick { $0.contains("end") && about($0) && !$0.contains("cycle") }), end >= start, end < start.addingTimeInterval(15 * 86_400) { found.ends[start] = end }
            }
            let when = pick { ["date", "day"].contains($0.last ?? "") && !$0.contains("end") && !$0.contains("due") } ?? pick { !Set($0).isDisjoint(with: ["date", "datetime", "timestamp", "start"]) && !$0.contains("due") }
            guard let when = day(when) else { return readTask(named, nil) }

            // One marked day.
            var level = DataReader.flow(pick { !Self.flowWords.isDisjoint(with: $0) && !$0.contains("start") && !$0.contains("end") && !$0.contains("length") && !$0.contains("date") })
            let kind = pick { !Set($0).isDisjoint(with: ["type", "category"]) }.flatMap { $0 as? String }.map(DataReader.words) ?? []
            if !Self.flowWords.isDisjoint(with: kind) { level = DataReader.flow(pick { !Set($0).isDisjoint(with: ["value", "option", "data", "level", "intensity"]) }) ?? level ?? 3 }
            if let level { found.flow[when] = max(level, found.flow[when] ?? 0) }
            if level != nil || !Self.cycleWords.isDisjoint(with: path + kind) || !Set(named.flatMap { $0.words } + kind).isDisjoint(with: ["symptoms", "symptom", "pain", "mood", "moods", "feelings", "mucus", "ovulation", "bbt", "temperature"]) {
                let said = Set(named.flatMap { strings($0.value) }.flatMap(DataReader.words)).union(named.filter { ($0.value as? Bool) == true }.flatMap { $0.words })
                let signs = DataReader.signWords.filter { !said.isDisjoint(with: $0.1) }.map { $0.0 }
                if !signs.isEmpty { found.signs[when, default: []].formUnion(signs) }
            }

            // Basal Body Temperature (Natural Cycles, Premom, Flo, Clue, Apple Health CSV/JSON)
            if let rawTemp = pick({ !Set($0).isDisjoint(with: ["bbt", "temperature", "temp", "basal", "bbt_c"]) }).flatMap({ number($0) }),
               rawTemp > 30 && rawTemp < 108 {
                let c = rawTemp > 50 ? (rawTemp - 32.0) * 5.0 / 9.0 : rawTemp
                if (34.0...41.5).contains(c) { found.bbtCelsius[when] = c }
            }

            // Cervical mucus quality
            if let rawMucus = pick({ !Set($0).isDisjoint(with: ["mucus", "cervical", "cervicalmucus", "discharge", "fluid"]) }) {
                let words = strings(rawMucus).flatMap(DataReader.words)
                if words.contains("eggwhite") || (words.contains("egg") && words.contains("white")) { found.mucus[when] = .eggWhite }
                else if words.contains("watery") || words.contains("wet") { found.mucus[when] = .watery }
                else if words.contains("creamy") || words.contains("lotion") { found.mucus[when] = .creamy }
                else if words.contains("sticky") || words.contains("tacky") { found.mucus[when] = .sticky }
                else if words.contains("dry") { found.mucus[when] = .dry }
            }

            // OPK Ovulation test result
            if let rawOPK = pick({ !Set($0).isDisjoint(with: ["opk", "ovulation", "lh", "lhsurge"]) }) {
                let words = strings(rawOPK).flatMap(DataReader.words)
                if words.contains("peak") || words.contains("positive") || words.contains("surge") { found.opk[when] = .peak }
                else if words.contains("high") { found.opk[when] = .high }
                else if words.contains("negative") || words.contains("low") { found.opk[when] = .negative }
            }

            // Intimacy & pain
            if let rawSex = pick({ !Set($0).isDisjoint(with: ["intimacy", "sex", "intercourse", "sexual"]) }) {
                let words = strings(rawSex).flatMap(DataReader.words)
                if words.contains("unprotected") { found.intimacy[when] = .unprotected }
                else if words.contains("protected") || words.contains("yes") || words.contains("true") || words.contains("1") { found.intimacy[when] = .protected }
            }
            if let rawPain = pick({ $0 == ["pain"] || $0.contains("painlevel") }).flatMap({ number($0) }),
               (1...10).contains(Int(rawPain.rounded())) {
                found.pain[when] = Int(rawPain.rounded())
            }

            // Gym sessions, usually one row for each set.
            let session = pick { $0.contains("workout") && ($0.contains("name") || $0.contains("type")) } ?? pick { $0 == ["title"] } ?? pick { $0.contains("activity") && ($0.contains("type") || $0.contains("name")) }
            let lift = pick { $0.contains("exercise") && ($0.contains("name") || $0.contains("title")) } as? String
            if let name = (session as? String) ?? lift, lift != nil || pick({ $0.contains("workout") || $0.contains("activity") }) != nil {
                let key = "\(when.timeIntervalSince1970) \(session == nil ? "" : name)"
                var entry = lifts[key] ?? (when, session == nil ? "Workout" : name, minutes(pick { $0.contains("duration") }) ?? 60, [])
                let pounds = pick { $0.contains("weight") && $0.contains("lbs") }.flatMap { number($0) }.map { $0 * 0.453_592 }
                if let lift { entry.sets.append((lift, Int(number(pick { $0.contains("reps") }) ?? 0), pounds ?? number(pick { $0.contains("weight") }) ?? 0)) }
                lifts[key] = entry
                return
            }
            if let calories, calories > 0, calories < 10_000 {
                let name = (pick { !Set($0).isDisjoint(with: ["food", "meal"]) } ?? pick { $0 == ["name"] }) as? String
                found.foods.append(.init(day: when, name: name ?? "Food", calories: calories, protein: pick { $0.contains("protein") }.flatMap { number($0) } ?? 0))
                return
            }
            if level == nil { readTask(named, nil) }
        }

        private mutating func readTask(_ named: [(words: [String], value: Any)], _ due: Date?) {
            // Anything with a price is a purchase, not a to-do.
            guard !named.contains(where: { !Set($0.words).isDisjoint(with: ["amount", "debit", "credit", "balance", "calories", "duration"]) }), let title = named.first(where: { !Set($0.words).isDisjoint(with: ["content", "task", "title", "todo"]) && $0.value is String })?.value as? String else { return }
            if let type = named.first(where: { $0.words == ["type"] })?.value as? String, type.lowercased() != "task" { return }
            if let done = named.first(where: { !Set($0.words).isDisjoint(with: ["completed", "done", "status"]) })?.value, ["true", "1", "yes", "done", "completed"].contains("\(done)".lowercased()) { return }
            let date = named.first { !Set($0.words).isDisjoint(with: ["due", "date", "deadline"]) && !$0.words.contains("created") }?.value
            found.tasks.append(.init(title: String(title.prefix(200)), due: DataReader.day(date, isDayFirst: isDayFirst, calendar: calendar)))
        }

        private func strings(_ value: Any) -> [String] {
            if let text = value as? String { return [text] }
            if let list = value as? [Any] { return list.flatMap(strings) }
            if let part = value as? [String: Any] { return part.values.flatMap(strings) + part.filter { ($0.value as? Bool) == true }.map(\.key) }
            return []
        }

        /// "1h 5m", "01:05:00" or a number of minutes.
        private func minutes(_ value: Any?) -> Int? {
            guard let text = (value as? String)?.lowercased() else { return (value as? NSNumber).map { max(1, $0.doubleValue > 600 ? Int($0.doubleValue / 60) : $0.intValue) } }
            let parts = text.split(separator: ":").compactMap { Int($0) }
            if parts.count >= 2 { return max(1, parts[0] * 60 + parts[1]) }
            let hours = text.firstMatch(of: #/(\d+)\s*h/#).flatMap { Int($0.output.1) } ?? 0, left = text.firstMatch(of: #/(\d+)\s*m/#).flatMap { Int($0.output.1) } ?? 0
            return hours + left > 0 ? hours * 60 + left : Int(text)
        }

        mutating func finish() {
            found.sessions = lifts.values.map { entry in
                var order: [String] = []
                for set in entry.sets where !order.contains(set.name) { order.append(set.name) }
                return .init(day: entry.day, name: entry.name, minutes: min(entry.minutes, 720), exercises: order.map { name in
                    let sets = entry.sets.filter { $0.name == name }
                    return .init(name: name, sets: sets.count, reps: sets.reduce(0) { $0 + $1.reps } / max(1, sets.count), weight: sets.map(\.weight).max() ?? 0)
                })
            }
            .sorted { ($0.day, $0.name) < ($1.day, $1.name) }
        }
    }
}

/// Apple Health's export.xml can be hundreds of megabytes, so it's read a line at a time.
nonisolated final class HealthExportReader: NSObject, XMLParserDelegate {
    private(set) var found = FoundData()
    private let calendar = Calendar.current

    static func read(_ url: URL) -> FoundData {
        guard let stream = InputStream(url: url) else { return FoundData() }
        return read(XMLParser(stream: stream))
    }
    static func read(_ parser: XMLParser) -> FoundData {
        let reader = HealthExportReader()
        parser.delegate = reader
        parser.parse()
        return reader.found
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        guard name == "Record" || name == "Workout", let day = DataReader.day(attributes["startDate"], isDayFirst: false, calendar: calendar) else { return }
        if name == "Workout" {
            let kind = (attributes["workoutActivityType"] ?? "").replacingOccurrences(of: "HKWorkoutActivityType", with: "")
            found.sessions.append(.init(day: day, name: DataReader.words(kind).joined(separator: " ").capitalized, minutes: max(1, Int(Double(attributes["duration"] ?? "") ?? 30))))
        } else if let type = attributes["type"], let value = attributes["value"] {
            if type == "HKQuantityTypeIdentifierBasalBodyTemperature", let raw = Double(value) {
                let unit = attributes["unit"] ?? "degC"
                let c = unit.contains("F") || raw > 50 ? (raw - 32.0) * 5.0 / 9.0 : raw
                if (34.0...41.5).contains(c) { found.bbtCelsius[day] = c }
            } else if type.hasPrefix("HKCategoryTypeIdentifier") {
                if type.hasSuffix("MenstrualFlow") {
                    let level = value.hasSuffix("Light") ? 2 : value.hasSuffix("Heavy") ? 4 : value.hasSuffix("None") ? 0 : 3
                    if level > 0 { found.flow[day] = max(level, found.flow[day] ?? 0) }
                } else if type.hasSuffix("IntermenstrualBleeding") && !value.hasSuffix("NotPresent") {
                    found.flow[day] = max(1, found.flow[day] ?? 0)
                } else if type.hasSuffix("CervicalMucusQuality") {
                    if value.contains("EggWhite") { found.mucus[day] = .eggWhite }
                    else if value.contains("Watery") { found.mucus[day] = .watery }
                    else if value.contains("Creamy") { found.mucus[day] = .creamy }
                    else if value.contains("Sticky") { found.mucus[day] = .sticky }
                    else if value.contains("Dry") { found.mucus[day] = .dry }
                } else if type.hasSuffix("OvulationTestResult") {
                    if value.contains("LuteinizingHormoneSurge") || value.contains("Peak") { found.opk[day] = .peak }
                    else if value.contains("High") { found.opk[day] = .high }
                    else if value.contains("Negative") { found.opk[day] = .negative }
                } else if type.hasSuffix("SexualActivity") {
                    found.intimacy[day] = value.contains("Unspecified") ? .unprotected : .protected
                } else if let sign = HealthSigns.names[String(type.dropFirst("HKCategoryTypeIdentifier".count))], !value.hasSuffix("NotPresent") {
                    found.signs[day, default: []].insert(sign)
                }
            }
        }
    }
}

nonisolated enum HealthSigns {
    static let names = [
        "AbdominalCramps": "Cramps",
        "Headache": "Headache",
        "Bloating": "Bloating",
        "BreastPain": "Tender chest",
        "LowerBackPain": "Back pain",
        "PelvicPain": "Pelvic pain",
        "HotFlashes": "Hot flashes",
        "Acne": "Acne",
        "Fatigue": "Tired",
        "Nausea": "Nausea",
        "SleepChanges": "Poor sleep",
        "MoodChanges": "Sensitive"
    ]
}

// MARK: - Adding it

extension HealthData {
    /// Adds only what isn't here yet, so the same file twice changes nothing. Your own notes always win.
    @discardableResult
    mutating func add(_ found: FoundData, calendar: Calendar = .current) -> (cycles: Int, days: Int, workouts: Int, foods: Int) {
        var result = (cycles: 0, days: 0, workouts: 0, foods: 0)
        for period in found.periods(calendar: calendar) {
            if let mine = periodStarts.first(where: { abs(calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: period.start).day ?? 99) < 10 }) {
                let mine = calendar.startOfDay(for: mine)
                if periodEnds?[mine] == nil, let end = period.end, end >= mine { periodEnds = (periodEnds ?? [:]).merging([mine: end]) { $1 } }
            } else {
                periodStarts.append(period.start)
                if let end = period.end { periodEnds = (periodEnds ?? [:]).merging([period.start: end]) { $1 } }
                result.cycles += 1
            }
        }
        var notes = cycleNotes ?? []
        let noted = Set(notes.map { calendar.startOfDay(for: $0.day) })
        let allDays = Set(found.flow.keys)
            .union(found.signs.keys)
            .union(found.bbtCelsius.keys)
            .union(found.mucus.keys)
            .union(found.opk.keys)
            .union(found.intimacy.keys)
            .union(found.pain.keys)
        for day in allDays.subtracting(noted) where found.hasCycle {
            notes.append(CycleNote(
                day: day,
                flow: found.flow[day] ?? 0,
                signs: found.signs[day] ?? [],
                bbtCelsius: found.bbtCelsius[day],
                cervicalMucus: found.mucus[day],
                opkResult: found.opk[day],
                painLevel: found.pain[day],
                intimacy: found.intimacy[day]
            ))
            result.days += 1
        }
        cycleNotes = notes.isEmpty ? cycleNotes : notes
        for session in found.sessions where !workouts.contains(where: { calendar.isDate($0.date, inSameDayAs: session.day) && $0.name == session.name }) {
            workouts.append(Workout(date: session.day, name: session.name, minutes: session.minutes, exercises: session.exercises.map { .init(name: $0.name, sets: $0.sets, reps: $0.reps, weight: $0.weight) }))
            result.workouts += 1
        }
        for food in found.foods where !foods.contains(where: { calendar.isDate($0.date, inSameDayAs: food.day) && $0.name == food.name && $0.calories == food.calories }) {
            foods.append(FoodEntry(date: food.day, name: food.name, calories: food.calories, protein: food.protein))
            result.foods += 1
        }
        if result.cycles + result.days > 0 { parts.insert(.cycle) }
        if result.workouts > 0 { parts.insert(.gym) }
        if result.foods > 0 { parts.insert(.food) }
        return result
    }
}

/// Copies what Apple Health & Reminders already have. Most cycle & gym apps can share with Apple Health.
enum PhoneData {
    static var hasHealth: Bool {
        #if canImport(HealthKit) && os(iOS)
        HKHealthStore.isHealthDataAvailable()
        #else
        false
        #endif
    }

    static func health() async -> FoundData {
        var found = FoundData()
        #if canImport(HealthKit) && os(iOS)
        let health = HKHealthStore(), calendar = Calendar.current
        let signs = HealthSigns.names.map { (type: HKCategoryType(HKCategoryTypeIdentifier(rawValue: "HKCategoryTypeIdentifier\($0.key)")), name: $0.value) }
        let flow = HKCategoryType(.menstrualFlow)
        let spotting = HKCategoryType(.intermenstrualBleeding)
        let mucusType = HKCategoryType(.cervicalMucusQuality)
        let opkType = HKCategoryType(.ovulationTestResult)
        let sexType = HKCategoryType(.sexualActivity)
        let bbtType = HKQuantityType(.basalBodyTemperature)
        let readTypes: Set<HKObjectType> = Set(
            signs.map { $0.type as HKObjectType } +
            [flow, spotting, mucusType, opkType, sexType, bbtType, HKObjectType.workoutType()]
        )
        guard (try? await health.requestAuthorization(toShare: [], read: readTypes)) != nil else { return found }

        let days = HKSampleQueryDescriptor(predicates: [.categorySample(type: flow)], sortDescriptors: [SortDescriptor(\.startDate)])
        for sample in (try? await days.result(for: health)) ?? [] {
            guard let level = [1: 3, 2: 2, 3: 3, 4: 4][sample.value] else { continue }
            let day = calendar.startOfDay(for: sample.startDate)
            found.flow[day] = max(level, found.flow[day] ?? 0)
        }
        let spottingDays = HKSampleQueryDescriptor(predicates: [.categorySample(type: spotting)], sortDescriptors: [SortDescriptor(\.startDate)])
        for sample in (try? await spottingDays.result(for: health)) ?? [] where sample.value != 1 {
            let day = calendar.startOfDay(for: sample.startDate)
            found.flow[day] = max(1, found.flow[day] ?? 0)
        }
        let bbtQuery = HKSampleQueryDescriptor(predicates: [.quantitySample(type: bbtType)], sortDescriptors: [SortDescriptor(\.startDate)])
        for sample in (try? await bbtQuery.result(for: health)) ?? [] {
            let c = sample.quantity.doubleValue(for: .degreeCelsius())
            if (34.0...41.5).contains(c) {
                found.bbtCelsius[calendar.startOfDay(for: sample.startDate)] = c
            }
        }
        let mucusQuery = HKSampleQueryDescriptor(predicates: [.categorySample(type: mucusType)], sortDescriptors: [SortDescriptor(\.startDate)])
        for sample in (try? await mucusQuery.result(for: health)) ?? [] {
            let day = calendar.startOfDay(for: sample.startDate)
            switch sample.value {
            case 1: found.mucus[day] = .dry
            case 2: found.mucus[day] = .sticky
            case 3: found.mucus[day] = .creamy
            case 4: found.mucus[day] = .watery
            case 5: found.mucus[day] = .eggWhite
            default: break
            }
        }
        let opkQuery = HKSampleQueryDescriptor(predicates: [.categorySample(type: opkType)], sortDescriptors: [SortDescriptor(\.startDate)])
        for sample in (try? await opkQuery.result(for: health)) ?? [] {
            let day = calendar.startOfDay(for: sample.startDate)
            switch sample.value {
            case 1: found.opk[day] = .negative
            case 2, 4: found.opk[day] = .peak
            case 3: found.opk[day] = .high
            default: break
            }
        }
        if found.hasCycle {
            for sign in signs {
                let query = HKSampleQueryDescriptor(predicates: [.categorySample(type: sign.type)], sortDescriptors: [SortDescriptor(\.startDate)])
                for sample in (try? await query.result(for: health)) ?? [] where sample.value != 1 { found.signs[calendar.startOfDay(for: sample.startDate), default: []].insert(sign.name) }
            }
        }
        let gym = HKSampleQueryDescriptor(predicates: [.workout()], sortDescriptors: [SortDescriptor(\.startDate)])
        let names: [HKWorkoutActivityType: String] = [.running: "Running", .walking: "Walking", .cycling: "Cycling", .swimming: "Swimming", .traditionalStrengthTraining: "Strength", .functionalStrengthTraining: "Strength", .highIntensityIntervalTraining: "HIIT", .yoga: "Yoga", .soccer: "Soccer", .basketball: "Basketball", .hiking: "Hiking", .boxing: "Boxing", .elliptical: "Elliptical", .rowing: "Rowing", .pilates: "Pilates"]
        for workout in (try? await gym.result(for: health)) ?? [] {
            found.sessions.append(.init(day: calendar.startOfDay(for: workout.startDate), name: names[workout.workoutActivityType] ?? "Workout", minutes: max(1, Int(workout.duration / 60))))
        }
        #endif
        return found
    }

    /// Only the ones that aren't checked off. `nil` when Reminders isn't allowed.
    static func reminders() async -> [FoundData.Task]? {
        let events = EKEventStore()
        guard (try? await events.requestFullAccessToReminders()) == true else { return nil }
        let open = events.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        return await withCheckedContinuation { done in
            events.fetchReminders(matching: open) { @Sendable found in
                done.resume(returning: (found ?? []).compactMap { item in
                    guard let title = item.title, !title.isEmpty else { return nil }
                    return FoundData.Task(title: title, due: item.dueDateComponents.flatMap { Calendar.current.date(from: $0) })
                })
            }
        }
    }
}

// MARK: - The page

struct BringDataView: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @State private var isChoosing = false
    @State private var isWorking = false
    @State private var opened = false
    @State private var found: FoundData?
    @State private var statement: AppDataStore.StatementImportPreview?
    @State private var message: String?
    @State private var pastedText = ""

    var body: some View {
        ToolPage(title: "Bring your data") {
            BuddyHero(label: store.l("Moving in?"), amount: store.l("Keep your history."), note: store.l("You see what was found before anything is added."), place: .travel)
            if let found { review(found) }
            if let message { HalalCard { Text(message).font(.system(size: 17, weight: .heavy, design: .rounded)) } }
            if isWorking { ProgressView().controlSize(.large).padding() }
            if PhoneData.hasHealth {
                source("Apple Health", "Cycle days, BBT, ovulation tests, mucus, symptoms & workouts. Flo, Clue and most apps sync here.", "heart.fill", .pink) {
                    await show(await PhoneData.health(), empty: "Apple Health didn't share anything. In the Health app, tap your picture, Apps, then BUDget to allow it.")
                }
            }
            source("Reminders", "Everything you haven't checked off yet.", "checklist", .orange) {
                guard let tasks = await PhoneData.reminders() else { message = store.l("Reminders isn't allowed. You can turn it on in Settings."); return }
                var data = FoundData()
                data.tasks = tasks
                await show(data, empty: "There's nothing open in Reminders.")
            }
            source("A file from any app", "Flo, Clue, Natural Cycles, Stardust, Ovia, Garmin, Premom, CSV, JSON & Apple Health export.xml.", "doc.badge.arrow.up.fill", .cyan) { isChoosing = true }

            HalalCard {
                Text(store.l("Or paste CSV / JSON from any app")).h2Heading()
                TextEditor(text: $pastedText)
                    .frame(minHeight: 96)
                    .font(.system(.caption, design: .monospaced))
                    .padding(6)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 12))
                Button {
                    Task {
                        let data = DataReader.read(Data(pastedText.utf8))
                        await show(data, empty: "Nothing BUDget can use was in that text. Check column dates like 2026-12-01 and flow/symptom values.")
                    }
                } label: {
                    Text(store.l("Read pasted data"))
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
                .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            HalalCard {
                Text(store.l("How to get the file")).h2Heading()
                ForEach(Self.steps, id: \.0) { app, steps in
                    DisclosureGroup { Text(store.l(steps)).font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6) } label: { Text(store.l(app)).font(.headline).frame(minHeight: 44) }
                        .tint(H2Theme.primaryText)
                }
            }
            Text(store.l("Files are read on this device and never uploaded. Health details stay encrypted here.")).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 34)
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.json, .xml, .commaSeparatedText, .tabSeparatedText, .plainText, .data]) { result in
            guard case .success(let url) = result else { return }
            Task { await read(url) }
        }
        .sheet(item: $statement) { preview in StatementImportPreviewView(preview: preview) { message = $0 }.environmentObject(store) }
        .onDisappear { if opened { vault.close() } }
    }

    static let steps: [(String, String)] = [
        ("Apple Health", "Tap Apple Health above for 1-tap sync, or in the Health app tap your picture → Export All Health Data → pick export.xml."),
        ("Flo", "In Flo, tap your picture → Help → Contact us to request a JSON export, OR turn on Apple Health sync inside Flo Settings."),
        ("Clue", "In Clue, open the menu → Settings → Download my data → unzip with your password and pick the JSON/CSV file here."),
        ("Natural Cycles / Premom", "Export your cycle & BBT CSV history from Settings or web portal, then import it here or paste the CSV."),
        ("Stardust / Ovia / Garmin", "Enable Apple Health sync inside those apps (or export CSV/JSON) and bring everything into BUDget in seconds."),
        ("Gym & food apps", "Look for Export in the app's settings and choose CSV. Strong, Hevy and most calorie apps have one."),
        ("Bank & budget apps", "Download your transactions as a CSV from the website, then pick it here.")
    ]

    private func source(_ title: String, _ note: String, _ icon: String, _ tint: Color, action: @escaping () async -> Void) -> some View {
        Button { Task { isWorking = true; message = nil; await action(); isWorking = false } } label: {
            HalalCard {
                HStack(spacing: 16) {
                    Image(systemName: icon).font(.system(size: 24, weight: .bold)).foregroundStyle(.black).frame(width: 56, height: 56).background(tint, in: .circle)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.l(title)).font(.system(size: 19, weight: .heavy, design: .rounded))
                        Text(store.l(note)).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .buttonStyle(.h2Press).disabled(isWorking)
    }

    private func review(_ data: FoundData) -> some View {
        let periods = data.periods(calendar: .current)
        return HalalCard {
            Text(store.l("Found")).h2Heading()
            if !periods.isEmpty {
                line("Periods", periods.count)
                if let first = periods.first?.start, let last = periods.last?.start {
                    Text("\(first.formatted(.dateTime.month().year().locale(store.activeAppLocale))) – \(last.formatted(.dateTime.month().year().locale(store.activeAppLocale)))").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if data.hasCycle { line("Days with notes", Set(data.flow.keys).union(data.signs.keys).count) }
            if !data.sessions.isEmpty { line("Workouts", data.sessions.count) }
            if !data.foods.isEmpty { line("Food entries", data.foods.count) }
            if !data.tasks.isEmpty { line("To-dos", data.tasks.count) }
            Button { Task { await add(data) } } label: { Text(store.l("Add it all")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8) }
                .buttonStyle(.borderedProminent).tint(store.activeAccent.primary)
            Button(store.l("Not now")) { found = nil }.font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.plain)
        }
    }

    private func line(_ title: String, _ count: Int) -> some View {
        HStack { Text(store.l(title)); Spacer(); Text(count, format: .number).font(.system(size: 22, weight: .heavy, design: .rounded)) }.font(.headline)
    }

    private func show(_ data: FoundData, empty: String) async {
        found = data.isEmpty ? nil : data
        if data.isEmpty { message = store.l(empty); H2Haptic.failure() } else { H2Haptic.success() }
    }

    private func read(_ url: URL) async {
        isWorking = true
        (message, found) = (nil, nil)
        defer { isWorking = false }
        let isXML = url.pathExtension.lowercased() == "xml"
        if url.pathExtension.lowercased() == "zip" { message = store.l("Open the ZIP in Files first, then pick the file inside it."); return }
        let data = await Task.detached { () -> FoundData in
            let allowed = url.startAccessingSecurityScopedResource()
            defer { if allowed { url.stopAccessingSecurityScopedResource() } }
            if isXML { return HealthExportReader.read(url) }
            return (try? Data(contentsOf: url, options: .mappedIfSafe)).map { DataReader.read($0) } ?? FoundData()
        }.value
        if data.isEmpty, case .success(let preview) = store.previewBankStatement(url: url), !preview.rows.isEmpty { statement = preview; return }
        await show(data, empty: "Nothing BUDget can use was in that file. Try the CSV or JSON version.")
    }

    private func add(_ data: FoundData) async {
        var said: [String] = []
        if data.hasHealth {
            if !vault.isOpen {
                guard let id = store.activeProfileId else { return }
                await vault.open(for: id)
                opened = vault.isOpen
            }
            guard vault.isOpen else { message = store.l("Unlock your health details to add these."); return }
            var added = (cycles: 0, days: 0, workouts: 0, foods: 0)
            vault.change { added = $0.add(data) }
            guard vault.problem == nil else { message = store.l("That couldn't be saved. Try again."); return }
            for (count, name) in [(added.cycles, "Periods"), (added.days, "Days with notes"), (added.workouts, "Workouts"), (added.foods, "Food entries")] where count > 0 { said.append("\(store.l(name)): \(count)") }
            _ = await vault.remind()
        }
        if !data.tasks.isEmpty {
            let keeper = ListKeeper.shared
            keeper.open(store.activeProfileId)
            let mine = Set(keeper.lists.open.map { EverydayLists.key($0.title) }), new = data.tasks.filter { !mine.contains(EverydayLists.key($0.title)) }
            keeper.change { lists in lists.todos += new.map { ToDo(title: $0.title, due: $0.due) } }
            if !new.isEmpty { said.append("\(store.l("To-dos")): \(new.count)") }
        }
        found = nil
        message = said.isEmpty ? store.l("You already had all of it, so nothing changed.") : "\(store.l("Added")) \(said.joined(separator: ", "))"
        H2Haptic.success()
        BuddyReactor.shared.feel(.done)
    }
}

/// The way in, on every page it helps.
struct BringDataButton: View {
    @EnvironmentObject private var store: AppDataStore
    var title: String = "Bring data from another app"
    @State private var isOpen = false
    var body: some View {
        Button { isOpen = true } label: { Label(store.l(title), systemImage: "square.and.arrow.down").font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
            .buttonStyle(.plain)
            .sheet(isPresented: $isOpen) { BringDataView().h2Sheet(store) }
    }
}
