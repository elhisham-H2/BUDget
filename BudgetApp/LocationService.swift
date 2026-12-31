import Foundation
import Combine
import CoreLocation
#if canImport(MapKit)
import MapKit
#endif

@MainActor
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationService()

    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var currentLocation: CLLocation?
    @Published var currentPlaceName: String = ""
    @Published var isLocating: Bool = false

    private let manager = CLLocationManager()
    private var locationContinuation: CheckedContinuation<CLLocation?, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        authorizationStatus = manager.authorizationStatus
    }

    var isAuthorized: Bool {
        #if os(macOS)
        return authorizationStatus == .authorized || authorizationStatus == .authorizedAlways
        #else
        return authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
        #endif
    }

    func requestPermissionIfNeeded() {
        #if os(iOS) || os(watchOS) || os(visionOS)
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if isAuthorized {
            startLiveTracking()
        }
        #elseif os(macOS)
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if isAuthorized {
            startLiveTracking()
        }
        #endif
    }

    func startLiveTracking() {
        guard isAuthorized else { return }
        #if !os(tvOS)
        if let existing = manager.location, currentLocation == nil {
            currentLocation = existing
        }
        manager.distanceFilter = 25
        #if !os(watchOS)
        manager.startUpdatingLocation()
        #endif
        manager.requestLocation()
        #endif
    }

    func stopLiveTracking() {
        #if !os(tvOS) && !os(watchOS)
        manager.stopUpdatingLocation()
        #endif
    }

    func captureCurrentPlace() async -> (name: String, latitude: Double, longitude: Double)? {
        requestPermissionIfNeeded()
        #if !os(tvOS)
        if authorizationStatus == .denied || authorizationStatus == .restricted {
            return nil
        }
        #endif
        isLocating = true
        defer { isLocating = false }

        #if os(tvOS)
        return nil
        #else
        let location = await requestSingleLocation()
        guard let location else { return nil }
        self.currentLocation = location

        let resolvedName = await reverseGeocodeName(for: location)
        self.currentPlaceName = resolvedName
        return (resolvedName, location.coordinate.latitude, location.coordinate.longitude)
        #endif
    }

    private func requestSingleLocation() async -> CLLocation? {
        guard authorizationStatus != .denied && authorizationStatus != .restricted else {
            return nil
        }
        if let recent = manager.location, abs(recent.timestamp.timeIntervalSinceNow) < 90 {
            return recent
        }

        return await withCheckedContinuation { continuation in
            self.locationContinuation?.resume(returning: nil)
            self.locationContinuation = continuation
            manager.requestLocation()

            Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                if let pending = self.locationContinuation {
                    self.locationContinuation = nil
                    pending.resume(returning: self.manager.location)
                }
            }
        }
    }

    private func reverseGeocodeName(for location: CLLocation) async -> String {
        #if canImport(MapKit) && !os(watchOS)
        if let request = MKReverseGeocodingRequest(location: location) {
            do {
                let items = try await request.mapItems
                if let item = items.first {
                    let parts = [item.name, item.address?.shortAddress]
                        .compactMap { $0 }
                        .filter { !$0.isEmpty }
                    if let first = parts.first {
                        return first
                    }
                }
            } catch {
                // Fallback to coordinates label
            }
        }
        #endif
        return String(format: "%.4f, %.4f", location.coordinate.latitude, location.coordinate.longitude)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if self.isAuthorized {
                self.startLiveTracking()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in
            let previous = self.currentLocation
            self.currentLocation = latest
            if let cont = self.locationContinuation {
                self.locationContinuation = nil
                cont.resume(returning: latest)
            }
            if self.currentPlaceName.isEmpty || previous == nil || latest.distance(from: previous!) > 250 {
                let resolved = await self.reverseGeocodeName(for: latest)
                self.currentPlaceName = resolved
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            if let cont = self.locationContinuation {
                self.locationContinuation = nil
                cont.resume(returning: nil)
            }
        }
    }
}

