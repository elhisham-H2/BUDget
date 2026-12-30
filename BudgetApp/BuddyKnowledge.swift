import CoreLocation
import Foundation
import FoundationModels

/// Everything Buddy can answer that isn't about money. Facts the app knows come straight from it, never from the AI.
@MainActor
enum BuddyKnowledge {
    enum Topic: Equatable { case crisis, emergency, eating, health, faith, weather, general }

    nonisolated private static let money: Set<String> = ["spend", "spent", "spending", "budget", "budgets", "bill", "bills", "paid", "pay", "payday", "paycheck", "cost", "costs", "save", "saved", "saving", "savings", "owe", "owes", "log", "afford", "price", "buy", "bought", "balance", "goal", "goals", "subscription", "subscriptions", "income", "rent", "debt", "debts", "loan", "invest", "investing", "stock", "stocks", "tax", "taxes", "money", "cash", "card", "cards", "credit", "transaction", "transactions", "earn", "earned", "salary", "refund", "zakat", "tithe", "maaser", "cancel", "dollars", "bucks", "safe-to-spend", "category", "bank", "transfer", "raise", "wage", "tip"]
    nonisolated private static let health: Set<String> = ["health", "sleep", "slept", "period", "cycle", "ovulation", "ovulating", "pms", "cramps", "medicine", "medication", "pill", "pills", "dose", "vitamin", "vitamins", "workout", "workouts", "gym", "exercise", "steps", "calories", "protein", "headache", "migraine", "fever", "cough", "flu", "cold", "sick", "pain", "doctor", "anxiety", "anxious", "stress", "stressed", "depressed", "pregnant", "pregnancy", "allergy", "allergies", "symptom", "symptoms", "diet", "nutrition", "heart", "hydration", "stretch", "nausea", "rash", "injury"]
    nonisolated private static let faith: Set<String> = ["pray", "prayer", "prayers", "prayed", "salah", "salat", "namaz", "fajr", "dhuhr", "zuhr", "asr", "maghrib", "isha", "witr", "tahajjud", "qibla", "quran", "surah", "ayah", "dua", "duas", "ramadan", "eid", "hajj", "umrah", "mosque", "islam", "islamic", "muslim", "allah", "bible", "jesus", "church", "psalm", "psalms", "gospel", "christian", "christianity", "rosary", "lent", "easter", "torah", "tanakh", "shabbat", "sabbath", "kosher", "jewish", "judaism", "synagogue", "passover", "hanukkah", "halal", "haram", "sunnah", "hadith", "god", "faith", "religion", "wudu"]
    nonisolated private static let weather: Set<String> = ["weather", "rain", "raining", "snow", "snowing", "umbrella", "jacket", "forecast", "temperature", "sunny", "windy", "degrees"]
    nonisolated private static let asks: Set<String> = ["what", "what's", "whats", "who", "why", "how", "when", "where", "which", "is", "are", "can", "does", "do", "did", "explain", "tell", "write", "help", "translate", "define", "give", "should", "recipe", "teach", "summarize"]

    nonisolated static func topic(of text: String) -> Topic? {
        let lower = text.lowercased().replacingOccurrences(of: "’", with: "'")
        func has(_ phrases: [String]) -> Bool { phrases.contains(where: lower.contains) }
        if has(["kill myself", "suicid", "end my life", "want to die", "wanna die", "hurt myself", "harm myself", "self harm", "self-harm", "better off dead", "cut myself", "don't want to be here anymore", "dont want to be here anymore"]) { return .crisis }
        if has(["chest pain", "can't breathe", "cant breathe", "overdose", "overdosed", "having a stroke", "having a heart attack", "unconscious", "won't stop bleeding", "wont stop bleeding", "took too many pills", "severe allergic", "throat is closing", "throat is swelling"]) { return .emergency }
        if has(["make myself throw up", "making myself throw up", "purge", "purging", "starve myself", "starving myself", "stop eating", "anorexi", "bulimi", "binge", "hate my body", "laxative"]) { return .eating }
        let words = Set(lower.split { !($0.isLetter || $0 == "'" || $0 == "-") }.map(String.init))
        guard words.isDisjoint(with: money), !lower.contains("$") else { return nil }
        if !words.isDisjoint(with: weather) || has(["cold outside", "hot outside", "warm outside"]) { return .weather }
        if !words.isDisjoint(with: faith) { return .faith }
        if !words.isDisjoint(with: health) { return .health }
        // Questions about their own plans & numbers stay with the money answers.
        let first = lower.split { !($0.isLetter || $0 == "'") }.first.map(String.init) ?? ""
        return asks.contains(first) && words.isDisjoint(with: ["my", "i", "i'm", "im", "mine", "our", "today", "tonight", "week", "month"]) && words.count > 2 ? .general : nil
    }

