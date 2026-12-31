import MapKit
import SwiftUI

/// Somewhere bought from before, with what's usually spent there.
struct VisitedPlace: Identifiable, Equatable {
    var name: String
    var latitude: Double
    var longitude: Double
    var visits: Int
    var average: Double
    var last: Date
    var id: String { "\(name)|\(latitude)|\(longitude)" }

    /// Purchases with the same name within about 300 metres are one place.
    static func from(_ transactions: [AppTransaction]) -> [VisitedPlace] {
        var groups: [[AppTransaction]] = []
        for item in transactions where item.type == .expense {
            guard let latitude = item.latitude, let longitude = item.longitude, latitude != 0 || longitude != 0 else { continue }
            let here = CLLocation(latitude: latitude, longitude: longitude)
            if let index = groups.firstIndex(where: { group in
                guard let first = group.first, let a = first.latitude, let b = first.longitude else { return false }
                return first.title.caseInsensitiveCompare(item.title) == .orderedSame && CLLocation(latitude: a, longitude: b).distance(from: here) < 300
            }) { groups[index].append(item) } else { groups.append([item]) }
        }
        return groups.compactMap { group in
            guard let latest = group.max(by: { $0.date < $1.date }), let latitude = latest.latitude, let longitude = latest.longitude else { return nil }
            return VisitedPlace(name: latest.title, latitude: latitude, longitude: longitude, visits: group.count, average: group.reduce(0) { $0 + $1.amount } / Double(group.count), last: latest.date)
        }
        .sorted { $0.visits == $1.visits ? $0.last > $1.last : $0.visits > $1.visits }
    }
}

struct PlacesView: View {
    private enum Kind: String, CaseIterable, Identifiable {
        case back = "Go Back", gas = "Gas", food = "Food", groceries = "Groceries", fun = "Fun"
        var id: String { rawValue }
        var icon: String { switch self { case .back: "clock.arrow.circlepath"; case .gas: "fuelpump.fill"; case .food: "fork.knife"; case .groceries: "cart.fill"; case .fun: "ticket.fill" } }

        var searches: [String] {
            switch self {
            case .back: []
            case .gas: ["Gas station", "Costco gas", "EV charging"]
            case .food: ["Cheap eats", "Halal food", "Shawarma", "Pizza", "Cafe"]
            case .groceries: ["Grocery store", "No Frills", "FreshCo", "Food Basics", "Walmart"]
            case .fun: ["Park", "Movie theatre", "Bowling", "Museum", "Arcade", "Hiking trail"]
            }
        }

        /// Where to compare real prices. Apple Maps doesn't have them.
        var compare: (title: String, url: String)? {
            switch self {
            case .gas: ("Compare gas prices on GasBuddy", "https://www.gasbuddy.com/home")
            case .groceries: ("See this week's flyers on Flipp", "https://flipp.com")
            default: nil
            }
        }
    }

    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var location = LocationService.shared
    @State private var kind = Kind.back
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var isSearching = false
    @State private var message = ""
    @State private var correctedLabel: String?
    @State private var spotToLog: PlaceSelection?