// MARK: - Typo-Tolerant Place & Spot Search Engine

/// Fuzzy matching, typo correction, and merchant/spot alias expansion so searching
/// spots by name (even with typos like "Tim Hortns" or "Starbuks") works reliably.
enum SmartPlaceSearchEngine {
    struct SpotAlias: Sendable {
        let canonical: String
        let aliases: [String]
        let category: String
    }

    nonisolated static let commonSpots: [SpotAlias] = [
        SpotAlias(canonical: "Tim Hortons", aliases: ["tims", "timmy", "timmys", "tim hortns", "timhortons", "tim horton", "tim horton's", "timmie", "tm hortons"], category: "Coffee"),
        SpotAlias(canonical: "Starbucks", aliases: ["sbux", "starbuks", "starbuck", "starbcks", "starbux", "stbux"], category: "Coffee"),
        SpotAlias(canonical: "McDonald's", aliases: ["mcdonalds", "mcd", "mcds", "macdonlds", "mcdonlds", "macdonald", "mc donalds"], category: "Food"),
        SpotAlias(canonical: "Costco", aliases: ["costoc", "cosco", "costco wholesale", "costco gas"], category: "Groceries"),
        SpotAlias(canonical: "Walmart", aliases: ["walmrt", "walmat", "wal mart", "walmart supercentre"], category: "Shopping"),
        SpotAlias(canonical: "Shoppers Drug Mart", aliases: ["shopers", "shoppers", "sdm", "shoppers drug", "shopper"], category: "Pharmacy"),
        SpotAlias(canonical: "No Frills", aliases: ["nofrils", "no frils", "nofrills", "no fril"], category: "Groceries"),
        SpotAlias(canonical: "FreshCo", aliases: ["freshco", "fresh co", "frescho"], category: "Groceries"),
        SpotAlias(canonical: "Food Basics", aliases: ["foodbasics", "food basic", "fud basics"], category: "Groceries"),
        SpotAlias(canonical: "Loblaws", aliases: ["loblaw", "lob laws"], category: "Groceries"),
        SpotAlias(canonical: "Metro", aliases: ["metro grocery"], category: "Groceries"),
        SpotAlias(canonical: "Dollarama", aliases: ["dolarama", "dollarma", "dolorama"], category: "Shopping"),
        SpotAlias(canonical: "Canadian Tire", aliases: ["canadian tyr", "cantire", "can tire"], category: "Shopping"),
        SpotAlias(canonical: "Petro-Canada", aliases: ["petro", "petro canada", "petrocan", "petro can"], category: "Gas"),
        SpotAlias(canonical: "Shell", aliases: ["shel", "shell gas", "shell station"], category: "Gas"),
        SpotAlias(canonical: "Esso", aliases: ["eso", "esso gas"], category: "Gas"),
        SpotAlias(canonical: "Pioneer", aliases: ["pioneer gas", "pioner"], category: "Gas"),
        SpotAlias(canonical: "Circle K", aliases: ["circlek", "cirle k", "circl k"], category: "Convenience"),
        SpotAlias(canonical: "Osmow's", aliases: ["osmows", "osmow", "ozmows"], category: "Food"),
        SpotAlias(canonical: "Lazeez Shawarma", aliases: ["lazeez", "laziz", "lazeze"], category: "Food"),
        SpotAlias(canonical: "Tahinis", aliases: ["tahini", "tahinies"], category: "Food"),
        SpotAlias(canonical: "Popeyes", aliases: ["popeys", "popeye", "popeyes chicken"], category: "Food"),
        SpotAlias(canonical: "Subway", aliases: ["subwy", "sub way"], category: "Food"),
        SpotAlias(canonical: "Chipotle", aliases: ["chiptole", "chipotli", "chpotle"], category: "Food"),
        SpotAlias(canonical: "Chick-fil-A", aliases: ["chickfila", "chikfila", "chick fil a"], category: "Food"),
        SpotAlias(canonical: "IKEA", aliases: ["ikea", "ikia"], category: "Shopping"),
        SpotAlias(canonical: "Cineplex", aliases: ["cineplx", "sinaplex", "cineplex cinema"], category: "Fun"),
        SpotAlias(canonical: "Best Buy", aliases: ["bestbuy", "bst buy"], category: "Shopping"),
        SpotAlias(canonical: "Home Depot", aliases: ["homedepot", "home depo"], category: "Shopping"),
        SpotAlias(canonical: "Mosque", aliases: ["masjid", "masjd", "msjid", "mosq", "islamic centre", "islamic center"], category: "Community"),
        SpotAlias(canonical: "Halal Restaurant", aliases: ["halal food", "halal", "hallal", "zabiha", "shawarma", "shwarma"], category: "Food"),
        SpotAlias(canonical: "Coffee Shop", aliases: ["cafe", "coffe", "cofee", "expresso", "espresso"], category: "Coffee"),
        SpotAlias(canonical: "Grocery Store", aliases: ["groceries", "grocery", "grocry", "supermarket", "supermrket"], category: "Groceries"),
        SpotAlias(canonical: "Gas Station", aliases: ["gas", "fuel", "petrol", "ev charging", "charging station"], category: "Gas"),
        SpotAlias(canonical: "Pharmacy", aliases: ["pharmcy", "farmacy", "drug store", "drugstore"], category: "Pharmacy"),
        SpotAlias(canonical: "Hospital", aliases: ["hosptal", "clinic", "clinc", "urgent care", "walk in"], category: "Health"),
        SpotAlias(canonical: "Gym", aliases: ["fitnes", "fitness", "goodlife", "planet fitness", "la fitness"], category: "Fitness")
    ]