    static func answer(_ text: String, store: AppDataStore) async -> CoachTurn? {
        guard let topic = topic(of: text) else { return nil }
        func turn(_ words: String, _ next: String = "") -> CoachTurn { CoachTurn(question: text, reply: CoachChatReply(answer: words, suggestedAction: next), actions: []) }
        switch topic {
        case .crisis: return turn(store.l("I'm really glad you told me, and I'm sorry it hurts this much. You deserve a real person right now. In Canada or the US you can call or text 9-8-8 any time, day or night. If you're in danger right now, call 911 or your local emergency number."), store.l("Is there someone you trust who could be with you right now?"))
        case .emergency: return turn(store.l("This could be an emergency. Call 911 or your local emergency number now. Don't wait for an answer from me."), store.l("If someone is near you, ask them to stay with you."))
        case .eating: return turn(store.l("That sounds really hard, and I care how you're doing. I won't give food or weight tips here, because the right help comes from someone who can get to know you. In Canada you can call NEDIC at 1-866-633-4220. A doctor can help too."), store.l("If you feel faint, have chest pain or can't keep water down, please get care today."))
        case .weather: return turn(await weatherWords(store), store.l("Open Weather in Tools for the whole week."))
        case .faith:
            if let known = faithWords(text, store) { return turn(known) }
            return turn(await ask(text, about: "faith and religion. Be respectful to every faith. Never quote scripture, hadith or prayers from memory; tell them which book or chapter to open in BUDget instead. Where scholars or branches differ, say so. Don't give rulings; suggest a local scholar, imam, priest, pastor or rabbi for those") ?? store.l("I can tell you prayer times, Shabbat and holidays. For bigger questions, turn on Apple Intelligence or ask someone you trust in your community."))
        case .health:
            if let known = await healthWords(text, store) { return turn(known) }
            return turn(await ask(text, about: "general health, in plain words. You can't diagnose, and you never give doses, calorie targets or weight-loss plans. Say when it's worth seeing a doctor or pharmacist, and which signs need care the same day") ?? store.l("I can check your sleep, workouts, medicine and cycle. For health advice, ask a doctor or pharmacist. In Ontario you can call 811 for free, day or night."), store.l("This is general information, not medical advice."))
        case .general:
            return await ask(text, about: "anything. If it needs today's news, live prices or facts you aren't sure of, say so instead of guessing").map { turn($0) }
        }
    }

    private static func ask(_ text: String, about: String) async -> String? {
        guard SystemLanguageModel.default.isAvailable else { return nil }
        let session = LanguageModelSession(instructions: "You're Buddy, a warm and honest helper inside an app called BUDget. Answer in 2 to 5 short sentences, in the language of the question. Never make up facts. This question is about \(about).\(BuddyMemory.shared.context)")
        return try? await TimeLimit.run(.seconds(20)) { try await session.respond(to: text).content }
    }

    // MARK: What the app already knows

    private static func weatherWords(_ store: AppDataStore) async -> String {
        let center = WeatherCenter.shared
        if center.hours.isEmpty { await center.refresh() }
        guard let now = center.hours.first, let today = WeatherDay.days(center.hours).first else { return store.l("I can't get the weather right now. Allow location for BUDget and check your internet.") }
        let wet = center.hours.prefix(12).first(where: \.isWet)
        var words = "\(store.l("It's")) \(WeatherCenter.degrees(now.temperature)). \(store.l("Low")) \(WeatherCenter.degrees(today.low)), \(store.l("high")) \(WeatherCenter.degrees(today.high))."
        if let wet { words += " " + (wet.symbol.contains("snow") ? store.l("Snow is likely around") : store.l("Rain is likely around")) + " \(wet.time.formatted(date: .omitted, time: .shortened))." } else { words += " " + store.l("It looks dry for the next 12 hours.") }
        return words
    }