    var body: some View {
        ToolPage(title: "Places") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Kind.allCases) { item in
                        Button { kind = item } label: { Label(store.l(item.rawValue), systemImage: item.icon).font(.subheadline.bold()) }
                            .buttonStyle(.borderedProminent)
                            .tint(kind == item ? store.activeAccent.primary : H2Theme.obsidianElevated)
                            .accessibilityAddTraits(kind == item ? .isSelected : [])
                    }
                }
                .padding(.horizontal)
            }
            if kind == .back { visited } else { nearby }
        }
        .sheet(item: Binding(
            get: { spotToLog.map { IdentifiedPlaceSelection(place: $0) } },
            set: { spotToLog = $0?.place }
        )) { wrapped in
            AddTransactionView(
                selectedTab: .constant(2),
                isPresentedAsSheet: true,
                initialPlace: wrapped.place
            )
            .h2Sheet(store)
        }
        .task(id: kind) {
            results = []
            correctedLabel = nil
            query = kind.searches.first ?? ""
            if !query.isEmpty { await search(query) }
        }
    }

    private struct IdentifiedPlaceSelection: Identifiable {
        let id = UUID()
        let place: PlaceSelection
    }

    private var visited: some View {
        HalalCard {
            let allPlaces = VisitedPlace.from(store.transactions)
            TextField(store.l("Filter visited spots (typo-friendly)"), text: $query)
                .textFieldStyle(.roundedBorder)
            let places: [VisitedPlace] = {
                let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !q.isEmpty else { return allPlaces }
                return allPlaces
                    .map { ($0, SmartPlaceSearchEngine.fuzzyScore(query: q, candidate: $0.name)) }
                    .filter { $0.1 >= 0.55 }
                    .sorted { $0.1 > $1.1 }
                    .map(\.0)
            }()
            if places.isEmpty {
                Text(store.l(allPlaces.isEmpty ? "Places show up here after you log purchases with a location. Turn on Auto-Tag GPS in Settings." : "No visited spots matched that search.")).font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(places.prefix(30)) { place in
                let item = MKMapItem(location: CLLocation(latitude: place.latitude, longitude: place.longitude), address: nil)
                row(place.name, "\(place.visits)× • \(store.l("about")) \(store.money(place.average)) \(store.l("a visit"))", latitude: place.latitude, longitude: place.longitude) {
                    item.name = place.name
                    item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
                }
            }
        }
    }

    @ViewBuilder private var nearby: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(kind.searches, id: \.self) { text in
                    Button(store.l(text)) { query = text; Task { await search(text) } }.buttonStyle(.bordered).font(.caption.bold()).tint(query == text ? store.activeAccent.inkHighlight : .secondary)
                }
            }
            .padding(.horizontal)
        }
        TextField(store.l("Search any place, cafe, store…"), text: $query)
            .textFieldStyle(.roundedBorder)
            .submitLabel(.search)
            .onSubmit { Task { await search(query) } }
            .padding(.horizontal)
        HalalCard {
            let left = store.safeToSpendToday
            if left > 0 { Pair("Safe to spend today", store.money(left)).font(.subheadline.bold()).foregroundStyle(.green) }
            if let correctedLabel {
                Label("Showing spots for “\(correctedLabel)”", systemImage: "wand.and.stars")
                    .font(.caption.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
            }
            if let compare = kind.compare, let url = URL(string: compare.url) {
                Link(destination: url) { Label(store.l(compare.title), systemImage: "arrow.up.right.square").font(.subheadline.bold()) }.tint(store.activeAccent.inkHighlight)
            }
            if isSearching { ProgressView().frame(maxWidth: .infinity) }
            if !message.isEmpty { Text(message).font(.subheadline).foregroundStyle(.secondary) }
            let known = VisitedPlace.from(store.transactions)
            ForEach(results, id: \.self) { item in
                let coordinate = item.location.coordinate
                row(item.name ?? "", detail(item, known), latitude: coordinate.latitude, longitude: coordinate.longitude) {
                    item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
                }
            }
        }
    }

    private func row(_ title: String, _ detail: String, latitude: Double, longitude: Double, open: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.bold())
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                spotToLog = PlaceSelection(name: title, latitude: latitude, longitude: longitude)
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.green)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(store.l("Log Spend")) \(title)")

            Menu {
                Button(store.l("Apple Maps"), systemImage: "map.fill", action: open)
                if let url = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(latitude),\(longitude)") {
                    Link(destination: url) { Label(store.l("Google Maps"), systemImage: "globe") }
                }
            } label: {
                Image(systemName: "arrow.triangle.turn.up.right.circle.fill").font(.title2).foregroundStyle(store.activeAccent.inkHighlight)
            } primaryAction: { open() }
            .accessibilityLabel("\(store.l("Directions to")) \(title)")
        }
    }

    private func detail(_ item: MKMapItem, _ known: [VisitedPlace]) -> String {
        var parts: [String] = []
        if let here = location.currentLocation {
            // Miles or km go by the iPhone's region, not the app's language.
            let unit: UnitLength = Locale.current.measurementSystem == .metric ? .kilometers : .miles
            let distance = Measurement(value: item.location.distance(from: here), unit: UnitLength.meters).converted(to: unit)
            parts.append(distance.formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1))).locale(store.activeAppLocale)))
        }
        if let name = item.name, let place = known.first(where: { name.localizedCaseInsensitiveContains($0.name) || $0.name.localizedCaseInsensitiveContains(name) }) {
            parts.append("\(store.l("you usually spend")) \(store.money(place.average))")
        }
        if let address = item.address?.shortAddress { parts.append(address) }
        return parts.joined(separator: " • ")
    }

    private func search(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        (isSearching, message, results, correctedLabel) = (true, "", [], nil)
        defer { isSearching = false }
        if location.currentLocation == nil { _ = await location.captureCurrentPlace() }
        guard let here = location.currentLocation else {
            message = store.l("Allow location for BUDget in iPhone Settings to see what's near you.")
            return
        }
        let knownNames = VisitedPlace.from(store.transactions).map(\.name)
        let plan = SmartPlaceSearchEngine.suggestionPlan(for: text, customSpotNames: knownNames)
        correctedLabel = plan.correctedLabel

        var foundItems: [MKMapItem] = []
        for candidate in plan.expandedQueries.prefix(2) {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = candidate
            request.resultTypes = [.pointOfInterest, .address]
            request.pointOfInterestFilter = .includingAll
            request.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 18_000, longitudinalMeters: 18_000)
            if let items = try? await MKLocalSearch(request: request).start().mapItems {
                foundItems.append(contentsOf: items)
                if foundItems.count >= 12 { break }
            }
        }
        guard !Task.isCancelled, text == query.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        // Deduplicate close/same-name results and score by fuzzy relevance + distance
        var unique: [MKMapItem] = []
        for item in foundItems {
            let isDup = unique.contains { existing in
                let sameName = SmartPlaceSearchEngine.normalize(existing.name ?? "") == SmartPlaceSearchEngine.normalize(item.name ?? "")
                return sameName && existing.location.distance(from: item.location) < 120
            }
            if !isDup { unique.append(item) }
        }
        results = Array(unique.sorted { lhs, rhs in
            let lScore = max(
                SmartPlaceSearchEngine.fuzzyScore(query: text, candidate: lhs.name ?? ""),
                plan.correctedLabel.map { SmartPlaceSearchEngine.fuzzyScore(query: $0, candidate: lhs.name ?? "") } ?? 0
            )
            let rScore = max(
                SmartPlaceSearchEngine.fuzzyScore(query: text, candidate: rhs.name ?? ""),
                plan.correctedLabel.map { SmartPlaceSearchEngine.fuzzyScore(query: $0, candidate: rhs.name ?? "") } ?? 0
            )
            let lRank = lScore - min(lhs.location.distance(from: here) / 60_000, 0.3)
            let rRank = rScore - min(rhs.location.distance(from: here) / 60_000, 0.3)
            if abs(lRank - rRank) > 0.08 { return lRank > rRank }
            return lhs.location.distance(from: here) < rhs.location.distance(from: here)
        }.prefix(15))
        if results.isEmpty { message = store.l("Nothing found nearby.") }
    }
}