    /// Lowercase, fold diacritics, strip punctuation, and normalize spaces.
    nonisolated static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        let scalars = folded.unicodeScalars.map { scalar -> Character in
            if CharacterSet.alphanumerics.contains(scalar) {
                return Character(scalar)
            }
            return " "
        }
        return String(scalars)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// Optimal string alignment (Damerau-Levenshtein) distance so swapped characters ("Costoc" -> "Costco") count as 1 edit.
    nonisolated static func editDistance(_ a: String, _ b: String) -> Int {
        let s = Array(a)
        let t = Array(b)
        let n = s.count
        let m = t.count
        if n == 0 { return m }
        if m == 0 { return n }

        var dp = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in 0...n { dp[i][0] = i }
        for j in 0...m { dp[0][j] = j }

        for i in 1...n {
            for j in 1...m {
                let cost = s[i - 1] == t[j - 1] ? 0 : 1
                var val = min(
                    dp[i - 1][j] + 1,
                    min(dp[i][j - 1] + 1, dp[i - 1][j - 1] + cost)
                )
                if i > 1 && j > 1 && s[i - 1] == t[j - 2] && s[i - 2] == t[j - 1] {
                    val = min(val, dp[i - 2][j - 2] + 1)
                }
                dp[i][j] = val
            }
        }
        return dp[n][m]
    }