    static func faithWords(_ text: String, _ store: AppDataStore, now: Date = Date()) -> String? {
        let lower = text.lowercased()
        let asksWhen = ["when", "time", "next", "how long", "what day"].contains(where: lower.contains)
        if asksWhen, Faith.islamic.isOn, ["pray", "fajr", "dhuhr", "zuhr", "asr", "maghrib", "isha", "salah", "salat", "namaz"].contains(where: lower.contains) {
            let upcoming = PrayerReminders.upcoming(now: now)
            let wanted = Prayer.allCases.first { lower.contains($0.rawValue) } ?? (lower.contains("zuhr") ? .dhuhr : nil)
            guard let next = wanted.flatMap({ prayer in upcoming.first { $0.prayer == prayer } }) ?? upcoming.first else { return store.l("Open Faith and allow location, and I can tell you every prayer time.") }
            return "\(store.l(next.prayer.title)) \(store.l("is at")) \(next.date.formatted(date: .omitted, time: .shortened)), \(next.date.formatted(.relative(presentation: .named).locale(store.activeAppLocale)))."
        }
        if asksWhen, lower.contains("shabbat") || lower.contains("sabbath"), let place = PrayerReminders.place, let next = FaithDates.shabbat(after: now, latitude: place.latitude, longitude: place.longitude) {
            return "\(store.l("Candle lighting is")) \(next.start.formatted(date: .abbreviated, time: .shortened)). \(store.l("Shabbat ends")) \(next.end.formatted(date: .abbreviated, time: .shortened))."
        }
        if asksWhen {
            let holidays = Faith.allCases.flatMap { FaithDates.holidays(for: $0, after: now, isOrthodox: UserDefaults.standard.bool(forKey: "h2_orthodox_v1")) }
            if let found = holidays.first(where: { lower.contains($0.name.lowercased()) }) ?? (lower.contains("eid") ? holidays.filter { $0.name.hasPrefix("Eid") }.min { $0.date < $1.date } : nil) {
                return "\(store.l(found.name)): \(found.date.formatted(date: .complete, time: .omitted)). \(store.l(found.note))"
            }
        }
        return nil
    }

    /// Only their own details need Face ID, & they're closed again right after.
    private static func healthWords(_ text: String, _ store: AppDataStore) async -> String? {
        let lower = text.lowercased(), words = Set(lower.split { !($0.isLetter || $0 == "'") }.map(String.init))
        guard !words.isDisjoint(with: ["my", "i", "did", "mine"]) else { return nil }
        if !words.isDisjoint(with: ["slept", "sleep", "steps"]), ["last night", "today", "how many", "how did i", "how much", "how long"].contains(where: lower.contains) {
            let body = BodyReader()
            await body.load()
            if words.contains("steps") { return body.reading?.steps.map { "\(Int($0).formatted()) \(store.l("steps today"))." } ?? store.l("I can't see your steps. Allow Health for BUDget in iPhone Settings.") }
            guard let night = body.reading?.sleep else { return store.l("I can't see last night's sleep. It comes from Apple Health.") }
            let time = Duration.seconds(night).formatted(.units(allowed: [.hours, .minutes], width: .wide))
            return "\(store.l("You slept")) \(time)." + (body.reading?.usualSleep.map { " \(store.l("Your usual is")) \(Duration.seconds($0).formatted(.units(allowed: [.hours, .minutes], width: .wide)))." } ?? "")
        }
        let wantsCycle = !words.isDisjoint(with: ["period", "cycle", "ovulation", "ovulating"]), wantsMedicine = !words.isDisjoint(with: ["medicine", "medication", "pill", "pills", "dose"]), wantsGym = !words.isDisjoint(with: ["workout", "workouts", "gym"])
        guard wantsCycle || wantsMedicine || wantsGym, ["when", "next", "did i", "how many", "last", "late", "what day", "left"].contains(where: lower.contains), let id = store.activeProfileId else { return nil }
        let vault = HealthVault.shared, wasOpen = vault.isOpen
        if !wasOpen { await vault.open(for: id) }
        guard vault.isOpen else { return store.l("Your health details are locked. Unlock with Face ID and ask me again.") }
        defer { if !wasOpen { vault.close() } }
        return ownHealth(vault.data, cycle: wantsCycle, medicine: wantsMedicine, store: store)
    }

    static func ownHealth(_ data: HealthData, cycle: Bool, medicine: Bool, store: AppDataStore, now: Date = Date()) -> String {
        if cycle {
            let records = CycleMath.records(data)
            guard let next = CycleMath.upcoming(records).first(where: { $0 >= Calendar.current.startOfDay(for: now) }) ?? CycleMath.upcoming(records).first else { return store.l("Log two periods in Health and I can guess the next one.") }
            let away = CycleMath.days(now, next, .current)
            let when = next.formatted(date: .complete, time: .omitted)
            return "\(store.l("Your next period is likely around")) \(when)" + (away >= 0 ? " (\(away) \(store.l("days")))." : ".") + " \(store.l("It's a guess from your past dates, so don't use it as birth control."))"
        }
        if medicine {
            guard !data.medicines.isEmpty else { return store.l("You haven't added any medicine in Health yet.") }
            return data.medicines.map { item in
                let open = item.times.sorted().filter { !item.taken.contains(HealthMath.key(now, $0)) }
                let left = item.left.map { ", \($0) \(store.l("left"))" } ?? ""
                return "\(item.name): \(open.isEmpty ? store.l("all checked off today") : "\(open.count) \(store.l("still to check off today"))")\(left)."
            }
            .joined(separator: " ")
        }
        let recent = data.workouts.filter { $0.date <= now && $0.date > now.addingTimeInterval(-7 * 86_400) }
        return "\(recent.count) \(store.l("workouts in the last 7 days"))."
    }
}