    /// Consonant skeleton (keeps first char + drops repeated chars & inner vowels) for harsh typo fallback.
    nonisolated static func phoneticSkeleton(_ text: String) -> String {
        let clean = normalize(text).replacingOccurrences(of: " ", with: "")
        guard let first = clean.first else { return "" }
        let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]
        var out: [Character] = [first]
        var prev = first
        for ch in clean.dropFirst() {
            if vowels.contains(ch) || ch == prev {
                prev = ch
                continue
            }
            out.append(ch)
            prev = ch
        }
        return String(out)
    }

    /// Fuzzy similarity score in [0, 1] between a typed spot query and a candidate spot name.
    nonisolated static func fuzzyScore(query: String, candidate: String, aliases: [String] = []) -> Double {
        let q = normalize(query)
        let c = normalize(candidate)
        guard !q.isEmpty, !c.isEmpty else { return 0 }

        var best = pairScore(q, c)
        for alias in aliases {
            let a = normalize(alias)
            if !a.isEmpty {
                best = max(best, pairScore(q, a) * 0.98)
            }
        }
        return best
    }

    nonisolated private static func pairScore(_ q: String, _ c: String) -> Double {
        if q == c { return 1.0 }
        if c.hasPrefix(q) { return 0.94 }
        if c.contains(q) { return 0.90 }
        if q.contains(c) && c.count >= 3 { return 0.85 }

        let qNoSpace = q.replacingOccurrences(of: " ", with: "")
        let cNoSpace = c.replacingOccurrences(of: " ", with: "")
        let fullDist = editDistance(qNoSpace, cNoSpace)
        let maxLen = max(qNoSpace.count, cNoSpace.count)
        let wholeSim = maxLen > 0 ? 1.0 - Double(fullDist) / Double(maxLen) : 0

        let qTokens = q.split(separator: " ").map(String.init)
        let cTokens = c.split(separator: " ").map(String.init)
        var tokenScore = 0.0
        if !qTokens.isEmpty && !cTokens.isEmpty {
            var sum = 0.0
            for qt in qTokens {
                var bestTok = 0.0
                for ct in cTokens {
                    if ct.hasPrefix(qt) {
                        bestTok = max(bestTok, 0.92)
                    } else {
                        let d = editDistance(qt, ct)
                        let len = max(qt.count, ct.count)
                        let sim = len > 0 ? 1.0 - Double(d) / Double(len) : 0
                        bestTok = max(bestTok, sim)
                    }
                }
                sum += bestTok
            }
            tokenScore = sum / Double(qTokens.count)
            if cTokens.count > qTokens.count {
                tokenScore *= 0.96
            }
        }

        // Phonetic boost for dropped/extra vowels (e.g. "tm hrtns" vs "tim hortons")
        let qSkel = phoneticSkeleton(q)
        let cSkel = phoneticSkeleton(c)
        var phoneticScore = 0.0
        if qSkel.count >= 3 && cSkel.count >= 3 {
            let pDist = editDistance(qSkel, cSkel)
            let pLen = max(qSkel.count, cSkel.count)
            let pSim = 1.0 - Double(pDist) / Double(pLen)
            if pSim >= 0.7 {
                phoneticScore = pSim * 0.88
            }
        }

        return max(wholeSim, max(tokenScore, phoneticScore))
    }

    /// Resolves likely intended spot names from a noisy or misspelled query.
    nonisolated static func suggestionPlan(
        for rawQuery: String,
        customSpotNames: [String] = []
    ) -> (correctedLabel: String?, expandedQueries: [String]) {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return (nil, []) }

        let normQuery = normalize(trimmed)
        var bestName: String?
        var bestScore = 0.0

        for spot in commonSpots {
            let score = fuzzyScore(query: normQuery, candidate: spot.canonical, aliases: spot.aliases)
            if score > bestScore {
                bestScore = score
                bestName = spot.canonical
            }
        }

        for custom in customSpotNames {
            let trimmedCustom = custom.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedCustom.isEmpty else { continue }
            let score = fuzzyScore(query: normQuery, candidate: trimmedCustom)
            // Slightly prefer exact/high user spot history when closely tied
            if score >= 0.72 && score >= bestScore - 0.03 {
                bestScore = score
                bestName = trimmedCustom
            }
        }

        var queries: [String] = [trimmed]
        var correctedLabel: String?

        if let bestName, bestScore >= 0.62 {
            if normalize(bestName) != normQuery {
                correctedLabel = bestName
                queries.insert(bestName, at: 0)
            }
        }

        // Deduplicate preserving order
        var seen = Set<String>()
        let uniqueQueries = queries.filter { q in
            let k = q.lowercased()
            return seen.insert(k).inserted
        }
        return (correctedLabel, uniqueQueries)
    }
}
